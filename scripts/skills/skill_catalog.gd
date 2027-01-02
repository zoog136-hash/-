extends RefCounted
class_name TwilightOriginalSkillCatalog

## Stable identities, grants, learned books, and verified enhancement relations.
## The old game DB remains untouched, but its synthesized skills are not active.
const CURRENT = preload("res://scripts/skills/current_official_skills.gd")
var current_official = CURRENT.new()
const SOURCE523 = preload("res://scripts/skills/player_skills523.gd")
const LEARNING_SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
## The original rows of the player's skills. While an enhancement stage is on
## this is the reader that hands on its rows (_refresh_stages).
var source523 = SOURCE523.new()
var _plain523 = source523 # without a stage; the one that profiles are installed in
const SOURCE_LEARNING=preload("res://scripts/quests/quest_reference_learning.gd")
var source_quest_knowledge: Dictionary={}
const ROOT_PATH := "res://data/skills/"
const BUILT_IN_DATA = preload("res://scripts/resources/built_in_startup_data.gd")
var records: Array = []
var by_id: Dictionary = {}
var by_name: Dictionary = {}
var relations: Dictionary = {}
var learned: Dictionary = {}
var archived: Dictionary = {}
var class_slots: Dictionary = {}
var schools: Dictionary = {"요정":"water"}
var world: Node
var revision: int = 0
var resolved_cache: Dictionary = {}
var resolved_clears: int = 0 # Counts every time an entry was dropped.
var resolved_signature: String = ""
var _stat_reads_active: bool = false
var _stat_read_signature: String = ""
var stat_signature: String = ""
var static_stat_totals: Dictionary = {}
var weighted_stat_entries: Dictionary = {}
var _passive_detail_entries: Dictionary = {}
var static_speed: float = 1.0
## TWILIGHT 근사 invoke options of learned approximated passives (rebuilt with the stat index).
var approx_invokes: Array = []
## Original WeaponType IDs a shield may be worn with (어스 실드).
var two_handed_shield_types: Array = []
## Non-overlap BuffGroup ID -> priority of the passive whose speed counts in it.
var _speed_priorities: Dictionary = {}
## Skills whose own proc a learned passive of the same BuffGroup replaces
## (브레이브 멘탈 2312 with 마스터 58131, group 1831).
var superseded: Dictionary = {}
## The move speed that comes back this many seconds after a fight
## (NonCombatBuff, 어쏘리티 103841): [percent, seconds].
var peace_speed: Array = []
var stat_rebuild_count: int = 0
const RELIC_LEVELS = preload("res://scripts/cards/relic_spell_levels.gd")
const GUNNER523 = preload("res://scripts/skills/gunner_spells523.gd")
const REFERENCE_PROFILES523 = preload("res://scripts/skills/reference_profiles523.gd")
## Each record as player_skills523.prepare_source_direct() leaves it (the
## original 523 passive/approximation rules derived from the tables: ~0.58 s
## for 480 skills on every start). A pure function of the verified original
## and the code/data of this producer (current523_bake_producers.gd), stored
## once per device and read back by ID. tests/skill_source_direct_bake_test.gd
## compares the baked records with a fresh computation.
const SOURCE_DIRECT_BAKE := "skill_source_direct523"
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
static var source_direct_bake_enabled: bool = true
## How this start prepared the records: "baked", "built" or "off" (tests).
var source_direct_from: String = ""

func _source_direct_key() -> String:
	if not source_direct_bake_enabled: return ""
	var original: String = LEARNING_SOURCE.verified_key()
	var code: String = BAKE.producer_code_key(SOURCE_DIRECT_BAKE)
	if code.is_empty(): code = BAKE.global_code_key()
	if original.is_empty() or code.is_empty(): return ""
	return BAKE.key([SOURCE_DIRECT_BAKE, original, code, BAKE.engine_key(), str(LEARNING_SOURCE.approximate_test_items)])
const COMBAT_PROC_MODES = ["proc", "mark", "toggle_proc", "stack_defense", "stack_attack"]
var _combat_record_source: Array = []
var _combat_record_count: int = -1
var _combat_record_revision: int = -1
var _combat_record_learned: Dictionary = {}
var _proc_records: Array[Dictionary] = []
var _possible_owned_records: Array[Dictionary] = []
var _combat_record_job: String = ""
var _passive_buff_source: Array = []
var _passive_buff_source_revision: int = -1
var _passive_buff_switches: int = 0
var _passive_buff_rows: Dictionary = {}
var _passive_card_buff_rows: Dictionary = {}
var _class_records: Array[Dictionary] = []
var _class_records_key: Array = []

func configure(owner: Node) -> void:
	world = owner
	source523 = _plain523
	_stage_key = 0
	_stage_basis = []
	_next = {}
	_raw = {}
	_staged_records = {}
	records.clear();by_id.clear();by_name.clear();source_built_ids.clear()
	resolved_cache.clear();resolved_clears+=1;_resolved_until.clear();resolved_signature="";stat_signature=""
	revision += 1
	relations = read_json("relations.json")
	var master: Dictionary = read_json("master.json")
	var balances: Dictionary = read_json("balance.json").get("skills", {})
	for value: Dictionary in master.get("records", []):
		var record: Dictionary = value.duplicate(true)
		var id := str(record.id)
		for key: String in balances.get(id, {}):
			record[key] = balances[id][key].get("value")
		record["effect"] = effect_for(record)
		# Skill pictures come only from the original 523 pack (Source523 skill
		# images). Old icon files are never read; an unconnected slot stays empty.
		record.erase("icon")
		record["trigger"] = record.get("trigger", "always")
		records.append(record)
		by_id[id] = record
		by_name[str(record.name)] = id
	for record: Dictionary in current_official.records:
		record["effect"] = effect_for(record)
		records.append(record)
		by_id[str(record.id)] = record
		by_name[str(record.name)] = str(record.id)
		for alias: String in record.historical_aliases: by_name[alias] = str(record.id)
	var roster: Dictionary = read_json("official_roster.json")
	for alias: String in roster.get("aliases",{}):
		var canonical: String = str(roster.aliases[alias])
		if by_name.has(canonical): by_name[alias] = by_name[canonical]
	# Explicit reviewed class extensions retain one shared learned/save identity.
	for fact: Dictionary in roster.get("observations",[]):
		if fact.get("status","")!="existing_shared_class": continue
		var canonical: String=str(fact.runtime_name)
		if not by_name.has(canonical): continue
		var row: Dictionary=by_id[str(by_name[canonical])]
		if bool(row.get("runtime_blocked",false)): continue
		var job: String=str(fact["class"])
		if not row.classes.has(job): row.classes.append(job)
		if not row.has("class_learning_levels"): row["class_learning_levels"]={}
		if not row.has("class_costs"): row["class_costs"]={}
		if not row.has("class_references"): row["class_references"]={}
		row.class_learning_levels[job]=int(fact.level_display)
		row.class_costs[job]={"mp":int(fact.mp_display)}
		if str(fact.hp_display).is_valid_int(): row.class_costs[job]["hp"]=int(fact.hp_display)
		row.class_references[job]=fact.duplicate(true)
	relations.merge(current_official.local_design.get("relations",{}))
	source523.configure_arguments()
	var gravity: Dictionary = source523.elven_gravity_record()
	if not gravity.is_empty():
		records.append(gravity)
		source_built_ids[str(gravity.id)] = true
		by_id[gravity.id] = gravity
		by_name[gravity.name] = gravity.id
	# 혈맹 상인 books (글로잉 오라 1·2·3단계, 셋팅 업): their original spells,
	# built from the original rows (clan_book_spells523, decision 2026-12-10).
	for built: Dictionary in source523.clan_book_records():
		records.append(built)
		source_built_ids[str(built.id)] = true
		by_id[str(built.id)] = built
		# An existing name stays where it is: "셋팅 업" is the roster alias of
		# the saved 세팅 업 identity (official_roster.json aliases).
		if not by_name.has(str(built.name)): by_name[str(built.name)] = str(built.id)
	GUNNER523.install(self) # 총사 skills built from their original rows
	var public_profiles: Dictionary = REFERENCE_PROFILES523.profiles()
	# 총사 아머 피어싱, 광전사 크리티컬 크래쉬 and 익스플로전, from their rows.
	preload("res://scripts/skills/combat_book_spells523.gd").install(self)
	var direct_key: String = _source_direct_key()
	var stored: Variant = BAKE.read(SOURCE_DIRECT_BAKE, direct_key) if not direct_key.is_empty() else null
	var baked: Dictionary = stored.get("records", {}) if stored is Dictionary and stored.get("records") is Dictionary and stored.get("count") == records.size() else {}
	var prepared: Dictionary = {}
	var taken: Dictionary = {}
	source_direct_from = "off" if direct_key.is_empty() else ("baked" if not baked.is_empty() else "built")
	_unprepared = {}
	if not source523.profiles.is_empty():
		var by_class: Dictionary = {}
		for id: String in by_id: by_class.get_or_add(str(by_id[id].get("class", "")), {})[id] = by_id[id]
		for job: String in by_class:
			var raw: PackedByteArray = var_to_bytes(by_class[job])
			_unprepared[job] = [raw.size(), raw.compress(FileAccess.COMPRESSION_ZSTD)]
	for record: Dictionary in records:
		source523.prepare_estimate(record)
		var record_id: String = str(record.get("id", ""))
		if not baked.is_empty() and baked.has(record_id):
			# The same Dictionary stays registered in by_id/by_name. `baked` is
			# this call's own bake decode, read nowhere else: its values are
			# taken without another deep copy.
			record.clear()
			record.merge(baked[record_id] as Dictionary if not taken.has(record_id) else (baked[record_id] as Dictionary).duplicate(true))
			taken[record_id] = true # a repeated id gets its own copy
		else:
			source523.prepare_source_direct(record)
			if baked.is_empty(): prepared[record_id] = record.duplicate(true)
		_finish_record(record, public_profiles)
	if baked.is_empty() and not direct_key.is_empty() and prepared.size() == records.size():
		BAKE.write(SOURCE_DIRECT_BAKE, direct_key, {"count": records.size(), "records": prepared})
	# TWILIGHT 근사: skills given by worn equipment (EquipSpellClassID).
	for record: Dictionary in source523.equipment_spell_records(source523.bindings.get("class_ids",{}).keys()):
		record["effect"] = effect_for(record)
		records.append(record)
		by_id[str(record.id)] = record
		by_name[str(record.name)] = str(record.id)
	# Map skills (GivenSpellClassID): owned only inside a Land that gives them.
	for record: Dictionary in source523.map_spell_records(source523.bindings.get("class_ids",{}).keys()):
		record["effect"] = effect_for(record)
		records.append(record)
		by_id[str(record.id)] = record
		by_name[str(record.name)] = str(record.id)
	seed_starters()


## What follows a record's own original rows, for both readers.
func _finish_record(record: Dictionary, public_profiles: Dictionary) -> void:
	# TWILIGHT 근사: RequiredSpellClassID = prerequisite skill (learn guard).
	var required: Array = record.get("source_approx523",{}).get("requires",[])
	if not required.is_empty():
		if not relations.has(str(record.id)):relations[str(record.id)]={}
		relations[str(record.id)]["requires_skill"]=required.duplicate()
	REFERENCE_PROFILES523.install(record, public_profiles.get(str(record.id), {}), self)
	drop_replaced_stats(record)
	# Original 523 only (user rule 2026-12-08): a skill row bound to no
	# original SpellClass row never runs, whatever profile unblocked it.
	if not original_spell_bound(record):
		record["runtime_blocked"] = true
		record["blocked_reason"] = "원본 523 스킬이 없는 자체 스킬"
	# Reviewed archived exact rows (총사 마법탄·브레이크, 힐): original CastDelay.
	preload("res://scripts/skills/archived_rows523.gd").apply(record)
	source523.prepare_cast_conditions(record)
	# An official reference row the native 523 route admitted keeps the
	# roster's unpublished (null) MP / HP / delay / duration; the skill
	# window and cost checks read them as numbers (the detail view aborted
	# on float(null), leaving 고스트 아머 ... without buttons).
	if not bool(record.get("runtime_blocked", false)):
		for field: String in ["mp", "hp", "cooldown", "duration"]:
			if record.has(field) and not (record[field] is int or record[field] is float): record[field] = 0
	record["effect"] = effect_for(record)

## The records the current class may use (permitted(): its classes list
## names the job), in catalog order. Every other class's record can never be
## owned or enabled, so loops that end in owned()/enabled() walk only these
## (user 2026-12-01: "스킬은 해당 캐릭터 직업만 보게해"). Rebuilt when the
## catalog or the job changes.
func class_records() -> Array[Dictionary]:
	var job: String = str(world.get("job_class")) if world != null else ""
	if _class_records_key.size() == 4 and _class_records_key[0] == revision and _class_records_key[1] == records.size() \
		and is_same(_class_records_key[2], records) and _class_records_key[3] == job:
		return _class_records
	var mine: Array[Dictionary] = []
	for record: Dictionary in records:
		# Without a host there is no job yet: keep every record (the receivers'
		# own checks decide, as before).
		if world == null or permitted(record): mine.append(record)
	_class_records = mine
	_class_records_key = [revision, records.size(), records, job]
	return _class_records

## Base records that can receive combat trigger events, in catalog order.
## Keep live class, equipment, level and ownership checks in the receiver.
func combat_proc_records() -> Array[Dictionary]:
	_ensure_combat_record_index()
	return _proc_records

## Learned records and every equipment-granted candidate, in catalog order.
## Callers still check the real ownership and restrictions for each record.
func possible_owned_records() -> Array[Dictionary]:
	_ensure_combat_record_index()
	return _possible_owned_records

## Presentation only. Use the original passive's declared, visible BuffClass
## icon, without registering a timed effect or changing combat/save state.
func passive_buff_rows() -> Dictionary:
	var candidates: Array[Dictionary] = possible_owned_records()
	# A passive with a switch shows the BuffClass of its state.
	var service: Variant = world.get("original_skills") if world != null else null
	var switches: int = hash(service.toggles) if service != null else 0
	if not is_same(candidates, _passive_buff_source) or _passive_buff_source_revision != source523.revision or _passive_buff_switches != switches:
		_passive_buff_switches = switches
		_passive_buff_source = candidates
		_passive_buff_source_revision = source523.revision
		_passive_buff_rows = {}
		_passive_card_buff_rows.clear()
		for record: Dictionary in candidates:
			if (record.get("activation") != "passive" and not record.has("switch523")) or record.get("runtime_blocked", false): continue
			var id: String = str(record.get("id", ""))
			if int(learned.get(id, 0)) <= 0 or not source_learning_status(record).is_empty(): continue
			var profile: Dictionary = source523.profile_of(id)
			var spell: Dictionary = profile.get("row", {})
			if int(spell.get("SpellTypeID", 0)) != 3 or spell.get("TestSpell") != false: continue
			var ids: Array = SOURCE523.scalar_values(profile, "BuffClassID", "BuffClassID")
			if ids.size() != 1 or profile.get("buffs", []).size() != 1: continue
			var buff: Dictionary = profile.buffs[0].get("row", {})
			if buff.get("ID") != ids[0]: continue
			if record.has("switch523") and service != null and service.original_procs.is_on(id): buff = SOURCE523.SOURCE_ROWS.row("BuffClass", int(record.switch_buff523))
			if buff.get("IsShownBuffIcon") != true or buff.get("IsHide") != false or int(buff.get("OnIconID", 0)) <= 0: continue
			var key: String = "passive:" + id
			var effect: Dictionary = {"passive":true, "display_name":str(record.name), "desc":str(record.get("desc", "")),
				"skill_id":id, "source_snapshot":"patch523", "source_buff_class":buff}
			if int(record.get("approx_required_card", 0)) > 0:
				_passive_card_buff_rows[key] = {"record":record, "effect":effect}
			else:
				_passive_buff_rows[key] = effect
	if _passive_card_buff_rows.is_empty(): return _passive_buff_rows
	# Card possession can change independently of the learned skills.
	var result: Dictionary = _passive_buff_rows.duplicate()
	for key: String in _passive_card_buff_rows:
		var entry: Dictionary = _passive_card_buff_rows[key]
		if owned(entry.record): result[key] = entry.effect
	return result

func _ensure_combat_record_index() -> void:
	var job: String = str(world.get("job_class")) if world != null else ""
	if _combat_record_revision == revision and _combat_record_count == records.size() \
		and is_same(_combat_record_source, records) and _combat_record_learned == learned and _combat_record_job == job:
		return
	_combat_record_source = records
	_combat_record_count = records.size()
	_combat_record_revision = revision
	_combat_record_learned = learned.duplicate()
	_combat_record_job = job
	var procs: Array[Dictionary] = []
	var possible: Array[Dictionary] = []
	# Only the current class's records: every receiver ends in owned() or
	# enabled(), which require permitted().
	for base: Dictionary in class_records():
		if str(base.get("mode", "")) in COMBAT_PROC_MODES and not base.has("gunner523"):
			procs.append(base)
		if base.has("equipment_spell523") or base.has("map_spell523") or int(learned.get(str(base.get("id", "")), 0)) > 0:
			possible.append(base)
	_proc_records = procs
	_possible_owned_records = possible


static func read_json(filename: String) -> Dictionary:
	var result: Variant = BUILT_IN_DATA.read_json(ROOT_PATH + filename)
	return result if result is Dictionary else {}

static func effect_for(record: Dictionary) -> String:
	match str(record.get("mode", "")):
		"attack": return "damage"
		"turn_undead": return "turnUndead"
		"status": return str(record.get("status", "stun"))
		"heal", "convert", "cleanse", "local_heal": return "heal"
		"buff", "counter", "local_buff", "detect": return "defBuff"
		"teleport": return "teleport"
		"stealth": return "invisibility"
		"taunt", "toggle_proc", "summon": return "utility"
	return "passive"

## True when the row is bound to an original 523 SpellClass row
## (data/skills/player_skills523_bindings.json, identity by stable row id).
## Rows built from the original tables themselves (equipment spells, elven
## gravity, the 혈맹 상인 book spells of clan_book_spells523) carry their
## source spell and are not catalog rows.
static var _original_bindings: Dictionary = {}
## Rows this catalog built directly from original 523 table rows.
var source_built_ids: Dictionary = {}
func original_spell_bound(record: Dictionary) -> bool:
	if source_built_ids.has(str(record.get("id", ""))) or record.has("equipment_spell523") or record.has("map_spell523"): return true
	if _original_bindings.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/player_skills523_bindings.json"))
		_original_bindings = parsed.get("skills", {}) if parsed is Dictionary and parsed.get("skills") is Dictionary else {}
	return _original_bindings.has(str(record.get("id", "")))

## The row and every prerequisite or upgrade base it needs are original 523
## rows. A bound row whose base is a self-made skill can never be learned and
## is not shown either.
func original_chain_bound(record: Dictionary, seen: Dictionary = {}) -> bool:
	var id: String = str(record.get("id", ""))
	if seen.has(id): return true
	seen[id] = true
	if not original_spell_bound(record): return false
	var relation: Dictionary = relations.get(id, {})
	var needed: Array = []
	if not str(relation.get("upgrades_from", "")).is_empty(): needed.append(str(relation.upgrades_from))
	for raw: Variant in relation.get("requires_skill", []): needed.append(str(raw))
	for base_id: String in needed:
		var base: Dictionary = record_for(base_id)
		if not base.is_empty() and not original_chain_bound(base, seen): return false
	return true

func seed_starters() -> void:
	for record: Dictionary in records:
		if str(record.get("class")) == "공용" and int(record.get("stage", 1)) == 1:
			learned[str(record.id)] = maxi(1, int(learned.get(str(record.id), 0)))

func record_for(key: String) -> Dictionary:
	# Lookups in order; the official roster is asked only on a miss (a nested
	# get() default evaluated it on every call).
	if by_id.has(key): return by_id[key]
	var named: Variant = by_name.get(key, "")
	if by_id.has(named): return by_id[named]
	return current_official.record_for(key)

func minimum_level_for(record: Dictionary) -> int:
	var native: Dictionary=_source_learning_input(record)
	if native.has("minimum_level"):return int(native.minimum_level)
	return _host_minimum_level_for(record)


func _host_minimum_level_for(record: Dictionary) -> int:
	# Reference-only held-back rows (e.g. 버닝 드라이브, 매직 마스터(에이션트)) carry
	# no learning level. int(null) aborted reason()/buy_book()/learn() with a
	# script error; no known level means no level gate (they stay held back).
	var levels: Variant = record.get("class_learning_levels",{})
	var value: Variant = (levels as Dictionary).get(str(world.job_class),record.get("minimum_level",0)) if levels is Dictionary else record.get("minimum_level",0)
	return int(value) if value is int or value is float else 0


func level_locked(record: Dictionary) -> bool:
	# The new source learning threshold is for learning/UI only. Historical
	# owned spell execution retains its existing host level policy.
	if not (record.get("reference_approx523",false) or record.get("local_design",false) \
		or record.get("class_learning_levels",{}).has(str(world.job_class))): return false
	var minimum: int = _host_minimum_level_for(record)
	if int(world.level) >= minimum: return false
	_next_level = mini(_next_level, minimum)
	return true


## One frame's share of source523.share_profile_values_step: what this class
## may use is shared, the other classes' profiles are put away as bytes (17 MB).
func share_profiles_step() -> bool:
	if _plain523 == null: return false
	if _plain523._share_pending.is_empty(): return false
	if _plain523.fold_ids.is_empty() and world != null:
		for record: Dictionary in records:
			if not permitted(record): _plain523.fold_ids[str(record.get("id", ""))] = true
	return _plain523.share_profile_values_step(_plain523.SHARE_BUDGET_USEC, source523)

func permitted(record: Dictionary) -> bool:
	return record.get("classes", [record.get("class")]).has(world.job_class)

func owned(record: Dictionary) -> bool:
	if record.has("equipment_spell523"): return permitted(record) and equipment_spells().has(int(record.equipment_spell523))
	if record.has("map_spell523"): return permitted(record) and map_spells().has(int(record.map_spell523))
	# Every condition below is a side-effect-free AND that ends on "learned";
	# check that one first. Combat loops ask this for all ~480 records per hit
	# and most are not learned (523 auto-hunt: ~950 calls per attack).
	if int(learned.get(str(record.get("id", "")), 0)) <= 0: return false
	if not source_learning_status(record).is_empty():return false
	if bool(record.get("runtime_blocked", false)): return false
	# TWILIGHT 근사: a card-bound skill (LimitBuffCardID) works while that card is owned.
	if int(record.get("approx_required_card",0)) != 0 and not preload("res://scripts/cards/card_requirement523.gd").satisfied(world,int(record.approx_required_card)): return false
	return permitted(record) and int(learned.get(str(record.get("id", "")), 0)) > 0

var _equip_spells: Dictionary = {}
## [worn item IDs] the last answer was computed from.
var _equip_spells_items: Array = []
## Item ID -> [SpellClass IDs], inverted from source523.equip_spell_items.
var _equip_spell_by_item: Dictionary = {}
var _equip_spell_source: Dictionary = {}
## SpellClass IDs given by the currently worn items (TWILIGHT 근사, EquipSpellClassID).
## owned() asks this for every equipment-granted record: the worn item IDs are
## read each call (the slots can change at any time), but the spells are
## looked up per worn item and recomputed only when those IDs change.
## The map skills the open 523 Land gives now (GivenSpellClassID values).
func map_spells() -> Array:
	return world.current523_land_rule("GivenSpellClassID") if world != null and world.has_method("current523_land_rule") else []

func equipment_spells() -> Dictionary:
	if world == null or not world.has_method("impact_shares") or not world.impact_shares(): return _read_equipment_spells()
	var held: Variant = world._worn_held.get("equipment_spells")
	if held is Dictionary: return held
	held = _read_equipment_spells()
	world._worn_held["equipment_spells"] = held
	return held

func _read_equipment_spells() -> Dictionary:
	if world == null or source523.equip_spell_items.is_empty():
		_equip_spells = {}
		_equip_spells_items = []
		return _equip_spells
	if not is_same(_equip_spell_source, source523.equip_spell_items):
		_equip_spell_source = source523.equip_spell_items
		_equip_spell_by_item = {}
		for spell_id: Variant in _equip_spell_source:
			for item: Variant in _equip_spell_source[spell_id]:
				if not _equip_spell_by_item.has(int(item)): _equip_spell_by_item[int(item)] = []
				_equip_spell_by_item[int(item)].append(int(spell_id))
		_equip_spells_items = [null]
	var worn_ids: Array = []
	for slot: Variant in world.equipped_items:
		var worn: Variant = world.equipped_items[slot]
		if not worn is Dictionary: continue
		var physical: Variant = world.item_instances.get(str((worn as Dictionary).get("instance_id","")), {})
		var record: Dictionary = (physical as Dictionary).get("record", {}) if physical is Dictionary else {}
		var item_id: int = int(record.get("source_item_class_id", (worn as Dictionary).get("source_item_class_id",0)))
		if item_id > 0: worn_ids.append(item_id)
	if worn_ids == _equip_spells_items: return _equip_spells
	_equip_spells_items = worn_ids
	_equip_spells = {}
	for item_id: int in worn_ids:
		for spell_id: int in _equip_spell_by_item.get(item_id, []): _equip_spells[spell_id] = true
	return _equip_spells

func enabled(record: Dictionary) -> bool:
	# Every condition is a side-effect-free AND. The cheap ownership checks run
	# first: combat loops call this for all ~480 records on every hit, and the
	# spell-group source-ID adapter costs ~12 us per record (2026-11-15:
	# outgoing_damage + trigger ~15 ms per hit on desktop, ~1.9 s on the phone).
	if bool(record.get("runtime_blocked", false)): return false
	if not owned(record): return false
	if world.get("spell_group_conversion")!=null and not world.spell_group_conversion.allows(record):return false
	if level_locked(record):return false
	if bool(record.get("reference_approx523", false)):
		for prerequisite: String in relations.get(str(record.id), {}).get("requires_skill", []):
			if int(learned.get(prerequisite, 0)) <= 0: return false
	if str(record.get("class", "")) == "요정" and str(record.get("school", "")) in ["water","earth","wind","fire"]:
		if str(record.school) != str(schools.get("요정", "water")): return false
	if bool(record.get("requires_shield523", false)) and not _shield_worn(): return false
	# The original WeaponType / WeaponGroup rows, when there are any, are the
	# whole condition (토마호크 241: axe and spear, not the axe alone).
	var approx_weapons: Array = record.get("approx_weapon_types", [])
	if not approx_weapons.is_empty(): return approx_weapons.has(source_weapon_type_id())
	var required: Array = record.get("weapons", [])
	# "총" names no weapon type of its own: the gunner's guns are these two.
	if required.has("총"): required = required + ["라이플", "핸드캐넌"]
	return required.is_empty() or required.has(world._current_weapon_type())

## Original RequiredEquipSlotID 19 (ShieldHold: 다크 스턴, 다크 미러): a shield
## or a guarder in the off hand, not a second weapon.
func _shield_worn() -> bool:
	var worn: Variant = world.equipped_items.get("offhand", {})
	return worn is Dictionary and not (worn as Dictionary).is_empty()

## A learned skill of another spirit school (the original
## IsRequireSpellGroupMastery spell outside the current SpellGroup, or a 요정
## school skill of another school): kept, but not usable until the school is
## changed back (original UIErrorTextData 25078).
func school_locked(record: Dictionary) -> bool:
	if world.get("spell_group_conversion")!=null and not world.spell_group_conversion.allows(record):return true
	return str(record.get("class", "")) == "요정" and str(record.get("school", "")) in ["water","earth","wind","fire"] and str(record.school) != str(schools.get("요정", "water"))

func reason(record: Dictionary, buying: bool = false, supplied_book: String = "") -> String:
	var source_status: Dictionary=source_learning_status(record,true)
	if not source_status.is_empty():return str(source_status.message)
	if record.is_empty(): return "스킬 정보 없음"
	if not permitted(record): return "현재 직업에서 습득 불가"
	if bool(record.get("runtime_blocked", false)):
		if int(world.level) < minimum_level_for(record): return "Lv.%d 필요" % minimum_level_for(record)
		return CURRENT.blocked_reason(record)
	if int(learned.get(str(record.id), 0)) > 0: return "이미 습득함"
	if int(world.level) < minimum_level_for(record): return "Lv.%d 필요" % minimum_level_for(record)
	var rel: Dictionary = relations.get(str(record.id), {})
	for required: String in rel.get("requires_skill", []):
		if int(learned.get(required, 0)) < int(rel.get("requires_skill_level", {}).get(required, 1)):
			return "선행 스킬 필요: " + str(record_for(required).get("name", required))
	if not buying and int(world.inventory.get(supplied_book if not supplied_book.is_empty() else str(record.book_name), 0)) < 1: return "스킬북 필요"
	return ""

func buy_book(key: String) -> bool:
	var record := record_for(key)
	if record.get("source_bag_book", false):
		world.hud.show_message("획득한 원본 스킬서를 가방에서 사용하세요")
		return false
	var blocked := reason(record, true)
	if not blocked.is_empty():
		world.hud.show_message(blocked)
		return false
	# Rows without a host book price (native 523 rows learned from the original
	# skill book sold by the skill merchant) have no adena purchase here.
	# int(null) used to abort with a script error on every press.
	if not (record.get("book_cost") is int or record.get("book_cost") is float) or str(record.get("book_name", "")).is_empty() or record.get("book_name") == null:
		world.hud.show_message("원본 스킬서는 스킬 상인에게서 구입하세요")
		return false
	var price := maxi(0, int(record.get("book_cost", 0)))
	if int(world.gold) < price:
		world.hud.show_message("아데나 부족 · %d 필요" % price)
		return false
	var book: String = str(record.book_name)
	var previous_count: int = int(world.inventory.get(book, 0))
	world.gold -= price
	preload("res://scripts/loot/ownership_mark.gd").touch(world)
	world.inventory[book] = previous_count + 1
	world._update_hud("skill_catalog.buy_book")
	var result: Error = world._save_game(true)
	if result != OK and (bool(record.get("reference_approx523", false)) or bool(record.get("reference_book523", false))):
		world.gold += price
		preload("res://scripts/loot/ownership_mark.gd").touch(world)
		if previous_count > 0: world.inventory[book] = previous_count
		else: world.inventory.erase(book)
		preload("res://scripts/loot/ownership_mark.gd").touch(world)
		world._update_hud("skill_catalog.buy_book")
		world.hud.show_message("교본 구매 저장 실패 · 아데나 복구")
		return false
	return true

func learn(key: String, supplied_book: String = "") -> bool:
	var record := record_for(key)
	if record.get("source_bag_book", false):
		world.hud.show_message("획득한 원본 스킬서를 가방에서 사용하세요")
		return false
	if not supplied_book.is_empty() and not preload("res://scripts/shop/source523_skill_books.gd").registered(world,supplied_book,key):
		world.hud.show_message("스킬북 원본 정체 불일치 · 보존")
		return false
	if not supplied_book.is_empty():
		var definition: Dictionary = world._find_catalog_item_record(supplied_book)
		var native_reason: String = preload("res://scripts/shop/source523_skill_books.gd").learn_reason(world,preload("res://scripts/shop/source523_skill_books.gd").contract(int(definition.source_item_class_id)))
		if not native_reason.is_empty():world.hud.show_message(native_reason);return false
	var blocked := reason(record,false,supplied_book)
	if not blocked.is_empty():
		world.hud.show_message(blocked)
		return false
	# Validate every prerequisite before consuming the book. An UNKNOWN original
	# prerequisite is displayed as unknown; it is not invented by this service.
	var book: String = supplied_book if not supplied_book.is_empty() else str(record.book_name)
	var before_count: int = int(world.inventory.get(book,0))
	var before_revision: int = revision
	var before_learned: Dictionary = learned.duplicate(true)
	var before_buffs: Dictionary = world.active_skill_buffs.duplicate(true)
	preload("res://scripts/loot/ownership_mark.gd").touch(world)
	world.inventory[book] = before_count - 1
	learned[str(record.id)] = 1
	revision += 1
	world.original_skills.refresh_buffs_after_learning(str(record.id))
	var atomic_learning: bool = not supplied_book.is_empty() or bool(record.get("reference_approx523", false)) or bool(record.get("reference_book523", false))
	if atomic_learning and world._save_game(true) != OK:
		preload("res://scripts/loot/ownership_mark.gd").touch(world)
		world.inventory[book] = before_count
		learned = before_learned
		world.active_skill_buffs = before_buffs
		revision = before_revision
		world._update_hud("skill_catalog.learn")
		world.hud.show_message("습득 저장 실패 · 스킬북과 습득 상태 보존")
		return false
	if str(record.activation) == "passive":
		world.original_skills.vfx.emit_skill(str(record.id), "learn", world.player.global_position)
		world.original_skills.emit_reference_learning(record)
	world._refresh_speed_modifiers()
	world._update_hud("skill_catalog.learn")
	if not atomic_learning:world._save_game(true)
	var waits: bool = record.has("switch523") and not world.original_skills.original_procs.is_on(str(record.id))
	world.hud.show_message(str(record.name) + " 습득" + (" · 지금은 OFF · 퀵슬롯에 등록해 켜세요" if waits else ""))
	return true

func _lineage_signature() -> String:
	# Tests and migration adapters may edit learned directly; hash catches those
	# alongside the normal learn/import revision without touching old save data.
	return "%d|%s|%d|%d|%d|%d" % [revision,str(world.job_class),hash(learned),records.size(),source523.revision,hash(world.equipped_items.get("weapon",{}))]

# The world only opens this scope around synchronous, read-only stat work.
# Skill learning, weapon changes and relic updates outside it are read live.
func begin_stat_reads() -> void:
	_stat_reads_active = true

func end_stat_reads() -> void:
	_stat_reads_active = false
	_stat_read_signature = ""

func _projection_signature() -> String:
	if _stat_reads_active and not _stat_read_signature.is_empty(): return _stat_read_signature
	var signature: String = _impact_signature() if world.has_method("impact_shares") and world.impact_shares() else _lineage_signature() + _relic_signature()
	if _stat_reads_active: _stat_read_signature = signature
	return signature

## One impact asked about eleven times whether the learned skills, the weapon,
## the cards or the relic had changed, a hash of all of them each time.
func _impact_signature() -> String:
	var weapon: Variant = world.equipped_items.get("weapon")
	var held: Variant = world._worn_held.get("skill_signature")
	if held is Array and held[1] == int(world.level) and held[2] == revision and held[3] == _stages_seen and held[4] == str(world.job_class) \
		and held[5] == learned.size() and is_same(held[6], weapon) and held[7] == int(world.ownership_revision): return held[0]
	var signature: String = _lineage_signature() + _relic_signature()
	world._worn_held["skill_signature"] = [signature, int(world.level), revision, _stages_seen, str(world.job_class), learned.size(), weapon, int(world.ownership_revision)]
	return signature

func _refresh_resolved_cache() -> String:
	var signature: String = _projection_signature()
	if signature != resolved_signature:
		var keep: bool = keep_over_levels and not resolved_signature.is_empty()
		if _refresh_stages():
			keep = false
			_stat_read_signature = ""
			signature = _projection_signature()
		resolved_signature = signature
		# The level is the signature's last part.
		var others: String = signature.left(signature.rfind("|"))
		var level: int = int(world.level)
		if keep and others == _resolved_others and level >= _resolved_level:
			for id: String in _resolved_until.keys():
				if int(_resolved_until[id]) <= level: _forget_resolved(id)
			# A hit takes a kept one for one that can run (may_run_in_pass).
			for id: String in _resolved_until.keys():
				if not enabled(by_id[id]): _forget_resolved(id)
		else:
			resolved_cache.clear();resolved_clears+=1
			_resolved_until.clear()
		_resolved_others = others
		_resolved_level = level
	return signature

## A skill reads the character's level only as "this level or more": the rows of
## player_skills523, relic_spell_effects and relic_spell_invoke and
## level_locked() note the lowest one not reached. Below it a resolved skill
## stays as it is over a level-up (knight, all 142 skills: 55-70 ms on PC in the
## frame of the level-up; 5 of the levels 75-120 change one or three of them).
const LEVEL_READERS: Array[GDScript] = [SOURCE523, RELIC_LEVELS.EFFECTS, RELIC_LEVELS.EFFECTS.INVOKE]
const NO_LEVEL: int = 1 << 30
var keep_over_levels: bool = true # Test switch.
var _next_level: int = NO_LEVEL
var _resolved_until: Dictionary = {} # id -> the level that may change it
var _resolved_others: String = ""
var _resolved_level: int = 0

func _forget_resolved(id: String) -> void:
	resolved_cache.erase(id)
	resolved_clears += 1
	_resolved_until.erase(id)

## The lowest level noted since the last call.
func _take_next_level() -> int:
	var next: int = _next_level
	_next_level = NO_LEVEL
	for reader: GDScript in LEVEL_READERS:
		next = mini(next, int(reader.next_level))
		reader.next_level = NO_LEVEL
	return next

func _resolved_reference(record: Dictionary) -> Dictionary:
	_refresh_resolved_cache()
	return _resolve_in_current_cache(record)

func _resolve_in_current_cache(record: Dictionary) -> Dictionary:
	var id: String=str(record.get("id",""))
	# World quickslots and the skill browser keep deep copies of this catalog.
	# Accept exact copies, then resolve the canonical row; altered records do
	# not acquire native effects merely by carrying a known ID.
	if not id.is_empty() and by_id.has(id) and (is_same(by_id[id],record) or by_id[id] == record):
		if not resolved_cache.has(id):
			var noted: int = _take_next_level()
			var result: Dictionary = _resolve_uncached(by_id[id])
			# elf_original523: the rows' amount replaced the text; its note goes last.
			if result.has("heal_note") and not str(result.get("runtime_desc", "")).ends_with(str(result.heal_note)):
				for field: String in ["desc", "runtime_desc"]: result[field] = str(result.get(field, "")) + " " + str(result.heal_note)
			var identity: Dictionary = by_id.get(str(result.get("relic_resolved_id", id)), {})
			var runs: bool = enabled(record)
			resolved_cache[id] = RELIC_LEVELS.project(world, result, identity, runs)
			# One that could not run (no shield in hand) is read again at any level.
			_resolved_until[id] = mini(_take_next_level(), _swaps_until) if runs else 0
			_next_level = mini(noted, _resolved_until[id])
		return resolved_cache[id]
	return _resolve_uncached(record)

func resolve(record: Dictionary) -> Dictionary:
	# Callers may alter a resolved action; never hand out the cached source.
	return _resolved_reference(record).duplicate(true)

func _relic_signature() -> String:
	# The level stays last (_refresh_resolved_cache).
	return "|relic:%d|%d|%d|%d|%d" % [RELIC_LEVELS.state_key(world), hash(world.equipped_items.get("weapon", {})), hash(schools), _stages_seen, int(world.level)]

## ---- Enhancement stages (spell_stages523) ----
var _stages = SOURCE523.STAGES.new()
var _stage_key: int = 0
## Every record as it was before the original rows were read: class -> [size,
## zstd of var_to_bytes({id: record})]; opened only when a stage changed.
var _unprepared: Dictionary = {}
var _raw: Dictionary = {} # those of the stages in force, until prepared
var _raw_public: Dictionary = {}
var _staged_records: Dictionary = {}
var dressers: Array[Callable] = [] # what the skill service writes on each record after configure()

## Stage of a skill card: its own enhancement and the worn relic's raise.
func card_stage(card: Dictionary) -> int:
	return int(RELIC_LEVELS.level_for(world, int(card.get("GradeID", 0)), RELIC_LEVELS.skill_card_level(world, int(card.get("ID", 0)))).effective_level)

func _any_stage() -> bool:
	if world == null or _plain523.profiles.is_empty() or LEARNING_SOURCE.not_installed(): return false
	var cards: Variant = world.get("skill_cards523")
	if cards != null and cards.get("state") is Dictionary and cards.state.get("cards", {}).values().any(func(card: Dictionary) -> bool: return int(card.get("level", 0)) > 0): return true
	return world.get("equipped_catalog") is Dictionary and RELIC_LEVELS.ensure_loaded() and bool(RELIC_LEVELS.for_world(world, world.equipped_catalog.get("성물", {})).active)

## Chooses the reader for the stages in force; true when it changed. The rows
## are looked through only after a card, the relic or the class changed.
var _stage_basis: Array = []
var _next: Dictionary = {} # the reader being prepared, see stage_step
func stage_waits() -> bool: return not _next.is_empty()
var may_wait: bool = false # set by the running skill tick
func _refresh_stages() -> bool:
	var basis: Array = [RELIC_LEVELS.state_key(world) if world != null else 0, str(world.get("job_class")) if world != null else "", _plain523.revision, LEARNING_SOURCE.cache_generation()]
	if basis == _stage_basis: return false
	_stage_basis = basis
	var any: bool = _any_stage()
	if any and may_wait:
		_next["roots"] = _stage_roots()
		return false
	return _choose_stages(_find_stages(_stage_roots()) if any else {})

func _choose_stages(stages: Dictionary) -> bool:
	_next.erase("roots")
	var key: int = 0 if stages.is_empty() else hash([stages.spell, stages.buff, stages.plain, _stage_basis[1], _stage_basis[2], _stage_basis[3]])
	if key == int(_next.get("key", _stage_key)): return false
	_next = {}
	if key == _stage_key: return false
	var reader = _plain523 if stages.is_empty() else SOURCE523.STAGES.staged(_plain523, stages)
	if may_wait and not stages.is_empty():
		_next = {"key":key, "reader":reader, "ready":{}}
		return false
	_adopt_stages(key, reader, _open_raw(stages), {})
	return true

func _adopt_stages(key: int, reader: RefCounted, raw: Dictionary, ready: Dictionary) -> void:
	_stage_key = key
	source523 = reader
	_raw = raw
	_staged_records = ready

func _stage_roots() -> Array:
	var roots: Array = []
	for record: Dictionary in class_records():
		var spell: int = _spell_of(record)
		if spell > 0: roots.append(spell)
	if _stages.also.is_empty():
		_stages.also = SOURCE523.STAGES.PICKED.duplicate(true)
		for rule: Dictionary in _plain523.estimated_rules.values():
			var runs: Array = [int(rule.get("effect_spell", 0)), int(rule.get("runtime", {}).get("effect_spell523", 0))].filter(func(run: int) -> bool: return run > 0)
			if not runs.is_empty(): _stages.also[int(rule.spell_id)] = _stages.also.get(int(rule.spell_id), []) + runs
		# 컨트롤 오라: one spell for each number of other auras.
		var direct: Dictionary = _plain523.approx_rules().get("basic_passives", {}).get("direct", {})
		for id: String in direct:
			if direct[id].has("steps"): _stages.also[_plain523._source_spell(id)] = direct[id].steps.spells.map(func(spell: float) -> int: return int(spell))
		_stages.also[45192] = _stages.also.get(45192, []) + [119862] # 엘리멘탈 스턴 -> what the guardian does when it fails
	return roots

func _find_stages(roots: Array) -> Dictionary:
	var apart: Dictionary = {}
	for binding: Dictionary in RELIC_LEVELS.EFFECTS.bindings().get("skills", {}).values(): apart[int(binding.spell_id)] = true
	var stages: Dictionary = _stages.collect(roots, card_stage, apart)
	return {} if stages.spell.is_empty() and stages.buff.is_empty() else stages

## The unprepared records a stage may touch, their public profiles beside them.
func _open_raw(stages: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	_raw_public = {}
	if stages.is_empty() or _unprepared.is_empty(): return result
	var opened: Dictionary = {}
	var public_profiles: Dictionary = REFERENCE_PROFILES523.profiles()
	for record: Dictionary in class_records():
		var id: String = str(record.id)
		var spell: int = _spell_of(record)
		if not (stages.roots.has(spell) or stages.within.values().any(func(roots: Dictionary) -> bool: return roots.has(spell))): continue
		var job: String = str(record.get("class", ""))
		if not opened.has(job):
			var packed: Array = _unprepared.get(job, [])
			opened[job] = {} if packed.is_empty() else bytes_to_var(packed[1].decompress(int(packed[0]), FileAccess.COMPRESSION_ZSTD))
		if not opened[job].has(id): continue
		result[id] = opened[job][id]
		if public_profiles.has(id): _raw_public[id] = public_profiles[id]
	return result

## While the game runs, the rows are read a little a frame, the next stages are
## prepared one skill a frame and then taken at once; until then the former
## ones count. "", "working" or "taken".
const READ_USEC := 3000
func stage_step() -> String:
	may_wait = true
	if _next.is_empty(): return ""
	if _next.has("roots"):
		if not _stages.read_ahead(_next.roots, READ_USEC): return "working"
		if not _choose_stages(_find_stages(_next.roots)): return "working"
		return _stages_taken()
	if not _next.has("raw"):
		var kept: Dictionary = _raw_public
		_next["raw"] = _open_raw(_next.reader.stages)
		_next["public"] = _raw_public
		_raw_public = kept
		return "working"
	for id: String in _next.raw:
		if _next.ready.has(id) or int(learned.get(id, 0)) <= 0: continue
		var now: Array = [_stage_key, source523, _raw, _raw_public, _staged_records]
		_raw_public = _next.public
		_adopt_stages(_next.key, _next.reader, _next.raw, _next.ready)
		_stage_record(by_id[id])
		_adopt_stages(now[0], now[1], now[2], now[4])
		_raw_public = now[3]
		return "working"
	_raw_public = _next.public
	_adopt_stages(_next.key, _next.reader, _next.raw, _next.ready)
	_next = {}
	return _stages_taken()

## Part of the signature: what was read between the change and this (procs,
## worn buffs) still has the former stage and is read again.
var _stages_seen: int = 0
func _stages_taken() -> String:
	_stages_seen += 1
	resolved_signature = ""
	stat_signature = ""
	return "taken"

## The catalog row as it stands with the stage rows: prepared again by the
## same steps from what it was before them.
func _stage_record(record: Dictionary) -> Dictionary:
	var id: String = str(record.get("id", ""))
	if is_same(source523, _plain523) or not (_raw.has(id) or _staged_records.has(id)) or not by_id.has(id) or not (is_same(by_id[id], record) or by_id[id] == record): return record
	if not _staged_records.has(id):
		var staged: Dictionary = _raw[id]
		_raw.erase(id)
		var spell: int = int(record.get("source_spell_class_id", 0))
		if spell in SOURCE523.CLAN_BOOK.SPELLS: # built from its rows, not prepared
			var built: Dictionary = SOURCE523.CLAN_BOOK.record(source523._source_profile(spell).get("profile", {}), source523.bindings.get("class_ids", {}))
			if not built.is_empty(): staged = built
		var relation: Variant = relations.get(id)
		if relation is Dictionary: relations[id] = relation.duplicate(true)
		source523.prepare_estimate(staged)
		source523.prepare_source_direct(staged)
		_finish_record(staged, _raw_public)
		for dress: Callable in dressers: dress.call(staged)
		drop_replaced_stats(staged)
		# Its links to other skills stay as they were.
		if relation is Dictionary: relations[id] = relation
		else: relations.erase(id)
		# A counter written as numbers per weapon: [BuffClass, InvokeOption] of each.
		for index: int in staged.get("counter_stage", []).size():
			var option: Array = staged.counter_stage[index]
			var more: float = source523.stage_add("buff", int(option[0]), "InvokeOption", int(option[1])) / 1000000.0
			for kind: String in staged.counter_kinds: staged.counter_chances[index][kind] = float(staged.counter_chances[index][kind]) + more
		# A stage only adds numbers: a passive that keeps a public profile or a
		# local design goes on with it, and stage_extras adds its rows.
		if str(staged.get("mode", "")) != str(record.get("mode", "")) or staged.has("source_approx523") != record.has("source_approx523"): staged = record
		_staged_records[id] = staged
	return _staged_records[id]

## Skills no stage touches keep reading the plain rows, with their memos.
func _resolve_uncached(record: Dictionary) -> Dictionary:
	if is_same(source523, _plain523): return _resolve_with(record)
	var staged = source523
	if not _staged_now(record): source523 = _plain523
	var result: Dictionary = _resolve_with(_stage_record(record))
	source523 = staged
	return result

func _staged_now(record: Dictionary) -> bool:
	return SOURCE523.STAGES.touches(_spell_of(record), source523.stages, spell_swaps())

func _spell_of(record: Dictionary) -> int:
	return int(record.get("source_spell_class_id", _plain523.row_of(str(record.get("id", ""))).get("ID", 0)))

func _resolve_with(record: Dictionary) -> Dictionary:
	var result: Dictionary = record.duplicate(true)
	result["relic_resolved_id"] = str(record.id)
	var family: Dictionary = {str(record.id):true}
	var native_upgrade := false
	var public_upgrades: Array[Dictionary] = []
	# Apply each augment once, in ancestry order. A stronger tier's values
	# replace weaker values rather than adding both passive stat packages.
	var candidates: Array[Dictionary] = possible_owned_records()
	for _depth: int in candidates.size():
		var changed := false
		for augment: Dictionary in candidates:
			var id := str(augment.id)
			if family.has(id): continue
			var rel: Dictionary = relations.get(id, {})
			if not family.has(str(rel.get("upgrades_from", ""))) or not owned(augment): continue
			if bool(augment.get("reference_approx523", false)):
				if level_locked(augment): continue
				public_upgrades.append(rel.get("patch", {}))
			else:
				result.merge(rel.get("patch", {}), true)
				native_upgrade = true
			family[id] = true
			result["resolved_grade"] = augment.grade
			result["relic_resolved_id"] = id
			changed = true
		if not changed: break
	var job: String=str(world.job_class)
	if record.get("class_learning_levels",{}).has(job):
		result["minimum_level"]=_host_minimum_level_for(record)
		result.merge(record.get("class_costs",{}).get(job,{}),true)
		result["display_class"]=job
		result["current_class_reference"]=record.class_references[job].duplicate(true)
		if result.has("design_provenance"):
			for field: String in ["minimum_level","mp"]:
				result.design_provenance[field]={"value":result[field],"status":"official","basis":record.class_references[job].source_url}
		if result.has("official"):
			result.official["source_url"]=record.class_references[job].source_url
			result.official["learning_level"]=result.minimum_level
			result.official["mp_cost"]=result.mp
	if result.has("bow_range") and world._current_weapon_type() == "활": result["range"] = float(result.bow_range)
	if result.has("other_gun_range") and world._current_weapon_type() != "라이플": result["range"] = float(result.other_gun_range)
	source523.active_swap = spell_swaps()
	result = source523.apply_to(result, job, native_upgrade)
	source523.project_self_buff(result, job, int(world.level), source_weapon_type_id())
	_replace_cost_and_mana(result)
	for patch: Dictionary in public_upgrades:
		result.merge(patch, true)
		result["reference_upgrade523"] = true
		if patch.has("stats"): result["reference_upgrade_stats"] = patch.stats
		if patch.has("power") and result.get("approx_child", {}).get("effect") == "damage":
			# Keep the admitted child's dice, timing and follow-up graph.
			result.approx_child["base"] = maxi(int(result.approx_child.get("base", 0)), int(patch.power))
	source523.apply_effect_spell(result)
	if result.get("reference_flexible_weapon", false) and world._current_weapon_type() == "활":
		result["attack_type"] = "ranged"
		result["range"] = maxf(314, float(result.get("range", 0)))
	# 피닉스: its form for the held weapon, "0" for every other one.
	if result.has("weapon_forms523"): result.merge(result.weapon_forms523.get(str(source_weapon_type_id()), result.weapon_forms523["0"]), true)
	_replace_spell(result, job)
	if result.has("reference_drain_spell"): source523._apply_mana_drain(result)
	if str(result.get("mode", "")) == "turn_undead" and result.has("source523"): source523.apply_turn_rows(result, int(source523.active_swap.get(int(result.source523.spell_id), int(result.source523.spell_id))))
	if str(result.get("progression523", {}).get("kind", "")) == "attack_change": source523.attack_change(result, int(result.source523.spell_id), source523.active_swap)
	elif str(result.get("progression523", {}).get("kind", "")) == "rapid":
		GUNNER523.rapid_shot(result, source523, source_weapon_type_id(), _spell_learned(GUNNER523.RAPID_TROOPER) and enabled(by_id[source523.record_for_spell(GUNNER523.RAPID_TROOPER)]))
	if not source523.stages.is_empty():
		for id: String in family: source523.stage_fields(result, id)
	# Self-made name-matched boosts (reference_boost_skills, fairy master +25
	# heal / +12 MP) have no original basis and are not applied (user rule
	# 2026-12-08).
	return result

## SpellTransformID replacements in force now, each followed to its end.
var _swaps: Dictionary = {}
var _swaps_signature: String = ""
var _swaps_until: int = 1 << 30 # the level that may change them
func spell_swaps() -> Dictionary:
	if world == null or source523.bindings.is_empty(): return {}
	var signature: String = _projection_signature()
	if signature != _swaps_signature:
		_swaps_signature = signature
		var noted: int = _take_next_level()
		var asked: Dictionary = {} # one skill can have many replacements
		var owns: Callable = func(id: String) -> bool:
			if not asked.has(id): asked[id] = by_id.has(id) and enabled(by_id[id])
			return asked[id]
		_swaps = source523.spell_swaps(owns, _spell_learned, source_weapon_type_id(), possible_owned_records())
		_swaps_until = _take_next_level()
		_next_level = mini(noted, _swaps_until)
	return _swaps

func _spell_learned(spell_id: int) -> bool:
	var id: String = source523.record_for_spell(spell_id)
	return not id.is_empty() and int(learned.get(id, 0)) > 0

## Casts whose own runtime already follows the replacing rows
## (requiem_genocide_strikes: 62624 -> 92953).
const OWN_REPLACEMENT: Array[int] = [62624]

## The cast this character makes now: the record's own spell, or the one an
## owned SpellTransformID puts in its place, a replaced spell inside its chain
## included (타이탄 스턴 52591 -> 114792), then the weapon's range and the
## caster's level rows. Toggles, stacks and local designs run their own rows.
func _replace_spell(result: Dictionary, job: String) -> void:
	if str(result.get("activation", "")) != "active" or bool(result.get("runtime_blocked", false)) or not str(result.get("source523_block_reason", "")).is_empty(): return
	if str(result.get("mode", "")) in ["toggle_proc", "source_toggle"] or result.has("progression523") or bool(result.get("local_design", false)) and str(result.get("local_kind", "")) != "generic": return
	var own: int = int(source523.row_of(str(result.get("id", ""))).get("ID", 0))
	if own <= 0 or own in OWN_REPLACEMENT: return
	# A search row that only casts its effect spell (파이널 데스 62794 -> 62804).
	var base: int = int(source523.cast_spell_of(own))
	var swap: Dictionary = source523.active_swap
	var to: int = int(swap.get(own, own))
	if to != own: base = int(source523.cast_spell_of(to))
	base = int(swap.get(base, base))
	if base != own:
		source523.replace_cast(result, base, swap, job)
		if to != own: result["approx_transform"] = {"from_spell":own,"to_spell":base}
	elif result.has("source_approx523_active") and source523.swap_touches(own, swap):
		source523.replace_cast(result, own, swap, job)
	var bonus: Dictionary = result.get("range_by_weapon523", {})
	if not bonus.is_empty():
		result["range"] = float(result.get("range", 0)) + 32.0 * float(int(bonus.get(source_weapon_type_id(), 0)) + int(bonus.get(0, 0)))
	if result.has("source_approx523_active"): source523.project_self_buff(result, job, int(world.level), source_weapon_type_id())

static func _can_add_static_stats(fields: Dictionary) -> bool:
	return fields.get("mode", "") == "stats" or fields.has("stats") or fields.has("source_approx523") or fields.has("id")

func _static_stat_upgrade_ancestors() -> Dictionary[String, bool]:
	var ancestors: Dictionary[String, bool] = {}
	for relation: Dictionary in relations.values():
		if not _can_add_static_stats(relation.get("patch", {})): continue
		var parent: String = str(relation.get("upgrades_from", ""))
		while not parent.is_empty() and not ancestors.has(parent):
			ancestors[parent] = true
			parent = str(relations.get(parent, {}).get("upgrades_from", ""))
	return ancestors

func _ensure_stat_index() -> void:
	var signature: String = _refresh_resolved_cache()
	if signature==stat_signature:return
	stat_signature=signature
	static_stat_totals.clear();weighted_stat_entries.clear()
	_passive_detail_entries.clear()
	static_speed=1.0
	approx_invokes.clear()
	two_handed_shield_types.clear()
	_speed_priorities.clear()
	superseded.clear()
	_passive_group_stats.clear()
	_passive_group_ranks.clear()
	peace_speed.clear()
	stat_rebuild_count+=1
	# TWILIGHT 근사 passives (data/skills/source_approx523.json): a non-overlap
	# original BuffGroup keeps only its highest-priority learned passive.
	var approx_groups: Dictionary = {}
	var approx_weapon: int = source_weapon_type_id()
	var job: String = str(world.job_class)
	var upgrade_ancestors := _static_stat_upgrade_ancestors()
	var amplifiers: Array = []
	var stage_parts: Array = []
	# Prerequisites of single parts: a spirit or awakening skill of another
	# group is kept but not in use.
	var in_use: Dictionary = learned.duplicate()
	for id: String in learned:
		if by_id.has(id) and school_locked(by_id[id]): in_use.erase(id)
	for record: Dictionary in possible_owned_records():
		# The passive an active skill brings (ActiveSpellPassiveSpellClassID)
		# is on while the skill is learned, whatever weapon its cast needs.
		if record.has("source_active_passive523") and not is_same(source523, _plain523) and _staged_now(record): record = _stage_record(record)
		if record.has("source_active_passive523") and owned(record) and not level_locked(record) and not school_locked(record) \
				and record.source_active_passive523.get("requires",[]).all(func(id: String) -> bool: return int(in_use.get(id,0))>0):
			_group_parts(approx_groups, str(record.id), record.source_active_passive523, approx_weapon, in_use)
		elif not source523.stages.is_empty() and str(record.get("activation", "")) == "passive" and not record.has("source_approx523") and not record.has("source_direct523") and enabled(record):
			for part: Dictionary in source523.stage_extras(str(record.id)): stage_parts.append(part)
		# A cast-only record gets its full projection on demand. Upgrades and
		# original progression can supply a passive even if the base mode differs.
		var local_design: bool = bool(record.get("local_design", false))
		var reference_stats: bool = bool(record.get("reference_approx523", false)) \
			and record.get("activation") == "passive" and not record.get("stats", {}).is_empty()
		var may_project_stats: bool = upgrade_ancestors.has(str(record.id)) or record.get("mode", "") == "stats" or reference_stats \
			or record.has("source_approx523") or source523.may_project_static_stats(str(record.id)) \
			or _can_add_static_stats(record.get("class_costs", {}).get(job, {}))
		if not (local_design or may_project_stats) or not enabled(record): continue
		if local_design:
			static_speed=maxf(static_speed,float(record.get("passive_speed",1)))
		if not may_project_stats: continue
		var resolved: Dictionary = _resolve_in_current_cache(record)
		if not str(resolved.get("source523_block_reason","")).is_empty():continue
		if resolved.has("source_approx523"):
			var spec: Dictionary=resolved.source_approx523
			if not spec.get("requires",[]).all(func(required: String) -> bool: return int(learned.get(required,0))>0):continue
			var projected: Dictionary = {}
			for row: Dictionary in spec.get("rows",[]):
				if row.stat == "canEquipWithTwoHanded": two_handed_shield_types.append_array(row.weapons if not row.weapons.is_empty() else spec.weapons)
			# A basic passive's own `stats` hold only the relic / skill card
			# increments over the base rows (relic_spell_effects.project).
			if record.has("basic_original523") and (spec.weapons.is_empty() or approx_weapon in spec.weapons):
				for key: String in resolved.get("stats",{}):
					# `speed` is a multiplier (1.0 + increment), the rows are percents.
					if key == "speed": projected["moveSpeedPct"] = float(projected.get("moveSpeedPct",0.0)) + (float(resolved.stats[key]) - 1.0) * 100.0
					else: projected[key] = float(projected.get(key,0.0)) + float(resolved.stats[key])
			_group_parts(approx_groups, str(record.id), spec, approx_weapon, in_use, projected, resolved.get("reference_upgrade_stats", {}))
			continue
		if str(resolved.mode)=="amplify": amplifiers.append(str(record.id))
		if str(resolved.mode)!="stats" and not reference_stats:continue
		static_speed=maxf(static_speed,float(resolved.get("stats",{}).get("speed",1)))
		var stats: Dictionary=resolved.get("stats",{})
		var aura_count := 0
		if record.has("reference_aura_steps"):
			for aura_id: String in record.reference_aura_steps:
				if owned(record_for(aura_id)): aura_count += 1
			static_stat_totals["meleeDamage"] = float(static_stat_totals.get("meleeDamage", 0)) + aura_count
			static_stat_totals["rangedDamage"] = float(static_stat_totals.get("rangedDamage", 0)) + aura_count
			static_stat_totals["referenceArmor"] = float(static_stat_totals.get("referenceArmor", 0)) - aura_count
		var conditions: Dictionary=resolved.get("stat_conditions",{})
		if record.get("activation")=="passive" and not stats.is_empty():
			_passive_detail_entries[str(record.id)]={"stats":stats,"conditions":conditions,"aura":aura_count}
		for key: String in stats:
			var condition: Dictionary=conditions.get(key,{})
			var value: float=float(stats[key])
			if condition.has("weight_min_percent"):
				if not weighted_stat_entries.has(key):weighted_stat_entries[key]=[]
				weighted_stat_entries[key].append({"minimum":float(condition.weight_min_percent),"value":value})
			else:static_stat_totals[key]=float(static_stat_totals.get(key,0.0))+value
	_add_stage_parts(approx_groups, stage_parts, approx_weapon, in_use)
	for group_key: String in approx_groups:
		var chosen: Dictionary=approx_groups[group_key].entry
		if group_key.begins_with("group:") and ["moveSpeedPct","attackSpeed","castSpeed"].any(func(key: String) -> bool: return float(chosen.stats.get(key,0.0)) > 0.0):
			_speed_priorities[int(group_key.trim_prefix("group:"))] = int(approx_groups[group_key].rank[0])
		if group_key.begins_with("group:"):
			_passive_group_stats[int(group_key.trim_prefix("group:"))] = chosen.stats
			_passive_group_ranks[int(group_key.trim_prefix("group:"))] = int(approx_groups[group_key].rank[0])
		if not chosen.stats.is_empty():
			var shown: Dictionary = _passive_detail_entries.get(str(chosen.id),{}).get("stats",{}).duplicate()
			for key: String in chosen.stats:
				if not key.begins_with("counterIgnore"): shown[key] = float(shown.get(key,0.0)) + float(chosen.stats[key])
			_passive_detail_entries[str(chosen.id)]={"stats":shown,"conditions":{},"aura":0}
		for key: String in chosen.stats:
			if key=="moveSpeedPct":static_speed=maxf(static_speed,1.0+float(chosen.stats[key])/100.0)
			else:static_stat_totals[key]=joined(key,float(static_stat_totals.get(key,0.0)),float(chosen.stats[key]))
		for invoke: Dictionary in chosen.invokes:
			var copy: Dictionary=invoke.duplicate(true)
			copy["skill_id"]=str(chosen.id)
			# A worn buff of the same non-overlap BuffGroup competes with it (source_invokes523).
			if group_key.begins_with("group:"):copy["group"]={"id":int(group_key.trim_prefix("group:")),"overlap":false,"priority":int(approx_groups[group_key].rank[0])}
			else:copy.erase("group")
			if str(copy.kind)=="peace_speed":peace_speed=[float(copy.percent),float(copy.seconds)]
			else:approx_invokes.append(copy)
	for id: String in amplifiers:
		var group: Dictionary=source523.buff_group_of(id)
		if not group.is_empty() and approx_groups.has("group:%d" % int(group.id)) and int(approx_groups["group:%d" % int(group.id)].rank[0])>int(group.priority):superseded[id]=true

## An estimated number whose original row counts instead
## (basic_passives.beside, drop) leaves the record and its upgrade patch.
## So does a made-up cast value of a stat that is always on (세인트 이뮨 홀드
## 내성 93644, 헤라클레스 STR 89372).
func drop_replaced_stats(record: Dictionary) -> void:
	var spec: Dictionary = record.get("source_active_passive523",{})
	var names: Array = spec.get("drop",[]).duplicate()
	if str(record.get("activation","")) == "active" and not spec.is_empty() and spec.weapons.is_empty() and spec.requires.is_empty():
		for entry: Dictionary in spec.rows:
			if int(entry.level) == 0 and entry.weapons.is_empty() and not entry.has("requires"): names.append(str(entry.stat))
	for stat_name: String in names:
		record.get("stats",{}).erase(stat_name)
		relations.get(str(record.id),{}).get("patch",{}).get("stats",{}).erase(stat_name)

## Two sources of one stat add up; ChangeWeaponAttackRange states the range
## itself, so the longest counts (체인소드 마스터리 3 under (임팩트) 4).
static func joined(key: String, held: float, more: float) -> float:
	return maxf(held, more) if key.begins_with("weaponRange") and not key.begins_with("weaponRangeAdd") else held + more

## Each separate buff of a learned passive as one candidate: its own
## non-overlap BuffGroup keeps only the highest priority across all skills. A
## buff whose weapon or level is not met is not worn and takes no group.
## `added`: increments over the passive's own rows; `patch`: values instead.
func _group_parts(groups: Dictionary, id: String, spec: Dictionary, weapon: int, in_use: Dictionary, added: Dictionary = {}, patch: Dictionary = {}) -> void:
	var index: int = 0
	for part: Dictionary in SOURCE523.approx_parts(spec, in_use):
		var stats: Dictionary = SOURCE523.approx_values({"rows":part.rows,"weapons":spec.get("weapons",[])}, int(world.level), weapon)
		if index == 0:
			stats.merge(patch, true)
			for key: String in added: stats[key] = float(stats.get(key,0.0)) + float(added[key])
		index += 1
		var invokes: Array = SOURCE523.approx_level_rows(part.invokes, int(world.level), weapon, spec.get("weapons",[]))
		if stats.is_empty() and invokes.is_empty(): continue
		var group: Dictionary = part.group
		var key: String = "%s#%d" % [id, index] if group.is_empty() or bool(group.get("overlap",true)) else "group:%d" % int(group.id)
		var rank: Array = [int(group.get("priority",0)), int(group.get("buff_id",0))]
		if not groups.has(key) or rank > groups[key].rank: groups[key] = {"rank":rank,"entry":{"id":id,"stats":stats,"invokes":invokes}}

## What a stage adds beside the numbers a passive keeps (stage_extras).
func _add_stage_parts(groups: Dictionary, parts: Array, weapon: int, in_use: Dictionary) -> void:
	var best: Dictionary = {}
	for part: Dictionary in parts:
		if not part.worn.is_empty(): best[int(part.worn.id)] = maxi(int(part.worn.priority), int(best.get(int(part.worn.id), groups.get("group:%d" % int(part.worn.id), {"rank":[0]}).rank[0])))
	for index: int in parts.size():
		var part: Dictionary = parts[index]
		if part.worn.is_empty() or int(part.worn.priority) == int(best[int(part.worn.id)]): _group_parts(groups, "stage:%d" % index, part, weapon, in_use)

## BuffGroupPriority of the learned passive that gives speed now in this
## original BuffGroup, 0 when none does.
func speed_passive_priority(group_id: int) -> int:
	_ensure_stat_index()
	return int(_speed_priorities.get(group_id, 0))

## What the learned passives of one non-overlap BuffGroup add to the stats now.
var _passive_group_stats: Dictionary = {}
var _passive_group_ranks: Dictionary = {}
func passive_group_priority(group_id: int) -> int:
	_ensure_stat_index()
	return int(_passive_group_ranks.get(group_id, -1))

func passive_group_stats(group_id: int) -> Dictionary:
	_ensure_stat_index()
	return _passive_group_stats.get(group_id, {})

## Original WeaponType IDs a learned passive lets a shield be worn with
## (어스 실드: the bow).
func shield_with_two_handed(weapon_type_id: int) -> bool:
	_ensure_stat_index()
	return weapon_type_id in two_handed_shield_types

## 엘리멘탈 마스터 → 블러드 투 소울 (349 → 71368): the replacing spell's HP cost
## and MP recovery (basic_passives.replaced_cast), before card increments.
func _replace_cost_and_mana(result: Dictionary) -> void:
	var entry: Dictionary = source523.approx_rules().get("basic_passives",{}).get("replaced_cast",{}).get(str(result.get("id","")),{})
	if entry.is_empty() or int(learned.get(entry.skill,0)) <= 0 or not by_id.has(entry.skill) or not enabled(by_id[entry.skill]): return
	var values: Dictionary = source523.cost_and_mana(int(entry.spell_id))
	if values.is_empty(): return
	result.merge(values, true)

## Original WeaponType ID of the equipped weapon (native row first, then the
## existing local weapon-type mapping; -1 when unknown, 0 unarmed).
func source_weapon_type_id() -> int:
	var weapon: Variant=world.equipped_items.get("weapon",{})
	if not weapon is Dictionary or weapon.is_empty():return 0
	var native: Dictionary=preload("res://scripts/loot/patch523_ammo.gd").weapon_type(world._equipped_weapon_record())
	if not native.is_empty():return int(native.get("ID",-1))
	return preload("res://scripts/animation/source_weapon_banks.gd").local_type(world._current_weapon_type())

## {from_spell, to_spell, child} when an owned passive replaces this skill's cast.
func approx_transform_for(id: String) -> Dictionary:
	if not by_id.has(id): return {}
	var resolved: Dictionary = _resolved_reference(by_id[id])
	var transform: Dictionary = resolved.get("approx_transform", {})
	if transform.is_empty(): return {}
	return transform.merged({"record":id, "child":source523.follow_chain(int(transform.to_spell), source523.ACTIVE_CHAIN_DEPTH, spell_swaps())})

## Active TWILIGHT 근사 invoke options of learned passives at this level/weapon.
func approx_invoke_list() -> Array:
	_ensure_stat_index()
	return approx_invokes

## Read the selected passive from the same resolved stat index used by
## combat. Only the details popup needs a copy of this one skill's values.
func passive_detail_values(id: String) -> Dictionary:
	_ensure_stat_index()
	var active: Dictionary = _passive_detail_entries.get(id,{})
	if active.is_empty(): return {}
	var stats: Dictionary = active.stats.duplicate()
	if not active.conditions.is_empty():
		var weight_percent: float = float(world._inventory_total_weight())/maxf(1.0,float(world._carrying_capacity()))*100.0
		for key: String in active.conditions:
			var condition: Dictionary = active.conditions[key]
			if condition.has("weight_min_percent") and weight_percent<float(condition.weight_min_percent): stats.erase(key)
	var aura: int=int(active.aura)
	if aura>0:
		stats["meleeDamage"]=float(stats.get("meleeDamage",0))+aura
		stats["rangedDamage"]=float(stats.get("rangedDamage",0))+aura
		stats["referenceArmor"]=float(stats.get("referenceArmor",0))-aura
	var speed: float=maxf(float(stats.get("speed",1.0)),1.0+float(stats.get("moveSpeedPct",0))/100.0)
	return {"skill_stats":stats,"speed":speed if speed>=static_speed else 1.0}

func stat(key: String) -> float:
	_ensure_stat_index()
	var total: float=float(static_stat_totals.get(key,0.0))
	var weighted: Array=weighted_stat_entries.get(key,[])
	if not weighted.is_empty():
		var weight_percent: float=float(world._inventory_total_weight())/maxf(1.0,float(world._carrying_capacity()))*100.0
		for entry: Dictionary in weighted:
			if weight_percent>=float(entry.minimum):total+=float(entry.value)
	return total

func speed() -> float:
	_ensure_stat_index()
	return static_speed

## The skill's original learning inputs that do not change while the session's
## definitions, skill pack and class stay the same (the public bindings file
## read and compared, the SpellClass row fingerprint, the class row and the full
## SpellLearnLimit set), per skill id: {message} or {spell_id, native_class,
## limits}. A level up asked this for every held card, reading the bindings file
## each time.
var _learning_static_memo: Dictionary={}
var _learning_static_source: Array=[]
func _learning_static(record: Dictionary)->Dictionary:
	var source: Array=[LEARNING_SOURCE.cache_generation(),source523.bindings,source523.profiles,str(world.job_class),by_id]
	if _learning_static_source.size()!=5 or _learning_static_source[0]!=source[0] or not is_same(_learning_static_source[1],source[1]) or not is_same(_learning_static_source[2],source[2]) or _learning_static_source[3]!=source[3] or not is_same(_learning_static_source[4],source[4]):
		_learning_static_memo={}
		_learning_static_source=source
	var id: String=str(record.get("id",""))
	if not _learning_static_memo.has(id):_learning_static_memo[id]=_learning_static_uncached(record)
	return _learning_static_memo[id]

func _learning_static_uncached(record: Dictionary)->Dictionary:
	var id: String=str(record.get("id",""))
	# Existing canonical skill IDs only. An absent optional original profile
	# neither invents a native ID nor changes the host's other skill contracts.
	if not by_id.has(id) or not source523.has_profile(id):return {}
	var archive: Dictionary=LEARNING_SOURCE.identity()
	if archive.get("source_sha256")!=SOURCE523.SOURCE_SHA:
		return {"message":"원본 스킬 학습 입력이 없습니다. 기존 습득 상태는 보존됩니다."}
	var text: String=FileAccess.get_file_as_string(SOURCE523.BINDINGS_PATH)
	var public: Variant=JSON.parse_string(text)
	if not public is Dictionary or public.get("schema_version")!=1 or public.get("patch")!=523 or public.get("source_zip_sha256")!=SOURCE523.SOURCE_SHA or not public.get("skills") is Dictionary or not public.get("class_ids") is Dictionary or public!=source523.bindings:
		return {"message":"원본 스킬 학습의 공개 ID 연결 확인 필요"}
	var binding: Variant=public.get("skills",{}).get(id)
	var native_class: Variant=public.get("class_ids",{}).get(str(world.job_class))
	if not binding is Dictionary or not SOURCE523._source_integer(binding.get("spell_id")) or not binding.get("row_sha256") is String or not SOURCE523._source_integer(native_class):
		return {"message":"원본 스킬·현재 직업 ID 연결 확인 필요"}
	var profile: Dictionary=source523.profile_of(id)
	var spell_id: int=int(binding.spell_id)
	var raw: Dictionary=LEARNING_SOURCE.row("SpellClass",spell_id)
	if raw.is_empty() or raw!=profile.get("row") or SOURCE523._source_row_json(raw,str(binding.row_sha256)).is_empty() or str(profile.get("row_json","")).sha256_text()!=str(binding.row_sha256):
		return {"message":"원본 스킬 학습 행·지문 연결 확인 필요"}
	if raw.get("TestSpell")!=false or not LEARNING_SOURCE.declared_exclusion("SpellClass",raw).is_empty():
		return {"message":"원본 시험·제외 스킬은 새로 습득할 수 없습니다."}
	var class_row: Dictionary=LEARNING_SOURCE.row("Class",int(native_class))
	if class_row.is_empty() or class_row.get("ID")!=native_class or not LEARNING_SOURCE.declared_exclusion("Class",class_row).is_empty():
		return {"message":"원본 직업 학습 참조 확인 필요"}
	var limits: Array[Dictionary]=LEARNING_SOURCE.related("SpellLearnLimit","SpellClassID",spell_id)
	# Require the complete current original set, including its order/duplicates;
	# a stale compiled subset cannot become the new learning qualification.
	if limits.is_empty() or limits!=profile.get("learn_limits"):
		return {"message":"원본 전체 학습 조건 입력 연결 확인 필요"}
	return {"spell_id":spell_id,"native_class":native_class,"limits":limits}


func _source_learning_input(record: Dictionary)->Dictionary:
	var inputs: Dictionary=_learning_static(record)
	if inputs.is_empty() or inputs.has("message"):return inputs.duplicate()
	var spell_id: int=int(inputs.spell_id)
	var native_class: Variant=inputs.native_class
	var limits: Array[Dictionary]=inputs.limits
	var ordinary_levels: Array[int]=[]
	var matched: bool=false
	for limit: Dictionary in limits:
		if not SOURCE523._source_integer(limit.get("ClassID")):
			return {"message":"원본 학습 조건의 직업 ID 확인 필요"}
		if limit.ClassID!=native_class:continue
		if not limit.get("IsTutorialSpell") is bool:
			return {"message":"원본 일반·튜토리얼 학습 조건 확인 필요"}
		if limit.IsTutorialSpell:continue
		matched=true
		if not LEARNING_SOURCE.declared_exclusion("SpellLearnLimit",limit).is_empty():continue
		for field: String in ["SpellClassID","CharacterMinLevel","LimitBuffCardID","CharacterPolymorphGradeID"]:
			if not SOURCE523._source_integer(limit.get(field)) or int(limit[field])<0:
				return {"message":"원본 학습 조건 수치 확인 필요: "+field}
		if int(limit.SpellClassID)!=spell_id:return {"message":"원본 학습 조건의 스킬 ID 불일치"}
		# Same ordinary alternatives as source523_skill_books.learn_reason:
		# a nonzero card/polymorph requirement is never satisfied by inference.
		# TWILIGHT 근사: a card row counts while its card is owned (card_requirement523).
		if int(limit.CharacterPolymorphGradeID)==0 and preload("res://scripts/cards/card_requirement523.gd").satisfied(world,int(limit.LimitBuffCardID)):
			ordinary_levels.append(int(limit.CharacterMinLevel))
	if not matched:return {"message":"523 원본 직업의 일반 학습 대상이 아닙니다."}
	if ordinary_levels.is_empty():return {"message":"원본 학습의 선행 카드·변신 등급·제외 조건 확인 필요"}
	# The existing book guard accepts any ordinary alternative at its level.
	# This threshold selects that same OR boundary, without mixing conditional rows.
	return {"minimum_level":ordinary_levels.min()}


func source_learning_status(record: Dictionary, new_learning: bool=false)->Dictionary:
	var key: String=str(record.get("id",""))
	if source_quest_knowledge.has(key):
		var status: Dictionary=SOURCE_LEARNING.status(source_quest_knowledge,learned,key)
		if not status.is_empty():return status
	if new_learning:
		var native: Dictionary=_source_learning_input(record)
		if native.has("message"):return native
	return {}


func export_state() -> Dictionary:
	var state: Dictionary={"schema_version":1, "learned":learned.duplicate(true), "archived":archived.duplicate(true),"class_slots":class_slots.duplicate(true),"schools":schools.duplicate(true)}
	if not source_quest_knowledge.is_empty():state["source_quest_knowledge"]=source_quest_knowledge.duplicate(true)
	return state

func import_state(data: Dictionary) -> void:
	learned.clear()
	# Keep unknown future IDs without activating them; round trips are lossless.
	var state: Dictionary = data.get("original_skill_state", {})
	source_quest_knowledge=SOURCE_LEARNING.restore(state,data)
	learned = state.get("learned", {}).duplicate(true)
	GUNNER523.adopt(self)
	archived = state.get("archived", {}).duplicate(true)
	class_slots = state.get("class_slots", {}).duplicate(true)
	schools = state.get("schools", {"요정":"water"}).duplicate(true)
	seed_starters()
	if not data.has("original_skill_state"):
		# Previous versions had no book ownership. Their skills are not imported
		# (2026-12-09, new install, original 523 only: the old game_db skill list
		# is retired); the quick slots, buffs and cooldowns are archived as is.
		archived["pre_migration_quickslots"] = data.get("quickslots", []).duplicate(true)
		archived["pre_migration_buffs"] = data.get("active_skill_buffs", {}).duplicate(true)
		archived["pre_migration_cooldowns"] = data.get("skill_cooldowns", {}).duplicate(true)
		for entry: Dictionary in data.get("quickslots", []):
			if str(entry.get("kind", "")) != "skill": continue
			archived["unresolved_" + str(entry.get("id", ""))] = entry.duplicate(true)
		# Never translate a pre-2024 counter name into a different 2024 rarity.
		# Its old buff is preserved in the archive instead of executing stale stats.
		world.active_skill_buffs.clear()
	var buffs: Variant = world.get("active_skill_buffs")
	if buffs is Dictionary:
		for name: String in buffs.keys():
			var buff: Variant = buffs[name]
			var record := record_for(str(buff.get("skill_id", name)) if buff is Dictionary else name)
			if not record.has("reference_offline_hold523"): continue
			archived["offline_reference_buff523:" + name] = buff.duplicate(true) if buff is Dictionary else buff
			buffs.erase(name)
	migrate_slots()
	revision += 1

## Active skills that ran nothing until their original rows were bound: an
## earlier version took them off their quick slot when it loaded the save.
const REOPENED_SLOTS: Array[String] = ["lm_ec6fd92ac55c73e9"]

func migrate_slots() -> void:
	for index: int in range(world.quickslots.size()):
		var kept: Variant = archived.get("slot_%d" % index)
		if not kept is Dictionary or not world.quickslots[index].is_empty(): continue
		var record: Dictionary = record_for(str(kept.get("skill_id", kept.get("id", ""))))
		if not REOPENED_SLOTS.has(str(record.get("id", ""))) or not owned(record): continue
		world.quickslots[index] = kept.duplicate(true)
		archived.erase("slot_%d" % index)
	for index: int in range(world.quickslots.size()):
		var entry: Dictionary = world.quickslots[index]
		if str(entry.get("kind", "")) != "skill": continue
		var key: String = str(entry.get("skill_id", entry.get("id", "")))
		if _guardian_slot_kept(key):
			# Never automatic (world._quickslot_auto_allowed).
			if bool(entry.get("auto", false)): entry["auto"] = false
			continue
		var record := record_for(key)
		if record.is_empty() or not owned(record) or (str(record.activation) == "passive" and not (world.original_skills != null and world.original_skills.stackable.handles(record))):
			archived["slot_%d" % index] = entry.duplicate(true)
			world.quickslots[index] = {}
		else:
			# Existing HUD expects the name; the extra stable ID survives renames.
			entry["skill_id"] = str(record.id)
			entry["id"] = str(record.name)
			world.quickslots[index] = entry

## An opened 수호성 use skill ("guardian:<node>") is no catalog record: the
## growth runtime owns it (world._load_game restores it before import_state).
## Its slot stays as saved (but for AUTO, which it cannot have) while the node is open, or while there is no
## growth owner to ask; one that is not open is archived like any unowned skill.
func _guardian_slot_kept(key: String) -> bool:
	if not key.begins_with("guardian:"): return false
	var growth: Variant = world.get("growth")
	if not growth is Object or not (growth as Object).has_method("guardian_skill_record"): return true
	return not (growth.guardian_skill_record(key) as Dictionary).is_empty()
