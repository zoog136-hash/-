extends "res://tests/shop_purchase523_test.gd"
## A draw bought in the shop opens the draw screen over it, and the shop is
## staged again right after. The new shop scene became the last child, and the
## touch router goes by tree order: 66 % of the draw screen's touches changed the
## hidden shop's tab or opened its quantity keypad instead of the card.
## Always: the place kept in the tree. With the original pack, actual Main and
## real touches: draws opened and closed at places of the shop below; then the
## shop's tab, card, keypad, question, purchase and result; the shop staged again
## (minute refresh) under the draw screen, the keypad and the question.
const CALM = preload("res://tests/support/touch_calm.gd")
## Two of them were cards of the shop below, two its tabs and list.
const LOST: Array[Vector2] = [Vector2(570,130),Vector2(1230,270),Vector2(490,430),Vector2(1010,550)]
var world: Node
var hud_ui: Object
var shop: Object

func run() -> void:
	kept_place()
	await real_main()
	print("SHOP_UNDER_DRAW_SCREEN_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, evidence.has("owners"), "draw screen over the shop with real touches on actual Main")))
	quit(0 if failures.is_empty() else 1)

func npc_store(_world: Node, _ctl: Object) -> void: pass

func kept_place() -> void:
	var parent := Node2D.new()
	var nodes: Array[Node2D] = []
	for index: int in 4:
		nodes.append(Node2D.new())
		if index < 3: parent.add_child(nodes[index])
	var other := Node2D.new()
	parent.add_child(nodes[3])
	SHOP_WINDOW._keep_place(parent, nodes[3], nodes[1])
	check(nodes[3].get_index() == 1 and nodes[2].get_index() > nodes[3].get_index() and nodes[0].get_index() == 0, "a shop staged again takes the place of the old one")
	parent.add_child(other)
	SHOP_WINDOW._keep_place(parent, other, null)
	check(other.get_index() == parent.get_child_count() - 1, "a shop opened for the first time lies on top")
	parent.free()

func frames(count: int) -> void:
	for index: int in count: await process_frame

func draw_screen() -> Object: return hud_ui.feature_window("card_gacha_result")

func question() -> Node:
	var dialog: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
	return dialog if dialog != null and "confirm_button" in dialog else null

func confirm_point() -> Vector2:
	var button: Control = question().confirm_button
	return button.get_global_transform_with_canvas() * (button.size * 0.5)

func card_point(offer: int) -> Vector2:
	var products: Array = shop.call("_products")
	for index: int in shop.get("_cards"):
		if int(products[index].id) == offer: return button_point(routable_button(shop.get("_cards")[index]))
	return Vector2.INF

## Card, keypad and question by touches; `between` runs after each opening.
func buy(offer: int, between: Callable = Callable()) -> bool:
	shop.set("last_purchase", {})
	await CALM.wait(self)
	await tap(card_point(offer)); await frames(3)
	if not check(shop.calculator.is_open(), "the card %d opens the keypad" % offer): return false
	if between.is_valid(): await between.call()
	await CALM.wait(self)
	await tap(keypad_point(shop.calculator, "Btn_Select")); await frames(3)
	if not check(question() != null, "the keypad asks once more"): return false
	if between.is_valid(): await between.call()
	await CALM.wait(self)
	await tap(confirm_point()); await frames(5)
	return check(shop.get("last_purchase").get("ok", false), "one touch on 확인 buys %d: %s" % [offer,str(shop.get("last_purchase").get("reason",""))])

func stage_again() -> void:
	shop.call("_reopen_tabs", shop.get("_panel").get_ref())
	shop.refresh_times()
	await frames(2)

## Who gets a touch first, by the router's own candidates and order.
func owners() -> Dictionary:
	var found: Array = []
	hud_ui.call("_collect_native_buttons", hud_ui.get("_coordinates"), found)
	var count: Dictionary = {}
	var size: Vector2 = root.get_visible_rect().size
	for y: int in range(10, int(size.y), 20):
		for x: int in range(10, int(size.x), 20):
			var owner: String = "nobody"
			for button: Variant in found:
				if not is_instance_valid(button) or not button.call("_input_available") or not button.call("_hit_viewport", Vector2(x, y)): continue
				owner = "shop" if shop.get("_scene").is_ancestor_of(button) else "draw" if draw_screen()._scene.is_ancestor_of(button) else "other"
				break
			count[owner] = int(count.get(owner, 0)) + 1
	return count

func settled() -> void:
	var until: int = Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < until and draw_screen().is_open() and (not draw_screen().page_open() or not draw_screen()._pending_faces.is_empty()): await process_frame

func untouched(tab: int) -> bool:
	return shop.is_open() and shop.tab == tab and not shop.calculator.is_open() and question() == null

func cash_shop(main: Node, ctl: Object) -> void:
	world = main
	hud_ui = ctl
	world.gold = 2000000000
	world.inventory["다이아"] = 100000
	world.hud.open_shop(); await frames(5)
	shop = ctl.get("_shop_window")
	if not check(shop != null and shop.is_open(), "상점 opens"): return
	shop.select_tab(0); await frames(3)
	var draw: int = -1
	for index: int in shop.get("_cards"):
		var id: int = int(shop.call("_products")[index].id)
		for relation: Dictionary in world.source_shop.catalog._related("MarketPurchaseProduct", id):
			if draw < 0 and int(world.source_shop.catalog.record("MarketProduct", int(relation.MarketProductID)).get("UnitID", 0)) == RUNTIME.DRAW_UNIT and world.source_shop.quote(id, 1).get("ok", false): draw = id
	if not check(draw >= 0, "카드&장비 sells a draw for 다이아"): return
	# Two draws: opened and closed at the four places.
	for round: int in 2:
		if not await buy(draw): return
		if not check(draw_screen().is_open() and not draw_screen().page_open(), "the draw screen waits with a closed card"): return
		if round == 1: await stage_again()
		var seen: Dictionary = owners()
		evidence["owners" if round == 0 else "owners_after_refresh"] = seen
		check(seen.size() == 1 and int(seen.get("draw", 0)) > 2000, "every place belongs to the draw screen " + str(seen))
		await CALM.wait(self)
		await tap(LOST[round * 2]); await frames(4)
		check(draw_screen().page_open(), "a touch at %s opens the card" % LOST[round * 2])
		check(untouched(0), "and the shop below keeps its tab and opens nothing")
		await settled()
		await CALM.wait(self)
		await tap(LOST[round * 2 + 1]); await frames(4)
		check(not draw_screen().is_open(), "the next touch at %s closes the draw screen" % LOST[round * 2 + 1])
		check(untouched(0), "the shop is back as it was")
	# The shop itself, on another tab.
	var tab: int = -1
	var offer: int = -1
	for at: int in shop.tabs.size():
		if offer >= 0 or at == 0: continue
		shop.select_tab(at); await frames(2)
		for index: int in shop.get("_cards"):
			var id: int = int(shop.call("_products")[index].id)
			if offer < 0 and root.get_visible_rect().has_point(card_point(id)) and world.source_shop.quote(id, 1).get("ok", false):
				tab = at
				offer = id
	if not check(offer >= 0, "another tab sells something payable"): return
	shop.select_tab(0); await frames(3)
	await CALM.wait(self)
	await tap(button_point(first_button(shop.get("_tab_content").get_child(tab), true))); await frames(3)
	check(shop.tab == tab, "a touch on a tab shows it")
	evidence["offer"] = [str(shop.tabs[tab].name), offer]
	var orders: int = world.source_shop.state.orders.size()
	if not await buy(offer, stage_again): return
	check(world.source_shop.state.orders.size() == orders + 1, "bought once, although the shop was staged again under the keypad and the question")
	var receipt: Variant = shop.get("_receipt")
	check(is_instance_valid(receipt) and receipt.is_visible_in_tree(), "the purchase result lies over the shop")
	if is_instance_valid(receipt):
		await CALM.wait(self)
		await tap(LOST[2]); await frames(3)
		check(not shop.calculator.is_open() and shop.tab == tab, "and takes the touches")
		if is_instance_valid(receipt) and not receipt.is_queued_for_deletion(): receipt.dismiss()
	await frames(3)
	check(shop.is_open(), "the shop stays open")
	# Opened again while it is open: over what was opened since.
	var later := Node2D.new()
	hud_ui.get("_coordinates").add_child(later)
	shop.open(hud_ui.get("_coordinates"), shop.get("_panel").get_ref())
	await frames(2)
	check(shop.get("_scene").get_index() > later.get_index(), "a shop opened again lies on top")
	later.queue_free()
