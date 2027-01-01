extends SceneTree
## 절전 모드 on actual Main: the original SleepMode screen over a world that is
## no longer drawn but keeps its speed. Real touches only. Without the original
## pack the frame rules and the texts run (partial).
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PROBE = preload("res://scripts/boot/frame_hitch_probe.gd")
const PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const WARNINGS = preload("res://scripts/ui/original_ui/source_option_warnings.gd")
const MODE = preload("res://scripts/ui/original_ui/power_saving_mode.gd")
const SCREEN = preload("res://scripts/ui/original_ui/source_main_power_saving.gd")
const OFF: String = "SleepMode/Btn_Sleepmode_Off"
var checks: int = 0
var failures: Array[String] = []
var world: Node
var mode: Node
var seen: Array[String] = []

## The rules session's hunt record as the screen reads it.
class Record extends RefCounted:
	var begun: int = 0
	var value: Dictionary = {"experience":0,"gold":0,"items":[],"revision":0}
	func begin_tally() -> void: begun += 1
	func tally() -> Dictionary: return value

## Any node of the game that hears an event while the screen is open.
class Listener extends Node:
	var heard: int = 0
	func _input(_event: InputEvent) -> void: heard += 1

func _initialize() -> void: run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("POWER_SAVING_FAIL: ", label)
	return ok

func frames(count: int = 3) -> void:
	for i: int in count: await process_frame

func touch(at: Vector2, pressed: bool, finger: int = 3) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = pressed
	root.push_input(event, true)

func tap(at: Vector2) -> void:
	touch(at, true); await frames(1)
	touch(at, false); await frames(2)

func rules() -> void:
	ck(PROBE.physics_steps(60, 60) == 2 and PROBE.physics_steps(30, 60) == 2 and PROBE.physics_steps(0, 60) == 2, "60, 30 and uncapped frames keep two steps")
	ck(PROBE.physics_steps(15, 60) == 5, "15 fps owes four steps a frame and may run one late one: %d" % PROBE.physics_steps(15, 60))
	ck(SCREEN.elapsed_text(3725) == "01시 02분 05초", "지난 시간")
	ck(SCREEN.day_text({"month":8,"day":29,"weekday":2,"hour":15}) == "8월 29일 화요일 오후", "the date as the scene words it")
	ck(SCREEN.percent_text(1234.0, 1000000) == "+0.12340%" and SCREEN.gold_text(9876543) == "+9,876,543", "the gains as the scene words them")
	ck(SCREEN.hourly(500, 30) == 0.0 and SCREEN.hourly(500, 1800) == 1000.0, "no hourly rate in the first minute")
	ck([SCREEN.battery_step(-1), SCREEN.battery_step(0), SCREEN.battery_step(50), SCREEN.battery_step(100)] == [0, 1, 3, 6], "six battery pictures, none without a reading")
	ck(MODE.battery_percent() == -1, "no battery reading on a PC")

func text(suffix: String) -> String:
	return str(mode._window._shown.get(suffix, ""))

func shown(suffix: String) -> bool:
	var node: Node = mode._window._node(mode._window._scene, mode._window._out, suffix)
	return node is CanvasItem and node.is_visible_in_tree()

func place(suffix: String) -> Vector2:
	var button: Node = mode._window._node(mode._window._scene, mode._window._out, suffix).get_meta("source_button")
	return button._input_area.get_global_transform_with_canvas() * (button._input_area.size * 0.5)

func refresh() -> void:
	mode._refresh()
	await frames(1)

func run() -> void:
	rules()
	root.size = Vector2i(2000, 897)
	# The phone's own way of drawing the world (world_render_scale.gd).
	TwilightWorldRenderScale.force_mode = 1
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not ck(QA.enter_game(world, "기사"), "actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	await frames(20)
	var ui: Variant = world.hud.original_main_ui_controller
	mode = ui.power_saving() if is_instance_valid(ui) and ui.get("_pack") != null else null
	if mode == null:
		await finish(false)
		return
	ck(mode.has_button() and mode._button.is_visible_in_tree(), "절전 button on the field")
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	var mask: int = root.canvas_cull_mask
	# In: a tap on the original button.
	var face: Node = mode._button.source_nodes[MODE.BUTTON].get_meta("source_button")
	await tap(face._input_area.get_global_transform_with_canvas() * (face._input_area.size * 0.5))
	if not ck(mode.is_open(), "the button opens the original screen: " + str(mode.last_result)):
		await finish(true)
		return
	ck(root.canvas_cull_mask == MODE.SCREEN_BIT and root.canvas_cull_mask & world.visibility_layer == 0, "the world and the HUD are not drawn")
	var scaled: SubViewport = world.get_node("WorldRenderScale").viewport
	ck(scaled.render_target_update_mode == SubViewport.UPDATE_DISABLED, "the phone's scaled world is not drawn either")
	ck(world.visible and world.hud.visible and world.is_processing() and not paused, "nothing of the game is hidden or paused")
	var layers: Array = mode._layer.find_children("*", "CanvasItem", true, false).filter(func(node: Node) -> bool: return (node as CanvasItem).visibility_layer != MODE.SCREEN_BIT)
	ck(layers.is_empty(), "every node of the screen is drawn: %d" % layers.size())
	await values()
	await alarms()
	await touches()
	mode.leave()
	await frames(4)
	ck(scaled.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "the scaled world is drawn again")
	ck(root.canvas_cull_mask == mask and not PROBE.power_saving and not mode.is_open(), "the world is drawn again")
	var nodes: int = world.get_child_count() + root.get_child_count() + ui._coordinates.get_child_count()
	mode.enter(); await frames(3)
	var screen: WeakRef = weakref(mode._layer)
	mode.leave(); await frames(3)
	ck(screen.get_ref() == null and world.get_child_count() + root.get_child_count() + ui._coordinates.get_child_count() == nodes and mode._sleep_pack == null, "the screen, its records and its pictures are freed")
	await held_stick(face._input_area)
	await by_time()
	await finish(true)

func values() -> void:
	world.hp = 700; world.hud.character_state["max_hp"] = world.max_hp
	await refresh()
	ck(text(SCREEN.INFO + "Text_HP").begins_with("700 / ") and text(SCREEN.INFO + "Text_Lv_Char") == str(world.level), "HP and level follow the game: " + text(SCREEN.INFO + "Text_HP"))
	ck(text(SCREEN.INFO + "Text_Id").ends_with(world.character_display_name) and text(SCREEN.GAIN + "Nd_Area_Info/Nd_Area/Text_MapName") == world.hud.v20_map_name.text, "name and place")
	ck(not shown(SCREEN.BATTERY), "no battery picture without a reading")
	ck(text(SCREEN.QUICK + "Nd_Skill_1/Text_Amount").is_valid_int(), "the return scroll's count")
	ck(shown(SCREEN.GAIN + "Nd_Money_Info") == (mode._record() != null), "the gains show only when something counts them")
	var record := Record.new()
	record.value = {"experience":int(world.exp_need / 100), "gold":1234567, "revision":1, "items":[{"item_class_id":239,"name":"귀환 주문서","quantity":12},{"item_class_id":702,"name":"장검","quantity":1},{"item_class_id":0,"name":"다이아","quantity":30}]}
	mode._window.update({"elapsed":3600, "battery":70, "tally":record.tally()})
	ck(text(SCREEN.GAIN + "Nd_Money_Info/Nd_Money/Text_Money") == "+1,234,567" and text("SleepMode_Exp/Nd_Exp/Text_Exp").begins_with("+"), "얻은 아데나와 경험치")
	ck(mode._window._items.size() == 3 and shown(SCREEN.BATTERY + "/Img_Battery_05"), "획득 아이템 세 칸과 배터리")
	var diamond: Texture2D = world.hud.original_main_ui_controller.wallet_diamond_texture()
	ck(diamond != null and mode._window._items[2].find_children("*", "Sprite2D", true, false).any(func(node: Node) -> bool: return node.texture == diamond and node.is_visible_in_tree()), "다이아 has the wallet's picture")
	var first: Node2D = mode._window._items[0]
	mode._window.update({"elapsed":3601, "battery":70, "tally":record.tally()})
	ck(mode._window._items[0] == first, "an unchanged tally builds no slot again")

func alarms() -> void:
	world.player.set_auto_enabled(true)
	await refresh()
	ck(shown(SCREEN.INFO + "Text_AutoKill"), "자동 전투 중")
	ck(not shown("Nd_Quick_Slot/Fx_DummyNode"), "no HP warning above 20%")
	world.hp = 1
	await refresh()
	ck(shown("Nd_Quick_Slot/Fx_DummyNode"), "the return slot glows at 20% HP or less")
	world.hp = world.max_hp
	world.player.set_auto_enabled(false)
	await refresh()
	ck(not shown(SCREEN.INFO + "Text_AutoKill") and shown("SleepMode/Nd_Info") and text("Nd_Info/Text_Info").contains("자동 전투"), "AUTO that stopped is told: " + text("Nd_Info/Text_Info"))
	var carried: Variant = world.hud.character_state.get("carried_points")
	world.hud.character_state["carried_points"] = float(world.hud.character_state.get("carrying_capacity", 0)) * 0.95
	await refresh()
	ck(text("Nd_Info/Text_Info").contains("83%") and text(SCREEN.INFO + "Nd_Icon_Inventory/Label_Penalty") == "행동불가", "가방 초과: " + text("Nd_Info/Text_Info"))
	world.hud.character_state["carried_points"] = carried
	WARNINGS.note_attacker("황혼")
	await refresh()
	ck(text("Nd_Info/Text_Info") == "[황혼] 님에게 공격을 당하고 있습니다." and shown("SleepMode/Pvp_RedBox_Info"), "an attack by another player")
	world.hp = 0
	await refresh()
	ck(shown(SCREEN.INFO + "Text_Death") and shown(SCREEN.INFO + "Img_Class_Death") and text("Nd_Info/Text_Info") == "사망", "사망")
	world.hp = world.max_hp
	WARNINGS.last_attacker = ""
	await refresh()
	ck(not shown("SleepMode/Pvp_RedBox_Info") and not shown(SCREEN.INFO + "Text_Death"), "the alarms end with their cause")

func touches() -> void:
	var listener := Listener.new()
	world.add_child(listener)
	var ui: Node = world.hud.original_main_ui_controller
	var menu: Node = ui._menu_scene.source_nodes[ui.MainMenu.ALL].get_meta("source_button")._input_area
	for at: Vector2 in [menu.get_global_transform_with_canvas() * (menu.size * 0.5), root.get_visible_rect().size * 0.5, Vector2(5, 5)]: await tap(at)
	ck(mode.is_open() and listener.heard == 0 and world.hud.active_section.is_empty(), "a stray touch neither wakes the screen nor reaches the game (%d)" % listener.heard)
	touch(place(OFF), true); await frames(1)
	touch(root.get_visible_rect().size * 0.5, false); await frames(1)
	ck(mode.is_open(), "절전모드 해제 left with the finger down does nothing")
	touch(root.get_visible_rect().size * 0.5, true); await frames(1)
	touch(place(OFF), false); await frames(1)
	ck(mode.is_open(), "a finger that only slides onto the button does nothing")
	await tap(place(OFF))
	ck(not mode.is_open() and listener.heard == 0, "절전모드 해제 wakes the game and keeps its touch")
	await tap(Vector2(5, 5))
	ck(listener.heard > 0, "touches reach the game again")
	# The back button, and a button that names a window.
	ck(mode.enter().get("ok", false), "opens again")
	await frames(3)
	preload("res://scripts/ui/back_key.gd").press_escape(root)
	await frames(2)
	ck(not mode.is_open() and world.hud.get_node("Root").get_node_or_null("TwilightConfirmation") == null, "back leaves the screen and asks nothing")
	mode.enter(); await frames(3)
	var quest: Control = null
	for row: Node2D in mode._window._shortcuts:
		for node: Node in row.source_nodes.values():
			if node.has_meta("source_button") and row.source_member.ends_with("Btn_Quest.csb"): quest = node.get_meta("source_button")._input_area
	await tap(quest.get_global_transform_with_canvas() * (quest.size * 0.5))
	ck(not mode.is_open() and world.hud.active_section == "quests", "퀘스트 opens the quest window: " + world.hud.active_section)
	world.hud._close_workspace()
	mode.enter(); await frames(3)
	var used: Array = []
	world.hud.inventory_item_activated.disconnect(world._activate_bag_input)
	world.hud.inventory_item_activated.connect(func(key: String) -> void: used.append(key))
	var key: String = mode._window._scroll_key()
	await tap(place(SCREEN.QUICK + "Btn_Skill_Slot_1"))
	ck(used == ([key] if not key.is_empty() else []) and mode.is_open(), "the slot uses the owned 귀환 주문서 as the bag does: " + str(used))
	world.hud.inventory_item_activated.connect(world._activate_bag_input)
	listener.queue_free()

## One finger walks with the stick while another taps the 절전 button.
func held_stick(button: Control) -> void:
	var stick: TwilightVirtualJoystick = world.hud.joystick
	var edge: Vector2 = stick.get_global_transform_with_canvas() * (stick.size * Vector2(0.8, 0.5))
	touch(edge, true, 5); await frames(2)
	ck(stick.is_held() and world.player.touch_vector.x > 0.5, "the stick walks: " + str(world.player.touch_vector))
	await tap(button.get_global_transform_with_canvas() * (button.size * 0.5))
	ck(mode.is_open() and not stick.is_held() and world.player.touch_vector == Vector2.ZERO, "the 절전 screen lets go of the held stick: " + str(world.player.touch_vector))
	touch(edge, false, 5); await frames(1)
	mode.leave(); await frames(3)
	ck(not stick.is_held() and world.player.touch_vector == Vector2.ZERO, "and the character stands after it")
	touch(edge, true, 5); await frames(2)
	ck(stick.is_held() and world.player.touch_vector.x > 0.5, "the stick works again")
	touch(edge, false, 5); await frames(1)
	ck(not stick.is_held(), "and stops with its finger")

func by_time() -> void:
	ck(PREFS.power_save_msec() == 0, "자동 절전모드 is Off as authored")
	PROBE.last_input_msec = Time.get_ticks_msec() - 400000
	await frames(2)
	ck(not mode.is_open(), "Off never opens the screen by itself")
	PREFS.store(PREFS.POWER_SAVE_KEY, "5m")
	PROBE.last_input_msec = Time.get_ticks_msec() - 295000
	await frames(2)
	ck(not mode.is_open() and mode._noticed, "the original notice comes ten seconds before")
	PROBE.last_input_msec = Time.get_ticks_msec() - 300001
	await frames(3)
	ck(mode.is_open(), "five minutes without a touch open the screen")
	await frames(4)
	await tap(place(OFF))
	await frames(3)
	ck(not mode.is_open(), "and it stays closed after 해제")
	PREFS.store(PREFS.POWER_SAVE_KEY, "off")

func finish(pack: bool) -> void:
	if is_instance_valid(world): world.queue_free()
	await frames(4)
	TwilightWorldRenderScale.force_mode = -1
	ck(root.canvas_cull_mask != MODE.SCREEN_BIT, "the game never ends with its drawing stopped")
	var result: Dictionary = {"checks":checks, "failures":failures}
	print("POWER_SAVING_RESULT ", JSON.stringify(result if pack else PRESENCE.partial(result, false, "the original 절전 screen on actual Main")))
	quit(0 if failures.is_empty() else 1)
