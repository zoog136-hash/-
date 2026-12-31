extends "res://tests/original_held_potion_trade_audit.gd"
## 창고 맡기기·찾기 and the merchant's 매입 took at most 99 of a stack at once
## (user 2026-12-23: remove that limit). Any quantity up to what is held moves
## or sells in one save; what cannot fit or be paid is refused untouched.
## Always: the stock owners at 1,000 / 100,000 / 99,999,999 and at the exact
## save limit, the original keypads' value entry, and a name-only stack of
## 100,000 through the pack-free warehouse screen of actual Main.
## With the 523 pack: real touches at 2000x897 on the original storage window
## and merchant window (MAX key and typed digits), the original stack limit,
## the weight limit, the Adena limit, equipment one by one, an item off the
## original BuyList, older held quest rewards, and the same numbers after a
## restart. `--shots=<absolute dir>` keeps pictures (GL only).
const VAULT := preload("res://scripts/warehouse/local_warehouse.gd")
const BATCH := preload("res://scripts/warehouse/warehouse_batch.gd")
const IDENTITY := preload("res://scripts/ui/source523_item_identity.gd")
const SALE := preload("res://scripts/shop/local_buyback.gd")
const KEYPAD := preload("res://scripts/ui/original_ui/source_main_calculator.gd")
## [일반] 약탈한 금화: MaxStackAmount 99,999,999, Weight 1, Cost 50,000 × 100%.
const COIN := 162533
const COIN_STACK := 99999999
const COIN_PRICE := 50000
const POTION_STACK := 10000
var pack_ran: bool = false
var coin: String = ""
var potion: String = ""

func run() -> void:
	root.size = Vector2i(2000, 897)
	snapshot_user("user://")
	_owners()
	_keypads()
	await _start()
	if check(QA.enter_game(world, "기사"), "normal Main entry"):
		if PRESENCE.definitions() and is_instance_valid(world.hud.original_main_ui_controller):
			await QA.wait_for_aden_source(self, world)
			await frames(10)
			await _original()
		else: await _pack_free()
	print("BULK_QUANTITY_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "large deposits, withdrawals and sales by touch in the original windows")))
	world.queue_free()
	await frames()
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func _start() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	await frames(6)
	ui = world.hud.original_main_ui_controller

## --- Always ----------------------------------------------------------------

func _owners() -> void:
	for amount: int in [100, 1000, 100000, COIN_STACK]:
		var bag: Dictionary = {"물약":amount}
		var storage: RefCounted = VAULT.new()
		check(storage.store("물약", amount, "", bag, {}, {}, false).get("ok", false) and bag["물약"] == 0 and storage.stacks["물약"] == amount, "%d units are stored at once" % amount)
		var loaded: RefCounted = VAULT.new()
		loaded.restore(JSON.parse_string(JSON.stringify(storage.snapshot())))
		check(loaded.stacks.get("물약") == amount, "%d stored units survive the save" % amount)
		check(loaded.retrieve("물약", amount, "", bag, {}, false, 0, amount * 2, 2).get("ok", false) and bag["물약"] == amount and not loaded.stacks.has("물약"), "%d units fill the bag exactly" % amount)
	var heavy: RefCounted = VAULT.new()
	heavy.stacks = {"물약":100000}
	var carried: Dictionary = {}
	var refused: Dictionary = heavy.retrieve("물약", 100000, "", carried, {}, false, 10, 12355, 1)
	check(not refused.ok and str(refused.reason).contains("12345개") and carried.is_empty() and heavy.stacks["물약"] == 100000, "one refusal names how many fit: " + str(refused.reason))
	check(heavy.retrieve("물약", 12345, "", carried, {}, false, 10, 12355, 1).ok and not heavy.retrieve("물약", 1, "", carried, {}, false, 12355, 12355, 1).ok, "exactly that many are taken and not one more")
	heavy.stacks = {"물약":VAULT.MAX_STORED - 5}
	carried = {"물약":6}
	check(not heavy.store("물약", 6, "", carried, {}, {}, false).ok and carried["물약"] == 6 and heavy.stacks["물약"] == VAULT.MAX_STORED - 5, "a count the save cannot keep exactly is refused untouched")
	check(heavy.store("물약", 5, "", carried, {}, {}, false).ok, "the last exact count is accepted")
	# A weightless stack: only the exact save count limits the bag.
	heavy.stacks = {"물약":10}
	carried = {"물약":VAULT.MAX_STORED - 5}
	check(not heavy.retrieve("물약", 6, "", carried, {}, false, 0, 100, 0).ok and carried["물약"] == VAULT.MAX_STORED - 5 and heavy.stacks["물약"] == 10, "a withdrawal over the exact bag count is refused untouched")
	check(heavy.retrieve("물약", 5, "", carried, {}, false, 0, 100, 0).ok and carried["물약"] == VAULT.MAX_STORED and heavy.stacks["물약"] == 5, "the last exact bag count is accepted")
	var gear: Dictionary = {"a":{"name":"검"}, "b":{"name":"검"}}
	check(not VAULT.new().store("검", 2, "a", {"검":2}, gear, {}, true).ok and gear.size() == 2, "selected equipment still moves one by one")
	var records: Dictionary = {"재료":{"name":"재료", "slot":"material", "grade":"일반"}, "검":{"name":"검", "slot":"weapon", "grade":"일반"}, "각인품":{"name":"각인품", "slot":"material", "grade":"일반", "bound":true}}
	var unit: int = int(SALE.GRADE_BUYBACK["일반"])
	var stock: Dictionary = {"재료":SALE.MAX_WALLET, "검":2, "각인품":1000}
	for amount: int in [100, 1000, 100000, COIN_STACK]:
		check(SALE.quote("재료", amount, "", stock, records, {}, {}, 0).get("payment") == amount * unit, "%d units are priced together" % amount)
	check(not SALE.quote("재료", SALE.MAX_WALLET, "", stock, records, {}, {}, 0).ok, "a total above the wallet limit is refused, not wrapped")
	check(SALE.quote("재료", 1000, "", stock, records, {}, {}, SALE.MAX_WALLET - 1000 * unit).ok and not SALE.quote("재료", 1000, "", stock, records, {}, {}, SALE.MAX_WALLET - 1000 * unit + 1).ok, "the wallet limit is exact")
	check(not SALE.quote("검", 2, "a", stock, records, gear, {}, 0).ok, "equipment still sells one by one")
	check(not SALE.quote("각인품", 1000, "", stock, records, {}, {}, 0).ok, "a bound stack stays unsellable at any quantity")

func _keypads() -> void:
	var popup: RefCounted = POPUP.new()
	popup._operation = "deposit"
	popup._maximum = COIN_STACK
	check(popup._set_count(-1).count == COIN_STACK, "MAX selects the whole stack in the item keypad")
	for digit: int in [1, 2, 3, 4, 5, 6]: popup._digit(digit)
	check(popup.count() == 123456, "typed digits set 123,456 in the item keypad")
	popup._maximum = VAULT.MAX_STORED
	popup._set_count(1)
	for digit: String in str(VAULT.MAX_STORED - 1): popup._digit(int(digit))
	check(popup.count() == VAULT.MAX_STORED - 1, "a sixteen digit count is typed exactly: %d" % popup.count())
	var keypad: RefCounted = KEYPAD.new()
	keypad.maximum = COIN_STACK
	for digit: int in [1, 0, 0, 0, 0, 0]: keypad.press_digit(digit)
	check(keypad.value == 100000, "typed digits set 100,000 in the sale keypad")
	keypad.press_max()
	check(keypad.value == COIN_STACK, "최대 selects the whole stack in the sale keypad")

func _pack_free() -> void:
	ITEM_FIXTURE.install(world, ["potion", "sword"])
	var item: String = ""
	for rec: Variant in world.catalog_db.get("아이템", []):
		if rec is Dictionary and str(rec.get("slot", "")) == "consumable" and world._warehouse_refusal(str(rec.name), "deposit", "").is_empty(): item = str(rec.name); break
	if not check(not item.is_empty(), "a storable stack in the fixture catalog"): return
	world.item_weight_index[item] = 0
	world.inventory[item] = 100000
	world.mark_ownership_changed()
	world.hud.open_warehouse()
	await frames()
	for step: Array in [["request_drop", 40000, [60000, 40000]], ["request_drop", 60000, [0, 100000]], ["request_withdraw", 100000, [100000, 0]]]:
		var screen: Object = world.hud.get("transaction_view")
		screen.call(step[0], item)
		await frames(2)
		var dialog: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
		if not check(is_instance_valid(dialog) and dialog.quantity != null, "the quantity dialog opens for " + str(step)): return
		if step[1] != int(dialog.quantity.max_value): dialog.quantity.value = step[1]
		else: dialog.quantity.value = dialog.quantity.max_value
		await frames(2)
		await tap(center(dialog.confirm_button))
		await frames()
		check(_stock_pair(item) == step[2], "%s of %d: %s %s" % [step[0], step[1], _stock_pair(item), world.hud.message_label.text])
	# 모두 찾기 of a weightless stack stops at the exact bag count.
	world.inventory[item] = VAULT.MAX_STORED - 5
	world.warehouse.stacks[item] = 10
	world.mark_ownership_changed()
	var batch: Dictionary = BATCH.move(world, world.hud.get("transaction_view").rows_for(false), 0, "withdraw")
	check(batch.stopped_at == item and _stock_pair(item) == [VAULT.MAX_STORED, 5] and str(world.hud.message_label.text).contains("소지 수량"), "the batch fills the exact bag count and says why it stopped: %s %s" % [_stock_pair(item), world.hud.message_label.text])
	world.inventory[item] = 100000
	world.warehouse.stacks.erase(item)
	world.mark_ownership_changed()
	check(world._save_game(true) == OK, "saved")
	world._load_game(true)
	await frames()
	check(_stock_pair(item) == [100000, 0], "the same count is loaded: " + str(_stock_pair(item)))

## --- With the pack -----------------------------------------------------------

func shot(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--shots="): continue
		await frames(6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(arg.trim_prefix("--shots=").path_join(label + ".png"))

func _writes() -> int: return world.equipment_collections.payload_json_builds

func _rest(uid: String, side: Dictionary) -> int: return int(side.get(uid, {}).get(STACK.QUANTITY, 0))

func _lots(item: String, side: Dictionary) -> Array:
	var out: Array = []
	for uid: String in side:
		if side[uid].get("name") == item: out.append(_rest(uid, side))
	out.sort()
	return out

func _give(item_id: int, amount: int) -> bool:
	var before: int = _count(potion if item_id == POTION else coin)
	var given: bool = SUPPLY.commit(world, [{"item_class_id":item_id, "amount":amount, "bless_raw":1, "enchant":0}], {"kind":"bulk_quantity_test"})
	await _save_worker()
	return check(given and _count(potion if item_id == POTION else coin) == before + amount, "%d of #%d are held: %s" % [amount, item_id, world.hud.message_label.text])

## Slot touch -> keypad (digits, or MAX for -1) -> 확인 -> 모두 맡기기 / 모두 찾기.
func _move(side: String, item: String, amount: int, label: String = "") -> bool:
	var window: RefCounted = ui.storage_window()
	var rows: Array = window.rows(side).filter(func(row: Dictionary) -> bool: return row.name == item)
	if not check(not rows.is_empty(), "%s row of %s" % [side, item]): return false
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.count > b.count)
	if not await _hit(_slot(window, side, STORAGE.reference_of(rows[0])), side + " slot of " + item): return false
	var popup: RefCounted = window.calculator
	if not check(popup.is_open() and popup.maximum == int(rows[0].count), "the keypad offers all %d: %d" % [rows[0].count, popup.maximum]): return false
	if amount < 0:
		if not await _hit(_calc_button(popup, "Btn_Max"), "MAX"): return false
		amount = int(rows[0].count)
	else:
		for digit: String in str(amount):
			if not await _hit(_calc_button(popup, "Nd_Keypad/Btn_No_" + digit), "digit " + digit): return false
	if not check(popup.value == amount, "the keypad shows %d (%d)" % [amount, popup.value]): return false
	if not label.is_empty(): await shot(label + "-keypad")
	if not await _hit(_calc_button(popup, "Btn_Select"), "keypad 확인"): return false
	await frames(2)
	if not check(window.cart.lines.size() == 1 and int(window.cart.lines[0].quantity) == amount, "the cart holds %d" % amount): return false
	if not label.is_empty(): await shot(label + "-cart")
	var before: int = _writes()
	if not await _warehouse_confirm(): return false
	await _save_worker()
	evidence["%s %s %d" % [side, item.get_slice(" · ", 0), amount]] = [_stock_pair(item), _writes() - before, world.hud.message_label.text]
	return true

## Bag slot touch -> 원본 키패드 -> 확 인 at the merchant.
func _sell_amount(window: RefCounted, item: String, uid: String, amount: int, label: String = "", cancel: bool = false) -> bool:
	var index: int = _exact_bag_index(window, item, uid)
	if not check(index >= 0, "the merchant lists " + item): return false
	if not await _hit(await _bag_slot(window, index), "merchant slot of " + item): return false
	var calc: RefCounted = window.calculator
	var held: int = int(window.bag_rows()[index].count)
	if not check(calc.is_open() and calc.maximum == held, "the sale keypad offers all %d: %d %s" % [held, calc.maximum, world.hud.message_label.text]): return false
	if amount < 0:
		if not await _hit(_calc_button(calc, "Nd_Keypad/Btn_Max"), "최대"): return false
		amount = held
	else:
		for digit: String in str(amount):
			if not await _hit(_calc_button(calc, "Nd_Keypad/Btn_No_" + digit), "digit " + digit): return false
	if not check(calc.value == amount, "the sale keypad shows %d (%d)" % [amount, calc.value]): return false
	if not label.is_empty(): await shot(label + "-keypad")
	var select: Vector2 = center(_calc_button(calc, "Btn_Select"))
	var kept: Array = [_count(item), world.gold]
	await tap(select)
	await tap(select)
	# A double tap on the keypad's 확 인 only lists the count.
	# (Quest rewards are sold on their own and ask at once.)
	var alone: bool = item.begins_with("[원본 보상] ")
	if not alone and not check(world.hud.get_node_or_null("Root/TwilightConfirmation") == null and [_count(item), world.gold] == kept and window.sell_list.lines.size() == 1 and int(window.sell_list.lines[0].quantity) == amount, "%d are listed: %s" % [amount, window.sell_list.lines]): return false
	if not label.is_empty(): await shot(label + "-list")
	if not alone: await tap(center(window.sell_list.scene.source_nodes[33372].get_meta("source_button")._input_area))
	await frames()
	var asks: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(asks) and [_count(item), world.gold] == kept, "the total is asked before %d sell: %s" % [amount, world.hud.message_label.text]): return false
	var unit: int = int(world.source_shop.sale_quote(item, 1, uid).unit)
	var asked: String = "".join(asks._pages).replace("\n", "").replace(" ", "")
	check(asked.contains("×" + STORE.price_text(amount)) and asked.contains(("총" if alone else "1건·총") + STORE.price_text(amount * unit) + "아데나") and (alone or asked.contains("판매하겠습니까?")), "the box names count and total: " + asked)
	var entry: Dictionary = world.item_instances.get(uid, {}).get("record", {})
	var shown: String = IDENTITY.display_name(entry if not entry.is_empty() else world._find_catalog_item_record(item), item)
	check(asked.contains(shown.replace(" ", "") + "×") and not asked.contains("원본#") and not asked.contains("[원본") and not shown.is_empty(), "the box shows the item's own name: %s / %s" % [asked, shown])
	evidence["box " + shown] = asked
	if not label.is_empty(): await shot(label + "-review")
	if cancel:
		await SALE_REVIEW.confirm_sale(self, world.hud, false)
		if not alone: window.sell_list.remove(0)
		window._show_sell_list()
		return check([_count(item), world.gold] == kept and not is_instance_valid(world.hud.get_node_or_null("Root/TwilightConfirmation")), "취소 sells nothing")
	await SALE_REVIEW.confirm_sale(self, world.hud)
	await frames()
	await _save_worker()
	if not label.is_empty(): await shot(label + "-done")
	evidence["sell %s %d" % [item.get_slice(" · ", 0), amount]] = [_count(item), world.gold, window.last_sale.get("payment", 0), world.hud.message_label.text]
	return true

func _original() -> void:
	for item_id: int in [COIN, POTION, BOOTS, UNSALEABLE_SCROLL]:
		var rec: Dictionary = world.source_item_definition(item_id).get("native_record", {})
		if not check(not rec.is_empty(), "original item #" + str(item_id)): return
		if world._catalog_item_from_source_id(str(rec.sourceId)).is_empty(): world.catalog_db["아이템"].append(rec)
	world._index_catalog_item_sources()
	world._index_item_weights()
	coin = str(world.source_item_definition(COIN).native_record.name)
	potion = str(world.source_item_definition(POTION).native_record.name)
	boots = str(world.source_item_definition(BOOTS).native_record.name)
	var row: Dictionary = SOURCE.row("ItemClass", COIN)
	check(int(row.MaxStackAmount) == COIN_STACK and row.IsStorable == true and SOURCE.row("ItemClass", POTION).MaxStackAmount == POTION_STACK, "the original stack limits are the ones used here")
	# The starter potions would join the counted stacks.
	for uid: String in _ids(potion): world.item_instances.erase(uid)
	world.inventory.erase(potion)
	world.mark_ownership_changed()
	if not await _give(COIN, COIN_STACK) or not await _open_storage(): return
	await _storage()
	if not await _restart("storage"): return
	if not await _open_trade(): return
	await _merchant()
	await _restart("sale")
	await _held_rewards()
	pack_ran = true

func _storage() -> void:
	# The largest legal stack in one save, then parts of it back.
	if await _move("bag", coin, -1, "deposit-99999999"):
		check(_stock_pair(coin) == [0, COIN_STACK] and _lots(coin, world.warehouse.instances) == [COIN_STACK], "the whole stack is stored: " + str(_stock_pair(coin)))
	var each: int = world.carried_weight.unit(coin, world.item_weight_index)
	var fits: int = VAULT.room(world._inventory_weight_units(), world._carrying_capacity() * world.carried_weight.scale, each)
	evidence["coin_weight"] = [each, world.carried_weight.scale, world._carrying_capacity(), fits]
	if not check(each > 0 and fits > 100000 and fits < COIN_STACK, "only part of the stack fits the bag: %d" % fits): return
	var before: Array = _ledger(coin)
	if await _move("store", coin, -1, "withdraw-overweight"):
		check(_ledger(coin) == before and str(world.hud.message_label.text).contains("%d개까지" % fits), "an overweight withdrawal moves nothing and names the count that fits: " + str(world.hud.message_label.text))
	if await _move("store", coin, 1000): check(_stock_pair(coin) == [1000, COIN_STACK - 1000], "1,000 are withdrawn")
	if await _move("store", coin, 100000, "withdraw-100000"): check(_stock_pair(coin) == [101000, COIN_STACK - 101000], "100,000 are withdrawn")
	if await _move("store", coin, fits - 101000): check(_stock_pair(coin) == [fits, COIN_STACK - fits], "the bag is filled exactly to its limit")
	before = _ledger(coin)
	world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	var asked: bool = await _move("bag", coin, -1)
	world.equipment_collections.test_save_writer = Callable()
	check(asked and _ledger(coin) == before, "a failed save keeps both sides")
	if await _move("bag", coin, -1): check(_stock_pair(coin) == [0, COIN_STACK] and _lots(coin, world.warehouse.instances).max() <= COIN_STACK, "all of them go back at once: " + str(_lots(coin, world.warehouse.instances)))
	await _wide_counts()
	# Stacks join only up to the original limit; nothing is cut off above it.
	for amount: int in [6000, 7000]:
		if not await _give(POTION, amount): return
		world.hud.refresh_service()
		await frames()
		if not await _move("bag", potion, -1): return
	var lots: Array = _lots(potion, world.warehouse.instances)
	evidence["potion_lots"] = lots
	check(_stock_pair(potion) == [0, 13000] and lots.max() <= POTION_STACK, "6,000 + 7,000 potions keep stacks within 10,000: %s" % [lots])
	if await _move("store", potion, 500): check(_stock_pair(potion) == [500, 12500], "500 come back")

## Pictures of wide counts. Label_Volume is 110 wide between − and +: ten
## digits fit (the largest storable original stack, 국왕의 코인 1,500,000,000);
## the sixteen digits of the save limit run over the two buttons.
func _wide_counts() -> void:
	for count: int in [COIN_STACK, 1500000000, VAULT.MAX_STORED]:
		if not check(ui.try_open_storage_transfer("약탈한 금화", SOURCE.row("ItemClass", COIN), count, func(_n: int) -> void: pass, "deposit").get("handled", false), "keypad for %d" % count): return
		var popup: RefCounted = ui.drop_confirm_popup()
		await _hit(_popup_button(popup, "Btn_Max"), "MAX")
		await shot("wide-%d-keypad" % count)
		await _hit(_popup_button(popup, "Btn_Select"), "확인")
		await shot("wide-%d-confirm" % count)
		await _hit(_popup_button(popup, "Btn_Cancel"), "취소")

func _restart(step: String) -> bool:
	var kept: Array = [_stock_pair(coin), _stock_pair(potion), world.gold, _lots(coin, world.warehouse.instances), _lots(coin, world.item_instances)]
	world.hud._close_workspace()
	check(world._save_game(true) == OK, "saved")
	await _save_worker()
	world.queue_free()
	await frames()
	await _start()
	await QA.wait_for_aden_source(self, world)
	await frames(10)
	var now: Array = [_stock_pair(coin), _stock_pair(potion), world.gold, _lots(coin, world.warehouse.instances), _lots(coin, world.item_instances)]
	return check(now == kept, "a restart keeps every count (%s): %s / %s" % [step, now, kept])

## The start town's own buyer (아이템 매입 상인, else a 잡화상인).
func _open_trade() -> bool:
	var npc: Dictionary = {}
	for row: Dictionary in world.field_map.data.get("npc_spawn", []):
		if "buyback" in row.get("source523_actions", []): npc = row; break
		if npc.is_empty() and "shop" in row.get("source523_actions", []) and str(row.get("name", "")).contains("잡화상인"): npc = row
	if not check(not npc.is_empty(), "the start town places a buyer"): return false
	world.player.global_position = Vector2(float(npc.position[0]) + 40.0, float(npc.position[1]))
	world._open_town_npc_function(npc)
	await frames()
	evidence["buyer"] = npc.name
	return check(ui.store_window_is_open() and ui._store_window.sells(), "the original merchant window opens and buys: " + str(world.hud.message_label.text))

func _merchant() -> void:
	var window: RefCounted = ui._store_window
	if not await _give(COIN, COIN_STACK) or not await _trade_tab(window, "etc"): return
	var uid: String = str(_ids(coin)[0])
	world.gold = 7
	if not await _sell_amount(window, coin, uid, -1, "", true): return
	for amount: int in [100, 1000, 100000]:
		var held: int = _count(coin)
		var gold: int = world.gold
		if not await _sell_amount(window, coin, uid, amount, "sell-100000" if amount == 100000 else ""): return
		check(_count(coin) == held - amount and world.gold == gold + amount * COIN_PRICE and _rest(uid, world.item_instances) == held - amount, "%d sold once for %d" % [amount, amount * COIN_PRICE])
	# One adena over the limit: nothing is sold; exactly at the limit: all of it.
	var left: int = _count(coin)
	world.gold = SALE.MAX_WALLET - left * COIN_PRICE + 1
	world._save_game(true)
	var before: Array = _ledger(coin)
	if await _hit(await _bag_slot(window, _exact_bag_index(window, coin, uid)), "merchant slot over the Adena limit"):
		await _hit(_calc_button(window.calculator, "Nd_Keypad/Btn_Max"), "최대")
		await _hit(_calc_button(window.calculator, "Btn_Select"), "확 인")
		await _hit(window.sell_list.scene.source_nodes[33372].get_meta("source_button")._input_area, "모두 팔기")
		check(_ledger(coin) == before and world.hud.get_node_or_null("Root/TwilightConfirmation") == null and str(world.hud.message_label.text).contains("범위 초과"), "a sale over the Adena limit is refused untouched: " + str(world.hud.message_label.text))
		window.sell_list.clear()
		window._show_sell_list()
	world.gold = 7
	world._save_game(true)
	before = _ledger(coin)
	world.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	var asked: bool = await _sell_amount(window, coin, uid, -1)
	world.equipment_collections.test_save_writer = Callable()
	check(asked and _ledger(coin) == before, "a failed save keeps the stack and the Adena")
	if await _sell_amount(window, coin, uid, -1, "sell-max"): check(_count(coin) == 0 and not world.item_instances.has(uid) and world.gold == 7 + left * COIN_PRICE, "the rest (%d) sells at once for %d" % [left, left * COIN_PRICE])
	# A name-only stack of an older save.
	world.inventory[potion] = _count(potion) + 1500
	world.mark_ownership_changed()
	window.refresh()
	if await _trade_tab(window, "consume"):
		var gold: int = world.gold
		var unit: int = int(world.source_shop.buy_list_price(POTION).unit)
		if await _sell_amount(window, potion, "", -1): check(_count(potion) == 500 and world.gold == gold + 1500 * unit, "1,500 older name-only potions sell at once and the 500 receipted ones stay")
	if SUPPLY.commit(world, [{"item_class_id":BOOTS, "amount":2, "bless_raw":1, "enchant":0}], {"kind":"bulk_quantity_test", "initial_level_origin":"twilight_debug_default_zero"}):
		await _save_worker()
		if await _trade_tab(window, "equip"):
			var ids: Array = _ids(boots)
			if await _sell_from_slot(window, boots, str(ids[0]), -1, 1): check(not world.item_instances.has(ids[0]) and world.item_instances.has(ids[1]), "equipment still sells one by one")
	check(not world.source_shop.sale_quote(str(world.source_item_definition(UNSALEABLE_SCROLL).native_record.name), 1000).ok, "an item off the original BuyList stays unsold")

## Older saves hold quest potions in several original lots shown as one row.
func _held_rewards() -> void:
	var lots: Dictionary = {}
	for key: String in world.quest_service.index:
		var quest: Dictionary = world.quest_service.full(world.quest_service.index[key])
		if quest.is_empty() or not quest.blockers.is_empty() or not quest.excluded_reasons.is_empty(): continue
		var plan: Dictionary = world.quest_service.source.reward_plan(quest, {"class_id":1})
		if not plan.get("ok", false): continue
		var taken: Dictionary = {}
		for entry: Dictionary in plan.items:
			var id: int = int(entry.record.get("source_item_class_id", 0))
			if id <= 0 or taken.has(id) or not entry.record.get("source_pending_use", false) or SOURCE.row("Reward", int(entry.source_reward_id)).get("UseImmediately") != false: continue
			taken[id] = true
			var found: Dictionary = lots.get_or_add(id, {"total":0, "rows":[]})
			found.total += int(entry.quantity)
			found.rows.append([key.get_slice(":", 2), int(entry.source_reward_id), int(entry.quantity)])
	# The potion the original quests give most of, among the tradable ones.
	var pick: int = 0
	for id: int in lots:
		if world.source_shop.buy_row(id).is_empty() or SOURCE.row("ItemClass", id).get("IsStorable") != true: continue
		var definition: Dictionary = world.source_item_definition(id).get("native_record", {})
		var profile: Dictionary = STACK.supply_profile(definition)
		if profile.get("kind") != "buff" or profile.get("reusable", false) or profile.get("runtime_presentation", false): continue
		if pick == 0 or int(lots[id].total) > int(lots[pick].total): pick = id
	if not check(pick > 0, "a tradable held quest potion exists"): return
	var definition: Dictionary = world.source_item_definition(pick).native_record
	if world._catalog_item_from_source_id(str(definition.sourceId)).is_empty():
		world.catalog_db["아이템"].append(definition)
		world._index_catalog_item_sources()
	held = "[원본 보상] " + str(SOURCE.row("ItemClass", pick).Name)
	brave = str(definition.name)
	for row: Array in lots[pick].rows:
		if not _seed_hold(pick, row[0], row[1], row[2]): return
	var total: int = _count(held)
	evidence["held_quest"] = [pick, total, _ids(held).size()]
	world.mark_ownership_changed()
	if not check(total > 100 and world._save_game(true) == OK, "more than 100 held quest potions: %d" % total): return
	# A load turns fully proven lots into ordinary stacks, so these stay unloaded.
	if await _open_storage() and await _move("bag", held, total - 101): check(_stock_pair(held)[0] == 101 and _stock_pair(brave)[1] == total - 101, "part of the held potions is stored: %s %s" % [_stock_pair(held), _stock_pair(brave)])
	world.hud._close_workspace()
	if await _open_trade() and await _trade_tab(ui._store_window, "consume"):
		var gold: int = world.gold
		var unit: int = int(world.source_shop.buy_list_price(pick).unit)
		var rows: Array = ui._store_window.bag_rows().filter(func(line: Dictionary) -> bool: return line.name == held)
		if check(rows.size() == 1, "one row of held potions") and await _sell_amount(ui._store_window, held, str(rows[0].instance_id), -1): check(_count(held) == 0 and world.gold == gold + 101 * unit, "101 held quest potions sell at once: " + str(world.hud.message_label.text))
