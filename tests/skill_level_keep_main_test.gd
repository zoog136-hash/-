extends SceneTree
## A level-up resolves again only the skills whose original level rows or level
## limit it reaches (skill_catalog.gd _refresh_resolved_cache). At every level,
## up and down, what is kept must be what resolving everything anew gives, for
## every class, with skill cards enhanced and a relic worn, and also when
## something else changes with the level.
## --bench=1 prints desktop timings.
const QA = preload("res://tests/qa_class_selection.gd")
var world: Node
var catalog: Object
var checks: int = 0
var shields: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func ck(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures.append(label)
	printerr("SKILL_LEVEL_KEEP_FAIL ", label)

## The skills in play: everything of the class that can run now.
func resolved() -> Dictionary:
	catalog._refresh_resolved_cache()
	var out: Dictionary = {}
	for id: String in catalog.learned:
		if catalog.enabled(catalog.by_id[id]): out[id] = hash(var_to_str(catalog._resolved_reference(catalog.by_id[id])))
	return out

func anew() -> Dictionary:
	catalog.resolved_signature = ""
	return resolved()

## A step sets the level (and what changes with it).
func walk(label: String, steps: Array) -> Dictionary:
	catalog.resolved_signature = ""
	var kept: Array = []
	var held: int = 0
	var seen: int = 0
	for step: Callable in steps:
		step.call()
		var before: Dictionary = catalog.resolved_cache.duplicate()
		catalog._refresh_resolved_cache()
		for id: String in catalog.resolved_cache:
			held += int(before.has(id) and is_same(before[id], catalog.resolved_cache[id]))
			if not catalog.enabled(catalog.by_id[id]): ck(false, "%s: %s is kept but cannot run" % [label, id])
		kept.append(resolved())
		seen += kept[-1].size()
	var different: Array = []
	for index: int in steps.size():
		steps[index].call()
		var fresh: Dictionary = anew()
		if fresh != kept[index]:
			different.append([index, world.level, (fresh.keys() + kept[index].keys()).filter(func(id: String) -> bool: return fresh.get(id) != kept[index].get(id)).slice(0, 4)])
	ck(different.is_empty(), "%s: a kept skill is the one resolved anew %s" % [label, different.slice(0, 4)])
	return {"held":held, "seen":seen}

func levels(values: Array) -> Array:
	return values.map(func(level: int) -> Callable: return func() -> void: world.level = level)

func learn() -> void:
	catalog.learned.clear()
	for record: Dictionary in catalog.records:
		if catalog.permitted(record): catalog.learned[str(record.id)] = 1

func compare() -> void:
	var rising: Array = range(1, 55, 9) + range(55, 101)
	var mixed: Array = [90, 91, 80, 81, 95, 60, 61, 100, 99, 100, 120, 1, 90]
	var relics: Array = world.catalog_db.get("성물", [])
	var held: int = 0
	var seen: int = 0
	var staged: Dictionary = {}
	for job: String in world.JOB_CLASS_ORDER:
		world.job_class = job
		world.skill_cards523.state.cards = {}
		world.skill_cards523.revision += 1
		world.equipped_catalog.erase("성물")
		learn()
		var plain: Dictionary = walk(job, levels(rising))
		held += int(plain.held)
		seen += int(plain.seen)
		walk(job + " up and down", levels(mixed))
		# Something else changes in the same step: all of it is resolved again.
		var gone: String = str(catalog.learned.keys()[0])
		var both: Array = [func() -> void:
			world.level = 70
			catalog.learned[gone] = 1
			catalog.schools["요정"] = "water"]
		both.append_array(levels([80]))
		both.append(func() -> void:
			world.level = 81
			catalog.schools["요정"] = "fire")
		both.append(func() -> void:
			world.level = 82
			catalog.learned.erase(gone))
		both.append(func() -> void:
			world.level = 83
			catalog.learned[gone] = 1)
		walk(job + " with other changes", both)
		# Enhanced skill cards and a worn relic read higher rows.
		for card: Dictionary in world.skill_cards523.SOURCE.rows("BuffCard"):
			if int(card.get("BuffCardDeckID", -1)) == 41: world.skill_cards523.state.cards[str(int(card.ID))] = {"level":3, "exp":0}
		world.skill_cards523.revision += 1
		shield(job)
		if not relics.is_empty():
			var relic: Dictionary = relics[-1].duplicate(true)
			world.equipped_catalog["성물"] = relic
			world.card_draw_fusion.owned["성물"][world.CARD_DRAW_FUSION.card_id(relic)] = true
		staged[job] = world.skill_cards523.state.cards.size()
		walk(job + " with cards and a relic", levels(range(72, 101)))
	ck(seen > 0 and held > seen / 2, "most skills are kept over a level: %d of %d" % [held, seen])
	if world.skill_cards523.state.cards.size() > 0: ck(shields > 0, "a shield skill came into use: %d" % shields)
	print("SKILL_LEVEL_KEEP kept %d of %d; enhanced cards %s, reader %s, shield skills that changed %d" % [held, seen, staged, catalog._stage_key != 0, shields])

## A skill looked at while it could not run (다크 스턴 without a shield) is not
## kept as it was then: with the shield worn the next level shows it in use.
func shield(job: String) -> void:
	var off: Variant = world.equipped_items.get("offhand", {})
	var weapon: Variant = world.equipped_items.get("weapon", {})
	var guard: Dictionary = {"name":"시험 가더", "instance_id":"", "type":"가더", "slot":"offhand"}
	for id: String in catalog.learned.keys():
		if not bool(catalog.by_id[id].get("requires_shield523", false)): continue
		world.level = 90
		# One of each weapon type, until the skill runs with a shield.
		world.equipped_items["offhand"] = guard
		var types: Dictionary = {}
		for one: Dictionary in world.catalog_db.get("아이템", []):
			if catalog.enabled(catalog.by_id[id]): break
			if str(one.get("slot", "")) != "weapon" or types.has(one.get("type")): continue
			types[one.get("type")] = true
			world.equipped_items["weapon"] = one.duplicate(true)
			world._invalidate_equipment_static()
		world.equipped_items["offhand"] = {}
		catalog.resolved_signature = ""
		if catalog.enabled(catalog.by_id[id]): continue
		var held: String = var_to_str(catalog._resolved_reference(catalog.by_id[id]))
		world.equipped_items["offhand"] = guard
		world.level = 91
		var next: String = var_to_str(catalog._resolved_reference(catalog.by_id[id]))
		var runs: bool = catalog.enabled(catalog.by_id[id])
		catalog.resolved_signature = ""
		ck(next == var_to_str(catalog._resolved_reference(catalog.by_id[id])), "%s: %s resolved without a shield is read again" % [job, catalog.by_id[id].name])
		shields += int(runs and next != held)
	world.equipped_items["offhand"] = off
	world.equipped_items["weapon"] = weapon
	world._invalidate_equipment_static()
	catalog.resolved_signature = ""

func measure() -> void:
	for job: String in world.JOB_CLASS_ORDER:
		world.job_class = job
		learn()
		var times: Array = [[], []]
		for turn: int in 80:
			catalog.keep_over_levels = turn % 2 == 1
			world.level = 80 + (turn / 2) % 40
			catalog.resolved_signature = ""
			resolved()
			world.level += 1
			var started: int = Time.get_ticks_usec()
			catalog._refresh_resolved_cache()
			for id: String in catalog.learned:
				if catalog.enabled(catalog.by_id[id]): catalog._resolved_reference(catalog.by_id[id])
			times[turn % 2].append((Time.get_ticks_usec() - started) / 1000.0)
		catalog.keep_over_levels = true
		for row: Array in times: row.sort()
		print("SKILL_LEVEL_KEEP_BENCH ", job, " ", JSON.stringify({"all_median":times[0][20], "all_max":times[0][-1], "kept_median":times[1][20], "kept_max":times[1][-1]}))

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -1e9
	ck(QA.enter_game(world), "actual Main started")
	for i: int in 4: await process_frame
	catalog = world.original_skills.catalog
	catalog.may_wait = false
	if "--bench=1" in OS.get_cmdline_user_args(): measure()
	else: compare()
	world.queue_free()
	await process_frame
	print("SKILL_LEVEL_KEEP_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
