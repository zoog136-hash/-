extends SceneTree
## Elixir_All 엘릭서 제조 tab (user 2026-12-07 "세부 UI까지 전부 적용해"):
## the original Btn_ElixirProduction_Off shows when an ElixirCraft recipe
## exists in the world's crafting and a tap opens the existing production
## window focused on that recipe.
##   godot --headless --path <repo> --script res://tests/elixir_production_tab_test.gd
##   [-- --source523-pack=<installed pack with the UI add-on>]  real taps
const PACK = preload("res://scripts/boot/source523_pack.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const ELIXIR = preload("res://scripts/ui/original_ui/source_main_half_elixir_window.gd")
const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const ROOT := "UI/Elixir/Elixir_All.csb"
var checks: int = 0
var failures: Array[String] = []

class FakeCrafting extends RefCounted:
	var recipes: Dictionary = {}

class FakeWorld extends RefCounted:
	var crafting := FakeCrafting.new()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("ELIXIR_PRODUCTION_TAB_FAIL: " + label)

func arg(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var fake := FakeWorld.new()
	check(ELIXIR.elixir_recipe_ids(fake).is_empty() and ELIXIR.elixir_recipe_ids(null).is_empty(), "no elixir recipe, no tab")
	var text: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_stat_window.gd")
	check(text.contains("ELIXIR.elixir_recipe_ids(world())"), "the stat page shows the same 제조 tab")
	var base: String = arg("--source523-pack=")
	if not base.is_empty(): await _real(base)
	print("ELIXIR_PRODUCTION_TAB_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"real_input_checked":not base.is_empty()}, not base.is_empty(), "original 제조 tab on actual Main")))
	quit(0 if failures.is_empty() else 1)

func frames(n: int) -> void:
	for i: int in n: await process_frame

func find_named(node: Node, scene: String, name: String) -> Node:
	if node.has_meta("original_ui_source") and str(node.name) == name and str(node.get_meta("original_ui_source").get("scene", "")) == scene and node is CanvasItem and (node as CanvasItem).is_visible_in_tree(): return node
	for child: Node in node.get_children():
		var found: Node = find_named(child, scene, name)
		if found != null: return found
	return null

func center_of(node: Node) -> Vector2:
	var queue: Array[Node] = [node]
	while not queue.is_empty():
		var n: Node = queue.pop_front()
		var area: Variant = n.get("_input_area")
		if area is Control and is_instance_valid(area): return (area as Control).get_global_transform_with_canvas() * ((area as Control).size * 0.5)
		queue.append_array(n.get_children())
	return Vector2(-1, -1)

func tap(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = at; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(5)

func _real(base: String) -> void:
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	check(read.ok and PACK.apply(PACK.selections(base, read.descriptor, PACK.read_addons(base))).ok, "installed pack applied")
	HOST.refresh()
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	var hud: Node = null
	for _frame: int in 1500:
		hud = world.get("hud")
		if bool(world.get("current523_aden_play_active")) and is_instance_valid(hud) and is_instance_valid(hud.get("original_main_ui_controller")) and bool(hud.get("original_main_ui_controller").get("_has_player_values")): break
		await process_frame
	var controller: Node = hud.get("original_main_ui_controller") if is_instance_valid(hud) else null
	check(is_instance_valid(controller), "the original main UI is bound")
	if not is_instance_valid(controller):
		world.free()
		return
	if bool(hud.get("class_picker_initial")): hud.call("complete_class_selection")
	await frames(20)
	world.set("save_timer", -100000)
	check(SOURCE_ROWS.rows("ElixirCraft").size() > 0, "the original ElixirCraft rows load")
	var ids: Array[String] = ELIXIR.elixir_recipe_ids(world)
	check(not ids.is_empty(), "the world's crafting owns an elixir recipe")
	hud.call("open_half_elixir")
	await frames(10)
	check(controller.feature_window_is_open("half_elixir"), "the original 엘릭서 window opens")
	var tab: Node = find_named(root, ROOT, "Btn_ElixirProduction_Off")
	check(tab != null, "Btn_ElixirProduction_Off is drawn")
	if tab != null:
		await tap(center_of(tab))
		await frames(10)
		check(not controller.feature_window_is_open("half_elixir"), "the tab leaves the 엘릭서 window")
		check(controller.production_window_is_open(), "the original production window opens")
		const CRAFT = preload("res://scripts/ui/renewal_crafting.gd")
		check(str(CRAFT.last_focus.get("recipe_id", "")) == ids[0] and bool(CRAFT.last_focus.get("focused", false)), "the production window focuses the first elixir recipe")
	hud.call("_close_workspace")
	world.free()
	await frames(3)
