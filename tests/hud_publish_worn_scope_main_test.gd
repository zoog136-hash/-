extends SceneTree
## A HUD publish sums about thirty stats over every worn item. One stat scope
## walks the worn slots once and an unchanged worn record is not copied for
## the HUD again. Actual Main with synthetic native equipment in every slot
## (half of it blessed): every value must equal the read outside a scope, and
## the published equipment must follow each edit without following later ones.
## No original pack bytes. --bench=1 prints desktop timings (not phone
## timings); --state=1 prints a digest of every published value.
const QA = preload("res://tests/qa_class_selection.gd")
const TRIM = preload("res://scripts/loot/save_provenance_trim.gd")
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const BASE_ID := 987660000
var checks: int = 0
var failures: Array[String] = []
var world: Node

func _initialize() -> void: run.call_deferred()

func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("HUD_PUBLISH_WORN_FAIL ", label)

func arg(name: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--" + name + "="): return value.split("=", true, 1)[1]
	return fallback

func native(slot: String, id: int) -> Dictionary:
	var row: Dictionary = {"name":"시험 장비 " + slot, "source":"lineagem_patch523", "source_snapshot":"patch523",
		"sourceId":"m523:item:%d" % id, "sourceUrl":"", "source_item_class_id":id, "source_m_native_item":true,
		"source_display_name":"시험 장비 " + slot, "source_bless_raw":1, "slot":slot, "type":slot, "grade":"영웅",
		"source_is_stackable":false, "source_test_item":false, "source_level_limit_min":0, "source_level_limit_max":0,
		"source_class_ids":[1,2,3,4,5,6,7,8], "source_equip_slot_ids":[3], "source_class_names":[], "source_unresolved_class_ids":[],
		"source_condition_pending":[], "stat_str":2, "stat_dex":1, "atk":5, "hit":3, "meleeHit":2, "rangedDmg":4, "pve_melee_damage":3, "scope_value":2.5, "weight_bonus":7}
	var original: Dictionary = {}
	for i: int in 40: original["Field%d" % i] = i
	row["source_original_item"] = original
	var bonuses: Array = []
	for i: int in 8: bonuses.append({"field":"b%d" % i, "value":i, "row":{"ID":i, "BonusTypeID":i, "Value":i}})
	row["source_mapped_bonuses"] = bonuses
	return row

func runtime_row() -> Dictionary:
	var options: Dictionary = {}
	var extras: Dictionary = {}
	var invokes: Dictionary = {}
	var option: Dictionary = {"ID":77, "InvokeOptionTypeID":3, "Param1":10, "BySpellAttack":false}
	for key: String in ["AttackTypeID","Param2","Param3","Param4","Param5","Param6","MaterialTypeID","MaterialAmount","IsAmmoAttack","WeaponGroupID","ShieldTypeID","SuccessedInvokeOptionID","TargetKind","SiegeTargetKind"]: option[key] = 0
	for bless: String in ["1", "2"]:
		options[bless] = {}; extras[bless] = {}; invokes[bless] = {}
		for level: int in 21:
			options[bless][str(level)] = {"damage":level + int(bless), "accuracy":level, "xp_pct":0.5 * level, "ain_saving_pct":0.25 * level}
			extras[bless][str(level)] = {"source_pvp_flat_reduction_ignore":level, "criticalFlat":level, "hp_recovery":level}
			invokes[bless][str(level)] = [{"row_id":1000 + level, "kind":"attack_fixed_damage", "probability":10000 * level, "option":option}]
	return {"options":options, "extra_options":extras, "invokes":invokes, "blessing":{"damage":2, "accuracy":3, "hp":50, "capacity":10, "defense":1, "mr":4}, "unconnected_effect_row_ids":[]}

func equip() -> void:
	var book: Object = world.patch523_equipment
	var items: Dictionary = {}
	var runtime: Dictionary = {}
	var at: int = 0
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		at += 1
		var id: int = BASE_ID + at
		var row: Dictionary = native(slot, id)
		items[str(id)] = {"catalog_record":row.duplicate(true)}
		runtime[str(id)] = runtime_row()
		world.catalog_item_by_source_id[row.sourceId] = row
		var uid: String = "worn-%d" % at
		var owned: Dictionary = row.duplicate(true)
		if at % 2 == 0:
			owned["bless_state"] = "blessed"
			owned["source_bless_raw"] = 2
		world.item_instances[uid] = {"name":row.name, "record":owned, "level":at % 10}
		var worn: Dictionary = owned.duplicate(true)
		worn.instance_id = uid
		world.equipped_items[slot] = worn
	book.data = {"items":items, "equipment_runtime":runtime, "enchantment":{"InvokeOption":[]}}
	book.digest = "hud-publish-worn-fixture"
	book._model_key = "hud-publish-worn-fixture-v1"
	book._offload_catalog_records(null, null)
	ck(book._records != null and book._runtime != null, "compiled records are read from storage")
	# In play every receipt is pinned by a publish and locked by a save.
	world._update_hud()
	TRIM.lock_records(world.item_instances)
	world._update_hud()

const SUMS: Array[String] = ["atk", "hit", "meleeHit", "rangedDmg", "pve_melee_damage", "scope_value", "weight_bonus", "absent_field"]
const ENCHANTS: Array[String] = ["damage", "accuracy", "xp_pct", "ain_saving_pct", "absent_field"]
const BLESSES: Array[String] = ["damage", "accuracy", "hp", "capacity", "defense", "mr", "absent_field"]
func values() -> Array:
	var rows: Array = []
	for key: String in SUMS: rows.append(world._equipment_inven_sum(key))
	for key: String in ENCHANTS:
		for slots: Array[String] in [world.EQUIPMENT_SLOT_ORDER, world.ACCESSORY_EQUIPMENT_SLOTS, ["weapon"] as Array[String]]: rows.append(world._enhancement_float_for_slots(slots, key))
	for key: String in BLESSES: rows.append(world._equipped_bless_bonus(key))
	for key: String in ["STR", "DEX", "INT"]: rows.append(world._equipment_attribute_bonus(key))
	for kind: String in ["melee", "ranged", "magic"]: rows.append_array([world._equipment_accuracy_bonus(kind), world._equipment_additional_damage(kind)])
	rows.append_array([world._effective_max_hp(), world._effective_max_mp(), world._effective_attack(), world._effective_defense(), world._carrying_capacity(),
		world._effective_ac(), world._effective_mr(), world._effective_move_speed_multiplier(), world._inventory_encumbrance_multiplier()])
	return rows

func same(label: String) -> void:
	world._invalidate_equipment_static()
	world.single_read_scope = false
	var outside: Array = values()
	world.single_read_scope = true
	var alone: Array = values()
	ck(alone == outside, label + ": single reads in a scope of their own read the same values: " + str(alone) + " / " + str(outside))
	world._stat_memo_begin()
	var first: Array = values()
	var second: Array = values()
	world._stat_memo_end()
	ck(first == outside and second == outside, label + ": a stat scope reads the same values: " + str(first) + " / " + str(outside))
	ck(world._stat_memo.is_empty(), label + ": nothing outlives the scope")

## The slot loops as they were written before.
func reference_sums() -> void:
	var enchant: float = 0.0
	var field: float = 0.0
	var bless: int = 0
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Dictionary = world.equipped_items.get(slot, {})
		if worn.is_empty(): continue
		enchant += float(world._equipment_enchantment_for_stats(slot, worn).get("damage", 0))
		field += float(world._equipment_record_for_stats(slot, worn).get("scope_value", 0.0))
		var physical: Dictionary = world.item_instances[worn.instance_id]
		if world.EQUIPMENT_BLESSING.is_blessed(physical, physical.record):
			bless += int(world.EQUIPMENT_BLESSING.bonus_for("", "", world.PATCH523_ENHANCE.prepare(world.patch523_equipment, physical.record, 2)).get("mr", 0))
	ck(enchant > 0.0 and world._enhancement_float_for_slots(world.EQUIPMENT_SLOT_ORDER, "damage") == enchant, "enchant sum over the slots")
	ck(world._equipment_inven_sum("scope_value") == field, "field sum over the slots")
	ck(bless > 0 and world._equipped_bless_bonus("mr") == bless, "blessing sum over the slots")

func published(label: String, buff: bool = false) -> Dictionary:
	if buff: world._publish_timed_buff_hud()
	else: world._update_hud()
	var shown: Dictionary = world.hud.character_state.equipped_items
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var expected: Dictionary = (world.equipped_items.get(slot, {}) as Dictionary).duplicate(true)
		if not expected.is_empty(): expected["enhance_level"] = world._item_instance_level(str(expected.instance_id), str(expected.name))
		ck(var_to_bytes(shown[slot]) == var_to_bytes(expected), label + ": published " + slot)
	return shown

## Vitals, experience, gold and buffs belong to no kept value: the publish that
## follows a change shows it at once, and the one after its end drops it.
func live_values() -> void:
	var shown := func(key: String) -> Variant: return world.hud.character_state.get(key)
	world.hp = 11; world.mp = 7; world.experience = 21; world.gold = 1234
	world._update_hud()
	ck(shown.call("hp") == 11 and shown.call("mp") == 7 and shown.call("gold") == 1234, "HP, MP and gold of this publish")
	ck(world.hud.v20_hp_text.text.begins_with("11 /") and world.hud.v20_mp_text.text.begins_with("7 /"), "the HP and MP texts follow")
	world.hp = 12; world.mp = 8; world.experience = 22
	world._update_hud()
	ck(shown.call("hp") == 12 and shown.call("mp") == 8 and world.hud.v20_hp_text.text.begins_with("12 /"), "the next change follows as well")
	var exp_text: String = world.hud.exp_readout.text if world.hud.exp_readout != null else ""
	world.experience = maxi(23, int(world.exp_need * 0.5))
	world._update_hud()
	ck(world.hud.exp_readout == null or world.hud.exp_readout.text != exp_text, "experience text follows")
	var before: Dictionary = {}
	for key: String in ["max_hp", "melee_damage", "melee_accuracy"]: before[key] = shown.call(key)
	world.active_item_buffs["시험 버프"] = {"remaining":60.0, "max_hp":100, "melee_damage":9, "melee_accuracy":6}
	var buffed: Dictionary = {"max_hp":world._effective_max_hp(), "melee_damage":world._melee_damage_stat(), "melee_accuracy":world._melee_accuracy_stat()}
	world._update_hud()
	for key: String in buffed: ck(shown.call(key) == buffed[key], "buffed %s is shown at once: %s / %s" % [key, shown.call(key), buffed[key]])
	ck(buffed != before, "the fixture buff changes a shown stat: " + str(before))
	world.active_item_buffs.erase("시험 버프")
	world._publish_timed_buff_hud()
	for key: String in before: ck(shown.call(key) == before[key], "an ended buff leaves " + key)
	var level: int = world.level
	world.level = level + 5
	world._update_hud()
	ck(shown.call("level") == level + 5 and shown.call("max_hp") == world._effective_max_hp(), "a level change is shown at once")
	world.level = level
	world._update_hud()

## Every worn item's prepared record, enchant values and blessing against a
## preparation that keeps nothing.
func same_as_unkept(label: String) -> void:
	var read := func() -> PackedByteArray:
		var rows: Array = []
		for slot: String in world.EQUIPMENT_SLOT_ORDER:
			var worn: Dictionary = world.equipped_items[slot]
			if worn.is_empty(): continue
			rows.append([slot, world._physical_enhancement_record(worn), world._equipment_enchantment_for_stats(slot, worn)])
		for key: String in BLESSES: rows.append(world._equipped_bless_bonus(key))
		return var_to_bytes(rows)
	var kept: PackedByteArray = read.call()
	var again: PackedByteArray = read.call()
	var plain: Array = []
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Dictionary = world.equipped_items[slot]
		if worn.is_empty(): continue
		var kind: String = "weapon" if slot == "weapon" else ("armor" if world.ARMOR_EQUIPMENT_SLOTS.has(slot) else "accessory")
		var prepared: Dictionary = world._prepare_physical_enhancement_uncached(worn)
		plain.append([slot, prepared, world.ENCHANT.stats(kind, world._equipment_enhancement_level(slot), prepared)])
	world._locked_enhancement_rows.clear()
	for key: String in BLESSES:
		var sum: int = 0
		for slot: String in world.EQUIPMENT_SLOT_ORDER:
			var worn: Dictionary = world.equipped_items[slot]
			var physical: Dictionary = world.item_instances.get(worn.get("instance_id", ""), {})
			if physical.is_empty() or not world.EQUIPMENT_BLESSING.is_blessed(physical, physical.record): continue
			sum += int(world.EQUIPMENT_BLESSING.bonus_for("", "", world.PATCH523_ENHANCE.prepare(world.patch523_equipment, physical.record, 2)).get(key, 0))
		plain.append(sum)
	ck(kept == var_to_bytes(plain) and again == kept, label + ": kept tables equal a fresh preparation")

func locked_rows() -> void:
	var book: Object = world.patch523_equipment
	var uid: String = world.equipped_items.weapon.instance_id
	var owned: Dictionary = world.item_instances[uid]
	ck(owned.record.is_read_only(), "fixture receipts are locked as after a save")
	world._physical_enhancement_record(world.equipped_items.weapon)
	var row: Dictionary = world._locked_enhancement_rows[uid]
	ck(is_same(row, world._locked_enhancement_row(world.equipped_items.weapon)), "an unchanged locked item keeps its row")
	same_as_unkept("unchanged")
	owned.level = 6
	same_as_unkept("rank")
	owned["bless_state"] = "blessed"
	same_as_unkept("blessing beside the record")
	owned.erase("bless_state")
	var locked: Dictionary = owned.record
	var open: Dictionary = locked.duplicate(true)
	owned.record = open
	same_as_unkept("an unlocked record")
	ck(world._locked_enhancement_row(world.equipped_items.weapon).is_empty(), "a record that can still change is never kept")
	open.enhancement_options["6"]["damage"] = 500
	same_as_unkept("edited while unlocked")
	ck(world._enhancement_weapon_stat("damage") == 500, "the edit is read at once")
	owned.record = open.duplicate(true)
	TRIM.lock_records(world.item_instances)
	same_as_unkept("locked again as another record")
	var plain: Dictionary = locked.duplicate(true)
	for key: String in ["patch523_effect_basis", "enhancement_options", "enhancement_extra_options"]: plain.erase(key)
	owned.record = plain
	TRIM.lock_records(world.item_instances)
	same_as_unkept("locked without tables")
	ck(world._locked_enhancement_row(world.equipped_items.weapon).is_empty(), "a receipt without its tables is prepared as before")
	owned.record = locked
	owned.level = 1
	same_as_unkept("the first record again")
	var digest: String = book.digest
	book.digest = "another-rules-model"
	same_as_unkept("another rules model")
	book.digest = digest
	DEFINITIONS._cache_generation += 1
	same_as_unkept("definitions opened again")
	for i: int in 80:
		world.item_instances["bag-%d" % i] = {"name":owned.name, "record":locked, "level":i % 20}
		world._physical_enhancement_record({"instance_id":"bag-%d" % i})
	ck(world._locked_enhancement_rows.size() <= world.LOCKED_ENHANCEMENT_LIMIT, "kept rows are bounded")
	for i: int in 80: world.item_instances.erase("bag-%d" % i)

## The publish of one buff start or end keeps the checked worn rows, so an
## unchanged slot is compared once in it. Every edit still shows at once.
func buff_publish() -> void:
	var weapon: Dictionary = world.equipped_items.weapon
	var original: Dictionary = weapon.duplicate(true)
	published("before a buff")
	var first: Dictionary = published("buff", true)
	var second: Dictionary = published("another buff", true)
	ck(is_same(first.weapon, second.weapon) and is_same(first.body, second.body), "a buff copies no worn item")
	for turn: int in 2:
		weapon["atk"] = 60 + turn
		weapon.source_mapped_bonuses[1].value = 80 + turn
		ck(int(published("field under a buff", true).weapon.atk) == 60 + turn, "an edited item shows with the buff")
		published("unchanged under a buff", true)
	weapon["atk"] = original.atk
	weapon.source_mapped_bonuses[1].value = original.source_mapped_bonuses[1].value
	published("edited back under a buff", true)
	world.item_instances[weapon.instance_id].level += 1
	published("rank under a buff", true)
	world.item_instances[weapon.instance_id].level -= 1
	var worn: Dictionary = world.equipped_items.body
	world.equipped_items.body = {}
	published("unequipped under a buff", true)
	world.equipped_items.body = worn.duplicate(true)
	published("worn again under a buff", true)
	world.equipped_items.body = worn
	published("the first object under a buff", true)
	ck(second.weapon.atk == original.atk, "earlier states keep their values")

## The fastest owned, always active passive decides; the checks may be asked in
## any order. The reference is the former loop.
func passive_speed() -> void:
	var reference := func() -> float:
		var fastest: float = world.original_skills.catalog.speed()
		for skill: Dictionary in world._current_job_skill_rows():
			if not world._is_passive_skill(skill) or not world._skill_owned_for_current_job(skill) or world.SKILL_RULES.passive_trigger(skill) != "always": continue
			fastest = maxf(fastest, float(skill.get("speed", 1.0)))
		return fastest
	var skills: Variant = world.skills_db
	var seen: Dictionary = {}
	for rows: Array in [[], [["공용","passive",1.3]], [["공용","passive",1.3],["공용","passive",1.7],["공용","passive",1.5]], [["공용","active",1.9],["공용","passive",1.2]],
			[["다른직업","passive",1.9]], [["공용","passive",0.4]], [["공용","on_hit",1.8],["공용","passive",1.1]]]:
		var added: Array = []
		for row: Array in rows:
			var skill: Dictionary = {"name":"시험 %s %s" % [row[1], row[2]], "class":row[0], "speed":row[2], "activation":"active" if row[1] == "active" else "passive"}
			if row[1] == "on_hit": skill["trigger"] = "on_hit"
			added.append(skill)
		world.skills_db = skills.duplicate() + added
		var expected: float = reference.call()
		seen[expected] = true
		ck(world._passive_skill_speed_multiplier_uncached() == expected, "passive speed of %s is %s" % [rows, expected])
	world.skills_db = skills
	ck(seen.size() >= 3, "the cases reach different speeds: %s" % [seen.keys()])

func behavior() -> void:
	locked_rows()
	passive_speed()
	buff_publish()
	live_values()
	same("worn set")
	reference_sums()
	var weapon: Dictionary = world.equipped_items.weapon
	var first: Dictionary = published("first")
	var kept: Dictionary = published("unchanged")
	ck(is_same(first.weapon, kept.weapon), "an unchanged record is not copied again")
	# Rank, field, nested field, replacement, unequip: each shows at once and
	# never in the state published before it.
	world.item_instances[weapon.instance_id].level = 9
	same("rank")
	var ranked: Dictionary = published("rank")
	ck(int(ranked.weapon.enhance_level) == 9 and int(first.weapon.enhance_level) == 1, "a rank change is a new copy")
	weapon["atk"] = 40
	same("field")
	published("field")
	weapon.source_mapped_bonuses[0].value = 77
	var nested: Dictionary = published("nested field")
	ck(nested.weapon.source_mapped_bonuses[0].value == 77 and ranked.weapon.source_mapped_bonuses[0].value == 0 and ranked.weapon.atk == 5, "earlier states keep their values")
	weapon.source_mapped_bonuses[0].value = 78
	ck(nested.weapon.source_mapped_bonuses[0].value == 77, "a later edit does not reach the published copy")
	world.equipped_items.weapon = {}
	same("unequipped")
	ck(published("unequipped").weapon.is_empty() and not world._published_worn.has("weapon"), "an empty slot releases its copy")
	world.equipped_items.weapon = weapon
	same("worn again")
	published("worn again")
	var other: Dictionary = weapon.duplicate(true)
	other.instance_id = "worn-3"
	world.equipped_items.weapon = other
	same("another item of the same name")
	published("another item")

func stat(times: Array) -> Dictionary:
	times.sort()
	var total: float = 0.0
	for value: float in times: total += value
	var n: int = times.size()
	return {"n":n, "mean":snappedf(total / n, 0.001), "p95":snappedf(times[int(n * 0.95)], 0.001), "p99":snappedf(times[int(n * 0.99)], 0.001), "max":snappedf(times[-1], 0.001)}

func timed(count: int, work: Callable) -> Dictionary:
	var times: Array = []
	for i: int in count:
		var started: int = Time.get_ticks_usec()
		work.call()
		times.append((Time.get_ticks_usec() - started) / 1000.0)
	return stat(times)

## The phone has the definition archive open and resolves it once per frame;
## without it every identity read looks for eight files.
func installed_definitions() -> void:
	DirAccess.make_dir_recursive_absolute(DEFINITIONS.INSTALLED.get_base_dir())
	# With a pack this path is a link to the pack's own table archive: writing
	# through it would replace the original for every later check.
	if FileAccess.file_exists(DEFINITIONS.INSTALLED): DirAccess.remove_absolute(DEFINITIONS.INSTALLED)
	# A real, opened archive without any table: an unopened reader logs an
	# engine error for every lookup.
	var packer := ZIPPacker.new()
	ck(packer.open(DEFINITIONS.INSTALLED) == OK and packer.start_file("synthetic.txt") == OK, "synthetic archive written")
	packer.write_file("synthetic".to_utf8_buffer())
	packer.close_file()
	packer.close()
	DEFINITIONS._archive = ZIPReader.new()
	ck(DEFINITIONS._archive.open(DEFINITIONS.INSTALLED) == OK, "synthetic archive opened")
	DEFINITIONS._archive_path = DEFINITIONS.INSTALLED
	DEFINITIONS._verified_sha = "bench"
	DEFINITIONS._verified_bytes = 1

func bench() -> void:
	installed_definitions()
	for i: int in 10: world._update_hud()
	var publish: Dictionary = timed(300, func() -> void: world._update_hud())
	for i: int in 5: world._process_slow(1.0)
	var tick: Dictionary = timed(200, func() -> void: world._process_slow(1.0))
	world.set_process(true)
	for i: int in 120: await process_frame
	# A publish every 30 frames, the pace of the pending stat refresh (0.5 s).
	var frames: Array = []
	for i: int in 3000:
		var started: int = Time.get_ticks_usec()
		if i % 30 == 15: world._update_hud()
		await process_frame
		frames.append((Time.get_ticks_usec() - started) / 1000.0)
	print("HUD_PUBLISH_WORN_BENCH ", JSON.stringify({"slow_tick":tick, "publish":publish, "frame":stat(frames)}))

func state_digest() -> void:
	var state: Dictionary = world.hud.character_state.duplicate()
	var keys: Array = state.keys()
	keys.sort()
	for key: Variant in keys: print("HUD_PUBLISH_STATE ", key, " ", str(state[key]).sha256_text().left(16), " ", str(state[key]).left(40).replace("\n", " "))

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -1e9
	ck(QA.enter_game(world), "actual Main started")
	for i: int in 4: await process_frame
	equip()
	if arg("state", "0") == "1": state_digest()
	elif arg("bench", "0") == "1": await bench()
	else: behavior()
	world.queue_free()
	await process_frame
	print("HUD_PUBLISH_WORN_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
