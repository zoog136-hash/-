extends SceneTree
## 모두 맡기기 put 다이아, 마일리지 and 수호석 into the 창고: the wallet read 0
## in the HUD and the shops. They are balances (the original IntangibleClass
## 다이아 2 / 마일리지 1, no ItemClass to store) and the bag never lists them.
## Actual Main at 2000x897: the 소지품 side does not list them, a direct
## deposit is refused with a message, and a balance an older build stored is
## still listed and taken out whole. With the original pack 모두 맡기기 and
## 모두 찾기 are pressed by touch in the original storage window; the other
## items still move and the balances survive save and reload.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const WALLETS: Array[String] = ["다이아", "마일리지", "수호석"]
var world: Node
var hud: Node
var checks: int = 0
var failures: Array[String] = []
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WAREHOUSE_WALLET_FAIL: ", label)
	return ok

func frames(count: int = 4) -> void:
	for i: int in count: await process_frame

func start() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	hud = world.hud
	await frames(6)
	world.save_timer = -100000
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)

func balances() -> Array: return WALLETS.map(func(name: String) -> int: return int(world.inventory.get(name, 0)))
func stored() -> Array: return WALLETS.map(func(name: String) -> int: return int(world.warehouse.stacks.get(name, 0)))

func run() -> void:
	root.size = Vector2i(2000, 897)
	await start()
	if check(QA.enter_game(world), "character ready"):
		await rules()
		if PRESENCE.definitions() and is_instance_valid(hud.original_main_ui_controller):
			pack_ran = true
			await original()
	print("WAREHOUSE_WALLET_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures}, pack_ran, "모두 맡기기 / 모두 찾기 by touch in the original storage window")))
	world.queue_free()
	await frames()
	quit(0 if failures.is_empty() else 1)

func rules() -> void:
	for name: String in WALLETS: world.inventory[name] = 250
	world.mark_ownership_changed()
	hud.open_warehouse()
	await frames()
	var screen: Object = hud.transaction_view
	if not check(is_instance_valid(screen) and screen.has_method("rows_for"), "the 창고 screen opens"): return
	var listed: Array = screen.rows_for(true).map(func(row: Dictionary) -> String: return str(row.name))
	check(not listed.any(func(name: String) -> bool: return name in WALLETS), "the 소지품 side lists no wallet balance: " + str(listed))
	for name: String in WALLETS:
		hud.message_label.text = ""
		world._warehouse_transfer(name, 99, "deposit", "")
		check(int(world.inventory[name]) == 250 and not world.warehouse.stacks.has(name) and str(hud.message_label.text).contains("창고에 보관할 수 없습니다"), "%s is refused with a reason: %s" % [name, hud.message_label.text])
	# A save whose 창고 already holds them (모두 맡기기 of an older build).
	for name: String in WALLETS:
		world.inventory[name] = 0
		world.warehouse.stacks[name] = 250
	world.mark_ownership_changed()
	var held: Array = screen.rows_for(false).map(func(row: Dictionary) -> String: return str(row.name))
	check(WALLETS.all(func(name: String) -> bool: return name in held), "stored balances stay listed on the 창고 side")
	for name: String in WALLETS:
		for amount: int in [99, 99, 52]: world._warehouse_transfer(name, amount, "withdraw", "")
	check(balances() == [250, 250, 250] and stored() == [0, 0, 0], "stored balances are taken out whole: %s / %s" % [balances(), stored()])
	hud._close_workspace()
	await frames()

func button(method: String, argument: String = "", node: Node = null) -> Control:
	if node == null: node = hud
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == method and (argument.is_empty() or argument in str(source._activation.get_bound_arguments())) and source._input_available(): return source._input_area
	for child: Node in node.get_children():
		var found: Control = button(method, argument, child)
		if found != null: return found
	return null

func press(method: String, argument: String = "") -> bool:
	var target: Control = button(method, argument)
	if not check(target != null, "%s %s is on the screen" % [method, argument]): return false
	var at: Vector2 = target.get_global_transform_with_canvas() * (target.size * 0.5)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(8)
	return true

func original() -> void:
	var items: int = 0
	for name: Variant in world.inventory: if not str(name) in WALLETS: items += int(world.inventory[name])
	if not check(items > 0, "the new character holds items"): return
	hud.open_warehouse()
	await frames(8)
	if not check(hud.original_main_ui_controller._storage_window != null and hud.original_main_ui_controller._storage_window.is_open(), "the original storage window opens"): return
	if not await press("_batch_requested", "bag") or not await press("_accept"): return
	check(balances() == [250, 250, 250] and stored() == [0, 0, 0], "모두 맡기기 leaves the wallet: %s / %s" % [balances(), stored()])
	var left: int = 0
	for name: Variant in world.inventory: if not str(name) in WALLETS: left += int(world.inventory[name])
	check(left == 0, "모두 맡기기 still stores the %d items: %d left" % [items, left])
	if await press("_batch_requested", "store") and await press("_accept"):
		var back: int = 0
		for name: Variant in world.inventory: if not str(name) in WALLETS: back += int(world.inventory[name])
		check(back == items, "모두 찾기 returns them: %d of %d" % [back, items])
	hud._close_workspace()
	check(world._save_game(true) == OK, "saved")
	world.queue_free()
	await frames()
	await start()
	check(balances() == [250, 250, 250] and stored() == [0, 0, 0], "reload keeps the balances: %s" % [balances()])
