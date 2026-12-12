extends SceneTree
## Two screen-touch round trips per eligible menu route. Report gaps and
## unavailable windows separately. Never execute save/export, account switch,
## a claim, purchase, draw, skill or reward selection in this inspection.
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

func _round_trip(hud: Node, section: String) -> String:
	hud.toggle_menu()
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
	if not hud.workspace.visible:return "separate/"+opened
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
	for section: String in SECTIONS:
		var runs: Array[String]=[]
		for attempt: int in 2:
			runs.append(await _round_trip(hud,section))
			hud._close_workspace()
			await process_frame
		rows[section]=runs[0] if runs[0]==runs[1] else ",".join(runs)
		if not is_instance_valid(hud.original_main_ui_controller):
			var target: String="bless_refine523" if section in ["forge523","refine523"] else section
			if rows[section]!="closed/"+target:failures.append(section+" "+rows[section])
		if before!=var_to_bytes([world.inventory,world.gold,world.quickslots]):failures.append(section+" ownership")
	var after: String=FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
	if after!=stored:failures.append("save changed")
	print("FEATURE_MENU_TOUCH_RESULT ",JSON.stringify({"pack":is_instance_valid(hud.original_main_ui_controller),"checks":rows.size(),"failures":failures,"routes":rows,"buttons":inspection}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
