extends SceneTree
## Unspent stat points no longer replace the original character window with
## the TWILIGHT one (user report 2026-11-29 "종종 이런 화면도 나오고": tabs
## 장비/스탯/클래스, 기본 스테이터스 · 남은 포인트 1 · 상한 50, a "보스 기술"
## label over it). The original CharacterInfo_StatInfo page opens with points
## to spend; its 능력치 엘릭서 button (Btn_ElixirInfo, Label_Guide: "스탯 /
## 능력치 투자 및 초기화를 진행하시려면 하단 아래 왼쪽 버튼을 터치해주세요")
## opens the original Elixir_Tab_StatInfo_Group_Stat page
## (source_main_stat_window.gd) whose Btn_Up/Btn_Down stage points and 스탯
## 결정 sends them through the existing stat request. With the original UI
## selected, a refused character page is held instead of showing the TWILIGHT
## window, and the 보스 기술 button hides under HUD windows.
##   godot --headless --path <repo> --script res://tests/stat_points_original_route_test.gd
##   [-- --source523-pack=<installed pack with the UI add-on>]  real touches
const VIEW = preload("res://scripts/ui/original_ui/source_main_character_view.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_stat_window.gd")
const PANEL = preload("res://scripts/ui/patch523_npc_panel.gd")
const CONTROLLER = preload("res://scripts/ui/original_ui/source_main_hud.gd")
const PACK = preload("res://scripts/boot/source523_pack.gd")
const HOST = preload("res://scripts/maps/current523_host.gd")
const ROW := "UI/Elixir/Elixir_List_Stat.csb"
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("STAT_POINTS_ROUTE_FAIL: " + label)

func arg(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

class FakeWorld extends Node:
	var stat_points: int = 3
	var bonus_stat_cap_extension: int = 0
	var str_stat: int = 49
	var dex_stat: int = 12
	var con_stat: int = 16
	var int_stat: int = 8
	var wis_stat: int = 10
	var cha_stat: int = 9
	var requests: Array[String] = []
	func spend(stat: String) -> void:
		requests.append(stat)
		var property: String = stat.to_lower() + "_stat"
		if stat_points <= 0 or int(get(property)) >= 50 + bonus_stat_cap_extension: return
		set(property, int(get(property)) + 1)
		stat_points -= 1

class FakeHud extends Node:
	signal stat_increase_requested(stat_name: String)
	var character_state: Dictionary = {"stat_points":3,"str":55,"dex":12,"con":16,"int":8,"wis":10,"cha":9}
	var messages: Array[String] = []
	func show_message(text: String) -> void: messages.append(text)

class QuietPanel extends "res://scripts/ui/patch523_npc_panel.gd":
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass

class FakeController extends Node:
	var open: bool = false
	func any_window_open() -> bool: return open

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_owner_rule()
	_staging()
	_boss_button()
	await _held_by_hud()
	var base: String = arg("--source523-pack=")
	if not base.is_empty(): await _real_touches(base)
	print("STAT_POINTS_ROUTE_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"real_input_checked":not base.is_empty()}, not base.is_empty(), "stat point touches on the original character window")))
	quit(0 if failures.is_empty() else 1)

## The stats page is not refused while points are unspent.
func _owner_rule() -> void:
	var hud := FakeHud.new()
	for points: int in [0, 1, 40]:
		hud.character_state.stat_points = points
		check(VIEW._owner_actions_supported(hud).get("ok", false), "the original stats page opens with %d unspent points" % points)
	hud.character_state.stat_points = 1.0
	check(not VIEW._owner_actions_supported(hud).get("ok", false), "a non-integer point count is still refused")
	check(VIEW._unspent_points(hud) == 1, "the Sp_New mark reads the unspent points")
	hud.free()
	check(CONTROLLER.FEATURE_WINDOW_PATHS.get("stat_points") == "res://scripts/ui/original_ui/source_main_stat_window.gd", "the stat page is a registered original feature window")
	var window = WINDOW.new()
	check(window.required_members() == ["UI/Elixir/Elixir_All.csb", ROW, "UI/Elixir/Elixir_List_Button.csb"], "the stat page needs Elixir_All, Elixir_List_Stat and the tab row")

## Up/Down stage within the points and the base cap; 스탯 결정 sends each
## staged point through stat_increase_requested.
func _staging() -> void:
	var world := FakeWorld.new()
	var hud := FakeHud.new()
	world.add_child(hud)
	root.add_child(world)
	hud.stat_increase_requested.connect(world.spend)
	var window = WINDOW.new()
	window._hud = weakref(hud)
	check(window._values().get("points") == 3 and window._values().get("cap", {}).get("STR") == 50, "the page reads the world's points and the 50 base cap")
	window._step("STR", 1)
	window._step("STR", 1)
	check(window.staged == {"STR":1}, "STR 49 stages one point up to the base cap")
	check(hud.messages.size() == 1 and hud.messages[-1].contains("상한 50"), "a capped Btn_Up says so")
	window._step("DEX", 1)
	window._step("DEX", 1)
	window._step("CON", 1)
	check(window.staged == {"STR":1,"DEX":2} and hud.messages[-1] == "남은 스탯 포인트가 없습니다", "staging stops at the unspent points")
	window._step("DEX", -1)
	check(window.staged == {"STR":1,"DEX":1}, "Btn_Down unstages one point")
	check(world.stat_points == 3 and world.requests.is_empty(), "staging writes nothing")
	var spec: Dictionary = window._row_spec("DEX", window._values())
	check(spec["Panel_StatInfo/Text_Title_Value"].text == "13 (13)" and spec["Panel_StatInfo/Btn_Down"].visible == true and spec["Panel_StatInfo/Btn_Up"].visible == true, "a row shows the staged base (total)")
	check(spec["Nd_Btn_Max/Btn_UpMax"].visible and spec["Nd_Btn_Max/Btn_DownMax"].visible, "both max buttons have a valid operation")
	spec["Nd_Btn_Max/Btn_UpMax"].activate.call()
	check(window.staged=={"STR":1,"DEX":2}, "max spends only free points")
	window._maximum("DEX",false)
	check(window.staged=={"STR":1} and world.requests.is_empty(),"max down only cancels this stat before confirmation")
	window._step("DEX",1)
	var capped: Dictionary = window._row_spec("STR", window._values())
	check(capped["Panel_StatInfo/Btn_Up"].visible == false and capped["Panel_StatInfo/Text_Title_Value"].text == "50 (56)", "a row at the base cap hides Btn_Up (no placeholder disabled art)")
	var decided: Dictionary = window._decide()
	check(decided.get("applied") == 2 and world.requests == ["STR","DEX"] and world.str_stat == 50 and world.dex_stat == 13 and world.stat_points == 1, "스탯 결정 spends each staged point through the existing request")
	check(window.staged.is_empty(), "the stage clears after 스탯 결정")
	world.free()

## The 보스 기술 button (layer 120, top-left) hides under any HUD window.
func _boss_button() -> void:
	var host := Node.new()
	root.add_child(host)
	var hud := HudStandIn.new()
	hud.name = "HUD"
	host.add_child(hud)
	var controller := FakeController.new()
	hud.add_child(controller)
	hud.original_main_ui_controller = controller
	var workspace := Control.new()
	hud.add_child(workspace)
	hud.workspace = workspace
	var panel := QuietPanel.new()
	host.add_child(panel)
	var button := Button.new()
	var status := Label.new()
	panel.add_child(button)
	panel.add_child(status)
	panel._open_button = button
	panel.status = status
	workspace.hide()
	panel._hide_under_original_window()
	check(button.visible, "the 보스 기술 button shows on the bare field")
	workspace.show()
	panel._hide_under_original_window()
	check(not button.visible and not status.visible, "the 보스 기술 button hides under the TWILIGHT window")
	workspace.hide()
	panel._hide_under_original_window()
	check(button.visible, "it returns when the window closes")
	controller.open = true
	panel._hide_under_original_window()
	check(not button.visible, "it still hides under an original window")
	host.free()

class HudStandIn extends Node:
	var workspace: Control
	var original_main_ui_controller: Node

## The real HUD: with the original UI selected, a refused character page is
## held (message), never the TWILIGHT character window.
func _held_by_hud() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	var hud: Node = null
	for _frame: int in 600:
		hud = world.get("hud")
		if is_instance_valid(hud) and hud.is_node_ready() and is_instance_valid(hud.get("lineage_side_ui")) and hud.get("lineage_side_ui").get("stats_page") != null: break
		await process_frame
	check(is_instance_valid(hud), "Main's HUD is ready")
	if not is_instance_valid(hud):
		world.free()
		return
	if bool(hud.get("class_picker_initial")): hud.call("complete_class_selection")
	await process_frame
	var side: Node = hud.get("lineage_side_ui")
	var original: bool = is_instance_valid(hud.get("original_main_ui_controller"))
	var expected: bool = bool(hud.get("_original_main_selection_expected"))
	if not original:
		hud.set("_original_main_selection_expected", true)
		side.call("_show_stats_page")
		hud.call("open_character")
		await process_frame
		check(not (hud.get("workspace") as Control).visible and not side.character_panel.is_visible_in_tree(), "an expected original UI holds the character window instead of the TWILIGHT one")
		hud.set("_original_main_selection_expected", false)
		hud.call("open_character")
		await process_frame
		check(side.character_panel.is_visible_in_tree(), "without an original UI pack the TWILIGHT character window still opens")
		hud.call("_close_workspace")
		hud.call("open_stat_distribution")
		await process_frame
		check(side.character_panel.is_visible_in_tree() and side.stats_page.visible, "without the original stat page the TWILIGHT stats tab keeps points spendable")
		hud.call("_close_workspace")
		hud.set("_original_main_selection_expected", expected)
		side.call("_show_equipment_page")
	world.free()
	await process_frame

## --- Real touches on the installed pack ---------------------------------

func frames(n: int) -> void:
	for i: int in n: await process_frame

func tap(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0; event.position = at; event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await frames(5)

func find_source(node: Node, scene: String, offset: int) -> Node:
	if node.has_meta("original_ui_source"):
		var meta: Dictionary = node.get_meta("original_ui_source")
		if int(meta.get("node_offset", -1)) == offset and (scene.is_empty() or str(meta.get("scene", "")) == scene) and node is CanvasItem and (node as CanvasItem).is_visible_in_tree(): return node
	for child: Node in node.get_children():
		var found: Node = find_source(child, scene, offset)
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

func tap_source(scene: String, offset: int) -> bool:
	var node: Node = find_source(root, scene, offset)
	if node == null: return false
	await tap(center_of(node))
	return true

func _real_touches(base: String) -> void:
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
	await frames(30)
	var side: Node = hud.get("lineage_side_ui")
	var boss: Node = world.find_child("BossSkillsButton", true, false)
	world.set("stat_points", 3)
	world.call("_update_hud")
	await frames(5)
	# Every top-left entry, the 스탯 정보 tab and a reopen show the original window.
	for offset: int in [20060, 20552]:
		check(await tap_source("", offset), "HUD button %d is on screen" % offset)
		check(controller.character_is_open() and not side.character_panel.is_visible_in_tree(), "HUD button %d opens the original character window with points to spend" % offset)
		check(await tap_source("", 9064) or controller.character_is_open(), "the 스탯 정보 tab is tapped")
		check(controller.character_is_open() and not (hud.get("workspace") as Control).visible, "the 스탯 정보 tab stays original with %d unspent points" % int(world.get("stat_points")))
		check(not is_instance_valid(boss) or not (boss as CanvasItem).is_visible_in_tree(), "no 보스 기술 label over the character window")
		hud.call("_close_workspace")
		await frames(3)
		check(await tap_source("", offset) and controller.character_is_open() and not side.character_panel.is_visible_in_tree(), "reopening on the remembered 스탯 tab stays original")
	hud.call("_navigate", "character")
	await frames(5)
	check(controller.character_is_open() and not side.character_panel.is_visible_in_tree(), "the menu's 캐릭터 tile opens the original window")
	# 능력치 엘릭서 -> the original stat page; stage 2, unstage 1, 스탯 결정.
	var available: bool = controller.feature_window_available("stat_points")
	check(await tap_source("", VIEW.STAT_POINTS), "the original 능력치 엘릭서 button is on the stats page")
	if available:
		check(controller.feature_window_is_open("stat_points") and not side.character_panel.is_visible_in_tree(), "능력치 엘릭서 opens the original stat page")
		var before: int = int(world.get("str_stat"))
		var points: int = int(world.get("stat_points"))
		await tap_source(ROW, 276)
		await tap_source(ROW, 276)
		await tap_source(ROW, 996)
		var window: RefCounted = controller.feature_window("stat_points")
		check(window.staged == {"STR":1}, "Btn_Up twice and Btn_Down once stage one STR point: " + str(window.staged))
		check(int(world.get("stat_points")) == points, "staging spends nothing")
		check(await tap_source("", 3164), "스탯 결정 appears with a staged point")
		check(int(world.get("str_stat")) == before + 1 and int(world.get("stat_points")) == points - 1, "스탯 결정 spends the point on STR")
		check(await tap_source("", 26144) and not controller.feature_window_is_open("stat_points"), "the original close button closes the stat page")
	else:
		check(side.character_panel.is_visible_in_tree() and side.stats_page.visible, "an add-on without Elixir_List_Stat keeps the TWILIGHT stats tab")
	hud.call("_close_workspace")
	await frames(3)
	# A level-up with a point (the stats tab remembered) opens no window by
	# itself (user decision 2026-12-08), neither the original nor the TWILIGHT
	# one; the points wait for the player (the menu tile above opens the
	# original window).
	var points_before: int = int(world.get("stat_points"))
	world.set("level", 49)
	world.set("experience", int(world.get("exp_need")))
	world.call("_check_level_up")
	await frames(10)
	check(int(world.get("stat_points")) > points_before and not controller.character_is_open() and not side.character_panel.is_visible_in_tree(), "a level-up with points grants them and opens no window by itself")
	hud.call("_close_workspace")
	side.call("_show_equipment_page")
	world.free()
	await frames(3)
