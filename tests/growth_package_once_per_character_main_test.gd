extends SceneTree
## 빛나는 성장 패키지 #110853: one purchase per character for its whole life
## (user rule 2026-12-21; the original text says 계정 당 매월 4회, and the 523
## tables hold no restriction row for it: source523_cash_market.gd
## ONCE_PER_CHARACTER).
## Always (no original files): the rule covers that offer only, and an earlier
## purchase record of any quantity counts as bought, also after the save's
## history compaction.
## With the pack (--source523-pack) on actual Main at 2000x897, through the
## original shop window by touch: the keypad ends at 1; the purchase takes
## 1,200 다이아 once; the card then shows the original Nd_Slot_Off state with
## the client's "구매 완료"; a second tap and direct calls are refused with no
## debit and no state change; save and reload keep it; another character of the
## same account can buy; a character whose save already holds several purchases
## is completed and its record is unchanged.
##   TWILIGHT_GROWTH_PACKAGE_SHOT=<png> also writes a picture of the bought card
##   (needs a display).
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const CLASSES = preload("res://scripts/characters/class_catalog.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const CASH = preload("res://scripts/shop/source523_cash_market.gd")
const RUNTIME = preload("res://scripts/shop/source523_shop_runtime.gd")
const SHOP = preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
const SHOPQA = preload("res://tests/shop_purchase523_test.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const OFFER: int = 110853
const PRICE: int = 1200
const FUNDS: int = 10000
const DIAMOND: String = "다이아"
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("GROWTH_PACKAGE_ONCE_FAIL: ", label)
	return ok

func frames(count: int = 3) -> void:
	for i: int in count: await process_frame

func finish() -> void:
	ACCOUNT.session.clear()
	print("GROWTH_PACKAGE_ONCE_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, pack_ran, "original shop window purchase on actual Main")))
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	rules()
	if PRESENCE.definitions() and not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty(): await original()
	finish()

func rules() -> void:
	check(CASH.ONCE_PER_CHARACTER.keys() == [OFFER], "the user rule covers this offer only")
	check(int(CASH.entry(OFFER).get("diamonds", 0)) == PRICE, "the recorded price is unchanged")
	var state: Dictionary = RUNTIME.fresh_state()
	check(not CASH.purchase_completed(OFFER, state), "a new character has not bought it")
	state.purchases[str(OFFER)] = [{"at":1, "quantity":3}, {"at":2, "quantity":1}]
	state.purchases["110913"] = [{"at":1, "quantity":1}]
	check(CASH.purchase_completed(OFFER, state), "an earlier purchase of any quantity counts")
	check(not CASH.purchase_completed(110913, state), "another bought offer keeps its own rule")
	RUNTIME.compact_history(state, 4000000000)
	check(CASH.purchase_completed(OFFER, state), "the record outlives the history compaction")

func open_main(id: String, store: RefCounted) -> Node:
	if not check(store.open().get("ok", false) and store.select_character(id).get("ok", false), "character selected"): return null
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	world.player.set_physics_process(false)
	world.save_timer = -100000
	await frames(4)
	return world

func close_main(world: Node) -> void:
	world.queue_free()
	await frames(3)

func diamonds(world: Node) -> int: return int(world.inventory.get(DIAMOND, 0))

func tap(node: Variant, label: String) -> bool:
	var point: Vector2 = SHOPQA.button_point(node)
	if not check(point.is_finite() and root.get_visible_rect().has_point(point), label + " is on the screen"): return false
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 3
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames()
	return true

func open_shop(world: Node) -> RefCounted:
	var controller: Node = world.hud.original_main_ui_controller
	world.hud.open_shop()
	await frames(4)
	var view: RefCounted = controller._shop_window
	if not check(view != null and view.is_open(), "the original shop window opens"): return null
	for index: int in view.tabs.size():
		if view.tabs[index].products.has(OFFER): view.select_tab(index)
	await frames()
	return view if check(not card(view).is_empty(), "the package card is listed") else null

func card(view: RefCounted) -> Dictionary:
	for index: int in view.products.size():
		if int(view.products[index].id) != OFFER: continue
		var width: float = SHOP.COLUMN_WIDTH
		@warning_ignore("integer_division")
		view._scroll = clampf(-width * float(maxi(0, index / 2 - 1)), view._scroll_min, 0.0)
		view._content.position.x = view._scroll
		view._sync_cards()
		if view._cards.has(index): return {"scene":view._cards[index]}
	return {}

func shows_purchased(view: RefCounted) -> bool:
	var nodes: Dictionary = card(view).scene.source_nodes
	var off: Variant = nodes.get(SHOP.SLOT_OFF)
	if not off is Node or not off.is_visible_in_tree(): return false
	var label: Variant = nodes.get(SHOP.SLOT_OFF_TEXT)
	return label is Node and label.is_visible_in_tree() and str(label.get_meta("source_text").original_options.text) == SHOP.purchased_label()

func refused_everywhere(world: Node, label: String) -> void:
	var shop: RefCounted = world.source_shop
	var balance: int = diamonds(world)
	var state: Dictionary = shop.state.duplicate(true)
	var bag: Dictionary = world.inventory.duplicate(true)
	for quantity: int in [1, 2, 1000]:
		check(not shop.quote(OFFER, quantity).get("ok", true), "%s: quote ×%d is refused" % [label, quantity])
		for delivery: int in [RUNTIME.Delivery.BOX, RUNTIME.Delivery.BAG, RUNTIME.Delivery.BAG_OR_BOX]:
			check(not shop.buy(OFFER, quantity, delivery).get("ok", true), "%s: buy ×%d delivery %d is refused" % [label, quantity, delivery])
	for other: Variant in CASH.entry(OFFER).duplicate_store_purchase_ids:
		check(not shop.buy(int(other), 1).get("ok", true), "%s: the other store's row %d is refused" % [label, int(other)])
	check(diamonds(world) == balance and shop.state == state and world.inventory == bag, label + ": no debit, goods or record")

func original() -> void:
	pack_ran = true
	root.size = Vector2i(2000, 897)
	if not check(not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "isolated user directory"): return
	check(str(DEF.row("UITextData_Korean", 51218).get("Description", "")).strip_edges() == CASH.PURCHASED_REASON, "the refusal is the client's own line 51218")
	check(SHOP.purchased_label() == "구매 완료", "the card label is the client's own line 54752")
	ACCOUNT.session.clear()
	var classes = CLASSES.new()
	if not check(classes.configure(), "class catalog"): return
	var store = ACCOUNT.new()
	if not check(store.open().get("ok", false), "account opens"): return
	var ids: Array[String] = []
	for row: Array in [["성장하나", 1], ["성장둘", 2], ["성장셋", 3]]:
		var made: Dictionary = store.create_character(row[0], row[1], 1, classes)
		if not check(made.get("ok", false), "character %s" % row[0]): return
		ids.append(str(made.id))
	# First character: buy by touch.
	var world: Node = await open_main(ids[0], store)
	if world == null: return
	world.inventory[DIAMOND] = FUNDS
	world._update_hud()
	check(world._save_game(true) == OK, "funded save")
	var shop: RefCounted = world.source_shop
	var offer: Dictionary = shop.catalog.market_offer(OFFER)
	check(offer.restrictions.is_empty(), "the original tables hold no restriction row")
	var quote: Dictionary = shop.quote(OFFER, 1)
	check(quote.get("ok", false) and int(quote.payment.amount) == PRICE, "one for 1,200 다이아: " + str(quote.get("reason", "")))
	check(not shop.quote(OFFER, 2).get("ok", true) and not shop.buy(OFFER, 2).get("ok", true) and diamonds(world) == FUNDS, "two at once are refused before the first purchase")
	check(int(shop.quote(110913, 2).get("quantity", 0)) == 2, "빛나는 보호 패키지 keeps its own quantity")
	var view: RefCounted = await open_shop(world)
	if view == null: await close_main(world); return
	check(not card(view).scene.source_nodes.has(SHOP.SLOT_OFF), "the card is for sale before the purchase")
	if not await tap(SHOPQA.routable_button(card(view).scene), "the package card"): await close_main(world); return
	if not check(view.calculator.is_open() and view.calculator.maximum == 1, "the quantity keypad ends at 1"): await close_main(world); return
	view.calculator.press_max()
	view.calculator.step(1)
	view.calculator.press_digit(9)
	check(view.calculator.value == 1, "MAX, + and digits stay at 1")
	view.calculator.select()
	check(await SHOPQA.confirm_sale(self, world.hud), "the purchase is asked once more")
	await frames(4)
	check(view.last_purchase.get("ok", false) and int(view.last_purchase.get("quantity", 1)) == 1, "bought: " + str(view.last_purchase.get("reason", "")))
	check(diamonds(world) == FUNDS - PRICE, "1,200 다이아 were paid once")
	check(shop.state.purchases.get(str(OFFER), []).size() == 1, "one purchase record")
	if is_instance_valid(view._receipt): view._receipt.dismiss()
	await frames()
	check(shows_purchased(view), "the card shows the original 구매 완료 state")
	await shot()
	var before: int = diamonds(world)
	if await tap(SHOPQA.routable_button(card(view).scene), "the bought card"):
		check(not view.calculator.is_open() and diamonds(world) == before, "a second tap opens no keypad and pays nothing")
	check(view._buy(OFFER).get("refused", "") == CASH.PURCHASED_REASON, "the second tap says it is already bought")
	refused_everywhere(world, "same session")
	view.close()
	check(world._save_game(true) == OK, "save after the purchase")
	await close_main(world)
	# Reload the same character.
	world = await open_main(ids[0], store)
	if world == null: return
	check(diamonds(world) == FUNDS - PRICE and CASH.purchase_completed(OFFER, world.source_shop.state), "reload keeps the balance and the purchase")
	refused_everywhere(world, "after reload")
	view = await open_shop(world)
	if view != null:
		check(shows_purchased(view), "the reloaded card shows 구매 완료")
		view.close()
	await close_main(world)
	# Another character of the account.
	world = await open_main(ids[1], store)
	if world == null: return
	check(not CASH.purchase_completed(OFFER, world.source_shop.state), "another character has not bought it")
	world.inventory[DIAMOND] = FUNDS
	view = await open_shop(world)
	if view != null:
		check(not card(view).scene.source_nodes.has(SHOP.SLOT_OFF), "its card is for sale")
		view.close()
	check(world.source_shop.buy(OFFER, 1).get("ok", false) and diamonds(world) == FUNDS - PRICE, "another character buys its own")
	refused_everywhere(world, "second character")
	check(world._save_game(true) == OK, "second character saves")
	await close_main(world)
	# A save from before the rule, with several purchases.
	world = await open_main(ids[2], store)
	if world == null: return
	var earlier: Array = [{"at":1790000000, "quantity":2}, {"at":1797000000, "quantity":3}]
	world.source_shop.state.purchases[str(OFFER)] = earlier.duplicate(true)
	world.inventory[DIAMOND] = FUNDS
	check(world._save_game(true) == OK, "earlier save written")
	await close_main(world)
	world = await open_main(ids[2], store)
	if world == null: return
	var kept: int = 0
	for row: Dictionary in world.source_shop.state.purchases.get(str(OFFER), []): kept += int(row.quantity)
	check(kept == 5 and diamonds(world) == FUNDS, "the earlier purchases and funds are kept")
	refused_everywhere(world, "earlier save")
	await close_main(world)
	# Back to the first character after the switches.
	world = await open_main(ids[0], store)
	if world == null: return
	check(diamonds(world) == FUNDS - PRICE and CASH.purchase_completed(OFFER, world.source_shop.state), "switching characters keeps the first one's purchase")
	await close_main(world)

func shot() -> void:
	var path: String = OS.get_environment("TWILIGHT_GROWTH_PACKAGE_SHOT")
	if path.is_empty() or DisplayServer.get_name() == "headless": return
	await frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
