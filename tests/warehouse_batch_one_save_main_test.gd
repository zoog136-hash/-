extends SceneTree
## 모두 맡기기 / 모두 찾기 wrote the whole save once per move of every row:
## a large bag froze the game for seconds, and closing the game midway left
## half of it moved. One operation is now one save, so the file holds either
## all of it or none. Actual Main at 2000x897 with the original pack, by touch
## in the original storage window: number of file writes, every unit counted on
## both sides, physical IDs kept, a locked item left alone without stopping the
## rest, a withdrawal cut by the weight limit, and the same totals after reload.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SUPPLY = preload("res://scripts/loot/patch523_item_inventory.gd")
const POTION := 233
var world: Node
var hud: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false
## Units an older save holds by name only, without a physical receipt.
var plain: String = ""

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WAREHOUSE_BATCH_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func start() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	hud = world.hud
	await frames(6)
	world.save_timer = -100000
	# As on the phone: folding equal stacks waits for the next general save.
	world.deferred_save_enabled = true
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)

func run() -> void:
	root.size = Vector2i(2000, 897)
	await start()
	if check(QA.enter_game(world), "character ready") and PRESENCE.definitions() and is_instance_valid(hud.original_main_ui_controller):
		pack_ran = true
		await original()
	print("WAREHOUSE_BATCH_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "모두 맡기기 / 모두 찾기 by touch in the original storage window")))
	world.queue_free()
	await frames()
	quit(0 if failures.is_empty() else 1)

## Units of every item on both sides together.
func totals() -> Dictionary:
	var sum: Dictionary = {}
	for side: Dictionary in [world.inventory, world.warehouse.stacks]:
		for name: String in side:
			if int(side[name]) != 0: sum[name] = int(sum.get(name, 0)) + int(side[name])
	sum.sort()
	return sum

func gear() -> Array:
	var ids: Array = []
	for side: Dictionary in [world.item_instances, world.warehouse.instances]:
		for id: String in side:
			if world._needs_physical_item(side[id].get("record", {})): ids.append(id)
	ids.sort()
	return ids

func writes() -> int: return world.equipment_collections.payload_json_builds

func button(method: String, argument: String = "", node: Node = null) -> Control:
	if node == null: node = hud
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == method and (argument.is_empty() or argument in str(source._activation.get_bound_arguments())) and source._input_available(): return source._input_area
	for child: Node in node.get_children():
		var found: Control = button(method, argument, child)
		if found != null: return found
	return null

func press(method: String, argument: String = "") -> bool:
	var target: Control = button(method, argument)
	if not check(target != null, "%s %s is on the screen" % [method, argument]): return false
	var at: Vector2 = target.get_global_transform_with_canvas() * (target.size * 0.5)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	return true

## Presses 모두 맡기기 (bag) or 모두 찾기 (store) and confirms. Returns its writes.
func batch(side: String) -> int:
	if not await press("_batch_requested", side): return -1
	await frames(8)
	var before: int = writes()
	if not await press("_accept"): return -1
	var used: int = writes() - before
	await frames(8)
	return used

func original() -> void:
	var potion: Dictionary = world.source_item_definition(POTION).get("native_record", {})
	if world._catalog_item_from_source_id(str(potion.get("sourceId", ""))).is_empty():
		world.catalog_db["아이템"].append(potion)
		world._index_catalog_item_sources()
	if not check(SUPPLY.commit(world, [{"item_class_id":POTION, "amount":1500, "bless_raw":1, "enchant":0}], {"kind":"warehouse_batch_test"}), "1500 original potions are held: " + str(hud.message_label.text)): return
	var name: String = str(potion.name)
	for id: int in range(234, 400):
		var record: Dictionary = world.source_item_definition(id).get("native_record", {})
		var key: String = str(record.get("name", ""))
		if key.is_empty() or world.inventory.has(key) or world._needs_physical_item(record) or not str(world._warehouse_refusal(key, "deposit", "") if world.has_method("_warehouse_refusal") else "").is_empty(): continue
		if world.CURRENT523_DEFINITION_ROWS.row("ItemClass", id).get("IsStorable") != true: continue
		if world._catalog_item_from_source_id(str(record.get("sourceId", ""))).is_empty():
			world.catalog_db["아이템"].append(record)
			world._index_catalog_item_sources()
		plain = key
		break
	if not check(not world._find_catalog_item_record(plain).is_empty(), "a storable original item for the name-only stack: " + plain): return
	evidence["plain"] = plain
	world.inventory[plain] = 250
	world.mark_ownership_changed()
	var before: Dictionary = totals()
	var pieces: Array = gear()
	hud.open_warehouse()
	await frames(8)
	var window: RefCounted = hud.original_main_ui_controller._storage_window
	if not check(window != null and window.is_open(), "the original storage window opens"): return
	var rows: Array = window.rows("bag")
	# AUTO drank from a stack after the list was drawn: what is left is stored.
	var drawn: Array = [{"name":plain, "count":250, "instance_id":""}]
	world.inventory[plain] = 249
	world.mark_ownership_changed()
	var left: Dictionary = preload("res://scripts/warehouse/warehouse_batch.gd").move(world, drawn, 0, "deposit")
	check(int(left.moved) == 1 and str(left.stopped_at).is_empty() and int(world.warehouse.stacks.get(plain, 0)) == 249 and int(world.inventory.get(plain, 0)) == 0, "a stack used from meanwhile is stored: %s" % left)
	world.warehouse.stacks.erase(plain)
	world.inventory[plain] = 250
	world.mark_ownership_changed()
	hud.refresh_service()
	await frames(4)
	# The first row is locked: it stays and the rest still moves.
	var locked: Dictionary = {}
	for row: Dictionary in rows:
		if str(row.name) not in [name, plain]: locked = row; break
	if not check(not locked.is_empty() and rows.size() >= 3, "several rows are listed: %d" % rows.size()): return
	var reference: String = str(locked.name) + ("@@@" + str(locked.instance_id) if not str(locked.instance_id).is_empty() else "")
	if not world.ui_preferences.get("item_locks") is Dictionary: world.ui_preferences["item_locks"] = {}
	world.ui_preferences.item_locks[reference] = true
	var used: int = await batch("bag")
	evidence["deposit_writes"] = used
	evidence["rows"] = rows.size()
	evidence["message"] = str(hud.message_label.text)
	check(used == 1, "모두 맡기기 of %d rows writes the save once: %d" % [rows.size(), used])
	check(int(world.warehouse.stacks.get(name, 0)) == int(before[name]) and int(world.warehouse.stacks.get(plain, 0)) == 250, "whole stacks are stored: %s / %s" % [world.warehouse.stacks.get(name), world.warehouse.stacks.get(plain)])
	check(window.rows("bag").size() == 1 and int(world.inventory.get(str(locked.name), 0)) > 0, "only the locked row is left in the bag: %d" % window.rows("bag").size())
	check(totals() == before and gear() == pieces, "nothing is lost or doubled while depositing")
	# What the phone would load if the game ended right here.
	if not await reload(before, pieces, "deposit"): return
	# Room for some of the potions only: the rest stays, still in one save.
	hud.open_warehouse()
	await frames(8)
	window = hud.original_main_ui_controller._storage_window
	world.ui_preferences.item_locks.clear()
	var each: int = world.carried_weight.unit(name, world.item_weight_index)
	if check(each > 0, "a potion weighs something"):
		var room: int = world._carrying_capacity() * world.carried_weight.scale - world._inventory_weight_units()
		var more: int = room / each + 500
		if check(SUPPLY.commit(world, [{"item_class_id":POTION, "amount":more, "bless_raw":1, "enchant":0}], {"kind":"warehouse_batch_test"}), "more potions than the bag can carry: " + str(hud.message_label.text)):
			hud.refresh_service()
			await frames(8)
			var stock: Dictionary = totals()
			used = await batch("bag")
			check(used == 1, "the heavy bag is stored in one save: %d / %s" % [used, hud.message_label.text])
			for spare: String in world.warehouse.stacks.keys():
				if spare == plain: world.warehouse.stacks.erase(spare); world.inventory[spare] = 0
			world.mark_ownership_changed()
			hud.refresh_service()
			await frames(4)
			stock = totals()
			used = await batch("store")
			evidence["withdraw_writes"] = used
			evidence["withdraw_message"] = str(hud.message_label.text)
			var taken: int = int(world.inventory.get(name, 0))
			evidence["taken"] = [taken, int(stock[name])]
			check(used in [1, 2], "모두 찾기 up to the weight limit writes the whole rows, then the part that fits: %d" % used)
			check(taken > 0 and taken < int(stock[name]) and world._inventory_weight_units() <= world._carrying_capacity() * world.carried_weight.scale, "it takes what the bag can carry: %d of %d" % [taken, int(stock[name])])
			check(str(hud.message_label.text).contains("무게"), "it says why the rest stays: " + str(hud.message_label.text))
			check(totals() == stock and gear() == pieces, "nothing is lost or doubled while withdrawing")
			await reload(stock, pieces, "withdraw")

func reload(expected: Dictionary, pieces: Array, step: String) -> bool:
	hud._close_workspace()
	world.queue_free()
	await frames()
	await start()
	var now: Dictionary = totals()
	return check(now == expected and gear() == pieces, "after closing the game the file holds every unit (%s): %s" % [step, now if now != expected else "gear"])
