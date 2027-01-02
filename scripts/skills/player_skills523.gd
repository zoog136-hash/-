extends RefCounted
## Optional exact-ID 523 evidence adapter. Original bytes live in a private pack.
## An optional labelled numeric distance policy preserves the existing engine.
## CastDelay = own reuse delay in ms (user decision 2026-11-12). Proc timing,
## AC and hit/damage formulae are not inferred here.
const BINDINGS_PATH := "res://data/skills/player_skills523_bindings.json"
const DISTANCE_INPUT_POLICY_PATH := "res://data/skills/current523_distance_input_policy.json"
const SOURCE_SHA := "d5192c3c735ff95c6b181bf2d4d77448d8b562fdb28dbd43f897fa4eae1f4832"
const MAX_BYTES := 16 * 1024 * 1024
const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const PROFILE_BAKE := "player_original_profiles523"
const SOURCE_SPELLS = preload("res://scripts/resources/current523_spell_data.gd")
const SOURCE_BONUSES = preload("res://scripts/resources/current523_bonus_data.gd")
const SOURCE_BUFFS = preload("res://scripts/resources/current523_buff_data.gd")
const SOURCE_ELEMENT_CHANNELS = {"None":"physical","Fire":"fire","Water":"water","Air":"wind","Earth":"earth","Light":"holy","Dark":"dark"}
const RELIC_SOURCE_INPUT = preload("res://scripts/resources/current523_relic_spell_input.gd")
const SPELL_MOVE = preload("res://scripts/skills/spell_move523.gd")
const ELVEN_GRAVITY = preload("res://scripts/skills/elven_gravity523.gd")
const CLAN_BOOK = preload("res://scripts/skills/clan_book_spells523.gd")
const CLASS_EXTRAS = preload("res://scripts/skills/class_extra_rows523.gd")
const AREA_BUNDLE = preload("res://scripts/skills/area_bundle523.gd")
# Exact ordered node lists from build_player_skills523.py. No composition-node
# traversal or unreviewed recursive expansion is performed by the reader.
const REVIEWED_EXECUTION_GRAPHS := {
	2:[],2312:[],332:[],29142:[],17324:[],
	98871:[99181,99231],350:[119642,120712],34822:[],
	29092:[122982,122992],69581:[70961,107343,107963,71001]}
const SOURCE_RECOVERY_ROOTS := [54703,35443,69601,95662]
# Explicitly reviewed self conversions. Host learned=1 means ownership, never
# native SpellLevel=1; only the unconditional MinSpellLevel=0 value is applied.
const BASE_MP_CONVERSIONS := [349, 18304]
# Explicit existing inventory spellings, reviewed against the current catalog.
# These are host compatibility aliases, never a native/Inven numeric ID join.
const HOST_MATERIAL_ALIASES := {
	"마력의 돌":["마력의 돌 (각인)"], "정령옥":["정령옥 (각인)"],
	"흑요석":["흑요석 (각인)"], "정제석":["정제석 (각인)"],
	"인장석":["인장석 (각인)"], "번개석":["번개석 (각인)"], "신성석":["신성석 (각인)"],
	# NPC 상점의 원본 재료 상품은 각인 스택으로 들어옵니다(예: 혈정석 → 혈정석 (각인)).
	"혈정석":["혈정석 (각인)"], "영혼석":["영혼석 (각인)"], "흑마법 결정체":["흑마법 결정체 (각인)"],
	# 에테르 결정체 has no older catalog row: the merchant hands out the original
	# record's own name (ItemClass 289412, the bound native material).
	"에테르 결정체":["에테르 결정체 (각인)", "에테르 결정체 (각인) · 원본#289412"]}
## The open profiles. After world entry those of the other classes are put away
## as bytes (share_profile_values_step); read one with profile_of(), its
## SpellClass row with row_of().
var profiles: Dictionary = {}
## id -> [unpacked size, zstd bytes, the SpellClass row], kept when it is opened.
var _folded: Dictionary = {}
## Skills to put away (skill_catalog.share_profiles_step).
var fold_ids: Dictionary = {}
## The first reader, for a staged one (spell_stages523.staged).
var plain: RefCounted

func profile_of(id: String) -> Dictionary:
	var open: Variant = profiles.get(id)
	if open is Dictionary: return open
	if not _folded.has(id): return {}
	profiles[id] = STAGES._profile(plain.profile_of(id), stages) if plain != null else _unfolded(id)
	return profiles[id]

## profile_of() for one look: a profile put away stays put away.
func glance(id: String) -> Dictionary:
	if profiles.has(id) or not _folded.has(id): return profile_of(id)
	return STAGES._profile(_unfolded(id), stages) if plain != null else _unfolded(id)

func _unfolded(id: String) -> Dictionary:
	var held: Array = _folded[id]
	var profile: Dictionary = {"row":held[2]}
	profile.merge(bytes_to_var((held[1] as PackedByteArray).decompress(held[0], FileAccess.COMPRESSION_ZSTD)))
	_lock(profile)
	return profile

func row_of(id: String) -> Dictionary:
	var open: Variant = profiles.get(id)
	if open is Dictionary: return open.get("row", {})
	return _folded[id][2] if _folded.has(id) else {}

func has_profile(id: String) -> bool:
	return profiles.has(id) or _folded.has(id)

func profile_count() -> int:
	var count: int = profiles.size()
	for id: String in _folded: count += int(not profiles.has(id))
	return count

## The profile's first key is its row; the other keys follow in their order.
func _fold(id: String, staged: RefCounted) -> void:
	var profile: Dictionary = profiles[id]
	if not profile.get("row") is Dictionary or profile.keys()[0] != "row": return
	var rest: Dictionary = profile.duplicate()
	rest.erase("row")
	var bytes: PackedByteArray = var_to_bytes(rest)
	_lock(profile.row)
	# slice: compress() leaves the room of the unpacked size behind.
	_folded[id] = [bytes.size(), bytes.compress(FileAccess.COMPRESSION_ZSTD).slice(0), profile.row]
	profiles.erase(id)
	if staged != null and staged != self: staged.profiles.erase(id)

static func _lock(value: Variant) -> void:
	if value.is_read_only(): return
	for child: Variant in (value.values() if value is Dictionary else value):
		if child is Dictionary or child is Array: _lock(child)
	value.make_read_only()

## Enhancement stages whose rows this reader hands on as base rows
## (spell_stages523.staged); empty on the catalog's first reader.
const STAGES = preload("res://scripts/skills/spell_stages523.gd")
var stages: Dictionary = {}
func _staged_rows(kind: String, id: int, rows: Array) -> Array:
	return rows if stages.is_empty() else STAGES.at_stage(rows, int(stages[kind].get(id, 0)))
## Equal sub-values of the adopted profiles (the same original buff, bonus and
## row Dictionaries repeated across skills) are shared once after world entry
## (performance, 2026-12-10: ~12.8 MB of 441 profiles). Content is unchanged;
## profiles are read-only after adoption. It runs a few profiles per frame from
## the skill tick instead of ~170 ms at once during boot.
const SHARED_VALUES = preload("res://scripts/resources/shared_values.gd")
const SHARE_BUDGET_USEC := 2000
var _share_pending: PackedStringArray = PackedStringArray()
var _share_pool: Dictionary = {}
var bindings: Dictionary = {}:
	set(value):
		bindings = value
		_binding_order.clear()
		for id: String in value.get("skills", {}):
			_binding_order[id] = _binding_order.size()
		_source_transforms_generation = -1
		_transform_candidates = null
		_skill_transforms.clear()
		_spell_records.clear()
var revision: int = 0
var last_error: String = ""
var active_sha256: String = ""
var source_mode: String = ""
var source_identity: Dictionary = {}
var source_fallback_status: Dictionary = {}
var _elven_gravity_profile: Dictionary = {}
## SpellClass ID -> original profile of the source-built 혈맹 상인 book spells.
var _clan_book_profiles: Dictionary = {}
## Materials whose original item is held (e.g. TestItem=true); never spent.
var material_holds: Dictionary = {}
var relic_source_input_status: Dictionary = {}
var estimated_rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/estimated_nodes523.json")).get("records", {})
var recovery_rules = preload("res://scripts/skills/recovery_rules523.gd").new()
var progression_rules = preload("res://scripts/skills/progression_rules523.gd").new()

## This source-only entry leaves the pinned compiled spell-pack bindings intact.
func elven_gravity_record() -> Dictionary:
	_elven_gravity_profile.clear()
	if SOURCE_ROWS.identity().get("source_sha256") != SOURCE_SHA: return {}
	var profile: Dictionary = _source_profile(ELVEN_GRAVITY.SPELL).get("profile", {})
	var record: Dictionary = ELVEN_GRAVITY.record(profile)
	if not record.is_empty(): _elven_gravity_profile = profile
	return record


func elven_gravity_book(spec: Dictionary) -> Dictionary:
	if spec.get("source_item_class_id") != ELVEN_GRAVITY.BOOK or spec.get("card_id") != ELVEN_GRAVITY.CARD \
			or spec.get("spell_class_id") != ELVEN_GRAVITY.SPELL or _elven_gravity_profile.is_empty(): return {}
	var profile: Dictionary = _elven_gravity_profile
	# The item projection includes the joined Class row in the learn limit.
	var learn: Dictionary = profile.learn_limits[0].duplicate()
	learn["class"] = SOURCE_ROWS.row("Class", int(learn.ClassID))
	if spec.get("source_spell_row_json") != profile.row_json or spec.get("source_spell_row_sha256") != str(profile.row_json).sha256_text() \
			or spec.get("source_spell_class") != profile.row or spec.get("source_learn_limits") != [learn] \
			or not spec.get("source_tutorial_learn_limits", []).is_empty(): return {}
	return {"local_skill_id":ELVEN_GRAVITY.SKILL, "profile":profile, "held_source_passive":true}


## 혈맹 상인 book spells (clan_book_spells523: 글로잉 오라 1·2·3단계, 셋팅 업),
## built from their own original rows; like elven gravity this leaves the
## pinned compiled spell-pack bindings intact. Rows are read once per configure.
func clan_book_records() -> Array[Dictionary]:
	_clan_book_profiles.clear()
	var result: Array[Dictionary] = []
	if SOURCE_ROWS.identity().get("source_sha256") != SOURCE_SHA: return result
	var class_ids: Variant = bindings.get("class_ids", {})
	if not class_ids is Dictionary or (class_ids as Dictionary).is_empty(): return result
	for spell: int in CLAN_BOOK.SPELLS:
		var profile: Dictionary = _source_profile(spell).get("profile", {})
		var record: Dictionary = CLAN_BOOK.record(profile, class_ids)
		if record.is_empty(): continue
		# Only what the book match reads is kept (memory: the BuffBonus
		# evidence lives on in the record's own rows).
		_clan_book_profiles[spell] = {"row":profile.row, "row_json":profile.row_json, "learn_limits":profile.learn_limits}
		result.append(record)
	return result


## The source-built skill an original book of one of those spells teaches: the
## book's own SpellClass row, row SHA and joined learn limits must be the rows
## the skill was built from.
func source_built_book(spec: Dictionary) -> Dictionary:
	var spell: int = int(spec.get("spell_class_id", -1)) if _source_integer(spec.get("spell_class_id")) else -1
	if not _clan_book_profiles.has(spell): return {}
	var profile: Dictionary = _clan_book_profiles[spell]
	var learn: Array = []
	for limit: Dictionary in profile.learn_limits:
		var joined: Dictionary = limit.duplicate()
		joined["class"] = SOURCE_ROWS.row("Class", int(limit.ClassID))
		learn.append(joined)
	if spec.get("source_spell_row_json") != profile.row_json or spec.get("source_spell_row_sha256") != str(profile.row_json).sha256_text() \
			or spec.get("source_spell_class") != profile.row or spec.get("source_learn_limits") != learn \
			or not spec.get("source_tutorial_learn_limits", []).is_empty(): return {}
	return {"local_skill_id":CLAN_BOOK.skill_id(spell), "profile":profile, "held_source_passive":true}


func set_progression_setting(id: String, key: String, value: float) -> bool:
	if not progression_rules.update_setting(id,key,value):return false
	revision+=1
	return true

func set_recovery_setting(id: String, key: String, value: float) -> bool:
	if not recovery_rules.update_setting(id,key,value): return false
	revision += 1
	return true

func estimated_rule(id: String) -> Dictionary:
	var rule: Dictionary = estimated_rules.get(id, {})
	var profile: Dictionary = profile_of(id)
	if rule.is_empty() or profile.is_empty(): return {}
	if int(profile.row.ID) != int(rule.spell_id) or int(profile.row.SpellCompositionNode) != int(rule.composition): return {}
	return rule

func prepare_estimate(record: Dictionary) -> void:
	var rule := estimated_rule(str(record.get("id", "")))
	if rule.is_empty(): return
	# The user explicitly authorized local estimates for these eight references.
	# Mutate the existing dictionary so roster/UI/save identities remain shared.
	var runtime: Dictionary = rule.runtime.duplicate(true)
	var summary: String = _estimate_rows(rule, runtime)
	record.merge(runtime, true)
	record["estimated523"] = {"composition":rule.composition,"kind":rule.kind,"summary":summary,"fields":rule.estimated_fields.duplicate()}
	record["desc"] = summary
	if bool(rule.new_reference_runtime):
		var native_class := int(bindings.class_ids.get(str(record["class"]), -1))
		for limit: Dictionary in profile_of(str(record.id)).learn_limits:
			if int(limit.ClassID) == native_class and not bool(limit.IsTutorialSpell): record["minimum_level"] = int(limit.CharacterMinLevel)
		record["design_provenance"] = {}
		for key: String in runtime: record.design_provenance[key] = {"value":record[key],"status":"local_design","basis":"사용자 승인 · 누적523 8종 추정 구현"}
	# Feed known native costs into the existing book/material UI as well as cast.
	record.merge(apply_to(record.duplicate(true), str(record["class"]), false), true)

## The spell that a condition node (SpellCompositionNode 1072, 1132, 1142) runs
## as the skill's effect: 썬더 그랩 122872, with 임팩트 learned 64961; 브레스 스턴
## 123682; 아수라 123542. "effect_spell523" names it, in estimated_nodes523.json
## or in the upgrade's patch; its own rows give the range, the damage, the
## control and the debuff. Cost, reuse and learning stay with the skill's row.
## Its Success / FailChangeSpellClassID, "체인 그랩" (66753 of 브레스 스턴, 64911
## and 124072 of 썬더 그랩(임팩트)), open as the follow-up stage.
## 나이트메어 66211 -> 101811 (single target): SpellAttackMultiple attacks of the
## weapon at the scale of its BuffClass 68791 (InvokeOption 10481, after the
## reduction), each that lands returning AttackDrainHP. The modes 101801 (spread)
## and off are the player's setting of the original, which this game has not.
const NIGHTMARE := "lmref_ed5b82212a7ef89b"
func _night_strikes(record: Dictionary) -> void:
	var spell_id: int = int(REFERENCE_SOURCE_EFFECTS[NIGHTMARE])
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", spell_id)
	var hits: int = _spell_value(spell_id, "SpellAttackMultiple")
	if row.is_empty() or hits <= 0: return
	var scale: float = 1.0
	var drain: int = 0
	for entry: Dictionary in buff_data(_spell_value(spell_id, "BuffClassID")).get("bonuses", []):
		if int(entry.link.get("MinSpellLevel", 0)) != 0: continue
		match str(entry.type.get("Name", "")):
			"InvokeOption": scale = float(SOURCE_ROWS.row("InvokeOption", int(entry.bonus.BonusApplicationTargetID)).get("Param1", 1000000)) / 1000000.0
			"AttackDrainHP": drain = int(entry.bonus.Value)
	record.merge({"hits":hits, "power":0, "source523_weapon_based":true, "after_reduction_scale":scale, "hit_heal523":drain,
		"cooldown":float(row.CastDelay) / 1000.0, "range":float(row.CastRange) * 32.0, "source523_effect_row":row}, true)
	for field: String in ["desc", "runtime_desc"]: record[field] = "대상 하나를 무기 공격으로 %d번 연속 타격합니다. 한 번의 피해는 무기 공격의 %.0f%%이고, 적중할 때마다 HP %d을 회복합니다." % [hits, scale * 100.0, drain]

func apply_effect_spell(record: Dictionary) -> void:
	if str(record.get("id", "")) == NIGHTMARE: _night_strikes(record)
	var spell_id: int = int(record.get("effect_spell523", 0))
	if spell_id <= 0 or not record.has("estimated523") or not str(record.get("source523_block_reason", "")).is_empty(): return
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", spell_id)
	if row.is_empty() or row.get("TestSpell") != false: return
	var text: String = ""
	if str(record.get("mode", "")) == "buff":
		var area: Dictionary = AREA_BUNDLE.users_area(self, row)
		if area.is_empty(): return
		record["approx_pc_area_after_buff"] = area
		text = str(area.text)
	else:
		var child: Dictionary = follow_chain(spell_id, 0, {})
		if child.has("reason"): return
		for key: String in STATUS_FIELDS: record.erase(key)
		record["power"] = 0
		_replace_hit(record, child, "status", row, {})
		(record.debuff as Dictionary).merge(AREA_BUNDLE.user_rows(self, int(record.source_debuff.buff_id)), true)
		if _spell_value(spell_id, "IgnoreAttackResult") == 1: record["ignore_attack_result"] = true
		_apply_changes(record, spell_id)
		if int(row.get("CastRange", 0)) > 0: record["range"] = float(row.CastRange) * 32.0
		text = AREA_BUNDLE.debuff_text(record, float(record.status_chance), record.duration_bounds, record.debuff)
		var grab: Array = record.get("stages523", {}).get("fail", [])
		if not grab.is_empty(): text += ". 성공하면(실패해도 %d%%) %.0f초 안에 다시 누르면 대상을 앞으로 끌어옵니다" % [roundi(float(grab[1]) * 100.0), float(SOURCE_ROWS.row("SpellClass", int(grab[0])).get("CastDelay", 0)) / 1000.0]
	if has_effect_sprite(row): record["source523_effect_row"] = row
	record["desc"] = "%s %s" % [str(record.estimated523.summary), text]
	record.estimated523["summary"] = record.desc
	if record.get("source523", {}).has("estimated"): record.source523.estimated["summary"] = record.desc

## 추정: the spell a composition node picks is not in the tables, so its damage
## and status are read from another original spell of the same effect
## ("effect_spell": 엘리멘탈 스턴 45192 -> 45302, its copy for 매직 미러, the same
## BuffClass 59742). Cost, reuse and range stay the record's own. Base step only.
## Like 119862, the guardian's 엘리멘탈 스턴, it rolls the row's chance alone: the
## damage always lands and no magic hit roll stands before the stun.
## Without the original rows the rule's own numbers stay. Returns the summary.
func _estimate_rows(rule: Dictionary, runtime: Dictionary) -> String:
	var spell_id: int = int(rule.get("effect_spell", 0))
	if spell_id <= 0 or SOURCE_ROWS.not_installed(): return str(rule.summary)
	var child: Dictionary = original_status_child(spell_id)
	var damage: Dictionary = original_damage_values(spell_id)
	if not child.has("status_level_step") or damage.is_empty(): return str(rule.summary)
	_write_status(runtime, child, child.modifiers.duplicate())
	runtime["power"] = int(damage.base)
	runtime["source_damage_dice"] = {"number":int(damage.number), "sides":int(damage.sides), "spell_id":spell_id, "damage_spell_id":int(damage.spell_id)}
	runtime["source_hit_chance"] = 1.0
	runtime["auto_status_only"] = true # skill_service.auto_wants
	var percent := func(value: float) -> int: return roundi(value * 100.0)
	return str(rule.effect_summary).format({"low":int(child.duration[0]), "high":int(child.duration[1]), "chance":percent.call(child.hit_chance), "step":percent.call(child.status_level_step),
		"min":percent.call(child.status_chance_bounds[0]), "max":percent.call(child.status_chance_bounds[1])})

## Table-direct passive contract (docs/skill523_source_hold_report.md).
## Original BuffBonus type -> [existing skill stat() key, required Unit.Name].
## Every key is a flat value already read through original_skills.stat().
const SOURCE_DIRECT_PASSIVE_STATS := {
	"DamageReduction":["damageReduction","Value"], "ArmorClassBonus":["def","Value"], "ArmorClass":["def","Value"],
	"MeleeHit":["meleeHit","Value"], "RangeHit":["rangedHit","Value"], "MeleeDamage":["meleeDamage","Value"],
	"RangeDamage":["rangedDamage","Value"], "MagicResist":["mr","Value"], "HPPlus":["hp","Value"], "MPPlus":["mp","Value"],
	"Strength":["str","Value"], "Dexterity":["dex","Value"], "Intelligence":["int","Value"],
	"PVPDamageReduction":["pvpDamageReduction","Value"]}

## A reference passive opens only when the original tables state every part:
## one unconditional BuffClass, freely overlapping buff group, no erase rule,
## and only flat stat rows with a known unit and an existing consumer. A PvP-only
## row is read against AI users (world._pvp_stat) or, without a reader, kept as
## data; alone it does not open a skill. Returns {"reason":...} otherwise.
func source_direct_passive(id: String, job: String) -> Dictionary:
	var profile: Dictionary = profile_of(id)
	if profile.is_empty(): return {"reason":"원본 프로필 없음"}
	var row: Dictionary = profile.row
	if int(row.SpellTypeID) != 3: return {"reason":"액티브 주문(SpellType %d)의 효과 실행 계약 없음(아래 보류 이유 참고)" % int(row.SpellTypeID)}
	if int(row.SpellCompositionNode) != 0: return {"reason":"조건 노드 %d 정의 없음" % int(row.SpellCompositionNode)}
	if not profile.costs.is_empty() or int(row.SpellMaterialItemAmount) != 0 or int(row.MPCost) != 0 or int(row.HPCost) != 0: return {"reason":"패시브에 비용 행이 있음"}
	var buff_ids: Array[int] = []
	for entry: Dictionary in profile.bonuses:
		if int(entry.link.MinSpellLevel) != 0: continue # base level only (existing policy)
		var name: String = str(entry.type.Name)
		if name != "BuffClassID" or str(entry.unit.Name) != "BuffClassID" or int(entry.bonus.BonusApplicationTypeID) != 0 or int(entry.bonus.BonusApplicationTargetID) != 0:
			return {"reason":"주문 보너스 %s의 실행 규칙이 표에 없음" % name}
		buff_ids.append(int(entry.bonus.Value))
	if buff_ids.size() != 1 or profile.buffs.size() != 1 or int(profile.buffs[0].row.ID) != buff_ids[0]: return {"reason":"버프 연결이 하나가 아님"}
	var buff: Dictionary = profile.buffs[0]
	if bool(buff.row.get("IsBuffGroup", true)):
		var group: Dictionary = SOURCE_ROWS.row("BuffGroup", int(buff.row.get("BuffGroupID", -1)))
		if group.is_empty() or group.get("IsAllowOverlap") != true: return {"reason":"버프 그룹 %d 중첩 규칙 미지원" % int(buff.row.get("BuffGroupID", -1))}
	for key: String in buff.row:
		if not key.begins_with("IsEraseOn"): continue
		var flag: Variant = buff.row[key]
		# Bools and numeric counters alike: any set erase condition is a rule.
		if (typeof(flag) == TYPE_BOOL and flag) or (typeof(flag) in [TYPE_INT,TYPE_FLOAT] and float(flag) != 0.0): return {"reason":"버프 해제 조건 %s 미지원" % key}
	var stats: Dictionary = {}
	var ignored: Array[String] = []
	var rows: Array = []
	for entry: Dictionary in buff.bonuses:
		if int(entry.link.get("MinSpellLevel", 0)) != 0: continue
		var name: String = str(entry.type.Name)
		if int(entry.link.get("CharacterLevel", 0)) != 0 or int(entry.link.get("CharacterClass", 0)) != 0: return {"reason":"%s의 캐릭터 레벨/직업 조건 해석이 표에 없음" % name}
		if int(entry.bonus.BonusApplicationTypeID) != 0 or int(entry.bonus.BonusApplicationTargetID) != 0: return {"reason":"%s의 적용 대상 조건 미지원" % name}
		if not _source_integer(entry.bonus.Value): return {"reason":"%s 값이 정수가 아님" % name}
		if name.begins_with("PVP") and not SOURCE_DIRECT_PASSIVE_STATS.has(name):
			ignored.append(name); continue
		var mapped: Array = SOURCE_DIRECT_PASSIVE_STATS.get(name, [])
		if mapped.is_empty() or str(entry.unit.Name) != str(mapped[1]): return {"reason":"%s(%s) 수신부 없음" % [name, str(entry.unit.Name)]}
		stats[str(mapped[0])] = int(stats.get(str(mapped[0]), 0)) + int(entry.bonus.Value)
		rows.append({"type":name,"value":int(entry.bonus.Value),"unit":str(entry.unit.Name),"stat":str(mapped[0])})
	if stats.keys().all(func(key: String) -> bool: return key.begins_with("pvp")): return {"reason":"PvE에서 적용할 수치가 없음"}
	var native_class := int(bindings.class_ids.get(job, -1))
	var minimum := -1
	for limit: Dictionary in profile.learn_limits:
		if int(limit.ClassID) != native_class or bool(limit.IsTutorialSpell): continue
		if int(limit.CharacterPolymorphGradeID) != 0 or int(limit.LimitBuffCardID) != 0: return {"reason":"학습 변신 등급/카드 조건 미지원"}
		minimum = int(limit.CharacterMinLevel)
	if minimum < 0: return {"reason":"이 직업의 SpellLearnLimit 행 없음"}
	return {"stats":stats,"minimum_level":minimum,"buff_id":int(buff.row.ID),"rows":rows,"ignored_pvp":ignored}

## Load-time projection on the shared catalog record (as prepare_estimate does).
## The 혈맹 상인 셋팅 업 book no longer feeds the local 세팅 업 (the former
## stand-in of #1119): it teaches the source-built original spell
## 17694 (clan_book_spells523, decision 2026-12-10).
func prepare_source_direct(record: Dictionary) -> void:
	var id := str(record.get("id", ""))
	var carried: Dictionary = source_active_passive(id, str(record.get("class", "")))
	if not carried.is_empty(): record["source_active_passive523"] = carried
	if _open_basic_passive(record): return
	if not id.begins_with("lmref_") or not has_profile(id) or record.has("estimated523") or bool(record.get("local_design", false)): return
	var row: Dictionary = row_of(id)
	record["source523_cast_delay_ms"] = int(row.CastDelay)
	if not bool(record.get("runtime_blocked", false)): return
	if approx_rules().get("keep_public_profile",{}).has(id):
		record["source_direct523_hold"] = ["원본 표 직접 실행 계약 확인 실패", "근사 규칙: 공개 프로필 유지"]
		return
	if _open_transform_only_passive(record): return
	if str(record.get("activation", "")) != "passive" and record.get("cooldown") == null and _source_integer(row.CastDelay):
		record["cooldown"] = float(row.CastDelay) / 1000.0 # shown on the hold screen
	var spec := source_direct_passive(id, str(record.get("class", "")))
	if spec.has("reason") or not spec.has("rows"):
		var approx := source_approx_passive(id, str(record.get("class", "")))
		if approx.has("reason") and int(row_of(id).SpellTypeID) != 3:
			var active := source_approx_active(id, str(record.get("class", "")))
			if not active.has("reason"):
				_open_approx_active(record, active)
				return
			approx = active
		if approx.has("reason"):
			record["source_direct523_hold"] = [str(spec.get("reason","원본 표 직접 실행 계약 확인 실패")), "근사 규칙: " + str(approx.reason)]
			return
		_open_approx_passive(record, approx)
		return
	var parts := PackedStringArray()
	for entry: Dictionary in spec.rows: parts.append("%s %+d" % [str(entry.type), int(entry.value)])
	var summary := "패시브 · 원본 523 기본 단계 %s (BuffClass %d)" % [" · ".join(parts), int(spec.buff_id)]
	if not spec.ignored_pvp.is_empty(): summary += " · PvP 전용 %s는 PvE 대상 없음" % ", ".join(PackedStringArray(spec.ignored_pvp))
	record.merge({"runtime_blocked":false,"activation":"passive","mode":"stats","stats":spec.stats,"mp":0,"hp":0,"items":{},
		"minimum_level":int(spec.minimum_level),"local_kind":"source_direct523","desc":summary},true)
	record["source_direct523"] = {"kind":"passive_stats","spell_id":int(row.ID),"buff_id":int(spec.buff_id),"rows":spec.rows,"ignored_pvp":spec.ignored_pvp,"basis":"원본 523 SpellBonus/BuffBonus 기본 단계 · BuffGroup 중첩 허용"}
	record.erase("source_direct523_hold")

## ---- TWILIGHT 근사 (user policy 2026-11-16): reference passives whose
## original rows exist but whose interpretation rule is missing from the 523
## tables. Every interpretation lives in data/skills/source_approx523.json
## (sources and dates there); original row values are used unchanged.
const APPROX_PATH := "res://data/skills/source_approx523.json"
## 사용자 결정 2026-11-16 13:46: PvP 전용 스킬의 효과를 몬스터에게 적용 (TWILIGHT 근사).
const PVP_TARGET_TO_NPC := true
## TWILIGHT 근사 switch: SpellTransformID (스킬 대체) of approximated passives.
const APPROX_TRANSFORMS := true
## TWILIGHT 근사 switch: passives made of child passive SpellClassID rows.
const APPROX_CHILD_PASSIVES := true
## InvokeOption rows and the spells they cast.
var invoke_rows: RefCounted = _new_invoke_rows()
func _new_invoke_rows() -> RefCounted:
	var reader: RefCounted = preload("res://scripts/skills/source_invoke_rows523.gd").new()
	reader.configure(self)
	return reader
var approx_policy: Dictionary = {}
var _spell_records: Dictionary = {}

func approx_rules() -> Dictionary:
	if approx_policy.is_empty():
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(APPROX_PATH)) if FileAccess.file_exists(APPROX_PATH) else null
		approx_policy = value if value is Dictionary and int(value.get("schema",0)) == 1 else {"schema":0}
	return approx_policy

## Bound record id for an original SpellClass ID ("" when not bound).
func record_for_spell(spell_id: int) -> String:
	if _spell_records.is_empty():
		for key: String in bindings.get("skills",{}): _spell_records[int(bindings.skills[key].get("spell_id",-1))] = key
	return str(_spell_records.get(spell_id, ""))

## The skills only a part of this passive needs (타이탄(라이징) 49161 needs
## 타이탄 : 락): RequiredSpellClassID of its child spells, in their order.
func child_needs(id: String) -> Array[String]:
	var result: Array[String] = []
	if not approx_rules().get("child_needs",{}).get("skills",{}).has(id): return result
	for child: int in _spell_links(int(bindings.get("skills",{}).get(id,{}).get("spell_id",0)), "SpellClassID"):
		for needed: int in _spell_links(child, "RequiredSpellClassID"):
			var skill: String = record_for_spell(needed)
			if not skill.is_empty() and skill != id and skill not in result: result.append(skill)
	return result

static func _spell_links(spell_id: int, name: String) -> Array[int]:
	var result: Array[int] = []
	for link: Dictionary in SOURCE_ROWS.related("SpellBonus","SpellClassID",spell_id):
		var bonus: Dictionary = SOURCE_ROWS.row("Bonus", int(link.get("BonusID",0)))
		if not bonus.is_empty() and str(SOURCE_ROWS.row("BonusType", int(bonus.BonusTypeID)).get("Name","")) == name: result.append(int(bonus.Value))
	return result

static func weapon_group_types(group_id: int) -> Array[int]:
	var result: Array[int] = []
	for entry: Dictionary in SOURCE_ROWS.related("WeaponTypeForWeaponGroup","WeaponGroupID",group_id):
		if _source_integer(entry.get("WeaponTypeID")) and int(entry.WeaponTypeID) not in result: result.append(int(entry.WeaponTypeID))
	return result

## One original stat row as {type,stat,value,level,weapons} entries for the
## receivers of source_approx523.json; [] when no receiver takes it.
##  targets: application target -> stat; target_stat: "<stat><target>";
##  target_weapon: the target is the WeaponType the row counts with.
func _receiver_rows(entry: Dictionary, receivers: Dictionary) -> Array:
	var name: String = str(entry.get("type",{}).get("Name",""))
	var receiver: Dictionary = receivers.get(name, {})
	var bonus: Dictionary = entry.get("bonus",{})
	if receiver.is_empty() or str(entry.get("unit",{}).get("Name","")) != str(receiver.get("unit","")) or not _source_integer(bonus.get("Value")): return []
	var target: int = int(bonus.get("BonusApplicationTargetID",0))
	if int(bonus.get("BonusApplicationTypeID",0)) != int(receiver.get("application_type",0)): return []
	var stat: String = str(receiver.get("stat",""))
	var weapons: Array[int] = []
	# JSON numbers are floats; 7 in [7.0] is false in Godot 4.
	for weapon: Variant in receiver.get("weapon_types",[]): weapons.append(int(weapon))
	if receiver.has("targets"): stat = str(receiver.targets.get(str(target),""))
	elif bool(receiver.get("target_stat",false)): stat += str(target)
	elif bool(receiver.get("target_weapon",false)): weapons.append(target)
	elif target != 0: return []
	var level: int = int(entry.get("link",{}).get("CharacterLevel",0))
	var scale: float = float(receiver.get("scale",1))
	if stat.is_empty(): return []
	var row: Dictionary = {"type":name,"stat":stat,"value":float(bonus.Value) * scale,"level":level,"weapons":weapons}
	if bool(receiver.get("quiet",false)): row["quiet"] = true
	return [row]

## What ends, costs and shares an original self buff: BuffClass IsEraseOn*,
## MPCostPercent/MinMPCost (each second), and its non-overlap BuffGroup.
func _buff_flags(buff_row: Dictionary) -> Dictionary:
	var flags: Dictionary = {"source_buff_class_id":int(buff_row.get("ID",0))}
	if bool(buff_row.get("IsEraseOnAttack",false)): flags["break_on_attack"] = true
	if int(buff_row.get("IsEraseOnAttacked",0)) > 0 or bool(buff_row.get("IsEraseOnSpellAttacked",false)) or bool(buff_row.get("IsEraseOnSkillAttacked",false)): flags["break_on_damage"] = true
	if bool(buff_row.get("IsEraseOnCast",false)): flags["break_on_cast"] = true
	if int(buff_row.get("IsEraseOnItemUse",0)) > 0: flags["break_on_item_use"] = true
	if bool(buff_row.get("IsEraseOnMove",false)): flags["break_on_move"] = true
	if bool(buff_row.get("IsImmuneToCancellation",false)): flags["cancel_immune"] = true
	if int(buff_row.get("MPCostPercent",0)) > 0:
		flags["drain_mp_percent"] = float(buff_row.MPCostPercent) / 1000000.0
		flags["drain_mp_min"] = int(buff_row.get("MinMPCost",0))
	var group: Dictionary = _exclusive_group(buff_row)
	if not group.is_empty(): flags["source_buff_group"] = [int(group.id), int(group.priority)]
	return flags

## The non-overlap BuffGroup of a bound skill's own buff, {} when none.
func buff_group_of(id: String) -> Dictionary:
	for buff: Dictionary in profile_of(id).get("buffs",[]):
		var group: Dictionary = _exclusive_group(buff.row)
		if not group.is_empty(): return group
	return {}

## {id, priority, buff_id} of a BuffGroup that does not overlap, {} otherwise.
static func _exclusive_group(buff_row: Dictionary) -> Dictionary:
	if not bool(buff_row.get("IsBuffGroup",false)): return {}
	var id: int = int(buff_row.get("BuffGroupID",-1))
	if SOURCE_ROWS.row("BuffGroup", id).get("IsAllowOverlap") == true: return {}
	return {"id":id,"overlap":false,"priority":int(buff_row.get("BuffGroupPriority",0)),"buff_id":int(buff_row.get("ID",0))}

const HALLUCINATION_LOOK: int = 2622 # StatusEffect of 77112: the caster is drawn half transparent

## The stat rows of one buff worn by the caster: {rows, weapons, ignored,
## flags}. `unread` counts the rows that are neither read nor neutral.
func _self_buff_rows(buff_id: int, native_class: int = -1) -> Dictionary:
	var buff: Dictionary = buff_data(buff_id)
	if buff.get("buff_class",{}).is_empty() or buff.get("excluded") == true: return {}
	var policy: Dictionary = approx_rules().get("self_buffs",{})
	var receivers: Dictionary = approx_rules().get("receivers",{})
	var result: Dictionary = {"buff_id":buff_id,"rows":[],"weapons":[],"ignored":[],"unread":0,"flags":_buff_flags(buff.buff_class)}
	for entry: Dictionary in buff.get("bonuses",[]):
		var link: Dictionary = entry.get("link",{})
		if int(link.get("MinSpellLevel",0)) != 0: continue
		if int(link.get("CharacterClass",0)) not in [0, native_class]: continue
		var name: String = str(entry.get("type",{}).get("Name",""))
		var bonus: Dictionary = entry.get("bonus",{})
		if name == "CannotUseAutoSystem": result.flags["no_auto"] = true
		if name == "StatusEffectID" and int(bonus.get("Value",0)) == HALLUCINATION_LOOK: result.flags["translucent"] = 1
		if name in ["WeaponType","WeaponGroup"] and int(bonus.get("BonusApplicationTypeID",0)) == 0 and _source_integer(bonus.get("Value")):
			result.weapons.append_array([int(bonus.Value)] if name == "WeaponType" else weapon_group_types(int(bonus.Value)))
			continue
		var rows: Array = _receiver_rows(entry, receivers)
		# 임페리얼 배리어 55671: HP of every second, which only its stages have.
		if name == "IncreaseHPSec" and entry.has("stage523"): rows = [{"type":name,"stat":"hpPerSecond","value":float(bonus.Value),"level":int(link.get("CharacterLevel",0)),"weapons":[]}]
		result.rows.append_array(rows)
		if not rows.is_empty() or name in policy.get("neutral",[]): continue
		if name == "InvokeOption" and policy.get("neutral_invokes",[]).has(float(bonus.get("BonusApplicationTargetID",0))): continue
		if name == "RemoveBuffAfterBuffClassID" and bool(result.flags.get("break_on_move",false)):
			var after: Dictionary = _moved_buff(int(bonus.get("Value",0)), buff_id, receivers)
			if not after.is_empty(): result.flags["after_move"] = after; continue
		result.unread += 1
		if name not in result.ignored: result.ignored.append(name)
	return result

## 홀딩 포지션 52574 (IsEraseOnMove) → 53564, back after HoldPositionSecond.
func _moved_buff(buff_id: int, back_to: int, receivers: Dictionary) -> Dictionary:
	var stats: Dictionary = {}
	var hold: float = 0.0
	var returns: bool = false
	for entry: Dictionary in buff_data(buff_id).bonuses:
		if int(entry.link.get("MinSpellLevel",0)) != 0: continue
		var name: String = str(entry.type.get("Name",""))
		if name == "HoldPositionSecond": hold = float(entry.bonus.Value)
		elif name == "RemoveBuffAfterBuffClassID": returns = int(entry.bonus.Value) == back_to
		for row: Dictionary in _receiver_rows(entry, receivers): stats[row.stat] = float(stats.get(row.stat,0.0)) + float(row.value)
	return {"stats":stats,"hold":hold} if returns and hold > 0.0 and not stats.is_empty() else {}

var _self_buff_memo: Dictionary = {}
var _self_buff_generation: int = -1

## The caster's own buff of a cast spell, read from its original rows: its
## BuffClassID rows (no condition), a follow-up spell that buffs the caster
## (어쏘리티 65628 → 103941). {} without rows or original tables.
## Memoized: the catalog asks for each learned skill when it resolves.
func self_buff(spell_id: int, job: String) -> Dictionary:
	if SOURCE_ROWS.not_installed(): return {}
	var generation: int = SOURCE_ROWS.cache_generation()
	if generation != _self_buff_generation: _self_buff_memo.clear(); _self_buff_generation = generation
	var key: String = "%d|%s" % [spell_id, job]
	if not _self_buff_memo.has(key): _self_buff_memo[key] = _self_buff_uncached(spell_id, job)
	return _self_buff_memo[key]

func _self_buff_uncached(spell_id: int, job: String) -> Dictionary:
	var native_class: int = int(bindings.get("class_ids",{}).get(job,-1))
	var result: Dictionary = {}
	var spells: Array[int] = [spell_id]
	var weapons: Array = []
	for index: int in 4:
		if index >= spells.size(): break
		for entry: Dictionary in spell_rows(spells[index]):
			var bonus: Dictionary = entry.bonus
			if int(entry.link.get("MinSpellLevel",0)) != 0 or int(bonus.get("BonusApplicationTypeID",0)) != 0 or int(bonus.get("BonusApplicationTargetID",0)) != 0 or not _source_integer(bonus.get("Value")): continue
			match str(entry.type.get("Name","")):
				"WeaponType": weapons.append(int(bonus.Value))
				"WeaponGroup": weapons.append_array(weapon_group_types(int(bonus.Value)))
				"NextSpellClassID":
					var row: Dictionary = SOURCE_ROWS.row("SpellClass", int(bonus.Value))
					if int(row.get("TargettingTypeID",0)) == 1 and int(row.get("TargetKindID",0)) in FRIENDLY_TARGET_KINDS and _same_duration(spell_id, int(bonus.Value)): spells.append(int(bonus.Value))
				"BuffClassID":
					var part: Dictionary = _self_buff_rows(int(bonus.Value), native_class)
					if part.is_empty(): continue
					# Its Aura_Spell runs while it is worn (source_invokes523._tick_auras).
					if invoke_rows.buff_invokes(int(bonus.Value)).any(func(invoke: Dictionary) -> bool: return str(invoke.kind) == "aura"): part.unread = int(part.unread) - 1; part.ignored.erase("InvokeOption")
					if result.is_empty(): result = part
					else:
						result.rows.append_array(part.rows); result.weapons.append_array(part.weapons); result.ignored.append_array(part.ignored)
						result.unread = int(result.unread) + int(part.unread)
						var own: Dictionary = result.flags
						result.flags = part.flags.merged(own, true)
	if result.is_empty() or (result.rows.is_empty() and result.flags.size() <= 1): return {}
	result["cast_weapons"] = weapons
	return result

func _same_duration(first: int, second: int) -> bool:
	return _duration_of(first) > 0 and _duration_of(first) == _duration_of(second)

func _duration_of(spell_id: int) -> int:
	for entry: Dictionary in spell_rows(spell_id):
		if str(entry.type.get("Name","")) == "SpellBuffDuration" and int(entry.link.get("MinSpellLevel",0)) == 0: return int(entry.bonus.Value)
	return 0

## The buff stats at this level and weapon, as a cast buff carries them.
static func self_buff_stats(spec: Dictionary, level: int, weapon: int) -> Dictionary:
	var stats: Dictionary = approx_values(spec, level, weapon)
	if stats.has("moveSpeedPct"):
		stats["speed"] = 1.0 + float(stats.moveSpeedPct) / 100.0
		stats.erase("moveSpeedPct")
	return stats

## The cast self buff of a resolved record in its original numbers. A host
## number the rows do not state is dropped; a buff with no readable row keeps
## the host numbers (브레이브 멘탈, 썬더 아머: InvokeOption only). A record that
## ran on a public / local profile changes only when every row is read.
func project_self_buff(record: Dictionary, job: String, level: int, weapon: int) -> void:
	var mode: String = str(record.get("mode",""))
	if mode not in ["buff","counter","stealth","local_buff"] or str(record.get("activation","")) != "active" or bool(record.get("runtime_blocked",false)) \
		or record.has("progression523") or record.has("estimated523"): return
	if record.has("source_approx523_active"):
		var child: Dictionary = record.source_approx523_active.get("child",{})
		if str(child.get("effect","")) != "self_buff" or not child.has("rows"): return
		record["stats"] = self_buff_stats(child, level, weapon)
		record.stats.merge(record.get("own_stats523",{}))
		_keep_own_stats(record)
		record["buff_flags"] = child.get("buff_flags",{})
		record["source_self_buff523"] = {"buff_id":child.buff_id,"rows":child.rows,"ignored":[]}
		return
	if not bindings.get("skills",{}).has(str(record.get("id",""))): return
	if mode == "counter" and not active_swap.has(int(bindings.skills[str(record.id)].get("spell_id",0))): _tell_evade_stage(record, int(bindings.skills[str(record.id)].get("spell_id",0)))
	var spec: Dictionary = self_buff(int(bindings.skills[str(record.id)].get("spell_id",-1)), job)
	if spec.is_empty(): return
	var local: bool = bool(record.get("reference_approx523",false)) or bool(record.get("local_design",false))
	if local and (int(spec.unread) > 0 or spec.rows.is_empty()): return
	record["buff_flags"] = spec.flags
	if spec.rows.is_empty(): return
	record["stats"] = self_buff_stats(spec, level, weapon)
	record["source_self_buff523"] = {"buff_id":spec.buff_id,"rows":spec.rows,"ignored":spec.ignored}
	if not local: return
	_keep_own_stats(record)
	for key: String in ["reference_pulse","reference_hit_status","reference_kill_stacks","reference_upgrade_stats"]: record.erase(key)
	var spell_id: int = int(bindings.skills[str(record.id)].spell_id)
	var seconds: int = _duration_of(spell_id)
	if seconds > 0: record["duration"] = float(seconds)
	# A shorter follow-up buff on the caster (프라이드 43193 → 100943) runs beside it.
	if not record.has("source_next523"):
		for next: Variant in scalar_values(profile_of(str(record.id)) if has_profile(str(record.id)) else {"bonuses":[]}, "NextSpellClassID", "SpellClassID"):
			var child: Dictionary = follow_chain(int(next), 0, {})
			if str(child.get("effect","")) == "self_buff" and not _same_duration(spell_id, int(next)): record["source_next523"] = child

## Host numbers a decision keeps beside the rows (source_approx523 self_buffs.keep).
func _keep_own_stats(record: Dictionary) -> void:
	var kept: Dictionary = approx_rules().get("self_buffs",{}).get("keep",{}).get(str(record.id),{})
	for key: String in kept.get("drop",[]): record.stats.erase(key)
	record.stats.merge(kept.get("stats",{}), true)

func _approx_invoke(option_id: int, chance: float, level: int) -> Dictionary:
	var policy: Dictionary = approx_rules().get("invokes",{})
	var option: Dictionary = SOURCE_ROWS.row("InvokeOption", option_id)
	if option.is_empty(): return {"reason":"InvokeOption %d 없음" % option_id}
	var type_name: String = str(SOURCE_ROWS.row("InvokeOptionType", int(option.get("InvokeOptionTypeID",-1))).get("Name",""))
	var rule: Dictionary = policy.get("types",{}).get(type_name,{})
	if type_name == "NonCombatBuff":
		# Param1 BuffClass, worn Param2 seconds after the last fight.
		var part: Dictionary = _self_buff_rows(int(option.get("Param1",0)))
		var percent: float = float(approx_values(part, 0, -1).get("moveSpeedPct",0.0)) if not part.is_empty() else 0.0
		return {"kind":"peace_speed","option_id":option_id,"option_type":type_name,"level":level,"chance":1.0,"percent":percent,"seconds":float(option.get("Param2",0)),"weapons":[]} if percent > 0.0 else {"reason":"발동 옵션 " + type_name}
	if type_name == "Defence_Decrease_Counter_Damage" and int(option.get("Param1",0)) > 0:
		return {"kind":"counter_damage","option_id":option_id,"option_type":type_name,"level":level,"chance":chance / 1000000.0,"percent":float(option.Param1) / 10000.0,"weapons":[]}
	if rule.is_empty(): return {"reason":"발동 옵션 " + type_name}
	var kinds: Array = policy.get("attack_types",{}).get(str(int(option.get("AttackTypeID",0))),[])
	# The player has no dark attack: only a received one can be of that kind.
	if kinds.is_empty() or (kinds == ["dark"] and str(rule.kind) not in ["counter","evade_heal"]): return {"reason":"발동 옵션 공격 종류 %d" % int(option.get("AttackTypeID",0))}
	var result: Dictionary = {"kind":str(rule.kind),"option_id":option_id,"option_type":type_name,"chance":chance * float(policy.get("chance_scale",0.000001)),
		"level":level,"attack_kinds":kinds.duplicate(),"by_spell":bool(option.get("BySpellAttack",false)),"weapons":[]}
	if int(option.get("WeaponGroupID",0)) > 0: result.weapons = weapon_group_types(int(option.WeaponGroupID))
	if int(option.get("MaterialAmount",0)) > 0:
		var bridge: Dictionary = bindings.get("material_inventory_keys",{}).get(str(int(option.get("MaterialTypeID",0))), {})
		if bridge.is_empty() or material_holds.has(str(int(option.get("MaterialTypeID",0)))): return {"reason":"발동 재료 %d" % int(option.get("MaterialTypeID",0))}
		result["items"] = {str(bridge.inventory_key):int(option.MaterialAmount)}
	match str(rule.kind):
		"amplify":
			var multiplier: float = float(option.get(str(rule.multiplier_param),0)) * float(rule.multiplier_scale)
			if multiplier <= 0.0: return {"reason":"발동 옵션 증폭율 0"}
			if multiplier < 1.0 and str(rule.get("below_one","")) == "add_one": multiplier += 1.0
			result["multiplier"] = multiplier
		"evade_heal":
			result["percent"] = float(option.get(str(rule.percent_param),0))
			result["base"] = float(option.get(str(rule.base_param),0))
			result["cooldown"] = float(option.get(str(rule.cooldown_param),0))
		"spell":
			# The spells it runs, follow-ups, areas and delays included; `spell`
			# keeps the first one for the readers of a single effect.
			var child := approx_child_spell(int(option.get(str(rule.spell_param),0)), 2)
			var cast_nodes: Array = invoke_rows.nodes(int(option.get(str(rule.spell_param),0)))
			if cast_nodes.is_empty(): return {"reason":"발동 하위 주문 " + str(child.get("reason",option.get(str(rule.spell_param),0)))}
			result["spell"] = child if not child.has("reason") else cast_nodes[0]
	var extra: Dictionary = invoke_rows.fields(option, rule)
	if extra.has("reason"): return extra
	result.merge(extra, true)
	return result

## TWILIGHT 근사: the child SpellClass an Attack_Spell invoke casts, reduced to
## one of three effects the existing runtime has: direct damage (original
## SpellDamageBase + DiceNumber d DiceSpotCount), a timed debuff on the target
## (original BuffClass rows through the existing target modifiers), or a timed
## self buff (original BuffClass rows through the passive receivers). Anything
## else (composition nodes, chained/next spells, area shapes) keeps the hold.
const EQUIPMENT_SPELLS = preload("res://scripts/crafting/patch523_equipment_spells.gd")
## TWILIGHT 근사 (4) switch: heal / cleanse / dash / control statuses (docs (4)).
const APPROX_EXTRA_EFFECTS := true
## Target rows the equipment-spell fields lack: [modifier, UnitID, scale].
## Attacked*DamageScale (Percentage, 350000 = 35 %; BonusType 1083 "근접 공격
## 피격시 대미지 증폭"): more damage from attacks and spells of that kind
## (skill_service.received_damage). The ForArmorBreak rows of 아머 브레이크 are
## the same increase. AttackedMeleeMagicDamageScale has UnitID 1 but the same
## numbers as its Percentage neighbours (21643: all 580000), so it is read alike.
## Upper bound for an original SpellAttackMultiple (the existing marker launch
## bound; the largest 523 player value is 4).
const MAX_SOURCE_HITS := 12
const APPROX_TARGET_FIELDS := {"ArmorClass":["ac",1,-1.0],
	"AttackedMeleeDamageScale":["source_melee_taken_pct",3,0.0001],"AttackedRangeDamageScale":["source_ranged_taken_pct",3,0.0001],
	"AttackedMagicDamageScale":["source_magic_taken_pct",3,0.0001],"AttackedDarkDamageScale":["source_dark_taken_pct",3,0.0001],
	"AttackedMeleeMagicDamageScale":["source_magic_attack_taken_pct",1,0.0001],
	"AttackedMeleeDamageScaleForArmorBreak":["source_melee_taken_pct",3,0.0001],"AttackedDarkDamageScaleForArmorBreak":["source_dark_taken_pct",3,0.0001],
	"AttackedMeleeMagicDamageScaleForArmorBreak":["source_magic_attack_taken_pct",1,0.0001],
	"DamageReductionPercent":["source_reduction_pct",3,0.0001],"DamageReductionDecreasePercent":["source_reduction_decrease_pct",3,0.0001],
	"MoveSpeedDecrease":["source_move_decrease_pct",3,0.0001],"CannotSee":["source_cannot_see",20,1.0],
	"ArmorClassDecreasePercent":["source_ac_decrease_pct",3,0.0001],"ArmorClassDecreaseMinimum":["source_ac_decrease_min",1,1.0],
	"MagicResistDecreasePercent":["source_mr_decrease_pct",3,0.0001],"MagicResistDecreaseMinimum":["source_mr_decrease_min",1,1.0]}
## SpecialResistanceType ID -> the host's status name (status_service).
const RESISTANCE_KINDS := {1:"ice", 4:"sleep", 5:"dark", 6:"stun", 7:"hold", 8:"fear", 22:"poison", 41:"silence"}
## Kinds the host monsters have a resistance value for.
const HOST_RESISTANCES := ["dark", "ice", "stun", "hold", "fear", "poison", "silence"]
## Spell rows of a target debuff beyond the policy's `read` list.
const STATUS_SPELL_ROWS := ["SpecialResistanceTypeID", "SpellDebuffCastFear", "SpellDebuffInterval", "SpellDrainHP", "SpellHitProbabilityMultiplier", "SpellHitProbabilityByLevel"]
## The spell that puts each AmmoAttackBuffOnDie BuffClass on a surviving
## target (it names the BuffClass and holds its duration).
const KILL_DEBUFF_SPELLS := {71882:113662, 84873:107393, 82421:101621, 78203:93663, 75671:86901, 82391:101551,
	91004:116314, 74302:78992, 93244:118054, 94612:120222, 96902:123092}
## Enemy-PC area target kinds: 244 PCEnemyNCompanyButEnemyClan, 352
## AlertPCEnemyNCompanyButEnemyClan.
const PC_AREA_TARGET_KINDS := [244, 352]

## 사용자 결정 B 2026-12-10 (2026-11-16 pvp_only_to_npc 방침): an original area
## row aimed at enemy PCs (TargetKind 244/352) hits that many monsters too.
## `row` gives TargetAreaRadius / TargetLimitCount, `effect_row` (default: the
## same row) the TargetKind. {} when it is not such an area.
func _pc_area(row: Dictionary, effect_row: Dictionary = {}) -> Dictionary:
	var kind_row: Dictionary = row if effect_row.is_empty() else effect_row
	if row.is_empty() or int(kind_row.get("TargetKindID",0)) not in PC_AREA_TARGET_KINDS: return {}
	var radius: float = float(row.get("TargetAreaRadius",0))
	var limit: int = int(row.get("TargetLimitCount",0))
	if radius <= 0.0 or limit <= 0: return {}
	return {"radius":radius * 48.0, "limit":limit, "spell_id":int(row.get("ID",0)), "primary":row.get("IncludeTargettingTarget") != false}

## The area of a follow-up spell (데몰리션 98831: TargettingType 111 = a sector
## in front of the caster, ShiftedCircularSectorAngle 90, radius 3; 100871:
## around the target). Enemy-PC rows keep _pc_area and its count rule.
## IncludeTargettingTarget=false leaves out the monster the cast was aimed at
## (블레이드 스턴 99741, 카이저 87478).
func _follow_area(row: Dictionary, bonuses: Array) -> Dictionary:
	var pc: Dictionary = _pc_area(row)
	if not pc.is_empty(): return pc
	var radius: float = float(row.get("TargetAreaRadius",0))
	if radius <= 0.0 or int(row.get("TargetKindID",0)) in FRIENDLY_TARGET_KINDS or int(row.get("TargetKindID",0)) in PC_AREA_TARGET_KINDS: return {}
	var angle: int = 0
	for entry: Dictionary in bonuses:
		if str(entry.type.get("Name","")) == "ShiftedCircularSectorAngle" and int(entry.link.get("MinSpellLevel",0)) == 0 and _source_integer(entry.bonus.get("Value")): angle = int(entry.bonus.Value)
	return {"radius":radius * 48.0, "limit":_sampled_target_count(row), "spell_id":int(row.get("ID",0)), "primary":row.get("IncludeTargettingTarget") != false,
		"angle":angle, "from_caster":int(row.get("TargettingTypeID",0)) != 2}

## The Bonus rows of a spell and of a buff, as SOURCE_SPELLS / SOURCE_BUFFS
## describe them, without the references, costs, invokes and evidence of those
## (a spell describes every buff it names): a cast's chain needs the rows only.
func spell_rows(spell_id: int) -> Array:
	var spell: Dictionary = SOURCE_ROWS.row("SpellClass", spell_id) if spell_id >= 0 else {}
	if spell.is_empty() or not SOURCE_ROWS.declared_exclusion("SpellClass", spell).is_empty(): return []
	return _staged_rows("spell", spell_id, SOURCE_ROWS.related("SpellBonus", "SpellClassID", spell_id).map(_bonus_row))

func buff_data(buff_id: int) -> Dictionary:
	var buff: Dictionary = SOURCE_ROWS.row("BuffClass", buff_id) if buff_id >= 0 else {}
	var result: Dictionary = {"buff_class":buff, "bonuses":[]}
	if buff.is_empty(): return result
	if buff.get("TestBuff") is bool and buff.TestBuff: result["excluded"] = true
	if not SOURCE_ROWS.declared_exclusion("BuffClass", buff).is_empty(): result["excluded"] = true
	else: result.bonuses = SOURCE_ROWS.related("BuffBonus", "BuffClassID", buff_id).map(_bonus_row)
	if not result.has("excluded") and not _plain_buff: result.bonuses = _staged_rows("buff", buff_id, result.bonuses)
	return result

static func _bonus_row(link: Dictionary) -> Dictionary:
	var bonus: Dictionary = SOURCE_ROWS.row("Bonus", int(link.BonusID)) if _source_integer(link.get("BonusID")) else {}
	var type: Dictionary = SOURCE_ROWS.row("BonusType", int(bonus.BonusTypeID)) if _source_integer(bonus.get("BonusTypeID")) else {}
	return {"link":link, "bonus":bonus, "type":type, "unit":SOURCE_ROWS.row("Unit", int(type.UnitID)) if _source_integer(type.get("UnitID")) else {}}

## What the stage of the skill card adds to one number of a spell or buff, over
## its base row; 0 without a stage. For readers that keep their own base number.
var _stage_adds: Dictionary = {}
func stage_add(kind: String, id: int, name: String, target: int = 0) -> float:
	if stages.is_empty() or not stages[kind].has(id): return 0.0
	var key: Array = [kind, id, name, target]
	if not _stage_adds.has(key): _stage_adds[key] = _read_stage_add(kind, id, name, target)
	return float(_stage_adds[key])

func _read_stage_add(kind: String, id: int, name: String, target: int) -> float:
	var table: Array = ["SpellBonus", "SpellClassID"] if kind == "spell" else ["BuffBonus", "BuffClassID"]
	var base: Array = SOURCE_ROWS.related(table[0], table[1], id).map(_bonus_row)
	var pick: Callable = func(rows: Array) -> float:
		for entry: Dictionary in rows:
			if int(entry.link.get("MinSpellLevel", 0)) == 0 and str(entry.type.get("Name", "")) == name and int(entry.bonus.get("BonusApplicationTargetID", 0)) == target: return float(entry.bonus.Value)
		return 0.0
	return pick.call(STAGES.at_stage(base, int(stages[kind][id]))) - pick.call(base)

## `value` of the base BuffBonus row `link_id`, as its row of the stage says.
func stage_link(link_id: int, value: float) -> float:
	if stages.is_empty() or link_id <= 0: return value
	var link: Dictionary = SOURCE_ROWS.row("BuffBonus", link_id)
	var buff: int = int(link.get("BuffClassID", 0))
	if not stages.buff.has(buff): return value
	var own: Dictionary = _bonus_row(link)
	return value + stage_add("buff", buff, str(own.type.get("Name", "")), int(own.bonus.get("BonusApplicationTargetID", 0)))

## Writes what the stage of `id` adds to the numbers of its resolved skill.
func stage_fields(result: Dictionary, id: String) -> void:
	for field: Array in STAGES.FIELDS.get(_source_spell(id), []):
		var more: float = stage_add(field[1], field[2], field[3])
		if more == 0.0 or not result.has(field[0]): continue
		result[field[0]] = roundi(float(result[field[0]]) * (1.0 + more / float(field[4])) if int(field[4]) > 0 else float(result[field[0]]) + more)

## The stat rows a stage adds to a passive that does not read its own rows (a
## public profile, a local design): {rows, weapons} as source_approx_passive
## writes them, each value over the base row's. Child passives included; `worn`
## is the non-overlap BuffGroup, of which only the highest tier counts.
var _stage_extras: Dictionary = {}
func stage_extras(id: String) -> Array:
	if stages.is_empty(): return []
	if not _stage_extras.has(id):
		var parts: Array = []
		_stage_extra(int(_source_spell(id)), parts, [], 3)
		_stage_extras[id] = parts
	return _stage_extras[id]

func _source_spell(id: String) -> int:
	return int(id.trim_prefix("m523:spell:")) if id.begins_with("m523:spell:") else int(row_of(id).get("ID", 0))

func _stage_extra(spell: int, parts: Array, weapons: Array, depth: int) -> void:
	if spell <= 0 or depth <= 0 or int(SOURCE_ROWS.row("SpellClass", spell).get("SpellTypeID", 0)) != 3: return
	var receivers: Dictionary = approx_rules().get("receivers", {}).merged(approx_rules().get("basic_passives", {}).get("receivers", {}))
	receivers["CriticalDrainHP"] = {"stat":"criticalDrainHp", "unit":"Value", "scale":1} # 다크 소울(어벤져), its base row in original_procs523
	var own: Array = weapons + cast_weapon_types(spell, {}, 0)
	var values: Dictionary = _spell_values(spell)
	for buff: int in values.get("BuffClassID", []):
		var rows: Array = []
		for entry: Dictionary in buff_data(buff).bonuses:
			if not entry.has("stage523"): continue
			for row: Dictionary in _receiver_rows(entry, receivers):
				var raise: float = stage_add("buff", buff, str(row.type), int(entry.bonus.get("BonusApplicationTargetID", 0)))
				row.value *= raise / float(entry.bonus.Value)
				if not is_zero_approx(row.value): rows.append(row)
		if not rows.is_empty(): parts.append({"rows":rows, "invokes":[], "weapons":own, "group":{}, "worn":_exclusive_group(SOURCE_ROWS.row("BuffClass", buff))})
	for child: int in values.get("SpellClassID", []) + STAGES.PICKED.get(spell, []): _stage_extra(child, parts, own, depth - 1)

## Statuses the original buff groups of a cleanse (SpellBuffGroup) stand for,
## read from their own buffs: 4 stun, 17/1342 hold, 1862 fear.
var _group_statuses: Dictionary = {}
func group_statuses(groups: Array) -> Array:
	var result: Array = []
	for group: int in groups:
		if not _group_statuses.has(group):
			# Of its first five buffs with a control, the most common one: 2512
			# (데스나이트) names one raid poison and fears, so it is no poison cure.
			var kinds: Array[String] = []
			for buff: Dictionary in SOURCE_ROWS.related("BuffClass","BuffGroupID",group):
				var kind: String = _control_kind(buff_flags(int(buff.ID)))
				if not kind.is_empty(): kinds.append(kind)
				if kinds.size() >= 5: break
			var found: String = ""
			for kind: String in kinds:
				if kinds.count(kind) > kinds.count(found): found = kind
			_group_statuses[group] = found
		if not str(_group_statuses[group]).is_empty() and _group_statuses[group] not in result: result.append(_group_statuses[group])
	return result

var _buff_flags_memo: Dictionary = {}
func buff_flags(buff_id: int) -> Dictionary:
	_check_memos()
	if _buff_flags_memo.has(buff_id): return _buff_flags_memo[buff_id]
	var flags: Dictionary = {}
	for entry: Dictionary in buff_data(buff_id).bonuses:
		if _source_integer(entry.get("bonus",{}).get("Value")) and int(entry.bonus.Value) != 0: flags[str(entry.get("type",{}).get("Name",""))] = int(entry.bonus.Value)
	_buff_flags_memo[buff_id] = flags
	return flags

static func _control_kind(flags: Dictionary) -> String:
	if flags.has("ForceFixTarget"): return "provoke"
	if flags.has("CannotMoveRequest"): return "fear"
	if flags.has("CannotMove"): return "stun" if flags.has("CannotAttack") else "hold"
	if flags.has("PoisonDamageDiceNumber"): return "poison"
	if flags.has("CannotCastSpell"): return "silence"
	return ""

## `swap` (spell_swaps) puts the owned SpellTransformID replacements in the place
## of any spell of the chain. A node may carry: requires (RequiredSpellClassID,
## checked when it runs), wait (NextSpellDelay seconds before it), pc_area,
## limit (TargetLimitCount inside an area cast) and effect_spell (its own row
## selects original sprites).
func approx_child_spell(spell_id: int, allow_next: int = 0, swap: Dictionary = {}) -> Dictionary:
	spell_id = int(swap.get(spell_id, spell_id))
	spell_id = int(NODE_EFFECTS.get(spell_id, spell_id))
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", spell_id)
	if row.is_empty() or row.get("TestSpell") != false: return {"reason":"%d 없음/테스트" % spell_id}
	if int(row.get("SpellCompositionNode",0)) != 0 or int(row.get("SpellCategoryID",0)) == 371: return {"reason":"%d 조건 노드" % spell_id}
	var rule: Dictionary = approx_rules().get("invokes",{}).get("child_spell",{})
	var bonuses: Array = spell_rows(spell_id)
	var values: Dictionary = {}
	var buff_ids: Array[int] = []
	var ignored: Array[String] = []
	var requires: Array[int] = []
	var groups: Array[int] = []
	var follow: Array = []
	var follow_plain: Array = [] # of `follow`, those of application 0/0
	for entry: Dictionary in bonuses:
		if int(entry.link.get("MinSpellLevel",0)) != 0: continue
		var name: String = str(entry.type.get("Name",""))
		if not _source_integer(entry.bonus.get("Value")): ignored.append(name); continue
		if _read_status_row(name, entry.bonus, values): continue
		var at: Array = [int(entry.bonus.get("BonusApplicationTypeID",0)), int(entry.bonus.get("BonusApplicationTargetID",0))]
		if name == "NextSpellClassID" and allow_next > 0 and at in FOLLOW_UP_APPLICATIONS:
			# TWILIGHT 근사 (active spells): the follow-up spell runs right after, on
			# the same target. The conditions 1/1 (SpellClass) and 5/1 (ItemClass)
			# have no rule in the tables and are taken as met (사용자 결정 B
			# 2026-12-10). One without a receiver is left out, listed; the spell
			# itself stays (임페리얼 배리어 88211 -> 87928).
			var next := approx_child_spell(int(entry.bonus.Value), allow_next - 1, swap)
			if next.has("reason"): ignored.append("후속 주문 %d 미적용(%s)" % [int(entry.bonus.Value), str(next.reason)])
			else:
				follow.append(next)
				if at == [0, 0]: follow_plain.append(next)
			continue
		if at != [0, 0]:
			if name not in ignored: ignored.append(name)
			continue
		# Runs only at a full stack of another buff (감전 69561 at three marks).
		if name == "TargetSpellPositioning": return {"reason":"%d 저장 위치 이동 받는 곳 없음" % spell_id}
		if name == "CheckBuffMaxOverlap": return {"reason":"%d 중첩 조건 받는 곳 없음" % spell_id}
		if name == "BuffClassID": buff_ids.append(int(entry.bonus.Value))
		elif name == "RequiredSpellClassID": requires.append(int(entry.bonus.Value))
		elif name == "SpellCastAll" and allow_next > 0: continue
		elif name == "SpellClassID" and allow_next > 0:
			# TWILIGHT 근사 "묶음 하위 주문" (active): child spells run in table order.
			var sub := approx_child_spell(int(entry.bonus.Value), allow_next - 1, swap)
			# TWILIGHT 근사 (5): a child whose rows have no receiver is left out (listed)
			# when another child of the bundle runs; a bundle with none still holds.
			if sub.has("reason") and APPROX_EXTRA_EFFECTS and (str(sub.reason).contains("받는 곳 없음") or str(sub.reason).ends_with("효과 없음") or str(sub.reason).ends_with("조건 노드")):
				ignored.append("하위 주문 %d 미적용(%s)" % [int(entry.bonus.Value), str(sub.reason)])
				continue
			if sub.has("reason"): return {"reason":"%d 하위 주문 %s" % [spell_id, str(sub.reason)]}
			if not values.has("_children"): values["_children"] = []
			values._children.append(sub)
		# At the end of the depth read, a next spell without any row (아머 브레이크
		# 77142, a mark) runs nothing: it holds up no effect.
		elif name == "NextSpellClassID" and SOURCE_ROWS.related("SpellBonus", "SpellClassID", int(entry.bonus.Value)).is_empty(): ignored.append(name)
		elif name in rule.get("blocking",[]): return {"reason":"%d %s" % [spell_id, name]}
		elif name in WEAPON_DAMAGE_FLAGS:
			if int(entry.bonus.Value) == 1: values["_weapon"] = true
		elif name in rule.get("read",[]): values[name] = int(entry.bonus.Value)
		# The spell's own original hit count (SpellAttackMultiple: 나이트메어
		# #발동 4, 썬더 플릭 #발동 2, 디그니티 #공격 #단일 2 ...). Each hit is
		# its own damage roll (approx_cast_child); it was dropped as ignored.
		elif name in ["SpellAttackMultiple","NextSpellDelay","CasterMoveLimitMaxRange","TargetMove","TargetMoveLimitCellCount","BackwardMovementOfTarget"]: values[name] = int(entry.bonus.Value)
		elif APPROX_EXTRA_EFFECTS and name == "HPRestorationPercent":
			# Several level rows: the lowest (가장 보수적인 값).
			values["HPRestorationPercent"] = mini(int(values.get("HPRestorationPercent", int(entry.bonus.Value))), int(entry.bonus.Value))
		elif APPROX_EXTRA_EFFECTS and name == "SpellBuffGroup": groups.append(int(entry.bonus.Value))
		elif APPROX_EXTRA_EFFECTS and name == "SpellMoveMultiple": values["_dash"] = int(entry.bonus.Value)
		elif name not in ignored: ignored.append(name)
	var base: Dictionary = {"spell_id":spell_id,"name":str(row.get("Name","")),"ignored":ignored}
	if not requires.is_empty(): base["requires"] = requires
	if has_effect_sprite(row): base["effect_spell"] = spell_id
	if int(row.get("TargetLimitCount",0)) > 0 and int(row.get("TargetKindID",0)) not in FRIENDLY_TARGET_KINDS: base["limit"] = int(row.TargetLimitCount)
	var hostile: bool = int(row.get("TargettingTypeID",0)) == 2 and int(row.get("TargetKindID",0)) not in FRIENDLY_TARGET_KINDS and str(row_target_kind(row)) in HOSTILE_ONLY_KINDS
	# SpellCategory 74 SpellMove: the caster goes to the target unless it is the
	# target that moves (62704 and 101481 state no SpellMoveMultiple).
	var pulls: bool = int(values.get("TargetMove",0)) == 1
	if int(row.get("SpellCategoryID",0)) == 74 and not pulls and not ignored.has("TargetKnockback") and not ignored.has("KnockBack"): values["_dash"] = int(values.get("_dash",1))
	if values.has("_dash") and not pulls and not values.has("SpellDamageBase"):
		# TWILIGHT 근사 "이동기": SpellMoveMultiple = a dash to the target, then the
		# follow-up spell; it stops CasterMoveLimitMaxRange cells before it.
		base["dash"] = true
		if int(values.get("CasterMoveLimitMaxRange",1)) > 1: base["stop_cells"] = int(values.CasterMoveLimitMaxRange)
		if int(values.get("BackwardMovementOfTarget",0)) == 1: base["behind"] = true # 쉐도우 그랩 66251
	var own_damage: bool = values.has("SpellDamageBase") or values.has("SpellDamageDiceNumber")
	var on_landing: bool = not follow_plain.is_empty() and _follows_landing(values, buff_ids, own_damage and spell_id not in AFTER_STATUS)
	if on_landing:
		for next: Dictionary in follow_plain: _after_landing(next, spell_id)
	# The follow-up: the bundle's children in order, then its own next spell. A
	# part that waits (NextSpellDelay) goes last, so it holds up no other child.
	if not follow.is_empty() and int(values.get("NextSpellDelay",0)) > 0:
		follow[0] = (follow[0] as Dictionary).duplicate(true)
		follow[0]["wait"] = float(values.NextSpellDelay) / 1000.0
	var next_chain: Dictionary = _join_chains(values.get("_children",[]) + follow)
	var dispels: bool = hostile and (not groups.is_empty() or int(row.get("SpellCategoryID",0)) == 3)
	if not own_damage and buff_ids.is_empty() and not next_chain.is_empty() and not dispels and groups.is_empty() and not pulls and not values.has("HPRestorationPercent"):
		if base.get("dash",false) and str(next_chain.effect) in SELF_EFFECTS:
			base.merge({"effect":"dash","next":next_chain}) # 쉐도우 대시: the move, then 65488 on oneself
			return base
		var only: Dictionary = next_chain.duplicate(true)
		only["carrier"] = true
		# A search row (블레이드 스턴 #범위 탐색 99741: radius 2, limit 2) whose
		# effect row aims at enemy PCs (55314 TargetKind 244) gives that effect its area.
		if not only.has("pc_area"):
			var searched: Dictionary = _pc_area(row, SOURCE_ROWS.row("SpellClass", int(only.get("spell_id",0))))
			if not searched.is_empty(): only["pc_area"] = searched
		only["spell_id"] = spell_id; only["name"] = str(row.get("Name",""))
		if base.get("dash",false):
			only["dash"] = true
			if base.has("stop_cells"): only["stop_cells"] = base.stop_cells
			if base.has("behind"): only["behind"] = true
		if not ignored.is_empty(): only["ignored"] = (only.get("ignored",[]) as Array) + ignored
		# The bundle's own condition holds for everything it runs.
		var cursor: Dictionary = only
		while not requires.is_empty() and not cursor.is_empty():
			cursor["requires"] = (cursor.get("requires",[]) as Array) + requires
			cursor = cursor.get("next",{})
		return only
	if not next_chain.is_empty(): base["next"] = next_chain
	var riders: Array = []
	var rider_reason: String = ""
	if not buff_ids.is_empty():
		for buff_id: int in buff_ids:
			var part: Dictionary = {"spell_id":spell_id,"name":str(row.get("Name","")),"ignored":[] as Array[String]}
			for key: String in ["requires","effect_spell","limit"]:
				if base.has(key): part[key] = base[key]
			var built: Dictionary = _with_expire_spell(_approx_buff_child(spell_id, buff_id, values, part, ignored), buff_id)
			if built.has("reason"): rider_reason = str(built.reason)
			# A debuff on oneself (63864 #루팅 불가) is not one of the monster struck.
			elif str(built.get("effect","")) == "debuff" and int(row.get("TargetKindID",0)) in FRIENDLY_TARGET_KINDS: rider_reason = "자기 대상 버프 %d 받는 곳 없음" % buff_id
			elif str(built.get("effect","")) == "self_buff" and dispels: rider_reason = "대상 버프 %d 받는 곳 없음" % buff_id
			else:
				if on_landing and str(built.get("effect","")) == "debuff": built["landing"] = spell_id
				riders.append(built)
	if own_damage:
		var number := int(values.get("SpellDamageDiceNumber",0)); var sides := int(values.get("SpellDamageDiceSpotCount",0))
		if number < 0 or number > 100 or (number > 0 and sides < 1): return {"reason":"%d 주사위" % spell_id}
		base.merge({"effect":"damage","base":int(values.get("SpellDamageBase",0)),"number":number,"sides":sides,
			"attack_type":"melee" if int(values.get("SpellAttackType",0)) == 1 else ("ranged" if int(values.get("SpellAttackType",0)) == 2 else "magic")})
		if int(values.get("SpellAttackMultiple",1)) > 1: base["hits"] = clampi(int(values.SpellAttackMultiple),1,MAX_SOURCE_HITS)
		# Original SpellWeaponBasedDamage / UseAmmoDamage: the hit is a weapon
		# attack plus the row's base + dice (skill_service.deal_damage).
		if bool(values.get("_weapon", false)): base["weapon_based"] = true
		var ignores: Dictionary = original_ignore_flags(spell_id)
		if not ignores.is_empty(): base["ignores"] = ignores
		var own_area: Dictionary = _follow_area(row, bonuses)
		if not own_area.is_empty(): base["pc_area"] = own_area
		if int(values.get("SpellAttackType",0)) == 42: base["dark"] = true
		if int(values.get("SpellDrainHP",0)) > 0: base["drain"] = float(values.SpellDrainHP) / 1000000.0
		# TWILIGHT 근사 2026-12-06 ("스킬은 100%구현해"): a damage spell that also
		# carries a target buff (데스 스턴 #스턴: 피해 + CannotMove/CannotAttack)
		# lost the buff; it now follows the hit on the same target.
		if APPROX_EXTRA_EFFECTS and not riders.is_empty(): base["next"] = _join_chains(riders + ([base.next] if base.has("next") else []))
		return base
	if pulls:
		# TargetMove: the monster comes to TargetMoveLimitCellCount cells before the caster.
		base.merge({"effect":"pull","stop_cells":maxi(1, int(values.get("TargetMoveLimitCellCount",1)))}, true)
		return base
	if dispels:
		# A cleanse aimed at an enemy (캔슬레이션 7, 세인트 퍼니셔 61234) takes the
		# target's buffs, never the caster's own statuses.
		base.merge({"effect":"dispel","groups":groups,"hit_chance":_child_hit_chance(values)})
		base.merge(_level_rows(values))
		# Its own BuffClass holds those groups off the target for SpellBuffDuration.
		if not buff_ids.is_empty() and int(values.get("SpellBuffDuration",0)) > 0: base.merge({"immunity_buff":buff_ids[0],"immunity_seconds":float(values.SpellBuffDuration)})
		if not riders.is_empty(): base["next"] = _join_chains(riders + ([base.next] if base.has("next") else []))
		return base
	if riders.is_empty() and APPROX_EXTRA_EFFECTS:
		# TWILIGHT 근사 (4): self heal (HPRestorationPercent, 1/10000 %) and status
		# cleanse (SpellBuffGroup rows = the groups it removes) through the existing player.
		if int(values.get("HPRestorationPercent",0)) > 0:
			base.merge({"effect":"heal_pct","percent":float(values.HPRestorationPercent) / 10000.0,"cleanse":not groups.is_empty(),"groups":groups,"statuses":group_statuses(groups)})
			return base
		if not groups.is_empty():
			base.merge({"effect":"cleanse","groups":groups,"statuses":group_statuses(groups)})
			return base
		if base.get("dash",false):
			base.merge({"effect":"dash"})
			return base
	if riders.is_empty() and not next_chain.is_empty(): return _with_requires(next_chain, requires).merged({"carrier":true})
	if riders.is_empty(): return {"reason":rider_reason if not rider_reason.is_empty() else "%d 효과 없음" % spell_id}
	if str(riders[0].get("effect","")) == "debuff":
		var area: Dictionary = _follow_area(row, bonuses)
		if not area.is_empty(): riders[0]["pc_area"] = area
	riders[0]["ignored"] = ignored
	if base.get("dash",false): riders[0]["dash"] = true
	return _join_chains(riders + ([base.next] if base.has("next") else []))

## Damage rows whose next spell the original names as after their status, not
## after the hit: 쉐도우 그랩 66261 -> 104101 "#홀드 이후".
const AFTER_STATUS: Array[int] = [66261]

## TWILIGHT 해석: a 0/0 NextSpellClassID of a spell whose status is rolled runs
## only on a target that status landed on. The tables name no condition; 쉐도우
## 그랩 66261 -> 104101 "#홀드 이후" is told as "성공 시", and 78041 "#디버프 적중"
## (33 %) -> 78071 has the same shape. What follows a damage row stays with the hit.
static func _follows_landing(values: Dictionary, buff_ids: Array[int], own_damage: bool) -> bool:
	return not own_damage and not buff_ids.is_empty() and _child_hit_chance(values) < 1.0

## Marks the parts of a follow-up that act on the target (skill_service.run_chain
## skips them when the node with that "landing" did not land); what the caster
## puts on oneself follows as before.
static func _after_landing(chain: Dictionary, spell_id: int) -> void:
	var cursor: Dictionary = chain
	while not cursor.is_empty():
		if str(cursor.get("effect","")) not in SELF_EFFECTS: cursor["after_landing"] = cursor.get("after_landing",[]) + [spell_id]
		cursor = cursor.get("next",{})

## The same for the strike an evasion opens (88902 -> 39831 -> 65121): its links
## carry the condition 5/1, which _follows_landing leaves as it is for every
## other spell. TWILIGHT 해석 (coordinator decision 2026-12-25).
static func stage_follows_landing(child: Dictionary) -> Dictionary:
	var result: Dictionary = child.duplicate(true)
	var cursor: Dictionary = result
	while cursor.has("next"):
		if str(cursor.effect) == "debuff" and float(cursor.get("hit_chance", 1.0)) < 1.0:
			cursor["landing"] = int(cursor.spell_id)
			_after_landing(cursor.next, int(cursor.spell_id))
		cursor = cursor.next
	return result

## Applications of NextSpellClassID read as a plain follow-up.
const FOLLOW_UP_APPLICATIONS: Array = [[0, 0], [1, 1], [5, 1]]
## Kinds that never include the caster.
const HOSTILE_ONLY_KINDS: Array[String] = ["AllButMe","AllButMeAndOnlyFieldPC","Enemy","TargetNEnemy","PCButMe","AttackableNPC"]
const EFFECT_SPRITE_FIELDS: Array[String] = ["EffectSpriteID","EffectExplosionSpriteID","SuccessEffectSpriteID","FailEffectSpriteID","CriticalEffectSpriteID"]

static func has_effect_sprite(row: Dictionary) -> bool:
	return EFFECT_SPRITE_FIELDS.any(func(field: String) -> bool: return (row.get(field) is int or row.get(field) is float) and int(row[field]) > 0)

func row_target_kind(row: Dictionary) -> String:
	return str(SOURCE_ROWS.row("TargetKind", int(row.get("TargetKindID",0))).get("Name",""))

static func _with_requires(chain: Dictionary, requires: Array[int]) -> Dictionary:
	if requires.is_empty(): return chain
	var result: Dictionary = chain.duplicate(true)
	var cursor: Dictionary = result
	while not cursor.is_empty():
		cursor["requires"] = (cursor.get("requires",[]) as Array) + requires
		cursor = cursor.get("next",{})
	return result

## The parts one after another; a part that waits, with what follows it, last.
static func _join_chains(parts: Array) -> Dictionary:
	var nodes: Array = []
	var waiting: Array = []
	for part: Dictionary in parts:
		var cursor: Dictionary = part
		var held: bool = false
		while not cursor.is_empty():
			var node: Dictionary = cursor.duplicate(true)
			node.erase("next")
			held = held or node.has("wait")
			if held: waiting.append(node)
			else: nodes.append(node)
			cursor = cursor.get("next",{})
	nodes.append_array(waiting)
	for index: int in range(nodes.size() - 2, -1, -1): nodes[index]["next"] = nodes[index + 1]
	return nodes[0] if not nodes.is_empty() else {}

static func _child_hit_chance(values: Dictionary) -> float:
	if not values.has("SpellHitProbabilityBase"): return 1.0
	return clampf(float(values.SpellHitProbabilityBase) / 1000000.0, float(values.get("SpellHitProbabilityMin",0)) / 1000000.0, float(values.get("SpellHitProbabilityMax",1000000)) / 1000000.0)

## SpellHitProbabilityByLevel = 1: each level of the caster above the target adds
## SpellHitProbabilityMultiplier %p to the base ("status_level_step"), within Min
## (0 without the row) and Max. {} for a spell without the row (슬로우 47432,
## 사일런스 71, 캔슬레이션 7) or without a multiplier (63164). TWILIGHT 해석: the
## tables name the rows, not the sum; 쇼크 스턴 82 (55 %, 5, 99 %) reads as the
## unofficial Lineage 1 rule does.
static func _level_rows(values: Dictionary) -> Dictionary:
	if int(values.get("SpellHitProbabilityByLevel",0)) != 1 or int(values.get("SpellHitProbabilityMultiplier",0)) <= 0 or not values.has("SpellHitProbabilityBase"): return {}
	return {"status_level_step":float(values.SpellHitProbabilityMultiplier) / 100.0,
		"status_chance_bounds":[float(values.get("SpellHitProbabilityMin",0)) / 1000000.0, float(values.get("SpellHitProbabilityMax",1000000)) / 1000000.0]}

## _level_rows of a spell whose chance is kept in a data file.
var _level_memo: Dictionary = {}
func level_rows(spell_id: int) -> Dictionary:
	_check_memos()
	if not _level_memo.has(spell_id):
		var values: Dictionary = {}
		for entry: Dictionary in spell_rows(spell_id):
			if int(entry.link.get("MinSpellLevel",0)) == 0 and int(entry.bonus.get("BonusApplicationTypeID",0)) == 0 and _source_integer(entry.bonus.get("Value")): values[str(entry.type.get("Name",""))] = int(entry.bonus.Value)
		_level_memo[spell_id] = _level_rows(values)
	return _level_memo[spell_id]

## A target debuff whose original buff casts a spell when it runs out
## (BuffBonus RemoveBuffAfterSpellClassID with RemoveBuffAfterActionByTimeout):
## 데스 스턴(레퀴엠) 66264 → 63164 "처형". Only a lost-HP damage spell is read
## (SpellDamagePercentByHP + SpellDamagePercentByHPType 4 "잃은 HP 비례",
## SpellDamageMin/MaxByHP, FixedMagicDamage, SpellHitProbabilityBase/Max);
## anything else is left out (the debuff itself is unchanged).
func _with_expire_spell(child: Dictionary, buff_id: int) -> Dictionary:
	if child.has("reason") or str(child.get("effect","")) != "debuff": return child
	var spell_id: int = 0
	var timeout: bool = false
	for entry: Dictionary in buff_data(buff_id).bonuses:
		if int(entry.get("link",{}).get("MinSpellLevel",0)) != 0: continue
		var name: String = str(entry.get("type",{}).get("Name",""))
		if name == "RemoveBuffAfterSpellClassID" and _source_integer(entry.bonus.get("Value")): spell_id = int(entry.bonus.Value)
		elif name == "RemoveBuffAfterActionByTimeout" and int(entry.bonus.get("Value",0)) == 1: timeout = true
	if spell_id <= 0 or not timeout: return child
	var values: Dictionary = {}
	for entry: Dictionary in spell_rows(spell_id):
		if int(entry.link.get("MinSpellLevel",0)) != 0 or int(entry.bonus.get("BonusApplicationTypeID",-1)) != 0 or not _source_integer(entry.bonus.get("Value")): continue
		values[str(entry.type.get("Name",""))] = int(entry.bonus.Value)
	if int(values.get("SpellDamagePercentByHPType",0)) != 4 or int(values.get("SpellDamagePercentByHP",0)) <= 0:
		# Any other spell that reduces to a hit or a debuff (앱솔루트 제로 84021 → 104781).
		var after: Dictionary = approx_child_spell(spell_id)
		if str(after.get("effect","")) in ["damage","debuff"]: child["on_expire"] = {"spell_id":spell_id, "child":after}
		return child
	var denominator: float = float(recovery_rules.percent_denominator) * 100.0
	if denominator <= 0: return child
	child["on_expire"] = {"spell_id":spell_id, "lost_hp_percent":float(values.SpellDamagePercentByHP) / denominator,
		"min":int(values.get("SpellDamageMinByHP",0)), "max":int(values.get("SpellDamageMaxByHP",0)),
		"fixed_magic":int(values.get("FixedMagicDamage",0)) == 1,
		"hit_chance":clampf(float(values.get("SpellHitProbabilityBase",int(denominator))) / denominator, 0.0, 1.0)}
	return child

## The BuffClassID part of an approximated child spell: a self buff
## (SpellBuffDuration) or a target debuff / control status.
func _approx_buff_child(spell_id: int, buff_id: int, values: Dictionary, base: Dictionary, ignored: Array[String]) -> Dictionary:
	_plain_buff = stages.get("plain", {}).has(spell_id)
	var child: Dictionary = _read_buff_child(spell_id, buff_id, values, base, ignored)
	_plain_buff = false
	return child

## While the buff of a spell in stages.plain is read: 다크 언데드's card raises
## BuffClass 54232, but not where 카운터 리벤지(다크로드) 65121 lays it.
var _plain_buff: bool = false
func _read_buff_child(spell_id: int, buff_id: int, values: Dictionary, base: Dictionary, ignored: Array[String]) -> Dictionary:
	var buff: Dictionary = buff_data(buff_id)
	if buff.get("buff_class",{}).is_empty() or buff.get("excluded") == true: return {"reason":"버프 %d 없음" % buff_id}
	if int(values.get("SpellBuffDuration",0)) > 0:
		var part: Dictionary = _self_buff_rows(buff_id)
		for name: String in part.get("ignored",[]):
			if name not in ignored: ignored.append(name)
		# Its own InvokeOption rows fire while it lasts (버서커 광폭화 12472, 룬 스턴 17432).
		if not invoke_rows.buff_invokes(buff_id).is_empty(): base["invoke_buff"] = buff_id
		if part.is_empty() or (part.rows.is_empty() and not base.has("invoke_buff")): return {"reason":"자기 버프 %d 받는 곳 없음" % buff_id}
		# Rows with a CharacterLevel or weapon condition are read at the cast.
		base.merge({"effect":"self_buff","buff_id":buff_id,"duration":float(values.SpellBuffDuration),"stats":self_buff_stats(part, 0, part.weapons[0] if not part.weapons.is_empty() else -1),"rows":part.rows,"weapons":part.weapons,"buff_flags":part.flags})
		return base
	var low := int(values.get("SpellDebuffMinDuration",0)); var high := int(values.get("SpellDebuffMaxDuration",low))
	if low <= 0 or high < low: return {"reason":"%d 지속시간 없음" % spell_id}
	var modifiers: Dictionary = {}
	var control: Dictionary = {}
	for entry: Dictionary in buff.get("bonuses",[]):
		# Base level only: a card / relic step row replaces the base row of its
		# level, it is never added to it.
		if int(entry.get("link",{}).get("MinSpellLevel",0)) != 0: continue
		var t: Dictionary = entry.get("type",{}); var b: Dictionary = entry.get("bonus",{}); var name: String = str(t.get("Name",""))
		var at: int = int(b.get("BonusApplicationTypeID",0)); var aim: int = int(b.get("BonusApplicationTargetID",0))
		var field: Array = EQUIPMENT_SPELLS.BUFF_FIELDS.get(name, APPROX_TARGET_FIELDS.get(name, []) if APPROX_EXTRA_EFFECTS else [])
		if APPROX_EXTRA_EFFECTS and name in CONTROL_ROWS and _source_integer(b.get("Value")):
			control[name] = int(b.Value); continue
		if name == "SpecialResistance" and at == 2 and RESISTANCE_KINDS.has(aim): field = ["source_%s_resistance" % RESISTANCE_KINDS[aim], 3, 0.0001]
		elif name == "ElementalResistance" and at == 3:
			var channel: String = str(SOURCE_ELEMENT_CHANNELS.get(str(SOURCE_ROWS.row("ElementalType", aim).get("Name","")), ""))
			field = ["source_resist_" + channel, 3, 0.0001] if not channel.is_empty() else []
		elif at != 0 or aim != 0: field = []
		if field.is_empty() or int(entry.get("link",{}).get("CharacterLevel",0)) != 0 or int(t.get("UnitID",-1)) != int(field[1]) or not _source_integer(b.get("Value")):
			if name not in ignored: ignored.append(name)
			continue
		modifiers[str(field[0])] = float(modifiers.get(str(field[0]),0.0)) + float(b.Value) * float(field[2])
	# TWILIGHT 근사 (4): control rows → the existing monster statuses (근거 약함):
	# SpellDebuffCastFear = fear, Stunned or CannotMove + CannotAttack = stun
	# (잠·기절), CannotMove = hold,
	# CannotCastSpell/Skill = silence, PoisonDamageDice = poison
	# (tick = average die, PoisonDamageBuffInterval ms or 1 s).
	var status_kind := ""
	var tick := 0
	if int(values.get("SpellDebuffCastFear",0)) == 1: status_kind = "fear"
	elif (control.has("Stunned") and not control.has("ForceFixTarget")) or (control.has("CannotMove") and control.has("CannotAttack")): status_kind = "stun"
	elif control.has("CannotMove"): status_kind = "hold"
	elif control.has("CannotCastSpell") or control.has("CannotCastSkill"): status_kind = "silence"
	elif control.has("PoisonDamageDiceNumber"):
		status_kind = "poison"; tick = maxi(1, int(round(float(control.PoisonDamageDiceNumber) * (float(control.get("PoisonDamageDiceSpotCount",1)) + 1.0) / 2.0)))
		if int(control.get("PoisonDamageBuffInterval",0)) > 0: base["tick_interval"] = float(control.PoisonDamageBuffInterval) / 1000.0
	# ForceFixTarget (팬텀 블레이드 63584, 63784, 데스 브레이커 65784, 골든 플레이트
	# 71952): it only strikes the caster, within LimitMaxAttackRange cells, and
	# is no stun although the same rows say Stunned.
	if control.has("ForceFixTarget"): base["taunt_reach"] = maxi(0, int(control.get("LimitMaxAttackRange",0)))
	var debuff: Dictionary = _source_debuff(buff_id)
	if modifiers.is_empty() and status_kind.is_empty() and not debuff.has("on_kill"): return {"reason":"대상 버프 %d 받는 곳 없음" % buff_id}
	if not status_kind.is_empty(): base.merge({"status":status_kind,"tick_damage":tick})
	# A debuff that is no control still meets its SpecialResistanceTypeID
	# (쉐도우 블라인드 6641 Dark, 아이스 런처 104561 Ice).
	var resisted: String = str(RESISTANCE_KINDS.get(int(values.get("SpecialResistanceTypeID",0)), ""))
	if resisted != status_kind and resisted in HOST_RESISTANCES: base["resistance"] = resisted
	if not status_kind.is_empty() or base.has("resistance"):
		var ignores: Dictionary = values.get("_ignore_resistance", {})
		if ignores.has(int(values.get("SpecialResistanceTypeID",0))): base["resist_ignore"] = float(ignores[int(values.SpecialResistanceTypeID)]) * 0.0001
		if control.has("AttackRandomCompany"): base["attack_company"] = maxf(0.25, float(values.get("SpellDebuffInterval",1)))
		if values.has("SpellHitProbabilityBase"): base["status_chance_bounds"] = [float(values.get("SpellHitProbabilityMin",0)) / 1000000.0, float(values.get("SpellHitProbabilityMax",1000000)) / 1000000.0]
	base.merge({"effect":"debuff","buff_id":buff_id,"duration":[float(low),float(high)],"modifiers":modifiers,"hit_chance":_child_hit_chance(values),"source_debuff":debuff})
	base.merge(_level_rows(values))
	return base

const CONTROL_ROWS := ["ForceFixTarget","LimitMaxAttackRange","CannotMove","CannotAttack","CannotCastSpell","CannotCastSkill","Stunned","AttackRandomCompany","PoisonDamageDiceNumber","PoisonDamageDiceSpotCount","PoisonDamageBuffInterval"]

## SpellBonus rows of a debuff spell whose application is not 0/0 or that the
## policy list does not name. True when `name` was one of them.
static func _read_status_row(name: String, bonus: Dictionary, values: Dictionary) -> bool:
	var at: int = int(bonus.get("BonusApplicationTypeID",0))
	if name == "IgnoreSpecialResistance" and at == 2:
		if not values.has("_ignore_resistance"): values["_ignore_resistance"] = {}
		values._ignore_resistance[int(bonus.get("BonusApplicationTargetID",0))] = int(bonus.Value)
		return true
	if at != 0 or int(bonus.get("BonusApplicationTargetID",0)) != 0 or name not in STATUS_SPELL_ROWS: return false
	values[name] = int(bonus.Value)
	return true

## What an original BuffClass is to the debuffs beside it (status_service).
static func buff_identity(buff_id: int) -> Dictionary:
	var row: Dictionary = SOURCE_ROWS.row("BuffClass", buff_id)
	var group: int = int(row.get("BuffGroupID",0))
	return {"buff_id":buff_id, "group":group, "priority":int(row.get("BuffGroupPriority",0)), "overlap":SOURCE_ROWS.row("BuffGroup", group).get("IsAllowOverlap") == true}

## Identity and removal rules of a target BuffClass for status_service:
## BuffGroup and priority, IsEraseOn* (수면 wakes on any hit, 이레이즈 매직 on
## one magic hit) and the RemoveBuffAfterActionByOnDie spell.
func _source_debuff(buff_id: int) -> Dictionary:
	var row: Dictionary = SOURCE_ROWS.row("BuffClass", buff_id)
	var result: Dictionary = buff_identity(buff_id)
	if float(row.get("IsEraseOnAttacked",0)) != 0.0: result["wake"] = true
	elif row.get("IsEraseOnSpellAttacked") == true: result["one_magic"] = true
	var spell_id: int = 0
	var on_die: bool = false
	for entry: Dictionary in buff_data(buff_id).bonuses:
		if int(entry.get("link",{}).get("MinSpellLevel",0)) != 0 or not _source_integer(entry.bonus.get("Value")): continue
		match str(entry.get("type",{}).get("Name","")):
			"RemoveBuffAfterSpellClassID": spell_id = int(entry.bonus.Value)
			"RemoveBuffAfterActionByOnDie": on_die = int(entry.bonus.Value) == 1
	if not on_die or spell_id <= 0: return result
	# SpellCastGroupClear of that spell; SpellSuccessCooltime (ms), else its own
	# CastDelay, is how soon it may run again.
	var groups: Array[int] = []
	var throttle: float = float(SOURCE_ROWS.row("SpellClass", spell_id).get("CastDelay",0)) / 1000.0
	for entry: Dictionary in spell_rows(spell_id):
		if int(entry.link.get("MinSpellLevel",0)) != 0 or not _source_integer(entry.bonus.get("Value")): continue
		var name: String = str(entry.type.get("Name",""))
		if name == "SpellCastGroupClear": groups.append(int(entry.bonus.Value))
		elif name == "SpellSuccessCooltime" and int(entry.bonus.get("BonusApplicationTypeID",0)) == 0: throttle = float(entry.bonus.Value) / 1000.0
	if not groups.is_empty(): result["on_kill"] = {"spell_id":spell_id, "groups":groups, "throttle":throttle}
	return result

## The debuff child of the spell's own rows, its follow-up spells aside: for a
## record that runs on the host's status or reference path instead of the
## child-spell one. Two BuffClass rows are one debuff when both have a
## receiver. {"reason":...} when the spell has none.
var _status_children: Dictionary = {}
var _status_children_generation: int = -1
func original_status_child(spell_id: int) -> Dictionary:
	var generation: int = SOURCE_ROWS.cache_generation()
	if generation != _status_children_generation: _status_children.clear(); _status_children_generation = generation
	if not _status_children.has(spell_id): _status_children[spell_id] = _read_status_child(spell_id)
	return _status_children[spell_id]

func _read_status_child(spell_id: int) -> Dictionary:
	var values: Dictionary = {}
	var buffs: Array[int] = []
	var extended: Array[int] = []
	var seconds: float = 0.0
	var targeting: int = 0
	var read: Array = approx_rules().get("invokes",{}).get("child_spell",{}).get("read",[])
	for entry: Dictionary in spell_rows(spell_id):
		if int(entry.link.get("MinSpellLevel",0)) != 0 or not _source_integer(entry.bonus.get("Value")): continue
		var name: String = str(entry.type.get("Name",""))
		if _read_status_row(name, entry.bonus, values): continue
		if name == "IncreaseDebuffDuration" and int(entry.bonus.get("BonusApplicationTypeID",0)) == 9:
			extended.append(int(entry.bonus.get("BonusApplicationTargetID",0)))
			seconds = float(entry.bonus.Value)
			continue
		if int(entry.bonus.get("BonusApplicationTypeID",0)) != 0 or int(entry.bonus.get("BonusApplicationTargetID",0)) != 0: continue
		if name == "BuffClassID": buffs.append(int(entry.bonus.Value))
		elif name == "TargetingDuration": targeting = int(entry.bonus.Value)
		elif name in read: values[name] = int(entry.bonus.Value)
	# SpellTargeting (트루 타겟 2341) names its debuff's length TargetingDuration.
	if targeting > 0 and not values.has("SpellDebuffMinDuration"): values.merge({"SpellDebuffMinDuration":targeting, "SpellDebuffMaxDuration":targeting})
	if not extended.is_empty(): return {"effect":"extend","buff_ids":extended,"seconds":seconds}
	var result: Dictionary = {"reason":"%d 대상 약화 없음" % spell_id}
	if int(values.get("SpellBuffDuration",0)) > 0: return result
	for buff_id: int in buffs:
		var ignored: Array[String] = []
		var child: Dictionary = _with_expire_spell(_approx_buff_child(spell_id, buff_id, values, {"spell_id":spell_id}, ignored), buff_id)
		if child.has("reason"): continue
		if result.has("reason"): result = child; continue
		# The control row names the debuff; the other one adds its values.
		var main: Dictionary = result if result.has("status") or not child.has("status") else child
		main.modifiers.merge((child if main == result else result).modifiers)
		result = main
	return result

## Spells whose effect the tables name only by a group or a node they do not
## hold. 추정: the members are the rows of the same name and kind.
## 44262 데스 샷 #메인 (MultipleSpellGroup 11) fires 44292 #1타 and 44302 #2타.
const MULTIPLE_SPELLS: Dictionary = {11:[44292, 44302]}

## The node 41 of 디스인티그레이트(에이션트) 37921 names no spell; its status is
## 67054 "(공포 효과)", which its copy 42941 runs by NextSpellClassID.
const NODE_STATUS_SPELLS: Dictionary = {37921:67054}

## The spell a composition node of an invoked spell runs, where the tables hold
## no node: 다크 언데드 116354 "#Node" -> 88712 "#효과", whose stage rows name the
## skill's own card (SpellLevelFrom 34982). 추정: the names and that link say so.
const NODE_EFFECTS: Dictionary = {116354:88712}

## The spells a MultipleSpellGroup row fires one after another, [] without one.
func strike_spells(spell_id: int) -> Array:
	return MULTIPLE_SPELLS.get(_spell_value(spell_id, "MultipleSpellGroup"), [])

## The spell that holds the status rows of a cast: the last shot, the one of
## its node, else its own.
func status_spell(spell_id: int) -> int:
	if NODE_STATUS_SPELLS.has(spell_id): return int(NODE_STATUS_SPELLS[spell_id])
	var strikes: Array = strike_spells(spell_id)
	return int(strikes[-1]) if not strikes.is_empty() else spell_id

## The original rows of the record's own spell in place of the self-made
## status numbers of balance.json / reference_profiles523: kind, chance
## (SpellHitProbabilityBase within Min and Max, and the level step of
## _level_rows), duration, resistance ignore and every debuff row with a receiver. Card and relic steps and public tier
## patches still come after this. A row without a debuff changes nothing.
func _apply_original_status_rows(record: Dictionary, spell_id: int) -> void:
	var mode: String = str(record.get("mode", ""))
	if mode not in ["attack", "status"] or record.has("approx_child") or (record.has("estimated523") and not NODE_STATUS_SPELLS.has(spell_id)): return
	var debuff_only: bool = bool(record.get("reference_debuff_only", false))
	if not debuff_only and not record.has("status"): return
	var child: Dictionary = original_status_child(status_spell(spell_id))
	if child.has("reason"): return
	if str(child.effect) == "extend":
		if not debuff_only: return
		record["reference_extend_debuff"] = float(child.seconds)
		record["reference_extend_buffs"] = child.buff_ids
		record.erase("reference_debuff")
	else:
		var values: Dictionary = child.modifiers.duplicate()
		record["source_debuff"] = child.source_debuff
		record["duration"] = float(child.duration[1])
		record["duration_bounds"] = child.duration.duplicate()
		if child.has("status") or not debuff_only:
			# A plain MoveSpeedDecrease debuff keeps the host's slow status.
			if not child.has("status") and str(record.status) != "slow": return
			if not child.has("status"): record["slow"] = 1.0 - float(values.get("source_move_decrease_pct", 0)) / 100.0
			if str(child.get("status", record.get("status", ""))) == "slow": values.erase("source_move_decrease_pct")
			else: record.erase("slow")
			if debuff_only: record["mode"] = "status"
			for key: String in ["reference_debuff_only", "reference_debuff", "reference_dot", "reference_dot_seconds"]: record.erase(key)
			# "회복 시 대미지로 변환" is the text's rule; the rows give its rate.
			if float((record.get("debuff") if record.get("debuff") is Dictionary else {}).get("healing_taken", 0)) == -1.0: values["healing_taken"] = -1.0
			_write_status(record, child, values)
			if child.has("on_expire"): record.erase("reference_status_execute")
		else:
			record["reference_debuff"] = values
			record["reference_hit_chance"] = float(child.hit_chance)
			for key: String in LEVEL_FIELDS:
				if child.has(key): record[key] = child[key]
				else: record.erase(key)
	if record.get("source523") is Dictionary and record.source523.get("applied") is Array: record.source523.applied.append("status_rows")

## 패러독스 62954: a contract that leaves the target free inside its circle and
## holds it when it goes out (ContractDistanceCheck 8 cells -> 93233). The
## record's own hold goes; the share of the damage it hands over stays its own
## (reference_damage_link, decided 2026-12-25; the rows say 50 % less, 35 % sent).
func _apply_distance_contract(record: Dictionary, spell_id: int) -> void:
	if not record.has("reference_damage_link") or bool(record.get("runtime_blocked", false)): return
	var contract: Dictionary = invoke_rows.contract(spell_id)
	if not contract.has("leave"): return
	var hold: Dictionary = approx_child_spell(int(contract.leave))
	if str(hold.get("status", "")) != "hold": return
	var flags: Dictionary = buff_flags(int(hold.buff_id))
	if flags.has("CannotCastSkill"): hold["with_silence"] = true
	hold.modifiers.merge(AREA_BUNDLE.user_rows(self, int(hold.buff_id)))
	var seconds: float = float(contract.seconds)
	for key: String in STATUS_FIELDS + (["reference_status_duration"] as Array[String]): record.erase(key)
	record.merge({"mode":"attack", "duration":seconds, "contract523":{"chance":float(contract.chance), "seconds":seconds, "reach":float(contract.cells) * 32.0, "hold":hold, "bind":_contract_bind(spell_id)}}, true)
	record.merge(level_rows(spell_id), true)
	record["runtime_desc"] = "대상에게 피해를 주고, 성공하면 %.0f초 동안 내가 받는 피해의 %.0f%%를 대상에게 넘깁니다. 그동안 대상이 %d칸보다 멀어지면 %d초 동안 묶이고 기술을 쓰지 못하며 근거리 피해를 %.0f%% 더 받습니다." % [seconds, float(record.reference_damage_link) * 100.0, int(contract.cells), int(hold.duration[1]), float(hold.modifiers.get("source_melee_taken_pct", 0.0))]
	record["desc"] = record.runtime_desc

## The debuff a contract keeps on its target (62954 -> 94353 -> 93153: no
## teleport for 7 s): the rows that only an AI user meets.
func _contract_bind(spell_id: int) -> Dictionary:
	for id: int in _chain_spells(spell_id):
		var seconds: int = _spell_value(id, "SpellDebuffMaxDuration")
		if seconds <= 0: continue
		for buff: int in _spell_values(id).get("BuffClassID", []):
			var rows: Dictionary = AREA_BUNDLE.user_rows(self, buff)
			if not rows.is_empty(): return {"seconds":float(seconds), "values":rows, "debuff":_source_debuff(buff)}
	return {}

## One original status child in the record's own fields: the base spell
## (_apply_original_status_rows) and the spell that replaces it (_replace_hit)
## are written alike.
static func _write_status(record: Dictionary, child: Dictionary, values: Dictionary) -> void:
	record.merge({"debuff":values, "status_chance":float(child.hit_chance), "duration":float(child.duration[1]), "duration_bounds":[float(child.duration[0]), float(child.duration[1])]}, true)
	for key: String in ["status", "source_debuff", "status_chance_bounds", "status_level_step", "resistance", "resist_ignore", "tick_damage", "tick_interval", "on_expire", "attack_company", "taunt_reach"]:
		if child.has(key): record[key] = child[key]
	if not child.has("status_level_step"): record.erase("status_level_step")

## AmmoAttackBuffOnDie of the record's spell (or of the spell its #SpellCastAll
## row runs): the debuff each hit leaves, and the reuse reset when the target
## dies with it (KILL_DEBUFF_SPELLS). Replaces the self-made reset flag.
var _kill_debuffs: Dictionary = {}
func _apply_kill_debuff_row(record: Dictionary, spell_id: int) -> void:
	if str(record.get("mode","")) not in ["attack", "status"]: return
	if not _kill_debuffs.has(spell_id): _kill_debuffs[spell_id] = _read_kill_debuff(spell_id, 1)
	var child: Dictionary = _kill_debuffs[spell_id]
	if child.is_empty(): return
	child = child.duplicate()
	var cursor: Dictionary = record.get("approx_child", {})
	while not cursor.is_empty():
		if int(cursor.get("buff_id",0)) == int(child.buff_id): child["chained"] = true
		cursor = cursor.get("next", {})
	record["source_kill_debuff"] = child
	record.erase("reference_reset_on_kill")
	if not child.modifiers.is_empty() and not bool(record.get("reference_debuff_only", false)): record.erase("reference_debuff")

func _read_kill_debuff(spell_id: int, depth: int) -> Dictionary:
	var children: Array[int] = []
	for entry: Dictionary in spell_rows(spell_id):
		if int(entry.link.get("MinSpellLevel",0)) != 0 or not _source_integer(entry.bonus.get("Value")): continue
		var name: String = str(entry.type.get("Name",""))
		if name == "AmmoAttackBuffOnDie" and KILL_DEBUFF_SPELLS.has(int(entry.bonus.Value)):
			var child: Dictionary = original_status_child(int(KILL_DEBUFF_SPELLS[int(entry.bonus.Value)]))
			if not child.has("reason") and int(child.get("buff_id",0)) == int(entry.bonus.Value) and child.source_debuff.has("on_kill"): return child
		elif name == "SpellClassID": children.append(int(entry.bonus.Value))
	for id: int in children if depth > 0 else ([] as Array[int]):
		var found: Dictionary = _read_kill_debuff(id, depth - 1)
		if not found.is_empty(): return found
	return {}

## Approximated passive contract. Returns {"reason":...} when still held.
## owner_id: the bound skill this (child) spell belongs to; the basic-passive
## list (basic_passives.ids / direct) gives it extra receivers.
func source_approx_passive(id: String, job: String, given_profile: Dictionary = {}, child_depth: int = 0, owner_id: String = "", beside: bool = false) -> Dictionary:
	if owner_id.is_empty(): owner_id = id
	var policy: Dictionary = approx_rules()
	var basic: Dictionary = policy.get("basic_passives",{})
	var direct: Dictionary = basic.get("direct",{}).get(owner_id,{})
	var profile: Dictionary = given_profile if not given_profile.is_empty() else profile_of(id)
	if profile.is_empty() or int(policy.get("schema",0)) != 1: return {"reason":"근사 규칙 파일 없음"}
	# Kept as they are by the user's decision 2026-12-22 (basic_passives.held).
	if basic.get("held",{}).has(owner_id): return {"reason":"유지 결정: " + str(basic.held[owner_id].get("why",""))}
	if not beside and basic.get("beside",{}).has(owner_id): return {"reason":"공개 프로필과 함께 적용: " + str(basic.beside[owner_id].get("why",""))}
	var row: Dictionary = profile.row
	# A party aura whose own text says "패시브" (프라임 오더) is on while learned.
	if int(row.SpellTypeID) != 3 and not bool(direct.get("aura",false)): return {"reason":"액티브 주문"}
	if int(row.SpellCompositionNode) != 0: return {"reason":"조건 노드 %d" % int(row.SpellCompositionNode)}
	if not profile.costs.is_empty() or int(row.SpellMaterialItemAmount) != 0 or int(row.MPCost) != 0 or int(row.HPCost) != 0: return {"reason":"패시브 비용 행"}
	var native_class := int(bindings.class_ids.get(job, -1))
	var weapons: Array[int] = []
	var requires: Array[String] = []
	var buff_ids: Array[int] = []
	var children: Array = []
	var toggled: Dictionary = {}
	var on_groups: Array[int] = []
	var skipped: Dictionary = {}
	for entry: Dictionary in profile.bonuses:
		if int(entry.link.MinSpellLevel) != 0: continue
		var name: String = str(entry.type.Name)
		# TWILIGHT 근사 (4, 근거 약함): a #OFF/#ON toggle passive has no toggle UI here, so
		# learning it is treated as ON — the ON spell (ChangeSpecialSpellClassID /
		# ToggleOnSpellClassID, same value) is merged like a child passive.
		if name in ["ChangeSpecialSpellClassID","ToggleOnSpellClassID"] and APPROX_EXTRA_EFFECTS and _source_integer(entry.bonus.Value):
			if toggled.has(int(entry.bonus.Value)): continue
			toggled[int(entry.bonus.Value)] = true
			name = "SpellClassID"
		if name == "SpellClassID" and APPROX_CHILD_PASSIVES and child_depth < 3 and int(entry.bonus.BonusApplicationTypeID) == 0 and _source_integer(entry.bonus.Value):
			# TWILIGHT 근사 "묶음 하위 주문": a passive made of child passives takes
			# each child's own rows (with the child's own weapon/prerequisite rows).
			var built: Dictionary = _source_profile(int(entry.bonus.Value)).get("profile",{})
			var sub: Dictionary = source_approx_passive("", job, built, child_depth + 1, owner_id, beside) if not built.is_empty() else {"reason":"하위 주문 %d 없음" % int(entry.bonus.Value)}
			if sub.has("reason") and _lenient_children:
				skipped["하위 주문 %d" % int(entry.bonus.Value)] = 1
				continue
			if sub.has("reason"): return {"reason":"하위 주문 %d: %s" % [int(entry.bonus.Value), str(sub.reason)]}
			if toggled.has(int(entry.bonus.Value)): on_groups.append(int(sub.group.get("id",-1)))
			children.append(sub)
			continue
		if name in (basic.get("beside",{}).get(owner_id,{}) if beside else direct).get("skip_spell_bonus",[]): continue
		if name not in policy.get("spell_bonus_allowed",[]): return {"reason":"주문 보너스 %s" % name}
		if not _source_integer(entry.bonus.Value): return {"reason":"%s 값" % name}
		match name:
			"BuffClassID": buff_ids.append(int(entry.bonus.Value))
			"RequiredSpellClassID":
				var required := record_for_spell(int(entry.bonus.Value))
				if required.is_empty(): return {"reason":"선행 주문 %d 미연결" % int(entry.bonus.Value)}
				if required not in requires: requires.append(required)
			"WeaponType": weapons.append(int(entry.bonus.Value))
			"WeaponGroup": weapons.append_array(weapon_group_types(int(entry.bonus.Value)))
	if buff_ids.is_empty() and children.is_empty(): return {"reason":"버프 연결 없음"}
	var receivers: Dictionary = policy.get("receivers",{})
	if basic.get("ids",{}).has(owner_id) or not direct.is_empty(): receivers = receivers.merged(basic.get("receivers",{}))
	var rows: Array = []
	var invokes: Array = []
	var transforms: Array = []
	var ignored: Dictionary = skipped
	var group: Dictionary = {}
	for buff: Dictionary in profile.buffs:
		if int(buff.row.ID) not in buff_ids: continue
		# The #OFF buff the #ON buff takes away (RemoveBuffGroup): never both.
		var off: bool = buff.bonuses.any(func(entry: Dictionary) -> bool: return str(entry.type.Name) == "RemoveBuffGroup" and int(entry.bonus.Value) in on_groups)
		for key: String in buff.row:
			if not key.begins_with("IsEraseOn") or key == "IsEraseOnTimeEnd": continue
			var flag: Variant = buff.row[key]
			if (typeof(flag) == TYPE_BOOL and flag) or (typeof(flag) in [TYPE_INT,TYPE_FLOAT] and float(flag) != 0.0): return {"reason":"버프 해제 조건 %s" % key}
		if bool(buff.row.get("IsBuffGroup", false)):
			var group_row: Dictionary = SOURCE_ROWS.row("BuffGroup", int(buff.row.get("BuffGroupID",-1)))
			var candidate := {"id":int(buff.row.get("BuffGroupID",-1)),"overlap":group_row.get("IsAllowOverlap") == true,"priority":int(buff.row.get("BuffGroupPriority",0)),"buff_id":int(buff.row.ID)}
			if group.is_empty() or int(candidate.priority) > int(group.priority): group = candidate
		for entry: Dictionary in buff.bonuses:
			if int(entry.link.get("MinSpellLevel",0)) != 0: continue
			var cls := int(entry.link.get("CharacterClass",0))
			if cls != 0 and cls != native_class: continue
			var name: String = str(entry.type.Name)
			var at := int(entry.bonus.BonusApplicationTypeID)
			var target := int(entry.bonus.BonusApplicationTargetID)
			var level := int(entry.link.get("CharacterLevel",0))
			if not _source_integer(entry.bonus.Value): ignored[name] = int(ignored.get(name,0)) + 1; continue
			var value := float(entry.bonus.Value)
			if name.begins_with("PVP") and not receivers.has(name): ignored[name] = int(ignored.get(name,0)) + 1; continue
			if name in ["WeaponType","WeaponGroup"] and at == 0 and target == 0:
				if name == "WeaponType": weapons.append(int(value))
				else: weapons.append_array(weapon_group_types(int(value)))
				continue
			if name == "SpellTransformID" and at == 1 and APPROX_TRANSFORMS:
				# TWILIGHT 근사: "스킬 대체" — casting the bound skill of SpellClass
				# `target` runs this SpellClass instead (when it reduces to the
				# damage / debuff / self buff effects).
				# The cast itself follows the whole chain at resolve time
				# (spell_swaps / replace_cast), a spell inside another one included
				# (52591, 64941); `record` is "" for those.
				if SOURCE_ROWS.row("SpellClass", int(value)).is_empty(): ignored["스킬 대체 %d" % int(value)] = 1
				else: transforms.append({"from_spell":target,"record":record_for_spell(target),"to_spell":int(value),"level":level})
				continue
			if name == "InvokeOption" and at == 10:
				# Its options run elsewhere (source_approx523.json invokes.own_path).
				var invoke := _approx_invoke(target, value, level) if not policy.get("invokes",{}).get("own_path",{}).has(owner_id) else {"reason":"발동을 따로 실행"}
				if invoke.has("reason"): ignored[str(invoke.reason)] = int(ignored.get(str(invoke.reason),0)) + 1
				else:
					if invoke.has("every"):
						for count: Dictionary in buff.bonuses:
							if str(count.type.Name) == "MaxStackAttackCountForInvokeAttackCountSpell": invoke["every"] = int(count.bonus.Value)
					if off: invoke["toggle_off"] = true
					invokes.append(invoke)
				continue
			if off: continue
			var read: Array = _receiver_rows(entry, receivers) if not bool(receivers.get(name,{}).get("self_only",false)) else []
			if read.is_empty(): ignored[name] = int(ignored.get(name,0)) + 1
			rows.append_array(read)
	if invokes.any(func(invoke: Dictionary) -> bool: return invoke.has("every")): ignored.erase("MaxStackAttackCountForInvokeAttackCountSpell")
	for sub: Dictionary in children:
		# A child keeps its own weapon row, prerequisites and BuffGroup: each is
		# its own part, chosen in approx_parts and skill_catalog._ensure_stat_index.
		for source: Dictionary in sub.rows + sub.invokes + sub.transforms:
			var merged: Dictionary = source.duplicate(true)
			if merged.has("weapons") and merged.weapons.is_empty(): merged.weapons = sub.weapons.duplicate()
			if not merged.has("part"): merged["part"] = int(sub.spell_id)
			if not merged.has("group") and not sub.group.is_empty() and not bool(sub.group.get("overlap",true)): merged["group"] = sub.group
			if not sub.requires.is_empty():
				var needed: Array = merged.get("requires",[]).duplicate()
				for required: String in sub.requires:
					if required not in needed: needed.append(required)
				merged["requires"] = needed
			if merged.has("stat"): rows.append(merged)
			elif merged.has("to_spell"): transforms.append(merged)
			else: invokes.append(merged)
		for key: String in sub.ignored: ignored[key] = int(ignored.get(key,0)) + int(sub.ignored[key])
	_settle_toggle_off(invokes)
	var steps: Dictionary = {}
	if direct.has("steps") and id == owner_id:
		# Its values follow the number of other auras learned (컨트롤 오라).
		steps = {"chain":direct.steps.chain, "others":direct.steps.others, "rows":[]}
		for spell: Variant in direct.steps.spells:
			var step: Dictionary = source_approx_passive("", job, _source_profile(int(spell)).get("profile",{}), 1, owner_id)
			if step.has("reason"): return step
			steps.rows.append(step.rows)
	if rows.is_empty() and invokes.is_empty() and transforms.is_empty() and steps.is_empty(): return {"reason":"받는 곳이 있는 수치 없음(" + ", ".join(PackedStringArray(ignored.keys())) + ")"}
	if child_depth > 0:
		return {"spell_id":int(row.ID),"rows":rows,"invokes":invokes,"transforms":transforms,"weapons":weapons,"requires":requires,"group":group,"minimum_level":0,"ignored":ignored}
	var minimum := -1
	var required_card := 0
	for limit: Dictionary in profile.learn_limits:
		if int(limit.ClassID) != native_class or bool(limit.IsTutorialSpell): continue
		if int(limit.CharacterPolymorphGradeID) != 0: return {"reason":"학습 변신 등급 조건"}
		# TWILIGHT 근사: LimitBuffCardID = that card owned (card_requirement523, checked by skill_catalog.owned).
		if int(limit.LimitBuffCardID) != 0: required_card = int(limit.LimitBuffCardID)
		minimum = int(limit.CharacterMinLevel)
	if minimum < 0: return {"reason":"이 직업의 SpellLearnLimit 행 없음"}
	var unique_weapons: Array[int] = []
	for weapon: int in weapons:
		if weapon not in unique_weapons: unique_weapons.append(weapon)
	var result: Dictionary = {"spell_id":int(row.ID),"rows":rows,"invokes":invokes,"transforms":transforms,"weapons":unique_weapons,"requires":requires,"group":group,"minimum_level":minimum,"ignored":ignored,"required_card":required_card}
	if not steps.is_empty(): result["steps"] = steps
	if direct.has("upgrade") and id == owner_id:
		# Another learned skill's child spell replaces these rows: the same
		# non-overlap BuffGroup with a higher priority (어스 실드 with 피닉스).
		var better: Dictionary = source_approx_passive("", job, _source_profile(int(direct.upgrade.spell_id)).get("profile",{}), 1, owner_id)
		if not better.has("reason"): result["upgrade"] = {"skill":str(direct.upgrade.skill),"rows":better.rows}
	return result

## An #OFF invoke stands in only while the #ON one cannot pay its material
## (슈퍼 소닉 16992 / 16982: 에테르 결정체 3); there is no switch, ON is the rule.
static func _settle_toggle_off(invokes: Array) -> void:
	var on: Array = invokes.filter(func(invoke: Dictionary) -> bool: return invoke.has("part") and invoke.has("items"))
	for index: int in range(invokes.size() - 1, -1, -1):
		if not bool(invokes[index].get("toggle_off",false)): continue
		if on.is_empty(): invokes.remove_at(index)
		else: invokes[index]["unless_items"] = on[0].items

## The passive an active spell brings while it is learned
## (ActiveSpellPassiveSpellClassID): 세인트 이뮨 41501 → 119164, 고스트 바디
## 63224 → 94533. Child passives without a receiver are left out. The same
## entry format as source_approx_passive.
var _lenient_children: bool = false
func source_active_passive(id: String, job: String) -> Dictionary:
	var profile: Dictionary = profile_of(id)
	if profile.is_empty() or approx_rules().get("basic_passives",{}).get("held",{}).has(id): return {}
	if int(profile.row.SpellTypeID) == 3:
		# basic_passives.beside: the public profile still runs the parts of this
		# passive that have no reader; its original stat rows count with it.
		var entry: Dictionary = approx_rules().get("basic_passives",{}).get("beside",{}).get(id,{})
		_lenient_children = true
		var own: Dictionary = source_approx_passive(id, job, {}, 0, id, true) if bool(entry.get("rows",not entry.is_empty())) else {"reason":""}
		_lenient_children = false
		if own.has("reason") or own.rows.is_empty(): return {}
		own.invokes = []
		own["drop"] = entry.get("drop",[])
		return own
	for entry: Dictionary in profile.bonuses:
		if str(entry.type.Name) != "ActiveSpellPassiveSpellClassID" or int(entry.link.MinSpellLevel) != 0 or not _source_integer(entry.bonus.Value): continue
		_lenient_children = true
		var spec: Dictionary = source_approx_passive("", job, _source_profile(int(entry.bonus.Value)).get("profile",{}), 1, "active:" + id)
		_lenient_children = false
		if spec.has("reason") or (spec.rows.is_empty() and spec.invokes.is_empty()): return {}
		spec["drop"] = approx_rules().get("basic_passives",{}).get("beside",{}).get(id,{}).get("drop",[])
		return spec
	return {}

## The separate buffs of a passive for this character: its own rows and each
## child's, without the ones whose prerequisites are not learned.
static func approx_parts(spec: Dictionary, learned: Dictionary) -> Array:
	var own: Dictionary = {"group":spec.get("group",{}),"rows":[],"invokes":[]}
	var parts: Dictionary = {0:own}
	for source: Dictionary in approx_owned_rows(spec, learned) + spec.get("invokes",[]):
		if not source.get("requires",[]).all(func(id: String) -> bool: return int(learned.get(id,0)) > 0): continue
		var part: int = int(source.get("part",0))
		if not parts.has(part): parts[part] = {"group":source.get("group",{}),"rows":[],"invokes":[]}
		parts[part]["rows" if source.has("stat") else "invokes"].append(source)
	return parts.values()

## The lowest level a row asked for and the character had not reached yet
## (skill_catalog _take_next_level).
static var next_level: int = 1 << 30

## Rows that apply at this level/weapon: per bonus type, only the highest
## CharacterLevel threshold at or below the level (replacement, not a sum).
static func approx_level_rows(entries: Array, level: int, weapon: int, spell_weapons: Array) -> Array:
	if not spell_weapons.is_empty() and weapon not in spell_weapons: return []
	var best: Dictionary = {}
	for entry: Dictionary in entries:
		var limit := int(entry.get("level",0))
		if limit > level:
			next_level = mini(next_level, limit)
			continue
		if not entry.get("weapons",[]).is_empty() and weapon not in entry.weapons: continue
		var key := "%s|%s|%s|%s" % [str(entry.get("type",entry.get("option_type",""))),str(entry.get("stat","")),str(entry.get("attack_kinds","")),str(entry.get("by_spell",""))]
		if not best.has(key) or limit > int(best[key].level): best[key] = {"level":limit,"rows":[entry]}
		elif limit == int(best[key].level): best[key].rows.append(entry)
	var result: Array = []
	for key: String in best: result.append_array(best[key].rows)
	return result

## The step an aura-counting passive has: the 글로잉 오라 stages learned in order
## from the first (one learned without its lower stages does not count) and the
## other auras, by its own description.
static func aura_steps(steps: Dictionary, learned: Dictionary) -> int:
	var count: int = 0
	for id: String in steps.chain:
		if int(learned.get(id,0)) <= 0: break
		count += 1
	for id: String in steps.others: count += int(int(learned.get(id,0)) > 0)
	return mini(count, steps.rows.size())

## The rows whose own prerequisites are learned, with an upgrade's rows in the
## place of the same bonus types. Most passives have neither.
static func approx_owned_rows(spec: Dictionary, learned: Dictionary) -> Array:
	if spec.has("steps"):
		var count: int = aura_steps(spec.steps, learned)
		return spec.steps.rows[count - 1] if count > 0 else spec.get("rows",[])
	var rows: Array = spec.get("rows",[])
	if rows.any(func(row: Dictionary) -> bool: return row.has("requires")):
		rows = rows.filter(func(row: Dictionary) -> bool: return row.get("requires",[]).all(func(id: String) -> bool: return int(learned.get(id,0)) > 0))
	var upgrade: Dictionary = spec.get("upgrade",{})
	if upgrade.is_empty() or int(learned.get(upgrade.skill,0)) <= 0: return rows
	var types: Array = upgrade.rows.map(func(row: Dictionary) -> String: return str(row.type))
	return rows.filter(func(row: Dictionary) -> bool: return str(row.type) not in types) + upgrade.rows

static func approx_values(spec: Dictionary, level: int, weapon: int) -> Dictionary:
	var stats: Dictionary = {}
	for entry: Dictionary in approx_level_rows(spec.get("rows",[]), level, weapon, spec.get("weapons",[])):
		stats[str(entry.stat)] = float(stats.get(str(entry.stat),0.0)) + float(entry.value)
	return stats

## The basic class passives (user decision 2026-12-22 "모두 원본대로"; list,
## kept and held ones: source_approx523.json basic_passives): their made-up
## numbers give way to the original BuffBonus rows, through the same level
## brackets, weapon rows and BuffGroup rule as the higher tiers, so a group's
## effect counts once. Without the original definitions the old numbers stay.
func _open_basic_passive(record: Dictionary) -> bool:
	var entry: Dictionary = approx_rules().get("basic_passives",{}).get("ids",{}).get(str(record.get("id","")),{})
	if entry.is_empty(): return false
	var spec := source_approx_passive(str(record.id), str(record.get("class","")))
	if spec.has("reason"): return false
	var kept: Dictionary = entry.get("keep",{})
	for stat: String in kept: spec.rows.append({"type":"kept_" + stat,"stat":stat,"value":float(kept[stat]),"level":0,"weapons":[]})
	record["stats"] = {}
	record["source_approx523"] = spec
	record["basic_original523"] = true
	return true

## A listed passive with no stat row of its own (기가 드라이브: only skill
## replacements, read by transformed_effect): learned, no made-up stats.
func _open_transform_only_passive(record: Dictionary) -> bool:
	var id := str(record.get("id",""))
	var entry: Dictionary = approx_rules().get("basic_passives",{}).get("direct",{}).get(id,{})
	if not bool(entry.get("transform_only",false)) or not has_profile(id): return false
	var job: String = str(record.get("class",""))
	for limit: Dictionary in profile_of(id).learn_limits:
		if int(limit.ClassID) != int(bindings.class_ids.get(job,-1)) or bool(limit.IsTutorialSpell): continue
		_open_approx_passive(record, {"spell_id":int(row_of(id).ID),"rows":[],"invokes":[],"transforms":[],"weapons":[],"requires":[],"group":{},"minimum_level":int(limit.CharacterMinLevel),"ignored":{}})
		record["desc"] = "패시브 · 원본 523 · 전용 스킬 강화(수치 없음)"
		return true
	return false

func _open_approx_passive(record: Dictionary, spec: Dictionary) -> void:
	var parts := PackedStringArray()
	for entry: Dictionary in approx_level_rows(spec.rows, 999, -2, []):
		if not bool(entry.get("quiet",false)): parts.append("%s %s" % [str(entry.type), str(snappedf(float(entry.value),0.01))])
	for index: int in spec.get("steps",{}).get("rows",[]).size():
		parts.append("%d단계 %s" % [index + 1, ", ".join(PackedStringArray(spec.steps.rows[index].map(func(entry: Dictionary) -> String: return "%s %s" % [str(entry.type), str(snappedf(float(entry.value),0.01))])))])
	for invoke: Dictionary in spec.invokes:
		var part: String = "%s 발동 %.1f%%%s" % [str(invoke.option_type), float(invoke.chance)*100.0, (" ×%.2f" % float(invoke.multiplier)) if invoke.has("multiplier") else ""]
		if part not in parts: parts.append(part)
	var summary := "패시브 · 원본 523 수치 + TWILIGHT 근사 해석 · " + " · ".join(parts)
	if not spec.weapons.is_empty(): summary += " · 무기 조건(원본 WeaponType %s)" % str(spec.weapons)
	for transform: Dictionary in spec.get("transforms",[]):
		summary += " · 스킬 대체: 원본 주문 %d → %d" % [int(transform.from_spell), int(transform.to_spell)]
	if not spec.requires.is_empty(): summary += " · 선행 스킬 필요"
	if not spec.ignored.is_empty(): summary += " · 근사 미적용: " + ", ".join(PackedStringArray(spec.ignored.keys()))
	record.merge({"runtime_blocked":false,"activation":"passive","mode":"stats","stats":{},"mp":0,"hp":0,"items":{},
		"minimum_level":int(spec.minimum_level),"local_kind":"source_approx523","desc":summary},true)
	record["source_approx523"] = spec
	if int(spec.get("required_card",0)) != 0: record["approx_required_card"] = int(spec.required_card)
	record["source_direct523"] = {"kind":"passive_approx","spell_id":int(spec.spell_id),"basis":"원본 523 BuffBonus 값 + data/skills/source_approx523.json 해석(TWILIGHT 근사)"}
	record.erase("source_direct523_hold")

## TWILIGHT 근사 active contract (사용자 지시 2026-11-16 "근사치로 다 넣어", 13:46
## PvP 전용 대상 결정): a reference active whose own SpellClass reduces to a
## damage / target debuff / self buff (approx_child_spell, follow-up spells
## allowed) opens with the original MPCost/HPCost, CastDelay cooldown, learn
## level and weapon rows. TargetKind 52 (PC 전용) is applied to monsters
## (user decision 13:46). Area spells, material costs and SpellCost rows stay held.
## TargetKind rows that name oneself or one's own side (Me, Company, Party,
## BloodPledge, PCPartyAndClan, PartyOrBloodPledge(OrAlliance)).
const FRIENDLY_TARGET_KINDS: Array[int] = [1, 4, 5, 6, 172, 458, 472]

const ACTIVE_CHAIN_DEPTH: int = 4

func source_approx_active(id: String, job: String) -> Dictionary:
	var profile: Dictionary = profile_of(id)
	if profile.is_empty() or int(approx_rules().get("schema",0)) != 1: return {"reason":"근사 규칙 파일 없음"}
	if not profile.costs.is_empty(): return {"reason":"대상별 비용 행"}
	var spec: Dictionary = _active_cast(profile.row)
	if spec.has("reason"): return {"reason":str(spec.reason)}
	spec["child"] = CLASS_EXTRAS.with_weapon_hit(id, spec.child)
	var native_class := int(bindings.class_ids.get(job, -1))
	var minimum := -1
	var required_card := 0
	for limit: Dictionary in profile.learn_limits:
		if int(limit.ClassID) != native_class or bool(limit.IsTutorialSpell): continue
		if int(limit.CharacterPolymorphGradeID) != 0: return {"reason":"학습 변신 등급 조건"}
		if int(limit.LimitBuffCardID) != 0: required_card = int(limit.LimitBuffCardID)
		minimum = int(limit.CharacterMinLevel)
	if minimum < 0: return {"reason":"이 직업의 SpellLearnLimit 행 없음"}
	spec.merge({"minimum_level":minimum,"required_card":required_card})
	return spec

## What one cast of a SpellClass is: its cost, material, reuse delay, range,
## area, weapons and effect chain. Of the bound spell, or of the spell that a
## SpellTransformID, a follow-up stage or a cast without a target puts in its
## place. With a "reason" only the row's own numbers are there.
## `placed`: it runs in the place of an opened skill, so a party-wide buff
## counts as one on oneself (매스 이뮨 투 함 77551).
func _active_cast(row: Dictionary, swap: Dictionary = {}, placed: bool = false) -> Dictionary:
	var spell_id: int = int(row.get("ID",0))
	# Cast on oneself, the SpellCost row of TargetKind 1 is the whole cost, its
	# material included (77551 row 271: MP 30, no material).
	var cost: Dictionary = _self_cost(spell_id)
	var spec: Dictionary = {"spell_id":spell_id,"mp":int(cost.get("MPCost",row.get("MPCost",0))),"hp":int(cost.get("HPCost",row.get("HPCost",0))),
		"cooldown":maxf(0.0,float(row.get("CastDelay",0)))/1000.0,"range":maxf(64.0,float(row.get("CastRange",0))*32.0) if not bool(row.get("IsAttackRange",false)) else 240.0,
		"radius":float(row.get("TargetAreaRadius",0)) * 48.0,"targets":_sampled_target_count(row),"pvp_only_to_npc":int(row.get("TargetKindID",0)) == 52,"weapons":[]}
	# Original material cost through the existing reviewed material bridges;
	# without one the spec has no "items".
	var items: Dictionary = {}
	for pair: Array in [["SpellMaterialTypeID","SpellMaterialItemAmount"]] if cost.is_empty() else [1,2,3].map(func(n: int) -> Array: return ["SpellMaterialTypeID%d" % n,"SpellMaterialItemAmount%d" % n]):
		var amount: int = int((row if cost.is_empty() else cost).get(pair[1],0))
		if amount <= 0: continue
		var material := str(int((row if cost.is_empty() else cost).get(pair[0],0)))
		var bridge: Dictionary = bindings.get("material_inventory_keys",{}).get(material, {})
		if bridge.is_empty(): return spec.merged({"reason":"재료 %s 인벤토리 연결 없음" % material})
		if material_holds.has(material): return spec.merged({"reason":"원본 재료 보류 %s" % material})
		items[str(bridge.inventory_key)] = int(items.get(str(bridge.inventory_key),0)) + amount
	spec["items"] = items
	if int(row.SpellTypeID) == 3: return spec.merged({"reason":"패시브"})
	if int(row.get("VPCost",0)) != 0 or int(row.get("MPCostUnit",1)) != 1: return spec.merged({"reason":"VP·비용 단위"})
	if int(row.SpellCompositionNode) != 0: return spec.merged({"reason":"조건 노드 %d" % int(row.SpellCompositionNode)})
	var targeting := int(row.TargettingTypeID)
	if targeting not in [1,2,DIRECTION_TARGETING]: return spec.merged({"reason":"대상 지정 방식 %d" % targeting})
	var child := approx_child_spell(spell_id, ACTIVE_CHAIN_DEPTH, swap)
	if child.has("reason"): return spec.merged({"reason":str(child.reason)})
	child = AREA_BUNDLE.ground(self, child)
	# A joining row without a count of its own (토마호크 114392): the count is on
	# the area spell it runs (115262, SampleTargetMaxCount 4).
	if spec.radius > 0.0 and int(row.get("TargetLimitCount",0)) <= 0 and _spell_value(spell_id, "SampleTargetMaxCount") <= 0 and child.has("pc_area"):
		spec["targets"] = int(child.pc_area.limit)
	# Its own prerequisite is what learning it (or its replacement) asked for.
	for required: int in _spell_values(spell_id).get("RequiredSpellClassID",[]): _drop_requirement(child, required)
	var effect := str(child.get("effect",""))
	# TWILIGHT 근사 (4): self heal / cleanse on oneself; an ally-targeted buff
	# (TargettingType 2) has no party here, so it is cast on oneself (근거 약함).
	if targeting == 1 and effect not in ["self_buff","heal_pct","cleanse"] and float(row.TargetAreaRadius) <= 0.0:
		# 뱅가드 55454: enemy areas of their own beside the caster's buff.
		child = AREA_BUNDLE.read(self, spell_id)
		if child.is_empty(): return spec.merged({"reason":"자기 대상 %s" % effect})
		effect = "self_buff"
	if targeting == 2 and effect in ["self_buff","heal_pct","cleanse"] and not APPROX_EXTRA_EFFECTS: return spec.merged({"reason":"대상 지정 %s" % effect})
	if targeting == 1 and float(row.TargetAreaRadius) > 0.0 and effect == "self_buff" and not placed: return spec.merged({"reason":"범위 자기 버프(파티 대상)"})
	# 2026-11-30 (힐 올 SpellClass 72, TargetKind 5 Party): the dice of a spell
	# aimed at oneself / the party are its recovery, not damage on a monster.
	var friendly: bool = int(row.TargetKindID) in FRIENDLY_TARGET_KINDS
	if friendly and effect == "damage" and not child.has("next") and int(child.get("number",0)) + int(child.get("base",0)) <= 0: return spec.merged({"reason":"회복량 없음"})
	# The weapon row of a bundle is on the spell that strikes (타이탄 스턴 52591,
	# 라그나로크 107863).
	spec.merge({"friendly":friendly,"child":child,"weapons":cast_weapon_types(spell_id, swap)}, true)
	return spec

func _self_cost(spell_id: int) -> Dictionary:
	for cost: Dictionary in SOURCE_ROWS.related("SpellCost","SpellClassID",spell_id):
		if int(cost.get("TargetKindID",0)) == 1 and int(cost.get("MpCostUnit",1)) == 1: return cost
	return {}

## _active_cast of a replacing spell, and a follow-up chain, kept by the spell
## and the replacements its chain meets. A new level, weapon or skill empties
## the catalog's resolved records; the original rows are not read again.
var _cast_memo: Dictionary = {}
var _cast_memo_key: Array = []
func _kept(kind: String, spell_id: int, swap: Dictionary, build: Callable) -> Dictionary:
	_check_memos()
	var key: String = "%s|%d|%s" % [kind, spell_id, _met_swaps(spell_id, swap)]
	if not _cast_memo.has(key): _cast_memo[key] = build.call()
	return (_cast_memo[key] as Dictionary).duplicate(true)

func _check_memos() -> void:
	var sources: Array = [SOURCE_ROWS.cache_generation(), revision, material_holds.hash(), profile_count()]
	if sources == _cast_memo_key: return
	_cast_memo_key = sources
	for memo: Dictionary in [_cast_memo, _chain_memo, _buff_flags_memo, _skill_transforms, _level_memo]: memo.clear()

func placed_cast(row: Dictionary, swap: Dictionary) -> Dictionary:
	return _kept("cast", int(row.ID), swap, func() -> Dictionary: return _active_cast(row, swap, true))

func follow_chain(spell_id: int, depth: int, swap: Dictionary) -> Dictionary:
	return _kept("chain%d" % depth, spell_id, swap, func() -> Dictionary: return approx_child_spell(spell_id, depth, swap))

## The replacements in force on the way through a spell's chain.
func _met_swaps(spell_id: int, swap: Dictionary) -> String:
	if swap.is_empty(): return ""
	var met: PackedStringArray = []
	var open: Array = [spell_id]
	var index: int = 0
	while index < open.size():
		for id: int in _chain_spells(open[index]):
			if not swap.has(id): continue
			met.append("%d>%d" % [id, int(swap[id])])
			if int(swap[id]) not in open: open.append(int(swap[id]))
		index += 1
	return ",".join(met)

## TargettingType 34: a direction, no target (차지(라이징) 114532).
const DIRECTION_TARGETING: int = 34

static func _drop_requirement(chain: Dictionary, required: int) -> void:
	var cursor: Dictionary = chain
	while not cursor.is_empty():
		if cursor.has("requires"):
			cursor["requires"] = (cursor.requires as Array).filter(func(id: int) -> bool: return id != required)
			if cursor.requires.is_empty(): cursor.erase("requires")
		cursor = cursor.get("next",{})

## Level-0 values (application 0/0) of a spell's own rows: name -> [values].
var _spell_values_memo: Dictionary = {}
var _spell_values_generation: int = -1
func _spell_values(spell_id: int) -> Dictionary:
	var generation: int = SOURCE_ROWS.cache_generation()
	if generation != _spell_values_generation: _spell_values_memo.clear(); _spell_values_generation = generation
	if not _spell_values_memo.has(spell_id):
		var result: Dictionary = {}
		for entry: Dictionary in spell_rows(spell_id):
			if int(entry.link.get("MinSpellLevel",0)) != 0 or not _source_integer(entry.bonus.get("Value")): continue
			var name: String = str(entry.type.get("Name",""))
			var at: int = int(entry.bonus.get("BonusApplicationTypeID",0))
			if name in STAGED_ROWS or name == "SpellRangeByWeapon" or (name == "IgnoreCannotCastSkill" and at == 9):
				# [value, target]: combo step, weapon type, buff.
				name += "@"
				if not result.has(name): result[name] = []
				result[name].append([int(entry.bonus.Value), int(entry.bonus.get("BonusApplicationTargetID",0))])
				continue
			if at != 0 or int(entry.bonus.get("BonusApplicationTargetID",0)) != 0: continue
			if not result.has(name): result[name] = []
			result[name].append(int(entry.bonus.Value))
		_spell_values_memo[spell_id] = result
	return _spell_values_memo[spell_id]
const STAGED_ROWS: Array[String] = ["ActiveComboSpell","SpellSuccessCooltime"]

func _spell_value(spell_id: int, name: String, fallback: int = 0) -> int:
	var found: Array = _spell_values(spell_id).get(name, [])
	return int(found[0]) if not found.is_empty() else fallback

## WeaponType / WeaponGroup of the spell, or of the striking spell of its bundle.
func cast_weapon_types(spell_id: int, swap: Dictionary = {}, depth: int = 2) -> Array[int]:
	var result: Array[int] = []
	var values: Dictionary = _spell_values(spell_id)
	for type: int in values.get("WeaponType",[]): result.append(type)
	for group: int in values.get("WeaponGroup",[]): result.append_array(weapon_group_types(group))
	if not result.is_empty() or depth <= 0: return result
	for child: int in values.get("SpellClassID",[]):
		child = int(swap.get(child, child))
		var kind: int = int(SOURCE_ROWS.row("SpellClass", child).get("TargetKindID",0))
		if kind in FRIENDLY_TARGET_KINDS: continue
		var own: Array[int] = cast_weapon_types(child, swap, depth - 1)
		if not own.is_empty(): return own
	return result

## The rules of use on the spell's own rows, for the original route and the
## host records alike: usable while disabled, off when pressed again, weapon,
## shield, range by weapon, its cast without a target and its follow-up stages.
func _apply_cast_rules(record: Dictionary, spell_id: int, swap: Dictionary = {}) -> void:
	var values: Dictionary = _spell_values(spell_id)
	if values.is_empty(): return
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", spell_id)
	# IgnoreCannotCastSpell/Skill open a silence, with IgnoreSpellCannotAttack
	# also a stun and a fear (임페리얼 배리어, 가이아, 이머전시 케어, 고스트 바디).
	var casts: bool = values.get("IgnoreCannotCastSpell",[]) == [1] or (int(row.get("SpellTypeID",0)) == 2 and values.get("IgnoreCannotCastSkill",[]) == [1])
	if casts and values.get("IgnoreSpellCannotAttack",[]) == [1]: record["cast_while_disabled"] = true
	var kinds: Array[String] = []
	var buffs: Array[int] = []
	if casts: kinds.append("silence")
	# 차지(라이징) 60504 (application 9 BuffClass): only under the listed fears
	# and provocations.
	for pair: Array in values.get("IgnoreCannotCastSkill@",[]):
		buffs.append(int(pair[1]))
		var kind: String = _control_kind(buff_flags(int(pair[1])))
		if not kind.is_empty() and kind not in kinds: kinds.append(kind)
	if not kinds.is_empty(): record["cast_while_kinds"] = kinds
	if not buffs.is_empty(): record["cast_while_buffs"] = buffs
	if values.get("RemoveBuffWhenRetry",[]) == [1]: record["remove_on_retry"] = true
	var ranges: Dictionary = {}
	for pair: Array in values.get("SpellRangeByWeapon@",[]): ranges[int(pair[1])] = int(pair[0]) # 22 WeaponType; 0 every weapon
	if not ranges.is_empty(): record["range_by_weapon523"] = ranges
	if int(row.get("MinCastRange",0)) > 0: record["min_range"] = float(row.MinCastRange) * 32.0
	var stages: Dictionary = {}
	var combo: Array = values.get("ActiveComboSpell@",[]).duplicate()
	combo.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) < int(b[1]))
	if not combo.is_empty(): stages["combo"] = combo.map(func(pair: Array) -> int: return int(pair[0]))
	if not stages.is_empty(): record["stages523"] = stages
	_apply_changes(record, spell_id)
	var forward: int = _spell_value(spell_id, "NoTargetTransformSpellClassID")
	if forward <= 0 and _spell_value(spell_id, "IgnoreSelectSigleObjectTarget") == 1 and _spell_value(spell_id, "SpellMoveMultiple") > 0: forward = spell_id
	if forward > 0 and forward != spell_id or forward == spell_id and _spell_value(spell_id, "SpellMoveMultiple") > 0: record["no_target523"] = forward

## RemoveSelectedBySpell ("적 타겟팅 해제"): a cast of this spell makes everyone who
## is after the caster let go (추정 for monsters: 104492 "몬스터 타겟 해제" has
## the same row). Its own row, or the row of a spell its bundle runs
## on the caster (이머전시 케어 57952 -> 57972). 대시 17514 and 대시(트루퍼)
## 105751 are condition nodes: the spells they pick from, 105411 and 105451,
## have the row; so has 87888 of 아수라 87228.
## So does a buff with StopActionByTargetting (쉐도우 하이딩 "NPC 타겟팅 즉시 해제",
## 앱솔루트 배리어, 할루시네이션 77112).
func _stops_pursuers(buff_id: int) -> bool:
	return buff_data(buff_id).get("bonuses",[]).any(func(entry: Dictionary) -> bool:
		return str(entry.type.get("Name","")) == "StopActionByTargetting" and int(entry.link.get("MinSpellLevel",0)) == 0 and int(entry.bonus.get("Value",0)) == 1)
const LETS_GO_NODES: Dictionary = {17514:105411, 105751:105451, 87228:87888}
var _lets_go: Dictionary = {}
var _lets_go_generation: int = -1
func lets_go(spell_id: int, depth: int = 2) -> bool:
	var generation: int = SOURCE_ROWS.cache_generation()
	if generation != _lets_go_generation: _lets_go.clear(); _lets_go_generation = generation
	if not _lets_go.has(spell_id):
		var values: Dictionary = _spell_values(int(LETS_GO_NODES.get(spell_id, spell_id)))
		_lets_go[spell_id] = values.get("RemoveSelectedBySpell",[]) == [1] or values.get("BuffClassID",[]).any(_stops_pursuers) \
			or depth > 0 and values.get("SpellClassID",[]).any(func(child: int) -> bool: return lets_go(child, depth - 1))
	return _lets_go[spell_id]

func _apply_changes(record: Dictionary, spell_id: int) -> void:
	for way: String in ["Success","Fail"]:
		var next: int = _spell_value(spell_id, way + "ChangeSpellClassID")
		if next > 0: record.get_or_add("stages523", {})[way.to_lower()] = [next, clampf(float(_spell_value(spell_id, way + "ChangeSpellProbability", 1000000)) / 1000000.0, 0.0, 1.0)]

## Seconds before a follow-up stage can be used: ComboSpellWarmUpTime (트리니티
## 250 ms) or the SpellSuccessCooltime of the stage before it (데몰리션 500 ms).
func stage_warm_up(spell_id: int) -> float:
	var values: Dictionary = _spell_values(spell_id)
	var after: Array = values.get("SpellSuccessCooltime@",[])
	return float(maxi(_spell_value(spell_id, "ComboSpellWarmUpTime"), int(after[0][0]) if not after.is_empty() else 0)) / 1000.0

## Weapon and shield conditions, on the catalog record: skill_catalog.enabled
## reads them there.
func prepare_cast_conditions(record: Dictionary) -> void:
	var id: String = str(record.get("id",""))
	if not has_profile(id) or str(record.get("activation","")) != "active": return
	var spell_id: int = int(row_of(id).ID)
	if not record.has("approx_weapon_types"):
		var weapons: Array[int] = cast_weapon_types(spell_id)
		if not weapons.is_empty(): record["approx_weapon_types"] = weapons
	var slots: Array = _spell_values(spell_id).get("RequiredEquipSlotID",[])
	if slots.has(SHIELD_SLOT): record["requires_shield523"] = true
const SHIELD_SLOT: int = 19 # EquipSlot ShieldHold

## ---- SpellTransformID (스킬 대체) --------------------------------------
## Every replacement in force for this character, each followed to its end
## (82 -> 55344 -> 55364 -> 55434): {spell: the spell run in its place}. Several
## owned rows for one spell: a non-overlap BuffGroup keeps its highest
## priority (카운터 리벤지 89142 / 56964), then the longest chain wins, so an
## upgrade of an upgrade is reached (333 -> 101591 -> 77551).
func spell_swaps(owned: Callable, learned: Callable, weapon: int, candidates: Variant = null) -> Dictionary:
	var edges: Dictionary = {}
	var best: Dictionary = {}
	var transforms: Dictionary = source_transforms(candidates)
	for from: int in transforms:
		for option: Dictionary in transforms[from]:
			if bool(option.get("buff_only",false)) or not owned.call(str(option.skill)): continue
			if not (option.get("requires",[]) as Array).all(func(spell: int) -> bool: return learned.call(spell)): continue
			if not (option.get("weapons",[]) as Array).is_empty() and weapon not in option.weapons: continue
			if not edges.has(from): edges[from] = []
			edges[from].append(option)
			if int(option.get("group",0)) > 0: best[int(option.group)] = maxi(int(best.get(int(option.group),0)), int(option.priority))
	var steps: Dictionary = {}
	for from: int in edges: steps[from] = edges[from].filter(func(option: Dictionary) -> bool: return int(option.get("group",0)) <= 0 or int(option.priority) >= int(best[int(option.group)])).map(func(option: Dictionary) -> int: return int(option.to))
	var result: Dictionary = {}
	for from: int in steps:
		var path: Array = _longest_swap(from, steps, [from])
		if path.size() > 1: result[from] = path[-1]
	return result

static func _longest_swap(from: int, steps: Dictionary, path: Array) -> Array:
	var best: Array = path
	if path.size() > 8: return path
	for to: int in steps.get(from, []):
		if to in path: continue
		var found: Array = _longest_swap(to, steps, path + [to])
		if found.size() > best.size(): best = found
	return best

## A switch whose row names the spell it casts while OFF (AttackChangeSpellToggleOff,
## 다크 블레이드 34822 -> 88762): the attack of each position, with the spells
## an upgrade puts in their place. Resolved with the record, not at each shot.
## The attack is the worn weapon's: neither spell has a damage row.
func attack_change(record: Dictionary, spell_id: int, swap: Dictionary) -> void:
	var off: int = _spell_value(spell_id, "AttackChangeSpellToggleOff")
	if off <= 0: return
	var on: int = int(swap.get(spell_id, spell_id))
	# The damage scale is on the ON row's buff, or on the buff of its replacement
	# (one BuffGroup). 해석: "공격력 약화" is a common line, so OFF has it too.
	var buff: int = _spell_value(spell_id, "BuffClassID")
	for option: Dictionary in source_transforms(_transform_candidates).get(spell_id, []):
		if int(option.to) == on: buff = int(option.buff)
	var scale: float = 1.0
	for entry: Dictionary in buff_data(buff).get("bonuses", []):
		if str(entry.type.get("Name", "")) != "InvokeOption" or int(entry.link.get("MinSpellLevel", 0)) != 0: continue
		var option: Dictionary = SOURCE_ROWS.row("InvokeOption", int(entry.bonus.get("BonusApplicationTargetID", 0)))
		if option.get("IsAmmoAttack") == true and str(SOURCE_ROWS.row("InvokeOptionType", int(option.get("InvokeOptionTypeID", 0))).get("Name", "")) == "Attack_DamageScaleAfterReduction": scale = float(option.Param1) / 1000000.0
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", off)
	record["runtime_desc"] = "사용하면 %d칸까지 가는 검기를 한 번 발사합니다(MP %d, 재사용 %.0f초). ON이면 일반 공격이 검기로 바뀝니다. 검기 피해는 무기 공격 피해의 %.0f%%입니다. 검기에 맞은 적을 처치하면 재사용 대기 시간이 초기화됩니다." % [int(row.CastRange), int(row.MPCost), float(row.CastDelay) / 1000.0, scale * 100.0]
	record["attack_change523"] = {"on":_attack_change_shot(record, on, scale), "off":_attack_change_shot(record, int(swap.get(off, off)), scale)}

func _attack_change_shot(record: Dictionary, spell_id: int, scale: float) -> Dictionary:
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", spell_id)
	var ammo: int = _spell_value(spell_id, "AmmoClassID")
	var shot: Dictionary = record.duplicate(true)
	for key: String in EFFECT_FIELDS + ["progression523", "reference_approx523", "source_approx523"]: shot.erase(key)
	shot.merge({"activation":"active", "mode":"attack", "shape":"single", "targets":1, "hits":1, "attack_type":"melee", "element":"physical", "items":{},
		"mp":int(row.MPCost), "hp":int(row.HPCost), "cooldown":float(row.CastDelay) / 1000.0, "cast_time":0.42, "range":float(row.CastRange) * 32.0, "range_cells":int(row.CastRange),
		"source523_weapon_attack":true, "after_reduction_scale":scale, "execution_spell_id":spell_id, "source523_effect_row":row, "ammo523":ammo}, true)
	shot.source523["target_kind"] = str(SOURCE_ROWS.row("TargetKind", int(row.TargetKindID)).get("Name", ""))
	shot.source523["cast_group_effective"] = int(row.CastGroupID)
	var mark: Dictionary = _read_kill_debuff(spell_id, 1)
	if not mark.is_empty(): shot["source_kill_debuff"] = mark
	if AVENGER_HOLD_NODE in _spell_values(spell_id).get("SpellClassID", []):
		var hold: Dictionary = follow_chain(AVENGER_HOLDS[0], 0, {})
		if str(hold.get("status", "")) == "hold":
			hold["duration"] = [float(hold.duration[0]), float(_spell_value(AVENGER_HOLDS[-1], "SpellDebuffMaxDuration"))]
			hold["quiet_miss"] = true
			shot["approx_tail523"] = hold
	return shot

## 다크 블레이드(어벤져) 36202 picks one of its hold spells (2, 3 or 4 s, each at
## the same chance) by condition node 814, whose body is not in the tables.
## 해석: any length between them.
const AVENGER_HOLD_NODE: int = 36202
const AVENGER_HOLDS: Array[int] = [116764, 116774, 116784]

## Whether a spell's chain runs any of the replaced spells.
func swap_touches(spell_id: int, swap: Dictionary) -> bool:
	if swap.is_empty(): return false
	return _chain_spells(spell_id).any(func(id: int) -> bool: return swap.has(id))

var _chain_memo: Dictionary = {}
func _chain_spells(spell_id: int, depth: int = ACTIVE_CHAIN_DEPTH) -> Array:
	if depth == ACTIVE_CHAIN_DEPTH and _chain_memo.has(spell_id): return _chain_memo[spell_id]
	var result: Array = [spell_id]
	if depth > 0:
		for entry: Dictionary in spell_rows(spell_id):
			if str(entry.type.get("Name","")) not in ["NextSpellClassID","SpellClassID"] or int(entry.link.get("MinSpellLevel",0)) != 0 or not _source_integer(entry.bonus.get("Value")): continue
			for id: int in _chain_spells(int(entry.bonus.Value), depth - 1):
				if id not in result: result.append(id)
	if depth == ACTIVE_CHAIN_DEPTH: _chain_memo[spell_id] = result
	return result

## The spell a passive search row casts (PassiveCastSpellClassID; SpellCategory
## 102: 파이널 데스 62794 -> 62804), else the spell itself.
func cast_spell_of(spell_id: int) -> int:
	if int(SOURCE_ROWS.row("SpellClass", spell_id).get("SpellCategoryID",0)) != 102: return spell_id
	var cast: int = _spell_value(spell_id, "PassiveCastSpellClassID")
	return cast if cast > 0 else spell_id

## Record fields that belong to one spell's effect; replace_cast drops them all
## before the replacing spell writes its own.
const LEVEL_FIELDS: Array[String] = ["status_level_step", "status_chance_bounds"]
const STATUS_FIELDS: Array[String] = ["status","status_chance","duration_bounds","debuff","source_debuff","status_chance_bounds","status_level_step","resistance","resist_ignore","tick_damage","tick_interval","on_expire","attack_company","taunt_reach","slow"]
const EFFECT_FIELDS: Array[String] = STATUS_FIELDS + (["source_kill_debuff","source_dark_attack","power","hits","source_damage_dice","source523_weapon_based","source523_weapon_attack",
	"approx_child","approx_self_child","approx_tail523","approx_pc_area_after_buff","source_next523","spell_move523","stats","self_stacks","heal","heal_percent","heal_dice","buff_flags","source_self_buff523",
	"cast_while_disabled","cast_while_kinds","cast_while_buffs","remove_on_retry","range_by_weapon523","min_range","stages523","no_target523","break_on_attack","source_spell_ignores"] as Array[String])
const KEPT_REFERENCE_FIELDS: Array[String] = ["reference_visual523","reference_book523","reference_native_material","reference_reset_on_kill"]

## The whole of `spell_id` in the place of this record's cast: cost, material,
## reuse delay, range, area, success chance, duration, damage, buffs, follow-ups
## to the end of the chain and the original sprite row. The record keeps its
## identity (id, name, class, learning). A spell whose effects have no receiver
## changes the row's own numbers only, leaves the base effect and returns false.
## `stage`: a follow-up opened by the cast before it, not a tier in its place;
## it has the status of its own rows or none (쇼크 스턴 55434 -> 55664).
func replace_cast(record: Dictionary, spell_id: int, swap: Dictionary, job: String, stage: bool = false) -> bool:
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", spell_id)
	if row.is_empty() or row.get("TestSpell") != false: return false
	var spec: Dictionary = placed_cast(row, swap)
	var profile: Dictionary = {"row":row,"cast_groups":SOURCE_ROWS.related("SpellChangeCastGroup","SpellClassID",spell_id)}
	var timing: Dictionary = source_cast_timing(profile, job)
	record["mp"] = int(spec.mp)
	record["hp"] = int(spec.hp)
	if spec.has("items"):
		var items: Dictionary = spec.items.duplicate()
		for retained: String in bindings.get("retained_host_items",[]):
			if record.get("items",{}).has(retained): items[retained] = record.items[retained]
		record["items"] = items
	# A condition node's own 10 ms is not the delay of the spell it picks (대시(트루퍼) 105751).
	if int(timing.delay_ms) > 0 and (int(row.SpellCompositionNode) == 0 or int(timing.delay_ms) >= 100): record["cooldown"] = float(timing.delay_ms) / 1000.0
	if has_effect_sprite(row): record["source523_effect_row"] = row
	elif spec.has("child"):
		# A bundle shows the sprite of the first spell it runs that has one.
		var shown: Dictionary = spec.child
		while not shown.is_empty() and not shown.has("effect_spell"): shown = shown.get("next",{})
		if not shown.is_empty(): record["source523_effect_row"] = SOURCE_ROWS.row("SpellClass", int(shown.effect_spell))
	if record.get("source523") is Dictionary:
		record.source523["cast_delay_raw"] = row.CastDelay
		record.source523["mp_cost_raw"] = row.MPCost
		record.source523["hp_cost_raw"] = row.HPCost
		record.source523["cast_range_raw"] = row.CastRange
		record.source523["replaced_by"] = spell_id
		if timing.has("changed_cast"): record.source523["changed_cast"] = timing.changed_cast
		else: record.source523.erase("changed_cast")
	var mode: String = str(record.get("mode",""))
	if mode == "counter": _tell_evade_stage(record, spell_id)
	# A base kept on its public profile (아머 브레이크: its main row has no
	# receiver yet) keeps that effect and its upgrade patch.
	if not spec.has("child") or approx_rules().get("keep_public_profile",{}).has(str(record.get("id",""))):
		var seconds: int = _spell_value(spell_id, "SpellBuffDuration")
		if mode in ["buff","counter","stealth"] and seconds > 0: record["duration"] = float(seconds)
		if mode == "convert" and _spell_value(spell_id, "MPRestoration") > 0: record["mana"] = _spell_value(spell_id, "MPRestoration")
		# What it runs on original rows follows the replacing spell all the same
		# (아머 브레이크(데스티니) 64133, 트루 타겟 (마스터) 33182, 저지먼트(디바인) 118024).
		if record.has("source_debuff") or NODE_STATUS_SPELLS.has(spell_id): _apply_original_status_rows(record, spell_id)
		_apply_kill_debuff_row(record, spell_id)
		_replace_range(record, row, false)
		return false
	# The skill's own spell with a replaced one inside it keeps its weapon hit.
	if int(CLASS_EXTRAS.entry(str(record.get("id",""))).get("weapon_hit",{}).get("spell",0)) == spell_id: spec["child"] = CLASS_EXTRAS.with_weapon_hit(str(record.id), spec.child)
	var child: Dictionary = spec.child
	if mode == "heal" and _replace_heal(record, child): return true
	if mode in ["counter","turn_undead","convert","teleport","summon","detect","taunt","cleanse"] or (mode in ["buff","stealth"] and str(child.effect) in ["damage","debuff","dispel","dash"]):
		if mode in ["counter"] and str(child.effect) == "self_buff": record["duration"] = float(child.duration)
		_replace_range(record, row, false)
		return false
	var host: bool = mode in ORIGINAL_DAMAGE_MODES and not record.has("source_approx523_active") and not record.has("approx_child") and not bool(record.get("reference_approx523",false)) and _host_replaceable(child, mode, record)
	var kept_status: Dictionary = {}
	if mode == "status" and not stage:
		for key: String in STATUS_FIELDS:
			if record.has(key): kept_status[key] = record[key]
	# A buff whose InvokeOption rows are not run keeps the host numbers beside the
	# rows that are. 썬더 아머 70161 runs its own counter instead of them.
	if mode == "buff" and str(child.effect) == "self_buff" and "InvokeOption" in child.get("ignored",[]) \
			and not invoke_rows.buff_invokes(int(child.get("buff_id",0))).any(func(invoke: Dictionary) -> bool: return str(invoke.kind) in ["counter","illusion"]): record["own_stats523"] = record.get("stats",{})
	for key: String in EFFECT_FIELDS: record.erase(key)
	_apply_cast_rules(record, spell_id, swap)
	var below: int = _spell_value(spell_id, "BloodEyeRemainHP") # 파이널 데스 62804: 25 % HP and below
	if host:
		_replace_hit(record, child, mode, row, kept_status)
		_apply_kill_debuff_row(record, spell_id)
		_replace_range(record, row, false)
		return true
	for key: Variant in record.keys():
		if str(key).begins_with("reference_") and str(key) not in KEPT_REFERENCE_FIELDS: record.erase(key)
	var kept: Dictionary = {}
	for key: String in ["desc","runtime_desc","minimum_level","local_kind","approx_weapon_types","items","mp","hp","cooldown","source_direct523"]:
		if record.has(key): kept[key] = record[key]
	_open_approx_active(record, spec)
	var opened: String = str(record.desc)
	record.merge(kept, true)
	record["desc"] = opened
	_apply_original_ignore_flags(record, str(record.mode), spell_id)
	_apply_kill_debuff_row(record, spell_id)
	if below > 0 and below < 100: record["reference_execute_below"] = float(below) / 100.0
	_replace_range(record, row, true)
	return true

## The strike an evasion opens on this buff's slot (invoke_rows.evade_stage), in its text.
func _tell_evade_stage(record: Dictionary, spell_id: int) -> void:
	var stage: Dictionary = invoke_rows.evade_stage(spell_id)
	if stage.is_empty(): return
	var stun: Dictionary = follow_chain(int(stage.spell), ACTIVE_CHAIN_DEPTH, {})
	while not stun.is_empty() and str(stun.get("status","")) != "stun": stun = stun.get("next",{})
	var act: String = "을 공격할 수 있고" if stun.is_empty() else "을 공격해 %.0f%% 확률로 %d~%d초 기절시킬 수 있고" % [float(stun.hit_chance) * 100.0, int(stun.duration[0]), int(stun.duration[1])]
	var text: String = " 회피하면 %.0f초 동안 이 칸으로 적%s, %.0f초마다 다시 열립니다." % [float(stage.seconds), act, float(stage.reuse)]
	for field: String in ["desc","runtime_desc"]: record[field] = str(record.get(field, record.get("desc",""))) + text

func _replace_range(record: Dictionary, row: Dictionary, approx: bool) -> void:
	if int(row.get("TargettingTypeID",0)) != 1 and int(row.get("CastRange",0)) > 0: record["range"] = maxf(64.0 if approx else 0.0, float(row.CastRange) * 32.0)
	if str(record.get("shape","single")) in REFERENCE_AREA_SHAPES and int(row.get("TargetAreaRadius",0)) > 0:
		record["radius"] = float(row.TargetAreaRadius) * 48.0
		if int(row.get("TargetLimitCount",0)) > 0: record["targets"] = _sampled_target_count(row)

## A replacement a host attack/status record can hold in its own fields: one
## hit and, or, one status, with the rest of the chain after it. The hit roll,
## element, critical, resistance and relic steps of the record stay in force.
static func _host_replaceable(child: Dictionary, mode: String, record: Dictionary) -> bool:
	if bool(child.get("dash",false)) or (child.has("pc_area") and str(record.get("shape","single")) not in REFERENCE_AREA_SHAPES): return false
	if str(child.get("effect","")) == "damage": return true
	return mode == "status" and str(child.get("effect","")) == "debuff" and not str(child.get("status","")).is_empty()

func _replace_hit(record: Dictionary, child: Dictionary, mode: String, row: Dictionary, kept_status: Dictionary) -> void:
	var spell_id: int = int(row.ID)
	var node: Dictionary = child
	if str(node.effect) == "damage":
		record["power"] = int(node.base)
		record["source_damage_dice"] = {"number":int(node.number),"sides":int(node.sides),"spell_id":spell_id,"damage_spell_id":int(node.get("effect_spell", node.spell_id))}
		record["attack_type"] = str(node.attack_type)
		if int(node.get("hits",1)) > 1: record["hits"] = int(node.hits)
		if node.has("pc_area"): record["radius"] = float(node.pc_area.radius)
		if bool(node.get("weapon_based",false)): record["source523_weapon_based"] = true
		if bool(node.get("dark",false)): record["source_dark_attack"] = true
		var element: String = str(SOURCE_ELEMENT_CHANNELS.get(str(SOURCE_ROWS.row("ElementalType", int(row.get("ElementalTypeID",0))).get("Name","")),""))
		if mode == "attack" and not element.is_empty(): record["element"] = element
		_apply_original_ignore_flags(record, mode, spell_id)
		node = node.get("next",{})
	var cursor: Dictionary = node
	while not cursor.is_empty() and str(cursor.get("status","")).is_empty(): cursor = cursor.get("next",{})
	if str(node.get("effect","")) == "debuff" and not str(node.get("status","")).is_empty() and not node.has("requires") and not node.has("wait") and not node.has("pc_area") and not node.has("on_expire"):
		_write_status(record, node, node.get("modifiers",{}).duplicate(true))
		node = node.get("next",{})
	elif cursor.is_empty() and not kept_status.is_empty(): record.merge(kept_status, true) # no status in the whole chain: the base status stays
	elif mode == "status": record["mode"] = "attack"
	if not node.is_empty(): record["approx_tail523"] = node.duplicate(true)

## 클리어(베테랑) 56284: heal, release and self buff of the replacing bundle in
## the heal record's own fields.
func _replace_heal(record: Dictionary, child: Dictionary) -> bool:
	var percent: float = -1.0
	var statuses: Array = []
	var stats: Dictionary = {}
	var duration: float = 0.0
	var cursor: Dictionary = child
	while not cursor.is_empty():
		match str(cursor.effect):
			"heal_pct":
				percent = float(cursor.percent) / 100.0
				statuses.append_array(cursor.get("statuses",[]))
			"cleanse": statuses.append_array(cursor.get("statuses",[]))
			"self_buff": stats.merge(cursor.stats); duration = maxf(duration, float(cursor.duration))
			_: return false
		cursor = cursor.get("next",{})
	# The amount of a RestorationID is not in the tables: the record's own stays
	# (엘리멘탈 큐어 121572), the rest of the bundle still applies.
	if percent >= 0.0:
		for key: String in ["heal_dice","runtime_desc"]: record.erase(key)
		record.merge({"heal":0,"heal_percent":percent}, true)
		record["desc"] = "HP %.0f%% 회복%s%s" % [percent * 100.0, " · 상태 이상 해제" if not statuses.is_empty() else "", " · 강화 %.0f초" % duration if not stats.is_empty() else ""]
		record["runtime_desc"] = record.desc
	statuses = statuses.filter(func(kind: String) -> bool: return kind != "provoke")
	if not statuses.is_empty() or percent >= 0.0: record["statuses"] = statuses
	if not stats.is_empty(): record.merge({"stats":stats,"duration":duration}, true)
	return true

## 사용자 결정 B 2026-12-10: a self-buff active whose bundle also strikes enemy
## PCs around the caster (우라칸 70091: 107823 둔화, 107843 번개 표식
## TargetLimitCount 4, 107203 광역 대미지, all TargetKind 352 radius 3) runs
## those damage/debuff children on monsters: radius = the largest child radius,
## count = the smallest positive TargetLimitCount among them. {} otherwise.
func _pc_area_after_buff(child: Dictionary) -> Dictionary:
	var nodes: Array = []
	var radius: float = 0.0
	var limit: int = 0
	var cursor: Dictionary = child.get("next", {})
	while not cursor.is_empty():
		var row: Dictionary = SOURCE_ROWS.row("SpellClass", int(cursor.get("spell_id",0)))
		if str(cursor.get("effect","")) in ["damage","debuff"] and int(row.get("TargetKindID",0)) in PC_AREA_TARGET_KINDS and float(row.get("TargetAreaRadius",0)) > 0.0:
			var node: Dictionary = cursor.duplicate(true)
			node.erase("next")
			node.erase("pc_area")
			nodes.append(node)
			radius = maxf(radius, float(row.TargetAreaRadius))
			if int(row.get("TargetLimitCount",0)) > 0: limit = int(row.TargetLimitCount) if limit <= 0 else mini(limit, int(row.TargetLimitCount))
		for limited: int in _bundle_limits(int(cursor.get("spell_id",0))):
			limit = limited if limit <= 0 else mini(limit, limited)
		cursor = cursor.get("next", {})
	# The count can sit on a bundle child that has no monster effect of its
	# own (우라칸 107843 번개 표식, TargetLimitCount 4): read the bundle rows.
	for bundled: int in _spell_values(int(child.get("spell_id",0))).get("SpellClassID",[]):
		for limited: int in _bundle_limits(bundled):
			limit = limited if limit <= 0 else mini(limit, limited)
	if nodes.is_empty() or limit <= 0: return {}
	return {"radius":radius * 48.0, "limit":limit, "nodes":nodes}

## TargetLimitCount of enemy-PC rows in this spell's own effect row only.
func _bundle_limits(spell_id: int) -> Array[int]:
	var out: Array[int] = []
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", spell_id)
	if int(row.get("TargetKindID",0)) in PC_AREA_TARGET_KINDS and int(row.get("TargetLimitCount",0)) > 0 and float(row.get("TargetAreaRadius",0)) > 0.0: out.append(int(row.TargetLimitCount))
	return out

## Targets of an approximated area active: SampleTargetMaxCount (the count
## actually struck among the candidates; 골든 플레이트 73102: 4, its text
## "적 PC 4인") when it is below TargetLimitCount (73102: 5), else
## TargetLimitCount, else 8 (TWILIGHT default).
func _sampled_target_count(row: Dictionary) -> int:
	var limit: int = int(row.get("TargetLimitCount",0))
	for sampled: int in _spell_values(int(row.get("ID",0))).get("SampleTargetMaxCount",[]):
		if sampled > 0 and (limit <= 0 or sampled < limit): return sampled
	return limit if limit > 0 else 8

const STATUS_NAMES: Dictionary = {"stun":"기절","hold":"속박","fear":"공포","silence":"침묵","poison":"중독"}

## Effects of a chain that act on the caster: once per cast, whatever it struck.
const SELF_EFFECTS: Array[String] = ["self_buff","heal_pct","cleanse"]

func _open_approx_active(record: Dictionary, spec: Dictionary) -> void:
	var child: Dictionary = spec.child
	var effect := str(child.effect)
	var parts := PackedStringArray()
	var cursor: Dictionary = child
	while not cursor.is_empty():
		match str(cursor.get("effect","")):
			"damage": parts.append(("HP %d+%dd%d 회복" if bool(spec.get("friendly",false)) and cursor == child else "피해 %d+%dd%d") % [int(cursor.base),int(cursor.number),int(cursor.sides)])
			"debuff":
				var status_name: String = "도발" if cursor.has("taunt_reach") else str(STATUS_NAMES.get(str(cursor.get("status","")), ""))
				if not status_name.is_empty(): parts.append("대상 %s (%.0f~%.0f초)" % [status_name,float(cursor.duration[0]),float(cursor.duration[1])])
				else: parts.append("대상 약화 %s (%.0f~%.0f초)" % [str(cursor.modifiers.keys()),float(cursor.duration[0]),float(cursor.duration[1])])
			"self_buff": parts.append("자기 강화 %s (%.0f초)" % [str(cursor.stats.keys()),float(cursor.duration)])
			"heal_pct": parts.append("HP %.0f%% 회복" % float(cursor.percent))
			"cleanse": parts.append("상태 이상 해제")
			"dispel": parts.append("대상 강화 효과 해제")
			"dash": parts.append("대상에게 이동")
			"ground": parts.append(str(cursor.text))
		cursor = cursor.get("next",{})
	var summary := "액티브 · 원본 523 수치 + TWILIGHT 근사 · " + " → ".join(parts)
	summary = CLASS_EXTRAS.described(str(record.get("id","")), summary)
	if lets_go(int(spec.spell_id)): summary += " · 적 타겟팅 해제"
	var mark: int = _spell_value(int(spec.spell_id), "SaveLocation")
	if mark > 0: summary += " · %d초 안에 다시 누르면 출발한 자리로 이동, 쓰지 않으면 재사용 대기 초기화" % mark
	if bool(spec.pvp_only_to_npc): summary += " · 원본 PC 전용 대상 → 몬스터에 적용(사용자 결정 2026-11-16)"
	var runtime: Dictionary = {"runtime_blocked":false,"activation":"active","mp":int(spec.mp),"hp":int(spec.hp),"items":spec.get("items",{}).duplicate(),"cooldown":float(spec.cooldown),
		"minimum_level":int(spec.get("minimum_level",0)),"local_kind":"source_approx523_active","desc":summary,"range":float(spec.range)}
	if effect == "self_buff":
		runtime.merge({"mode":"buff","stats":child.stats.duplicate(true),"duration":float(child.duration),"shape":"self"})
		# Every other self part of the bundle (고스트 바디, 어쌔신 104031 ...).
		var others: Array = []
		var rest: Dictionary = child.get("next",{})
		while not rest.is_empty():
			if str(rest.effect) in SELF_EFFECTS: others.append(rest)
			rest = rest.get("next",{})
		var self_chain: Dictionary = _join_chains(others.map(func(node: Dictionary) -> Dictionary: var one := node.duplicate(true); one.erase("next"); return one))
		if not self_chain.is_empty(): runtime["approx_self_child"] = self_chain
		var area_after: Dictionary = child.own_areas523 if child.has("own_areas523") else _pc_area_after_buff(child)
		if not area_after.is_empty(): runtime["approx_pc_area_after_buff"] = area_after
		if area_after.has("text"): runtime["desc"] = summary + " · " + str(area_after.text)
	elif effect == "damage" and bool(spec.get("friendly",false)) and not child.has("next"):
		# TWILIGHT 근사: the original dice heal the caster (no party here).
		runtime.merge({"mode":"heal","shape":"self","heal":0,"heal_percent":0.0,
			"heal_dice":_heal_sp(int(child.get("effect_spell", child.get("spell_id", spec.spell_id)))).merged({"base":int(child.get("base",0)),"number":int(child.get("number",0)),"sides":int(child.get("sides",0)),"average":false})})
		record.erase("approx_child")
	elif effect == "cleanse" and str(profile_of(str(record.get("id",""))).get("target_kind",{}).get("Name","")) == "InvisibleObject":
		# 2026-12-06 "미구현 스킬": 디텍션 (TargetKind InvisibleObject) was opened as a
		# zero-power area "attack" whose cleanse child only touched the caster, so a
		# cast did nothing. It reveals concealed monsters through the existing
		# detect owner; its rows keep nobody from hiding again (that is 카운터 디텍션 804).
		runtime.merge({"mode":"detect","shape":"self_circle","radius":float(spec.get("radius",420.0)) if float(spec.get("radius",0.0)) > 0.0 else 420.0,"duration":8.0})
		runtime["desc"] = str(runtime.desc).replace("상태 이상 해제","범위 내 은신 탐지")
		record.erase("approx_child")
	elif effect in ["heal_pct","cleanse"] and float(spec.get("radius",0.0)) <= 0.0:
		runtime.merge({"mode":"buff","stats":{},"duration":0.1,"shape":"self","approx_self_child":child.duplicate(true)})
	else:
		var shape := "single"
		# The hit kind of the bundle, whatever child comes first (프라임 소드: its mark).
		var hit: Dictionary = child
		while str(hit.get("effect","")) != "damage" and hit.has("next"): hit = hit.next
		if float(spec.get("radius",0.0)) > 0.0: shape = "self_circle" if int(SOURCE_ROWS.row("SpellClass", int(spec.spell_id)).get("TargettingTypeID",2)) == 1 else "target_circle"
		runtime.merge({"mode":"attack","shape":shape,"targets":1 if shape == "single" else int(spec.get("targets",8)),"radius":float(spec.get("radius",0.0)),
			"attack_type":str(hit.get("attack_type","magic")),"power":int(hit.get("base",0)),"approx_child":child.duplicate(true)})
	if not spec.weapons.is_empty():
		var names: Array = []
		for weapon: int in spec.weapons:
			var local := str(SOURCE_ROWS.row("WeaponType", weapon).get("Name",""))
			if not local.is_empty(): names.append(local)
		runtime["approx_weapon_types"] = spec.weapons.duplicate()
	record.merge(runtime, true)
	record["source_approx523_active"] = spec
	if int(spec.get("required_card",0)) != 0: record["approx_required_card"] = int(spec.required_card)
	record["source_direct523"] = {"kind":"active_approx","spell_id":int(spec.spell_id),"basis":"원본 523 SpellClass·Buff 값 + data/skills/source_approx523.json 해석(TWILIGHT 근사)"}
	record.erase("source_direct523_hold")

## TWILIGHT 근사 (지시 2026-11-16, 장비 EquipSpellClassID): ItemBonus `EquipSpellClassID`
## (적용 유형 1 = SpellClass, 값 1) gives the target SpellClass while the item is worn.
## The spell is opened with the active approximation (원본 MP/HP·CastDelay·반경, 효과는
## approx_child_spell) as a skill record "eqspell523_<SpellClass ID>" any class may use
## while one of its items is equipped (skill_catalog.owned). docs/items523_remaining_missing_rules.md 10.2.
const APPROX_EQUIP_SPELLS := true
var equip_spell_items: Dictionary = {}

func equipment_spell_records(jobs: Array) -> Array:
	equip_spell_items = {}
	var out: Array = []
	if not APPROX_EQUIP_SPELLS or SOURCE_ROWS.identity().is_empty(): return out
	var type_id := -1
	for row: Dictionary in SOURCE_ROWS.rows("BonusType"):
		if str(row.get("Name","")) == "EquipSpellClassID": type_id = int(row.ID)
	if type_id < 0: return out
	var bonuses: Dictionary = {}
	var source_bonuses: Array[Dictionary] = SOURCE_ROWS.rows_matching("Bonus", "BonusTypeID", {type_id:true}) if SOURCE_ROWS.integer_field("Bonus", "BonusTypeID") else SOURCE_ROWS.rows("Bonus")
	for row: Dictionary in source_bonuses:
		if int(row.get("BonusTypeID",-1)) == type_id and int(row.get("BonusApplicationTypeID",0)) == 1 and _source_integer(row.get("Value")) and int(row.Value) == 1:
			bonuses[int(row.ID)] = int(row.BonusApplicationTargetID)
	if bonuses.is_empty(): return out
	var links: Array[Dictionary] = SOURCE_ROWS.rows_matching("ItemBonus", "BonusID", bonuses) if SOURCE_ROWS.integer_field("ItemBonus", "BonusID") else SOURCE_ROWS.rows("ItemBonus")
	for row: Dictionary in links:
		if row.get("IsPossession") == true or not bonuses.has(int(row.get("BonusID",-1))): continue
		var item: Dictionary = SOURCE_ROWS.row("ItemClass", int(row.ItemClassID))
		if item.is_empty() or item.get("TestItem") != false: continue
		var spell_id: int = int(bonuses[int(row.BonusID)])
		if not equip_spell_items.has(spell_id): equip_spell_items[spell_id] = {}
		equip_spell_items[spell_id][int(row.ItemClassID)] = true
	var ids: Array = equip_spell_items.keys(); ids.sort()
	for spell_id: int in ids:
		var spell: Dictionary = SOURCE_ROWS.row("SpellClass", spell_id)
		if spell.is_empty() or spell.get("TestSpell") != false: continue
		var child := approx_child_spell(spell_id, ACTIVE_CHAIN_DEPTH)
		if child.has("reason"): continue
		var targeting := int(spell.get("TargettingTypeID",2))
		var effect := str(child.get("effect",""))
		if targeting == 2 and effect in ["heal_pct","cleanse","self_buff"] and not APPROX_EXTRA_EFFECTS: continue
		var title := str(spell.get("Name",""))
		while title.begins_with("["): title = title.substr(title.find("]") + 1).strip_edges()
		var record: Dictionary = {"id":"eqspell523_%d" % spell_id, "name":title + " (장비)", "class":"장비", "classes":jobs.duplicate(), "stage":1, "trigger":"always",
			"equipment_spell523":spell_id, "equipment_spell_items":(equip_spell_items[spell_id] as Dictionary).keys()}
		var spec: Dictionary = {"spell_id":spell_id,"child":child,"weapons":[],"minimum_level":0,"mp":int(spell.get("MPCost",0)),"hp":int(spell.get("HPCost",0)),"items":{},
			"radius":float(spell.get("TargetAreaRadius",0)) * 48.0,"targets":int(spell.TargetLimitCount) if int(spell.get("TargetLimitCount",0)) > 0 else 8,
			"cooldown":maxf(0.0,float(spell.get("CastDelay",0)))/1000.0,"range":maxf(64.0,float(spell.get("CastRange",0))*32.0),"pvp_only_to_npc":false}
		_open_approx_active(record, spec)
		record["local_kind"] = "source_approx523_equip_spell"
		record["desc"] = "장비 착용 중 사용 · " + str(record.get("desc",""))
		out.append(record)
	return out

## Map skills (LandAttribute GivenSpellClassID, type 31; 120 rows): the
## SpellClass a Land gives while the player is inside it (e.g. [도전]턴 언데드,
## [도전][임시]미티어 스트라이크, [월드보스][맵 스킬] 에너지 볼트). Built like
## the equipment spells (same approximation of the original child spell);
## skill_catalog owns one only inside a Land that gives it. A spell the
## approximation cannot express is left out (map_spell_skipped lists why).
const APPROX_MAP_SPELLS := true
var map_spell_skipped: Dictionary = {}

func map_spell_records(jobs: Array) -> Array:
	map_spell_skipped = {}
	var out: Array = []
	if not APPROX_MAP_SPELLS or SOURCE_ROWS.identity().is_empty(): return out
	var ids: Dictionary = {}
	var rows: Array[Dictionary] = SOURCE_ROWS.rows_matching("LandAttribute", "LandAttributeTypeID", {31:true}) if SOURCE_ROWS.integer_field("LandAttribute", "LandAttributeTypeID") else SOURCE_ROWS.rows("LandAttribute")
	for row: Dictionary in rows:
		if int(row.get("LandAttributeTypeID", -1)) == 31 and _source_integer(row.get("Value")) and int(row.Value) > 0: ids[int(row.Value)] = true
	var sorted: Array = ids.keys(); sorted.sort()
	for spell_id: int in sorted:
		var spell: Dictionary = SOURCE_ROWS.row("SpellClass", spell_id)
		if spell.is_empty() or spell.get("TestSpell") != false: map_spell_skipped[spell_id] = "테스트 또는 없는 SpellClass"; continue
		var child := approx_child_spell(spell_id, ACTIVE_CHAIN_DEPTH)
		if child.has("reason"): map_spell_skipped[spell_id] = str(child.reason); continue
		var targeting := int(spell.get("TargettingTypeID",2))
		var effect := str(child.get("effect",""))
		if targeting == 2 and effect in ["heal_pct","cleanse","self_buff"] and not APPROX_EXTRA_EFFECTS: map_spell_skipped[spell_id] = "대상 지정 " + effect; continue
		var title := str(spell.get("Name",""))
		while title.begins_with("["): title = title.substr(title.find("]") + 1).strip_edges()
		var record: Dictionary = {"id":"mapspell523_%d" % spell_id, "name":title if title.contains("맵스킬") or title.contains("맵 스킬") else title + " (맵 스킬)", "class":"맵 스킬", "classes":jobs.duplicate(), "stage":1, "trigger":"always",
			"map_spell523":spell_id}
		var spec: Dictionary = {"spell_id":spell_id,"child":child,"weapons":[],"minimum_level":0,"mp":int(spell.get("MPCost",0)),"hp":int(spell.get("HPCost",0)),"items":{},
			"radius":float(spell.get("TargetAreaRadius",0)) * 48.0,"targets":int(spell.TargetLimitCount) if int(spell.get("TargetLimitCount",0)) > 0 else 8,
			"cooldown":maxf(0.0,float(spell.get("CastDelay",0)))/1000.0,"range":maxf(64.0,float(spell.get("CastRange",0))*32.0),"pvp_only_to_npc":false}
		_open_approx_active(record, spec)
		record["local_kind"] = "source_approx523_map_spell"
		record["desc"] = "이 지역에서 사용 · " + str(record.get("desc",""))
		out.append(record)
	return out

func configure_arguments() -> void:
	var path := ""
	var expected := ""
	var explicit_input := false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--player-skills523-pack="):
			explicit_input = true; path = arg.get_slice("=", 1)
		elif arg.begins_with("--player-skills523-sha256="):
			explicit_input = true; expected = arg.get_slice("=", 1)
	if not explicit_input:
		_load_source_profiles()
		return
	if not load_pack(path, expected): push_warning("Player skills523 pack rejected: " + last_error)

static func _source_integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value)==floorf(float(value)) and absf(float(value))<=9007199254740991.0

static func _canonical_numbers(value: Variant) -> Variant:
	# JSON parsing represents source integers as floats. Normalize only exact
	# integers for serialization; the retained source dictionaries stay untouched.
	if typeof(value)==TYPE_FLOAT and _source_integer(value): return int(value)
	if value is Dictionary:
		var result: Dictionary = {}
		for key: Variant in value: result[key] = _canonical_numbers(value[key])
		return result
	if value is Array:
		var result: Array = []
		for entry: Variant in value: result.append(_canonical_numbers(entry))
		return result
	return value

static func _source_row_json(row: Dictionary, expected: String = "") -> String:
	var normalized: Variant = _canonical_numbers(row)
	for input: Dictionary in [normalized, row]:
		for full_precision: bool in [true, false]:
			var candidate := JSON.stringify(input, "", true, full_precision)
			if expected.is_empty() or candidate.sha256_text() == expected: return candidate
	return ""

static func _source_evidence(detail: Dictionary) -> Dictionary:
	var result: Dictionary = {"link":detail.get("link",{}),"bonus":detail.get("bonus",{}),"type":detail.get("type",{}),"unit":detail.get("unit",{})}
	return result if valid_bonus(result) else {}

func _source_profile(spell_id: int, expected_row_sha: String = "") -> Dictionary:
	var row: Dictionary = SOURCE_ROWS.row("SpellClass",spell_id)
	if row.is_empty(): return {"reason":"source_spell_unavailable"}
	if not preload("res://scripts/quests/source_dummy523.gd").evidence("SpellClass",row).is_empty(): return {"reason":"source_explicit_dummy_declaration"}
	if row.get("TestSpell") is not bool or row.TestSpell: return {"reason":"source_TestSpell_not_false"}
	var row_json: String = _source_row_json(row,expected_row_sha)
	if row_json.is_empty(): return {"reason":"canonical_source_row_sha_mismatch"}
	var detail: Dictionary = SOURCE_SPELLS.describe(spell_id)
	if detail.get("excluded")==true: return {"reason":"source_TestSpell_true"}
	var bonuses: Array = []
	var buff_ids: Array[int] = []
	for entry: Dictionary in _staged_rows("spell", spell_id, detail.get("bonuses",[])):
		var evidence: Dictionary = _source_evidence(entry)
		if evidence.is_empty(): return {"reason":"incomplete_spell_bonus"}
		bonuses.append(evidence)
		# Match the existing compiler's two declared buff edges exactly.
		if str(evidence.type.Name) in ["BuffClassID","SideEffectBuffClassID"]:
			if not _source_integer(evidence.bonus.Value) or int(evidence.bonus.Value)<0: return {"reason":"invalid_buff_reference"}
			var buff_id: int = int(evidence.bonus.Value)
			if buff_id not in buff_ids: buff_ids.append(buff_id)
	buff_ids.sort()
	var buffs: Array = []
	for buff_id: int in buff_ids:
		var buff: Dictionary = SOURCE_BUFFS.describe(buff_id)
		if buff.get("buff_class",{}).is_empty() or buff.get("excluded")==true: return {"reason":"source_buff_unavailable_or_excluded"}
		var buff_bonuses: Array = []
		for entry: Dictionary in _staged_rows("buff", buff_id, buff.get("bonuses",[])):
			var evidence: Dictionary = _source_evidence(entry)
			if evidence.is_empty(): return {"reason":"incomplete_buff_bonus"}
			buff_bonuses.append(evidence)
		buffs.append({"row":buff.buff_class,"bonuses":buff_bonuses})
	return {"profile":{"row":row,"row_json":row_json,
		"learn_limits":SOURCE_ROWS.related("SpellLearnLimit","SpellClassID",spell_id),
		"bonuses":bonuses,"buffs":buffs,
		"costs":SOURCE_ROWS.related("SpellCost","SpellClassID",spell_id),
		"cast_groups":SOURCE_ROWS.related("SpellChangeCastGroup","SpellClassID",spell_id),
		"target_kind":detail.get("references",{}).get("TargetKindID",{}).get("row",{}),
		"targeting_type":detail.get("references",{}).get("TargettingTypeID",{}).get("row",{})}}

func _source_execution_graph(profile: Dictionary) -> Dictionary:
	var root_id: int = int(profile.row.ID)
	if not REVIEWED_EXECUTION_GRAPHS.has(root_id): return {"reason":"execution_graph_not_in_reviewed_compiler"}
	var nodes: Array = []
	for child_id: int in REVIEWED_EXECUTION_GRAPHS[root_id]:
		var built: Dictionary = _source_profile(child_id)
		var node: Dictionary = built.get("profile",{})
		if node.is_empty(): return {"reason":"execution_graph_child:"+str(child_id)+":"+str(built.get("reason","unavailable"))}
		nodes.append(node)
	var option_ids: Array[int] = []
	var sources: Array = [profile]
	sources.append_array(nodes)
	for node: Dictionary in sources:
		var entries: Array = node.bonuses.duplicate()
		for buff: Dictionary in node.buffs: entries.append_array(buff.bonuses)
		# The compiler collects all declared InvokeOption/application10 rows,
		# including conditional rows; it does not execute or flatten conditions.
		for entry: Dictionary in entries:
			if str(entry.type.Name)!="InvokeOption" or entry.bonus.BonusApplicationTypeID!=10: continue
			var target: Variant = entry.bonus.BonusApplicationTargetID
			if not _source_integer(target): return {"reason":"invalid_execution_invoke_reference"}
			if int(target) not in option_ids: option_ids.append(int(target))
	option_ids.sort()
	var invokes: Array = []
	for option_id: int in option_ids:
		var option: Dictionary = SOURCE_ROWS.row("InvokeOption",option_id)
		if option.is_empty(): return {"reason":"execution_invoke_unavailable:"+str(option_id)}
		if not _source_integer(option.get("InvokeOptionTypeID")): return {"reason":"invalid_execution_invoke_type:"+str(option_id)}
		var type: Dictionary = SOURCE_ROWS.row("InvokeOptionType",int(option.InvokeOptionTypeID))
		if type.is_empty(): return {"reason":"execution_invoke_type_unavailable:"+str(option_id)}
		invokes.append({"row":option,"type":type})
	return {"graph":{"root_id":root_id,"spells":nodes,"invokes":invokes}}

## Per-material proof. A malformed public bridge invalidates the whole binding
## file; an original item that is missing, marked TestItem=true or lacks the
## ItemBonus type-89 identity holds only that material (and the skills that
## spend it). Nothing is substituted for a held material.
func source_material_holds(local: Dictionary, only_inventory_key: String = "") -> Dictionary:
	var holds: Dictionary = {}
	if not local.get("material_inventory_keys") is Dictionary: return {"invalid":true,"holds":holds}
	for material: String in local.material_inventory_keys:
		var bridge: Variant = local.material_inventory_keys[material]
		if not bridge is Dictionary or not _source_integer(bridge.get("native_item_id")) or int(bridge.native_item_id)<1 or not bridge.get("inventory_key") is String: return {"invalid":true,"holds":{}}
		if not only_inventory_key.is_empty() and bridge.inventory_key != only_inventory_key: continue
		var held: Dictionary = {"native_item_id":int(bridge.native_item_id),"inventory_key":str(bridge.inventory_key)}
		var item: Dictionary = SOURCE_ROWS.row("ItemClass",int(bridge.native_item_id))
		if item.is_empty(): held["reason"] = "source_item_unavailable"; holds[material] = held; continue
		if item.get("TestItem") is not bool or item.TestItem:
			held["reason"] = "source_TestItem_true" if item.get("TestItem")==true else "source_TestItem_not_bool"
			holds[material] = held; continue
		var found := false
		for link: Dictionary in SOURCE_ROWS.related("ItemBonus","ItemClassID",int(item.ID)):
			var detail: Dictionary = SOURCE_BONUSES.describe(int(link.get("BonusID",-1)))
			var bonus: Dictionary = detail.get("bonus",{})
			# Same native material identity proof as build_player_skills523.py.
			if bonus.get("BonusTypeID")==89 and _source_integer(bonus.get("Value")) and str(int(bonus.Value))==material: found = true
		if not found: held["reason"] = "source_material_identity_unproven"; holds[material] = held
	return {"invalid":false,"holds":holds}

## Strict all-materials proof (kept for callers that require every bridge).
func _source_materials(local: Dictionary) -> bool:
	var checked: Dictionary = source_material_holds(local)
	return not checked.invalid and checked.holds.is_empty()

## True when the bridge(s) for this inventory key are proven in the original.
func material_ready(local: Dictionary, inventory_key: String) -> bool:
	var checked: Dictionary = source_material_holds(local, inventory_key)
	if checked.invalid: return false
	var matched := false
	for material: String in local.material_inventory_keys:
		if str(local.material_inventory_keys[material].inventory_key)!=inventory_key: continue
		matched = true
		if checked.holds.has(material): return false
	return matched

## Material type IDs a profile can spend: SpellClass, SpellCost rows, recovery
## components, reviewed execution-graph spells and their InvokeOption rows.
static func profile_material_types(profile: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var nodes: Array = [profile]
	nodes.append_array(profile.get("components",[]))
	nodes.append_array(profile.get("execution_graph",{}).get("spells",[]))
	var pairs: Array = []
	for node: Dictionary in nodes:
		var row: Dictionary = node.get("row",{})
		pairs.append([row.get("SpellMaterialTypeID",0),row.get("SpellMaterialItemAmount",0)])
		for cost: Dictionary in node.get("costs",[]):
			for index: int in range(1,4): pairs.append([cost.get("SpellMaterialTypeID"+str(index),0),cost.get("SpellMaterialItemAmount"+str(index),0)])
	for invoke: Dictionary in profile.get("execution_graph",{}).get("invokes",[]):
		pairs.append([invoke.get("row",{}).get("MaterialTypeID",0),invoke.get("row",{}).get("MaterialAmount",0)])
	for pair: Array in pairs:
		if not _source_integer(pair[0]) or not _source_integer(pair[1]) or int(pair[0])<=0 or int(pair[1])<=0: continue
		var key := str(int(pair[0]))
		if key not in result: result.append(key)
	return result

func _load_source_profiles() -> void:
	# Re-entry never replaces a supported compiled or already installed snapshot.
	if not profiles.is_empty(): return
	var identity: Dictionary = SOURCE_ROWS.identity()
	if identity.is_empty():
		source_fallback_status = {"state":"unavailable","reason":SOURCE_ROWS.problem()}
		return
	var binding_bytes := FileAccess.get_file_as_bytes(BINDINGS_PATH)
	var local: Variant = JSON.parse_string(binding_bytes.get_string_from_utf8())
	if not local is Dictionary or local.get("schema_version")!=1 or local.get("patch")!=523 or local.get("source_zip_sha256")!=SOURCE_SHA or not local.get("skills") is Dictionary or not local.get("material_inventory_keys") is Dictionary:
		source_fallback_status = {"state":"deferred","reason":"unsupported_public_bindings"}
		return
	var original := SOURCE_ROWS.verified_key()
	# Narrow producer code (current523_bake_producers.gd); global when unknown.
	var code := BAKE.producer_code_key(PROFILE_BAKE)
	if code.is_empty(): code = BAKE.global_code_key()
	var key := BAKE.key([PROFILE_BAKE, original, code, BAKE.engine_key(), str(SOURCE_ROWS.approximate_test_items)]) if not (original.is_empty() or code.is_empty()) else ""
	var stored: Variant = BAKE.read(PROFILE_BAKE, key) if not key.is_empty() else null
	if stored is Dictionary and stored.get("identity") == identity and stored.get("profiles") is Dictionary and not stored.profiles.is_empty() and stored.get("metadata") is Dictionary and stored.get("status") is Dictionary and stored.status.get("state") == "loaded" and stored.status.get("applied") == stored.profiles.keys() and stored.status.get("material_holds") is Dictionary:
		# `stored` is this call's own decode of the bake: adopted without a copy.
		_adopt_original_profiles(stored, local, true)
		return
	var material_check: Dictionary = source_material_holds(local)
	if material_check.invalid:
		source_fallback_status = {"state":"deferred","reason":"native_material_binding_unconfirmed"}
		return
	var held_materials: Dictionary = material_check.holds
	var candidate: Dictionary = {}
	var deferred: Dictionary = {}
	for id: String in local.skills:
		var binding: Dictionary = local.skills[id]
		if not _source_integer(binding.get("spell_id")) or not binding.get("row_sha256") is String:
			deferred[id] = "invalid_public_binding"; continue
		var spell_id: int = int(binding.spell_id)
		var built: Dictionary = _source_profile(spell_id,str(binding.row_sha256))
		var profile: Dictionary = built.get("profile",{})
		if profile.is_empty(): deferred[id] = built.get("reason","source_profile_unavailable"); continue
		if profile.learn_limits.is_empty() or not profile.learn_limits.any(func(limit: Dictionary) -> bool: return limit.get("IsTutorialSpell") == false):
			deferred[id] = "missing_ordinary_source_learn_limit"; continue
		if spell_id in SOURCE_RECOVERY_ROOTS:
			var components: Array = []
			var seen: Dictionary = {}
			for child: Variant in scalar_values(profile,"SpellClassID","SpellClassID"):
				if not _source_integer(child) or int(child)<1:
					deferred[id] = "invalid_recovery_component"; break
				if seen.has(int(child)): continue
				seen[int(child)] = true
				var component: Dictionary = _source_profile(int(child)).get("profile",{})
				if component.is_empty(): deferred[id] = "recovery_component_unavailable"; break
				components.append(component)
			if deferred.has(id): continue
			profile["components"] = components
		if REVIEWED_EXECUTION_GRAPHS.has(spell_id):
			var graph: Dictionary = _source_execution_graph(profile)
			if not graph.has("graph"):
				deferred[id] = graph.get("reason","reviewed_execution_graph_unavailable"); continue
			profile["execution_graph"] = graph.graph
		var issue: String = _profile_problem(id,profile,binding)
		if not issue.is_empty(): deferred[id] = issue; continue
		var spends_held: Array[String] = []
		for material: String in profile_material_types(profile):
			if held_materials.has(material): spends_held.append(material)
		if not spends_held.is_empty(): deferred[id] = "held_source_material:"+",".join(spends_held); continue
		candidate[id] = profile
	source_fallback_status = {"state":"loaded" if not candidate.is_empty() else "deferred","applied":candidate.keys(),"deferred":deferred,"material_holds":held_materials.duplicate(true)}
	if candidate.is_empty(): return
	var metadata: Dictionary = {"classes":SOURCE_ROWS.rows("Class"),"ui_units":SOURCE_ROWS.rows("UIUnit"),
		"buff_groups":SOURCE_ROWS.rows("BuffGroup"),"bonus_application_types":SOURCE_ROWS.rows("BonusApplicationType"),
		"special_resistance_types":SOURCE_ROWS.rows("SpecialResistanceType")}
	var built := {"identity":identity, "profiles":candidate, "metadata":metadata, "status":source_fallback_status}
	if not key.is_empty(): BAKE.write(PROFILE_BAKE, key, built)
	_adopt_original_profiles(built, local)

## `owned`: nothing else holds `snapshot` (a fresh bake decode), so its
## profiles are kept as they are instead of a second deep copy (about 32 MB
## at once on world entry; phone memory report 2026-12-10).
func _adopt_original_profiles(snapshot: Dictionary, local: Dictionary, owned: bool = false) -> void:
	source_fallback_status = snapshot.status
	material_holds = snapshot.status.material_holds.duplicate(true)
	_folded = {}
	profiles = snapshot.profiles if owned else snapshot.profiles.duplicate(true)
	_share_pending = PackedStringArray(profiles.keys())
	_share_pool = {}
	bindings = local.duplicate(true)
	recovery_rules.configure_pack(snapshot.metadata)
	# active_sha256 remains the compiled-pack fingerprint, never the archive SHA.
	source_mode = "original_bound_profiles"
	source_identity = snapshot.identity.duplicate(true)
	revision += 1
	last_error = ""
	# Optional PR269 reader only after this original-profile snapshot is adopted.
	# Its callback status never replaces the active profile/compiled-pack identity.
	relic_source_input_status = RELIC_SOURCE_INPUT.adopt(source_identity)

## Shares equal sub-values of the next pending profiles within the frame
## budget. Each profile Dictionary itself keeps its identity. True while
## profiles remain. A profile of fold_ids is put away instead, here and in
## the reader `staged` made from this one.
func share_profile_values_step(budget_usec: int = SHARE_BUDGET_USEC, staged: RefCounted = null) -> bool:
	if _share_pending.is_empty(): return false
	var started: int = Time.get_ticks_usec()
	while not _share_pending.is_empty() and Time.get_ticks_usec() - started < budget_usec:
		var id: String = _share_pending[_share_pending.size() - 1]
		_share_pending.resize(_share_pending.size() - 1)
		var profile: Variant = profiles.get(id)
		if not profile is Dictionary: continue
		if fold_ids.has(id):
			_fold(id, staged)
			continue
		for key: Variant in (profile as Dictionary).keys():
			var child: Variant = profile[key]
			if child is Dictionary or child is Array: profile[key] = SHARED_VALUES.intern(child, _share_pool, 7)
	if _share_pending.is_empty(): _share_pool = {}
	return not _share_pending.is_empty()

func reject(reason: String) -> bool:
	last_error = reason
	return false

func load_pack(path: String, expected_sha256: String) -> bool:
	# Reject before replacing the current snapshot. No live catalog/save writes.
	if path.is_empty() or expected_sha256.length() != 64: return reject("path and pinned SHA256 required")
	if not FileAccess.file_exists(path): return reject("pack unavailable")
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null or handle.get_length() > MAX_BYTES: return reject("pack unavailable or oversized")
	var bytes := handle.get_buffer(handle.get_length())
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	if hashing.finish().hex_encode() != expected_sha256: return reject("pack SHA256 mismatch")
	var value: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not value is Dictionary: return reject("invalid pack document")
	var pack: Dictionary = value
	if pack.get("schema_version") != 1 or pack.get("patch") != 523 or pack.get("source_zip_sha256") != SOURCE_SHA:
		return reject("unsupported source/schema")
	# This pin has always covered decoded text. Reuse that exact UTF-8
	# string for parsing rather than reopening the bundled bindings file.
	var binding_text: String = FileAccess.get_file_as_string(BINDINGS_PATH)
	if pack.get("bindings_sha256") != binding_text.sha256_text():
		return reject("binding revision mismatch")
	var local: Variant = JSON.parse_string(binding_text)
	if not local is Dictionary or not pack.get("profiles") is Dictionary: return reject("missing bindings/profiles")
	var candidate: Dictionary = pack.profiles
	if candidate.size() != local.skills.size(): return reject("incomplete profile set")
	for id: String in local.skills:
		var issue: String = _profile_problem(id,candidate.get(id),local.skills[id])
		if not issue.is_empty(): return reject(issue)
	for key: String in ["ui_units","buff_groups","bonus_application_types","special_resistance_types"]:
		if pack.has(key):
			if not pack[key] is Array:return reject("invalid recovery metadata")
			for row: Variant in pack[key]:
				if not row is Dictionary:return reject("invalid recovery metadata row")
	_folded = {}
	profiles = candidate.duplicate(true)
	bindings = local.duplicate(true)
	recovery_rules.configure_pack(pack)
	active_sha256 = expected_sha256
	source_mode = "compiled_pack"
	source_identity = {"source_snapshot":"patch523","source_sha256":SOURCE_SHA}
	source_fallback_status = {}
	material_holds = {}
	revision += 1
	last_error = ""
	return true

func _profile_problem(id: String, profile: Variant, binding: Dictionary) -> String:
	# Both input paths retain the original compiled profile validation contract.
	if not profile is Dictionary: return "missing profile " + id
	var row: Variant = _decode_profile_row(id, profile.get("row_json"), binding)
	if row is String: return row
	if row != profile.get("row"): return "source identity mismatch " + id
	return _profile_payload_problem(id, profile, row)

func _decode_profile_row(id: String, row_json: Variant, binding: Dictionary) -> Variant:
	if not row_json is String or row_json.sha256_text() != str(binding.row_sha256):
		return "unreviewed source row " + id
	var row: Variant = JSON.parse_string(row_json)
	if not row is Dictionary or not _source_integer(row.get("ID")) or int(row.ID) != int(binding.spell_id):
		return "source identity mismatch " + id
	return row

func _profile_payload_problem(id: String, profile: Dictionary, row: Dictionary) -> String:
	for key: String in ["learn_limits", "bonuses", "buffs", "costs", "cast_groups"]:
		if not profile.get(key) is Array: return "invalid " + key
	for entry: Variant in profile.bonuses:
		if not valid_bonus(entry): return "invalid spell bonus"
	for buff: Variant in profile.buffs:
		if not buff is Dictionary or not buff.get("row") is Dictionary or not buff.get("bonuses") is Array: return "invalid buff"
		for entry: Variant in buff.bonuses:
			if not valid_bonus(entry): return "invalid buff bonus"
	if profile.has("components"):
		if not profile.components is Array: return "invalid components"
		var child_ids: Dictionary = {}
		for child: Variant in scalar_values(profile,"SpellClassID","SpellClassID"): child_ids[int(child)] = true
		var seen: Dictionary = {}
		if child_ids.size()!=profile.components.size(): return "incomplete component graph"
		for component: Variant in profile.components:
			if not valid_component(component): return "invalid component profile"
			var child_id: int = int(component.row.ID)
			if not child_ids.has(child_id) or seen.has(child_id): return "unexpected component identity"
			seen[child_id] = true
	if profile.has("execution_graph") and not valid_execution(id,profile): return "invalid reviewed execution graph"
	if not profile.get("target_kind") is Dictionary or not _source_integer(profile.target_kind.get("ID")) or profile.target_kind.ID != row.TargetKindID:
		return "target kind mismatch"
	if not profile.get("targeting_type") is Dictionary or not _source_integer(profile.targeting_type.get("ID")) or profile.targeting_type.ID != row.TargettingTypeID:
		return "targeting type mismatch"
	return ""

func valid_execution(id: String, profile: Dictionary) -> bool:
	var graph: Variant=profile.get("execution_graph")
	if not graph is Dictionary or not graph.get("spells") is Array or not graph.get("invokes") is Array:return false
	if progression_rules.graph_for(id,profile).is_empty():return false
	var nodes: Dictionary={int(profile.row.ID):profile}
	for node: Variant in graph.spells:
		if not valid_component(node) or nodes.has(int(node.row.ID)):return false
		nodes[int(node.row.ID)]=node
	var options: Dictionary={}
	for option: Variant in graph.invokes:
		if not option is Dictionary or not option.get("row") is Dictionary or not option.get("type") is Dictionary:return false
		if not option.row.has("ID") or not option.type.has("ID") or int(option.row.get("InvokeOptionTypeID",-1))!=int(option.type.ID) or options.has(int(option.row.ID)):return false
		options[int(option.row.ID)]=option
	var reached: Dictionary={int(profile.row.ID):true}
	for _depth: int in range(nodes.size()):
		for native_id: int in reached.keys():
			var node: Dictionary=nodes[native_id]
			var entries: Array=node.bonuses.duplicate()
			for buff: Dictionary in node.buffs:entries.append_array(buff.bonuses)
			for entry: Dictionary in entries:
				if int(entry.link.MinSpellLevel)!=0:continue
				var child_id:=0
				if str(entry.type.Name) in ["ToggleOnSpellClassID","ChangeSpecialSpellClassID","RepeatingSpellBehavior","NextSpellClassID"] and str(entry.unit.Name)=="SpellClassID" and int(entry.bonus.BonusApplicationTypeID)==0 and int(entry.bonus.BonusApplicationTargetID)==0:child_id=int(entry.bonus.Value)
				elif str(entry.type.Name)=="InvokeOption" and int(entry.bonus.BonusApplicationTypeID)==10:
					var option: Dictionary=options.get(int(entry.bonus.BonusApplicationTargetID),{})
					if not option.is_empty() and int(option.type.get("Param1Unit",0))==12:child_id=int(option.row.Param1)
				if nodes.has(child_id):reached[child_id]=true
	return reached.size()==nodes.size()

static func valid_bonus(value: Variant) -> bool:
	if not value is Dictionary: return false
	for key: String in ["link", "bonus", "type", "unit"]:
		if not value.get(key) is Dictionary: return false
	return value.type.get("Name") is String and value.unit.get("Name") is String and value.bonus.has("Value") and value.bonus.has("BonusApplicationTypeID") and value.bonus.has("BonusApplicationTargetID")

static func valid_component(profile: Variant) -> bool:
	if not profile is Dictionary or not profile.get("row") is Dictionary or not profile.get("row_json") is String:return false
	if JSON.parse_string(profile.row_json)!=profile.row or bool(profile.row.get("TestSpell",true)):return false
	for key: String in ["bonuses","buffs","costs"]:
		if not profile.get(key) is Array:return false
	for entry: Variant in profile.bonuses:
		if not valid_bonus(entry):return false
	for buff: Variant in profile.buffs:
		if not buff is Dictionary or not buff.get("row") is Dictionary or not buff.get("bonuses") is Array:return false
		for entry: Variant in buff.bonuses:
			if not valid_bonus(entry):return false
	return true

## Reference skills whose damage is the listed original effect spell (its
## SpellAttackMultiple is the hit count): 썬더 플릭 → InvokeOption 19073
## Attack_Spell 107273, 나이트메어 → SpellClassIDByUserSettingMode … 101811.
const REFERENCE_SOURCE_EFFECTS := {"lmref_60123ce76d64b94a":107273, "lmref_ed5b82212a7ef89b":101811}
## SpellTransformID precedence is binding order, not the order in which the
## character learned or equipped skills. Record it once with the bindings.
var _binding_order: Dictionary = {}
var _source_transforms: Dictionary = {}
var _source_transforms_generation: int = -1
var _transform_candidates: Variant = null
var _source_hits_memo: Dictionary = {}
var _hits_generation: int = -1

## Gameplay supplies the catalog's stable possible-owned list. It includes
## equipment and Land skills even when currently inactive. Ownership is
## checked live at every edge, including upgrades of an upgraded effect.
## null is the unfiltered query for callers without a character catalog.
func source_transforms(candidates: Variant = null) -> Dictionary:
	var generation: int = SOURCE_ROWS.cache_generation()
	if generation == _source_transforms_generation and is_same(candidates, _transform_candidates): return _source_transforms
	_source_transforms = {}
	_source_transforms_generation = generation
	_transform_candidates = candidates
	if SOURCE_ROWS.not_installed() or not bindings.get("skills") is Dictionary: return _source_transforms
	var ids: Array = []
	if candidates == null:
		ids = bindings.skills.keys()
	else:
		for record: Dictionary in candidates:
			var id: String = str(record.get("id", ""))
			if bindings.skills.has(id): ids.append(id)
		ids.sort_custom(func(a: String, b: String) -> bool: return _binding_order[a] < _binding_order[b])
	# _source_profile already captured these exact SpellBonus and BuffBonus
	# edges. Compiled, missing or mismatched profiles use the original reader.
	var resident: bool = source_mode == "original_bound_profiles" and source_identity == SOURCE_ROWS.identity()
	_check_memos()
	for id: String in ids:
		# The rows of one skill are read once; learning another one only joins them.
		if not _skill_transforms.has(id):
			var spell_id: int = int(bindings.skills[id].get("spell_id", -1))
			var profile: Dictionary = profile_of(id) if resident else {}
			if int(profile.get("row", {}).get("ID", -1)) != spell_id: profile = {}
			var found: Array = []
			_collect_transforms(found, id, spell_id, profile, int(SOURCE_ROWS.row("SpellClass", spell_id).get("SpellTypeID", 0)) != 3, [], [], TRANSFORM_DEPTH)
			_skill_transforms[id] = found
		for pair: Array in _skill_transforms[id]:
			if not _source_transforms.has(pair[0]): _source_transforms[pair[0]] = []
			_source_transforms[pair[0]].append(pair[1])
	return _source_transforms
var _skill_transforms: Dictionary = {}

const TRANSFORM_DEPTH: int = 2

## The SpellTransformID rows of one skill: on its own buff, and on the buffs of
## the passives it is made of (엘리멘탈 마스터 37821 -> 120052) or that come with
## an active skill (피닉스 120542 -> 121132, ActiveSpellPassiveSpellClassID),
## each with that part's own RequiredSpellClassID and weapon rows. buff_only:
## the row sits on the buff a cast gives, so it holds only while that is on.
## The skill's own prerequisite is no condition: owning it answers that.
func _collect_transforms(found: Array, id: String, spell_id: int, profile: Dictionary, buff_only: bool, requires: Array, weapons: Array, depth: int) -> void:
	var spell: Dictionary = profile if not profile.is_empty() else {"bonuses":spell_rows(spell_id)}
	var needs: Array = requires.duplicate()
	var arms: Array = []
	for entry: Dictionary in spell.get("bonuses", []):
		if int(entry.link.get("MinSpellLevel", 0)) != 0 or int(entry.bonus.get("BonusApplicationTypeID", 0)) != 0 or not _source_integer(entry.bonus.get("Value")): continue
		match str(entry.type.get("Name", "")):
			"RequiredSpellClassID": if depth < TRANSFORM_DEPTH: needs.append(int(entry.bonus.Value))
			"WeaponType": arms.append(int(entry.bonus.Value))
			"WeaponGroup": arms.append_array(weapon_group_types(int(entry.bonus.Value)))
	if arms.is_empty(): arms = weapons
	for entry: Dictionary in spell.get("bonuses", []):
		if int(entry.link.get("MinSpellLevel", 0)) != 0 or not _source_integer(entry.bonus.get("Value")): continue
		var name: String = str(entry.type.get("Name", ""))
		if depth > 0 and (name == "ActiveSpellPassiveSpellClassID" or (name == "SpellClassID" and not buff_only)):
			_collect_transforms(found, id, int(entry.bonus.Value), {}, false, needs, arms, depth - 1)
			continue
		if name != "BuffClassID": continue
		var buff_id: int = int(entry.bonus.Value)
		var buff: Dictionary = {}
		for candidate: Dictionary in profile.get("buffs", []):
			if int(candidate.row.ID) == buff_id:
				buff = candidate
				break
		if buff.is_empty(): buff = buff_data(buff_id)
		# SpellTransformProbabilityToNPC / ToPC (디멘션 블레이드 #강타, 12 % / 8 %):
		# not the spell of every cast.
		var by_chance: Dictionary = {}
		for buff_entry: Dictionary in buff.get("bonuses", []):
			if str(buff_entry.type.get("Name", "")).begins_with("SpellTransformProbability") and int(buff_entry.bonus.get("Value", 0)) < 1000000: by_chance[int(buff_entry.bonus.get("BonusApplicationTargetID", 0))] = true
		for buff_entry: Dictionary in buff.get("bonuses", []):
			if str(buff_entry.type.get("Name", "")) != "SpellTransformID" or int(buff_entry.link.get("MinSpellLevel", 0)) != 0: continue
			if int(buff_entry.bonus.get("BonusApplicationTypeID", -1)) != 1 or not _source_integer(buff_entry.bonus.get("Value")) or by_chance.has(int(buff_entry.bonus.get("ID", 0))): continue
			var from: int = int(buff_entry.bonus.get("BonusApplicationTargetID", 0))
			var option: Dictionary = {"to":int(buff_entry.bonus.Value), "skill":id, "buff":buff_id}
			if buff_only: option["buff_only"] = true
			if not needs.is_empty(): option["requires"] = needs
			if not arms.is_empty(): option["weapons"] = arms
			var held: Dictionary = buff.get("row", buff.get("buff_class", {}))
			if bool(held.get("IsBuffGroup", false)) and SOURCE_ROWS.row("BuffGroup", int(held.get("BuffGroupID", -1))).get("IsAllowOverlap") == false:
				option["group"] = int(held.BuffGroupID)
				option["priority"] = int(held.get("BuffGroupPriority", 0))
			found.append([from, option])

## The original SpellAttackMultiple of one SpellClass (1 when it declares none).
func source_attack_multiple(spell_id: int) -> int:
	# A hit count depends on one spell, never on the transformation graph.
	var generation: int = SOURCE_ROWS.cache_generation()
	if _hits_generation != generation:
		_source_hits_memo.clear()
		_hits_generation = generation
	if _source_hits_memo.has(spell_id): return int(_source_hits_memo[spell_id])
	var hits: int = 1
	for entry: Dictionary in spell_rows(spell_id):
		if str(entry.type.get("Name", "")) != "SpellAttackMultiple" or int(entry.link.get("MinSpellLevel", 0)) != 0: continue
		if int(entry.bonus.get("BonusApplicationTypeID", -1)) != 0 or not _source_integer(entry.bonus.get("Value")): continue
		hits = clampi(int(entry.bonus.Value), 1, MAX_SOURCE_HITS)
	_source_hits_memo[spell_id] = hits
	return hits

## Original SpellSplashMultiple of one SpellClass (BonusType 9803, described
## "스플래시 공격 n번 발동 확률"): Value = chance (Percentage unit, UIUnit
## denominator), BonusApplicationType 4 (Value) target = n attacks in total.
## {} when the spell declares none.
func source_splash_multiple(spell_id: int) -> Dictionary:
	var denominator: float = float(recovery_rules.percent_denominator)
	if denominator <= 0: return {}
	for entry: Dictionary in spell_rows(spell_id):
		if str(entry.type.get("Name", "")) != "SpellSplashMultiple" or int(entry.link.get("MinSpellLevel", 0)) != 0: continue
		if int(entry.bonus.get("BonusApplicationTypeID", -1)) != 4 or not _source_integer(entry.bonus.get("Value")): continue
		var count: int = int(entry.bonus.get("BonusApplicationTargetID", 0))
		if count < 2: continue
		return {"chance":clampf(float(entry.bonus.Value) / (denominator * 100.0), 0.0, 1.0), "count":mini(count, MAX_SOURCE_HITS), "spell_id":spell_id}
	return {}

## The effect spell actually cast after the owned skills' SpellTransformID rows
## (owned: Callable(skill_id) -> bool), followed until no owned row applies.
func transformed_effect(spell_id: int, owned: Callable, candidates: Variant = null) -> int:
	var transforms: Dictionary = source_transforms(candidates)
	var current: int = spell_id
	for _step: int in 8:
		var next: int = current
		for option: Dictionary in transforms.get(current, []):
			if owned.call(str(option.skill)) and not option.has("requires"): next = int(option.to); break
		if next == current: break
		current = next
	return current

func evidence_for(id: String) -> Dictionary:
	return profile_of(id).duplicate(true)

static func scalar_values(profile: Dictionary, name: String, unit: String) -> Array:
	var result: Array = []
	for entry: Dictionary in profile.bonuses:
		var link: Dictionary = entry.link
		var bonus: Dictionary = entry.bonus
		if str(entry.type.Name) != name or str(entry.unit.Name) != unit: continue
		if int(link.MinSpellLevel) != 0 or int(bonus.BonusApplicationTypeID) != 0 or int(bonus.BonusApplicationTargetID) != 0: continue
		result.append(bonus.Value)
	return result

## A moving cast can use its direct, base/rule-independent visual ammunition.
## A conditional replacement or another AmmoClassID needs its own resolver.
static func visual_ammo_id(profile: Dictionary) -> int:
	var choices: int = 0
	for entry: Dictionary in profile.get("bonuses", []):
		match str(entry.type.Name):
			"AmmoClassID": choices += 1
			"FirstOfAllAmmoClassID", "ChangeAttackChangeAmmoClassID": return 0
	if choices != 1: return 0
	var candidates: Array = scalar_values(profile, "AmmoClassID", "ItemClassID")
	if candidates.size() != 1 or not _source_integer(candidates[0]): return 0
	return maxi(0, int(candidates[0]))

static func status_confirmed(profile: Dictionary, kind: String) -> bool:
	# Only direct main-buff flags support this narrow projection. Side effects,
	# chained spells and "cannot move" alone cannot establish a stun/hold/fear.
	var main_ids := scalar_values(profile, "BuffClassID", "BuffClassID")
	var flag: String = {"stun":"Stunned", "silence":"CannotCastSpell"}.get(kind, "")
	if flag.is_empty() or main_ids.size() != 1: return false
	for buff: Dictionary in profile.buffs:
		if int(buff.row.ID) != int(main_ids[0]): continue
		for entry: Dictionary in buff.bonuses:
			if str(entry.type.Name) == flag and int(entry.bonus.Value) == 1 and int(entry.bonus.BonusApplicationTypeID) == 0 and int(entry.bonus.BonusApplicationTargetID) == 0:
				return true
	return false

## The reviewed progression adapter can turn a base record into a stats passive.
## Treat every reviewed rule as a candidate until its validated profile is resolved.
func may_project_static_stats(id: String) -> bool:
	return has_profile(id) and progression_rules.rules.has(id)

## The original reuse timing of `profile` for `job`: SpellClass CastDelay (ms)
## and CastGroupID, with this class's SpellChangeCastGroup row applied. A
## change row moves the spell to its CastGroupID and, when it states a
## CastDelay above 0, replaces the delay (마법사: 파이어 볼 500 -> 400, 미티어
## 스트라이크 3000 -> 2400; 신성검사 세인트 크로스 6000 -> 4000). A change row
## with CastDelay 0 only moves the group (마법사 위크니스·사일런스 -> 특수스킬).
## RequiredChangeCastGroupSpellClassID names the spell the change needs (매직
## 마스터 47372 "공격 마법 재사용 대기시간 감소"): "changed_cast" then keeps it for
## the cast (skill_service.changed_cast).
func source_cast_timing(profile: Dictionary, job: String) -> Dictionary:
	var row: Dictionary = profile.get("row", {})
	var delay: int = int(row.CastDelay) if _source_integer(row.get("CastDelay")) else -1
	var group: int = int(row.CastGroupID) if _source_integer(row.get("CastGroupID")) else 0
	var changed: bool = false
	var needs: int = _spell_value(int(row.get("ID", 0)), "RequiredChangeCastGroupSpellClassID")
	var class_id := int(bindings.get("class_ids", {}).get(job, -1))
	for change: Variant in profile.get("cast_groups", []):
		if not change is Dictionary or int(change.get("CharacterClassID", -1)) != class_id: continue
		if needs > 0:
			return {"delay_ms":delay,"group":group,"class_change":false,"changed_cast":{"needs":needs,
				"delay_ms":int(change.CastDelay) if _source_integer(change.get("CastDelay")) and int(change.CastDelay) > 0 else delay,
				"group":int(change.CastGroupID) if _source_integer(change.get("CastGroupID")) else group}}
		if _source_integer(change.get("CastGroupID")): group = int(change.CastGroupID)
		if _source_integer(change.get("CastDelay")) and int(change.CastDelay) > 0:
			delay = int(change.CastDelay)
			changed = true
	return {"delay_ms":delay,"group":group,"class_change":changed}

## Original 523 damage (user decision 2026-12-08: "원본 Bonus가 있는 피해행은 원본
## 값으로"): an attack/status skill whose bound SpellClass carries
## SpellDamageBase / SpellDamageDice* (spell level 0, the same reading as the
## active child spells) deals that base + dice instead of the TWILIGHT power.
## The damage stages after it (bonuses, critical, resistance) stay the
## existing deal_damage pipeline (no original formula exists for them).
## Turn undead keeps its own kill rule (its original row is 9999 + 1000d1000).
const ORIGINAL_DAMAGE_MODES: Array[String] = ["attack", "status"]
## Level-0 SpellBonus flags that make a spell's hit a weapon attack.
const WEAPON_DAMAGE_FLAGS: Array[String] = ["SpellWeaponBasedDamage", "UseAmmoDamage"]

## Whether a SpellClass's own level-0 rows (application 0/0) name `names`
## with value 1, and its SpellAttackType (0 when none).
func spell_flag_values(spell_id: int) -> Dictionary:
	var result: Dictionary = {"weapon":false, "attack_type":0, "hits":1}
	var values: Dictionary = _spell_values(spell_id)
	result.weapon = WEAPON_DAMAGE_FLAGS.any(func(name: String) -> bool: return values.get(name, []).has(1))
	if values.has("SpellAttackType"): result.attack_type = int(values.SpellAttackType[-1])
	if values.has("SpellAttackMultiple"): result.hits = clampi(int(values.SpellAttackMultiple[-1]), 1, MAX_SOURCE_HITS)
	return result

## Weapon attack of an attack/status record from its original rows (audit
## 2026-12-11): the damage spell's SpellWeaponBasedDamage / UseAmmoDamage adds
## the weapon attack to its base + dice; a spell with SpellAttackType 1/2 and
## no damage rows at all is a plain weapon attack (as 트리플 애로우 #1680), and so
## is one that only names what it shoots (AmmoClassID: 저지먼트 41541, 소닉 블레이드
## 95072, 쉐도우 스텝 101491, 버닝 웨폰 88, 제노사이드 62624; as 다크 블레이드).
func _apply_original_weapon_attack(record: Dictionary, mode: String, spell_id: int) -> void:
	if mode not in ORIGINAL_DAMAGE_MODES or record.has("approx_child"): return
	var dice: Variant = record.get("source_damage_dice")
	var damage_spell: int = int(dice.get("damage_spell_id", spell_id)) if dice is Dictionary else spell_id
	var flags: Dictionary = spell_flag_values(damage_spell)
	if dice is Dictionary:
		if mode == "status" and str(record.get("attack_type", "none")) == "none":
			# Same hit channels as approx_child_spell. The host status records
			# used "none" while only their control effect was connected.
			record["attack_type"] = {1:"melee", 2:"ranged"}.get(int(flags.attack_type), "magic")
		if int(flags.hits) > 1: record["hits"] = int(flags.hits)
	if int(flags.attack_type) == 42: record["source_dark_attack"] = true
	if dice is Dictionary and bool(flags.weapon):
		record["source523_weapon_based"] = true
	elif not dice is Dictionary and mode == "attack" and (int(flags.attack_type) in [1, 2] or _spell_values(spell_id).has("AmmoClassID")) and original_damage_values(spell_id).is_empty():
		record["source523_weapon_attack"] = true
		record["attack_type"] = "ranged" if int(flags.attack_type) == 2 else "melee"
		_state_element(record, SOURCE_ROWS.row("SpellClass", spell_id), record.get("source523", {}).get("applied", []))
	else: return
	if record.get("source523") is Dictionary and record.source523.get("applied") is Array: record.source523.applied.append("weapon_attack")
func _apply_original_damage_dice(record: Dictionary, mode: String, spell_id: int) -> void:
	if mode not in ORIGINAL_DAMAGE_MODES or record.has("approx_child"): return
	var child: Dictionary = original_damage_values(spell_id)
	if child.is_empty(): return
	record["power"] = int(child.get("base", 0))
	record["source_damage_dice"] = {"number":int(child.get("number", 0)), "sides":int(child.get("sides", 0)), "spell_id":spell_id, "damage_spell_id":int(child.get("spell_id", spell_id))}
	if child.has("via"): record.source_damage_dice["via"] = child.via
	record.source523["combat_formula"] = "ORIGINAL_DAMAGE_BASE_DICE+EXISTING_TWILIGHT_STAGES"
	record.source523.applied.append("damage_dice")

## Original SpellBonus calculation flags of the player's own SpellClass
## (level 0, bonus application 0/0, value 1), read from the bound spell and
## the spell that holds its damage rows: IgnoreMagicResistance (MR does not
## lower the hit), IgnoreDamageReductionCalculation (no target reduction
## stage) and IgnoreCalculateReductionPercent (no percent reduction stage).
## The same flags equipment / option spells already honour
## (patch523_equipment_spells, native_option_combat, set_invoke).
const ORIGINAL_IGNORE_FLAGS: Dictionary = {"IgnoreMagicResistance":"magic_resistance","IgnoreDamageReductionCalculation":"damage_reduction","IgnoreCalculateReductionPercent":"reduction_percent"}
func _apply_original_ignore_flags(record: Dictionary, mode: String, spell_id: int) -> void:
	if mode not in ORIGINAL_DAMAGE_MODES: return
	var spells: Array[int] = [spell_id]
	var dice: Variant = record.get("source_damage_dice")
	if dice is Dictionary and int(dice.get("damage_spell_id", spell_id)) not in spells: spells.append(int(dice.damage_spell_id))
	var flags: Dictionary = {}
	for id: int in spells: flags.merge(original_ignore_flags(id))
	if flags.is_empty(): return
	flags["spell_ids"] = spells
	record["source_spell_ignores"] = flags
	if record.get("source523") is Dictionary and record.source523.get("applied") is Array: record.source523.applied.append("ignore_flags")

## {hp, mana} of a spell's own HPCost and base MPRestoration row, {} when absent.
func cost_and_mana(spell_id: int) -> Dictionary:
	if SOURCE_ROWS.not_installed(): return {}
	var profile: Dictionary = _source_profile(spell_id).get("profile",{})
	var mana: Array = scalar_values(profile, "MPRestoration", "Value") if not profile.is_empty() else []
	return {"hp":int(profile.row.HPCost), "mana":int(mana[0])} if mana.size() == 1 else {}

var _passes_memo: Dictionary = {}
var _passes_generation: int = -1
## original_ignore_flags' damage_reduction of an effect spell, kept: it is asked
## on every hit.
func passes_reduction(spell_id: int) -> bool:
	var generation: int = SOURCE_ROWS.cache_generation()
	if generation != _passes_generation: _passes_memo.clear(); _passes_generation = generation
	if not _passes_memo.has(spell_id): _passes_memo[spell_id] = bool(original_ignore_flags(spell_id).get("damage_reduction", false))
	return _passes_memo[spell_id]

func original_ignore_flags(spell_id: int) -> Dictionary:
	var result: Dictionary = {}
	for name: String in ORIGINAL_IGNORE_FLAGS:
		if _spell_values(spell_id).get(name, []).has(1): result[ORIGINAL_IGNORE_FLAGS[name]] = true
	return result

## The spell's own level-0 SpellDamageBase / SpellDamageDice* rows (bonus
## application 0/0), whatever else the spell carries: 룬 스턴 95102 also names a
## NextSpellClassID follow-up, which approx_child_spell treats as blocking, so
## its 94 + 3d10 was never read. Empty when the spell declares no damage.
func original_damage_values(spell_id: int, depth: int = 2, top: bool = true) -> Dictionary:
	var values: Dictionary = {}
	var children: Array[int] = []
	for entry: Dictionary in spell_rows(spell_id):
		if int(entry.link.get("MinSpellLevel", 0)) != 0: continue
		var name: String = str(entry.type.get("Name", ""))
		if not _source_integer(entry.bonus.get("Value")): continue
		# The starting spell's own follow-up link (NextSpellClassID) is a child
		# candidate whatever its application (하울 48551 → 114842 is 1/1).
		if top and name == "NextSpellClassID" and int(entry.bonus.Value) > 0 and int(entry.bonus.Value) != spell_id:
			children.append(int(entry.bonus.Value))
			continue
		if int(entry.bonus.get("BonusApplicationTypeID", 0)) != 0 or int(entry.bonus.get("BonusApplicationTargetID", 0)) != 0: continue
		if name in ["SpellDamageBase", "SpellDamageDiceNumber", "SpellDamageDiceSpotCount"]:
			values[name] = int(entry.bonus.Value)
		elif name == "SpellClassID" and int(entry.bonus.Value) > 0 and int(entry.bonus.Value) != spell_id:
			children.append(int(entry.bonus.Value))
	if not values.has("SpellDamageBase") and not values.has("SpellDamageDiceNumber"):
		# No damage row of its own: the damage may sit in a spell it invokes
		# (하울 48551 →NextSpellClassID→ 114842 #SpellCastAll →SpellClassID→
		# 114342 #대미지, Base 85; the sibling 114352 #연출 has none). Exactly
		# one damaging child is taken; several are ambiguous and leave the
		# record unchanged. A spell with damage of its own (룬 스턴) never
		# follows its links.
		if depth <= 0: return {}
		var found: Array[Dictionary] = []
		for child: int in children:
			var sub: Dictionary = original_damage_values(child, depth - 1, false)
			if not sub.is_empty(): found.append(sub)
		if found.size() != 1: return {}
		var via: Dictionary = found[0].duplicate()
		via["via"] = [spell_id] + Array(found[0].get("via", []))
		return via
	var number: int = int(values.get("SpellDamageDiceNumber", 0))
	var sides: int = int(values.get("SpellDamageDiceSpotCount", 0))
	if number < 0 or number > 100 or (number > 0 and sides < 1): return {}
	return {"base":int(values.get("SpellDamageBase", 0)), "number":number, "sides":sides, "spell_id":spell_id}

## The original base + dice roll of a skill record (power alone otherwise).
static func roll_power(skill: Dictionary, rng: RandomNumberGenerator) -> int:
	var amount: int = int(skill.get("power", 20))
	var dice: Variant = skill.get("source_damage_dice")
	if dice is Dictionary:
		for _die: int in clampi(int(dice.get("number", 0)), 0, 100): amount += rng.randi_range(1, maxi(1, int(dice.get("sides", 1))))
	return amount

## The replacements in force while one record is resolved (skill_catalog).
var active_swap: Dictionary = {}

func apply_to(record: Dictionary, job: String, upgraded: bool) -> Dictionary:
	var id := str(record.get("id", ""))
	if not has_profile(id): return record
	var profile: Dictionary = profile_of(id)
	var row: Dictionary = profile.row
	var estimate := estimated_rule(id) if record.has("estimated523") else {}
	var recovery: Dictionary = recovery_rules.spec_for(id,profile)
	var progression: Dictionary=progression_rules.spec_for(id,profile,recovery_rules.percent_denominator)
	if not recovery.is_empty():
		record.merge(recovery.runtime.duplicate(true),true)
		record["recovery523"]=recovery.meta.duplicate(true)
	if not progression.is_empty():
		record.merge(progression.runtime.duplicate(true),true)
		record["progression523"]=progression.meta.duplicate(true)
	record["source523"] = {"spell_id":row.ID, "target_kind":profile.target_kind.Name,
		"targeting_type":profile.targeting_type.Name, "cast_range_raw":row.CastRange,
		"min_cast_range_raw":row.MinCastRange, "area_radius_raw":row.TargetAreaRadius,
		"cast_delay_raw":row.CastDelay, "cast_group_id":row.CastGroupID,
		"hp_cost_raw":row.HPCost, "mp_cost_raw":row.MPCost,
		"distance_policy":"EXISTING_TWILIGHT", "time_policy":"EXISTING_TWILIGHT",
		"combat_formula":"EXISTING_TWILIGHT", "applied":[]}
	var timing: Dictionary = source_cast_timing(profile, job)
	record.source523["cast_group_effective"] = int(timing.group)
	if timing.has("changed_cast"): record.source523["changed_cast"] = timing.changed_cast
	if bool(timing.class_change): record.source523["cast_delay_class_ms"] = int(timing.delay_ms)
	var buff_seconds := scalar_values(profile, "SpellBuffDuration", "Seconds")
	var status_low := scalar_values(profile, "SpellDebuffMinDuration", "Seconds")
	var status_high := scalar_values(profile, "SpellDebuffMaxDuration", "Seconds")
	if buff_seconds.size() == 1: record.source523["buff_seconds"] = buff_seconds[0]
	if status_low.size() == 1 and status_high.size() == 1: record.source523["status_seconds"] = [status_low[0], status_high[0]]
	var native_material: Dictionary = bindings.material_inventory_keys.get(str(int(row.SpellMaterialTypeID)), {})
	if int(row.SpellMaterialItemAmount) > 0:
		record.source523["material_text"] = (str(native_material.inventory_key) if not native_material.is_empty() else "분류 확인 필요") + " " + str(int(row.SpellMaterialItemAmount)) + "개"
	var pending_note: String = {
		54703:"복합 효과 보류: 홀드 해제·회복·PvP 전용 보너스의 별도 연결 필요",
		69601:"복합 효과 보류: 회복량 정의표 없음 · 상태 해제·충돌 무시 미연결",
		95662:"복합 효과 보류: 회복량 정의표 없음 · 자신/파티 회복·보호막·해제 미연결"
	}.get(int(row.ID), "")
	if not pending_note.is_empty() and recovery.is_empty() and not bool(record.get("reference_approx523", false)):
		record.source523["pending_note"] = pending_note
	if not recovery.is_empty():record.source523["recovery"]=recovery.meta.duplicate(true)
	if not progression.is_empty():record.source523["progression"]=progression.meta.duplicate(true)
	if not estimate.is_empty():
		record.source523["estimated"] = record.estimated523.duplicate(true)
		record.source523["distance_policy"] = "TWILIGHT_ESTIMATE"
		record.source523["time_policy"] = "TWILIGHT_ESTIMATE"
	# Passive/effect/upgrade execution and learning/ownership stay with the host.
	# Current-reference/local-design rows gain evidence only. A client row never
	# grants a book or activates a previously blocked/new spell implementation.
	# Original SpellMove rows: the plan is attached as evidence for every bound
	# spell. It only executes for a record that is otherwise castable.
	var spell_move: Dictionary = SPELL_MOVE.plan(int(row.ID))
	if not spell_move.is_empty():
		record.source523["spell_move"] = spell_move.duplicate(true)
		record["spell_move523"] = spell_move
	if bool(record.get("reference_approx523", false)):
		record.source523["distance_policy"] = "TWILIGHT_ESTIMATE"
		record.source523["time_policy"] = "TWILIGHT_ESTIMATE"
		if record.has("reference_native_material"): record.source523.applied.append("materials")
	for prefix: String in bindings.get("reference_only_prefixes", []):
		if id.begins_with(prefix) and estimate.is_empty():
			_apply_reference_cast_delay(record, timing)
			_apply_reference_row_values(record, row)
			_apply_original_status_rows(record, int(row.ID))
			_apply_distance_contract(record, int(row.ID))
			if str(record.get("activation","")) == "active" and not bool(record.get("runtime_blocked", false)): _apply_kill_debuff_row(record, int(row.ID))
			# Coordinator decision 2026-12-10: the bound original spell's
			# SpellBonus calculation flags are properties of that spell, so a
			# reference-only skill carries them too; its damage stays the
			# existing TWILIGHT approximation.
			_apply_original_ignore_flags(record, str(record.get("mode", "")), int(row.ID))
			_apply_cast_rules(record, int(row.ID))
			return record
	if str(record.get("mode","")) == "toggle_proc" and int(row.SpellTypeID) == 3:
		# An original passive with an ON/OFF spell (체인 라이트닝): switching it is
		# free, and original_procs523 runs its attack options.
		record.source523.applied = ["native_toggle"]
		return record
	if not progression.is_empty() and str(record.activation)=="passive":
		var class_id:=int(bindings.class_ids.get(job,-1))
		if not profile.learn_limits.any(func(limit: Dictionary) -> bool:return int(limit.ClassID)==class_id and not bool(limit.IsTutorialSpell)):
			record["source523_block_reason"]="523 원본 직업 학습 대상 아님"
		else:record.source523.applied=["native_passive"]
		return record
	if str(record.get("activation", "")) != "active" or bool(record.get("runtime_blocked", false)): return record
	# A learned higher tier (베테랑/마스터/에이션트...) is an original passive on
	# this base spell. Its own row is not executed here: the base keeps its
	# verified original contract and the host tier patch already merged by the
	# catalog (TWILIGHT 근사, internal only). Learning a tier must never make
	# the base skill uncastable.
	if upgraded and recovery.is_empty(): record.source523["upgrade_policy"] = "TWILIGHT_APPROX_BASE_CONTRACT_WITH_HOST_TIER_PATCH"
	var reason := ""
	if int(row.SpellTypeID) == 3: reason = "523 원본은 패시브 · 기존 액티브 연결 확인 필요"
	elif int(row.SpellCompositionNode) != 0 and estimate.is_empty() and progression.is_empty(): reason = "523 조건 노드 %d · 노드·조건 유형 정의가 없어 시전 보류" % int(row.SpellCompositionNode)
	elif int(row.SpellCategoryID) == 184 and recovery.is_empty(): reason = "523 복합 효과 · 하위 주문의 회복·해제·보너스 연결 미완료"
	elif int(row.SpellCategoryID) in [172,371] and estimate.is_empty() and progression.is_empty(): reason = "523 조건별 하위 주문 · 분기·실행 순서 연결 미완료"
	elif not profile.costs.is_empty() and recovery.get("self_cost",{}).is_empty(): reason = "523 대상별 비용 조건 연결 확인 필요"
	elif int(row.MPCostUnit) != 1 or int(row.VPCost) != 0: reason = "523 비용 단위 연결 확인 필요"
	elif int(row.SpellMaterialTypeID) == 0 and int(row.SpellMaterialItemAmount) != 0: reason = "523 재료 정의 확인 필요"
	var native_class := int(bindings.class_ids.get(job, -1))
	var allowed := false
	for limit: Dictionary in profile.learn_limits:
		if int(limit.ClassID) == native_class and not bool(limit.IsTutorialSpell): allowed = true
	if not allowed: reason = "523 원본 직업 학습 대상 아님"
	if not progression.is_empty() and str(record.mode)!="attack":
		if not allowed:record["source523_block_reason"]=reason;return record
		record.source523.applied=["native_passive" if str(record.activation)=="passive" else "native_toggle"]
		return record
	var targeting := int(row.TargettingTypeID)
	var target_kind := int(row.TargetKindID)
	var mode := str(record.get("mode", ""))
	if not estimate.is_empty() and str(estimate.kind) == "asura": record.source523["estimated_self_only"] = true
	var self_branch_allowed := (not estimate.is_empty() and (str(estimate.kind) == "asura" or str(estimate.kind) == "detection")) or bool(recovery.get("meta",{}).get("self_branch",false))
	# 사용자 결정 2026-11-16 13:46 + TWILIGHT 근사: PC 전용 대상(TargetKind 52)은 몬스터에게 적용.
	var pvp_to_npc: bool = target_kind == 52 and PVP_TARGET_TO_NPC
	if pvp_to_npc:
		record.source523["target_kind"] = "AllButMe"
		record.source523["original_target_kind"] = str(profile.target_kind.Name)
		record.source523["pvp_only_to_npc"] = true
	if target_kind==52 and not pvp_to_npc:reason="523 원본은 다른 플레이어 대상 · 상대 PC가 없는 현재 PvE에 확대하지 않음"
	elif targeting not in [1,2] or (target_kind not in [1,2,3,7,10,11,422] and not self_branch_allowed and not pvp_to_npc): reason = "523 대상 유형은 현재 PvE 연결 미지원"
	elif mode in ["attack","status","turn_undead"]:
		if int(row.SpellCategoryID) not in [1,8,11] and estimate.is_empty() and progression.is_empty(): reason = "523 공격·상태 실행 방식 연결 확인 필요"
		if target_kind == 1: reason = "523 자기 대상 효과는 적에게 적용할 수 없음"
		if targeting == 2 and float(row.TargetAreaRadius) == 0:
			record["shape"] = "single"
			record["targets"] = 1
		elif (targeting == 1 and str(record.get("shape", "")) != "self_circle") or (targeting == 2 and str(record.get("shape", "")) not in ["circle", "target_circle"]):
			reason = "523 범위 형태 연결 확인 필요"
	elif targeting != 1 and recovery.is_empty():
		reason = "523 외부 대상 선택 연결 확인 필요"
	if not reason.is_empty():
		record["source523_block_reason"] = reason
		return record
	var self_cost: Dictionary=recovery.get("self_cost",{})
	record["mp"] = int(self_cost.get("MPCost",row.MPCost))
	record["hp"] = int(self_cost.get("HPCost",row.HPCost))
	var items: Dictionary = {}
	# Physical ammunition is a separate existing host rule, not a material
	# that can be erased because SpellClass.SpellMaterialTypeID happens to be 0.
	for retained: String in bindings.retained_host_items:
		if record.get("items", {}).has(retained): items[retained] = record.items[retained]
	if not progression.is_empty() and str(progression.meta.kind)=="rapid":items["총알"]=int(record.hits)
	var material_costs: Array=[{"type":int(row.SpellMaterialTypeID),"amount":int(row.SpellMaterialItemAmount)}]
	if not self_cost.is_empty():
		record.source523["cost_row_id"]=int(self_cost.ID)
		material_costs.clear()
		for index: int in range(1,4):material_costs.append({"type":int(self_cost.get("SpellMaterialTypeID"+str(index),0)),"amount":int(self_cost.get("SpellMaterialItemAmount"+str(index),0))})
	for cost: Dictionary in material_costs:
		if int(cost.amount)<=0:continue
		var material := str(int(cost.type))
		var bridge: Dictionary = bindings.material_inventory_keys.get(material, {})
		if bridge.is_empty():
			record["source523_block_reason"] = "523 재료 인벤토리 연결 확인 필요"
			return record
		if material_holds.has(material):
			record["source523_block_reason"] = "523 원본 재료 보류: %s(원본#%d)" % [str(bridge.inventory_key),int(bridge.native_item_id)]
			return record
		items[str(bridge.inventory_key)] = int(items.get(str(bridge.inventory_key), 0)) + int(cost.amount)
	record["items"] = items
	record.source523.applied = ["hp", "mp", "materials", "target_filter"]
	if not estimate.is_empty(): record.source523.applied.append("estimated_effect")
	if not recovery.is_empty():record.source523.applied.append("self_recovery")
	if not progression.is_empty():record.source523.applied.append("reviewed_execution")
	# User decision 2026-11-12: SpellClass.CastDelay is the skill's own reuse
	# delay in milliseconds. The existing cooldown factor (skillCooldownPct from
	# SpellCastDelayDecreasePercent, cast speed) still multiplies it at cast time.
	var delay: Variant = timing.delay_ms if int(timing.delay_ms) >= 0 else row.get("CastDelay")
	if _source_integer(delay) and float(delay) >= 0.0:
		record.source523["host_cooldown_before"] = record.get("cooldown")
		record["cooldown"] = float(delay) / 1000.0
		record.source523["time_policy"] = "SOURCE523_CASTDELAY_MS"
		record.source523.applied.append("cooldown")
	if int(row.TargetLimitCount) > 0: record["targets"] = int(row.TargetLimitCount)
	var duration := scalar_values(profile, "SpellBuffDuration", "Seconds")
	if mode in ["buff", "counter", "stealth"] and duration.size() == 1 and float(duration[0]) > 0:
		record["duration"] = float(duration[0])
		record.source523.applied.append("duration")
	var low := scalar_values(profile, "SpellDebuffMinDuration", "Seconds")
	var high := scalar_values(profile, "SpellDebuffMaxDuration", "Seconds")
	if status_confirmed(profile, str(record.get("status", ""))) and low.size() == 1 and high.size() == 1 and float(low[0]) > 0 and float(high[0]) >= float(low[0]):
		record["duration_bounds"] = [float(low[0]), float(high[0])]
		record.source523.applied.append("duration_bounds")
	if mode == "convert" and int(row.ID) in BASE_MP_CONVERSIONS and targeting == 1 and target_kind in [1,2] and float(row.TargetAreaRadius) == 0:
		var mana := scalar_values(profile, "MPRestoration", "Value")
		if mana.size() != 1 or float(mana[0]) <= 0 or float(mana[0]) != floor(float(mana[0])):
			record["source523_block_reason"] = "523 기본 단계 MP 회복량을 확정할 수 없음"
			return record
		record["mana"] = int(mana[0])
		record.source523.applied.append("mana")
	_apply_original_damage_dice(record, mode, int(row.ID))
	_apply_aim(record, row, record.source523.applied)
	_apply_original_weapon_attack(record, mode, int(row.ID))
	_apply_original_ignore_flags(record, mode, int(row.ID))
	_apply_original_status_rows(record, int(row.ID))
	_apply_kill_debuff_row(record, int(row.ID))
	_apply_cast_rules(record, int(row.ID))
	for entry: Dictionary in profile.bonuses:
		if str(entry.type.Name) == "NextSpellClassID":
			# 2026-12-06 "스킬은 100%구현해" (언케니 닷지 showed "추가 연계 효과:
			# 발동 조건 확인 전 적용 보류"): TWILIGHT 근사, the same reading as the
			# active child spells (approx_child_spell "후속 주문"): the follow-up
			# spell runs right after the cast when it reduces to damage / target
			# debuff / self buff / heal. Only a follow-up with no such effect keeps
			# the pending note.
			var next: Dictionary = follow_chain(int(entry.bonus.Value), 2, active_swap) if _source_integer(entry.bonus.Value) else {"reason":"값"}
			# A damage row that is already this record's own hit is not run twice.
			if next.get("effect","") == "damage" and int(record.get("source_damage_dice",{}).get("damage_spell_id",row.ID)) != int(row.ID): break
			if next.has("reason"): record.source523["pending_chain"] = true
			else:
				record["source_next523"] = next
				record.source523.applied.append("next_spell")
			break
	record = _apply_numeric_distance_input(record,profile)
	return _apply_original_element_input(record,profile)

## Audit 2026-12-11 ("트리플 애로우 하나만 보지 말고 전체로"): a castable
## public-profile / local-design attack or status record bound to an original
## row keeps a TWILIGHT value only where the rows give none. Row values:
## base + dice (and its SpellAttackMultiple) of the damage spell, CastRange ×
## 32 and TargetAreaRadius × 48 (the same TWILIGHT scales as the native route,
## current523_distance_input_policy.json), TargetLimitCount /
## SampleTargetMaxCount of an area, the weapon attack. A record already run
## by the row approximation (approx_child) or an estimate is left as it is.
const REFERENCE_AREA_SHAPES: Array[String] = ["self_circle", "circle", "target_circle", "area"]
## The two remaining self-heal profiles with audited damage dice. The
## original row calls these "damage" even on friendly targets, like 힐 올.
## Do not turn another spell's offensive child into healing.
const REFERENCE_HEAL_SPELLS := {66:66, 342:77891}

func _apply_reference_heal(record: Dictionary, spell_id: int) -> void:
	if not REFERENCE_HEAL_SPELLS.has(spell_id) or record.has("heal_dice"): return
	var values: Dictionary = original_damage_values(spell_id, 1)
	if int(values.get("spell_id", 0)) != int(REFERENCE_HEAL_SPELLS[spell_id]): return
	var base: int = int(values.base)
	var number: int = int(values.number)
	var sides: int = int(values.sides)
	if base < 0 or base + number <= 0: return
	record["heal_dice"] = _heal_sp(int(values.spell_id)).merged({"base":base, "number":number, "sides":sides, "average":false, "spell_id":int(values.spell_id)})
	record["heal"] = 0
	record["heal_percent"] = 0.0
	record["shape"] = "self"
	record["targets"] = 1
	record["runtime_desc"] = "자신의 HP를 %d~%d 회복합니다." % [base + number, base + number * sides]
	record["desc"] = record.runtime_desc
	record.source523.applied.append("heal_dice")

func _apply_reference_row_values(record: Dictionary, row: Dictionary) -> void:
	if str(record.get("activation", "")) != "active" or bool(record.get("runtime_blocked", false)) or record.has("estimated523") or record.has("approx_child"): return
	var mode: String = str(record.get("mode", ""))
	if mode == "heal":
		_apply_reference_heal(record, int(row.ID))
		return
	if mode not in ["attack", "status", "turn_undead"]: return
	var applied: Array = []
	if mode in ORIGINAL_DAMAGE_MODES and not bool(record.get("reference_debuff_only", false)):
		# Each shot of a MultipleSpellGroup has the same damage rows.
		var strikes: Array = strike_spells(int(row.ID))
		var child: Dictionary = original_damage_values(int(strikes[0]) if not strikes.is_empty() else int(row.ID))
		if not child.is_empty():
			record["power"] = int(child.get("base", 0))
			record["source_damage_dice"] = {"number":int(child.get("number", 0)), "sides":int(child.get("sides", 0)), "spell_id":int(row.ID), "damage_spell_id":int(child.get("spell_id", row.ID))}
			record["hits"] = maxi(1, strikes.size())
			if not strikes.is_empty():
				record["status_on_last_hit"] = true
				record["source_addition_hit"] = _spell_value(int(strikes[0]), "SpellPhysicalDamageAdditionHit")
				record["source523_effect_row"] = SOURCE_ROWS.row("SpellClass", int(strikes[0]))
			applied.append("damage_dice")
		_apply_original_weapon_attack(record, mode, int(row.ID))
	if int(row.get("TargettingTypeID", 0)) == 2 and _source_integer(row.get("CastRange")) and int(row.CastRange) > 0 \
			and row.get("IsAttackRange") == false and int(row.get("MinCastRange", 0)) == 0:
		record["range"] = float(row.CastRange) * 32.0
		applied.append("range")
	if str(record.get("shape", "single")) in REFERENCE_AREA_SHAPES and _source_integer(row.get("TargetAreaRadius")) and int(row.TargetAreaRadius) > 0:
		record["radius"] = float(row.TargetAreaRadius) * 48.0
		var limit: int = _sampled_target_count(row)
		if int(row.get("TargetLimitCount", 0)) > 0 or limit != 8: record["targets"] = limit
		applied.append("area")
	_apply_aim(record, row, applied)
	if applied.is_empty() or not record.get("source523") is Dictionary: return
	record.source523["reference_row_values"] = applied
	if record.source523.get("applied") is Array: record.source523.applied.append_array(applied)

func _state_element(record: Dictionary, hit: Dictionary, applied: Array) -> void:
	if str(record.get("element", "")) not in SOURCE_ELEMENT_CHANNELS.values() or not hit.has("ElementalTypeID"): return
	var element: String = str(SOURCE_ELEMENT_CHANNELS.get(str(SOURCE_ROWS.row("ElementalType", int(hit.ElementalTypeID)).get("Name", "")), record.element))
	if element != str(record.element): record["element"] = element; applied.append("element")

## TargettingType 2 is cast at a target: the TargetAreaRadius lies around that
## target (파이어 볼 51, 프로즌 클라우드 1133, 미티어 스트라이크), and without any
## radius it is that target alone (콘 오브 콜드 59). The damage spell states the
## element too: "None" is physical (콜 라이트닝 58).
func _apply_aim(record: Dictionary, row: Dictionary, applied: Array) -> void:
	var dice: Variant = record.get("source_damage_dice")
	if str(record.get("mode", "")) != "attack" or not dice is Dictionary: return
	var hit: Dictionary = SOURCE_ROWS.row("SpellClass", int(dice.get("damage_spell_id", row.ID)))
	_state_element(record, hit, applied)
	if int(row.get("TargettingTypeID", 0)) != 2: return
	var shape: String = str(record.get("shape", "single"))
	if int(row.get("TargetAreaRadius", 0)) > 0:
		if shape not in ["area", "circle"]: return
		record["shape"] = "target_circle"
		record["aimed523"] = true
	elif shape == "cone" and int(hit.get("TargetAreaRadius", 0)) == 0:
		record["shape"] = "single"
		record["targets"] = 1
	else: return
	applied.append("aim")

## 마나 드레인 348: its own chance and the share of the target's MP it takes. No
## row says share of what; the target's MP at that moment is 해석. A game without
## the pack keeps the same numbers from the skill's profile.
func _apply_mana_drain(record: Dictionary) -> void:
	var spell_id: int = int(record.reference_drain_spell)
	var share: int = _spell_value(spell_id, "SpellDrainMP")
	if SOURCE_ROWS.not_installed() or share <= 0: return
	record["source_hit_chance"] = minf(_spell_value(spell_id, "SpellHitProbabilityBase"), _spell_value(spell_id, "SpellHitProbabilityMax", 1000000)) / 1000000.0
	record["source_hit_spell"] = spell_id
	record["mana_drain523"] = float(share) / 1000000.0
	record["note523"] = "%d%% 확률로 대상이 가진 MP의 %d%%를 흡수합니다." % [roundi(record.source_hit_chance * 100.0), roundi(share / 10000.0)]

## 턴 언데드 81 (에이션트 65813): how often it kills, and what a failure may leave
## on the monster (SideEffectBuffClassID 31521). {} without the rows.
func apply_turn_rows(record: Dictionary, spell_id: int) -> void:
	var base: int = _spell_value(spell_id, "SpellHitProbabilityBase")
	if SOURCE_ROWS.not_installed() or base <= 0: return
	var high: int = _spell_value(spell_id, "SpellHitProbabilityMax", 1000000)
	record["turn523"] = {"spell_id":spell_id, "chance":float(base) / 1000000.0, "high":float(high) / 1000000.0}
	var note: String = "언데드를 %d%% 확률로 처치합니다." % roundi(base / 10000.0)
	var buff: int = _spell_value(spell_id, "SideEffectBuffClassID")
	var odds: int = _spell_value(spell_id, "SideEffectProbability")
	if buff > 0 and odds > 0:
		var seconds: int = _spell_value(spell_id, "SideEffectBuffMinDuration")
		record.turn523.merge({"side_chance":float(odds) / 1000000.0, "side_buff":buff, "side_seconds":seconds})
		note += " 실패하면 %d%% 확률로 그 몬스터가 %d초 동안 강해집니다(근거리 명중·대미지 상승, 방어력 감소)." % [roundi(odds / 10000.0), seconds]
	record["note523"] = note

## HealIncreaseBySP of a heal, for the one class the row names (BonusApplication
## 62): 그레이터 힐 66 120 %, 힐 올 72 180 % of the 마법사's SP.
func _heal_sp(spell_id: int) -> Dictionary:
	for entry: Dictionary in spell_rows(spell_id):
		if str(entry.type.get("Name", "")) == "HealIncreaseBySP" and int(entry.link.get("MinSpellLevel", 0)) == 0 and int(entry.bonus.get("BonusApplicationTypeID", 0)) == 62 and _source_integer(entry.bonus.get("Value")):
			return {"sp_scale":float(entry.bonus.Value) / 1000000.0, "sp_class_id":int(entry.bonus.BonusApplicationTargetID)}
	return {"sp_scale":0.0, "sp_class_id":-1}

## User decision 2026-11-12 (CastDelay = the skill's own reuse delay) for the
## castable reference/local-design records bound to an original row. Those
## kept their local 2 s (파이어 볼, 콜 라이트닝, 그레이터 힐, 블레스드 아머 ...),
## so the quick slot showed and waited 2 s against an original 0.01-0.5 s.
## A row whose CastDelay is 0 keeps the record's TWILIGHT 근사 delay (the
## original puts the reuse of those toggles/buffs on another node).
func _apply_reference_cast_delay(record: Dictionary, timing: Dictionary) -> void:
	if str(record.get("activation", "")) != "active" or bool(record.get("runtime_blocked", false)) or record.has("estimated523"): return
	if int(timing.delay_ms) <= 0: return
	var seconds: float = float(timing.delay_ms) / 1000.0
	if record.get("cooldown") is float or record.get("cooldown") is int:
		if is_equal_approx(float(record.cooldown), seconds): return
	record.source523["host_cooldown_before"] = record.get("cooldown")
	record["cooldown"] = seconds
	record.source523["time_policy"] = "SOURCE523_CASTDELAY_MS"
	record.source523.applied.append("cooldown")

func _apply_original_element_input(record: Dictionary, profile: Dictionary) -> Dictionary:
	# The existing NPC hit adapter already uses this exact ElementalType.Name
	# vocabulary. Supply only a direct original attack's existing element input;
	# composition/child element precedence remains with its execution owner.
	if str(record.get("activation",""))!="active" or str(record.get("mode",""))!="attack" or bool(record.get("runtime_blocked",false)) or not str(record.get("source523_block_reason","")).is_empty(): return record
	if not record.get("source523",{}).get("applied",[]).has("target_filter"): return record
	var row: Dictionary = profile.get("row",{})
	var binding: Dictionary = bindings.get("skills",{}).get(str(record.get("id","")),{})
	if binding.is_empty() or not _source_integer(row.get("ID")) or row.ID!=binding.get("spell_id") or not _source_integer(row.get("SpellCompositionNode")) or int(row.SpellCompositionNode)!=0: return record
	var bound_sha: Variant = binding.get("row_sha256")
	if not bound_sha is String or bound_sha.length()!=64 or _source_row_json(row,bound_sha).is_empty(): return record
	var identity: Dictionary = SOURCE_ROWS.identity()
	if identity.is_empty() or identity.get("source_sha256")!=SOURCE_SHA: return record
	var original: Dictionary = SOURCE_ROWS.row("SpellClass",int(row.ID))
	if original.is_empty() or original!=row or original.get("TestSpell") is not bool or original.TestSpell or not SOURCE_ROWS.declared_exclusion("SpellClass",original).is_empty(): return record
	var element_id: Variant = row.get("ElementalTypeID")
	if not _source_integer(element_id) or int(element_id)<0: return record
	var definitions: Array[Dictionary] = SOURCE_ROWS.related("ElementalType","ID",int(element_id))
	if definitions.size()!=1 or not SOURCE_ROWS.declared_exclusion("ElementalType",definitions[0]).is_empty(): return record
	var element: Dictionary = definitions[0]
	if not SOURCE_ELEMENT_CHANNELS.has(element.get("Name")): return record
	var selected: String = SOURCE_ELEMENT_CHANNELS[element.Name]
	var prior: Variant = record.get("element")
	record["element"] = selected
	record.source523.applied.append("element")
	record.source523["element_input"] = {"source":identity,"spell_id":row.ID,"bound_row_sha256":bound_sha,
		"source_field":"SpellClass.ElementalTypeID","elemental_type":element,
		"prior_host_element":prior,"host_element_input":selected,
		"mapping":"existing_World.resolve_patch523_npc_hit_channel_names",
		"scope":"direct_existing_attack_only_no_composition_child_precedence"}
	return record

func _apply_numeric_distance_input(record: Dictionary, profile: Dictionary) -> Dictionary:
	# Only the successful active apply_to path calls this helper. It cannot
	# admit a reference-only/new/blocked spell or alter a shape/target contract.
	if str(record.get("activation",""))!="active" or bool(record.get("runtime_blocked",false)) or not str(record.get("source523_block_reason","")).is_empty(): return record
	if str(record.get("mode","")) not in ["attack","status","turn_undead"] or not record.get("source523",{}).get("applied",[]).has("target_filter"): return record
	var row: Dictionary = profile.get("row",{})
	var binding: Dictionary = bindings.get("skills",{}).get(str(record.get("id","")),{})
	if binding.is_empty() or not _source_integer(row.get("ID")) or row.ID!=binding.get("spell_id"): return record
	var bound_sha: Variant = binding.get("row_sha256")
	if not bound_sha is String or bound_sha.length()!=64 or _source_row_json(row,bound_sha).is_empty(): return record
	var identity: Dictionary = SOURCE_ROWS.identity()
	if identity.is_empty() or identity.get("source_sha256")!=SOURCE_SHA: return record
	var original: Dictionary = SOURCE_ROWS.row("SpellClass",int(row.ID))
	if original.is_empty() or original!=row or not SOURCE_ROWS.declared_exclusion("SpellClass",original).is_empty(): return record
	if original.get("TestSpell") is bool and original.TestSpell: return record
	# The host has no minimum-distance or original weapon-relative range
	# receiver. Do not turn a numeric scale into those missing context rules.
	if original.get("IsAttackRange") is not bool or original.IsAttackRange or not _source_integer(original.get("MinCastRange")) or int(original.MinCastRange)!=0: return record
	var file := FileAccess.open(DISTANCE_INPUT_POLICY_PATH,FileAccess.READ)
	if file==null: return record
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	file.close()
	var parser := JSON.new()
	if parser.parse(bytes.get_string_from_utf8())!=OK or not parser.data is Dictionary: return record
	var policy: Dictionary = parser.data
	if policy.get("schema")!="twilight.current523.distance-input-policy.v1" or policy.get("source_snapshot")!="patch523" or policy.get("source_sha256")!=SOURCE_SHA: return record
	if not policy.get("enabled") is bool or not policy.enabled or policy.get("origin")!="twilight_adjustable_numeric_estimate": return record
	if policy.get("source_raw_distance_unit_scale")!="unconfirmed" or policy.get("native_grid_scale_recovered")!=false or policy.get("host_geometry")!="existing_host_distance_engine_retained": return record
	var scales: Dictionary = {}
	for field: String in ["cast_range_to_host_length","area_radius_to_host_length"]:
		var scale: Variant = policy.get(field)
		if typeof(scale) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(scale)) or float(scale)<=0.0: return record
		scales[field] = float(scale)
	# Validate both original scalars and stage all selected values before
	# replacing any host input. Zero/negative sentinels never become geometry.
	for field: String in ["CastRange","TargetAreaRadius"]:
		var value: Variant = row.get(field)
		if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value)) or float(value)<0.0: return record
	var targeting: int = int(row.TargettingTypeID)
	var shape: String = str(record.get("shape",""))
	var projected: Dictionary = {}
	var provenance: Dictionary = {}
	if targeting==2 and shape in ["single","circle","target_circle"] and float(row.CastRange)>0.0:
		var length: float = float(row.CastRange)*scales.cast_range_to_host_length
		if not is_finite(length) or length<=0.0: return record
		projected["range"] = length
		provenance["range"] = {"source_field":"CastRange","raw_value":row.CastRange,"multiplier":scales.cast_range_to_host_length,"prior_host_value":record.get("range"),"host_length_input":length}
	var matching_area: bool = (targeting==1 and shape=="self_circle") or (targeting==2 and shape in ["circle","target_circle"])
	if matching_area and float(row.TargetAreaRadius)>0.0:
		var length: float = float(row.TargetAreaRadius)*scales.area_radius_to_host_length
		if not is_finite(length) or length<=0.0: return record
		projected["radius"] = length
		provenance["radius"] = {"source_field":"TargetAreaRadius","raw_value":row.TargetAreaRadius,"multiplier":scales.area_radius_to_host_length,"prior_host_value":record.get("radius"),"host_length_input":length}
	if projected.is_empty(): return record
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	var policy_sha: String = hashing.finish().hex_encode()
	for field: String in projected:
		record[field] = projected[field]
		record.source523.applied.append(field)
	record.source523["distance_policy"] = "TWILIGHT_NUMERIC_INPUT_ESTIMATE"
	record.source523["distance_numeric_input"] = {"origin":"twilight_adjustable_numeric_estimate",
		"policy_path":DISTANCE_INPUT_POLICY_PATH,"policy_schema":policy.schema,"policy_sha256":policy_sha,
		"source":identity,"spell_id":row.ID,"bound_row_sha256":bound_sha,"source_raw_distance_unit_scale":"unconfirmed",
		"native_grid_scale_recovered":false,"host_geometry":"existing_host_distance_engine_retained","fields":provenance,
		"min_cast_range_status":"raw_only_no_existing_recipient"}
	return record

## `target` is a monster; left untyped so the narrow bake keys that scan this
## module (current523_bake_dependencies.gd) do not reach monster/world scripts.
static func target_allowed(skill: Dictionary, target) -> bool:
	if is_instance_valid(target) and target.concealed523: return false
	if bool(skill.get("reference_approx523", false)):
		# The public PvE profile defines which casts require a live hostile
		# target. Bound source evidence keeps the original ID and target label.
		# Preserve the explicit undead-only classification.
		return is_instance_valid(target) and not target.dead and (str(skill.get("source523", {}).get("target_kind", "")) != "Undead" or target.is_undead())
	if not skill.has("source523"): return true
	if not str(skill.get("source523_block_reason", "")).is_empty(): return false
	if not is_instance_valid(target) or target.dead: return false
	var kind := str(skill.source523.target_kind)
	if kind == "Undead": return target.is_undead()
	# 사용자 결정 2026-11-16 (PVP_TARGET_TO_NPC): an original player-only row
	# opened by the native approximation (임페리얼 오더, 어스 그랩, ...) kept
	# its PCButMe label and refused every monster ("사용할 수 없는 대상입니다").
	if PVP_TARGET_TO_NPC and kind in ["PCButMe", "PCButCompany", "AllButMeAndOnlyFieldPC"]: return true
	return kind in ["All", "AllButMe", "Enemy", "TargetNEnemy", "AttackableNPC"] or monster_target_kind(kind)

## 2026-11-30 (다크스타 TargetKind 374, 골든 플레이트 352 hit nothing): the
## original enemy kinds that add clan / alert / PC conditions (field PvP rules)
## still name a hostile monster in this single-player game, as do the NPC
## kinds. Siege-only kinds stay out.
static func monster_target_kind(kind: String) -> bool:
	if kind in ["Npc", "NPCNotCompanyNotMe", "ProvokableNpc", "AllButCompany", "PCOrNPC", "HitPriority", "TargetOnly", "EnemyNnotSiegeNpc", "AllButMeAndOnlyFieldPC"]: return true
	return kind.contains("Enemy") and not kind.contains("Siege")

static func target_text(source: Dictionary) -> String:
	if source.get("applied", []).has("heal_dice"): return "자신"
	if bool(source.get("recovery",{}).get("self_branch",false)):return "자신 (원본 허용 대상 중 자기 분기)"
	if bool(source.get("estimated_self_only", false)): return "자신 · 주변 적 유저"
	if str(source.target_kind) == "InvisibleAndMeButCompany": return "자신과 주변 은신 대상 (아군 제외)"
	var kind: String = str(source.get("target_kind", ""))
	var target: String = {"Me":"자신", "All":"모두", "AllButMe":"자신 제외", "Enemy":"적", "TargetNEnemy":"선택 대상과 적", "AttackableNPC":"공격 가능한 NPC", "Undead":"언데드", "PCButMe":"적 (원본 PvP 대상 · 몬스터에게 적용)", "PCButCompany":"적 (원본 PvP 대상 · 몬스터에게 적용)"}.get(kind, "")
	# 2026-12-06 "스킬은 100%구현해": the other original kinds read as the
	# target this single-player game actually uses (was "확인 필요").
	if target.is_empty():
		if kind.contains("Party") or kind.contains("BloodPledge") or kind.contains("Alliance") or kind.contains("Company") and not kind.contains("Enemy"): target = "자신 · 파티원 (혼자 플레이: 자신)"
		elif monster_target_kind(kind) or kind.contains("Enemy") or kind.contains("Npc") or kind.contains("NPC"): target = "적"
		else: target = "자신" if str(source.get("targeting_type", "")) == "Self" else "적"
	if str(source.targeting_type) == "Self": target = "자신" if float(source.area_radius_raw) == 0 else "자신 주변 · " + target
	return target

static func material_text(skill: Dictionary) -> String:
	var materials := PackedStringArray()
	for item: String in skill.get("items", {}): materials.append("%s %d개" % [item, int(skill.items[item])])
	return " · ".join(materials) if not materials.is_empty() else "없음"

## Every bag spelling one skill material may be paid from, in spending order.
## An original material (a HOST_MATERIAL_ALIASES key) is the same item for
## every skill that names it, whichever owner set the cost (applied source
## cost, reference profile, local reagent or toggle proc): the skill's own
## local reagent stack first, then the plain name (테스트 아이템 지급 / 이름
## 수량 형태), then the engraved NPC 상점 stack. Other items keep their name.
static func inventory_keys(skill: Dictionary, item: String) -> Array:
	var local_key: String = preload("res://scripts/skills/reference_profiles523.gd").local_item_name(skill,item)
	var result: Array = [local_key]
	if HOST_MATERIAL_ALIASES.has(item):
		for key: String in [item] + HOST_MATERIAL_ALIASES[item]:
			if not result.has(key): result.append(key)
	return result

## The value of one hit before equipment, criticals and target reductions.
## A status-only record can carry a legacy power field without doing damage.
static func damage_summary(skill: Dictionary) -> String:
	if str(skill.get("mode", "")) not in ORIGINAL_DAMAGE_MODES or skill.get("runtime_blocked", false) \
		or not str(skill.get("source523_block_reason", "")).is_empty() or skill.get("reference_debuff_only", false) \
		or skill.has("approx_child"): return ""
	var dice: Variant = skill.get("source_damage_dice")
	if not dice is Dictionary: return ""
	var base: int = int(skill.get("power", 0))
	var number: int = int(dice.get("number", 0))
	var sides: int = int(dice.get("sides", 0))
	if base + number <= 0 or number < 0 or number > 100 or (number > 0 and sides < 1): return ""
	var low: int = base + number
	var high: int = base + number * sides
	var value: String = str(low) if low == high else "%d~%d" % [low, high]
	var hits: int = clampi(int(skill.get("hits", 1)), 1, MAX_SOURCE_HITS)
	var label: String = "무기 피해 +" if skill.get("source523_weapon_based", false) else "기본 피해 "
	return label + value + (" × %d회" % hits if hits > 1 else "")

static func detail_text(skill: Dictionary, developer: bool = preload("res://scripts/boot/build_flags.gd").developer_ui()) -> String:
	if not skill.has("source523"): return ""
	if not developer: return _player_detail_text(skill)
	var source: Dictionary = skill.source523
	var text := "\n\n523 원본 대상: " + target_text(source)
	var damage: String = damage_summary(skill)
	if not damage.is_empty(): text += "\n" + damage
	if source.has("recovery"):
		text+="\n원본 + TWILIGHT 설정 · 자기 기본 단계\n"+str(source.recovery.summary)
		if str(skill.id)=="lm_1fb2fb45ca7bb6e5":text+="\n파티 회복은 혼자 플레이에서 자신에게 적용"
	if source.has("progression"):text+="\n원본 실행 연결 + TWILIGHT 설정\n"+str(source.progression.summary)
	if source.has("estimated"):
		text += "\nTWILIGHT 추정 적용 · 원본 노드 복원 아님\n" + str(source.estimated.summary)
		if str(skill.get("activation", "")) == "passive": return text + "\n누적523 원문은 패시브 · 습득 후 자동 적용 · 직접 시전/재료 소비 없음"
	if source.has("pending_note"): text += "\n" + str(source.pending_note)
	if not str(skill.get("source523_block_reason", "")).is_empty(): return text + "\n" + str(skill.source523_block_reason)
	if source.applied.is_empty():
		text += "\n523 원문 HP / MP 값: %d / %d" % [int(source.hp_cost_raw),int(source.mp_cost_raw)]
		if source.has("material_text"): text += "\n원본 재료: " + str(source.material_text)
		if source.has("buff_seconds"): text += "\n원본 버프 지속: %.1f초" % float(source.buff_seconds)
		if source.has("status_seconds"): text += "\n원본 상태 지속: %.1f~%.1f초" % [float(source.status_seconds[0]),float(source.status_seconds[1])]
		return text + "\n참고 자료 · 현재 실행 상태와 게임 설정 유지"
	text += "\n시전 재료: " + material_text(skill)
	if source.applied.has("duration_bounds"):
		text += "\n%s (보스 보정은 게임 설정)" % _status_line(skill)
	if source.applied.has("mana"):
		text += "\nMP 회복: %d (원본 기본 단계 · 최대 MP까지)" % int(skill.mana)
	if skill.has("source_next523"): text += "\n추가 연계 효과: 시전 직후 후속 주문 적용 (TWILIGHT 근사)"
	elif bool(source.get("pending_chain", false)): text += "\n추가 연계 효과: 후속 주문은 같은 효과로 묶어 적용하지 않음"
	text += "\n523 원본 비용 적용"
	text += "\n거리·효과·분기·재사용은 TWILIGHT 추정 · 최종 전투 수식은 기존 게임 설정" if source.has("estimated") else "·대상 제한 적용\n거리·시전 시간·전투 수식은 기존 게임 설정"
	return text

## Release and playtest builds (2026-11-29): only what the player uses - the
## target, the material, the status length and the MP restored. How each
## value was decided (523 원본 / TWILIGHT 추정·근사·설정) stays in debug builds.
static func _player_detail_text(skill: Dictionary) -> String:
	var source: Dictionary = skill.source523
	var lines: Array[String] = ["", "", "대상: " + target_text(source)]
	var damage: String = damage_summary(skill)
	if not damage.is_empty(): lines.append(damage)
	for key: String in ["recovery", "progression", "estimated"]:
		if source.get(key) is Dictionary and not str(source[key].get("summary", "")).is_empty(): lines.append(str(source[key].summary))
	if source.has("estimated") and str(skill.get("activation", "")) == "passive": lines.append("패시브 · 습득 후 자동 적용")
	if not str(skill.get("source523_block_reason", "")).is_empty(): lines.append(str(skill.source523_block_reason))
	elif not source.get("applied", []).is_empty():
		if not skill.get("items", {}).is_empty(): lines.append("시전 재료: " + material_text(skill))
		if (source.applied.has("duration_bounds") or source.applied.has("status_rows")) and skill.get("duration_bounds", []).size() == 2: lines.append(_status_line(skill))
		if source.applied.has("mana"): lines.append("MP 회복: %d (최대 MP까지)" % int(skill.mana))
	return preload("res://scripts/ui/release_text.gd").body("\n".join(lines), false).insert(0, "\n\n")

## A record number that an official reference row may leave null.
static func _number(value: Variant) -> float:
	return float(value) if value is int or value is float else 0.0

## "2.0~3.0초", or "30.0초" when the shortest is the longest.
static func _bounds_text(bounds: Array) -> String:
	var low: String = "%.1f" % float(bounds[0])
	var high: String = "%.1f" % float(bounds[1])
	return (low if low == high else low + "~" + high) + "초"

static func _status_line(skill: Dictionary) -> String:
	return "%s 지속: %s" % [STATUS_NAMES.get(str(skill.get("status", "")), "상태"), _bounds_text(skill.duration_bounds)]

static func duration_text(skill: Dictionary) -> String:
	if skill.has("recovery523") and _number(skill.get("duration"))<=0:return "즉시"
	var applied: Array = skill.get("source523", {}).get("applied", [])
	if applied.has("duration_bounds") or applied.has("status_rows") or (skill.has("estimated523") and str(skill.get("mode", "")) == "status"):
		var bounds: Array = skill.get("duration_bounds", [])
		if bounds.size() == 2: return _bounds_text(bounds)
	if skill.get("estimated523", {}).get("kind", "") == "damage": return "즉시"
	return "%.1f초" % _number(skill.get("duration"))
