extends SceneTree
## 축복의 성수(대) #117304 of the 상점 (MarketPurchase 84211 for 명예 코인, 89634
## for 고급 상점 주화): the symbol (문양) owner's material, given as a count
## (counted_waters523.gd), or as entries beside entries.
## Always: a water is never a payment, and one purchase holds at most one
## original stack, refused before anything is paid.
## With the original pack, on actual Main: exactly these two offers became
## buyable; the keypad's MAX is what the purchase accepts; a refused or unsaved
## purchase keeps every coin; a full bag leaves an order that can be received;
## a piece used from the bag adds the original 축복 포인트; a fresh Main reads the
## points and the count left from the save.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const RUNTIME = preload("res://scripts/shop/source523_shop_runtime.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const TOUCH = preload("res://tests/shop_purchase523_test.gd")
const MARK = "SHOP_HOLY_WATER_RESULT"
const HOLY = 117304
const DAILY = 84211 # one a day
const FREE = 89634 # no limit of its own
const STACK = 9999
## The most of one offer a purchase holds (source523_shop_catalog.payment_quote).
const MOST = 1000
## The waters the symbol owner keeps (tests/items523_bless_points_test.gd).
const WATERS: Array[int] = [117284,117294,117304,118143,163724,163734,163744,197491,197501,197511]
## Event waters of merchants, and a dated one.
const EVENTS: Array[int] = [257321,271494,280101,287608,300402,308714,318131,348498,168024]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var ran: bool = false
var w: Node
var shop: Object
var key: String = ""

class Definitions extends RefCounted:
	func record(_table: String, id: int) -> Dictionary: return {"ID":id,"TestItem":false,"Name":"","DescID":1}

class Host extends Node:
	var item_instances: Dictionary = {}

## _resolve itself is the real one; only the original rows are given.
class Rules extends RUNTIME:
	func _native_supply_binding(_id: int, _bless: int) -> Dictionary:
		return {"name":"unit","record":{"type":"문양 재료"},"native_supply":true,"symbol_material":true,"stack_limit":STACK}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_HOLY_WATER_FAIL ", label)
	return ok

func _initialize() -> void: run.call_deferred()

func frames(count: int) -> void:
	for i: int in count: await process_frame

func finish() -> void:
	print(MARK, " ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, ran, "original shop offers on actual Main")))
	quit(0 if failures.is_empty() else 1)

func rules() -> void:
	var host := Host.new()
	var made := Rules.new()
	made.world = host
	made.catalog = Definitions.new()
	check(made._resolve(made._token(4, HOLY, STACK), true, {}, 0).get("ok") == true, "one whole stack is given")
	check(made._resolve(made._token(4, HOLY, STACK + 1), true, {}, 0).get("ok") == false, "more than a stack is refused")
	check(made._resolve(made._token(4, HOLY, 1), false, {"unit":5}, 0).get("ok") == false, "the units are no payment")
	made.world = null
	host.free()

func units() -> Array:
	return w.item_instances.keys().filter(func(id: Variant) -> bool: return w.item_instances[id].get("name") == key)

## Nothing but the count: no entry per piece.
func counted() -> bool: return units().is_empty()

func held() -> int: return int(w.inventory.get(key, 0))

## Coins for `count` of the offer, through the owners of the coins.
func fund(offer: int, count: int) -> String:
	var price: Dictionary = shop.catalog.payment_quote(offer, 1)
	for source: Dictionary in shop.catalog.currency(int(price.class_id)).sources:
		var paid: Dictionary = shop._resolve(shop._token(int(source.UnitID), int(source.ClassID), 1), false, w.inventory, 0)
		if not paid.get("ok", false): continue
		var name: String = str(paid.binding.name)
		var missing: int = int(price.total) * count - int(w.inventory.get(name, 0))
		if missing > 0 and paid.binding.get("native_debit", false):
			check(INVENTORY.commit(w, [{"item_class_id":int(source.ClassID),"amount":missing,"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}), "coins for %d" % offer)
		elif missing > 0: w.inventory[name] = int(price.total) * count
		return name
	return ""

## Every coin, unit, order and count a refused purchase must leave alone.
func owned() -> Array:
	return [w.inventory.duplicate(), w.item_instances.keys(), w.gold, shop.state.orders.size(), shop.state.purchases.duplicate(true), int(w.growth.state.points)]

func refused(offer: int, count: int, label: String) -> void:
	for delivery: int in [RUNTIME.Delivery.BAG_OR_BOX, RUNTIME.Delivery.BAG, RUNTIME.Delivery.BOX]:
		var before: Array = owned()
		var answer: Dictionary = shop.buy(offer, count, delivery)
		check(answer.get("ok") == false and owned() == before and not shop._busy, "%s: nothing is paid or ordered (%s)" % [label, str(answer.get("reason"))])

func offers() -> void:
	var made: Dictionary = RUNTIME.CashPackages.definition(HOLY)
	check(made.get("kind") != "bag", "the water is no box")
	for id: int in WATERS:
		check(shop._resolve(shop._token(4, id, 1), true, w.inventory, 0).get("ok") == true, "#%d can be given" % id)
		check(shop._resolve(shop._token(4, id, 1), false, w.inventory, 0).get("ok") == false, "#%d is no payment" % id)
		for bless: int in [2, 3]: check(shop._native_supply_binding(id, bless).is_empty(), "#%d has no bless state %d" % [id, bless])
	for id: int in EVENTS: check(shop._resolve(shop._token(4, id, 1), true, w.inventory, 0).get("ok") == false, "event water #%d stays refused" % id)
	# Every offer of the original table that gives a water.
	var sold: Array = []
	var kept: Dictionary = {}
	for row: Dictionary in SOURCE.rows("MarketPurchase_Korean"):
		var offer: Dictionary = shop.catalog.market_offer(int(row.ID))
		if offer.is_empty() or not offer.products.any(func(link: Dictionary) -> bool: return int(link.product.definition.get("UnitID", 0)) == 4 and int(link.product.definition.get("ClassID", 0)) in WATERS): continue
		fund(int(row.ID), 1)
		var quote: Dictionary = shop.quote(int(row.ID), 1)
		if quote.get("ok", false): sold.append(int(row.ID))
		else: kept[str(quote.get("reason"))] = int(kept.get(str(quote.get("reason")), 0)) + 1
	evidence["sold"] = sold
	evidence["not_sold"] = kept
	check(sold == [DAILY, FREE], "exactly the two listed offers sell (%s)" % str(sold))
	var rows: Array = SOURCE.rows("MerchantGoods").filter(func(row: Dictionary) -> bool: return int(row.ItemClassID) in WATERS)
	check(rows.is_empty(), "no merchant sells a kept water")

func purchases() -> void:
	# Too few coins, an unsaved purchase, then the real one.
	for offer: int in [DAILY, FREE]:
		var coin: String = fund(offer, 3)
		var price: int = int(shop.catalog.payment_quote(offer, 1).total)
		if offer == FREE:
			refused(offer, 4 + int(w.inventory[coin]) / price, "too few coins")
		w.equipment_collections.test_save_writer = func(_path: String, _data: Dictionary) -> Error: return ERR_FILE_CANT_WRITE
		refused(offer, 1, "%d not saved" % offer)
		w.equipment_collections.test_save_writer = Callable()
		var count: int = 1 if offer == DAILY else 3
		var coins: int = int(w.inventory[coin])
		var before: int = held()
		var bought: Dictionary = shop.buy(offer, count, RUNTIME.Delivery.BAG_OR_BOX)
		check(bought.get("ok") == true and bought.get("delivered") == true, "%d is bought (%s)" % [offer, str(bought.get("reason"))])
		check(coins - int(w.inventory.get(coin, 0)) == price * count and held() - before == count and counted(), "%d ×%d: %d %s for %d counted waters" % [offer, count, price * count, coin, count])
	refused(DAILY, 1, "a second one on the same day")

func keypad() -> void:
	var coin: String = fund(FREE, MOST + 500)
	refused(FREE, MOST + 1, "more than one purchase holds")
	check(shop.quote(FREE, MOST).get("ok") == true, "the most is offered")
	w.hud.open_shop()
	await frames(6)
	var window: Object = w.hud.original_main_ui_controller._shop_window
	if not check(window != null and window.is_open(), "the original shop window opens"): return
	var opened: Dictionary = window._buy(FREE)
	check(opened.get("calculator") == true and window.calculator.maximum == MOST, "the keypad ends where the purchase does (%s)" % str(opened))
	window.calculator.press_max()
	check(window.calculator.value == MOST, "MAX enters it")
	window.calculator.cancel()
	await frames(2)
	# Two through the keypad and the question.
	window._buy(FREE)
	window.calculator.press_digit(2)
	var before: int = held()
	var coins: int = int(w.inventory[coin])
	window.calculator.select()
	await frames(3)
	check(await TOUCH.confirm_sale(self, w.hud), "the purchase is asked once more")
	await frames(3)
	check(held() - before == 2 and coins - int(w.inventory[coin]) == 96, "two bought with the keypad (%d units, %d coins)" % [held() - before, coins - int(w.inventory[coin])])
	if is_instance_valid(window._receipt) and window._receipt.has_method("dismiss"): window._receipt.dismiss()
	w.hud._close_workspace()
	await frames(2)

func full_bag() -> void:
	var bag: Control = w.hud.lineage_inventory_ui
	w.inventory = w.inventory.duplicate(); w.item_instances = w.item_instances.duplicate()
	for id: String in units(): w.item_instances.erase(id)
	w.inventory.erase(key)
	var names: Array = []
	for row: Dictionary in w.hud.lineage_inventory_ui.catalog_data.get("아이템", []):
		if bag._project_entries(w.inventory, w.item_instances, {}, {}, {}).size() >= bag._slot_capacity(): break
		var name: String = str(row.get("name", ""))
		if w.inventory.has(name) or w.inventory.size() > 2000 or row.get("slot") != "material" or w.item_weight_index.get(name, 1) != 0: continue
		w.inventory[name] = 1
		names.append(name)
	var size: int = bag._project_entries(w.inventory, w.item_instances, {}, {}, {}).size()
	if check(size >= bag._slot_capacity(), "the bag is full (%d of %d)" % [size, bag._slot_capacity()]):
		var bought: Dictionary = shop.buy(FREE, 1, RUNTIME.Delivery.BAG_OR_BOX)
		check(bought.get("ok") == true and bought.get("delivered") == false and held() == 0, "a full bag leaves the order in 보관함 (%s)" % str(bought.get("reason")))
		check(shop.claim(str(bought.get("order_id"))).get("ok") == false and shop.state.orders[bought.order_id].status == "pending", "it waits while the bag is full")
		for name: String in names: w.inventory.erase(name)
		check(shop.claim(str(bought.get("order_id"))).get("ok") == true and held() == 1 and counted(), "and is received as a count when there is room")
	# The most one purchase holds can be received from 보관함 as well.
	fund(FREE, MOST)
	var order: Dictionary = shop.buy(FREE, MOST, RUNTIME.Delivery.BOX)
	var had: int = held()
	check(order.get("ok") == true and shop.claim(str(order.get("order_id"))).get("ok") == true and held() - had == MOST and counted(), "%d from 보관함 are received as a count" % MOST)

func file_size() -> int: return FileAccess.get_file_as_bytes(w.save_path()).size()

## The most one purchase holds, too heavy a bag, and older entries.
func many() -> void:
	var coin: String = fund(FREE, MOST)
	w._save_game(true)
	var size: int = file_size()
	var before: Array = [held(), int(w.inventory[coin])]
	var started: int = Time.get_ticks_usec()
	var bought: Dictionary = shop.buy(FREE, MOST, RUNTIME.Delivery.BAG_OR_BOX)
	evidence["most_ms"] = snappedf((Time.get_ticks_usec() - started) / 1000.0, 0.1)
	check(bought.get("delivered") == true and held() == int(before[0]) + MOST and int(before[1]) - int(w.inventory.get(coin, 0)) == 48 * MOST and counted(), "%d at once beside a count: %d coins, one count of %d" % [MOST, 48 * MOST, held()])
	w._finish_background_save(true)
	evidence["file_bytes"] = [size, file_size()]
	check(file_size() < size + 4000, "the save hardly grows (%d -> %d)" % [size, file_size()])
	refused(FREE, 1, "no coins left")
	# Too heavy a bag: the order waits in 보관함, or is refused for the bag alone.
	fund(FREE, 3)
	var heavy: String = ""
	for name: String in w.item_weight_index:
		if int(w.item_weight_index[name]) > int(w.item_weight_index.get(heavy, 0)) and w._enhancement_kind_for_record(w._find_catalog_item_record(name)).is_empty(): heavy = name
	@warning_ignore("integer_division")
	w.inventory[heavy] = w._carrying_capacity() * int(w.carried_weight.scale) / int(w.carried_weight.unit(heavy, w.item_weight_index)) + 1
	var full: Array = owned()
	check(shop.buy(FREE, 1, RUNTIME.Delivery.BAG).get("ok") == false and owned() == full, "too heavy: nothing is paid for the bag alone")
	var had: int = held()
	var order: Dictionary = shop.buy(FREE, 1, RUNTIME.Delivery.BAG_OR_BOX)
	check(order.get("ok") == true and order.get("delivered") == false and held() == had, "too heavy: the order waits in 보관함 (%s)" % str(order.get("reason")))
	w.inventory.erase(heavy)
	check(shop.claim(str(order.get("order_id"))).get("ok") == true and held() == had + 1 and counted(), "and is received afterwards")
	# Entries of an older save, one of them locked: each new piece gets its own.
	w.mark_ownership_changed()
	w.inventory[key] = 2
	for uid: String in ["older1", "older2"]: w.item_instances[uid] = {"name":key,"level":0,"record":w.growth.source523.item_record(HOLY)}
	w._set_item_locked(key + "@@@older1", true)
	check(shop.buy(FREE, 2, RUNTIME.Delivery.BAG_OR_BOX).get("delivered") == true and held() == 4 and units().size() == 4, "beside a locked entry the 2 bought ones get entries (%d, %d)" % [held(), units().size()])
	var points: int = int(w.growth.state.points)
	for uid: String in units():
		if uid != "older1": w.growth.execute("recharge", uid, 1, int(w.growth.state.revision))
	check(int(w.growth.state.points) == points + 3000 and held() == 1 and units() == ["older1"], "and all but the locked one are used")
	w._set_item_locked(key + "@@@older1", false)
	check(w._save_game(true) == OK, "saved")
	w._load_game(true)
	await frames(10)
	w.set_process(false)
	shop = w.source_shop
	shop.test_clock = func() -> int: return 1798081200
	check(held() == 1 and counted(), "unlocked it becomes the count at the next load")
	fund(FREE, 5)
	check(shop.buy(FREE, 5, RUNTIME.Delivery.BAG_OR_BOX).get("delivered") == true and held() == 6 and counted(), "5 more join the count")

func use_and_reload() -> void:
	var charge: Dictionary = w.growth.source523.plain_recharge(w, w._find_catalog_item_record(key))
	var bag: Control = w.hud.lineage_inventory_ui
	w.hud.refresh_inventory(w.inventory)
	if not w.hud.original_inventory_is_open(): w.hud.toggle_inventory()
	await frames(20)
	var before: Array = [int(w.growth.state.points), held()]
	bag._select_item(key)
	bag._activate_selected()
	await frames(20)
	check(int(charge.amount) == 1000 and [int(w.growth.state.points), held()] == [int(before[0]) + 1000, int(before[1]) - 1] and counted(), "one from the bag adds 1000 축복 포인트 (%s -> %s)" % [str(before), str([w.growth.state.points, held()])])
	var left: Array = [int(w.growth.state.points), held()]
	check(w._save_game(true) == OK, "saved")
	w._finish_background_save(true)
	w.queue_free()
	await frames(4)
	if not await enter(): return
	check([int(w.growth.state.points), held()] == left and counted() and w.patch523_owner_state_problem.is_empty(), "a fresh Main has the points and the count (%s, %s)" % [str(left), str([w.growth.state.points, held()])])
	check(shop.quote(DAILY, 1).get("ok") == false, "and the used-up day")

func enter() -> bool:
	w = load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene = w
	w.save_timer = -100000
	await frames(2)
	if not check(QA.enter_game(w, "기사"), "actual Main map entry"): return false
	await QA.wait_for_aden_source(self, w)
	w.set_process(false)
	w.field_population.set_process(false)
	w._clear_monsters()
	shop = w.source_shop
	shop.test_clock = func() -> int: return 1798081200 # 2026-12-24 12:00 KST
	return true

func run() -> void:
	rules()
	if not PRESENCE.definitions():
		finish()
		return
	if DisplayServer.get_name() == "headless": root.size = Vector2i(1280, 720)
	if not await enter():
		finish()
		return
	w.level = 90
	key = str(w._catalog_item_from_source_id("m523:item:%d" % HOLY).get("name", ""))
	offers()
	purchases()
	await keypad()
	full_bag()
	await many()
	await use_and_reload()
	ran = true
	finish()
