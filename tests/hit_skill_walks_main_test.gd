extends "res://tests/player_hit_worn_hold_main_test.gd"
## Inside one hit a skill that cannot run now, a skill without charges and a
## worn item without an invoke of the asked kind are found once and passed
## over by the next walk. After every change each answer must be the one the
## owners give anew. Actual Main, synthetic gear, no original pack bytes.

func runnable() -> Array:
	var skills: RefCounted = world.original_skills
	var result: Array = []
	skills.begin_pass()
	for record: Dictionary in skills.catalog.possible_owned_records():
		if skills.may_run_in_pass(record): result.append(str(record.id))
	return result

func anew() -> Array:
	var catalog: RefCounted = world.original_skills.catalog
	var result: Array = []
	catalog._refresh_resolved_cache()
	for record: Dictionary in catalog.possible_owned_records():
		if catalog.owned(record) and (catalog.resolved_cache.has(str(record.id)) or catalog.enabled(record)): result.append(str(record.id))
	return result

func invokes() -> Array:
	return KINDS.map(func(kind: String) -> Array: return world.PATCH523_EQUIPMENT_COMBAT.active(world, kind))

func invokes_anew() -> Array:
	var held: Dictionary = world._worn_held.duplicate()
	for key: Variant in held:
		if str(key).begins_with(world.PATCH523_EQUIPMENT_COMBAT.HELD_WITHOUT): world._worn_held.erase(key)
	# Nor from the lists kept with the worn sums.
	world.worn_sums_enabled = false
	var result: Array = invokes()
	world.worn_sums_enabled = true
	return result

## The records trigger() rolls and the passive counters, as every hit used to
## pick them out of the whole list.
func procs_kept() -> Array:
	world.original_skills._index_proc_records()
	return [world.original_skills._trigger_records.map(func(row: Dictionary) -> String: return str(row.id)), world.original_skills._counter_records.map(func(row: Dictionary) -> String: return str(row.id))]

func procs_anew() -> Array:
	var rolled: Array = []
	var counters: Array = []
	for base: Dictionary in world.original_skills.catalog.combat_proc_records():
		if not world.original_skills.ORIGINAL_PROCS.replaces(str(base.id)): rolled.append(str(base.id))
		if bool(base.get("reference_passive_counter", false)): counters.append(str(base.id))
	return [rolled, counters]

func behavior() -> void:
	install_definitions()
	base_items = world.item_instances.duplicate(true)
	base_worn = world.equipped_items.duplicate(true)
	target = spawn("시험 보스", world.player.global_position + Vector2(40, 0))
	var catalog: RefCounted = world.original_skills.catalog
	# Learn what this class can: some need another weapon, level or school.
	var learned: int = 0
	for record: Dictionary in catalog.records:
		if learned >= 60: break
		if str(record.get("id", "")).is_empty() or not catalog.permitted(record): continue
		catalog.learned[str(record.id)] = 1
		learned += 1
	catalog.revision += 1
	ck(learned > 0, "skills are learned: %d" % learned)
	var weapon: Dictionary = base_worn.weapon
	var changes: Dictionary = {
		"nothing":func() -> void: pass,
		"another level":func() -> void: world.level = 1 if world.level > 1 else 90,
		"a skill forgotten":func() -> void: catalog.learned.erase(catalog.learned.keys()[0]),
		"another school":func() -> void: catalog.schools["요정"] = "fire" if str(catalog.schools.get("요정", "water")) != "fire" else "wind",
		"no weapon":func() -> void:
			world.equipped_items.weapon = {}
			world._invalidate_equipment_static(),
		"the weapon again":func() -> void:
			world.equipped_items.weapon = weapon.duplicate(true)
			world._invalidate_equipment_static(),
		"every item enhanced, unannounced":func() -> void: for uid: String in world.item_instances: world.item_instances[uid].level = 15,
		"every item back to 0, unannounced":func() -> void: for uid: String in world.item_instances: world.item_instances[uid].level = 0,
		"an item taken off":func() -> void: world.equipped_items.erase("body"),
	}
	var level: int = world.level
	restore(1)
	world._all_equipped_records()
	world._worn_hold_begin()
	var some: int = 0
	for name: String in changes:
		runnable(); invokes()
		changes[name].call()
		var first: Array = runnable()
		ck(first == runnable() and first == anew(), "%s: the same skills can run as asked anew" % name)
		var found: Array = invokes()
		ck(found == invokes() and found == invokes_anew(), "%s: the same worn invokes as looked up anew" % name)
		ck(procs_kept() == procs_anew(), "%s: the same procs and counters are asked" % name)
		some += first.size()
	world._worn_hold_end()
	world.level = level
	for job: String in ["기사", "요정", "마법사", world.job_class]:
		var before: String = world.job_class
		world.job_class = job
		ck(procs_kept() == procs_anew(), job + ": the same procs and counters are asked")
		world.job_class = before
	ck(world._worn_held.is_empty() and world._worn_hold_depth == 0, "nothing stays after the hit")
	runnable()
	ck(not world._worn_held.has("skill_pass"), "nothing is kept outside a hit")
	print("HIT_SKILL_WALKS runnable ", some, " learned ", learned)
	# Whole hits with the learned skills: with and without the hold.
	for kind: String in ["melee", "ranged"]:
		for seed_value: int in range(1, 13):
			var checked: Array = outcome(seed_value, kind, false, Callable())
			var held: Array = outcome(seed_value, kind, true, Callable())
			ck(var_to_bytes(held) == var_to_bytes(checked), "%s, seed %d: same rolls and result\n%s\n%s" % [kind, seed_value, held, checked])
	target.queue_free()
