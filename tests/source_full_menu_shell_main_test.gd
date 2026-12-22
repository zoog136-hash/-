extends SceneTree
## User's 2048×919 route: HUD menu tap, authored tray, tile scroll/navigation,
## and authored close. CI also exercises the compact pack-free fallback.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const TOP=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const COMBAT=preload("res://scripts/ui/original_ui/source_main_combat_bindings.gd")
const BUTTON=preload("res://scripts/ui/original_ui/source_button.gd")
const NAMED=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SAFE_AREA = preload("res://scripts/ui/safe_area.gd")
var checks: int=0
var failures: Array[String]=[]

func _initialize() -> void: run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:failures.append(label);printerr("SOURCE_FULL_MENU_SHELL_FAIL: "+label)
	return ok

func frames(count: int=4) -> void:
	for i: int in count:await process_frame

static func area(scene: Node2D, offset: int) -> Control:
	var target: Node=scene.source_nodes.get(offset) if is_instance_valid(scene) else null
	var b: Node=target.get_meta("source_button") if is_instance_valid(target) and target.has_meta("source_button") else null
	return b.get("_input_area") if is_instance_valid(b) else null

func tap(control: Control, index: int=5) -> bool:
	if not ck(is_instance_valid(control) and control.is_visible_in_tree(),"visible tap target"):return false
	var point: Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new();event.index=index;event.pressed=pressed;event.position=point
		root.push_input(event,true)
		await frames(2)
	return true

func swipe_from(control: Control) -> void:
	var point: Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	var touch:=InputEventScreenTouch.new();touch.index=7;touch.position=point;touch.pressed=true
	root.push_input(touch,true)
	await process_frame
	if control.has_meta("source_menu_face"):
		var face: Node=control.get_meta("source_menu_face")
		ck(face.current_state=="pressed" and face.states.pressed.is_visible_in_tree(),control.name+" shows original pressed face")
	for i: int in range(1,7):
		var drag:=InputEventScreenDrag.new();drag.index=7;drag.position=point-Vector2(0,16*i);drag.relative=Vector2(0,-16)
		root.push_input(drag,true)
		await process_frame
	var release:=InputEventScreenTouch.new();release.index=7;release.position=point-Vector2(0,96)
	root.push_input(release,true)
	await frames()

func check_tile(tile: Control, member: String, caption: String, offset: int, scroll: ScrollContainer) -> void:
	var face: Node=tile.get_meta("source_menu_face")
	var scene: Node=face
	while scene!=null and not scene.has_method("configure_nodes"):scene=scene.get_parent()
	if not ck(scene!=null and scene.source_member=="UI/CsbFile/MainMenu/MainMenu_"+member+".csb",member+" source scene"):return
	var label: Node=scene.source_nodes[offset].get_meta("source_text")
	ck(label.is_visible_in_tree() and label.original_options.text==caption,member+" original caption")
	await swipe_from(tile)
	ck(face.current_state=="normal" and tile.is_visible_in_tree(),member+" swipe cancels the press")
	scroll.scroll_vertical=0
	await frames()

func source_route(h: Node) -> void:
	var controller: Node=h.original_main_ui_controller
	if not ck(is_instance_valid(controller),"exact UI pack installed"):return
	var open_button: Control=area(controller._menu_scene,TOP.ALL)
	if not await tap(open_button):return
	var shell: Node2D=h.menu_original_shell.get("scene")
	if not ck(h.active_section=="menu" and is_instance_valid(shell) and shell.is_visible_in_tree(),"actual Hud_TopMenu Btn_All opens the original tray"):return
	ck(shell.source_member==TOP.MEMBER and shell.playback_status().frame==30,"authored Ani_On opened endpoint, not default transparent setup")
	var bg: Node2D=shell.source_nodes[39228]
	const SOURCE_PNG: Dictionary={"path":"Hud_MenuOpenImg.png","plistFile":"UI_Resource/Atlas_Hud.plist","resourceType":1}
	var pile: Array=bg.find_children("*","Sprite2D",true,false)
	var exact: Texture2D=controller._pack.texture(SOURCE_PNG,true)
	ck(bg.is_visible_in_tree() and bg.get_meta("source_rgba")[3]==255 and exact!=null and not pile.is_empty() and pile.all(func(node: Sprite2D) -> bool:return node.texture==exact),"exact MenuBG texture and fully visible source pose")
	ck(h.workspace.get_theme_stylebox("panel") is StyleBoxEmpty and not h.workspace._window_title_row.visible and not h.menu_category_filter.visible,"no handmade brown shell or duplicate heading")
	var view: Rect2=h.menu_scroll_view.get_global_rect()
	var authored: Rect2=controller._full_menu_node_rect(shell,35788)
	ck(authored.size.is_equal_approx(Vector2(350,470)) and view.is_equal_approx(shell.get_global_transform()*authored),"active scroll is clipped by the exact source ListView rectangle")
	var transform: Control=h.menu_page.find_child("MenuTile_변신",true,false)
	ck(is_instance_valid(transform) and transform.position.is_equal_approx(Vector2(140,0)) and h.menu_original_spaces[0].visible,"source cells remain in authored positions")
	ck(is_instance_valid(transform) and transform.get_theme_stylebox("normal") is StyleBoxEmpty, "authored tiles have no extra idle cell borders")
	var schedule: Control=h.menu_page.find_child("MenuTile_auto",true,false)
	var schedule_art: TextureRect=schedule.get_node_or_null("SourceScheduleIcon") if is_instance_valid(schedule) else null
	var full: bool=is_instance_valid(schedule) and schedule.has_meta("source_menu_face")
	if full:
		schedule_art=schedule.get_meta("source_menu_face").states.normal
	var exact_schedule: Texture2D=controller._pack.texture({"path":"Hud_Menu_Schedule0.png","plistFile":"UI_Resource/Atlas_Hud.plist","resourceType":1},true)
	ck(is_instance_valid(schedule) and schedule.position.is_equal_approx(Vector2(70,268)) and schedule_art!=null
		and exact_schedule!=null and schedule_art.is_visible_in_tree() and schedule_art.texture==exact_schedule,"the schedule uses the original cell 5,2 and the shipped icon")
	ck(is_instance_valid(schedule_art) and schedule_art.size == Vector2(64,64)
		and schedule_art.get_global_rect().get_center().is_equal_approx(schedule.get_global_rect().get_center()), "schedule artwork uses its full atlas frame centered on the cell")
	if full:
		ck(not schedule.get_node("SourceScheduleIcon").visible,"only one schedule picture")
		await check_tile(schedule,"Schedule","스케줄",1052,h.menu_scroll_view)
	var restart: Control=h.menu_page.find_child("MenuTile_restart",true,false)
	if is_instance_valid(restart) and restart.has_meta("source_menu_face"):
		await check_tile(restart,"Restart","재시작",652,h.menu_scroll_view)
	if OS.get_cmdline_user_args().has("--require-original-menu-tiles"):
		ck(full and is_instance_valid(restart) and restart.has_meta("source_menu_face"),"both add-on tiles mounted")
		for cell: Control in h.menu_tiles:
			if not cell.has_meta("source_menu_face"):continue
			if not view.has_point(cell.get_global_rect().get_center()):continue
			var face: Node=cell.get_meta("source_menu_face")
			ck(face.current_state=="normal" and face.states.normal.is_visible_in_tree() and face.states.pressed.texture!=face.states.normal.texture,cell.name+" authored faces")
			await swipe_from(cell)
			ck(h.active_section=="menu" and face.current_state=="normal",cell.name+" reset after scroll")
			h.menu_scroll_view.scroll_vertical=0
			await frames()
	var extras: GridContainer=h.menu_page.find_child("MenuExtraGrid",true,false)
	# 월드맵 is the minimap's (user decision 2026-12-10: HUD duplicates leave the
	# original menu); the group starts with its first remaining tile.
	var lead: String=""
	for id: String in h.MENU_EXTRA_GROUPS[0][1]:
		if id in h.HUD_DUPLICATE_TILES or id in h.ORIGINAL_ROUTE_TILES:continue
		if h.menu_page.find_child("MenuTile_"+id,true,false)!=null:lead=id;break
	ck(extras!=null and extras.get_child(0).name=="MenuTile_"+lead and h.menu_page.find_child("MenuTile_map",true,false)==null and h.menu_extra_heading.text=="추가 기능", "local shortcuts have their own group (starting with %s, no 월드맵 tile)" % lead)
	var reserved: Control = h.menu_original_spaces.back()
	if not await tap(reserved): return
	ck(h.active_section == "menu" and h.menu_scroll_view.scroll_vertical == 0, "the last reserved cell has no tap action")
	await swipe_from(reserved)
	ck(h.active_section == "menu" and h.menu_scroll_view.scroll_vertical > 0 and extras != null
		and view.has_point(extras.get_child(0).get_global_rect().get_center()), "a swipe from a reserved cell reveals the first local shortcut")
	if not await tap(area(shell,36572)) or not await tap(open_button): return
	var scroll_start: Control=h.menu_page.find_child("MenuTile_domination_stone",true,false)
	if not ck(is_instance_valid(scroll_start),"visible original tile is a scroll source"):return
	await swipe_from(scroll_start)
	ck(h.menu_scroll_view.scroll_vertical>0 and h.active_section=="menu","touch drag starting on a tile scrolls without triggering that tile")
	if not await tap(area(shell,36572)):return
	ck(not h.workspace.visible and not shell.is_visible_in_tree(),"authored Btn_All_Off closes the tray without opening anything underneath")
	if not await tap(open_button):return
	ck(h.menu_original_shell.scene==shell and h.menu_scroll_view.scroll_vertical==0,"same original tray is reopened at top")
	if not await tap(schedule):return
	ck(h.active_section=="auto" and not shell.is_visible_in_tree(),"the schedule cell opens the existing live schedule route")
	if controller.feature_window_available("schedule") and not h.get_parent().auto_hunting_destinations().entries.is_empty():
		ck(controller.feature_window_is_open("schedule"),"the authored Schedule_All handles the tap when the original rows are mounted")
	if controller.feature_window_is_open("schedule"):
		var schedule_view: RefCounted=controller.feature_window("schedule")
		var close: Dictionary=NAMED.locate(schedule_view._scene,schedule_view._out,"Nd_TopMenu/Btn_Close")
		if not ck(close.get("ok",false),"the schedule close is authored"):return
		if not await tap(area(close.player,int(close.offset))):return
	elif not await tap(h.workspace.find_child("CloseWindow",true,false)):
		return
	if not await tap(open_button):return
	if not await tap(transform):return
	ck(h.active_section=="변신" and not shell.is_visible_in_tree(),"original Transform tile reaches the existing live browse route")

func fallback_route(h: Node) -> void:
	h.toggle_menu();await frames()
	ck(h.menu_original_shell.is_empty() and h.menu_category_filter.visible and h.workspace._window_title_row.visible,"fallback keeps its reachable navigation when there is no verified original tray")
	var cells: Array=h.menu_page.find_child("MenuGrid",true,false).get_children().filter(func(cell: Control) -> bool:return cell.visible)
	ck(cells.size()==h.menu_tiles.size() and h.menu_original_spaces.all(func(space: Control) -> bool:return not space.visible),"fallback shows only live tiles, no holes")
	for index: int in cells.size():
		ck(cells[index].position.is_equal_approx(Vector2((index%5)*70,floori(float(index)/5.0)*67)),"fallback tile reaches the next cell")
	if await tap(h.workspace.find_child("CloseWindow",true,false)):
		ck(not h.workspace.visible,"fallback touch still closes")

func screen_touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 6
	event.pressed = pressed
	event.position = root.get_final_transform() * point
	root.push_input(event, false)

func source_alignment(hud: Node) -> void:
	var controller: Node = hud.original_main_ui_controller
	var opener: Control = area(controller._menu_scene, TOP.ALL)
	var header: Array[Control] = []
	var header_bounds: Array[Rect2] = []
	for offset: int in [TOP.STORE, TOP.INVENTORY, TOP.SKILL, TOP.QUEST]:
		var shortcut: Control = area(controller._menu_scene, offset)
		if not ck(is_instance_valid(shortcut), "authored shortcut mounted at %d" % offset): return
		header.append(shortcut)
		header_bounds.append(shortcut.get_global_rect())
	if not await tap(opener): return
	var shell: Node2D = hud.menu_original_shell.get("scene")
	if not ck(is_instance_valid(shell) and shell.is_visible_in_tree(), "source menu opens for resizing"): return
	var close: Control = area(shell, TOP.ALL_OFF)
	var scroll: Control = hud.menu_scroll_view
	for idx: int in header.size():
		ck(shell.is_ancestor_of(header[idx]) and header[idx].get_global_rect().is_equal_approx(header_bounds[idx]), "live header shortcut %d keeps its original location on top of the tray" % idx)
	for screen: Vector2i in [Vector2i(2048,919), Vector2i(960,432), Vector2i(640,480)]:
		root.size = screen
		await frames()
		var trigger: Transform2D = opener.get_global_transform_with_canvas()
		# Hud_TopMenu puts ListView at (840, 70) and both buttons at
		# (1129, -2.8), in the MainScene's top-left coordinate system.
		var expected: Rect2 = trigger * Rect2(Vector2(-289, 72.8), Vector2(350,470))
		ck(scroll.get_global_rect().is_equal_approx(expected), "original list follows the HUD position and scale at %s" % screen)
		ck(close.get_global_rect().is_equal_approx(opener.get_global_rect()), "the source close occupies the same HUD button at %s" % screen)
	var button_center: Vector2 = opener.get_global_rect().get_center()
	screen_touch(button_center, true)
	screen_touch(button_center, false)
	await frames()
	ck(not hud.workspace.visible, "a second tap at the original three-line position closes the tray")
	ck(header.all(func(button: Control) -> bool: return controller._menu_scene.is_ancestor_of(button)), "closing restores every shortcut to the field HUD")
	root.set_meta("twilight_test_safe_rect", Rect2(96, 24, 1160, 600))
	root.size = Vector2i(800,360)
	await frames()
	if await tap(opener):
		var safe: Rect2 = SAFE_AREA.available(root).grow(0.01)
		ck(safe.encloses(scroll.get_global_rect()) and safe.encloses(close.get_global_rect()), "cutout keeps the entire list and close button reachable")
		ck(header.all(func(button: Control) -> bool: return safe.encloses(button.get_global_rect())), "cutout keeps all four header buttons reachable")
		ck(scroll.size == Vector2(350,470) and hud.menu_scroll_view.scroll_vertical == 0, "cutout fits all authored rows and reopens at the top")
		var skill_button: Node = header[2].get_parent()
		var activations: Array[Dictionary] = []
		skill_button.activation_result.connect(func(result: Dictionary) -> void: activations.append(result))
		if await tap(header[2]):
			ck(activations.size() == 1 and hud.active_section == "skills" and not shell.is_visible_in_tree(), "one header skill tap opens the live skills panel")
			ck(controller._menu_scene.is_ancestor_of(header[2]), "switching to skills restores the header to the HUD")
	root.remove_meta("twilight_test_safe_rect")

func overlapping_auto(hud: Node, world: Node) -> void:
	var controller: Node = hud.original_main_ui_controller
	var auto_area: Control = area(controller._combat_scene, COMBAT.ROOTS[COMBAT.PAD].auto)
	if not ck(is_instance_valid(auto_area), "original AUTO input area is mounted"): return
	var auto_button: Node = auto_area.get_parent()
	var activations: Array[Dictionary] = []
	auto_button.activation_result.connect(func(result: Dictionary) -> void: activations.append(result))
	for window_size: Vector2i in [Vector2i(2048, 919), Vector2i(960, 540)]:
		root.size = window_size
		await frames()
		if not await tap(area(controller._menu_scene, TOP.ALL)): return
		var tray: Control = hud.workspace
		var transform: Transform2D = auto_area.get_global_transform_with_canvas()
		var exposed: Vector2 = transform * (auto_area.size * Vector2(0.25, 0.5))
		var covered: Vector2 = transform * (auto_area.size * Vector2(0.75, 0.5))
		var parent_transform: Transform2D = tray.get_parent().get_global_transform_with_canvas()
		var edge: Vector2 = exposed.lerp(covered, 0.5)
		tray.position.x = (parent_transform.affine_inverse() * edge).x
		var label: String = " at %s" % window_size
		if not ck(tray.is_visible_in_tree() and BUTTON._control_contains(tray, covered) and not BUTTON._control_contains(tray, exposed), "open tray overlaps half of AUTO" + label): return
		activations.clear()
		var active: bool = world.player.auto_enabled
		screen_touch(covered, true)
		screen_touch(covered, false)
		ck(activations.is_empty() and world.player.auto_enabled == active, "covered tap cannot activate AUTO" + label)
		screen_touch(exposed, true)
		screen_touch(exposed, false)
		ck(activations.size() == 1 and world.player.auto_enabled != active, "exposed part of AUTO still toggles once" + label)
		var exposed_count: int = activations.size()
		var exposed_state: bool = world.player.auto_enabled
		screen_touch(exposed, true)
		var drag := InputEventScreenDrag.new()
		drag.index = 6
		drag.position = root.get_final_transform() * covered
		drag.relative = root.get_final_transform().basis_xform(covered - exposed)
		root.push_input(drag, false)
		screen_touch(covered, false)
		ck(activations.size() == exposed_count and world.player.auto_enabled == exposed_state, "drag into the tray does not activate AUTO on release" + label)
		screen_touch(exposed, true)
		await create_timer(0.4).timeout
		ck(activations.size() == exposed_count, "holding AUTO does not repeat activation" + label)
		screen_touch(exposed, false)
		ck(activations.size() == exposed_count + 1 and world.player.auto_enabled != exposed_state, "held AUTO fires once on release" + label)
		hud._close_workspace()
		await frames()

func run() -> void:
	root.size=Vector2i(2048,919)
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world;world.set_process(false);world.save_timer=-100000
	ck(QA.enter_game(world),"actual Main enters")
	await frames()
	world.player.set_physics_process(false);world.field_population.set_process(false)
	var original: bool=not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty()
	if original:
		await source_route(world.hud)
		world.hud._close_workspace()
		await overlapping_auto(world.hud, world)
		await source_alignment(world.hud)
	else:
		await fallback_route(world.hud)
	world.queue_free();await frames()
	print("SOURCE_FULL_MENU_SHELL_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"original_checked":original}, original, "original full menu shell touches")))
	quit(0 if failures.is_empty() else 1)
