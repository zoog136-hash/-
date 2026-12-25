extends RefCounted
## Optional source pack and host-facing integration; no spawn/population mutation.
const Catalog = preload("res://scripts/monsterbook/monsterbook523.gd")
const Exact=preload("res://scripts/equipment523/native_catalog.gd")
const PROGRESSION_SETTING := "twilight/monsterbook/progression_enabled"
const PAUSED_MESSAGE := "몬스터 도감 진행이 일시 중지되었습니다."
const PROGRESSION_KEYS=["level","experience","exp_need","max_hp","max_mp","hp","mp","attack","defense","stat_points"]
var _reward_quote: Dictionary={}
var _save_seal: Dictionary={}
var _save_base: String=""
var catalog = Catalog.new()
var host: Node
var local = preload("res://scripts/monsterbook/monsterbook523_local.gd").new()
var items = preload("res://scripts/monsterbook/monsterbook523_items.gd").new()
var economy = preload("res://scripts/monsterbook/monsterbook523_economy.gd").new()
var item_use = preload("res://scripts/monsterbook/monsterbook523_item_use.gd").new()
var pending_deaths: Array = []
var next_retry_ms: int = 0
var next_effect_check_ms: int = 0
var last_effect_hash: int = 0
var save_blocked: bool = false
var transaction_busy: bool = false
var revision: int = 0
var extra_cache_stamp: String = ""
var extra_cache: Dictionary = {}
var flat_cache_stamp: String = ""
var flat_cache: Dictionary = {}
var action_authority: Callable
var credit_authority: Callable
## Current Korean source clock (YYYYMMDDHHMM), using the existing game calendar
## by default; external confirmed server adapters may replace this callable.
var clock_authority: Callable
## settle(before, proposed, raw_quote, persist) -> bool. It must durably commit
## original costs/rewards and proposed ownership together before publishing.
## The default adapter keeps exact source costs/items and labels custom EXP rates.
var settlement: Callable

## The pause affects only new progression. Existing state and awarded effects
## remain active, as do independently owned reward items and their lifecycle.
static func progression_enabled() -> bool:
	return bool(ProjectSettings.get_setting(PROGRESSION_SETTING, false))

func configure(world: Node) -> void:
	host = world
	local.configure(self,world)
	items.configure(self,world)
	economy.configure(self,world)
	item_use.configure(self,world)
	action_authority = Callable(local,"action_receipt")
	credit_authority = Callable(local,"credit")
	clock_authority = Callable(local,"source_clock")
	settlement = Callable(items,"settle")
	catalog.changed.connect(_catalog_changed)
	var arguments: Dictionary = Catalog.pack_arguments()
	var loaded: bool = catalog.load_pack(arguments.path,arguments.sha256) if arguments.explicit else catalog.load_original()
	if not loaded:
		push_warning("몬스터 도감 자료 확인 실패: " + catalog.last_error)

func persist(proposed: Dictionary, overrides: Dictionary = {}) -> bool:
	var staged := overrides.duplicate(true)
	staged["monsterbook523"] = proposed
	var has_progression: bool=false
	for key: String in PROGRESSION_KEYS:
		if staged.has(key):has_progression=true
	if has_progression:
		var expected: Dictionary=_claimed_progression()
		if expected.is_empty():return false
		for key: String in PROGRESSION_KEYS:
			if staged.has(key)!=expected.has(key) or (expected.has(key) and not Exact.same(staged[key],expected[key])):return false
		_save_seal=staged.duplicate(true)
		_save_base=_progression_stamp()
	var result: Error=host.call("_save_game", true, staged)
	_save_seal={};_save_base=""
	if result!=OK and not (host.has_method("failed_save_left_file_unchanged") and host.failed_save_left_file_unchanged()):
		var economic: bool=not _reward_quote.is_empty()
		for key: String in ["inventory","gold","item_instances","consumable_state","growth","card_draw_fusion"]:
			if overrides.has(key):economic=true
		if economic or not str(host.get("patch523_owner_state_problem")).is_empty():save_blocked=true
	return result==OK

func _progression_stamp() -> String:
	var values: Array=[]
	for key: String in PROGRESSION_KEYS:values.append(host.get("attack_power" if key=="attack" else key))
	return JSON.stringify(values,"",false,true).sha256_text()

func progression_overrides(amount: int) -> Dictionary:
	if amount<=0:return {}
	var projected: Dictionary=economy.experience_state(amount)
	var changed: Dictionary={}
	for key: String in projected:
		if not Exact.same(projected[key],host.get(key)):changed["attack" if key=="attack_power" else key]=projected[key]
	return changed

func _claimed_progression() -> Dictionary:
	if _reward_quote.is_empty() or not catalog._busy or _reward_quote.get("action") not in ["claim","claim_rewards"] or _reward_quote.get("pack_sha256")!=catalog.pack_sha:return {}
	var amount: int=0
	for reward: Dictionary in _reward_quote.get("rewards",[]):
		if not Exact.same(reward,catalog.row("Reward",int(reward.get("ID",0)))):return {}
		if int(reward.get("RewardTypeID",0))!=1:continue
		if catalog.row("RewardType",1).get("Name")!="Exp":return {}
		var gain: int=economy.experience_amount(reward)
		if gain<1 or amount>9007199254740991-gain:return {}
		amount+=gain
	return progression_overrides(amount)

func authorizes_reward_save(staged: Dictionary) -> bool:
	return not _save_seal.is_empty() and not _reward_quote.is_empty() and catalog._busy and _save_base==_progression_stamp() and Exact.same(staged,_save_seal)

func commit(before: Dictionary, proposed: Dictionary, quote: Dictionary) -> bool:
	var economic: bool = (quote.action == "register" and int(quote.get("level", {}).get("CurrencyCost", 0)) != 0) or (quote.action in ["claim", "claim_rewards"] and not quote.get("rewards", []).is_empty())
	if economic:
		if settlement==Callable(items,"settle") and quote.action in ["claim","claim_rewards"]:
			if not _reward_quote.is_empty():return false
			_reward_quote=quote.duplicate(true)
			var accepted: bool=settlement.call(before,proposed,quote,Callable(self,"persist"))==true
			_reward_quote={};_save_seal={};_save_base=""
			return accepted
		return settlement.is_valid() and settlement.call(before, proposed, quote, Callable(self, "persist")) == true
	return persist(proposed)

func apply_confirmed(receipt: Dictionary) -> bool:
	if not progression_enabled() or save_blocked or transaction_busy: return false
	var checked := receipt.duplicate(true)
	if checked.get("action") == "claim_rewards" and settlement == Callable(items,"settle"):
		var records: Dictionary = {}
		var conversions: Dictionary = {}
		for id: Variant in checked.get("reward_ids",[]):
			var reward: Dictionary = catalog.row("Reward",int(id))
			if not items.reward_problem(reward).is_empty(): return false
			if int(reward.RewardTypeID) != 2:
				conversions[str(int(reward.ID))] = {"source_amount":int(reward.Amount),"local_exp":economy.experience_amount(reward),"provenance":"twilight_custom_holy_water_ratio_v1","numerator":int(economy.BALANCE.data.exp_numerator),"denominator":int(economy.BALANCE.data.exp_denominator)}
				continue
			# A new canonical supplier receipt carries this future grant. Do not
			# rewrite an older raw record or convert its existing quantity.
			if not items.native_target(reward).is_empty():continue
			var record: Dictionary = items.definition(reward)
			records[record.name] = record
		checked["source_item_records"] = records
		checked["reward_conversions"] = conversions
	var applied: bool = catalog.apply_confirmed(checked, Callable(self, "commit"))
	if applied and checked.get("action") == "claim_rewards": host.call("_refresh_inventory_hud")
	return applied

func action_status(action: String, book_id: int, level_id: int) -> String:
	if not progression_enabled(): return PAUSED_MESSAGE
	if save_blocked: return "저장 기록 확인 필요"
	if not catalog.loaded(): return "도감 자료 필요"
	if action_authority == Callable(local,"action_receipt"): return local.status(action,book_id,level_id)
	if int(catalog.row("MonsterBook", book_id).get("NpcGroupID", 0)) == 0: return "현재 대상 연결 없음"
	var progress: Dictionary = catalog.progress(book_id)
	if action == "register" and progress.get("registered", []).has(level_id): return "등록 완료"
	if action == "claim" and progress.get("claimed", []).has(level_id): return "보상 수령 완료"
	if not action_authority.is_valid(): return "처치·등록 판정 연결 대기"
	if action == "claim" and not progress.get("registered", []).has(level_id): return "단계 등록 필요"
	if action == "register" and int(progress.get("counts", {}).get(str(level_id), 0)) < int(catalog.row("MonsterBookLevel", level_id).get("Amount", 1)):
		return "필요 처치 수 미달"
	if not settlement.is_valid() and (action == "claim" or int(catalog.row("MonsterBookLevel", level_id).get("CurrencyCost", 0)) != 0):
		return "비용·보상 지급 연결 대기"
	return ""

func request_action(action: String, book_id: int, level_id: int) -> Dictionary:
	if action not in ["register", "claim", "instant", "effects", "auto_effects"]: return {"ok": false, "message": "지원하지 않는 도감 동작입니다."}
	var blocked := action_status(action, book_id, level_id)
	if not blocked.is_empty(): return {"ok": false, "message": blocked}
	var receipt: Variant = action_authority.call(action, book_id, level_id, catalog.export_state())
	var allowed: Array = ["effects"] if action in ["effects","auto_effects"] else (["instant_complete"] if action == "instant" else (["register","achieve"] if action == "register" else ["claim","claim_rewards"]))
	if not receipt is Dictionary or receipt.get("action") not in allowed or int(receipt.get("book_id", -1)) != book_id or int(receipt.get("level_id", -1)) != level_id:
		return {"ok": false, "message": "도감 판정을 확인하지 못했습니다."}
	var ok := apply_confirmed(receipt)
	if action == "effects": return {"ok":ok,"message":"지원 옵션 적용 완료 · 한 단계 선택 방식" if ok else "옵션 적용 실패 · 이전 상태 유지"}
	if action == "auto_effects": return {"ok":ok,"message":"자체 설정에 따른 자동 옵션 적용" if ok else "옵션 적용 실패 · 이전 상태 유지"}
	return {"ok": ok, "message": ("즉시 완료 · 원본 다이아 비용 차감" if action == "instant" else ("등록 완료" if action == "register" else ("보상 수령 완료" if catalog.progress(book_id).get("claimed",[]).has(level_id) else "보상 일부 수령 완료 · 남은 보상은 별도 표시"))) if ok else "처리 실패 · 이전 기록과 보상을 유지합니다."}

func on_death(monster: Node) -> void:
	if not progression_enabled() or not catalog.loaded() or not credit_authority.is_valid() or bool(monster.get_meta("summoned", false)): return
	# source_m_npc_id is explicit class identity. No name, sprite or map matching.
	var npc_id: int = int(monster.get("source_m_npc_id"))
	if npc_id <= 0 or catalog.target_books(npc_id).is_empty(): return
	# The local credit reads only the saved books; other authorities get the full export.
	var local_credit: bool = credit_authority == Callable(local,"credit")
	var receipt: Variant = credit_authority.call(npc_id, int(monster.get("life_id")), monster.get_instance_id(), catalog.export_books() if local_credit else catalog.export_state())
	if not receipt is Dictionary or receipt.get("action") != "count" or int(receipt.get("npc_class_id", -1)) != npc_id: return
	if credit_authority != Callable(local,"credit"):
		apply_confirmed(receipt)
		return
	var key: String = str(receipt.get("local_life_key",""))
	if key.is_empty() or local.credited_lives.has(key): return
	local.credited_lives[key] = true
	pending_deaths.append(receipt.duplicate(true))
	retry_pending(true)

func retry_pending(force: bool = false) -> void:
	if not progression_enabled() or pending_deaths.is_empty() or save_blocked: return
	if not force and Time.get_ticks_msec() < next_retry_ms: return
	next_retry_ms = Time.get_ticks_msec() + 1000
	while not pending_deaths.is_empty():
		var receipt: Dictionary = pending_deaths[0].duplicate(true)
		var saved: Dictionary = catalog.book_state(int(receipt.book_id))
		receipt.sequence = int(saved.get("sequence",0))+1
		receipt.start_epoch = saved.get("current_epoch","") != receipt.epoch
		if not apply_confirmed(receipt): return
		pending_deaths.pop_front()

func reset_pending() -> void:
	pending_deaths.clear()
	local.credited_lives.clear()

func _catalog_changed() -> void:
	revision += 1
	items.install(catalog.export_state().get("source_items",{}))
	_refresh_effect_fingerprint()

# Only unconditionally applied Unit.Value rows can feed existing flat consumers.
# The authority explicitly selects effective levels; we do not choose cumulative
# vs replacement stages. The default UI selects one stage explicitly.
func flat_bonus(type_name: String) -> int:
	if not catalog.loaded() or not clock_authority.is_valid() or save_blocked: return 0
	if type_name not in ["MeleeDamage", "RangeDamage", "MagicDamage", "MeleeHit", "RangeHit", "MagicHit", "MagicResist", "DamageReduction"]: return 0
	var clock: Variant = clock_authority.call()
	if not clock is String: return 0
	var stamp: String = str(revision)+":"+catalog.pack_sha+":"+clock
	if stamp != flat_cache_stamp: flat_cache_stamp = stamp; flat_cache.clear()
	if flat_cache.has(type_name): return int(flat_cache[type_name])
	var total: int = 0
	for bonus: Dictionary in catalog.all_effective_bonuses(clock):
		var type: Dictionary = catalog.row("BonusType", int(bonus.BonusTypeID))
		var unit: Dictionary = catalog.row("Unit", int(type.get("UnitID", 0)))
		if type.get("Name") == type_name and unit.get("Name") == "Value" and int(bonus.BonusApplicationTypeID) == 0 and int(bonus.BonusApplicationTargetID) == 0:
			total += int(bonus.Value)
	flat_cache[type_name] = total
	return total

func tick() -> void:
	retry_pending()
	if Time.get_ticks_msec() < next_effect_check_ms: return
	next_effect_check_ms = Time.get_ticks_msec() + 1000
	items.expire_owned()
	item_use.reconcile_owned()
	if not catalog.loaded(): return
	_refresh_effect_fingerprint()

func _refresh_effect_fingerprint() -> void:
	if not clock_authority.is_valid() or not catalog.loaded(): return
	var clock: Variant = clock_authority.call()
	if not clock is String: return
	var effects: Array = []
	for bonus: Dictionary in catalog.all_effective_bonuses(clock): effects.append(int(bonus.ID))
	var fingerprint: int = hash([catalog.pack_sha,economy.settings,effects])
	if fingerprint != last_effect_hash:
		last_effect_hash = fingerprint
		if is_instance_valid(host):
			host.call("_invalidate_equipment_static")
			host.set("stat_hud_refresh_pending",true)

# Typed consumers already used by native doll options and existing world stats.
# Percentage/Weight scaling comes from exact source UIUnit.Denominator, not guesswork.
const EXTRA_MAP := {"ArmorClass":"def","CarryPlus":"weightBonus","MeleeCritical":"meleeCrit","RangeCritical":"rangedCrit","MagicCritical":"magicCrit","AttackSpeedBonus":"attackSpeed","MoveSpeedBonus":"moveSpeedPct","ExperienceAdditionPercent":"xpPct","RangeEvasion":"er","CriticalMeleeDamage":"melee_critical_damage","CriticalRangeDamage":"ranged_critical_damage","CriticalMagicDamage":"magic_critical_damage","PVEDamageReduction":"pve_damage_reduction","PVEDamageReductionPercent":"pve_damage_reduction_pct","DamageReductionPercent":"damage_reduction_pct","RegenMP":"mp_regeneration","PierceMeleeEvasion":"melee_evasion_ignore","PierceRangeEvasion":"ranged_evasion_ignore","MeleeDamageReduction":"melee_damage_reduction","RangeDamageReduction":"ranged_damage_reduction","MagicDamageReduction":"magic_damage_reduction","MeleeDamageReductionPercent":"melee_damage_reduction_pct","RangeDamageReductionPercent":"ranged_damage_reduction_pct","MagicDamageReductionPercent":"magic_damage_reduction_pct","IgnoreDamageReductionPercent":"reduction_ignore_pct","PVEPierceDamageReductionPercent":"pve_damage_amp_pct","IgnoreMeleeDamageReductionPercent":"melee_reduction_ignore_pct","IgnoreRangeDamageReductionPercent":"ranged_reduction_ignore_pct","IgnoreMagicDamageReductionPercent":"magic_reduction_ignore_pct"}

func bonus_status(bonus: Dictionary) -> String:
	var type: Dictionary = catalog.row("BonusType",int(bonus.BonusTypeID))
	if not _typed_stat_key(bonus,type).is_empty(): return ""
	if int(bonus.BonusApplicationTypeID) != 0 or int(bonus.BonusApplicationTargetID) != 0: return "조건 판정 연결 필요 · 원문 보존"
	if type.get("Name") in ["MeleeDamage","RangeDamage","MagicDamage","MeleeHit","RangeHit","MagicHit","MagicResist","DamageReduction"]: return ""
	if EXTRA_MAP.has(str(type.get("Name",""))): return "자체 전투 호환 설정 사용 안 함"
	return "전투 소비자 연결 필요 · 원문 보존"

func _typed_stat_key(bonus: Dictionary, type: Dictionary) -> String:
	if type.get("Name") in ["MeleeDamageReduction","RangeDamageReduction","MagicDamageReduction","MeleeDamageReductionPercent","RangeDamageReductionPercent","MagicDamageReductionPercent"] and economy.settings.get("typed_damage_policy") != "existing_flat_then_percent": return ""
	if int(bonus.BonusApplicationTypeID) == 0 and int(bonus.BonusApplicationTargetID) == 0: return str(EXTRA_MAP.get(str(type.get("Name","")),""))
	if type.get("Name") not in ["SpecialResistance","HitSpecialResistance"]: return ""
	if catalog.row("BonusApplicationType",int(bonus.BonusApplicationTypeID)).get("Name") != "SpecialResistanceType": return ""
	var special: Dictionary = catalog.row("SpecialResistanceType",int(bonus.BonusApplicationTargetID))
	var prefix: String = {"Stun":"stun","Fear":"fear"}.get(str(special.get("Name","")),"")
	return prefix + ("_resistance" if type.Name == "SpecialResistance" else "_accuracy") if not prefix.is_empty() else ""
func extra_stats() -> Dictionary:
	var stats: Dictionary = {}
	if not catalog.loaded() or not clock_authority.is_valid() or save_blocked: return stats
	var clock: Variant = clock_authority.call()
	if not clock is String: return stats
	var stamp: String = str(revision)+":"+catalog.pack_sha+":"+clock+":"+str(hash(economy.settings))
	if stamp == extra_cache_stamp: return extra_cache.duplicate()
	for bonus: Dictionary in catalog.all_effective_bonuses(clock):
		var type: Dictionary = catalog.row("BonusType",int(bonus.BonusTypeID))
		var key: String = _typed_stat_key(bonus,type)
		if key.is_empty(): continue
		var unit: Dictionary = catalog.row("Unit",int(type.UnitID))
		var amount: float = float(bonus.Value)
		if unit.get("Name") in ["Percentage","ValuePercent","Weight"]:
			var denominator: float = 0
			for display: Dictionary in catalog.table_rows("UIUnit"):
				if int(display.UnitID) == int(type.UnitID): denominator = float(display.Denominator)
			if denominator <= 0: continue
			amount /= denominator
		elif unit.get("Name") != "Value": continue
		stats[key] = float(stats.get(key,0)) + amount
	extra_cache_stamp = stamp
	extra_cache = stats.duplicate()
	return stats

func stat_record() -> Dictionary:
	var stats := extra_stats()
	if stats.is_empty(): return {}
	var record := stats.duplicate(true)
	if stats.has("moveSpeedPct"): record["speed"] = 1.0 + float(stats.moveSpeedPct)/100.0
	if stats.has("xpPct"): record["xp"] = float(stats.xpPct)/100.0
	return record

func catalog_bonus(key: String) -> int:
	if key not in ["weightBonus","pve_damage_reduction","damage_reduction_pct","pve_damage_reduction_pct"]: return 0
	var stats := extra_stats()
	if key == "pve_damage_reduction_pct": return int(stats.get(key,0)) + int(stats.get("damage_reduction_pct",0))
	return int(stats.get(key,0)) if key in ["weightBonus","pve_damage_reduction","damage_reduction_pct"] else 0

func incoming_damage(amount: int, kind: String) -> int:
	if economy.settings.get("typed_damage_policy") != "existing_flat_then_percent": return amount
	if kind not in ["melee","ranged","magic"] or amount <= 0: return amount
	var stats := extra_stats()
	var flat: int = int(stats.get(kind+"_damage_reduction",0))
	var percent: float = clampf(float(stats.get(kind+"_damage_reduction_pct",0)),0,90)
	return maxi(1,int(round(float(maxi(1,amount-flat))*(1.0-percent/100.0))))

## Original Ignore*DamageReductionPercent: percentage points off the target's
## percent reduction at the reduction step (world._damage_reduction_ignore_
## percent), never damage (user decision 2026-12-10).
func reduction_ignore_percent(kind: String) -> float:
	var stats := extra_stats()
	return float(stats.get("reduction_ignore_pct",0)) + float(stats.get(kind+"_reduction_ignore_pct",0))

## Original PVEPierceDamageReductionPercent (DescData "PVE 대미지 증가"):
## damage increase against monsters only.
func pve_damage_amplification(vs_player: bool) -> float:
	return 0.0 if vs_player else float(extra_stats().get("pve_damage_amp_pct",0))

