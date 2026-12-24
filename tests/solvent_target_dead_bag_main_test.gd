extends SceneTree
## Using a 용해제 turns the bag into a target choice. Until the bag was closed
## every item it cannot dissolve (potions, scrolls, common gear) and the 용해제
## itself then took taps without any marker, message or way back. Now such a
## tap says why, the 용해제 tapped again ends the choice and items work as
## usual, and gear it can dissolve still opens the original confirmation.
## Actual Main with the original pack at 2000x897, by touch in the original
## bag; nothing is spent. Without the pack: skipped.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const SOLVENT: int = 117534
const TARGET: int = 435
const POTION: int = 385
var world: Node
var hud: Node
var bag: Control
var checks: int = 0
var failures: Array[String] = []
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SOLVENT_TARGET_BAG_FAIL: ", label)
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
	print("SOLVENT_TARGET_BAG_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures}, pack_ran, "용해제 target choice by touch in the original bag")))
	quit(0 if failures.is_empty() else 1)

func slot(node: Node, item_class_id: int) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree(): return null
	if node.has_meta("source_button"):
		var source: Variant = node.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method()) == "select_reference" and str(source._activation.get_bound_arguments()[0]).get_slice("@@@", 0).ends_with("원본#%d" % item_class_id): return source._input_area
	for child: Node in node.get_children():
		var found: Control = slot(child, item_class_id)
		if found != null: return found
	return null

## Touches the item's slot once; returns the message it gave.
func tap(item_class_id: int) -> String:
	hud.message_label.text = ""
	var target: Control = slot(hud, item_class_id)
	if not check(target != null, "#%d is in the open bag" % item_class_id): return ""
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

func held(item_class_id: int) -> int:
	for name: Variant in world.inventory: if str(name).ends_with("원본#%d" % item_class_id): return int(world.inventory[name])
	return 0

func original() -> void:
	bag = hud.lineage_inventory_ui
	var grants: Array = [SOLVENT, TARGET].map(func(id: int) -> Dictionary: return {"item_class_id":id, "amount":3 if id == SOLVENT else 1, "bless_raw":1, "enchant":0})
	if not check(INV.commit(world, grants, {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), "a 상급 용해제 and gear it dissolves"): return
	world._update_hud()
	if not hud.original_inventory_is_open(): hud.toggle_inventory()
	await frames(8)
	if not check(hud.original_inventory_is_open(), "the original bag opens"): return
	world.mp = 0
	await tap(SOLVENT)
	check((await tap(SOLVENT)).contains("용해할 아이템을 선택"), "the 용해제 asks for its target")
	for label: String in ["first", "second"]:
		check((await tap(POTION)).begins_with("용해할 수 없는 아이템입니다."), "a potion's %s tap says why" % label)
	check(held(POTION) == 10 and not bag._solvent_reference.is_empty(), "it is not used, the choice stays open")
	check((await tap(SOLVENT)).contains("취소") and bag._solvent_reference.is_empty(), "the 용해제 tapped again ends the choice")
	await tap(POTION)
	await tap(POTION)
	await frames(6)
	check(held(POTION) == 9, "the potion is used as usual again: %d left" % held(POTION))
	await tap(SOLVENT)
	await tap(SOLVENT)
	check((await tap(TARGET)).is_empty(), "gear it can dissolve is simply selected")
	await tap(TARGET)
	check(hud.original_main_ui_controller.get("_dissolve_popup") != null and hud.original_main_ui_controller._dissolve_popup.is_open(), "and its second tap opens the original confirmation")
	check(held(SOLVENT) == 3 and held(TARGET) == 1, "nothing is spent before the confirmation")
