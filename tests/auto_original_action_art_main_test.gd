extends SceneTree
const BIND=preload("res://scripts/ui/original_ui/source_main_combat_bindings.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA=preload("res://tests/qa_class_selection.gd")
var checks:=0
var failures:Array[String]=[]
func ck(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures.append(msg);printerr("AUTO_ORIGINAL_ACTION_ART_FAIL ",msg)
	return ok
func _initialize()->void:run.call_deferred()
## With the original 523 UI the 자동사냥 tile is the original schedule entry
## (MainMenu_Schedule or its resident SourceScheduleIcon when only
## UI52 is selected). The TWILIGHT
## status page (SourceAutoActionIcon / AutoSettingToggle) is the no-pack
## fallback. The real auto toggle is the original HUD pad's Auto button.
func native_auto(w:Node,hud:Node,tile:Button)->void:
	var controller:Node=hud.original_main_ui_controller
	if not ck(is_instance_valid(controller) and is_instance_valid(controller._combat_scene),"admitted authored gameplay HUD"):return
	var art:=tile.get_node_or_null("SourceScheduleIcon") as TextureRect
	if tile.has_meta("source_menu_face"):art=tile.get_meta("source_menu_face").states.normal
	var routed:Dictionary=controller.menu_action_art("schedule") if controller.has_method("menu_action_art") else {}
	# The CSB renderer binds its display colour on a variant of the base.
	const Material523=preload("res://scripts/ui/original_ui/source_material.gd")
	ck(art!=null and art.is_visible_in_tree() and routed.get("texture") is Texture2D and art.texture==routed.texture and Material523.display_base(art.material)==routed.get("material"),"visible auto menu artwork uses the identical resident original asset")
	tile.pressed.emit()
	for _i:int in range(3):await process_frame
	ck(hud.active_section=="auto" and controller.feature_window_is_open("schedule"),"menu tile opens the original schedule window")
	controller.close_feature_windows("")
	hud._close_workspace()
	for _i:int in range(3):await process_frame
	var target:Node=controller._combat_scene.source_nodes.get(BIND.ROOTS[BIND.PAD].auto)
	var button:Node=target.get_meta("source_button") if is_instance_valid(target) and target.has_meta("source_button") else null
	var area:Control=button.get("_input_area") as Control if is_instance_valid(button) else null
	if ck(is_instance_valid(area) and area.is_visible_in_tree(),"existing gameplay action remains available"):
		var previous:bool=w.player.auto_enabled
		var at:Vector2=area.get_global_transform_with_canvas()*(area.size*0.5)
		for pressed:bool in [true,false]:
			var event:=InputEventScreenTouch.new();event.index=0;event.position=at;event.pressed=pressed
			root.push_input(event,true)
			await process_frame
		for _i:int in range(3):await process_frame
		ck(w.player.auto_enabled!=previous,"the original HUD Auto button toggles the real auto hunting")
		# Fx_Auto is authored transparent; only its own clip lights the button.
		var pad:Node2D=controller._combat_scene
		var icon:Node2D=pad.source_nodes[25816]
		var shown:Color=icon.get_meta("source_display_color",Color.WHITE)
		for on:bool in [true,false]:
			w.player.set_auto_enabled(on)
			controller.refresh_combat()
			ck(pad.playback_status().playing==on and (not on or pad.playback_status().clip=="Fx_Auto"),"the lit AUTO runs exactly while auto hunting is on")
			for _i:int in range(3):await process_frame
			ck(icon.is_visible_in_tree() and icon.get_meta("source_display_color",Color.WHITE)==shown,"the lit AUTO leaves the target button as it was")
		ck(pad.source_nodes.has(BIND.ATTACK_PICTURE),"the attack button has its picture")
		w.player.set_auto_enabled(previous)
func run()->void:
	var w:Node=load("res://Main.tscn").instantiate();root.add_child(w)
	w.set_process(false);w.player.set_physics_process(false);w.field_population.set_process(false)
	ck(QA.enter_game(w),"actual Main class selection")
	for _i:int in range(5):await process_frame
	var hud:Node=w.hud
	var original:bool=not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty()
	hud.toggle_menu()
	var tile:Button=hud.menu_page.find_child("MenuTile_auto",true,false)
	if ck(tile!=null,"actual Main full menu auto tile"):
		if original:await native_auto(w,hud,tile)
		else:
			var art:=tile.get_node_or_null("SourceActionIcon") as TextureRect
			ck(art!=null and art.texture==null,"missing original has text, never handmade icon")
			tile.pressed.emit()
			var shown:TextureRect=hud.workspace.find_child("SourceAutoActionIcon",true,false)
			ck(hud.active_section=="auto" and shown!=null and shown.is_visible_in_tree(),"menu tile opens actual auto status banner")
			if shown!=null:ck(shown.texture==null,"actual status view uses identical art or retains text")
			var action:Button=hud.workspace.find_child("AutoSettingToggle",true,false)
			if ck(action!=null,"existing gameplay action remains available"):
				var previous:bool=w.player.auto_enabled
				action.pressed.emit()
				ck(w.player.auto_enabled!=previous,"launch opens same real auto-hunting toggle, not a decorative replacement")
				w.player.set_auto_enabled(previous)
	w.queue_free();await process_frame
	print("AUTO_ORIGINAL_ACTION_ART_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures}, not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty(), "original HUD Auto artwork on the menu tile and status view")))
	quit(0 if failures.is_empty() else 1)
