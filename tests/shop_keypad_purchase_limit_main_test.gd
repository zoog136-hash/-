extends SceneTree
## MAX on the shop keypad of an offer with an original 구매 한도 entered what
## the 다이아 can pay and the purchase was refused ("계정 구매 한도를
## 초과합니다"). The keypad now ends at what is left of the limit.
## Always: the search over a fake quote. With the original pack, actual Main at
## 2000x897 through the original shop window: a fresh character gets the whole
## limit, after buying 3 the rest, MAX buys exactly that, then the offer is
## refused; a poor wallet still limits it. No offer rule changes.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SHOP = preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
const OFFERS: Dictionary = {111444:8, 111693:8}
const DIAMOND := "다이아"
var world: Node
var shop: RefCounted
var checks: int = 0
var failures: Array[String] = []
var pack_ran: bool = false

class FakeRuntime extends Object:
	var most: int = 7
	var asked: int = 0
	func quote(_id: int, quantity: int) -> Dictionary:
		asked += 1
		return {"ok":quantity <= most}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_KEYPAD_LIMIT_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if check(SHOP.new().has_method("purchasable"), "the keypad asks for the purchasable amount"): search()
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		await frames(6)
		if check(QA.enter_game(world), "character ready"):
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			if is_instance_valid(world.hud.original_main_ui_controller):
				pack_ran = true
				await original()
		world.queue_free()
		await frames()
	print("SHOP_KEYPAD_LIMIT_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures}, pack_ran, "offers with a 구매 한도 in the original shop window")))
	quit(0 if failures.is_empty() else 1)

func search() -> void:
	var fake := FakeRuntime.new()
	var window: RefCounted = SHOP.new()
	for row: Array in [[1000, 7, 7], [5, 7, 5], [7, 7, 7], [8, 7, 7], [1000, 1, 1], [1, 7, 1], [0, 7, 0], [1000, 999, 999]]:
		fake.most = row[1]
		fake.asked = 0
		var found: int = window.call("purchasable", fake, 1, row[0])
		check(found == row[2] and fake.asked <= 11, "wallet %d, limit %d -> %d (%d quotes)" % [row[0], row[1], found, fake.asked])
	fake.free()

func fund(amount: int) -> void:
	world.inventory[DIAMOND] = amount
	world.mark_ownership_changed()
	world._update_hud()

func most(id: int) -> int:
	shop._moved = 0.0
	var opened: Dictionary = shop._buy(id)
	var value: int = shop.calculator.maximum if shop.calculator.is_open() else -1
	if value < 0: print("SHOP_KEYPAD_LIMIT_CLOSED ", id, " ", opened)
	return value

func original() -> void:
	fund(5000000)
	world.hud.open_shop()
	await frames(8)
	shop = world.hud.original_main_ui_controller._shop_window
	if not check(shop != null and shop.is_open(), "the original shop window opens"): return
	for id: int in OFFERS:
		var limit: int = OFFERS[id]
		var offer: Dictionary = world.source_shop.catalog.market_offer(id)
		var rows: Array = offer.restrictions.filter(func(row: Dictionary) -> bool: return int(row.MarketRestrictionTypeId) == 3)
		check(rows.size() == 1 and int(rows[0].Value) == limit, "%d: the original limit is %d" % [id, limit])
		for index: int in shop.tabs.size(): if shop.tabs[index].products.has(id): shop.select_tab(index)
		await frames()
		fund(5000000)
		check(most(id) == limit, "%d: a fresh character's keypad ends at %d" % [id, limit])
		shop.calculator.close()
		await frames()
		fund(3000)
		var price: int = int(world.source_shop.quote(id, 1).payment.amount)
		@warning_ignore("integer_division")
		check(most(id) == mini(limit, 3000 / price), "%d: 3,000 다이아 still limit it" % id)
		shop.calculator.close()
		await frames()
		fund(5000000)
		check(shop.purchase(3, id).get("ok", false) or shop.last_purchase.get("ok", false), "%d: three are bought" % id)
		await frames()
		check(most(id) == limit - 3, "%d: %d are left" % [id, limit - 3])
		shop.calculator.press_max()
		check(shop.calculator.value == limit - 3, "%d: MAX enters what is left" % id)
		shop.calculator.close()
		await frames()
		var before: int = int(world.inventory[DIAMOND])
		shop.purchase(limit - 3, id)
		check(shop.last_purchase.get("ok", false) and before - int(world.inventory[DIAMOND]) == price * (limit - 3), "%d: MAX is bought and paid once: %s" % [id, str(shop.last_purchase.get("reason", ""))])
		await frames()
		check(most(id) == -1 and not world.source_shop.quote(id, 1).ok, "%d: the used-up limit opens no keypad" % id)
