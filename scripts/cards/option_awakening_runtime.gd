extends RefCounted
const Presentation=preload("res://scripts/cards/source_card_operation_presentation.gd")
## Whole-save transaction adapter for the offline game. Consumables and RNG
## become live only after World's existing atomic save writer returns OK.
const CurrentMaterial=preload("res://scripts/cards/current523_owned_card_material.gd")
const UnlockItem=preload("res://scripts/cards/native_doll_unlock_item.gd")
const Subslot=preload("res://scripts/cards/native_doll_subslot.gd")
const RelicSubslot=preload("res://scripts/cards/native_relic_subslot.gd")
const RelicUnlock=preload("res://scripts/cards/native_relic_unlock_item.gd")
const RelicBox=preload("res://scripts/cards/native_relic_reward_box.gd")
const SummonScroll=preload("res://scripts/cards/native_secondary_summon_scroll.gd")
const Supply=preload("res://scripts/cards/native_awakening_supply.gd")
const Acquisition=preload("res://scripts/cards/native_card_acquisition.gd")
const Core = preload("res://scripts/cards/option_awakening_service.gd")
const Cards = preload("res://scripts/card_draw_fusion.gd")
const Slots = preload("res://scripts/cards/option_slot_definitions.gd")
const ServerProfile=preload("res://scripts/loot/current523_server_profile.gd")
const DATA_PATH: String = "res://data/cards/option_awakening_cards.json"
const POLICY_PATH: String = "res://data/cards/option_awakening_policy.json"
const SAVE_KEY: String = "card_option_awakening"
const AWAKENING_ITEM_IDS := [346921,365748,SummonScroll.DOLL,SummonScroll.RELIC,370562]
var world
var combat=preload("res://scripts/cards/native_option_combat.gd").new()
var core = Core.new()
var progress: Dictionary = Core.fresh_state()
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var problem: String = ""
var load_error: String = ""
var save_blocked: bool = false
var _busy: bool = false
var _bonus_signature: Array = []
var _bonus_records: Array[Dictionary] = []
var _totals: Dictionary = {}
var _prepared_load_fingerprint: String = ""
var _prepared_state: Dictionary = {}
var _world_property_owner: int = 0
var _world_property_names: Dictionary = {}
## identity -> Slots.view(identity). Read-only source references; reading them
## again on every awakening commit cost up to 40 ms (desktop) per view.
var _slot_views: Dictionary = {}

func _init() -> void:
	rng.randomize()

func configure(host: Node) -> bool:
	world = host
	_slot_views.clear()
	combat.configure(self)
	var data: Dictionary = preload("res://scripts/cards/native_option_awakening.gd").adapt(_json(DATA_PATH),world.catalog_db)
	var settings: Dictionary = _json(POLICY_PATH)
	if data.is_empty() or settings.is_empty() or not core.configure(data, settings, world.catalog_db):
		problem = core.problem if not core.problem.is_empty() else "옵션 각성 데이터 파일 누락 또는 손상"
		save_blocked = true
		return false
	problem = ""
	save_blocked = false
	_bonus_signature.clear()
	return true

func _json(path: String) -> Dictionary:
	var parser := JSON.new()
	if not FileAccess.file_exists(path) or parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary: return {}
	return parser.data

func export_state() -> Dictionary:
	var out: Dictionary = progress.duplicate(true)
	# Godot RNG states are 64-bit; decimal strings avoid JSON double truncation.
	out["rng_state"] = str(rng.state)
	return out

func check_load(data: Dictionary) -> String:
	if not problem.is_empty(): return problem
	if not data.has(SAVE_KEY): return "" # An existing save starts unawakened.
	return core.validate_state(data[SAVE_KEY], data.get("card_draw_fusion", {}))

## What check_load and prepare_load read from a save. The whole save was
## written out as text here, twice a load (523.2576: ~2 s of a 7 MB save on a PC).
func _load_fingerprint(data: Dictionary) -> String:
	return JSON.stringify([data.has(SAVE_KEY), data.get(SAVE_KEY), data.get("card_draw_fusion")]).sha256_text()

func prepare_load(data: Dictionary) -> bool:
	_prepared_load_fingerprint = ""
	_prepared_state = {}
	var error: String = check_load(data)
	if not error.is_empty():
		save_blocked = true
		load_error = error
		return false
	var path: String = world.save_path()
	if not data.has(SAVE_KEY) and FileAccess.file_exists(path):
		var original_hash: String = FileAccess.get_sha256(path)
		var backup: String = path + ".pre-option-awakening"
		if FileAccess.file_exists(backup) and FileAccess.get_sha256(backup) != original_hash:
			backup += "." + original_hash.substr(0, 16)
		if not FileAccess.file_exists(backup) and DirAccess.copy_absolute(path, backup) != OK:
			save_blocked = true
			load_error = "각성 저장 이전 백업 실패 · 기존 저장 보존"
			return false
		if original_hash.is_empty() or FileAccess.get_sha256(backup) != original_hash:
			save_blocked = true
			load_error = "각성 저장 이전 백업 무결성 확인 실패"
			return false
	_prepared_state = core.normalized_state(data.get(SAVE_KEY, Core.fresh_state()))
	_prepared_load_fingerprint = _load_fingerprint(data)
	load_error = ""
	return true

func accept_load(data: Dictionary) -> bool:
	if _prepared_load_fingerprint != _load_fingerprint(data):
		if not prepare_load(data): return false
	# All disk IO and validation were performed before other world state changes.
	progress = _prepared_state.duplicate(true)
	_prepared_load_fingerprint = ""
	_prepared_state = {}
	var rng_text: String = str(progress.get("rng_state", ""))
	if not rng_text.is_empty(): rng.state = int(rng_text)
	save_blocked = false
	_bonus_signature.clear()
	return true

func view(category: String, target_id: String) -> Dictionary:
	_sync_native_context()
	if not problem.is_empty(): return Core.fail("configuration", problem)
	var out: Dictionary = core.view(progress, world.card_draw_fusion.export_state(), int(world.gold), category, target_id)
	if core.native_mode and bool(out.get("ok",false)):
		if not _slot_views.has(target_id):_slot_views[target_id]=Slots.view(target_id)
		out.slot_definitions=_slot_views[target_id]
	if core.native_mode and out.get("ok",false):
		out.source_status_reference=preload("res://scripts/cards/native_awakening_status.gd").binding(core.definition(category,target_id))
		var collections: Variant=world.get("card_collections")
		if collections!=null and collections.has_method("snapshot"):
			out.collections=[]
			for row: Dictionary in collections.snapshot(category,target_id):
				if not row.requirements.any(func(req: Dictionary) -> bool:return bool(req.get("awakened",false))):continue
				row.bonus_options=[]
				for effect: Dictionary in row.effects:row.bonus_options.append(str(effect.get("label","")))
				out.collections.append(row)
			out.native_collection_rows=true
	if save_blocked and bool(out.get("ok", false)):
		out.can_feed = false
		out.can_awaken = false
		out["blocked_reason"] = "저장 보호 중 · 정상 저장을 다시 불러오세요"
	return out

## The catalog needs only this card's options. The transaction view also
## builds material and collection rows, so it stays out of this tap path.
func card_options(category: String, identity: String) -> Dictionary:
	if world==null or not problem.is_empty():return {}
	var row: Dictionary=core.definitions.get(category,{}).get(identity,{})
	if row.is_empty():return {}
	var awakened: bool=is_awakened(category,identity)
	return {"awakened":awakened,"preview":row.bonus_options.duplicate(),
		"applied":row.applied_options.duplicate() if awakened else [],"pending":row.pending_options.duplicate() if awakened else []}

func feed(category: String, target_id: String, materials: Dictionary) -> Dictionary:
	return _transact(category, target_id, materials, false)

func awaken(category: String, target_id: String) -> Dictionary:
	return _transact(category, target_id, {}, true)

func _transact(category: String, target_id: String, materials: Dictionary, is_attempt: bool) -> Dictionary:
	_sync_native_context()
	if _busy:
		return {"ok": false, "code": "busy", "error": "이전 각성 처리 중", "snapshot": view(category, target_id)}
	if save_blocked or not problem.is_empty():
		return {"ok": false, "code": "save_blocked", "error": "저장 보호 중 · 정상 저장을 다시 불러오세요", "snapshot": view(category, target_id)}
	_busy = true
	var before: Dictionary = export_state()
	var cards: Dictionary = world.card_draw_fusion.export_state()
	var staged_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	staged_rng.state = rng.state
	var result: Dictionary
	if is_attempt:
		# The temporary RNG is discarded on validation or persistence failure.
		result = core.prepare_awaken(before, cards, int(world.gold), category, target_id, staged_rng.randi_range(0, 9999))
	else:
		result = core.prepare_feed(before, cards, int(world.gold), category, target_id, materials)
	if not bool(result.get("ok", false)):
		_busy = false
		result["snapshot"] = view(category, target_id)
		return result
	var next: Dictionary = result.state
	next["rng_state"] = str(staged_rng.state)
	var override: Dictionary = {SAVE_KEY: next, "card_draw_fusion": result.card_state, "gold": result.gold}
	var error: Error = world._save_game(true, override)
	if error != OK:
		_busy = false
		return {"ok": false, "code": "save_failed", "error": "저장 실패 · 재료·아데나·각성 진행은 변경하지 않았습니다", "snapshot": view(category, target_id)}
	# No live mutation or result presentation occurs before this durable commit.
	world.card_draw_fusion.import_state(result.card_state)
	world.gold = int(result.gold)
	progress = next.duplicate(true)
	rng.state = staged_rng.state
	_bonus_signature.clear()
	_busy = false
	result.erase("state")
	result.erase("card_state")
	result.erase("gold")
	result["category"] = category
	result["target_id"] = target_id
	result["snapshot"] = view(category, target_id)
	return result

func is_awakened(category: String, record_or_id: Variant) -> bool:
	_sync_native_context()
	var identity: String = Cards.card_id(record_or_id) if record_or_id is Dictionary else str(record_or_id)
	if core.native_mode and not core.owned({"owned":world.card_draw_fusion.owned},category,identity):return false
	return core.awakened(progress, category, identity)

func collections_view() -> Array:
	return core.collection_views(progress, world.card_draw_fusion.export_state()) if world != null else []

## Inside a stat scope (world._stat_memo_begin: one hit, one HUD publish) the
## inputs below are compared once: cards, awakening and collections do not
## change in it. The extra slots also follow the buffs, the level and the
## clock, so their part is compared on every read.
const SCOPE_MARK := "option_awakening_checked"
var _bonus_subslots: Array = []
## Full comparisons (test counter).
var bonus_checks: int = 0

func _subslot_key(ownership: Dictionary) -> Array:
	var key: Array = []
	if not core.native_mode: return key
	var doll: String = str(progress.get(Subslot.FIELD, ""))
	var relic: String = str(progress.get(RelicSubslot.FIELD, ""))
	key.append(doll)
	key.append(relic)
	if not doll.is_empty() or not relic.is_empty():
		var level: int = int(_world_property("level", 0))
		var buffs: Dictionary = _world_property("active_skill_buffs", {})
		if not doll.is_empty():
			key.append(core.owned(ownership, "마법인형", doll))
			key.append(Subslot.unlocked(level, buffs, progress))
			key.append(_source_summon_time_active(SummonScroll.DOLL))
		if not relic.is_empty():
			key.append(core.owned(ownership, "성물", relic))
			key.append(RelicSubslot.unlocked(level, buffs, progress))
			key.append(not save_blocked and _source_summon_time_active(SummonScroll.RELIC))
	return key

func _ensure_bonus_cache() -> void:
	var depth: Variant = world.get("_stat_memo_depth") if world != null else null
	var scoped: bool = depth is int and depth > 0
	if scoped and world._stat_memo.has(SCOPE_MARK) and not _bonus_signature.is_empty() and problem.is_empty() \
		and _bonus_signature[0] == progress.get("revision", 0) and _subslot_key({"owned": world.card_draw_fusion.owned}) == _bonus_subslots: return
	bonus_checks += 1
	_sync_native_context()
	if world == null or not problem.is_empty():
		_bonus_records.clear()
		_totals.clear()
		_bonus_signature.clear()
		return
	var ownership: Dictionary = {"owned": world.card_draw_fusion.owned}
	# Only equipped cards, occupied extra slots and collection requirements
	# can affect these bonuses. Read their ownership directly on every check.
	var key: Array = [progress.get("revision", 0), core.native_mode, hash(core.source_server_context)]
	for category: String in Core.CATEGORIES:
		var record: Variant = world.equipped_catalog.get(category, {})
		var identity: String = Cards.card_id(record) if record is Dictionary else ""
		key.append(identity)
		key.append(not identity.is_empty() and core.owned(ownership, category, identity))
	_bonus_subslots = _subslot_key(ownership)
	key.append_array(_bonus_subslots)
	for collection: Dictionary in core.collections:
		for requirement: Dictionary in collection.requirements:
			key.append(core.owned(ownership, str(requirement.category), str(requirement.id)))
	if scoped: world._stat_memo[SCOPE_MARK] = true
	if key == _bonus_signature: return
	_bonus_signature = key
	_bonus_records.clear()
	_totals.clear()
	for category: String in Core.CATEGORIES:
		var record: Variant = world.equipped_catalog.get(category, {})
		if not record is Dictionary: continue
		var identity: String = Cards.card_id(record)
		if core.awakened(progress, category, identity) and core.owned(ownership,category,identity):
			_add_bonus(core.definition(category, identity).stats, category + ":" + identity)
	var subslot: Dictionary=subslot_view()
	if bool(subslot.get("active",false)):_add_bonus(subslot.effects.stats,"subslot11:"+str(subslot.identity))
	var relic: Dictionary=relic_subslot_view()
	if bool(relic.get("active",false)):_add_bonus(relic.effects.stats,"relic_subslot11:"+str(relic.identity))
	for collection: Dictionary in core.collection_views(progress, ownership):
		if bool(collection.completed): _add_bonus(collection.stats, "collection:" + str(collection.id))

func _add_bonus(stats: Dictionary, origin: String) -> void:
	var record: Dictionary = {"_option_awakening_bonus": true, "origin": origin}
	for key: String in stats:
		_totals[key] = float(_totals.get(key, 0.0)) + float(stats[key])
		if key == "moveSpeedPct": record["speedBonusPct"] = stats[key]
		elif core.native_mode and key in ["xp","hpPct"]:record[key]=float(stats[key])/100.0
		else: record[key] = stats[key]
	_bonus_records.append(record)

func bonus_records() -> Array[Dictionary]:
	_ensure_bonus_cache()
	return _bonus_records.duplicate(true)

func catalog_bonus(key: String) -> int:
	_ensure_bonus_cache()
	return int(_totals.get(key, 0))

func accuracy_bonus(style: String) -> int:
	return catalog_bonus({"melee": "meleeHit", "ranged": "rangedHit", "magic": "magicHit"}.get(style, ""))


func _sync_native_context() -> void:
	if not core.native_mode or world==null:return
	# A declared collection server profile wins; otherwise the offline KR world 1
	# profile the item, shop and map paths already use. An empty context made
	# every server-limited card (most 전설/신화/유일) report context_missing.
	core.source_server_context=ServerProfile.profile(world)

func native_collection_state() -> Dictionary:
	_sync_native_context()
	if not core.native_mode:return {}
	var result: Dictionary={"source_snapshot":"base508","kind":"BuffCardOptionAwakenGroup.SlotIndex1","bindings":core.native_collection_bindings(),"earned":{}}
	# An absent progress row is never awakened. Read the live, usually sparse
	# ledger on every call, including same-revision reloads and ownership loss.
	var cards: Dictionary=progress.get("cards",{})
	for category: String in Core.CATEGORIES:
		result.earned[category]={}
		var saved: Dictionary=cards.get(category,{})
		var definitions: Dictionary=core.definitions.get(category,{})
		for identity: String in saved:
			if not bool(saved[identity].get("awakened",false)):continue
			if not definitions.get(identity,{}).has("native_source"):continue
			if core.owned({"owned":world.card_draw_fusion.owned},category,identity):
				result.earned[category][identity]=true
	return result

func _world_property(name_value: String,fallback: Variant) -> Variant:
	if world==null:return fallback
	# get_property_list() on the host builds thousands of entries; this runs on
	# every stat read, so remember the host's property names per instance.
	if _world_property_owner!=world.get_instance_id() or _world_property_names.is_empty():
		_world_property_names.clear()
		for property: Dictionary in world.get_property_list():_world_property_names[str(property.name)]=true
		_world_property_owner=world.get_instance_id()
	if _world_property_names.has(name_value):return world.get(name_value)
	return fallback

## Playback and combat need only the currently admitted identity.
## An empty slot never needs the view's unlock metadata or source context.
func active_subslot_identity(relic: bool=false) -> String:
	if world==null or not core.native_mode:return ""
	var identity: String=str(progress.get(RelicSubslot.FIELD if relic else Subslot.FIELD,""))
	if identity.is_empty():return ""
	_sync_native_context()
	var rules: GDScript=RelicSubslot if relic else Subslot
	var state: Dictionary=rules.held(self,identity,int(_world_property("level",0)),_world_property("active_skill_buffs",{}))
	return identity if _subslot_active(identity,state,relic) else ""

func _subslot_active(identity: String,state: Dictionary,relic: bool) -> bool:
	var scroll_id: int=SummonScroll.RELIC if relic else SummonScroll.DOLL
	return not identity.is_empty() and bool(state.ok) and problem.is_empty() and (not relic or not save_blocked) and _source_summon_time_active(scroll_id)

func subslot_view(include_effects: bool=true) -> Dictionary:
	if world==null or not core.native_mode:return {"active":false,"identity":""}
	_sync_native_context()
	var identity: String=str(progress.get(Subslot.FIELD,""))
	var state: Dictionary=Subslot.held(self,identity,int(_world_property("level",0)),_world_property("active_skill_buffs",{}))
	var active: bool=_subslot_active(identity,state,false)
	return {"identity":identity,"active":active,"eligibility":state,"effects":Subslot.effects(self,identity) if active and include_effects else {},"unlocked":Subslot.unlocked(int(_world_property("level",0)),_world_property("active_skill_buffs",{}),progress)}
func select_subslot(identity: String) -> Dictionary:
	_sync_native_context()
	if _busy:return Core.fail("busy","이전 거래 처리 중")
	if save_blocked or not problem.is_empty() or not core.native_mode:return Core.fail("save_blocked","추가 인형 저장 보호 중")
	var available: Dictionary=Subslot.eligibility(self,identity,int(_world_property("level",0)),_world_property("active_skill_buffs",{}))
	if not available.ok:return available
	if str(progress.get(Subslot.FIELD,""))==identity and (identity.is_empty() or not summoned_card(false).is_empty()):return {"ok":true,"unchanged":true}
	_busy=true
	var next: Dictionary=export_state();next[Subslot.FIELD]=identity;next.revision=int(next.revision)+1
	if not _stage_summon_selection(next,SummonScroll.DOLL):
		_busy=false;return Core.fail("item_condition","현재 아이템 사용 조건에서 소환할 수 없습니다")
	var error: Error=_commit_secondary_summon(next)
	if error!=OK:_busy=false;return Core.fail("save_failed","저장 실패 · 기존 추가 인형 보존")
	_busy=false
	return {"ok":true,"snapshot":subslot_view()}

func use_native_unlock_item(item_name: String,selected_instance: String="") -> Dictionary:
	var selected_entry: Dictionary=world.item_instances.get(selected_instance,{})
	var selected_record: Dictionary=selected_entry.get("record",{})
	var raw: Dictionary=UnlockItem.source_row()
	if int(selected_record.get("source_item_class_id",0))!=UnlockItem.ITEM:
		var legacy_reward: bool=not raw.is_empty() and item_name=="[원본 보상] "+str(raw.get("Name",""))
		if not legacy_reward and not UnlockItem.matches_catalog_name(item_name,raw):return {"handled":false}
	if _busy:return {"handled":true,"ok":false,"code":"busy","error":"이전 아이템 사용 처리 중"}
	if save_blocked or not problem.is_empty() or not core.native_mode:return {"handled":true,"ok":false,"code":"save_blocked","error":"해금 저장 보호 중"}
	if not UnlockItem.source_rules_valid():return {"handled":true,"ok":false,"error":"새 원문 해금 규칙 연결 필요 · 아이템 보존"}
	if UnlockItem.unlocked(progress):return {"handled":true,"ok":false,"error":"이미 추가 인형 해금됨 · 아이템 보존"}
	if int(_world_property("level",0))<95:return {"handled":true,"ok":false,"error":"추가 인형 해금은 95레벨부터 가능합니다"}
	_busy=true
	var source: Dictionary=preload("res://scripts/cards/current523_option_combat_input.gd").session().subslot_unlock_item
	var archive: Dictionary=source.get("source_input_identity",{})
	var paid: Dictionary=CurrentMaterial.prepare_native_stack(world,raw,archive,item_name,selected_instance) \
		if selected_entry.has(CurrentMaterial.STACK.RECEIPT) else CurrentMaterial.prepare(world,raw,archive,source,selected_instance)
	if not paid.get("ok",false):_busy=false;paid.handled=true;return paid
	var next: Dictionary=export_state();next[UnlockItem.FIELD]=UnlockItem.marker();next.revision=int(next.revision)+1
	if not SummonScroll.spec(SummonScroll.DOLL).is_empty():
		next[SummonScroll.TIMERS[SummonScroll.DOLL]]=SummonScroll.timer(SummonScroll.DOLL,str(next.get(Subslot.FIELD,"")))
	var error: String=core.validate_state(next,{"owned":world.card_draw_fusion.owned})
	if not error.is_empty():_busy=false;return {"handled":true,"ok":false,"code":"invalid_state","error":error}
	var staged: Dictionary=paid.overrides.duplicate(true);staged[SAVE_KEY]=next
	if not CurrentMaterial.matches(world,paid,staged):_busy=false;return {"handled":true,"ok":false,"error":"선택 개체·사용 영수증 변경 · 아이템 보존"}
	var saved: Error=world._save_game(true,staged)
	if saved!=OK:
		_busy=false
		if world.has_method("failed_save_left_file_unchanged") and world.failed_save_left_file_unchanged():
			return {"handled":true,"ok":false,"code":"save_failed","error":"저장에 실패했습니다. 아이템은 그대로입니다."}
		save_blocked=true
		return {"handled":true,"ok":false,"code":"save_failed","error":"저장 결과 확인 필요 · 정상 저장 재접속 전 재시도 차단"}
	progress=next
	if not CurrentMaterial.publish(world,paid):
		save_blocked=true;_busy=false
		return {"handled":true,"ok":false,"committed":true,"outcome_uncertain":true,"error":"저장 후 영수증 채택 확인 필요 · 재접속 전 재시도 차단"}
	_bonus_signature.clear();world.set("equipment_records_dirty",true);_busy=false
	return {"handled":true,"ok":true,"consumed_item_class_id":UnlockItem.ITEM,"consumed_quantity":1,"consumed":paid.consumed,"message":"추가 인형 해금 완료"}

func active_source_status_references() -> Dictionary:
	var result: Dictionary={}
	var active: Dictionary=combat.active()
	for identity: String in active:
		var row: Dictionary=active[identity]
		var reference: Dictionary=preload("res://scripts/cards/native_awakening_status.gd").binding(row)
		if reference.ok:result[identity]=reference
	return result

func relic_subslot_view(include_effects: bool=true) -> Dictionary:
	if world==null or not core.native_mode:return {"active":false,"identity":"","unlocked":false}
	_sync_native_context()
	var identity: String=str(progress.get(RelicSubslot.FIELD,""))
	var state: Dictionary=RelicSubslot.held(self,identity,int(_world_property("level",0)),_world_property("active_skill_buffs",{}))
	var active: bool=_subslot_active(identity,state,true)
	return {"identity":identity,"active":active,"eligibility":state,"effects":RelicSubslot.effects(self,identity) if active and include_effects else {},"unlocked":RelicSubslot.unlocked(int(_world_property("level",0)),_world_property("active_skill_buffs",{}),progress)}

func select_relic_subslot(identity: String) -> Dictionary:
	_sync_native_context()
	if _busy:return Core.fail("busy","이전 거래 처리 중")
	if save_blocked or not problem.is_empty() or not core.native_mode:return Core.fail("save_blocked","추가 성물 저장 보호 중")
	var available: Dictionary=RelicSubslot.eligibility(self,identity,int(_world_property("level",0)),_world_property("active_skill_buffs",{}))
	if not available.ok:return available
	if str(progress.get(RelicSubslot.FIELD,""))==identity and (identity.is_empty() or not summoned_card(true).is_empty()):return {"ok":true,"unchanged":true}
	_busy=true
	var next: Dictionary=export_state();next[RelicSubslot.FIELD]=identity;next.revision=int(next.revision)+1
	if not _stage_summon_selection(next,SummonScroll.RELIC):
		_busy=false;return Core.fail("item_condition","현재 아이템 사용 조건에서 소환할 수 없습니다")
	var error: Error=_commit_secondary_summon(next)
	if error!=OK:_busy=false;return Core.fail("save_failed","저장 실패 · 기존 추가 성물 보존")
	_busy=false
	return {"ok":true,"snapshot":relic_subslot_view()}

func _stage_summon_selection(next: Dictionary,item_id: int) -> bool:
	var identity: String=str(next.get(SummonScroll.IDENTITIES[item_id],""))
	var timer_key: String=SummonScroll.TIMERS[item_id]
	var relic_slots_ready: bool=item_id==SummonScroll.RELIC and preload("res://scripts/cards/patch523_slot_data.gd").loaded_schema=="twilight.card-slots523.v2"
	if item_id==SummonScroll.RELIC and not relic_slots_ready and not next.has(timer_key):return true
	var rule: Dictionary={}
	if not identity.is_empty() and world.has_method("_item_locked") and not _available_source_scroll(item_id).is_empty():
		rule=SummonScroll.spec(item_id)
		if item_id==SummonScroll.RELIC and not rule.is_empty() and world.has_method("_patch523_item_allowed") and not world._patch523_item_allowed():return false
	# Direct selection in an unlocked doll slot can use the existing untimed
	# representation. An actual scroll still produces its normal timer.
	if item_id==SummonScroll.DOLL and rule.is_empty():
		next.erase(timer_key)
		return true
	if next.has(timer_key) or not rule.is_empty() or relic_slots_ready:
		next[timer_key]=SummonScroll.timer(item_id,identity,rule)
	return true

func _commit_secondary_summon(next: Dictionary) -> Error:
	if not core.validate_state(next,{"owned":world.card_draw_fusion.owned}).is_empty():return ERR_INVALID_DATA
	var staged: Dictionary={SAVE_KEY:next}
	if world.has_method("_option_awakening_vitals_for_state"):staged.merge(world._option_awakening_vitals_for_state(next))
	# Infinite scrolls and card selection change only this character's slot,
	# deadline and derived vitals. The authorized selection save has three keys.
	var error: Error=world._save_card_selection(true,staged) if world.has_method("_save_card_selection") else world._save_game(true,staged)
	if error!=OK:return error
	progress=next;_bonus_signature.clear();world.set("equipment_records_dirty",true)
	for key: String in ["hp","mp"]:
		if staged.has(key):world.set(key,staged[key])
	return OK

func _source_item_locks(item_name: String) -> Dictionary:
	var locks: Dictionary={}
	if not world.has_method("_item_locked"):return locks
	if world._item_locked(item_name):locks[item_name]=true
	for id: String in world.item_instances:
		if world._item_locked(item_name,id):locks[id]=true
	return locks

## The 마법인형 제작 코인 wallet (patch523_item_inventory.COIN_WALLETS[3252])
## is where every original 523 coin row and every dropped coin is owned
## (user decision 2026-12-08: one key per item). The 네메시스 card craft
## counts that wallet with any older receipted physical coins and pays from
## it. Returns the unlocked wallet balance that is not a physical entry's
## quantity under the same key.
const WALLET_COIN_ID: int=3252
func _coin_wallet_name() -> String:
	return preload("res://scripts/loot/patch523_item_inventory.gd").coin_wallet(WALLET_COIN_ID)
func _coin_wallet_free() -> int:
	var wallet: String=_coin_wallet_name()
	if wallet.is_empty() or (world.has_method("_item_locked") and world._item_locked(wallet)):return 0
	var balance: Variant=world.inventory.get(wallet,0)
	if not Supply.integer(balance):return 0
	var physical: int=0
	for uid: String in world.item_instances:
		var entry: Variant=world.item_instances[uid]
		if not entry is Dictionary or str(entry.get("name",""))!=wallet:continue
		var quantity: Variant=entry.get(Acquisition.QUANTITY,entry.get(Supply.QUANTITY,1))
		physical+=int(quantity) if Supply.integer(quantity) else int(balance)
	return maxi(0,int(balance)-physical)

func nemesis_craft_view() -> Dictionary:
	var available: int=Supply.available(world,3252)
	if not Supply.record(3252).is_empty():available+=_coin_wallet_free()
	if Supply.record(3252).is_empty():available=Acquisition.available_coins(world.inventory,world.item_instances,_source_item_locks(str(Acquisition.record(3252).get("name",""))))
	var allowed: bool=Acquisition.rules_valid() and Acquisition.time_available() and core.catalog["마법인형"].has(Acquisition.CARD) and not save_blocked and problem.is_empty()
	return {"available_coins":available,"required_coins":Acquisition.REQUIRED,"can_craft":Presentation.available(Presentation.CRAFT) and allowed and available>=Acquisition.REQUIRED,"save_blocked":save_blocked,"conditions_verified":allowed,"presentation":Presentation.capability(Presentation.CRAFT)}

func craft_nemesis() -> Dictionary:
	if not Presentation.available(Presentation.CRAFT):return Presentation.request(Presentation.CRAFT)
	if not Supply.record(3252).is_empty():return _craft_native_nemesis()
	if _busy:return Core.fail("busy","이전 거래 처리 중")
	if save_blocked or not problem.is_empty() or not core.catalog["마법인형"].has(Acquisition.CARD):return Core.fail("save_blocked","카드 제작 저장 보호 중")
	_busy=true
	var result: Dictionary=Acquisition.prepare_craft(world.inventory,world.item_instances,int(world.next_item_instance_id),_source_item_locks(str(Acquisition.record(3252).name)))
	if not result.ok:_busy=false;return result
	if world._save_game(true,{"inventory":result.inventory,"item_instances":result.item_instances,"next_item_instance_id":result.next_item_instance_id})!=OK:_busy=false;return Core.fail("save_failed","저장 실패 · 제작 재료와 결과 보존")
	world.inventory=result.inventory;world.item_instances=result.item_instances;world.next_item_instance_id=int(result.next_item_instance_id);_busy=false
	result.erase("inventory");result.erase("item_instances");result.erase("next_item_instance_id")
	return result

func use_nemesis_ticket(item_name: String,selected_instance: String="") -> Dictionary:
	if item_name!=str(Acquisition.record().get("name","")):return {"handled":false}
	if _busy:return {"handled":true,"ok":false,"error":"이전 거래 처리 중"}
	if save_blocked or not problem.is_empty() or not core.catalog["마법인형"].has(Acquisition.CARD):return {"handled":true,"ok":false,"error":"카드 획득 저장 보호 중"}
	_busy=true
	var result: Dictionary=Acquisition.prepare_ticket(world.inventory,world.item_instances,world.card_draw_fusion.export_state(),selected_instance,_source_item_locks(item_name))
	result.handled=true
	if not result.ok:_busy=false;return result
	if world._save_game(true,{"inventory":result.inventory,"item_instances":result.item_instances,"card_draw_fusion":result.card_state})!=OK:_busy=false;return {"handled":true,"ok":false,"code":"save_failed","error":"저장 실패 · 카드권과 보유 카드 보존"}
	world.inventory=result.inventory;world.item_instances=result.item_instances;world.card_draw_fusion.import_state(result.card_state);world.set("equipment_records_dirty",true);_bonus_signature.clear();_busy=false
	result.erase("inventory");result.erase("item_instances");result.erase("card_state")
	return result

func use_relic_reward_box(item_name: String,selected_instance: String="") -> Dictionary:
	if item_name!=str(RelicBox.record().get("name","")):return {"handled":false}
	if _busy:return {"handled":true,"ok":false,"code":"busy","error":"이전 거래 처리 중"}
	if save_blocked or not problem.is_empty():return {"handled":true,"ok":false,"code":"save_blocked","error":"각성 저장 보호 중 · 상자 보존"}
	if world.has_method("_item_locked") and world._item_locked(item_name):return {"handled":true,"ok":false,"code":"locked","error":"잠긴 상자는 사용할 수 없습니다"}
	var locks: Dictionary={}
	if world.has_method("_item_locked"):
		for id: String in world.item_instances:
			if world._item_locked(item_name,id):locks[id]=true
	_busy=true
	var result: Dictionary=RelicBox.prepare(world.inventory,world.item_instances,int(world.next_item_instance_id),selected_instance,locks)
	result.handled=true
	if not result.ok:_busy=false;return result
	var saved: Error=world._save_game(true,{"inventory":result.inventory,"item_instances":result.item_instances,"next_item_instance_id":result.next_item_instance_id})
	if saved!=OK:_busy=false;return {"handled":true,"ok":false,"code":"save_failed","error":"저장 실패 · 상자와 내용물 보존"}
	world.inventory=result.inventory;world.item_instances=result.item_instances;world.next_item_instance_id=int(result.next_item_instance_id)
	_busy=false
	result.erase("inventory");result.erase("item_instances");result.erase("next_item_instance_id")
	return result

func use_relic_unlock_item(item_name: String,selected_instance: String="") -> Dictionary:
	if item_name.is_empty() or item_name!=str(RelicUnlock.record().get("name","")):return {"handled":false}
	if _busy:return {"handled":true,"ok":false,"code":"busy","error":"이전 아이템 사용 처리 중"}
	if save_blocked or not problem.is_empty() or not core.native_mode:return {"handled":true,"ok":false,"code":"save_blocked","error":"해금 저장 보호 중"}
	if world.has_method("_item_locked") and world._item_locked(item_name):return {"handled":true,"ok":false,"code":"locked","error":"잠긴 해금 아이템은 사용할 수 없습니다"}
	var locks: Dictionary={}
	if world.has_method("_item_locked"):
		for key: String in world.item_instances:
			if world._item_locked(item_name,key):locks[key]=true
	if not selected_instance.is_empty():
		for key: String in world.item_instances:
			if key!=selected_instance:locks[key]=true
	_busy=true
	var result: Dictionary=RelicUnlock.prepare(export_state(),world.inventory,world.item_instances,int(_world_property("level",0)),locks)
	result.handled=true
	if not result.ok:_busy=false;return result
	var error: String=core.validate_state(result.state,{"owned":world.card_draw_fusion.owned})
	if not error.is_empty():_busy=false;return {"handled":true,"ok":false,"code":"invalid_state","error":error}
	var saved: Error=world._save_game(true,{SAVE_KEY:result.state,"inventory":result.inventory,"item_instances":result.item_instances})
	if saved!=OK:_busy=false;return {"handled":true,"ok":false,"code":"save_failed","error":"저장 실패 · 해금 아이템·기존 성물 해금 상태 보존"}
	world.inventory=result.inventory;world.item_instances=result.item_instances;progress=result.state
	_bonus_signature.clear();world.set("equipment_records_dirty",true);_busy=false
	result.erase("state");result.erase("inventory");result.erase("item_instances")
	return result

func source_visual_awakened(category: String,record: Dictionary) -> bool:
	# Preserve PR217's native aura API using this source-aware accepted ledger.
	# The canonical core guards source identity, ownership and server conditions.
	if world==null or record.get("source","")!="lineagem_base508":return false
	var identity: String=Cards.card_id(record)
	var canonical: Dictionary=core.catalog.get(category,{}).get(identity,{})
	if canonical.is_empty() or canonical.get("sourceId","")!=record.get("sourceId",""):return false
	if not preload("res://scripts/cards/native_awakening_status.gd").binding(core.definition(category,identity)).ok:return false
	return is_awakened(category,identity)

func source_subslot_visual_awakened(record: Dictionary) -> bool:
	if not source_visual_awakened("마법인형",record):return false
	var identity: String=Cards.card_id(record)
	if str(progress.get(Subslot.FIELD,""))!=identity:return false
	var condition: Dictionary=Subslot.held(self,identity,int(_world_property("level",0)),_world_property("active_skill_buffs",{}))
	if not condition.ok:return false
	var reference: Dictionary=preload("res://scripts/cards/native_awakening_status.gd").binding(core.definition("마법인형",identity))
	return reference.ok and Subslot.status_available(self,identity,int(reference.status_effect_id))

func source_relic_subslot_visual_awakened(record: Dictionary) -> bool:
	if not source_visual_awakened("성물",record):return false
	var identity: String=Cards.card_id(record)
	if str(progress.get(RelicSubslot.FIELD,""))!=identity:return false
	if not RelicSubslot.held(self,identity,int(_world_property("level",0)),_world_property("active_skill_buffs",{})).ok:return false
	var reference: Dictionary=preload("res://scripts/cards/native_awakening_status.gd").binding(core.definition("성물",identity))
	return reference.ok and RelicSubslot.status_available(self,identity,int(reference.status_effect_id))

func _craft_native_nemesis() -> Dictionary:
	if not Presentation.available(Presentation.CRAFT):return Presentation.request(Presentation.CRAFT)
	if _busy or save_blocked or not problem.is_empty():return Core.fail("save_blocked","각성 저장 보호 중")
	if not Acquisition.rules_valid() or not Acquisition.time_available() or not core.catalog["마법인형"].has(Acquisition.CARD):return Core.fail("source_rules","원본 제작 규칙·카드 연결 확인 필요")
	_busy=true
	var staged: Dictionary=stage_native_nemesis_craft()
	if not staged.get("ok",false):_busy=false;return staged
	if world._save_game(true,staged.payload)!=OK:_busy=false;return Core.fail("save_failed","저장 실패 · 제작 재료·결과 보존")
	Supply.publish(world,staged.payload);_busy=false
	return {"ok":true,"ticket_instance_id":staged.ticket_instance_id,"consumed_source_coins":Acquisition.REQUIRED}

## The craft's whole transaction, staged without any change to the world:
## {"ok", "payload" (inventory/item_instances[/quest_state] to save),
## "consumed", "ticket_instance_id"} or the refusal. Older receipted physical
## coins pay first, the rest comes from the 마법인형 제작 코인 wallet. The
## committing caller (_craft_native_nemesis) keeps the original-presentation
## gate (source_card_operation_presentation: intentionally unregistered).
func stage_native_nemesis_craft() -> Dictionary:
	var physical: int=mini(Supply.available(world,3252),Acquisition.REQUIRED)
	var from_wallet: int=Acquisition.REQUIRED-physical
	var wallet: String=_coin_wallet_name()
	if from_wallet>0 and (wallet.is_empty() or _coin_wallet_free()<from_wallet):return Core.fail("source_currency","마법인형 제작 코인 %d개 필요 · 보유 %d개" % [Acquisition.REQUIRED,physical+_coin_wallet_free()])
	var paid: Dictionary={"ok":true,"overrides":{"inventory":world.inventory.duplicate(true),"item_instances":world.item_instances.duplicate(true)},"consumed":[],"quest_step":{}}
	if physical>0:paid=Supply.prepare_debit(world,3252,physical)
	if not paid.get("ok",false):return Core.fail("source_currency",str(paid.get("error","원본 제작 코인 부족")))
	if from_wallet>0:
		var left: int=int(paid.overrides.inventory.get(wallet,0))-from_wallet
		if left<0:return Core.fail("source_currency","마법인형 제작 코인 지갑 잔량 확인 필요 · 재료 보존")
		if left==0:paid.overrides.inventory.erase(wallet)
		else:paid.overrides.inventory[wallet]=left
		paid.consumed.append({"item_class_id":3252,"quantity":from_wallet,"inventory_key":wallet,"origin":"coin_wallet"})
	var ticket: Dictionary=Supply.record(370562)
	var staged: Dictionary=Supply.stage_grant(ticket,1,paid.overrides.item_instances,{"kind":"card_craft","recipe_id":Acquisition.RECIPE,"inputs":paid.consumed})
	if ticket.is_empty() or not staged.get("ok",false):return Core.fail("source_rules","원본 카드권 정의 확인 필요")
	var next: Dictionary=paid.overrides;next.item_instances=staged.item_instances
	next.inventory[ticket.name]=int(next.inventory.get(ticket.name,0))+1
	if not Supply.matches_payload(world,paid,next):return Core.fail("source_receipt","원본 제작 코인의 선택 잔량·사용 영수증 불일치 · 재료 보존")
	return {"ok":true,"payload":next,"consumed":paid.consumed,"ticket_instance_id":staged.id}

func quickslot_item_supported(item_name: String, selected: String, record: Dictionary) -> bool:
	var id: int=int(record.get("source_item_class_id",0))
	if id==UnlockItem.ITEM:
		return (not selected.is_empty() or UnlockItem.exact(record)) and UnlockItem.source_rules_valid()
	if SummonScroll.TIMERS.has(id):return source_scroll_supported(item_name,id,selected)
	if not id in AWAKENING_ITEM_IDS or selected.is_empty():return false
	return Supply.proof(world,selected,id).get("ok",false)

func use_source_awakening_item(item_name: String,selected: String="") -> Dictionary:
	var physical_id: String=selected;var item_id: int=0
	var possible: Variant=[selected] if not selected.is_empty() else world.item_instances
	for uid: String in possible:
		var physical: Dictionary=world.item_instances.get(uid,{})
		if physical.get("name")!=item_name:continue
		var candidate: int=int(physical.get("record",{}).get("source_item_class_id",0))
		if candidate not in AWAKENING_ITEM_IDS:continue
		if SummonScroll.TIMERS.has(candidate):
			if not _owns_summon_scroll(candidate,uid):continue
			if selected.is_empty() and (world._item_locked(item_name,uid) or world._item_locked(item_name)):continue
		elif not Supply.proof(world,uid,candidate).get("ok",false):continue
		physical_id=uid;item_id=candidate;break
	if item_id==0:
		var named: Dictionary=world._find_catalog_item_record(item_name)
		var id: int=int(named.get("source_item_class_id",0))
		if id==SummonScroll.DOLL or (id in AWAKENING_ITEM_IDS and not Supply.definition(id).is_empty()):
			return {"handled":true,"ok":false,"error":"원본 소지·지급 증명이 필요합니다 · 아이템 보존"}
		return {"handled":false}
	if _busy or save_blocked or not problem.is_empty():return {"handled":true,"ok":false,"error":"각성 저장 보호 중 · 원본 보유 보존"}
	if world.has_method("_patch523_item_allowed") and not world._patch523_item_allowed():return {"handled":true,"ok":false,"error":"현재 원본 아이템 사용 조건을 만족하지 않습니다"}
	if SummonScroll.TIMERS.has(item_id):return _use_source_summon_scroll(item_id,physical_id)
	if Supply.record(item_id).is_empty():return {"handled":false}
	if item_id==346921 and not RelicBox.rules_valid():return {"handled":true,"ok":false,"error":"상자 원본 연결 확인 필요"}
	if item_id==365748 and (not RelicUnlock.source_rules_valid() or RelicUnlock.unlocked(progress)):return {"handled":true,"ok":false,"error":"원본 해금 조건 확인 필요 또는 이미 해금됨 · 아이템 보존"}
	if item_id==370562 and (not Acquisition.rules_valid() or not core.catalog["마법인형"].has(Acquisition.CARD)):return {"handled":true,"ok":false,"error":"원본 카드권 연결 확인 필요"}
	_busy=true
	var paid: Dictionary=Supply.prepare_debit(world,item_id,1,physical_id)
	if not paid.get("ok",false):_busy=false;return {"handled":true,"ok":false,"error":paid.get("error","원본 소비 증명 확인 필요")}
	var staged: Dictionary=paid.overrides;var next: Dictionary=export_state();var cards: Dictionary=world.card_draw_fusion.export_state()
	if item_id==346921:
		for id: int in [365748,365758]:
			var reward: Dictionary=Supply.record(id)
			var awarded: Dictionary=Supply.stage_grant(reward,1,staged.item_instances,{"kind":"source_box","source_item_id":346921,"lucky_bag_id":81612,"consumed":paid.consumed})
			if reward.is_empty() or not awarded.get("ok",false):_busy=false;return {"handled":true,"ok":false,"error":"상자 출력 원본 정의 확인 필요 · 상자 보존"}
			staged.item_instances=awarded.item_instances;staged.inventory[reward.name]=int(staged.inventory.get(reward.name,0))+1
	elif item_id==365748:
		next[RelicUnlock.FIELD]=RelicUnlock.marker();next.revision=int(next.revision)+1;next[RELIC_SUMMON_TIME]={"schema":1,"item_class_id":365758,"identity":"","slot_index":11,"expires_utc":0};staged[SAVE_KEY]=next
	elif item_id==370562:
		if cards.owned["마법인형"].get(Acquisition.CARD,false)==true:
			var amount: Variant=cards.spare["마법인형"].get(Acquisition.CARD,0)
			if not Supply.integer(amount) or int(amount)>=1000000:_busy=false;return {"handled":true,"ok":false,"error":"중복 카드 수량 확인 필요 · 카드권 보존"}
			cards.spare["마법인형"][Acquisition.CARD]=int(amount)+1
		else:
			cards.owned["마법인형"][Acquisition.CARD]=true
			Cards.mark_acquisition_confirmation(cards.pending_acquisition_confirmation,"마법인형",Acquisition.CARD,str(world.card_draw_fusion.known_ids.get("마법인형",{}).get(Acquisition.CARD,"")),25152)
		staged.card_draw_fusion=cards
	if not Supply.matches_payload(world,paid,staged):_busy=false;return {"handled":true,"ok":false,"error":"원본 선택 아이템의 물리 잔량·최종 사용 영수증 불일치 · 보유 보존"}
	if world._save_game(true,staged)!=OK:_busy=false;return {"handled":true,"ok":false,"error":"저장 실패 · 원본 아이템·카드·해금·지급 영수증 보존"}
	Supply.publish(world,staged)
	if staged.has(SAVE_KEY):progress=next;_bonus_signature.clear();world.set("equipment_records_dirty",true)
	if item_id==370562:world.card_draw_fusion.import_state(cards)
	_busy=false
	return {"handled":true,"ok":true,"item_class_id":item_id,"message":"원본 상자 보상 각 1개 획득" if item_id==346921 else ("추가 성물 해금 완료" if item_id==365748 else "네메시스 카드 1장 획득")}

const RELIC_SUMMON_TIME: String="native_relic_summon_time"
var _last_active_summon_timers: int=-1

func _source_summon_time_active(item_id: int) -> bool:
	var key: String=SummonScroll.TIMERS[item_id]
	if not progress.has(key):return true # Preserve pre-existing untimed saves.
	var timer: Variant=progress[key]
	# Save validation enforces slot metadata. The live read also accepts the
	# older in-memory relic timer representation used by the visual owner.
	return timer is Dictionary and timer.get("schema")==1 and timer.get("item_class_id")==item_id \
		and timer.get("identity")==progress.get(SummonScroll.IDENTITIES[item_id],"") \
		and Supply.integer(timer.get("expires_utc")) and int(timer.expires_utc)>int(Time.get_unix_time_from_system())

## The registered extra card while its summon time lasts, else "": the same card
## can then be summoned again.
func summoned_card(relic: bool) -> String:
	var item_id: int=SummonScroll.RELIC if relic else SummonScroll.DOLL
	return str(progress.get(SummonScroll.IDENTITIES[item_id],"")) if _source_summon_time_active(item_id) else ""

func _active_summon_timers() -> int:
	return int(_source_summon_time_active(SummonScroll.DOLL)) | (int(_source_summon_time_active(SummonScroll.RELIC)) << 1)

func refresh_summon_timers() -> void:
	var active: int=_active_summon_timers()
	if active==_last_active_summon_timers:return
	# The first look after the start: both still run, so they did in every read before it.
	if _last_active_summon_timers==-1 and active==3:_last_active_summon_timers=active;return
	var expired: bool=active!=3 and (active & _last_active_summon_timers)!=_last_active_summon_timers
	_last_active_summon_timers=active;_bonus_signature.clear();world._invalidate_equipment_static()
	if expired:
		world.hp=mini(world.hp,world._effective_max_hp());world.mp=mini(world.mp,world._effective_max_mp())
		world._request_deferred_save()
		world.call_deferred("_update_hud", "option_awakening_runtime.refresh_summon_timers")

func _use_source_summon_scroll(item_id: int,physical_id: String) -> Dictionary:
	if physical_id.is_empty() or _available_source_scroll(item_id,"",physical_id).is_empty():
		return {"handled":true,"ok":false,"error":"소환 주문서 소지·잠금 확인 필요"}
	var rule: Dictionary=SummonScroll.spec(item_id)
	var label: String="추가 마법인형" if item_id==SummonScroll.DOLL else "추가 성물"
	var identity: String=str(progress.get(SummonScroll.IDENTITIES[item_id],""))
	_sync_native_context()
	var rules: GDScript=Subslot if item_id==SummonScroll.DOLL else RelicSubslot
	var allowed: Dictionary=rules.eligibility(self,identity,int(_world_property("level",0)),_world_property("active_skill_buffs",{}))
	if identity.is_empty() or rule.is_empty() or not allowed.get("ok",false):
		return {"handled":true,"ok":false,"error":allowed.error if allowed.get("code","") in ["same_card","same_grade","same_card_grade"] else "%s 선택과 원본 소환 조건을 확인하세요" % label}
	var next: Dictionary=export_state()
	next.revision=int(next.revision)+1
	next[SummonScroll.TIMERS[item_id]]=SummonScroll.timer(item_id,identity,rule)
	# InfiniteAmount=1 keeps the exact physical record and its original receipt.
	_busy=true
	var saved: Error=_commit_secondary_summon(next)
	_busy=false
	if saved!=OK:return {"handled":true,"ok":false,"error":"저장 실패 · 소환 시간·주문서 보존"}
	return {"handled":true,"ok":true,"item_class_id":item_id,"message":"%s 30분 소환" % label}

func _owns_summon_scroll(item_id: int,uid: String) -> bool:
	if item_id==SummonScroll.DOLL:
		# Halphas' box already issued this as a normal original stack before it
		# had a use owner. Keep the same UID, quantity and receipt on that save.
		var held: Dictionary=CurrentMaterial.STACK.proof(world,uid)
		if held.is_empty() or held.record.get("source_item_class_id")!=item_id or held.record.get("source_bless_raw")!=1:return false
		return CurrentMaterial.STACK.can_supply(held.record,world.inventory,world.item_instances)
	return Supply.proof(world,uid,item_id).get("ok",false)

func _available_source_scroll(item_id: int,item_name: String="",selected: String="") -> String:
	if item_id==SummonScroll.RELIC and Supply.available(world,item_id)<1:return ""
	var possible: Variant=[selected] if not selected.is_empty() else world.item_instances
	for uid: String in possible:
		var entry: Dictionary=world.item_instances.get(uid,{})
		if entry.get("record",{}).get("source_item_class_id")!=item_id or (not item_name.is_empty() and entry.get("name")!=item_name):continue
		if world._item_locked(str(entry.name),uid) or world._item_locked(str(entry.name)):continue
		if _owns_summon_scroll(item_id,uid):return uid
	return ""

func source_scroll_supported(item_name: String,item_id: int=SummonScroll.RELIC,selected: String="") -> bool:
	return not item_name.is_empty() and not SummonScroll.spec(item_id).is_empty() and not _available_source_scroll(item_id,item_name,selected).is_empty()

func source_scroll_auto_ready(item_name: String,item_id: int=SummonScroll.RELIC,selected: String="") -> bool:
	var identity: String=str(progress.get(SummonScroll.IDENTITIES.get(item_id,""),""))
	if identity.is_empty():return false
	var timer: Variant=progress.get(SummonScroll.TIMERS[item_id])
	if not timer is Dictionary:return false # Preserve old untimed saves.
	var rule: Dictionary=SummonScroll.spec(item_id)
	if rule.is_empty() or not Supply.integer(timer.get("expires_utc")) or float(timer.expires_utc)-Time.get_unix_time_from_system()>float(rule.overlap_ms)/1000.0:return false
	return source_scroll_supported(item_name,item_id,selected)
