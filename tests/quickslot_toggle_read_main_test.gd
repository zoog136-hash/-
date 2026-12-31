extends SceneTree
## The HUD asks every registered quick slot whether its skill is ON or OFF on
## each cast, each counted item and each kill. That copied the whole resolved
## skill per slot and compared what every skill resolves to once per slot (38
## slots: 10 ms of a 21 ms publish on a PC). Actual Main, every class: the
## answers are those of the copy, live after every change, and the bar reads
## the skill state once.
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var world: Node
var service: Object

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("QUICKSLOT_TOGGLE_READ_FAIL: ", label)
	return ok

## The state as it was read before: from a private copy.
func before(skill: Dictionary) -> int:
	if skill.is_empty(): return -1
	var resolved: Dictionary = service.catalog.resolve(skill) if skill.get("origin", "") in world.ORIGINAL_SKILL_ORIGINS else skill
	match str(resolved.get("mode", "")):
		"source_toggle": return 1 if service.progression.is_on(skill) else 0
		"toggle_proc": return 1 if service.original_procs.is_on(str(resolved.get("id", skill.get("id", "")))) else 0
	return -1

func bar(label: String) -> Array:
	var shown: Array = world.effective_quickslots()
	check(not service.catalog._stat_reads_active and service.catalog._stat_read_signature.is_empty(), label + ": nothing is held after the bar is read")
	for index: int in shown.size():
		if shown[index].get("kind") != "skill": continue
		var state: int = before(world._skill_record(str(shown[index].id)))
		var wanted: bool = state == 1 if state >= 0 else bool(world.quickslots[index].get("auto", false))
		if bool(shown[index].get("auto", false)) != wanted: check(false, "%s: slot of %s" % [label, shown[index].id])
	return shown

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for index: int in 3: await process_frame
	if not check(QA.enter_game(world), "the class confirmation enters the game"): return finish()
	world.set_process(false)
	world.save_timer = -100000.0
	service = world.original_skills
	var catalog: Object = service.catalog
	var toggles: Array = []
	for record: Dictionary in catalog.records:
		var state: int = world._quickslot_toggle_state(record)
		if state != before(record): check(false, "%s: the same state" % record.name)
		if state < 0: continue
		toggles.append(record)
		# Its ON/OFF, in place, is read at once.
		var mode: String = str(catalog.resolve(record).mode)
		var states: Dictionary = service.progression.on if mode == "source_toggle" else service.toggles
		var kept: Variant = states.get(str(record.id))
		for on: bool in [true, false]:
			states[str(record.id)] = on
			check(world._quickslot_toggle_state(record) == before(record), "%s switched %s: the same state" % [record.name, on])
			check(service.progression.can_disable(record) == (catalog.owned(record) and service.progression.is_on(record) and service.progression.is_toggle(catalog.resolve(record))), "%s: the same can_disable" % record.name)
		if kept == null: states.erase(str(record.id))
		else: states[str(record.id)] = kept
	check(not toggles.is_empty(), "the catalog has ON/OFF skills")
	var changed: Dictionary = catalog.records[0].duplicate(true)
	changed.mode = "toggle_proc"
	check(world._quickslot_toggle_state(changed) == before(changed) and world._quickslot_toggle_state({}) == -1, "an altered record and an empty slot as before")
	# The bar, with every skill of the class and an ON/OFF one.
	var names: Array = []
	for record: Dictionary in catalog.class_records():
		catalog.learned[str(record.id)] = 1
		names.append(str(record.name))
	catalog.revision += 1
	world._rebuild_skill_record_index()
	var slots: Array = []
	for index: int in names.size(): slots.append({"kind":"skill", "id":names[index], "auto":index % 2 == 0})
	world.quickslots = slots
	var text: String = var_to_str(slots)
	bar("every skill of the class")
	var cached: int = hash(catalog.resolved_cache)
	bar("again")
	check(hash(catalog.resolved_cache) == cached and var_to_str(world.quickslots) == text, "neither the resolved skills nor the saved slots change")
	# A change between two reads is seen by the next one.
	var signature: String = catalog.resolved_signature
	catalog.learned[str(catalog.class_records()[0].id)] = 2
	bar("a learned skill changed in place")
	check(catalog.resolved_signature != signature, "the next read takes the new skill state")
	signature = catalog.resolved_signature
	world.equipped_items["weapon"] = {"name":"시험 활", "type":"활"}
	bar("another weapon")
	check(catalog.resolved_signature != signature, "and the new weapon")
	# Inside a stat read that is already open the bar does not close it.
	catalog.begin_stat_reads()
	world.effective_quickslots()
	check(catalog._stat_reads_active, "an outer stat read stays open")
	catalog.end_stat_reads()
	finish()

func finish() -> void:
	print("QUICKSLOT_TOGGLE_READ_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	if world != null: world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
