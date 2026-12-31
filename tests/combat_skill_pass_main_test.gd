extends SceneTree
## A hit or a kill walks the learned skills several times (damage scales before
## and after the reduction, procs, charges). Each walk now checks the shared
## inputs once and filters by event before the full enabled() check. The same
## seed must give the same procs, stacks, damage scale and random sequence as
## the per-record walk written out below, and a worn item's base final blow is
## read once per worn record. Actual Main, synthetic skills, no pack bytes.
const QA = preload("res://tests/qa_class_selection.gd")
const FINAL = preload("res://scripts/crafting/patch523_final_blow.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const ENHANCE = preload("res://scripts/crafting/patch523_enhancement.gd")
var checks: int = 0
var failures: Array[String] = []
var world: Node
var service: RefCounted
var catalog: RefCounted

class FakeBook extends RefCounted:
	var digest: String = "a"
	var item_reads: int = 0
	var value: float = 50000.0
	func identity(physical: Dictionary) -> String: return str(physical.record.get("sourceId", ""))
	func catalog_identity_matches(_record: Dictionary, _id: String) -> bool: return true
	func item_entry(_id: String) -> Dictionary:
		item_reads += 1
		return {"item_class":{"TestItem":false}, "item_bonuses":[{"IsPossession":false, "BonusID":1}], "enchant_effects":[]}
	func bonus_row(_id: String) -> Dictionary: return {"BonusTypeID":7, "BonusApplicationTypeID":0, "BonusApplicationTargetID":0, "Value":value}
	func bonus_type(_id: String) -> Dictionary: return {"Name":"FinalBlowProbability", "UnitID":3}
	func bless_code(physical: Dictionary) -> int: return int(physical.get("bless", 1))

class FakeWorld extends Node:
	const PATCH523_ENHANCE = ENHANCE
	const CURRENT523_DEFINITION_ROWS = ROWS
	var patch523_equipment: RefCounted = FakeBook.new()
	var item_instances: Dictionary = {}
	var equipment_record_rebuilds: int = 1
	var worn: Array[Dictionary] = []
	func _equipment_inven_sum(_key: String) -> float: return 0.0
	func _all_equipped_records() -> Array[Dictionary]: return worn

func _initialize() -> void: call_deferred("run")

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("COMBAT_SKILL_PASS_FAIL: " + label)

func add(id: String, fields: Dictionary, learn: bool = true) -> void:
	var record: Dictionary = {"id":id, "name":id, "class":world.job_class, "classes":[world.job_class], "activation":"passive",
		"grade":"일반", "mp":0, "hp":0, "cooldown":0, "duration":5, "level":1}
	record.merge(fields, true)
	catalog.records.append(record)
	catalog.by_id[id] = record
	if learn: catalog.learned[id] = 1

## The walk as it was: every check and the projection again for every record.
func amplify_before(attack: Dictionary, after: bool) -> float:
	var multiplier: float = 1.0
	var after_ids: Dictionary = service.after_reduction_skill_ids()
	for record: Dictionary in catalog.possible_owned_records():
		if not catalog.enabled(record): continue
		var skill: Dictionary = catalog._resolved_reference(record)
		if skill.mode != "amplify" or after_ids.has(str(skill.get("id", record.get("id", "")))) != after: continue
		var chance: float = float(skill.get("proc_chance", 0)) + catalog.RELIC_LEVELS.EFFECTS.INVOKE.delta_for(skill, attack)
		if world.rng.randf() < clampf(chance, 0, 1): multiplier = maxf(multiplier, float(skill.get("multiplier", 1)))
	for invoke: Dictionary in catalog.approx_invoke_list():
		if str(invoke.get("kind", "")) != "amplify" or service.invoke_after_reduction(invoke) != after or not service.approx_invoke_matches(invoke, attack): continue
		if world.rng.randf() < clampf(float(invoke.get("chance", 0)), 0, 1): multiplier = maxf(multiplier, float(invoke.get("multiplier", 1)))
	return multiplier

func fired_before(event: String, attack: Dictionary) -> Array:
	var fired: Array = []
	for base: Dictionary in catalog.combat_proc_records():
		if not catalog.enabled(base): continue
		var skill: Dictionary = catalog.resolve(base)
		var expected: String = str(skill.get("trigger", "on_damaged" if skill.mode == "stack_defense" else "on_hit"))
		var delta: float = catalog.RELIC_LEVELS.EFFECTS.INVOKE.delta_for(skill, attack)
		if event == "on_miss":
			if expected != "on_hit" or delta <= 0: continue
		elif expected != event: continue
		if float(world.skill_cooldowns.get(str(skill.id), 0)) > 0: continue
		if world.rng.randf() >= clampf(float(skill.get("proc_chance", 1)) + delta, 0, 1): continue
		fired.append(str(skill.id))
	return fired

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	check(QA.enter_game(world, "기사"), "actual Main class selection")
	service = world.original_skills
	catalog = service.catalog
	var other: String = "활" if world._current_weapon_type() != "활" else "지팡이"
	add("pass_scale_a", {"mode":"amplify", "proc_chance":0.4, "multiplier":2.0})
	add("pass_scale_b", {"mode":"amplify", "proc_chance":0.3, "multiplier":3.0})
	add("pass_scale_weapon", {"mode":"amplify", "proc_chance":1.0, "multiplier":9.0, "weapons":[other]})
	add("pass_scale_unlearned", {"mode":"amplify", "proc_chance":1.0, "multiplier":9.0}, false)
	add("pass_scale_blocked", {"mode":"amplify", "proc_chance":1.0, "multiplier":9.0, "runtime_blocked":true})
	add("pass_hit", {"mode":"stack_attack", "proc_chance":0.6, "atk_per_stack":2, "max_stacks":4})
	add("pass_kill", {"mode":"stack_attack", "trigger":"on_kill", "proc_chance":0.5, "atk_per_stack":3})
	add("pass_kill_late", {"mode":"stack_attack", "trigger":"on_kill", "proc_chance":0.5, "atk_per_stack":1, "proc_cooldown":5})
	add("pass_kill_weapon", {"mode":"stack_attack", "trigger":"on_kill", "proc_chance":1.0, "weapons":[other]})
	add("pass_damaged", {"mode":"stack_defense", "proc_chance":0.5})
	catalog.revision += 1
	var attack: Dictionary = service.attack_context("melee", false, true)
	var scales: Dictionary = {}
	for seed_value: int in 120:
		for after: bool in [false, true]:
			world.rng.seed = seed_value
			var wanted: float = amplify_before(attack, after)
			var wanted_state: int = world.rng.state
			world.rng.seed = seed_value
			var got: float = service._amplify_multiplier(attack, after)
			if got != wanted or world.rng.state != wanted_state: check(false, "same scale and random sequence, seed %d" % seed_value)
			if not after: scales[got] = true
	check(scales.keys().size() == 3 and not scales.has(9.0), "every learned scale can fire and no unusable one does: %s" % str(scales.keys()))
	var seen: Dictionary = {}
	for event: String in ["on_hit", "on_kill", "on_damaged", "on_miss"]:
		for seed_value: int in 60:
			var cooling: Dictionary = {"pass_kill":3.0} if seed_value % 4 == 0 else {}
			world.active_skill_buffs = {}
			world.skill_cooldowns = cooling.duplicate()
			world.rng.seed = seed_value
			var wanted: Array = fired_before(event, attack)
			world.rng.seed = seed_value
			service.trigger(event, null, {}, attack)
			var got: Array = []
			for id: String in world.skill_cooldowns:
				if not cooling.has(id): got.append(id)
			for id: String in got: seen[id] = true
			if got != wanted: check(false, "same procs in the same order, %s seed %d: %s, expected %s" % [event, seed_value, got, wanted])
	check(seen.has("pass_hit") and seen.has("pass_kill") and seen.has("pass_kill_late") and seen.has("pass_damaged") and not seen.has("pass_kill_weapon"),
		"each event ran its own procs only: %s" % str(seen.keys()))
	service.begin_pass()
	var same: bool = true
	for record: Dictionary in catalog.records:
		if service.owned_in_pass(record) != catalog.owned(record): same = false
	check(same, "a pass answers ownership as the full check for every record")
	# A change between two walks is seen by the next one.
	catalog.learned.erase("pass_scale_a"); catalog.learned.erase("pass_scale_b")
	world.rng.seed = 1
	check(range(40).all(func(_i: int) -> bool: return service._amplify_multiplier(attack, false) == 1.0), "a forgotten skill stops at the next walk")
	catalog.by_id["pass_scale_weapon"]["weapons"] = [world._current_weapon_type()]
	check(service._amplify_multiplier(attack, false) == 9.0, "a weapon that fits starts at the next walk")
	_roles(attack)
	_property()
	_prepared(attack)
	_final_blow()
	print("COMBAT_SKILL_PASS_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	world.queue_free()
	await process_frame
	quit(1 if not failures.is_empty() else 0)

## A walk remembers which records can never amplify or answer its event; what
## it remembers belongs to one projection.
func _roles(attack: Dictionary) -> void:
	var record: Dictionary = catalog.by_id["pass_kill"]
	service._amplify_multiplier(attack, false)
	service.begin_pass()
	check(service._hit_role(record, "amplify") and service._hit_role(record, "on_hit") and service._hit_role(record, "on_miss") and not service._hit_role(record, "on_kill"), "a kill proc is passed over by every other walk")
	check(not service._hit_role(catalog.by_id["pass_scale_weapon"], "amplify"), "an amplify skill is not")
	record.mode = "amplify"
	record.proc_chance = 1.0
	record.multiplier = 11.0
	catalog.revision += 1
	service.begin_pass()
	check(not service._hit_role(record, "amplify") and service._amplify_multiplier(attack, false) == 11.0, "a record that becomes an amplify skill counts at the next walk")
	record.mode = "stack_attack"
	record.proc_chance = 0.5
	record.erase("multiplier")
	catalog.revision += 1
	check(service._amplify_multiplier(attack, false) == 9.0, "and stops at the next walk")

## The awakening proc reads two world fields by name on every hit.
func _property() -> void:
	const VFX = preload("res://scripts/cards/skill_awakening_source_vfx.gd")
	for object: Object in [world, world.player, FakeBook.new()]:
		for key: String in ["hp", "player", "value", "no_such_field", "position"]:
			var listed: Variant = "fallback"
			for entry: Dictionary in object.get_property_list():
				if str(entry.name) == key: listed = object.get(key)
			check(typeof(VFX.property(object, key, "fallback")) == typeof(listed) and VFX.property(object, key, "fallback") == listed, "%s of %s" % [key, object])
	check(VFX.property(null, "hp", 3) == 3, "no object, the fallback")

## After a change the next hit's skill projections and final blow rows are
## prepared one per step: the hit then computes none itself, answers the same,
## and preparing uses no random number.
func _prepared(attack: Dictionary) -> void:
	for id: String in ["pass_scale_a", "pass_scale_b"]: catalog.learned[id] = 1
	world.level += 1
	catalog._refresh_resolved_cache()
	check(catalog.resolved_cache.is_empty(), "a level-up drops the projections")
	world._all_equipped_records()
	world.rng.seed = 77
	var state: int = world.rng.state
	var steps: int = 0
	while service._prepare_one() and steps < 2000:
		steps += 1
	check(steps > 0 and steps < 2000 and world.rng.state == state, "preparing ends and rolls nothing (%d steps)" % steps)
	check(not service._prepare_one(), "nothing is left to prepare")
	var kept: Dictionary = catalog.resolved_cache.duplicate()
	var rows: Array = world.get_meta("final_blow_rows", {}).get("rows", []).duplicate()
	var got: Array = []
	for seed_value: int in 40:
		world.rng.seed = seed_value
		got.append([service._amplify_multiplier(attack, false), world.rng.state])
	FINAL.totals(world)
	check(catalog.resolved_cache.keys() == kept.keys() and kept.keys().all(func(id: String) -> bool: return is_same(kept[id], catalog.resolved_cache[id])), "the hit projects nothing again")
	var now: Array = world.get_meta("final_blow_rows").rows
	check(now.size() == rows.size() and range(rows.size()).all(func(index: int) -> bool: return is_same(rows[index], now[index])), "the hit reads no worn row again")
	catalog.resolved_signature = ""
	world.remove_meta("final_blow_rows")
	var again: Array = []
	for seed_value: int in 40:
		world.rng.seed = seed_value
		again.append([amplify_before(attack, false), world.rng.state])
	check(got == again, "prepared or not, the same scales and random sequence")
	# A change while preparing starts over with the new state. (A new level alone
	# leaves nothing to prepare: skill_level_keep_main_test.)
	world.level += 1
	catalog.revision += 1
	catalog._refresh_resolved_cache()
	check(catalog.resolved_cache.is_empty() and service._prepare_one() and service._prepare_at < service._prepare_records.size(), "preparing is under way")
	catalog.learned.erase("pass_scale_a"); catalog.learned.erase("pass_scale_b")
	while service._prepare_one(): pass
	while service._prepare_one(): pass
	check(not catalog.resolved_cache.has("pass_scale_a") and service._amplify_multiplier(attack, false) == 9.0, "a skill forgotten while preparing is not kept")

func _final_blow() -> void:
	var host := FakeWorld.new()
	var book: FakeBook = host.patch523_equipment
	for index: int in 3:
		host.item_instances[str(index)] = {"bless":1}
		host.worn.append({"instance_id":str(index), "source_m_native_item":true, "sourceId":"m523:item:%d" % index})
	host.worn.append({"name":"합계 행"})
	check(is_equal_approx(FINAL.totals(host).chance_pct, 15.0) and book.item_reads == 3, "three worn items, three reads")
	for _again: int in 5: check(is_equal_approx(FINAL.totals(host).chance_pct, 15.0), "the same total")
	check(book.item_reads == 3, "unchanged gear is not read again")
	host.item_instances["1"].bless = 2
	FINAL.totals(host)
	check(book.item_reads == 4, "a new blessing reads that item only")
	host.item_instances["1"].bless = 3
	check(is_equal_approx(FINAL.totals(host).chance_pct, 10.0), "a blessing without rows gives nothing")
	host.item_instances["1"].bless = 1
	host.worn[0] = host.worn[0].duplicate()
	var before: int = book.item_reads
	check(is_equal_approx(FINAL.totals(host).chance_pct, 15.0) and book.item_reads == before + 2, "another record is read")
	book.value = 20000.0
	host.equipment_record_rebuilds += 1
	check(is_equal_approx(FINAL.totals(host).chance_pct, 6.0), "a rebuilt worn list is read again")
	host.worn.pop_front()
	check(is_equal_approx(FINAL.totals(host).chance_pct, 4.0), "a removed item no longer counts")
	book.value = 10000.0
	book.digest = "b"
	check(is_equal_approx(FINAL.totals(host).chance_pct, 2.0), "other original tables are read again")
	host.free()
