extends SceneTree
## 제 작 pressed without the materials did nothing: no confirmation, no
## message. Drawn disabled is a look, so the tap answers with the client's own
## line (UIErrorTextData_Korean 30808 "재료가 부족합니다.") and the first short
## material, or the quote's own reason when the materials are there (아데나).
## Actual Main with the original pack at 2000x897, by touch in the original
## 제작 window; nothing is spent, and with everything held the button opens
## the confirmation as before. Without the pack: skipped.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const RECIPE := "patch523:1002"
var world: Node
var hud: Node
var window: RefCounted
var checks: int = 0
var failures: Array[String] = []
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CRAFT_BUTTON_REASON_FAIL: ", label)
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
	print("CRAFT_BUTTON_REASON_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures}, pack_ran, "제 작 by touch in the original 제작 window")))
	quit(0 if failures.is_empty() else 1)

func button(node: Node) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == "_craft_requested" and source._input_available(): return source._input_area
	for child: Node in node.get_children():
		var found: Control = button(child)
		if found != null: return found
	return null

func press() -> String:
	hud.message_label.text = ""
	var target: Control = button(hud)
	if not check(target != null, "제 작 takes a touch"): return ""
	var at: Vector2 = target.get_global_transform_with_canvas() * (target.size * 0.5)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames()
	return str(hud.message_label.text)

func confirming() -> bool: return hud.get_node("Root").get_node_or_null("TwilightConfirmation") != null

func original() -> void:
	hud.open_crafting()
	await frames(8)
	window = hud.original_main_ui_controller._production_window
	if not check(window != null and window.is_open(), "the original 제작 window opens"): return
	window._select(RECIPE)
	await frames()
	var gold: int = world.gold
	var bag: Dictionary = world.inventory.duplicate(true)
	var said: String = await press()
	check(said.begins_with("재료가 부족합니다.") and said.contains("보유 0 / 필요 "), "a short material is named: \"%s\"" % said)
	check(not confirming() and world.gold == gold and world.inventory == bag, "nothing is asked or spent")
	var grants: Array = []
	for row: Dictionary in window._material_rows(world, world._craft_quote(RECIPE, 1)):
		var id: int = int(str(row.get("source_id", "")).get_slice(":", 2))
		if id > 0: grants.append({"item_class_id":id, "amount":int(row.required), "bless_raw":1, "enchant":0})
	if not check(grants.size() == 3 and INV.commit(world, grants, {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), "the 3 materials are held: %s" % [grants]): return
	var cost: int = int(world._craft_quote(RECIPE, 1).get("cost", 0))
	world.gold = 0
	window.refresh()
	await frames()
	if cost > 0:
		said = await press()
		check(not said.is_empty() and not said.begins_with("재료가 부족합니다. 최고급") and not confirming(), "without 아데나 the quote's reason is shown: \"%s\"" % said)
	world.gold = maxi(gold, cost)
	window.refresh()
	await frames()
	said = await press()
	check(confirming(), "with everything held the confirmation opens: \"%s\"" % said)
