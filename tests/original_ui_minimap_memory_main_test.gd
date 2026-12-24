extends "res://tests/source_full_menu_shell_main_test.gd"
## Run in a disposable profile with TWILIGHT_SOURCE_UI and its manifest SHA.
## Route actual viewport touches through Main and the original HUD and Memory_All.

const MAP = preload("res://scripts/ui/original_ui/source_main_map_bindings.gd")
const MEMORY = preload("res://scripts/ui/original_ui/source_main_memory_window.gd")
const NAME_INPUT = preload("res://scripts/ui/original_ui/source_main_name_input.gd")
const SOURCE_POINT = 13404
var world: Node
var h: Node
var source: Node
var calls: Array[Dictionary] = []

func original_buttons(host: Node, member: String, offset: int, result: Array[Node]) -> void:
	if host.is_queued_for_deletion() or (host is CanvasItem and not host.is_visible_in_tree()): return
	if host.has_meta("source_button") and host.has_meta("original_ui_source"):
		var identity: Dictionary = host.get_meta("original_ui_source")
		if identity.scene == member and (offset == -1 or identity.node_offset == offset):
			var button: Node = host.get_meta("source_button")
			if button._input_available(): result.append(button)
	for child: Node in host.get_children(): original_buttons(child,member,offset,result)

func viewport_touch(point: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 6
	touch.pressed = pressed
	touch.position = root.get_final_transform()*point
	root.push_input(touch,false)

func tap_physical(control: Control) -> void:
	var point: Vector2 = control.get_global_transform_with_canvas()*(control.size*.5)
	viewport_touch(point,true)
	await process_frame
	viewport_touch(point,false)
	await frames()

func drag_out(point: Vector2) -> void:
	viewport_touch(point,true)
	await process_frame
	var to: Vector2 = point - Vector2(125,5)
	var drag := InputEventScreenDrag.new()
	drag.index = 6
	drag.position = root.get_final_transform()*to
	drag.relative = root.get_final_transform().basis_xform(to-point)
	root.push_input(drag,false)
	await process_frame
	viewport_touch(to,false)
	await frames()

func mouse_twin(point: Vector2) -> void:
	for pressed: bool in [true,false]:
		var mouse := InputEventMouseButton.new()
		mouse.device = InputEvent.DEVICE_ID_EMULATION
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		mouse.position = root.get_final_transform()*point
		root.push_input(mouse,false)

func check_rename_face(window: RefCounted, selected: bool) -> void:
	for face: String in ["Normal","Disabled"]:
		var location: Dictionary = window._locate(window._scene,window._out,"Btn_Edit/"+face)
		if not ck(location.get("ok",false),"original rename face "+face): continue
		var node: Node2D = location.player.source_nodes.get(location.offset)
		ck(is_instance_valid(node) and node.is_visible_in_tree() == (selected == (face == "Normal")),
			"rename "+face+" visibility with selection "+str(selected))

func memory_once(button: Node, window_size: Vector2i) -> void:
	root.size = window_size
	await frames()
	var target: Control = button._input_area
	var viewport_position: Vector2 = target.get_global_transform_with_canvas()*(target.size*.5)
	ck(root.get_visible_rect().has_point(viewport_position), "authored button is reachable at %s" % window_size)
	for state: String in ["normal", "pressed"]:
		var filename: String = "Hud_Btn_Memory0.png" if state == "normal" else "Hud_Btn_Memory1.png"
		var expected: Texture2D = source._pack.texture({"path":"MainImg/HudImg/" + filename,"plistFile":"","resourceType":0},true)
		var slice: Node = button.states[state].get_node_or_null("SourceSlice_1_1")
		ck(is_instance_valid(expected) and slice is Sprite2D and slice.texture == expected, "the authored nine-slice uses the original " + state + " texture")
	var count: int = calls.size()
	await drag_out(viewport_position)
	ck(calls.size() == count and not source.feature_window_is_open("memory_places"), "drag off the shortcut cancels the tap")
	viewport_touch(viewport_position,true)
	await create_timer(.35).timeout
	ck(calls.size() == count and not source.feature_window_is_open("memory_places"), "holding keeps the action pending")
	viewport_touch(viewport_position,false)
	await frames()
	# The client's own words for this icon: it remembers the current place.
	var box: Node = h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(box is NAME_INPUT and calls.size()==count+1 and calls.back().get("asked")=="remember" and not source.feature_window_is_open("memory_places"), "release asks for the place's name once"):
		return
	mouse_twin(viewport_position)
	await frames()
	ck(calls.size()==count+1 and not source.world_map_is_open() and world.player.click_path.is_empty(), "duplicate pointer and minimap walking do not fire")
	# The box routes its own buttons, also while its field has the focus.
	box.editor.grab_focus()
	box.editor.edit()
	await tap_physical(box._buttons[0]._input_area)
	ck(not h.get_node("Root").has_node("TwilightConfirmation") and world.growth.travel.marks().size()==2, "취소 remembers nothing")
	h._navigate("memory_places")
	await frames()
	if not ck(source.feature_window_is_open("memory_places") and h.active_section == "teleport", "the menu's 기억장소 opens actual Memory_All"):
		return
	var window: RefCounted = source.feature_window("memory_places")
	ck(window._scene.source_member == MEMORY.ROOT and window.source.is_empty() and window.selected == -1, "opens the existing browse mode")
	check_rename_face(window,false)
	var rows: Array[Node] = []
	original_buttons(window._scene,MEMORY.ROW,-1,rows)
	if ck(rows.size()==2,"the two isolated bookmarked rows have actual input"):
		await tap_physical(rows.back()._input_area)
		ck(window.selected==1 and window.last_result.filled.selected==1,"an actual row touch updates its selected face")
		check_rename_face(window,true)
	var close: Dictionary = window._locate(window._scene,window._out,"Btn_Close")
	if ck(close.get("ok",false),"authored Memory_All close exists"):
		await tap_physical(area(close.player,close.offset))
	ck(not source.feature_window_is_open("memory_places"),"close returns to the HUD")
	print("HUD_MEMORY_GEOMETRY ",JSON.stringify({"size":str(window_size),"window_point":str(root.get_final_transform()*viewport_position),"logical_point":str(viewport_position),"callback_count":calls.size()-count}))

func examine() -> void:
	var pack_root: String = OS.get_environment("TWILIGHT_SOURCE_UI")
	var pin: String = OS.get_environment("TWILIGHT_SOURCE_UI_SHA256")
	if not ck(not FileAccess.file_exists("user://twilight_v20_save.json") and not pack_root.is_empty() and not pin.is_empty()
		and FileAccess.get_sha256(pack_root.path_join("original_ui.json"))==pin,"fresh profile and pinned original UI"):
		return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world.save_timer=-100000
	if not ck(QA.enter_game(world),"the normal Main class entry succeeds"): return
	await frames()
	h=world.hud
	source=h.original_main_ui_controller
	if not ck(is_instance_valid(source),"verified original HUD is mounted"): return
	# Seed the same HUD publication that the field supplies. No original
	# terrain is needed to exercise the original scene or viewport input.
	h.set_map_name("검증 지역 · 안전 지역")
	await frames()
	ck(is_instance_valid(source._map_name_scene),"ordinary HUD map-name publication mounts the original minimap label")
	var shortcut: Array[Node] = []
	original_buttons(source._coordinates,MAP.MINIMAP_MEMBER,SOURCE_POINT,shortcut)
	if not ck(shortcut.size()==1,"a single original Btn_Point owns the memory shortcut"):
		return
	shortcut[0].activation_result.connect(func(result: Dictionary) -> void: calls.append(result))
	world.player.clear_click_path()
	var marks: Array = [{"name":"검증 기억 A","map_id":world.active_map_id,"position":[10,20],"layout_key":""},
		{"name":"검증 기억 B","map_id":world.active_map_id,"position":[30,40],"layout_key":""}]
	world.growth.state["teleport_bookmarks"]=marks.duplicate(true)
	var revision: int = world.growth.state.revision
	var save_hash: String = FileAccess.get_sha256(world.save_path())
	for size: Vector2i in [Vector2i(2048,919),Vector2i(960,540)]: await memory_once(shortcut[0],size)
	h.set_map_name("검증 지역 이동")
	await frames()
	shortcut.clear()
	original_buttons(source._coordinates,MAP.MINIMAP_MEMBER,SOURCE_POINT,shortcut)
	ck(shortcut.size()==1,"a map label change keeps one original memory shortcut")
	ck(world.growth.state.revision==revision and world.growth.travel.marks()==marks and FileAccess.get_sha256(world.save_path())==save_hash,"browse and selection leave marks, revision and synthetic save bytes intact")

func run() -> void:
	root.size=Vector2i(2048,919)
	await examine()
	if is_instance_valid(world): world.queue_free()
	await frames()
	print("ORIGINAL_UI_MINIMAP_MEMORY_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"activations":calls.size()}))
	quit(0 if failures.is_empty() else 1)
