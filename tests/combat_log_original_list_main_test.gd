extends SceneTree
## 전투 기록 on actual Main with the original 523 pack: Chat_All stands where
## FloatingUiScene places it, with no dim layer, and its own
## ListView_ChatPanel draws the records. Real touches open it from the HUD
## chat button and the 전투 기록 menu tile, scroll, filter and close it.
##   -- --source523-pack=<installed pack>
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const MENU = preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const CHAT = "UI/FloatingUi/Chat_All.csb"
const FILTER = "UI/FloatingUi/Chat_Popup_Menu.csb"
## Saved values that move with the clock between two saves of one state.
const TIME_FIELDS: Array[String] = ["/unconfirmed523/domains/jade_grail/latest_at", "/offline_reward523/mark/at"]
var checks: int = 0
var failures: Array[String] = []
var world: Node
var hud: Node

func _initialize() -> void: run.call_deferred()

func check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures.append(label)
		printerr("COMBAT_LOG_LIST_FAIL: " + label)
	return value

func frames(count: int = 6) -> void:
	for i: int in count: await process_frame

func tap_at(at: Vector2) -> void:
	for down: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = at
		event.pressed = down
		root.push_input(event,true)
		await process_frame
	await frames()

func drag(from: Vector2, by: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = from
	touch.pressed = true
	root.push_input(touch,true)
	await process_frame
	for i: int in 4:
		var move := InputEventScreenDrag.new()
		move.relative = by/4.0
		move.position = from+by*float(i+1)/4.0
		root.push_input(move,true)
		await process_frame
	touch = InputEventScreenTouch.new()
	touch.position = from+by
	root.push_input(touch,true)
	await frames()

func centre(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*0.5)

func area(scene: Node, offset: int) -> Control:
	var node: Node = scene.source_nodes.get(offset) if is_instance_valid(scene) else null
	return node.get_meta("source_button")._input_area if is_instance_valid(node) and node.has_meta("source_button") else null

func tap(control: Control, label: String) -> bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),label+" is on the screen"): return false
	await tap_at(centre(control))
	return true

func saved() -> Dictionary:
	check(world._save_game(true) == OK,"the character saves")
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	return data if data is Dictionary else {}

## Paths whose value differs, apart from TIME_FIELDS.
func changed(a: Variant, b: Variant, path: String = "") -> Array:
	if a is Dictionary and b is Dictionary:
		var result: Array = []
		for key: Variant in a.keys()+b.keys().filter(func(k: Variant) -> bool: return not a.has(k)):
			result.append_array(changed(a.get(key),b.get(key),path+"/"+str(key)))
		return result
	return [] if a == b or path in TIME_FIELDS else [path]

func drawn(window: RefCounted) -> Array:
	return window._pool.filter(func(row: Node2D) -> bool: return row.is_visible_in_tree())

## The newest line is drawn whole, its lower edge on the ListView's own lower
## edge (Chat_All leaves the space below it to the chat input).
func newest_at_bottom(window: RefCounted) -> bool:
	var list: Node2D = window._scene.source_nodes[51016]
	var bottom: float = (list.get_global_transform_with_canvas()*Vector2.ZERO).y
	var last: Node2D = null
	for row: Node2D in drawn(window):
		if last == null or row.position.y > last.position.y: last = row
	if last == null or last.original_options.text != window._lines[-1][0]: return false
	return absf((last.get_global_transform_with_canvas()*Vector2.ZERO).y-bottom) < 0.5

func run() -> void:
	var ready: bool = PRESENCE.definitions() and not OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS").is_empty()
	if ready: await _main()
	print("COMBAT_LOG_LIST_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures},ready,"the original chat window on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _main() -> void:
	if not check(not FileAccess.file_exists("user://twilight_v20_save.json"),"isolated profile"): return
	root.size = Vector2i(2000,897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000.0
	if not check(QA.enter_game(world),"Main enters"): return
	await QA.wait_for_aden_source(self,world)
	world.set_process(false)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	hud = world.hud
	await frames(30)
	var controller: Node = hud.original_main_ui_controller
	if not check(is_instance_valid(controller),"the original UI is bound"): return
	var before: Dictionary = saved()
	for i: int in 130: hud.append_log("전투 기록 [%d] 오크 전사에게 피해를 입혔습니다. 이 줄은 목록 너비보다 깁니다." % i)
	hud.system_loot.append({"id":0,"amount":1,"grade":4,"text":"시험 획득 기록","color":Color("ff8800")})

	# HUD chat button: the same window, on 시스템 as before.
	if not await tap(controller._quickslot_view._chat_button,"the HUD chat button"): return
	if not check(controller.feature_window_is_open("combat_log") and hud.active_section == "log","the chat button opens the original chat window"): return
	var window: RefCounted = controller.feature_window("combat_log")
	check(window.system_only and window.transcript() == "시험 획득 기록","the chat button shows 시스템")
	check(drawn(window).size() == 1 and drawn(window)[0].modulate == Color("ff8800"),"a 시스템 row keeps its grade colour")
	var scene: Node2D = window._scene
	var parent: Dictionary = controller._pack.layout_source("UI/FloatingUiScene.csb")
	var places: Dictionary = {}
	for node: Dictionary in _projects(parent.get("nodeTree",{})):
		var options: Dictionary = node.options.get("nodeOptions",node.options.get("widgetOptions",{}))
		places[str(options.name)] = options
	var chat_place: Dictionary = places.get("Chat_All_Layout",{})
	check(not chat_place.is_empty() and scene.position.distance_to(Vector2(chat_place.position[0],-chat_place.position[1])) < 0.01,"the window stands at Chat_All_Layout of FloatingUiScene: "+str(scene.position))
	check(scene.find_children("*","ColorRect",true,false).is_empty() and scene.find_children("*","RichTextLabel",true,false).is_empty(),"no own dim layer or text box")
	check(not scene.source_nodes[49800].visible,"the chat restriction notice stays hidden")
	check(scene.source_nodes[69688].visible and scene.source_nodes[69744].is_visible_in_tree(),"the original inset panel is drawn")

	# 설정: Cancel keeps the filter, Confirm changes it.
	for choice: Array in [[1784,true],[1044,false]]:
		if not await tap(area(scene,36344),"설정"): return
		var filters: Node2D = window._filters
		if not check(is_instance_valid(filters),"설정 opens 채팅 설정"): return
		var popup_place: Dictionary = places.get("Chat_Popup_Menu_Layout",{})
		var design: Vector2 = scene.position+filters.position
		check(design.distance_to(Vector2(popup_place.position[0],-popup_place.position[1])) < 0.01 and is_equal_approx(filters.scale.x,popup_place.scale[0]),"채팅 설정 stands at Chat_Popup_Menu_Layout")
		await tap(area(filters,26756),"전체")
		await tap(area(filters,choice[0]),"취소" if choice[1] else "확인")
		check(window.system_only == choice[1] and not is_instance_valid(window._filters),"취소 keeps and 확인 applies the filter")

	# 전체: the same 120 records, following the newest one.
	var joined: String = window.transcript().replace("\n","").replace(" ","")
	var wanted: String = "".join(hud.log_history).replace(" ","")
	check(hud.log_history.size() == 120 and joined == wanted,"every kept record is listed once, in order")
	check(window._lines.size() > 120,"a long record wraps inside the list")
	var end: float = window.scroll_offset()
	check(end > 0.0,"the list opens on the newest record")
	var last: Node2D = null
	for row: Node2D in drawn(window):
		if last == null or row.position.y > last.position.y: last = row
	check(newest_at_bottom(window),"after opening, the newest line stands on the list's bottom edge")
	check(last.original_font == controller.original_font("Font/font_B.ttf") and last.modulate == Color("fff99e"),"font_B in the original ChatColor_System")
	check(drawn(window).size() <= window._pool.size() and window._pool.size() < 30,"only the visible lines have nodes")
	hud.append_log("새 기록")
	check(window.transcript().ends_with("새 기록") and newest_at_bottom(window),"a new record appears at once, whole, at the bottom")
	var middle: Vector2 = scene.source_nodes[51016].get_global_transform_with_canvas()*Vector2(158,-187)
	await drag(middle,Vector2(0,160))
	var back: float = window.scroll_offset()
	check(back < end-50.0,"a finger drag scrolls back (%s to %s)" % [end,back])
	hud.append_log("읽는 중 기록")
	check(is_equal_approx(window.scroll_offset(),back),"reading older records is not interrupted")
	for i: int in 3: await drag(middle,Vector2(0,-160))
	check(newest_at_bottom(window),"scrolled back down, the newest line is whole at the bottom again")

	# Close by the X, and by Escape as before; open again from the HUD chat
	# button. The full menu has no 전투 기록 tile: this window and its 전체
	# filter (checked above) reach every record (renewal_hud.ORIGINAL_ROUTE_TILES).
	await tap(area(scene,65088),"닫기")
	check(not window.is_open() and hud.active_section == "" and hud.combat_log_view == null,"the X closes the window")
	await tap(area(controller._menu_scene,MENU.ALL),"the HUD menu button")
	check(hud.workspace.find_child("MenuTile_log",true,false) == null,"no 전투 기록 tile in the original menu")
	hud._close_workspace()
	await frames()
	await tap(controller._quickslot_view._chat_button,"the HUD chat button again")
	check(window.is_open() and hud.active_section == "log","the HUD chat button opens the window again")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape,true)
	await frames()
	check(not window.is_open(),"Escape closes the window")
	hud._close_workspace()
	hud.system_loot.clear()
	var difference: Array = changed(before,saved())
	check(difference.is_empty(),"the save is unchanged apart from "+str(TIME_FIELDS)+": "+str(difference))

func _projects(node: Dictionary) -> Array:
	var result: Array = [node] if node.get("classname") == "ProjectNode" else []
	for child: Dictionary in node.get("children",[]): result.append_array(_projects(child))
	return result
