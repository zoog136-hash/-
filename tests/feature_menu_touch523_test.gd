extends SceneTree
## Two screen-touch round trips per eligible menu route. Report gaps and
## unavailable windows separately. Never execute save/export, account switch,
## an explicit claim, purchase, draw, skill or reward selection. In an
## installed profile the first attendance and elixir visits initialize state.
const TOP=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const SHELL=preload("res://tests/source_full_menu_shell_main_test.gd")
const EXTRA=["equipment_collections","status_board","class_select","pvp_book","content523","log"]
const LOCAL=["class_select","combinations","clan_manage523","ai_users","field_activities523"]
const QA=preload("res://tests/qa_class_selection.gd")
const SECTIONS=["shop","exchange","warehouse","crafting","forge523","combinations","enhance","refine523","bless_refine523","emblems","guardians","weapon_mastery","domination_stone","titles","auto","settings","promo_code","character","post","attendance","pass","half_elixir","death523","clan523","clan_manage523","ai_users","field_activities523"]
var failures: Array[String]=[]
var inspection: Dictionary={}

# Review candidates only. A custom script or a parent may route input.
# Keep the profile and all item/user labels out of CI output.
func _inspect(node: Node, counts: Dictionary) -> void:
	if node is CanvasItem and not node.is_visible_in_tree():return
	if node is BaseButton and not node.disabled and node.mouse_filter!=Control.MOUSE_FILTER_IGNORE:
		var rect: Rect2=node.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,node.size)
		if rect.intersects(root.get_visible_rect()):
			counts.buttons+=1
			if node.get_script()==null and not node is OptionButton and not node is MenuButton:
				var routed: bool=false
				for key: String in ["pressed","button_down","button_up","toggled","gui_input"]:
					if not node.get_signal_connection_list(key).is_empty():
						routed=true
						break
				if not routed:counts.no_signal+=1
	if node.has_meta("source_button"):
		var button: Variant=node.get_meta("source_button")
		if is_instance_valid(button) and button is CanvasItem and button.is_visible_in_tree() and "_activation" in button:
			counts.authored+=1
			if not button._activation.is_valid():counts.no_callback+=1
	for child: Node in node.get_children():_inspect(child,counts)

func _sample(section: String, panel: Node) -> void:
	var counts: Dictionary={"buttons":0,"no_signal":0,"authored":0,"no_callback":0}
	_inspect(panel,counts)
	if not inspection.has(section):inspection[section]=[]
	inspection[section].append([counts.buttons,counts.no_signal,counts.authored,counts.no_callback])

func _initialize() -> void:
	_run.call_deferred()

func _tap_point(point: Vector2) -> bool:
	if not root.get_visible_rect().has_point(point):return false
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=0
		event.pressed=pressed
		event.position=point
		root.push_input(event,true)
		await process_frame
	await process_frame
	return true

func _tap(area: Control) -> bool:
	if not is_instance_valid(area) or not area.is_visible_in_tree() or area.size.x<=0 or area.size.y<=0:return false
	var point: Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
	if not root.get_visible_rect().has_point(point):return false
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=0
		event.pressed=pressed
		event.position=point
		root.push_input(event,true)
		await process_frame
	await process_frame
	return true

func _native_close(node: Node) -> Control:
	if node is CanvasItem and not node.is_visible_in_tree():return null
	if node.has_meta("source_button"):
		var button: Variant=node.get_meta("source_button")
		if is_instance_valid(button) and "_activation" in button:
			var action: Callable=button._activation
			# The PvP book asks through a guard: _window_tap.bind("_close_requested",[]).
			var closes: bool=action.is_valid() and (action.get_method()==&"_close_requested" or action.get_method()==&"_window_tap" and "_close_requested" in action.get_bound_arguments())
			if closes and button._input_available():
				return button._input_area
	for child: Node in node.get_children():
		var found: Control=_native_close(child)
		if found!=null:return found
	return null

func _round_trip(hud: Node, section: String) -> String:
	var controller: Node=hud.original_main_ui_controller
	if is_instance_valid(controller):
		if not await _tap(SHELL.area(controller._menu_scene,TOP.ALL)):return "no_menu"
	else:hud.toggle_menu()
	for frame: int in 3:await process_frame
	var tile: Control=hud.workspace.find_child("MenuTile_"+section,true,false)
	if not is_instance_valid(tile) or not tile.is_visible_in_tree():return "absent"
	hud.menu_scroll_view.ensure_control_visible(tile)
	for frame: int in 2:await process_frame
	if not await _tap(tile):return "outside"
	# Header controls are reparented on the first visit to character info.
	for frame: int in 4:await process_frame
	var opened: String=hud.active_section
	if section=="weapon_mastery" and opened.is_empty():
		var panel: Control=hud.get_parent().weapon_mastery.view
		if not is_instance_valid(panel) or not panel.is_visible_in_tree():return "not_open"
		_sample(section,panel)
		if not await _tap(panel.find_child("MasteryClose",true,false)):return "no_close/"+section
		if panel.is_visible_in_tree():return "remains/"+section
		return "closed/"+section
	if opened=="menu" or opened.is_empty():return "not_open"
	if not hud.workspace.visible:
		# The original 연금 choice (Refine_Popup_Select, c6d162cd 2026-12-14)
		# has no close button: a touch outside the popup closes it, as in the
		# original (source_chaos_catalog.gesture).
		var choice: bool=str(hud.original_main_ui_status.get("refine_window",{}).get("member",""))=="UI/Refine/Refine_Popup_Select.csb"
		if choice and _native_close(hud)==null:
			if not await _tap_point(Vector2(root.get_visible_rect().size.x*0.04,root.get_visible_rect().size.y*0.5)):return "no_close/"+opened
		elif not await _tap(_native_close(hud)):return "no_close/"+opened
		for frame: int in 4:await process_frame
		if not hud.active_section.is_empty():return "remains/"+opened
		return "source_closed/"+opened
	_sample(section,hud.workspace)
	if not await _tap(hud.workspace._close_button):return "no_close/"+opened
	if hud.workspace.visible or not hud.active_section.is_empty():return "remains/"+opened
	return "closed/"+opened

func _run() -> void:
	if FileAccess.file_exists("user://twilight_v20_save.json"):
		quit(2)
		return
	root.size=Vector2i(1280,720)
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	if not QA.enter_game(world,"기사"):
		quit(3)
		return
	for frame: int in 5:await process_frame
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	var hud: Node=world.hud
	var before: PackedByteArray=var_to_bytes([world.inventory,world.gold,world.quickslots])
	var stored: String=FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
	var rows: Dictionary={}
	var packed: bool=is_instance_valid(hud.original_main_ui_controller)
	if not packed and Array(OS.get_cmdline_user_args()).any(func(arg: String) -> bool:return arg.begins_with("--source523-pack=")):
		failures.append("original controller missing")
	var sections: Array=SECTIONS.duplicate()
	if packed:
		# Duplicates of the shop and character HUD controls are hidden.
		sections.erase("shop")
		sections.erase("character")
		sections.append_array(EXTRA)
	for section: String in sections:
		var runs: Array[String]=[]
		for attempt: int in 2:
			var revision: int=int(world.unconfirmed523.state.revision) if packed else 0
			var context: String=str(world.half_elixir.state.context) if packed else ""
			runs.append(await _round_trip(hud,section))
			hud._close_workspace()
			await process_frame
			var digest: String=FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
			if packed and attempt==0 and digest!=stored and not digest.is_empty():
				if section=="attendance" and int(world.unconfirmed523.state.revision)==revision+1:stored=digest
				if section=="half_elixir" and context.is_empty() and world.half_elixir.state.context=="KR:1":stored=digest
			if digest!=stored:failures.append(section+" unexpected save on visit "+str(attempt+1))
		rows[section]=runs[0] if runs[0]==runs[1] else ",".join(runs)
		if packed:
			var expected: String=("closed/" if section in LOCAL else "source_closed/")+("refine523" if section=="bless_refine523" else section)
			# Its screen opens from another original route; the tile left the
			# original menu (renewal_hud.ORIGINAL_ROUTE_TILES).
			if section in hud.ORIGINAL_ROUTE_TILES:expected="absent"
			if rows[section]!=expected:failures.append(section+" "+rows[section])
		else:
			var target: String="bless_refine523" if section in ["forge523","refine523"] else section
			if rows[section]!="closed/"+target:failures.append(section+" "+rows[section])
		if before!=var_to_bytes([world.inventory,world.gold,world.quickslots]):failures.append(section+" ownership")
	var after: String=FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
	if after!=stored:failures.append("save changed")
	print("FEATURE_MENU_TOUCH_RESULT ",JSON.stringify({"pack":is_instance_valid(hud.original_main_ui_controller),"checks":rows.size(),"failures":failures,"routes":rows,"buttons":inspection}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
