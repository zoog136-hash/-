extends SceneTree
## MAX on the shop keypad of a 뽑기 offer entered every draw the 다이아 can pay
## (415 of "11회") and the purchase was refused: one purchase draws at most 110
## (source523_inventory_tickets.MAX_MARKET_DRAWS). The keypad now ends there.
## Actual Main with the original pack at 2000x897, by touch in the original
## shop window: 상급 변신 뽑기 11회 (1331) ends at 10 and MAX buys 110 draws for
## 12,000 다이아 once; 1회 (1321) ends at 110; a poor wallet still limits it.
## Without the pack: skipped.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const TICKETS = preload("res://scripts/shop/source523_inventory_tickets.gd")
const ELEVEN: int = 1331
const ONE: int = 1321
const DIAMOND := "다이아"
var world: Node
var hud: Node
var shop: RefCounted
var checks: int = 0
var failures: Array[String] = []
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_DRAW_KEYPAD_MAX_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func run() -> void:
	if PRESENCE.definitions():
		root.size = Vector2i(2000, 897)
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		hud = world.hud
		await frames(6)
		if check(QA.enter_game(world), "character ready"):
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			if is_instance_valid(hud.original_main_ui_controller):
				pack_ran = true
				await original()
		world.queue_free()
		await frames()
	print("SHOP_DRAW_KEYPAD_MAX_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures}, pack_ran, "뽑기 keypad by touch in the original shop window")))
	quit(0 if failures.is_empty() else 1)

func button(node: Node, method: String, argument: int = -1) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == method and source._input_available() and (argument < 0 or source._activation.get_bound_arguments() == [argument]): return source._input_area
	for child: Node in node.get_children():
		var found: Control = button(child, method, argument)
		if found != null: return found
	return null

func press(method: String, argument: int = -1) -> bool:
	var target: Control = button(hud, method, argument)
	if not check(target != null, "%s %d is on the screen" % [method, argument]): return false
	var at: Vector2 = target.get_global_transform_with_canvas() * (target.size * 0.5)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames()
	return true

func fund(amount: int) -> void:
	world.inventory[DIAMOND] = amount
	world.mark_ownership_changed()
	world._update_hud()

func original() -> void:
	fund(500000)
	hud.open_shop()
	await frames(8)
	shop = hud.original_main_ui_controller._shop_window
	if not check(shop != null and shop.is_open(), "the original shop window opens"): return
	for index: int in shop.tabs.size(): if shop.tabs[index].products.has(ELEVEN): shop.select_tab(index)
	await frames()
	if not await press("_buy", ONE): return
	check(shop.calculator.maximum == TICKETS.MAX_MARKET_DRAWS, "1회 ends at 110: %d" % shop.calculator.maximum)
	shop.calculator.close()
	await frames()
	fund(2500)
	if not await press("_buy", ELEVEN): return
	check(shop.calculator.maximum == 2, "2,500 다이아 pay two: %d" % shop.calculator.maximum)
	shop.calculator.close()
	await frames()
	fund(500000)
	if not await press("_buy", ELEVEN) or not await press("press_max"): return
	check(shop.calculator.value == 10, "MAX of 11회 is 10: %d" % shop.calculator.value)
	if not await press("select"): return
	check(await preload("res://tests/shop_purchase523_test.gd").confirm_sale(self, world.hud), "the purchase is asked once more")
	await frames(8)
	var bought: Dictionary = shop.last_purchase
	check(bought.get("ok", false), "MAX is bought: %s" % str(bought.get("reason", "")))
	check(int(world.inventory.get(DIAMOND, 0)) == 500000 - 12000, "12,000 다이아 are paid once: %d left" % int(world.inventory.get(DIAMOND, 0)))
	check((bought.get("draw_results", []) as Array).size() == TICKETS.MAX_MARKET_DRAWS, "110 cards are drawn: %d" % (bought.get("draw_results", []) as Array).size())
