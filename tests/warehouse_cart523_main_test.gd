extends "res://tests/shop_points523_main_test.gd"
## The warehouse's original cart (UI audit 2026-12, trade-15): actual Main with
## the 523 pack at 2000x897, by touch. Tapped 소지품 items wait in the cart and
## 모두 맡기기 stores them, tapped 창고 items are taken out by 모두 찾기; a cart
## moves one way only ("찾기 모드로 변경되었습니다."), 1 / 10 / 100 / 직접 입력
## change the count of the item put in last, worn and locked items are refused
## before they get in, whole rows go in one save, 일괄 보관 / 일괄 찾기 keep the
## tab move with its question. `--shots=<absolute dir>` keeps pictures (GL only).
const BACK := preload("res://scripts/ui/back_key.gd")
const GEAR := 230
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
		await _cart_by_touch()
		pack_ran = true
	print("WAREHOUSE_CART_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "the warehouse cart by touch")))
	world.queue_free()
	await frames()
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _press(suffix: String, root_node: Node2D = null, paths: Dictionary = {}) -> bool:
	var scene: Node2D = root_node if root_node != null else store.cart.scene
	var located: Dictionary = TREE.locate(scene, paths if not paths.is_empty() else store.cart.out, suffix)
	if not check(located.get("ok", false), "authored button " + suffix): return false
	var node: Node = located.player.source_nodes[located.offset]
	if not await _hit(node.get_meta("source_button")._input_area, suffix): return false
	await frames(3)
	return true

func _tap_row(side: String, name: String, id: String = "") -> bool:
	var rows: Array = store.rows(side)
	for index: int in rows.size():
		if str(rows[index].name) != name or not id.is_empty() and str(rows[index].get("instance_id", "")) != id: continue
		for scroller: Variant in store._scrollers.values(): scroller.moved = 0.0
		if not await _hit(_button_for(store._scene, "_slot_pressed", [side, index]), "%s row %s" % [side, name]): return false
		await frames(3)
		return true
	return check(false, "%s lists %s" % [side, name])

func _keypad(digits: String) -> bool:
	if not check(store.calculator.is_open(), "the count keypad opens: " + str(world.hud.message_label.text)): return false
	for digit: String in digits:
		if not await _hit(_calc_button(store.calculator, "Btn_Max" if digit == "M" else "Nd_Keypad/Btn_No_" + digit), "digit " + digit): return false
	if not await _hit(_calc_button(store.calculator, "Btn_Select"), "keypad 확인"): return false
	await frames(3)
	return true

func _quantities() -> Array:
	return store.cart.lines.map(func(line: Dictionary) -> Array: return [line.name, int(line.quantity)])

func _label(node_offset: int) -> String:
	return str(store.cart.scene.project_player([store.cart.CART_NODE]).player.source_nodes[node_offset].get_meta("source_text").original_options.text)

func _title() -> String:
	var located: Dictionary = TREE.locate(store._scene, store._last_out, "Nd_TopMenu/Label_Title")
	return str(located.player.source_nodes[located.offset].get_meta("source_text").original_options.text)

func _ring(side: String, name: String) -> bool:
	for index: int in store.rows(side).size():
		if str(store.rows(side)[index].name) != name: continue
		@warning_ignore("integer_division")
		var drawn: Dictionary = store._drawn[side][index / 4]
		var found: Dictionary = TREE.locate(drawn.scene, drawn.out, "Nd_Slot/Slot_%d/Sp_Select" % (index % 4 + 1))
		return found.get("ok", false) and (found.player.source_nodes[found.offset] as CanvasItem).visible
	return false

## Units of every item on both sides, and every physical ID with its amount: a
## unit that is lost or exists twice changes one of them.
func _owned_units() -> Array:
	var sum: Dictionary = {}
	for side: Dictionary in [world.inventory, world.warehouse.stacks]:
		for name: String in side:
			if int(side[name]) != 0: sum[name] = int(sum.get(name, 0)) + int(side[name])
	var units: Dictionary = {}
	var twice: int = 0
	for side: Dictionary in [world.item_instances, world.warehouse.instances]:
		for id: String in side:
			var name: String = str(side[id].get("name", ""))
			units[name] = int(units.get(name, 0)) + int(side[id].get(STACK.QUANTITY, 1))
	for id: String in world.item_instances: twice += int(world.warehouse.instances.has(id))
	sum.sort()
	units.sort()
	return [sum, units, twice]

func _sides(name: String) -> Array:
	return [int(world.inventory.get(name, 0)), int(world.warehouse.stacks.get(name, 0))]

func _message() -> String: return str(world.hud.message_label.text)

func _move(label: String) -> int:
	# Every write of the save file is counted, the refused ones of a caller's
	# own writer too.
	var writes: Array = [0]
	var given: Callable = world.equipment_collections.test_save_writer
	await _save_worker()
	world.equipment_collections.test_save_writer = func(path: String, data: Dictionary) -> Error:
		writes[0] += 1
		return given.call(path, data) if given.is_valid() else _write(path, data)
	await _hit(_button_for(store._scene, "_cart_move", []), label)
	var made: int = writes[0]
	world.equipment_collections.test_save_writer = Callable()
	await frames(6)
	return made

func _write(path: String, data: Dictionary) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return ERR_CANT_CREATE
	file.store_string(JSON.stringify(data))
	file.close()
	return OK

## Three name-only stacks of original storable items and three physical ones.
func _supplies() -> Array:
	var plain: Array = []
	var native: Array = []
	for id: int in range(233, 900):
		if plain.size() == 3 and native.size() == 3: break
		var record: Dictionary = world.source_item_definition(id).get("native_record", {})
		var key: String = str(record.get("name", ""))
		if key.is_empty() or world.inventory.has(key) or world._needs_physical_item(record) or world.CURRENT523_DEFINITION_ROWS.row("ItemClass", id).get("IsStorable") != true: continue
		if world._catalog_item_from_source_id(str(record.get("sourceId", ""))).is_empty():
			world.catalog_db["아이템"].append(record)
			world._index_catalog_item_sources()
		if not str(world._warehouse_refusal(key, "deposit", "")).is_empty(): continue
		if world.carried_weight.unit(key, world.item_weight_index) > world.carried_weight.scale: continue
		if native.size() < 3:
			if SUPPLY.commit(world, [{"item_class_id":id, "amount":250, "bless_raw":1, "enchant":0}], {"kind":"warehouse_cart_test"}) and world.item_instances.values().any(func(entry: Dictionary) -> bool: return entry.get("name") == key and entry.has(STACK.RECEIPT)): native.append(key)
			continue
		world.inventory[key] = 250
		plain.append(key)
	world.mark_ownership_changed()
	return [plain, native]

func _cart_by_touch() -> void:
	# As in the game: a fold of stored stacks asks for a later save. A headless
	# run would write it at once and add to the counted saves.
	world.deferred_save_enabled = true
	var supplies: Array = _supplies()
	evidence["items"] = supplies
	if not check(supplies[0].size() == 3 and supplies[1].size() == 3, "three name-only and three physical stacks: %s, %s" % [supplies, _message()]): return
	var a: String = supplies[0][0]
	var b: String = supplies[0][1]
	var c: String = supplies[0][2]
	world._update_hud()
	world.hud.open_warehouse()
	await frames(6)
	store = ui.storage_window()
	if not check(store != null and store.is_open() and store._cart_ready and store.cart.shown(), "the warehouse opens with its cart: " + str(store.last_result)): return
	await shot("empty_deposit")
	check(_title() == "맡기기", "it opens in 맡기기: " + _title())
	# An empty cart.
	await _press("Nd_SaleButton/Btn_10")
	check(store.cart.lines.is_empty() and _message().contains("먼저"), "a count without an item says so")
	var start: Array = _owned_units()
	check(await _move("모두 맡기기, empty") == 0 and _message().contains("일괄 보관") and _owned_units() == start, "an empty cart moves nothing and names 일괄 보관: " + _message())
	# Counts.
	var before: Array = [world.inventory.duplicate(), world.warehouse.stacks.duplicate()]
	var weight: String = _label(store.cart.PERCENT)
	if not await _tap_row("bag", a): return
	await shot("keypad")
	if not await _keypad("5"): return
	check(_quantities() == [[a, 5]] and _ring("bag", a), "five wait in the cart, the slot is marked: %s" % [_quantities()])
	await _press("Nd_SaleButton/Btn_1")
	await _press("Nd_SaleButton/Btn_10")
	await _press("Nd_SaleButton/Btn_100")
	check(_quantities() == [[a, 116]], "1, 10 and 100 add: %s" % [_quantities()])
	await _press("Nd_SaleButton/Btn_Self")
	await _keypad("120")
	check(_quantities() == [[a, 120]], "직접 입력 takes 120: %s" % [_quantities()])
	await _press("Nd_SaleButton/Btn_Self")
	await _keypad("M")
	check(_quantities() == [[a, 250]], "and the whole stack: %s" % [_quantities()])
	await _press("Nd_SaleButton/Btn_100")
	check(_quantities() == [[a, 250]] and _message().contains("250"), "no more than owned: " + _message())
	if not await _tap_row("bag", b) or not await _keypad("M"): return
	if not await _tap_row("bag", c) or not await _keypad("30"): return
	var piece: String = ""
	for row: Dictionary in store.rows("bag"):
		if int(row.count) == 1 and not str(row.get("instance_id", "")).is_empty() and not row.get("worn", false) and str(world._warehouse_refusal(str(row.name), "deposit", str(row.instance_id))).is_empty(): piece = str(row.name); break
	if not piece.is_empty():
		await _tap_row("bag", piece)
		check(not store.calculator.is_open() and _quantities().has([piece, 1]), "a single piece goes in at once: %s" % [_quantities()])
	check([world.inventory, world.warehouse.stacks] == before, "nothing has moved yet")
	evidence["weight"] = [weight, _label(store.cart.PERCENT)]
	await shot("deposit")
	# Back key and the keypad.
	var filled: int = store.cart.lines.size()
	await _press("Nd_SaleButton/Btn_Self")
	if store.calculator.is_open():
		BACK.step(world.hud)
		await frames(3)
	check(not store.calculator.is_open() and store.is_open() and store.cart.lines.size() == filled, "the back key closes the keypad only")
	# A cart slot takes its item out.
	await _hit(_button_for(store.cart.scene, "_cart_removed", [b, ""]), "cart slot")
	await frames(3)
	check(not _quantities().has([b, 250]) and not _ring("bag", b), "a tapped cart slot is out again: %s" % [_quantities()])
	if not await _tap_row("bag", b) or not await _keypad("M"): return
	var saves: int = await _move("모두 맡기기")
	evidence["writes, name-only cart"] = saves
	check([_sides(a), _sides(b), _sides(c)] == [[0, 250], [0, 250], [220, 30]], "모두 맡기기 stores exactly the cart: %s, %s" % [[_sides(a), _sides(b), _sides(c)], _message()])
	check(store.cart.lines.is_empty() and store.is_open() and saves == 1, "the cart is empty after one save: %d" % saves)
	check(_owned_units() == start, "nothing is lost or doubled")
	# 찾기.
	if not await _tap_row("bag", c) or not await _keypad("3"): return
	if not await _tap_row("store", a) or not await _keypad("7"): return
	check(store.cart.side == "store" and _quantities() == [[a, 7]] and _title() == "찾기" and _message().strip_edges() == "찾기 모드로 변경되었습니다.", "a 창고 item turns the cart: %s, %s" % [_quantities(), _message()])
	check(_ring("store", a) and not _ring("bag", c), "only the 창고 slot is marked")
	await shot("withdraw")
	await _move("모두 찾기")
	check(_sides(a) == [7, 243] and _title() == "찾기" and _owned_units() == start, "모두 찾기 takes seven back and the mode stays: %s" % [_sides(a)])
	var result: String = _message()
	store._cart_moved_at = Time.get_ticks_msec()
	check(result.contains("창고 찾기 완료") and await _move("second tap of a double tap") == 0 and _message() == result, "a double tap keeps the result on the screen: %s / %s" % [result, _message()])
	store._cart_moved_at = -10000
	check(await _move("모두 찾기, empty") == 0 and _message().contains("일괄 찾기"), "an empty cart names 일괄 찾기: " + _message())
	await shot("empty_withdraw")
	await _refusals(a, c)
	await _failures(supplies[1])
	await _pages(a)

## One bad entry when the button is pressed: it is named and nothing moves.
func _refusals(a: String, c: String) -> void:
	world._set_item_locked(c, true)
	await frames(3)
	if check(world._item_locked(c, ""), "the item is locked"):
		await _tap_row("bag", c)
		check(not store.calculator.is_open() and store.cart.index_of(c, "") < 0 and _message().contains("잠긴"), "a locked item is refused before the cart: " + _message())
		await shot("refused")
	world._set_item_locked(c, false)
	if not await _tap_row("bag", a) or not await _keypad("M") or not await _tap_row("bag", c) or not await _keypad("M"): return
	var ledger: Array = _owned_units()
	world._set_item_locked(c, true)
	check(await _move("모두 맡기기 with a locked entry") == 0 and _message().contains("잠긴") and _message().contains("아무것도") and _owned_units() == ledger and _sides(a)[0] == 7, "locked meanwhile: named, nothing moves: " + _message())
	check(store.cart.lines.size() == 2, "the cart is kept")
	await shot("refused_cart")
	world._set_item_locked(c, false)
	var limit: int = int(world.warehouse.stacks.get(c, 0))
	world.warehouse.stacks[c] = world.warehouse.MAX_STORED
	check(await _move("모두 맡기기 over the limit") == 0 and _message().contains("한도") and _sides(a)[0] == 7, "the warehouse's own limit: " + _message())
	world.warehouse.stacks[c] = limit
	# 찾기 over the weight limit.
	world.warehouse.stacks[a] = 1000000
	store.refresh()
	await frames(3)
	if await _tap_row("store", a) and await _keypad("M"):
		check(await _move("모두 찾기 over the weight") == 0 and _message().contains("무게") and _sides(a)[0] == 7, "more than the bag carries: " + _message())
	world.warehouse.stacks[a] = 243
	store.refresh()
	await frames(3)
	if not await _tap_row("bag", a) or not await _keypad("M") or not await _tap_row("bag", c) or not await _keypad("M"): return
	check(await _move("모두 맡기기") == 1 and _sides(a)[0] == 0 and _sides(c)[0] == 0 and _owned_units() == ledger, "and with all of it right again it moves: " + _message())
	# AUTO used one of a staged stack: what is left of it moves, nothing is refused.
	if not await _tap_row("store", c) or not await _keypad("5"): return
	await _move("모두 찾기, five")
	if not await _tap_row("bag", c) or not await _keypad("M"): return
	var stored: int = _sides(c)[1]
	world.inventory[c] = 4
	world.mark_ownership_changed()
	check(await _move("모두 맡기기 with a used item") == 1 and _sides(c) == [0, stored + 4], "one used meanwhile, four are stored: %s, %s" % [_sides(c), _message()])
	world.warehouse.stacks[c] += 1
	store.refresh()
	await frames(3)

## Parts of physical stacks are one save each: a save that fails at the first,
## a middle and the last step.
func _failures(names: Array) -> void:
	store._set_tab("bag", "all")
	await frames(3)
	var whole: String = names[0]
	var parts: Array = [names[1], names[2]]
	for step: int in [1, 2, 3]:
		store.cart.clear()
		store._cart_changed()
		if not await _tap_row("bag", whole) or not await _keypad("M"): return
		for name: String in parts:
			if not await _tap_row("bag", name) or not await _keypad("30"): return
		var ledger: Array = _owned_units()
		var held: Array = names.map(_sides)
		var asked: Array = store.cart.lines.map(func(line: Dictionary) -> Array: return [line.name, int(line.quantity)])
		await _save_worker()
		var calls: Array = [0]
		world.equipment_collections.test_save_writer = func(path: String, data: Dictionary) -> Error:
			calls[0] += 1
			if calls[0] >= step: return ERR_CANT_CREATE
			return _write(path, data)
		await _move("모두 맡기기, save %d fails" % step)
		evidence["fail %d" % step] = [names.map(_sides), _quantities(), _message(), calls[0]]
		check(_owned_units() == ledger, "save %d fails: nothing is lost or doubled: %s" % [step, _message()])
		var moved: Array = []
		for index: int in names.size():
			if _sides(names[index]) != held[index]: moved.append(names[index])
		check(moved == [whole, parts[0], parts[1]].slice(0, step - 1), "save %d fails: exactly the rows before it moved: %s" % [step, moved])
		check(_quantities() == asked.slice(step - 1) and _message().contains("옮기지 못함") and _message().contains("%d개 항목 완료" % (step - 1)), "save %d fails: the rest stays in the cart and is named: %s / %s" % [step, _quantities(), _message()])
		if step == 2: await shot("failed")
		check(world.patch523_owner_state_problem.is_empty(), "the unchanged file locks nothing")
		# The refused save's own pause.
		await create_timer(float(STACK.REFUSED_SAVE_PAUSE_MS) / 1000.0 + 0.3).timeout
		var saves: int = await _move("모두 맡기기 again")
		evidence["writes, rest of step %d" % step] = saves
		check(saves == 4 - step, "one save for the whole rows and one for each part: %d" % saves)
		check(store.cart.lines.is_empty() and _owned_units() == ledger, "the kept rest moves afterwards in %d saves: %s" % [saves, _message()])
		if step == 3: break
		# Bring the whole stack back for the next round.
		if not await _tap_row("store", whole) or not await _keypad("M"): return
		await _move("모두 찾기")
		check(_sides(whole)[1] == 0 and _owned_units() == ledger, "the stack is back: %s" % [_sides(whole)])
	# What a restart would load.
	var final: Array = _owned_units()
	await _save_worker()
	check(world._save_game(true) == OK, "save")
	world.hud._close_workspace()
	world._load_game(true)
	await frames(8)
	check(_owned_units()[0] == final[0] and _owned_units()[2] == 0, "a reload holds every unit once")
	world.hud.open_warehouse()
	await frames(6)
	store = ui.storage_window()

func _pages(a: String) -> void:
	var filled: int = 0
	for index: int in store.rows("bag").size():
		var row: Dictionary = store.rows("bag")[index]
		if filled == 7: break
		if row.get("worn", false) or not str(world._warehouse_refusal(str(row.name), "deposit", str(row.get("instance_id", "")))).is_empty(): continue
		store._cart_staged(1, "bag", row, int(row.get("count", 1)), store._cart_ticket)
		filled += 1
	evidence["filled"] = filled
	if check(filled > 5, "more than one page of items: %d" % filled):
		check(store.cart.page == 1, "the sixth item is on the second page")
		var list: Node2D = store.cart.scene.project_player([store.cart.CART_NODE]).player.source_nodes[store.cart.LIST]
		var size: Array = list.get_meta("source_size")
		var area: Control = _button_for(store.cart.scene, "_cart_removed", [store.cart.lines[5].name, store.cart.lines[5].id])
		var middle: Vector2 = center(area)
		touch(middle, true)
		for step: int in 5:
			drag(middle + Vector2(16.0 * float(step + 1), 0.0), Vector2(16.0, 0.0))
			await process_frame
		touch(middle + Vector2(80.0, 0.0), false)
		await frames(3)
		check(store.cart.page == 0 and store.cart.lines.size() == filled, "a sideways drag turns the page and removes nothing: %d, %d, %s" % [store.cart.page, store.cart.lines.size(), size])
		await shot("pages")
	# The tab move keeps its question.
	var ledger: Array = [world.inventory.duplicate(), world.warehouse.stacks.duplicate()]
	await _press("Btn_BatchStorage")
	if check(is_instance_valid(_dialog()), "일괄 보관 asks"):
		await shot("batch_question")
		await _hit(_dialog().cancel_button, "취소")
		await frames(3)
	check([world.inventory, world.warehouse.stacks] == ledger, "취소 moves nothing")
	# Closing with a filled cart.
	BACK.step(world.hud)
	await frames(3)
	if store.is_open(): store._close_requested()
	await frames(3)
	check(not store.is_open() and store.cart.lines.is_empty() and [world.inventory, world.warehouse.stacks] == ledger and a != "", "closing drops the cart and moves nothing")
