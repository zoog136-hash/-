extends "res://tests/source523_shop_commerce_main_test.gd"

const NamedTree = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const MainMenu = preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const ShopWindow = preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
const ShopQA = preload("res://tests/shop_purchase523_test.gd")
const DAILY_OFFERS := [80548, 65072, 65042, 80558, 53994]
const CASH_MARKET = preload("res://scripts/shop/source523_cash_market.gd")
var removed: int = 0
var kept: int = 0
var purchased: int = 0
var card_touches: int = 0

class RuleCatalog extends "res://scripts/shop/source523_shop_catalog.gd":
	func _definition_record(table: String, id: int) -> Dictionary:
		return {"DisplayOnBmShopCategory":id == 99001} if table == "MarketDisplayCategoryType" else {}

func check_daily_policy() -> void:
	var source := RuleCatalog.new()
	var daily: Dictionary = {"MarketRestrictionTypeId":3,"ValueUnitId":1,"Value":1,"DurationUnitId":61,"DurationValue":1}
	var weekly: Dictionary = {"MarketRestrictionTypeId":3,"ValueUnitId":1,"Value":1,"DurationUnitId":71,"DurationValue":1}
	var monthly: Dictionary = {"MarketRestrictionTypeId":3,"ValueUnitId":1,"Value":1,"DurationUnitId":81,"DurationValue":1}
	var lifetime: Dictionary = {"MarketRestrictionTypeId":3,"ValueUnitId":1,"Value":1,"DurationUnitId":111,"DurationValue":1}
	var level: Dictionary = {"MarketRestrictionTypeId":5,"ValueUnitId":1,"Value":65,"DurationUnitId":61,"DurationValue":1}
	var other_period: Dictionary = daily.duplicate()
	other_period.DurationValue = 2
	var original: Array = [daily, weekly, monthly, lifetime, level, other_period]
	var offer: Dictionary = {"purchase":{"ID":1001},"payment":{"MarketPaymentTypeID":4,"UnitID":201,"Amount":120},
		"displays":[{"DisplayCategoryTypeID":99001}], "restrictions":original}
	check(source.market_purchase_restrictions(offer) == [weekly,monthly,lifetime,level,other_period],
		"a paid offer with mixed rules loses only its one-day quantity count")
	check(offer.restrictions == original and original.size() == 6, "the archived rule list and ledger remain unchanged")
	offer.displays = [{"DisplayCategoryTypeID":99002}]
	check(source.market_purchase_restrictions(offer) == original, "a non-BM category keeps its daily cap")
	offer.displays = [{"DisplayCategoryTypeID":99001}]
	offer.payment.UnitID = 37
	check(source.market_purchase_restrictions(offer) == original, "an unconverted external payment keeps its daily cap")

func _run() -> void:
	check_daily_policy()
	if "--runtime" not in OS.get_cmdline_user_args():
		print("SOURCE523_PAID_DAILY_UNIT ", JSON.stringify({"checks":checks,"failures":failures}))
		quit(1 if failures else 0)
		return
	check(not FileAccess.file_exists("user://save/account.json"), "isolated saved profile")
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var source = Catalog.session()
	check(source.available(), "original store catalog")
	if not source.available():
		quit(1)
		return
	var displayed: Dictionary = {}
	for row: Dictionary in source.rows("MarketDisplay"): displayed[int(row.PurchaseID)] = true
	for row: Dictionary in source.market_purchases_matching(displayed):
		if not row.OnSale: continue
		var offer: Dictionary = source.market_offer(int(row.ID))
		var filtered: Array = source.market_purchase_restrictions(offer)
		if CASH_MARKET.KEEPS_DAILY_LIMIT.has(int(row.ID)): check(filtered == offer.restrictions, "a kept daily row stays #" + str(row.ID)); kept += 1
		if filtered.size() == offer.restrictions.size(): continue
		for rule: Dictionary in offer.restrictions:
			if rule in filtered: continue
			check(rule.MarketRestrictionTypeId == 3 and rule.ValueUnitId == 1 and rule.DurationUnitId == 61 and rule.DurationValue == 1,
				"only exact daily quantity row removed #" + str(row.ID))
			removed += 1
	# 54204 keeps its original 3 a day (user decision 2026-12-24).
	check(removed == 44 and kept == 1, "whole active BM source table: 44 of 45 typed daily-count rows, one kept: %d/%d" % [removed, kept])
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	freeze(world)
	await frames()
	check(QA.enter_game(world), "actual Main")
	freeze(world)
	world.level = 90
	world.gold = 100000000
	world.inventory["다이아"] = 500000
	world.hud._sync_screen_focus()
	world._update_hud()
	await frames()
	await drive_shop(world)
	world.queue_free()
	await process_frame
	print("SOURCE523_PAID_DAILY_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"row_count":removed,"purchased":purchased,
		"card_touches":card_touches}))
	quit(1 if failures else 0)

func stock(shop: Object, id: int) -> int:
	var result: int = 0
	for row: Dictionary in shop.state.purchases.get(str(id),[]):
		result += int(row.quantity)
	return result

func _area(host: Node) -> Control:
	if not is_instance_valid(host): return null
	var button: Variant = host.get_meta("source_button",null)
	return button.get("_input_area") as Control if is_instance_valid(button) else null

func buy_input(view: RefCounted, index: int, count: int) -> bool:
	var scene: Variant = view._cards.get(index)
	var card: Variant = ShopQA.routable_button(scene) if is_instance_valid(scene) else null
	var point: Vector2 = ShopQA.button_point(card)
	var reachable: bool = point.is_finite() and root.get_visible_rect().has_point(point)
	check(reachable, "authored product purchase button is reachable by touch")
	if not reachable:
		print("PAID_DAILY_CARD ", JSON.stringify({"built_cards":view._cards.size(),"columns":str(view.card_columns(1)),
			"index":index,"point":str(point)}))
		return false
	await _tap_viewport(point)
	card_touches += 1
	await frames()
	if not view.calculator.is_open():
		check(false, "original purchase card opens quantity selector after old quota")
		return false
	var selector: RefCounted = view.calculator
	var digit: Dictionary = NamedTree.locate(selector._scene, selector._out, "Nd_Keypad/Btn_No_%d" % count)
	var confirm: Dictionary = NamedTree.locate(selector._scene, selector._out, "Btn_Select")
	var first: Control = _area(digit.get("player").source_nodes.get(digit.offset)) if digit.get("ok",false) else null
	var second: Control = _area(confirm.get("player").source_nodes.get(confirm.offset)) if confirm.get("ok",false) else null
	if not is_instance_valid(first) or not is_instance_valid(second):
		check(false, "visible authored digit and confirmation")
		return false
	tap(first)
	await frames()
	check(selector.value == count, "keypad displays actual chosen quantity")
	tap(second)
	await frames()
	check(await ShopQA.confirm_sale(self, view._hud.get_ref()), "the purchase is asked once more")
	await frames()
	# The original delivered-item confirmation covers the next buy button.
	# Draws, pending goods and profiles without the optional art keep their
	# own presentation.
	var receipt: Control = view._receipt if is_instance_valid(view._receipt) else null
	if is_instance_valid(receipt) and receipt.is_visible_in_tree():
		var dismiss: Control = _area(receipt._scene.source_nodes.get(receipt.CLOSE))
		if not is_instance_valid(dismiss):
			check(false, "original purchase result close control")
			return false
		tap(dismiss)
		await frames()
		check(not is_instance_valid(receipt) or not receipt.is_visible_in_tree(), "purchase result dismissed")
	return true

func _tap_viewport(point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 96
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame

func open_paid_shop(world: Node) -> RefCounted:
	var controller: Node = world.hud.original_main_ui_controller
	var menu: Node = controller._menu_scene if is_instance_valid(controller) else null
	var shop_action: Control = _area(menu.source_nodes.get(MainMenu.STORE)) if is_instance_valid(menu) else null
	if not is_instance_valid(shop_action) or not shop_action.is_visible_in_tree():
		check(false, "actual original HUD shop button visible")
		return null
	tap(shop_action)
	await frames()
	var view: RefCounted = world.hud.original_main_ui_controller._shop_window
	if view == null or not view.is_open():
		print("PAID_DAILY_NATIVE_STATUS ", JSON.stringify(world.hud.original_main_ui_status.get("shop_window", world.hud.original_main_ui_bind_problem)))
		check(false, "original paid shop scene opens")
		return null
	return view

func show_product(view: RefCounted, id: int) -> int:
	var index: int = -1
	for t: int in range(view.tabs.size()):
		if id in view.tabs[t].products:
			view.select_tab(t)
			for k: int in range(view.products.size()):
				if view.products[k].id == id:
					index = k
					break
			if index >= 0: break
	if index < 0:
		check(false, "selected SKU exists in the native paid shop")
		return -1
	var column: int = index / 2
	view._scroll = clampf(-float(column) * ShopWindow.COLUMN_WIDTH, view._scroll_min, 0.0)
	view.refresh()
	await frames()
	return index

func drive_shop(world: Node) -> void:
	var shop: Object = world.source_shop
	var id: int = 0
	var previous_cap: int = 0
	for candidate: int in DAILY_OFFERS:
		var quote: Dictionary = shop.quote(candidate)
		if not quote.get("ok",false):
			print("PAID_DAILY_PROBE ", candidate, " ", quote.get("reason",""))
			continue
		for rule: Dictionary in quote.source_reference.restrictions:
			if rule.MarketRestrictionTypeId == 3 and rule.DurationUnitId == 61 and rule.DurationValue == 1 and int(rule.Value) <= 9:
				id = candidate
				previous_cap = int(rule.Value)
		if id > 0: break
	if id <= 0:
		check(false, "at least one checkout-ready original offer with a former daily maximum below 10")
		return
	var view: RefCounted = await open_paid_shop(world)
	if view == null: return
	var index: int = await show_product(view,id)
	if index < 0: return
	var initial: int = stock(shop,id)
	var quote: Dictionary = shop.quote(id,1)
	var currency: String = str(quote.payment_binding.get("name",""))
	var uses_gold: bool = quote.payment_binding.get("gold",false)
	var before: int = int(world.gold if uses_gold else world.inventory.get(currency,0))
	var unit: int = int(quote.payment.amount)
	if not await buy_input(view,index,previous_cap): return
	var cap_recorded: bool = stock(shop,id) == initial + previous_cap
	check(cap_recorded, "first purchase reaches former daily maximum and records it")
	if not cap_recorded: return
	world.hud._close_workspace()
	world._load_game(true)
	freeze(world)
	await frames()
	check(stock(shop,id) == initial+previous_cap and shop.quote(id,2).get("ok",false),
		"historical same-day cap is present after reload and the next quote is valid")
	var raw_rules: Array = shop.catalog.market_offer(id).restrictions
	check(not shop._restrictions(id, raw_rules, 2).get("ok", true),
		"the unchanged restriction engine still denies that same historical count with the original daily row")
	view = await open_paid_shop(world)
	if view == null: return
	index = await show_product(view,id)
	if index < 0: return
	var details: Object = view._panel.get_ref()
	var effective_rules: int = shop.catalog.market_purchase_restrictions(shop.catalog.market_offer(id)).size()
	check(is_instance_valid(details) and ("\n구매 제한: %d개" % effective_rules) in details._market_detail(id),
		"store detail displays the same effective restrictions as the quote")
	if not await buy_input(view,index,2): return
	purchased = stock(shop,id) - initial
	check(purchased == previous_cap+2 and int(world.gold if uses_gold else world.inventory.get(currency,0)) == before-unit*purchased,
		"second authored purchase exceeds daily maximum with exact game-currency debit")
	var order: Dictionary = shop.state.orders.get(str(view.last_purchase.get("order_id", "")), {})
	check(view.last_purchase.get("ok", false) and not order.get("goods", []).is_empty()
		and order.get("status") in ["claimed", "pending"],
		"one order retains the exact delivery contract after exceeding the former cap")
	check(shop.quote(id,2).get("ok",false), "paid shop stays eligible on the same day")
	if not await buy_input(view,index,1): return
	purchased = stock(shop,id) - initial
	check(purchased == previous_cap+3 and int(world.gold if uses_gold else world.inventory.get(currency,0)) == before-unit*purchased,
		"a second same-day purchase above the former cap deducts and confirms one more order")
	check(not shop.quote(id,1001).get("ok",false), "single transaction quantity limit is enforced")
	var digest: String = FileAccess.get_sha256(world.save_path())
	world.equipment_collections.test_save_writer = func(_path: String, _payload: Dictionary) -> Error: return ERR_CANT_CREATE
	if not await buy_input(view,index,1): return
	check(stock(shop,id) == initial+purchased and FileAccess.get_sha256(world.save_path()) == digest
		and int(world.gold if uses_gold else world.inventory.get(currency,0)) == before-unit*purchased,
		"authored save failure preserves purchase history, payment and live stock")
	world.equipment_collections.test_save_writer = Callable()
	world._load_game(true)
	await frames()
	check(stock(shop,id) == initial+purchased and shop.quote(id,1).get("ok",false), "reload preserves same-day history without daily rejection")
