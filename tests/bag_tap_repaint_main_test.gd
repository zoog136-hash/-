extends SceneTree
## A tap on a bag item moves the selection: the built slots are repainted from
## the rows they show. Each tap read the whole bag twice (PC 41 ms with 364
## rows). The bag looks as after a new read, and a bag that changed since the
## slots were painted is read again. Needs the original pack.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
var world: Node
var bag: Control
var view: RefCounted
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("BAG_TAP_REPAINT_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.absent(self, "BAG_TAP_REPAINT_RESULT", "original bag window on actual Main"): return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for i: int in 6: await process_frame
	if check(QA.enter_game(world, "요정"), "character ready"):
		await QA.wait_for_aden_source(self, world)
		world.save_timer = -100000
		world.set_process(false)
		world.field_population.set_process(false)
		world.level = 80
		var grants: Array = []
		for record: Dictionary in world.catalog_db["아이템"]:
			if record.get("source_m_native_item", false) and str(record.get("slot", "")) in ["weapon", "helmet", "ring", "consumable"]:
				var grant: Dictionary = {"item_class_id":int(record.source_item_class_id), "amount":1 if record.slot != "consumable" else 7, "bless_raw":1, "enchant":0}
				if SUPPLY.stage(world, [grant], {"kind":"test_bag_tap"}).get("ok", false): grants.append(grant)
			if grants.size() >= 40: break
		check(SUPPLY.commit(world, grants, {"kind":"test_bag_tap"}), "%d items" % grants.size())
		world._update_hud()
		bag = world.hud.lineage_inventory_ui
		world.hud.toggle_inventory()
		for i: int in 40: await process_frame
		view = world.hud.original_main_ui_controller._inventory_view
		if check(view != null and view.is_open() and view._hits.size() >= 8, "the original bag is open"): await taps()
	world.queue_free()
	for i: int in 4: await process_frame
	print("BAG_TAP_REPAINT_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

func taps() -> void:
	var references: Array = view._hits.keys()
	for reference: String in references.slice(0, 8) + [references[2]]:
		check(not view._shown_rows(reference).is_empty(), "%s: the shown rows are used" % reference)
		check(view.select(reference).get("ok", false) and bag.selected_item == reference, "%s is selected" % reference)
		check(view._bound_inputs == view._owner_inputs(), "%s: the slots stand for the bag" % reference)
		same(reference)
		await process_frame
		same(reference + ", a frame later")
	# Changed in place since the slots were painted: read again.
	var counted: Array = references.filter(func(reference: String) -> bool: return int(view._hits[reference].owned_row.amount) > 1)
	if check(not counted.is_empty(), "a stack"):
		var reference: String = counted[0]
		var uid: String = reference.get_slice("@@@", 1)
		var row: Dictionary = bag.character_state.item_instances[uid] if not uid.is_empty() else {}
		var kept: int = int(view._hits[reference].owned_row.amount)
		if not row.is_empty(): row.source_native_stack_quantity = kept - 1
		else: bag.inventory[reference] = kept - 1
		check(view._shown_rows(reference).is_empty(), "another amount: the bag is read")
		check(view.select(reference).get("ok", false) and int(view._slots.entries().owned_by_reference[reference].amount) == kept - 1, "with its amount")
		same("another amount")
		if not row.is_empty(): row.source_native_stack_quantity = kept
		else: bag.inventory[reference] = kept
	var other: String = references[1]
	bag.inventory_grid_dirty = true
	check(view._shown_rows(other).is_empty(), "a changed bag is read")
	bag.inventory_grid_dirty = false
	check(view._shown_rows("없는 물건").is_empty() and not view.select("없는 물건").get("ok", true), "an item that is not in the bag is refused")

## The painted slots equal those painted from a new read of the bag.
func same(label: String) -> void:
	var painted: Dictionary = shown()
	view._on_selection_changed(bag.selected_item)
	var read: Dictionary = shown()
	var other: Array = read.keys().filter(func(key: String) -> bool: return painted.get(key) != read[key])
	check(painted.size() == read.size() and other.is_empty(), "%s: as from a new read, but for %s" % [label, other.slice(0, 3).map(func(key: String) -> Array: return [key, painted.get(key), read[key]])])

func shown() -> Dictionary:
	var out: Dictionary = {}
	collect(view._scene, "", out)
	return out

func collect(node: Node, path: String, out: Dictionary) -> void:
	if node is CanvasItem and not node.visible: return
	var row: Array = [node.get_class()]
	if node is Node2D: row.append(node.transform)
	if node is CanvasItem: row.append_array([node.modulate, node.self_modulate, node.z_index])
	if node is Sprite2D and node.texture != null: row.append(node.texture.get_rid())
	for key: String in ["text", "source_text", "_text", "_state", "state"]:
		var value: Variant = node.get(key)
		if value is String or value is StringName or value is int or value is bool: row.append([key, value])
	out[path] = str(row)
	for index: int in node.get_child_count(): collect(node.get_child(index), path + "/%d" % index, out)
