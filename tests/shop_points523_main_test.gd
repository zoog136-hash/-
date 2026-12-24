extends "res://tests/original_trade_actions_main_audit.gd"
## User decisions of 2026-12-24 in the diamond shop and automatic sale. Actual
## Main with the 523 pack at 2000x897, by touch:
## 1. three offers nothing here can buy are not listed (quote() is asked again);
## 2. the shop asks once more with product, count and total before it pays;
## 3. 54204 드래곤의 다이아몬드 (각인) gives the kept #549, 3 a day, level 60;
## 4. automatic, schedule and maintenance sale leave what a merchant buys for
##    diamonds, also with a rule saved earlier;
## 5. the bag marks a 지배석 worn in slot 2.
## `--shots=<absolute dir>` keeps pictures (GL only).
const CASH := preload("res://scripts/shop/source523_cash_market.gd")
const SHOP_QA := preload("res://tests/shop_purchase523_test.gd")
const SELLABLE := preload("res://scripts/shop/sellable523.gd")
const AUTO_ROW := preload("res://scripts/ui/renewal_auto_inventory.gd")
const MARKERS := preload("res://scripts/ui/original_ui/source_main_inventory_markers.gd")
const SHOP_WINDOW := preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
const DIAMOND_OFFER := 54204
const PRICE := 200000
const HELD_OFFER := 69682
const STONE := 323353
var pack_ran: bool = false
var clock: Dictionary = {"now":0}
var shop: RefCounted
var boots_name: String = ""

class AutoHost extends Control:
	var world: Node
	var hud: Node
	var selected: int = -1
	var entries: Array = []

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
		await _shop()
		await _automatic()
		await _bag_mark()
		pack_ran = true
	print("SHOP_POINTS_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "purchase question, hidden offers, 54204, automatic sale and the bag mark by touch")))
	world.queue_free()
	await frames()
	restore_user("user://")
	quit(0 if failures.is_empty() else 1)

func shot(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--shots="): continue
		await frames(6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(arg.trim_prefix("--shots=").path_join(label + ".png"))

func diamonds549() -> int:
	return world.item_instances.values().reduce(func(sum: int, entry: Dictionary) -> int: return sum + (int(entry.get(STACK.QUANTITY, 0)) if int(entry.get("record", {}).get("source_item_class_id", 0)) == 549 else 0), 0)

func _open_shop() -> bool:
	world.hud.open_shop()
	await frames(8)
	shop = ui._shop_window
	return check(shop != null and shop.is_open(), "the original shop window opens")

func _dialog() -> Node:
	return world.hud.get_node_or_null("Root/TwilightConfirmation")

func _shop() -> void:
	world.gold = 100000000
	world.inventory["다이아"] = 1000000
	world.level = 90
	world._update_hud()
	var runtime: RefCounted = world.source_shop
	# 12:00 KST tomorrow; the original day changes at 05:00 KST.
	@warning_ignore("integer_division")
	clock.now = (int(Time.get_unix_time_from_system()) / 86400 + 1) * 86400 + 3 * 3600
	runtime.test_clock = func() -> int: return int(clock.now)
	if not await _open_shop(): return
	_hidden(runtime)
	await _question(runtime)
	await _daily(runtime)

func _hidden(runtime: RefCounted) -> void:
	var panel: Object = shop._panel.get_ref()
	var listed: Array = panel.entries.map(func(entry: Dictionary) -> int: return int(entry.id))
	for offer: Variant in shop.tabs: listed.append_array(offer.products)
	var reasons: Dictionary = {}
	for id: int in CASH.HIDDEN_UNBUYABLE:
		var offer: Dictionary = runtime.catalog.market_offer(id)
		check(offer.purchase.OnSale == true and not offer.displays.is_empty(), "%d is still an original listed offer" % id)
		for at: int in [35, 60, 90]:
			world.level = at
			var quote: Dictionary = runtime.quote(id, 1)
			reasons[id] = quote.get("reason", "")
			check(not quote.ok and not str(quote.reason).contains("부족") and not str(quote.reason).contains("레벨"), "%d is refused for itself at level %d, not for funds or level: %s" % [id, at, reasons[id]])
		check(not runtime.served_here(id) and not id in listed, "%d is in no tab, list or search" % id)
	evidence["hidden"] = reasons
	check(CASH.HIDDEN_UNBUYABLE.keys() == [1471, 95441, 85582] and not CASH.HIDDEN_UNBUYABLE.has(HELD_OFFER) and HELD_OFFER in listed, "only these three are hidden")
	world.level = 90

func _open_card(id: int) -> bool:
	for index: int in shop.tabs.size():
		if shop.tabs[index].products.has(id): shop.select_tab(index); break
	await frames(3)
	var at: int = -1
	for index: int in shop.products.size(): if int(shop.products[index].id) == id: at = index
	if not check(at >= 0, "%d is listed" % id): return false
	@warning_ignore("integer_division")
	shop._scroll = -shop.COLUMN_WIDTH * float(at / 2)
	shop.refresh()
	await frames(3)
	var button: Variant = SHOP_QA.routable_button(shop._cards[at]) if shop._cards.has(at) else null
	var point: Vector2 = SHOP_QA.button_point(button) if button != null else Vector2.INF
	if not check(point.is_finite() and root.get_visible_rect().has_point(point), "%d: its card is on screen" % id): return false
	shop._moved = 0.0
	await tap(point)
	await frames(3)
	return true

func _count_by_touch(id: int, count: int) -> bool:
	if not await _open_card(id): return false
	if not check(shop.calculator.is_open(), "%d: the keypad opens: %s" % [id, world.hud.message_label.text]): return false
	if not await _hit(_calc_button(shop.calculator, "Nd_Keypad/Btn_No_%d" % count), "digit"): return false
	if not check(shop.calculator.value == count, "%d is entered" % count): return false
	if not await _hit(_calc_button(shop.calculator, "Btn_Select"), "keypad 확인"): return false
	await frames(3)
	return true

func _close_receipt() -> void:
	if is_instance_valid(shop._receipt): shop._receipt.dismiss()
	await frames(3)

func _question(runtime: RefCounted) -> void:
	var before: Array = [world.gold, world.inventory.duplicate(), runtime.state.purchases.duplicate(true)]
	if not await _count_by_touch(DIAMOND_OFFER, 2): return
	var dialog: Node = _dialog()
	if not check(is_instance_valid(dialog), "the shop asks once more: " + str(world.hud.message_label.text)): return
	var text: String = "\n".join(dialog._pages)
	evidence["question"] = text
	check(dialog._pages.size() == 1 and text.contains("(각인) ×2") and text.contains("지급: 드래곤의 다이아몬드 ×2") and text.contains("총 400,000 아데나") and text.ends_with(str(SOURCE.row("UITextData_Korean", 102).Description).strip_edges()), "product, count, what is given and the total are shown with the original line: " + text)
	await shot("question")
	await _hit(dialog.cancel_button, "취소")
	await frames(3)
	check([world.gold, world.inventory, runtime.state.purchases] == before and not is_instance_valid(_dialog()), "취소 pays nothing")
	# The answer is asked of the shop again.
	if not await _count_by_touch(DIAMOND_OFFER, 1): return
	dialog = _dialog()
	var asked: Dictionary = runtime.quote(DIAMOND_OFFER, 1)
	var changed: Array = SHOP_WINDOW._terms(asked).duplicate(true)
	changed[0].amount -= 1
	dialog._callback = Callable(shop, "_purchase_confirmed").bind(1, DIAMOND_OFFER, changed, shop._purchase_ticket)
	await _hit(dialog.confirm_button, "확인 after the price changed")
	await frames(3)
	check([world.gold, world.inventory, runtime.state.purchases] == before and str(world.hud.message_label.text).contains("변경"), "another price is refused and said: " + str(world.hud.message_label.text))
	if not await _count_by_touch(DIAMOND_OFFER, 1): return
	world.gold = PRICE - 1
	await _hit(_dialog().confirm_button, "확인 without the money")
	await frames(3)
	check(world.gold == PRICE - 1 and world.inventory == before[1], "funds gone meanwhile: nothing is paid")
	world.gold = before[0]

func _daily(runtime: RefCounted) -> void:
	var rows: Array = runtime.catalog.market_purchase_restrictions(runtime.catalog.market_offer(DIAMOND_OFFER))
	evidence["54204 rules"] = rows.map(func(row: Dictionary) -> Array: return [row.MarketRestrictionTypeId, row.Value, row.DurationUnitId])
	world.level = 59
	check(str(runtime.quote(DIAMOND_OFFER, 1).get("reason", "")) == "구매 레벨이 부족합니다", "level 59 is refused")
	if await _open_card(DIAMOND_OFFER): check(not shop.calculator.is_open() and str(world.hud.message_label.text).contains("레벨"), "and told so: " + str(world.hud.message_label.text))
	world.level = 60
	var quote: Dictionary = runtime.quote(DIAMOND_OFFER, 3)
	if not check(quote.ok and quote.payment_binding.get("gold", false) and int(quote.payment.amount) == 3 * PRICE and int(quote.goods[0].class_id) == 549 and not runtime.quote(DIAMOND_OFFER, 4).ok, "level 60: three for 600,000 adena, as #549, not four: " + str(quote.get("reason", ""))): return
	var gold: int = world.gold
	var had: int = diamonds549()
	if not await _count_by_touch(DIAMOND_OFFER, 2): return
	var confirm: Vector2 = center(_dialog().confirm_button)
	# Two quick taps in one frame, then one more.
	for index: int in 2:
		touch(confirm, true)
		touch(confirm, false)
	await frames(4)
	check(world.gold == gold - 2 * PRICE and diamonds549() == had + 2 and shop.last_purchase.ok, "a double tap pays and gives once: %d, %d" % [gold - world.gold, diamonds549() - had])
	await shot("receipt")
	await _close_receipt()
	if await _open_card(DIAMOND_OFFER):
		check(shop.calculator.is_open() and shop.calculator.maximum == 1, "one is left today")
		shop.calculator.close()
	if not await _count_by_touch(DIAMOND_OFFER, 1): return
	await SHOP_QA.confirm_sale(self, world.hud)
	await frames(4)
	await _close_receipt()
	check(world.gold == gold - 3 * PRICE and diamonds549() == had + 3, "the third is bought")
	if await _open_card(DIAMOND_OFFER): check(not shop.calculator.is_open() and str(world.hud.message_label.text).contains("한도"), "the fourth is refused with the reason: " + str(world.hud.message_label.text))
	await _save_worker()
	check(world._save_game(true) == OK, "save")
	shop.close()
	world.hud._close_workspace()
	world._load_game(true)
	await frames(6)
	check(world.gold == gold - 3 * PRICE and diamonds549() == had + 3 and not runtime.quote(DIAMOND_OFFER, 1).ok, "reload keeps goods and count")
	clock.now += 17 * 3600 - 1
	check(not runtime.quote(DIAMOND_OFFER, 1).ok, "04:59 KST is still the same day")
	clock.now += 1
	check(runtime.quote(DIAMOND_OFFER, 3).ok and not runtime.quote(DIAMOND_OFFER, 4).ok, "05:00 KST: three again: " + str(runtime.quote(DIAMOND_OFFER, 3).get("reason", "")))

## An original buy row and a diamond price: the merchant pays diamonds.
func _hero(gear: bool) -> Dictionary:
	for record: Dictionary in world.catalog_db["아이템"]:
		if int(record.get("source_grade_id", 0)) != 4 or RETIRED.record(record) or str(record.name).contains("각인") or (world._enhancement_kind_for_record(record) != "") != gear: continue
		if int(record.get("source_item_class_id", 0)) > 0 and not world.source_shop.buy_row(int(record.source_item_class_id)).is_empty(): return record
	return {}

func _automatic() -> void:
	world.level = 85
	var auto: RefCounted = world.inventory_automation
	var hero: Dictionary = _hero(true)
	if not check(not hero.is_empty(), "a hero piece with an original buy row"): return
	var hero_name: String = str(hero.name)
	boots_name = str(world.source_item_definition(BOOTS).native_record.name)
	if world._find_catalog_item_record(boots_name).is_empty(): world.catalog_db["아이템"].append(world.source_item_definition(BOOTS).native_record)
	world._index_catalog_item_sources()
	if not check(SUPPLY.commit(world, [{"item_class_id":int(hero.source_item_class_id), "amount":1, "bless_raw":1, "enchant":0}, {"item_class_id":BOOTS, "amount":1, "bless_raw":1, "enchant":0}], {"kind":"shop_points_test", "initial_level_origin":"twilight_debug_default_zero"}), "stock: " + str(world.hud.message_label.text)): return
	await _save_worker()
	for item: String in [hero_name, boots_name]: world.loot_catalog.by_name[item] = world._find_catalog_item_record(item)
	var piece: String = _ids(hero_name)[0]
	var boot: String = _ids(boots_name)[0]
	var row: Dictionary = {"name":hero_name, "instance_id":piece}
	var began: int = Time.get_ticks_usec()
	var refusal: String = auto.sale_refusal(hero_name, piece)
	var first: int = Time.get_ticks_usec() - began
	began = Time.get_ticks_usec()
	auto.sale_refusal(hero_name, piece)
	evidence["refusal us first/again"] = [first, Time.get_ticks_usec() - began]
	var by_hand: Dictionary = SELLABLE.decide(world, row, auto._diamonds)
	evidence["hero"] = [hero_name, by_hand.get("route", ""), by_hand.get("quote", {}).get("payment", 0)]
	check(by_hand.ok and by_hand.route == "diamond" and refusal == auto.DIAMOND_BY_HAND, "by hand it sells for diamonds, automatic sale leaves it: " + refusal)
	var added: Dictionary = auto.set_target("sell", hero_name, piece, true)
	check(not added.ok and added.reason == auto.DIAMOND_BY_HAND and auto.state.sell.is_empty(), "a new rule is refused with the reason: " + str(added.get("reason", "")))
	check(auto.set_target("sell", boots_name, boot, true).ok, "a normal piece can be registered")
	# A rule saved before this decision.
	var next: Dictionary = auto.state.duplicate(true)
	next.sell.push_front({"name":hero_name, "id":piece, "keep":0, "identity":auto._identity(hero_name, piece)})
	check(auto.save_settings(next).ok, "the older rule is saved")
	await _save_worker()
	world._load_game(true)
	await frames(6)
	check(auto.state.sell.size() == 2 and auto.contains("sell", hero_name, piece), "it loads unchanged")
	var host := AutoHost.new()
	host.world = world
	host.hud = world.hud
	var listing: Control = AUTO_ROW.new()
	host.add_child(listing)
	root.add_child(host)
	listing.configure(host, "sell")
	evidence["settings list"] = listing.summary.text
	check(listing.summary.text.contains("판매 안 함(" + auto.DIAMOND_BY_HAND) and listing.summary.text.count("판매 안 함(") == 1, "the settings list says why, for that rule only")
	host.queue_free()
	var both: Dictionary = auto.maintenance.preview(false, true)
	check(both.ok and both.cart.size() == 1 and both.cart[0].name == boots_name and str(both.skipped).contains(auto.DIAMOND_BY_HAND), "maintenance and schedule plan: only the normal piece")
	var plan: Dictionary = auto.preview("sell")
	var purse: Array = [world.gold, world.inventory.get("다이아", 0)]
	var done: Dictionary = auto.execute("sell", str(plan.get("stamp", "")))
	await _save_worker()
	check(done.ok and world.item_instances.has(piece) and not world.item_instances.has(boot) and world.gold > purse[0] and world.inventory.get("다이아", 0) == purse[1], "the normal piece is sold for adena, the hero piece stays: " + str(done.get("reason", "")))
	check(auto.contains("sell", hero_name, piece) and auto.set_target("sell", hero_name, piece, false).ok, "the rule stays until the player removes it")

func _marked(reference: String) -> bool:
	var hit: Dictionary = ui._inventory_view._hits.get(reference, {})
	if not check(hit.get("native_slot_scene") is Node2D, "the bag builds the slot of " + reference): return false
	var mark: Variant = hit.native_slot_scene.source_nodes.get(MARKERS.EQUIPPED)
	return is_instance_valid(mark) and mark.is_visible_in_tree()

func _bag_mark() -> void:
	var record: Dictionary = world.source_item_definition(STONE).get("native_record", {})
	if world._find_catalog_item_record(str(record.name)).is_empty(): world.catalog_db["아이템"].append(record)
	world._index_catalog_item_sources()
	if not check(SUPPLY.commit(world, [{"item_class_id":STONE, "amount":2, "bless_raw":1, "enchant":0}], {"kind":"shop_points_test", "initial_level_origin":"twilight_debug_default_zero"}), "two stones"): return
	await _save_worker()
	var bag: Object = world.hud.lineage_inventory_ui
	var stones: Array = world.domination_stones.bag_stones().map(func(entry: Dictionary) -> String: return str(entry.instance_id))
	if not check(stones.size() == 2, "both can be worn"): return
	var worn: String = str(record.name) + "@@@" + stones[0]
	var twin: String = str(record.name) + "@@@" + stones[1]
	world.hud.toggle_inventory()
	await frames(8)
	if not check(world.hud.original_inventory_is_open() and not _marked(worn) and not _marked(twin), "the open bag marks neither"): return
	# Worn while the bag is open: the built slots take the mark.
	check(world.domination_stones.equip(stones[0], 1).ok, "one is worn in slot 2")
	await frames(6)
	evidence["stone marks"] = [_marked(worn), _marked(twin), bag._is_item_equipped(worn), bag._is_item_equipped(twin)]
	check(_marked(worn) and not _marked(twin) and bag._is_item_equipped(worn) and not bag._is_item_equipped(twin), "the mark is on exactly the worn stone")
	check(bag.item_action_kind(worn) == "해제" and bag.item_action_kind(twin) != "해제", "its action is 해제")
	await shot("bag-stone")
	bag._select_item(worn)
	bag._activate_selected()
	await frames(6)
	check(not world.domination_stones.is_extra_equipped(stones[0]) and world.item_instances.has(stones[0]) and not _marked(worn), "해제 takes it off and the mark goes")
	world.hud.toggle_inventory()
	await frames()
