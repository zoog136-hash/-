extends "res://tests/item_sell_touch_main_test.gd"
## Run with --script res://tests/original_trade_actions_main_audit.gd in an
## empty XDG_DATA_HOME configured with UI49, verified 523 tables and Aden Land
## 4 play (Giran), with TWILIGHT_PLACED_NPC_QA=1. Opens the existing service
## as setup. All actions inside each service use raw viewport touches.
const TOWN := preload("res://scripts/npc/source523_town_npcs.gd")
const BUYER := "m523npc:24762"
const KEEPER := "m523npc:144"
const BOOTS := 230
const UNSALEABLE_SCROLL := 6401
var ui: Node

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.pressed = pressed
	event.position = root.get_final_transform() * at
	root.push_input(event, false)

func drag(at: Vector2, relative: Vector2) -> void:
	var transform: Transform2D = root.get_final_transform()
	var event := InputEventScreenDrag.new()
	event.index = 0
	event.position = transform * at
	event.relative = transform.basis_xform(relative)
	event.screen_relative = event.relative
	root.push_input(event, false)

func run() -> void:
	if OS.get_environment("TWILIGHT_PLACED_NPC_QA") != "1" or OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json"):
		printerr("ORIGINAL_TRADE_ACTIONS requires a new isolated original-pack profile")
		quit(2)
		return
	root.size = Vector2i(960, 432)
	Engine.max_fps = 60
	preload("res://scripts/boot/build_flags.gd").release_screens_preview = true
	if await _enter_main():
		await _exercise_trade()
	if is_instance_valid(world): world.queue_free()
	await frames()
	print("ORIGINAL_TRADE_ACTIONS_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence}))
	quit(0 if failures.is_empty() else 1)

func _enter_main() -> bool:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	if not check(QA.enter_game(world, "기사"), "normal Main entry"): return false
	await QA.wait_for_aden_source(self, world)
	await frames(10)
	ui = world.hud.original_main_ui_controller
	world.background_transactions_enabled = true
	world.background_save_enabled = true
	print("ORIGINAL_TRADE_VIEWPORT ", JSON.stringify({"window_px": str(root.size), "viewport": str(root.get_visible_rect().size), "touch_transform": str(root.get_final_transform())}))
	return check(world.current523_aden_source_active() and SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA and is_instance_valid(ui), "verified original map, definitions and UI on Main")

func _open_trade() -> bool:
	var npc: Dictionary = TOWN.record(world, BUYER)
	if not check(npc.get("placement_policy") == TOWN.PLACEMENT and "buyback" in npc.get("source523_actions", []), "placed original Aden merchant with BuyList"): return false
	world.hud.open_npc_shop(BUYER)
	await frames()
	return check(ui.store_window_is_open() and ui._store_window.sells() and await SALE_REVIEW.bag_ready(self, ui._store_window), "starts in the authored merchant window")

func _open_storage() -> bool:
	var npc: Dictionary = TOWN.record(world, KEEPER)
	if not check(npc.get("placement_policy") == TOWN.PLACEMENT and "warehouse" in npc.get("source523_actions", []), "placed original warehouse keeper"): return false
	world.hud.open_warehouse()
	await frames()
	return check(ui.storage_window_is_open(), "starts in the authored warehouse")

func _exact_bag_index(window: RefCounted, item: String, id: String) -> int:
	var rows: Array = window.bag_rows()
	for index: int in rows.size():
		if rows[index].name == item and rows[index].instance_id == id: return index
	return -1

func _trade_tab(window: RefCounted, tab: String) -> bool:
	if not await _hit(_button_for(window._scene, "_set_tab", [tab]), "merchant " + tab + " tab"): return false
	return check(window._tab == tab, "merchant tab changed to " + tab)

func _storage_tab(window: RefCounted, side: String, tab: String) -> bool:
	if not await _hit(_button_for(window._scene, "_set_tab", [side, tab]), "warehouse " + side + " " + tab + " tab"): return false
	return check(window.tab(side) == tab, "warehouse " + side + " tab changed to " + tab)

func _sell_from_slot(window: RefCounted, item: String, id: String, qty: int, maximum: int = -1, repeat: bool = false) -> bool:
	var index: int = _exact_bag_index(window, item, id)
	if not check(index >= 0, "merchant exposes selected bag row / " + item + " / " + ("legacy" if id.is_empty() else id)): return false
	if not await _hit(await _bag_slot(window, index), "merchant owned slot " + item): return false
	var calc: RefCounted = window.calculator
	if window.sell_list.index_of(item, id) >= 0 and not calc.is_open():
		if not check(qty in [1, -1] and maximum in [1, -1], "one piece goes straight on the sale list"): return false
		await SALE_REVIEW.confirm_sale(self, world.hud)
		await frames()
		return true
	if not check(calc.is_open(), "merchant quantity window visibly opens / " + world.hud.message_label.text): return false
	if maximum >= 0: check(calc.maximum == maximum, "merchant quantity bounded by the selected row")
	var target: String = "Btn_Max" if qty < 0 else "Nd_Keypad/Btn_No_" + str(qty)
	if not await _hit(_calc_button(calc, target), "merchant quantity key " + target): return false
	if not check(calc.value == (calc.maximum if qty < 0 else qty), "merchant quantity shown matches the touched key"): return false
	var confirm: Control = _calc_button(calc, "Btn_Select")
	var point: Vector2 = center(confirm)
	if not await _hit(confirm, "merchant confirm"): return false
	if repeat: await tap(point)
	await SALE_REVIEW.confirm_sale(self, world.hud)
	await frames()
	return check(not calc.is_open(), "merchant confirmation closes the keypad")

func _warehouse_pop_up(side: String, reference: String, qty: int, edit_max: bool = false) -> bool:
	var store: RefCounted = ui.storage_window()
	if not await _hit(_slot(store, side, reference), "warehouse " + side + " grid row " + reference): return false
	var popup: RefCounted = ui.drop_confirm_popup()
	if not check(popup != null and popup.is_open(), "warehouse opens quantity/confirmation / " + world.hud.message_label.text): return false
	if popup.stage == "keypad":
		if edit_max and not await _hit(_popup_button(popup, "Btn_Max"), "warehouse preset maximum"): return false
		var target: String = "Btn_Max" if qty < 0 else "Btn_No_" + str(qty)
		if not await _hit(_popup_button(popup, target), "warehouse quantity " + target): return false
		var expected: int = popup.last_result.maximum if qty < 0 else qty
		if edit_max: evidence["quantity_after_max_" + side] = [expected, popup.count()]
		if not check(popup.count() == expected, "%s keypad shows the entered quantity %d (shown %d)" % [side, expected, popup.count()]):
			await _hit(_popup_button(popup, "Btn_Cancel"), "cancel incorrect warehouse quantity")
			return false
		if not await _hit(_popup_button(popup, "Btn_Select"), "warehouse quantity confirmation"): return false
	if not check(popup.is_open() and popup.stage == "confirm" and popup._operation == ("deposit" if side == "bag" else "withdraw"), "authored review shows correct warehouse direction"): return false
	return true

func _warehouse_confirm(repeat: bool = false) -> bool:
	var confirm: Control = _popup_button(ui.drop_confirm_popup(), "Btn_Yes")
	var point: Vector2 = center(confirm)
	if not await _hit(confirm, "warehouse confirm"): return false
	if repeat: await tap(point)
	await frames()
	return check(not ui.drop_confirm_is_open(), "warehouse confirmation closes")

func _save_worker() -> void:
	if world.background_save_pending(): world._finish_background_save(true)
	await frames(3)

func _stock_pair(item: String) -> Array:
	return [_count(item), int(world.warehouse.stacks.get(item, 0))]

func _exercise_trade() -> void:
	var items: Dictionary = {}
	for item_id: int in [POTION, BOOTS, UNSALEABLE_SCROLL]:
		var rec: Dictionary = world.source_item_definition(item_id).get("native_record", {})
		if not check(not rec.is_empty(), "original item #" + str(item_id)): return
		items[item_id] = str(rec.name)
		if world._catalog_item_from_source_id(str(rec.sourceId)).is_empty(): world.catalog_db["아이템"].append(rec)
	world._index_catalog_item_sources()
	var potion: String = items[POTION]
	var boots: String = items[BOOTS]
	var scroll: String = items[UNSALEABLE_SCROLL]
	world.inventory[potion] = _count(potion) + 5
	world.warehouse.stacks[potion] = 2
	if not world.inventory.has(scroll): world.inventory[scroll] = 2
	world.mark_ownership_changed()
	if not check(world._save_game(true) == OK, "durable older count-only stock before receipt grant"): return
	world._load_game(true)
	await frames()
	var supplied: bool = SUPPLY.commit(world, [
		{"item_class_id": POTION, "amount": 4, "bless_raw": 1, "enchant": 0},
		{"item_class_id": BOOTS, "amount": 2, "bless_raw": 1, "enchant": 0},
	], {"kind": "twilight_debug_catalog", "initial_level_origin": "twilight_debug_default_zero", "trade_action_test": true})
	var potion_ids: Array = _ids(potion)
	var boots_ids: Array = _ids(boots)
	if not check(supplied and potion_ids.size() == 1 and boots_ids.size() == 2, "authentic stack and two exact equipment IDs in one isolated character"): return
	var locked: String = boots_ids[0]
	var unlocked: String = boots_ids[1]
	world._set_item_locked(boots + "@@@" + locked, true)
	await _verify_merchant(potion, str(potion_ids[0]), boots, locked, unlocked, scroll)
	await _verify_warehouse(potion, str(potion_ids[0]), boots, locked)

func _verify_merchant(potion: String, uid: String, boots: String, locked: String, unlocked: String, scroll: String) -> void:
	if not await _open_trade(): return
	var window: RefCounted = ui._store_window
	if not await _trade_tab(window, "consume"): return
	var exact_before: int = int(STACK.proof(world, uid).get("remaining", 0))
	var legacy: int = _count(potion) - exact_before
	evidence["sale_mixed_rows"] = window.bag_rows().filter(func(row: Dictionary) -> bool: return row.name == potion)
	var before: int = _count(potion)
	var gold: int = world.gold
	check(legacy == 5 and world.source_shop.buy_row(POTION).ID == 9801, "older 5 plus authentic units at original BuyList #9801")
	check(not world.source_shop.sale_quote(potion, legacy + 1).ok, "a name-only sale over the five unclaimed units cannot debit physical stock")
	if await _sell_from_slot(window, potion, "", 2, legacy, true):
		await _save_worker()
		evidence["legacy_sale_partial"] = [before - _count(potion), world.gold - gold, int(STACK.proof(world, uid).remaining)]
		check(_count(potion) == before - 2 and world.gold == gold + 8 and STACK.proof(world, uid).remaining == exact_before, "partial legacy sale pays 8 once without losing exact units")
		if await _sell_from_slot(window, potion, "", -1, legacy - 2):
			await _save_worker()
			evidence["legacy_sale_total"] = [before - _count(potion), world.gold - gold, int(STACK.proof(world, uid).remaining)]
			check(_count(potion) == exact_before and world.gold == gold + 20 and STACK.proof(world, uid).remaining == exact_before, "maximum sells all remaining legacy units only")
	if await _sell_from_slot(window, potion, uid, 2, exact_before, true):
		await _save_worker()
		check(int(STACK.proof(world, uid).remaining) == exact_before - 2 and world.hud.message_label.text.contains("판매에 성공"), "exact partial sale updates the receipt and reports success")
	if await _trade_tab(window, "equip"):
		var count: int = _count(boots)
		gold = world.gold
		var locked_slot: Control = await _bag_slot(window, _exact_bag_index(window, boots, locked))
		if await _hit(locked_slot, "locked original +0 boots"):
			check(not window.calculator.is_open() and world.hud.message_label.text.contains("잠긴") and world.item_instances.has(locked), "locked item is refused without opening the merchant keypad")
		if await _sell_from_slot(window, boots, unlocked, -1, 1):
			await _save_worker()
			check(_count(boots) == count - 1 and world.gold == gold + 2500 and world.item_instances.has(locked) and not world.item_instances.has(unlocked), "full +0 equipment sale respects the original ID, price and locked twin")
	if await _trade_tab(window, "all"):
		var index: int = _exact_bag_index(window, scroll, "")
		if check(index >= 0, "engraved scroll is shown in the bag") and await _hit(await _bag_slot(window, index), "scroll without BuyList entry"):
			check(not window.calculator.is_open() and world.hud.message_label.text.contains("매입 대상"), "the engraved scroll without a price is refused")
	var original: Array = _ledger(potion)
	world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	var submitted: bool = await _sell_from_slot(window, potion, uid, 1)
	world.equipment_collections.test_save_writer = Callable()
	check(submitted and not window.last_sale.get("ok", false) and _ledger(potion) == original
		and world.hud.message_label.text.contains("저장"), "failed sale preserves bag, Adena and durable bytes and reports a save refusal")
	check(await _hit(_button_for(window._scene, "_close_requested", []), "close authored merchant"), "close merchant through its button")
	world._load_game(true)
	await frames()
	check(_ledger(potion) == original and not world.source_shop.save_blocked, "the same character reloads the last successful sale")

func _ledger(item: String) -> Array:
	return [_stock_pair(item), world.gold, FileAccess.get_sha256(world.save_path())]

func _message_on_screen() -> String:
	var source: Node2D = ui._system_message_scene
	return str(ui._system_message_result.get("text", "")) if is_instance_valid(source) and source.is_visible_in_tree() else ""

func _verify_warehouse(potion: String, uid: String, boots: String, locked: String) -> void:
	if not await _open_storage(): return
	var window: RefCounted = ui.storage_window()
	var bag: Control = world.hud.lineage_inventory_ui
	bag.acknowledge_new_items()
	if not await _storage_tab(window, "bag", "consume") or not await _storage_tab(window, "store", "etc"): return
	var start: Array = _stock_pair(potion)
	var contact: Vector2 = center(_slot(window, "bag", potion + "@@@" + uid))
	if check(contact.is_finite(), "exact potion slot on the original bag tab"):
		await gesture(contact, contact + Vector2(0, -34), 0.0)
		check(not ui.drop_confirm_is_open() and _stock_pair(potion) == start, "a slot drag does not deposit")
		await gesture(contact + Vector2(0, -34), contact, 0.0)
	var selected: bool = await _warehouse_pop_up("bag", potion + "@@@" + uid, 2, true)
	if not selected: selected = await _warehouse_pop_up("bag", potion + "@@@" + uid, 2)
	if selected and await _warehouse_confirm(true):
		await _save_worker()
		var message: String = _message_on_screen()
		evidence["deposit_result"] = {"counts": _stock_pair(potion), "message": message}
		check(_stock_pair(potion) == [start[0] - 2, start[1] + 2], "deposit moves exactly two units once")
		check(message.contains("창고 맡기기 완료") and message.contains("×2"), "release deposit success names the action and count: " + message)
	var stored: Array = window.rows("store").filter(func(row: Dictionary) -> bool: return row.name == potion and row.get("native_stack", false))
	evidence["stored_exact_rows"] = stored
	if check(stored.size() == 1 and stored[0].count == 2, "warehouse exact row shown separately from old stock"):
		var stored_ref: String = STORAGE.reference_of(stored[0])
		selected = await _warehouse_pop_up("store", stored_ref, 1, true)
		if not selected: selected = await _warehouse_pop_up("store", stored_ref, 1)
		if selected and await _warehouse_confirm():
			await _save_worker()
			check(_stock_pair(potion) == [start[0] - 1, start[1] + 1], "partial withdrawal of selected exact stock reaches bag")
			check(not bag.new_items_pending, "returning one owned receipt from storage does not report a new acquisition")
			var message: String = _message_on_screen()
			evidence["withdrawal_result"] = {"counts": _stock_pair(potion), "message": message}
			check(message.contains("창고 찾기 완료") and message.contains("×1"), "release withdrawal success names the action and count: " + message)
		if await _warehouse_pop_up("store", stored_ref, -1) and await _warehouse_confirm():
			await _save_worker()
			check(_stock_pair(potion) == start, "full withdrawal of the remaining exact item conserves both sides")
	if await _warehouse_pop_up("store", potion, -1) and await _warehouse_confirm():
		await _save_worker()
		check(_stock_pair(potion) == [start[0] + 2, 0], "maximum withdrawal of older count-only stock updates both sides")
		check(not bag.new_items_pending, "older count-only stock returning from storage does not report an acquisition")
	if await _warehouse_pop_up("bag", potion, 1):
		var button: Control = _popup_button(ui.drop_confirm_popup(), "Btn_Yes")
		var point: Vector2 = center(button)
		var before: Array = _stock_pair(potion)
		if check(world._save_game(true, {}, {}, false, true) == OK and world.autosave_pending(), "real background autosave is pending when Confirm is touched"):
			touch(point, true)
			touch(point, false)
			check(ui.drop_confirm_is_open() and ui.drop_confirm_popup().count() == 1 and _stock_pair(potion) == before,
				"busy confirmation retains the displayed quantity without moving goods")
			await _save_worker()
			if await _warehouse_confirm():
				await _save_worker()
				check(_stock_pair(potion) == [before[0] - 1, before[1] + 1], "explicit retry transfers only the selected name-only unit")
	if await _storage_tab(window, "bag", "equip"):
		if await _warehouse_pop_up("bag", boots + "@@@" + locked, 1) and await _warehouse_confirm():
			check(world.item_instances.has(locked) and not world.warehouse.instances.has(locked)
				and world.hud.message_label.text.contains("잠긴"), "locked original equipment cannot be deposited through the visible confirm button")
	var prior: Array = _ledger(potion)
	if await _warehouse_pop_up("store", potion, -1):
		world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
		var submitted: bool = await _warehouse_confirm()
		world.equipment_collections.test_save_writer = Callable()
		check(submitted and _ledger(potion) == prior and world.hud.message_label.text.contains("저장"),
			"failed withdrawal preserves both sides and disk bytes and shows a save refusal")
	var last: Array = _stock_pair(potion)
	var last_gold: int = world.gold
	world.queue_free()
	await frames()
	root.size = Vector2i(2408, 1080)
	if not await _enter_main(): return
	check(_stock_pair(potion) == last and world.gold == last_gold and world.item_instances.has(locked), "fresh Main for the same character reloads bag, warehouse, Adena and locked ID")
	if await _open_storage() and await _warehouse_pop_up("store", potion, -1) and await _warehouse_confirm():
		await _save_worker()
		check(_stock_pair(potion) == [last[0] + 1, 0] and world.gold == last_gold, "an explicit withdrawal after reopening moves the last older unit once")
