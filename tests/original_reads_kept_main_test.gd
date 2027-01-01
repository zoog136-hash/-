extends SceneTree
## Once a second the AUTO potion and the HUD potion slot proved the same potion
## against its whole original row, and one change of a buff described every worn
## item again (world.gd _is_source_hp_potion, _worn_passives). Actual Main: what
## is kept is the answer a fresh read gives, for that very record and the same
## original tables only.
const QA = preload("res://tests/qa_class_selection.gd")
const PASSIVE = preload("res://scripts/loot/patch523_passive_items.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
var checks: int = 0
var failures: Array[String] = []
var world: Node

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_READS_KEPT_FAIL: ", label)

func _initialize() -> void:
	run.call_deferred()

func potions() -> void:
	# A stand-in owner that counts how often the original is read.
	var owner := GDScript.new()
	owner.source_code = "extends RefCounted\nstatic var reads: int = 0\nstatic var kind: String = \"hp\"\nstatic func profile(_record: Dictionary) -> Dictionary:\n\treads += 1\n\treturn {\"kind\":kind}\n"
	check(owner.reload() == OK, "stand-in owner")
	var potion: Dictionary = {"name":"시험 물약", "source_item_class_id":990237, "heal_spec":{"HPRestoration":10}, "slot":"consumable"}
	check(world._is_source_hp_potion(potion, owner) and world._is_source_hp_potion(potion.duplicate(true), owner) and owner.reads == 1, "the same record is read once: %d" % owner.reads)
	owner.kind = "mp"
	var other: Dictionary = potion.duplicate(true)
	other.heal_spec.HPRestoration = 11
	check(not world._is_source_hp_potion(other, owner) and owner.reads == 2, "another amount is read")
	potion.heal_spec.HPRestoration = 12
	check(not world._is_source_hp_potion(potion, owner) and owner.reads == 3, "the record changed in place is read")
	potion.heal_spec.HPRestoration = 10
	world._hp_potion_generation -= 1
	check(not world._is_source_hp_potion(potion, owner) and owner.reads == 4, "other original tables are read")
	check(not world._is_source_hp_potion(potion, owner) and owner.reads == 5, "a no is not kept")
	check(not world._is_source_hp_potion({"source_item_class_id":990237}, owner) and owner.reads == 5, "nothing to heal is no potion")
	owner.kind = "hp"
	world.original_reads_kept = false
	for turn: int in 2: check(world._is_source_hp_potion(potion, owner), "read each time")
	check(owner.reads == 7, "the switch reads each time")
	world.original_reads_kept = true

func worn() -> void:
	var installed: bool = not world.CURRENT523_DEFINITION_ROWS.verified_key().is_empty()
	check(world._worn_passives({"name":"옛 장비", "slot":"ring"}).is_empty() and world._worn_passive_reads.is_empty(), "an item without an original keeps nothing")
	var read: int = 0
	var giving: int = 0
	for record: Dictionary in world.catalog_db["아이템"]:
		if not record.get("source_m_native_item", false) or not STACK.D.equipment(record): continue
		if read >= 400 and giving >= 3 or read >= 4000: break
		read += 1
		var first: Dictionary = world._worn_passives(record).duplicate()
		if not first.is_empty(): giving += 1
		if world._worn_passives(record) != first or PASSIVE.effects(record) != first: check(false, "kept for %s" % record.name)
		if giving == 1 and not first.is_empty():
			var other: Dictionary = record.duplicate(true)
			other["source_bless_raw"] = -77
			check(world._worn_passives(other) == PASSIVE.effects(other), "another record of the same item is read")
			check(world._worn_passives(record) == first, "and the first one after it")
	check(not installed or giving >= 1, "worn items with a recovery or a drain: %d of %d" % [giving, read])
	# The worn effects are those of a fresh read.
	for turn: int in 2:
		world.original_reads_kept = turn == 1
		world._invalidate_equipment_static()
		world._refresh_equipment_effects()
		if turn == 0: set_meta("fresh", world.equipment_effects.duplicate(true))
	check(get_meta("fresh") == world.equipment_effects, "the worn effects are the same")
	for record: Dictionary in world.catalog_db["아이템"]:
		if int(record.get("source_item_class_id", 0)) not in [233, 236, 237] or not record.get("heal_spec") is Dictionary: continue
		var drinks: bool = STACK.profile(record).get("kind", "") == "hp"
		for turn: int in 2: check(world._is_source_hp_potion(record, STACK) == (drinks and not record.heal_spec.is_empty()), "%s drinks as its owner says" % record.name)

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -1e9
	check(QA.enter_game(world, "기사"), "actual Main entry")
	for i: int in 6: await process_frame
	world.set_process(false)
	potions()
	worn()
	world.queue_free()
	await process_frame
	print("ORIGINAL_READS_KEPT_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
