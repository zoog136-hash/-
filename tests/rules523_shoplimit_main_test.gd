extends SceneTree
## 드래곤의 용옥 on actual Main with the original pack (user decision 2026-12-24):
## MarketPurchase 69682 sells ItemClass 195112 for 1,000,000 아데나, its
## two-factor account restriction (type 19) is waived for that offer only, the
## blessing panel's button uses that item, and an older 124662 stays as it is.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PURCHASE := 69682
const ITEM := 195112
const OLD_ITEM := 124662
const KEY := "드래곤의 용옥 · 원본#195112"
const DAY := 86400
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_SHOPLIMIT_FAIL: ", label)
	return ok

func frames(count: int) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(1280, 720)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		await frames(6)
		if check(QA.enter_game(world, "기사"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.field_population.set_process(false)
			pack_ran = true
			original_rows()
			only_this_case()
			await shop_window()
			var old_key: String = old_item()
			buy()
			await use_and_reload(old_key)
		world.queue_free()
		await frames(4)
	print("RULES523_SHOPLIMIT_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "드래곤의 용옥 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func held(key: String = KEY) -> int: return int(world.inventory.get(key, 0))
func remaining() -> int: return int(world.ain_service.dragon_orb_expires_at) - int(Time.get_unix_time_from_system())
func shown() -> String: return str(world.hud.message_label.text)
func button() -> Button: return world.hud.v20_ain_item_buttons["드래곤의 용옥"]

func original_rows() -> void:
	var offer: Dictionary = world.source_shop.catalog.market_offer(PURCHASE)
	var payment: Dictionary = offer.payment
	check([int(payment.UnitID), int(payment.ClassID), int(payment.Amount)] == [201, 1, 1000000], "the original price is 1,000,000 adena")
	check(offer.products.size() == 1 and int(offer.products[0].product.definition.ClassID) == ITEM and int(offer.products[0].product.definition.Amount) == 1, "the offer gives one 195112")
	check(offer.restrictions.map(func(row: Dictionary) -> int: return int(row.MarketRestrictionTypeId)) == [19], "its only restriction is type 19")
	check(SOURCE.related("MarketPurchaseRestriction", "MarketPurchaseId", PURCHASE).size() == 1, "one original restriction row")

## Type 19 of another purchase and another type of this one still refuse, and
## the test-item rule still refuses every other test item.
func only_this_case() -> void:
	var shop: Object = world.source_shop
	var offer: Dictionary = shop.catalog.market_offer(PURCHASE)
	var kept: Array = shop.catalog.market_purchase_restrictions(offer)
	check(kept.is_empty() and shop.catalog.market_offer(PURCHASE).restrictions.size() == 1, "the waiver leaves the original offer as it is")
	var other: Dictionary = offer.duplicate(true)
	other.purchase.ID = 54204
	check(shop.catalog.market_purchase_restrictions(other).size() == 1, "type 19 of another purchase stays")
	check(not shop._restrictions(54204, other.restrictions, 1).ok, "and refuses it")
	var changed: Dictionary = offer.duplicate(true)
	changed.restrictions[0].MarketRestrictionTypeId = 12
	check(shop.catalog.market_purchase_restrictions(changed).size() == 1, "another restriction type of this purchase stays")
	check(not shop._products(other, 1).ok, "another purchase cannot give the test-marked row")
	check(not shop._resolve({"unit_id":4, "class_id":139931, "amount":1}, true, world.inventory, int(world.gold)).ok, "another test 용옥 is not given")

func shop_window() -> void:
	var controller: Object = world.hud.original_main_ui_controller
	if not check(is_instance_valid(controller) and controller.can_open_shop_window(), "the original shop window is available"): return
	world.gold = 2500000
	world.hud.open_shop()
	await frames(5)
	var window: Object = controller._shop_window
	var tab: int = -1
	for index: int in window.tabs.size():
		if PURCHASE in window.tabs[index].products: tab = index
	if check(tab >= 0, "the shop lists the offer"):
		window.select_tab(tab)
		await frames(2)
		window._moved = 0.0
		var asked: Dictionary = window._buy(PURCHASE)
		check(asked.get("calculator") == true and int(asked.get("maximum", 0)) == 2, "the purchase opens for what 2,500,000 adena pays, with no other limit: " + str(asked))
		if window.calculator.is_open():
			window.calculator.press_digit(1)
			window.calculator.select()
			check(held() == 0 and int(world.gold) == 2500000, "nothing is paid before the question is answered")
			await preload("res://tests/shop_purchase523_test.gd").confirm_sale(self, world.hud)
			await frames(3)
			check(window.last_purchase.get("ok") == true and held() == 1 and int(world.gold) == 1500000, "bought through the window: " + str(window.last_purchase.get("reason", "")))
			var receipt: Variant = window.get("_receipt")
			if is_instance_valid(receipt) and receipt.has_method("_close"): receipt.call("_close")
	window.close()
	world.hud._close_workspace()
	await frames(2)
	world.inventory.erase(KEY)

func old_item() -> String:
	var key: String = str(world._catalog_item_from_source_id("m523:item:%d" % OLD_ITEM).get("name", ""))
	if not check(not key.is_empty() and key != KEY, "the old item has its own record"): return ""
	var given: Dictionary = world.stage_source_item_grants([{"item_class_id":OLD_ITEM, "amount":2, "bless_raw":1, "enchant":0}], {"kind":"shoplimit_test"}, true)
	if given.get("ok", false):
		world.inventory = given.overrides.inventory
		world.item_instances = given.overrides.item_instances
	else: world.inventory[key] = 2
	evidence["old_item"] = {"key":key, "stack":given.get("ok", false)}
	return key

func buy() -> void:
	var shop: Object = world.source_shop
	world.gold = 999999
	check(not shop.buy(PURCHASE, 1, 1).ok and int(world.gold) == 999999 and held() == 0, "999,999 adena is refused")
	world.gold = 4000000
	var bought: Dictionary = shop.buy(PURCHASE, 3, 1)
	check(bought.get("ok") == true and int(world.gold) == 1000000 and held() == 3, "three cost 3,000,000: " + str(bought.get("reason", "")))
	var boxed: Dictionary = shop.buy(PURCHASE, 1, 0)
	check(boxed.get("ok") == true and held() == 3 and int(world.gold) == 0, "a fourth goes to the storage box")
	var claimed: Dictionary = shop.claim(str(boxed.get("order_id", "")))
	check(claimed.get("ok") == true and held() == 4, "and is received: " + str(claimed.get("reason", "")))
	check(world._inventory_weight_units() >= 0 and int(world.item_weight_index.get(KEY, -1)) == 0, "the original weight 0 is indexed")
	check(world._warehouse_refusal(KEY, "deposit", "").is_empty(), "it may be stored, as the original says: " + world._warehouse_refusal(KEY, "deposit", ""))

func use_and_reload(old_key: String) -> void:
	world.ain_service.dragon_orb_expires_at = 0
	world._update_ain_hud()
	check(not button().disabled and button().text.ends_with("보유 4"), "the panel button counts the item on sale: " + button().text)
	button().pressed.emit()
	await frames(2)
	check(held() == 3 and absi(remaining() - 30 * DAY) <= 5, "one use gives 30 days: %d" % remaining())
	check(world.ain_service.snapshot().dragon_orb_active, "드래곤의 보호 is active")
	check(shown().contains("드래곤의 보호 버프 적용 중 (30일 남음)"), "the use is told in the original words: " + shown())
	world.ain_service.blessing = 200
	var green: Dictionary = world.ain_service.snapshot()
	world.ain_service.blessing = 0
	var kept: Dictionary = world.ain_service.snapshot()
	check(kept.stage == 1 and kept.exp_rate == green.exp_rate and kept.adena_rate == green.adena_rate, "with blessing 0 the benefits of 1-200 stay")
	var expiry: int = world.ain_service.dragon_orb_expires_at
	world.ain_service.dragon_orb_expires_at = 0
	check(world.ain_service.snapshot().stage == 0, "and only the 용옥 keeps them")
	world.ain_service.dragon_orb_expires_at = expiry
	check(button().disabled, "no second use while more than a day is left")
	world._on_inventory_item_activated(KEY)
	check(held() == 3 and absi(remaining() - 30 * DAY) <= 5, "the bag refuses it too and keeps it")
	check(shown().contains("신규 용옥은 기존 용옥 기간 만료 24시간 전부터 재사용이 가능합니다."), "with the original sentence: " + shown())
	check(world._save_game(true) == OK, "saved")
	var expires: int = world.ain_service.dragon_orb_expires_at
	world.inventory.erase(KEY)
	world.ain_service.dragon_orb_expires_at = 0
	await world._load_game(true)
	check(held() == 3 and int(world.ain_service.dragon_orb_expires_at) == expires, "the save keeps the 용옥 and the time left")
	if not old_key.is_empty():
		check(held(old_key) == 2, "the old 124662 stack is unchanged")
	world.ain_service.dragon_orb_expires_at = int(Time.get_unix_time_from_system()) + DAY - 60
	world._update_ain_hud()
	check(not button().disabled, "reuse opens in the last 24 hours")
	button().pressed.emit()
	await frames(2)
	check(held() == 2 and absi(remaining() - 30 * DAY) <= 5, "reuse starts 30 new days")
	world.inventory.erase(KEY)
	world.ain_service.dragon_orb_expires_at = 0
	world._update_ain_hud()
	check(button().disabled, "without the item on sale the button is off")
	world._on_ain_item_requested("드래곤의 용옥")
	check(old_key.is_empty() or held(old_key) == 2, "and it never takes the old one")
