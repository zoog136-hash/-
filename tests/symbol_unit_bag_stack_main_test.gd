extends SceneTree
## The bag shows identical 문양 재료 as one slot per original stack cap (user
## report 2026-12-10: 20 holy waters from the 보랏빛 성장 재화 선택 상자 lay as
## 20 slots of 1). A water reward is a count (counted_waters523.gd); entries of
## an older save, one per piece, are still one slot.
##   godot --headless --path . --script res://tests/symbol_unit_bag_stack_main_test.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const GRANT = preload("res://tests/qa_native_grant.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SUPPORT_BOX := 374868
const WATER := 117304
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SYMBOL_UNIT_BAG_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var ran: bool = not SOURCE.not_installed()
	if ran: await _runtime()
	print("SYMBOL_UNIT_BAG_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "holy water units in the actual bag")))
	quit(0 if failures.is_empty() else 1)

func _rows(bag: Node, name: String) -> Array:
	return bag._inventory_entries().filter(func(e: Dictionary) -> bool: return e.name == name)

func _runtime() -> void:
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w)
	for i: int in 1500:
		if bool(w.get("current523_aden_play_active")): break
		await process_frame
	if not check(QA.enter_game(w, "기사"), "actual Main entry"): return
	for i: int in 10: await process_frame
	var box: String = GRANT.grant(w, SUPPORT_BOX, 1)
	if not check(not box.is_empty(), "original support box #%d granted: %s" % [SUPPORT_BOX, GRANT.last_error]): return
	w._merge_native_stacks()
	w._on_inventory_item_activated(box)
	for i: int in 30: await process_frame
	var choice: String = ""
	for key: String in w.inventory:
		if key.contains("#374858") and int(w.inventory[key]) > 0: choice = key
	if not check(not choice.is_empty(), "the support box gives its original selection box #374858"): return
	w._on_inventory_item_activated(choice)
	for i: int in 10: await process_frame
	var dialog: Variant = w.hud.get_meta("patch523_reward_choice") if w.hud.has_meta("patch523_reward_choice") else null
	if not check(dialog != null, "the original selection window opens"): return
	var entity: int = -1
	for row: Dictionary in dialog.original_rows():
		if int(row.item_class_id) == WATER and int(row.amount) == 20: entity = int(row.entity_id)
	if not check(entity > 0 and dialog.claim_entity(entity), "축복의 성수(대) ×20 is claimed"): return
	for i: int in 30: await process_frame
	var name: String = ""
	var units: int = 0
	for id: String in w.item_instances:
		var unit: Dictionary = w.item_instances[id]
		if int(unit.get("record", {}).get("source_item_class_id", 0)) == WATER:
			name = str(unit.name); units += 1
	evidence["units"] = units
	name = str(w.growth.source523.item_record(WATER).name)
	check(units == 0 and int(w.inventory.get(name, 0)) == 20, "20 are held as one count, without an entry (%d, %d entries)" % [int(w.inventory.get(name, 0)), units])
	var bag: Node = w.hud.lineage_inventory_ui
	var rows: Array = _rows(bag, name)
	evidence["slots"] = rows.size()
	check(rows.size() == 1 and bag._bag_display_amount(rows[0].reference) == 20, "one bag slot shows 20 (%d slots)" % rows.size())
	var points: int = int(w.growth.state.get("points", 0))
	if not rows.is_empty():
		w._on_inventory_item_activated(rows[0].reference)
		for i: int in 30: await process_frame
	var after: Array = _rows(bag, name)
	check(int(w.inventory.get(name, 0)) == 19 and int(w.growth.state.get("points", 0)) == points + 1000, "using the slot charges one unit (1,000 points)")
	check(after.size() == 1 and bag._bag_display_amount(after[0].reference) == 19, "the slot stays one slot of 19")
	# The same 19 as an older build kept them: one entry per piece.
	w.mark_ownership_changed()
	for piece: int in 19: w.item_instances["piece%d" % piece] = {"name":name,"level":0,"record":w.growth.source523.item_record(WATER)}
	w.hud.refresh_inventory(w.inventory)
	rows = _rows(bag, name)
	check(rows.size() == 1 and rows[0].reference != name and bag._bag_display_amount(rows[0].reference) == 19, "19 entries are one slot too (%d slots)" % rows.size())
	if not rows.is_empty():
		w._on_inventory_item_activated(rows[0].reference)
		for i: int in 30: await process_frame
	after = _rows(bag, name)
	check(int(w.inventory.get(name, 0)) == 18 and int(w.growth.state.get("points", 0)) == points + 2000, "using that slot charges one entry (1,000 points)")
	check(after.size() == 1 and bag._bag_display_amount(after[0].reference) == 18, "and it stays one slot of 18")
	w.queue_free()
	await process_frame
