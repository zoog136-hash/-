extends "res://tests/shop_points523_main_test.gd"
## The warehouse window draws only the lines in view (300 kinds on both sides
## took seconds to open). Actual Main with the 523 pack at 2000x897, by touch:
## 1. every row of both sides is shown at its place with its count, worn mark
##    and picture while the list is scrolled to its end and back, in small steps
##    and in jumps, and every line in view is complete in the event that
##    revealed it;
## 2. the list's end and its place after a move, a refused save, a shorter list
##    and a tab change;
## 3. a finger on a line: the line stays while it is dragged away, a drag never
##    moves an item, rows that change under the finger lose the tap;
## 4. nothing is kept after closing, and the hidden TWILIGHT list is complete
##    whenever it is shown.
const KINDS := 150
const PITCH := STORAGE.ROW_PITCH
var store: RefCounted

func run() -> void:
	root.size = Vector2i(2000, 897)
	snapshot_user("user://")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	await frames(10)
	if check(QA.enter_game(world, "기사"), "normal Main entry") and PRESENCE.definitions() and is_instance_valid(world.hud.original_main_ui_controller):
		await QA.wait_for_aden_source(self, world)
		await frames(10)
		ui = world.hud.original_main_ui_controller
		world.deferred_save_enabled = true
		await _lines_by_touch()
		pack_ran = true
	elif world.hud.original_main_ui_controller == null:
		# Without the original window the TWILIGHT list is the warehouse.
		for i: int in 30: world.inventory["창고 확인 재료 %02d" % i] = i + 1
		world.mark_ownership_changed()
		var script := GDScript.new()
		script.source_code = "extends \"res://scripts/ui/renewal_warehouse.gd\"\nvar fills: int = 0\nfunc _refresh() -> void:\n\tfills += 1\n\tsuper()\n"
		script.reload()
		world.hud._window_scripts["res://scripts/ui/renewal_warehouse.gd"] = script
		world.hud.open_warehouse()
		await frames(3)
		var view: Control = world.hud.transaction_view
		check(view.fills == 1, "it is filled once: %d" % view.fills)
		check(view.is_visible_in_tree() and not view.entries.is_empty() and view.entries.size() == view.rows_for(true).size() and view.listing.item_count == view.entries.size() and view.selected_index == 0, "without the original window its list is filled and shown: %d of %d" % [view.entries.size(), view.rows_for(true).size()])
	print("WAREHOUSE_LINES_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "the warehouse lines in view by touch")))
	world.queue_free()
	await frames()
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _supply() -> void:
	var held: int = 0
	var kept: int = 0
	for source: Dictionary in SOURCE.rows("ItemClass"):
		if held + kept >= KINDS * 2: break
		if source.get("IsStorable") != true or source.get("TestItem") == true: continue
		var record: Dictionary = world.source_item_definition(int(source.ID)).get("native_record", {})
		var key: String = str(record.get("name", ""))
		if key.is_empty() or world.inventory.has(key) or world.warehouse.stacks.has(key) or world._needs_physical_item(record): continue
		if world._catalog_item_from_source_id(str(record.get("sourceId", ""))).is_empty():
			world.catalog_db["아이템"].append(record)
			world._index_catalog_item_sources()
		if not str(world._warehouse_refusal(key, "deposit", "")).is_empty(): continue
		if held <= kept:
			world.inventory[key] = 2 + held
			held += 1
		else:
			world.warehouse.stacks[key] = 2 + kept
			kept += 1
	# Four equal boots, one of them worn.
	check(SUPPLY.commit(world, [{"item_class_id":BOOTS, "amount":4, "bless_raw":1, "enchant":0}], {"kind":"warehouse_lines_test"}), "four boots: " + str(world.hud.message_label.text))
	var pair: Array = world.item_instances.keys().filter(func(id: String) -> bool: return int(world.item_instances[id].get("record", {}).get("source_item_class_id", 0)) == BOOTS)
	world._on_inventory_item_activated(str(world.item_instances[pair[1]].name) + "@@@" + str(pair[1]))
	world.mark_ownership_changed()
	world._update_hud()

func _open() -> bool:
	world.hud.open_warehouse()
	await frames(4)
	store = ui.storage_window()
	return check(store != null and store.is_open() and store.last_result.get("ok", false), "the warehouse opens: " + str(store.last_result))

## The slots that a player can see now, read from the drawn nodes.
func _seen(side: String) -> Dictionary:
	var seen: Dictionary = {}
	var clip: Rect2 = _clip(side)
	for line: int in store._drawn[side]:
		var entry: Dictionary = store._drawn[side][line]
		for index: int in 4:
			var button: Control = _part(entry, index, "Btn").get_meta("source_button")._input_area
			var at: Rect2 = button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size)
			if not clip.grow(-1.0).intersects(at): continue
			var amount: Node2D = _part(entry, index, "Text_Amount")
			seen[line * 4 + index] = [str(amount.get_meta("source_text").original_options.text) if amount.visible else "", _part(entry, index, "Sp_Left_Top").visible, _part(entry, index, "Sp_IconSample").is_visible_in_tree(), at]
	return seen

func _part(entry: Dictionary, index: int, name: String) -> Node2D:
	var found: Dictionary = TREE.locate(entry.scene, entry.out, "Nd_Slot/Slot_%d/%s" % [index + 1, name])
	return found.player.source_nodes[found.offset]

func _clip(side: String) -> Rect2:
	var node: Node = store._scrollers[side].content.get_parent()
	while node != null and not (node is Control and node.clip_contents): node = node.get_parent()
	return (node as Control).get_global_transform_with_canvas() * Rect2(Vector2.ZERO, (node as Control).size)

## Every slot in view against the rows, and no gap: "" or what is wrong.
func _wrong(side: String) -> String:
	var rows: Array = store.rows(side)
	var seen: Dictionary = _seen(side)
	var clip: Rect2 = _clip(side)
	var scroller: RefCounted = store._scrollers[side]
	for at: int in seen:
		var shown: Array = seen[at]
		if at >= rows.size():
			if shown[0] != "" or shown[1] or shown[2]: return "slot %d is past the end but shows %s" % [at, shown]
			continue
		var row: Dictionary = rows[at]
		if shown[0] != STORAGE.amount_text(row) or shown[1] != bool(row.get("worn", false)): return "slot %d shows %s for %s" % [at, shown.slice(0, 3), row]
		if not shown[2] and SELLABLE_IMAGES.handles_item(store._record(row, side)): return "slot %d of %s has no picture" % [at, row.name]
	# Lines the view must hold, from the place of the content alone.
	for line: int in store._lines(side):
		var y: float = (scroller.content.get_global_transform_with_canvas() * Vector2(0.0, store._origin[side].y + PITCH * line)).y
		if y > clip.position.y + 2.0 and y < clip.end.y - 2.0 and not seen.has(line * 4): return "line %d in view is not drawn" % line
	return ""

const SELLABLE_IMAGES = preload("res://scripts/ui/source523_image_assets.gd")

func _middle(side: String) -> Vector2:
	return _clip(side).get_center()

func _drag_by(side: String, step: float, count: int, wrong: Array) -> void:
	var at: Vector2 = _middle(side)
	touch(at, true)
	for index: int in count:
		drag(at + Vector2(0.0, step * float(index + 1)), Vector2(0.0, step))
		# Before the next frame is drawn.
		var problem: String = _wrong(side)
		if not problem.is_empty() and wrong.size() < 5: wrong.append(problem)
		await process_frame
	touch(at + Vector2(0.0, step * float(count)), false)
	await process_frame

func _wheel(side: String, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
	event.pressed = true
	event.position = _middle(side)
	store._list_input(event, side)

## A tap got through: the count keypad, an item in the cart or a question.
func _asked() -> bool: return ui.drop_confirm_is_open() or store.calculator.is_open() or not store.cart.lines.is_empty()

func _stock() -> Array: return [world.inventory.duplicate(), world.warehouse.stacks.duplicate()]

func _lines_by_touch() -> void:
	_supply()
	var before_nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	if not await _open(): return
	evidence["rows"] = [store.rows("bag").size(), store.rows("store").size()]
	check(store.rows("bag").size() >= KINDS and store.rows("store").size() >= KINDS, "many kinds on both sides: %s" % [evidence["rows"]])
	await _scroll_all()
	await _places()
	_drawn_from()
	await _no_line()
	await _finger()
	await _hidden_list()
	await _memory(before_nodes)

func _scroll_all() -> void:
	for side: String in ["bag", "store"]:
		var scroller: RefCounted = store._scrollers[side]
		var lines: int = store._lines(side)
		check(store._drawn[side].size() <= 10 and _wrong(side).is_empty(), "%s: only the lines in view are drawn, complete at once: %d of %d %s" % [side, store._drawn[side].size(), lines, _wrong(side)])
		check(is_equal_approx(scroller.bottom, -(store._origin.store.y + PITCH * float(lines - 1) + STORAGE.ROW_TAIL)), "%s: the end counts every line" % side)
		# Slow and fast drags to the end and back.
		var stock: Array = _stock()
		var wrong: Array = []
		var visited: Dictionary = _seen(side)
		for step: float in [-20.0, -150.0]:
			while scroller.content.position.y > scroller.bottom + 0.5:
				var was: float = scroller.content.position.y
				await _drag_by(side, step, 12, wrong)
				for at: int in _seen(side): visited[at] = true
				if is_equal_approx(was, scroller.content.position.y): break
			check(is_equal_approx(scroller.content.position.y, scroller.bottom) and _seen(side).has(store.rows(side).size() - 1), "%s: %d px drags reach the last row" % [side, int(step)])
			while scroller.content.position.y < scroller.top - 0.5: await _drag_by(side, 300.0, 6, wrong)
			check(is_equal_approx(scroller.content.position.y, scroller.top) and _seen(side).has(0), "%s: and the first again" % side)
		check(wrong.is_empty(), "%s: every line in view was complete in its own event: %s" % [side, wrong])
		check(range(store.rows(side).size()).all(func(at: int) -> bool: return visited.has(at)), "%s: every row was seen" % side)
		# Jumps.
		for place: float in [1.0, 0.0, 0.5, 1.0, 0.3, 0.0]:
			scroller.content.position.y = lerpf(scroller.top, scroller.bottom, place)
			_wheel(side, true)
			_wheel(side, false)
			if not check(_wrong(side).is_empty(), "%s: a jump to %.1f: %s" % [side, place, _wrong(side)]): break
		check(store._drawn[side].size() <= 10, "%s: lines out of view are gone: %d" % [side, store._drawn[side].size()])
		check(_stock() == stock and not _asked(), "%s: no drag moved or asked anything" % side)

func _places() -> void:
	var bag: RefCounted = store._scrollers.bag
	bag.content.position.y = lerpf(bag.top, bag.bottom, 0.5)
	_wheel("bag", true)
	var kept: float = bag.content.position.y
	var seen: Dictionary = _seen("bag")
	var at: int = seen.keys()[4]
	var name: String = str(store.rows("bag")[at].name)
	var count: int = int(world.inventory[name])
	# A part leaves: the same line, a new count at once.
	var line: int = at / 4
	var other: int = store._drawn.bag.keys().filter(func(key: int) -> bool: return key != line)[0]
	var scenes: Array = [store._drawn.bag[line].scene, store._drawn.bag[other].scene]
	world.hud.warehouse_transfer_requested.emit(name, 1, "deposit", "")
	check(_wrong("bag").is_empty() and _wrong("store").is_empty() and _seen("bag")[at][0] == STORAGE.amount_text({"name":name, "count":count - 1}) and is_equal_approx(bag.content.position.y, kept), "a moved unit is counted at once and the list keeps its place: %s %s" % [_wrong("bag"), world.hud.message_label.text])
	check(not is_instance_valid(scenes[0]) or scenes[0].is_queued_for_deletion(), "the line that changed is drawn again")
	check(store._drawn.bag.has(other) and store._drawn.bag[other].scene == scenes[1], "a line that did not change stays")
	# All of it leaves: the rows behind move up.
	await frames(2)
	world.hud.warehouse_transfer_requested.emit(name, count - 1, "deposit", "")
	check(str(store.rows("bag")[at].name) != name and _wrong("bag").is_empty() and is_equal_approx(bag.content.position.y, kept), "a kind that left makes room: " + _wrong("bag"))
	# A refused save.
	await frames(2)
	var next: String = str(store.rows("bag")[at].name)
	var stock: Array = _stock()
	world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	world.hud.warehouse_transfer_requested.emit(next, 1, "deposit", "")
	world.equipment_collections.test_save_writer = Callable()
	store.refresh()
	check(_stock() == stock and _wrong("bag").is_empty() and _wrong("store").is_empty(), "after a refused save the old counts stand: " + str(world.hud.message_label.text))
	# A lock set meanwhile is asked at the move.
	world._set_item_locked(next, true)
	world.hud.warehouse_transfer_requested.emit(next, 1, "deposit", "")
	check(_stock() == stock and str(world.hud.message_label.text).contains("잠긴"), "a locked item stays: " + str(world.hud.message_label.text))
	world._set_item_locked(next, false)
	# Shorter while at the end: the list is pulled back to its new end.
	bag.content.position.y = bag.bottom
	_wheel("bag", true)
	var gone: Array = store.rows("bag").filter(func(row: Dictionary) -> bool: return str(row.get("instance_id", "")).is_empty()).slice(-40).map(func(row: Dictionary) -> Array: return [row.name, row.count])
	for entry: Array in gone: world.inventory.erase(entry[0])
	world.mark_ownership_changed()
	store.refresh()
	check(is_equal_approx(bag.content.position.y, bag.bottom) and _seen("bag").has(store.rows("bag").size() - 1) and _wrong("bag").is_empty(), "a shorter list stands at its new end: " + _wrong("bag"))
	for entry: Array in gone: world.inventory[entry[0]] = entry[1]
	world.mark_ownership_changed()
	store.refresh()
	check(_wrong("bag").is_empty(), "a longer one again: " + _wrong("bag"))
	# Tab changes: this side from its top, the other stays.
	var side_store: RefCounted = store._scrollers.store
	side_store.content.position.y = lerpf(side_store.top, side_store.bottom, 0.4)
	_wheel("store", true)
	var place: float = side_store.content.position.y
	for tab: String in ["equip", "consume", "etc", "all"]:
		await _hit(_button_for(store._scene, "_set_tab", ["bag", tab]), "소지품 " + tab)
		check(store.tab("bag") == tab and is_equal_approx(bag.content.position.y, bag.top) and _wrong("bag").is_empty() and is_equal_approx(side_store.content.position.y, place) and _wrong("store").is_empty(), "tab %s: %d rows from the top, the warehouse side stays: %s%s" % [tab, store.rows("bag").size(), _wrong("bag"), _wrong("store")])
	# Everything worn is marked, wherever it stands.
	var worn: Array = range(store.rows("bag").size()).filter(func(index: int) -> bool: return store.rows("bag")[index].get("worn", false))
	var marked: Array = []
	for index: int in worn:
		bag.content.position.y = clampf(bag.top - PITCH * float(index / 4), bag.bottom, bag.top)
		store._ensure_lines("bag")
		if _seen("bag").get(index, ["", false])[1]: marked.append(index)
	check(worn.size() == 1 and marked == worn, "worn gear has its mark: %s of %s" % [marked, worn])
	evidence["worn"] = worn.size()

## A line draws its row and the row's record, nothing else: any of it changed
## draws the line again, the same values do not.
func _drawn_from() -> void:
	store._set_tab("bag", "all")
	var gear: int = -1
	for index: int in store.rows("bag").size():
		var row: Dictionary = store.rows("bag")[index]
		if not str(row.instance_id).is_empty() and int(world.item_instances[row.instance_id].get("record", {}).get("source_item_class_id", 0)) == BOOTS and not row.worn: gear = index; break
	if not check(gear >= 0, "a pair of boots that is not worn"): return
	var bag: RefCounted = store._scrollers.bag
	@warning_ignore("integer_division")
	var line: int = gear / 4
	bag.content.position.y = clampf(bag.top - PITCH * float(line), bag.bottom, bag.top)
	store._ensure_lines("bag")
	var id: String = str(store.rows("bag")[gear].instance_id)
	var reference: String = STORAGE.reference_of(store.rows("bag")[gear])
	var entry: Dictionary = world.item_instances[id]
	var record: Dictionary = entry.record
	var stack: int = range(line * 4, line * 4 + 4).filter(func(at: int) -> bool: return at < store.rows("bag").size() and str(store.rows("bag")[at].instance_id).is_empty()).front() if range(line * 4, line * 4 + 4).any(func(at: int) -> bool: return at < store.rows("bag").size() and str(store.rows("bag")[at].instance_id).is_empty()) else -1
	var changes: Dictionary = {
		"enhancement":[func() -> void: entry["level"] = 3, func() -> void: entry["level"] = 0],
		# Records are locked: a changed one replaces the old.
		"bless":[func() -> void: entry["record"] = record.merged({"source_bless_code_id":2}, true), func() -> void: entry["record"] = record],
		"time limit":[func() -> void: entry["record"] = record.merged({"source_expire_minutes":10}, true), func() -> void: entry["record"] = record],
		"worn":[func() -> void: world._on_inventory_item_activated(reference), Callable()],
	}
	if stack >= 0:
		var name: String = str(store.rows("bag")[stack].name)
		changes["count"] = [func() -> void: world.inventory[name] += 7, func() -> void: world.inventory[name] -= 7]
	for what: String in changes:
		store.refresh()
		var scene: Node = store._drawn.bag[line].scene
		store.refresh()
		check(store._drawn.bag[line].scene == scene, "%s: nothing changed, the line stays" % what)
		(changes[what][0] as Callable).call()
		store.refresh()
		check(store._drawn.bag[line].scene != scene and _wrong("bag").is_empty(), "%s changed: the line is drawn again: %s" % [what, _wrong("bag")])
		if (changes[what][1] as Callable).is_valid(): (changes[what][1] as Callable).call()
	evidence["drawn from"] = changes.keys()

## A line that cannot be built.
func _no_line() -> void:
	store._set_tab("bag", "all")
	await frames(2)
	var bag: RefCounted = store._scrollers.bag
	var rows: Array = store.rows("bag")
	var lines: Dictionary = store._drawn.bag.duplicate()
	var tree: RefCounted = store._tree
	var name: String = str(rows.slice(0, 16).filter(func(row: Dictionary) -> bool: return str(row.instance_id).is_empty())[0].name)
	store._tree = BrokenTree.new()
	world.inventory[name] += 1
	var result: Dictionary = store.refresh()
	check(not result.get("ok", true) and store.last_result.get("code") == "broken" and store.rows("bag") == rows and store._drawn.bag == lines, "a refresh that fails leaves rows and lines as they were: %s" % [result])
	result = store._set_tab("bag", "equip")
	check(not result.get("ok", true) and store.tab("bag") == "all" and store.rows("bag") == rows and store._drawn.bag == lines, "so does a tab change")
	bag.content.position.y = bag.bottom
	_wheel("bag", true)
	check(not store.last_result.get("ok", true) and store._drawn.bag.is_empty(), "a scroll reports what it could not draw: %s" % [store.last_result])
	store._tree = tree
	_wheel("bag", true)
	check(_wrong("bag").is_empty(), "and draws it with the next event: " + _wrong("bag"))
	world.inventory[name] -= 1
	store.refresh()

class BrokenTree extends RefCounted:
	func scene_of(_member: String, _spec: Dictionary, _out: Dictionary, _reads: Dictionary = {}) -> Dictionary: return {"ok":false, "code":"broken"}

func _finger() -> void:
	store._set_tab("bag", "all")
	await frames(2)
	var stock: Array = _stock()
	var bag: RefCounted = store._scrollers.bag
	var seen: Dictionary = _seen("bag")
	var at: Vector2 = seen[4][3].get_center()
	# Dragged far away: the pressed line stays until the finger is up.
	touch(at, true)
	await process_frame
	var pressed: Node = store._drawn.bag[1].scene
	for step: int in 20:
		drag(at + Vector2(0.0, -60.0 * float(step + 1)), Vector2(0.0, -60.0))
		if step % 4 == 0: await process_frame
	check(is_instance_valid(pressed) and not pressed.is_queued_for_deletion() and not _seen("bag").has(4) and _wrong("bag").is_empty(), "the line under the finger lives while it is dragged out of view")
	touch(at + Vector2(0.0, -1200.0), false)
	await frames(2)
	check(not is_instance_valid(pressed) and _stock() == stock and not _asked(), "and is gone when the finger is up; nothing was asked")
	bag.content.position.y = bag.top
	store._ensure_lines("bag")
	await frames(2)
	# Rows change between press and release.
	var first: String = str(store.rows("bag")[4].name)
	var under: Vector2 = _seen("bag")[4][3].get_center()
	touch(under, true)
	await process_frame
	var count: int = int(world.inventory.get(first, 0))
	world.inventory.erase(first)
	world.mark_ownership_changed()
	store.refresh()
	check(str(store.rows("bag")[4].name) != first, "another item stands there now")
	touch(under, false)
	await frames(4)
	check(not _asked(), "a tap begun on the item before asks nothing about the new one")
	world.inventory[first] = count
	world.mark_ownership_changed()
	store.refresh()
	# The tab changes between press and release: another item, the same place.
	for tab: String in ["equip", "all"]:
		touch(under, true)
		await process_frame
		store._set_tab("bag", tab)
		check(_seen("bag").has(4) or store.rows("bag").size() <= 4, "a line stands there in tab " + tab)
		touch(under, false)
		await frames(4)
		check(not _asked() and _wrong("bag").is_empty(), "a tap begun before tab %s asks nothing" % tab)
	# The same with the mouse.
	for down: bool in [true, false]:
		if not down:
			world.inventory.erase(first)
			world.mark_ownership_changed()
			store.refresh()
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = under
		event.global_position = under
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await frames(3)
	check(not _asked(), "nor with the mouse")
	world.inventory[first] = count
	world.mark_ownership_changed()
	store.refresh()
	# A refresh that changes nothing under the finger keeps the tap.
	touch(under, true)
	await process_frame
	store.refresh()
	touch(under, false)
	await frames(4)
	check(_asked(), "an unchanged line keeps its tap: " + str(world.hud.message_label.text))
	store.calculator.cancel()
	await frames(2)
	# Tab change and close while a finger drags.
	touch(at, true)
	drag(at + Vector2(0.0, -40.0), Vector2(0.0, -40.0))
	store._set_tab("bag", "equip")
	drag(at + Vector2(0.0, -80.0), Vector2(0.0, -40.0))
	check(_wrong("bag").is_empty(), "a tab change under a drag: " + _wrong("bag"))
	touch(at, false)
	await frames(2)
	store._set_tab("bag", "all")
	touch(at, true)
	drag(at + Vector2(0.0, -40.0), Vector2(0.0, -40.0))
	store._close_requested()
	drag(at + Vector2(0.0, -80.0), Vector2(0.0, -40.0))
	touch(at, false)
	await frames(3)
	check(not store.is_open() and not _asked() and _stock() == stock, "closing under a drag")

## The TWILIGHT list behind the original window.
func _hidden_list() -> void:
	if not await _open(): return
	var view: Control = world.hud.transaction_view
	check(not view.is_visible_in_tree() and view.entries.is_empty(), "the list behind the window is not filled: %d" % view.entries.size())
	world.inventory[str(store.rows("bag")[0].name)] += 1
	world.mark_ownership_changed()
	world.hud.workspace.show()
	await frames(2)
	var expected: Array = view.rows_for(true).map(func(row: Dictionary) -> Array: return [row.name, row.count, row.instance_id])
	check(view.is_visible_in_tree() and view.entries.map(func(row: Dictionary) -> Array: return [row.name, row.count, row.instance_id]) == expected and view.listing.item_count == expected.size() and view.selected_index == 0 and not view.action.disabled, "shown while the window is open, it is complete: %d of %d" % [view.entries.size(), expected.size()])
	world.hud.workspace.hide()
	store._close_requested()
	await frames(3)

func _memory(before_nodes: int) -> void:
	await frames(5)
	var nodes: Array = []
	var bytes: Array = []
	for turn: int in 11:
		if not await _open(): return
		if turn == 0: evidence["nodes while open"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - before_nodes
		store._close_requested()
		await frames(5)
		check(store._drawn.bag.is_empty() and store._drawn.store.is_empty() and store.rows("bag").is_empty() and store._last_out.is_empty() and store._whole.bag.is_empty() and store.cart.lines.is_empty() and not is_instance_valid(store.cart.scene) and store.cart.records.is_empty() and store.cart._tree == null, "closed: no line, no row, no cart is kept")
		nodes.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		bytes.append(OS.get_static_memory_usage())
	evidence["nodes after closing"] = [nodes[0] - before_nodes, nodes[10] - before_nodes]
	evidence["bytes over ten openings"] = bytes[10] - bytes[0]
	check(nodes[10] <= nodes[0], "ten more openings leave no node: %s" % [nodes])
