extends "res://tests/quickslot_register523_main_test.gd"
## Optional installed UI52 regression. No individual save or live account is used.
## The original region list is real. The map texture uses the same offer
## adapter as original_ui_map_favorites_main_test. No teleport is accepted.
const MapTest = preload("res://tests/original_ui_map_favorites_main_test.gd")
var field = MapTest.MapField.new()

func run()->void:
	if FileAccess.file_exists("user://twilight_v20_save.json") or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	root.size=Vector2i(2048,919)
	var w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.set_process(false)
	w.save_timer=-100000
	check(QA.enter_game(w),"entry")
	for i in 200:
		if w.hud.original_main_ui_controller!=null and w.loading_readiness().get("ready",false):break
		await process_frame
	await frames(14)
	w.player.set_physics_process(false)
	w.field_population.set_process(false)
	w._clear_monsters()
	var h=w.hud
	var ui=h.original_main_ui_controller
	if not check(is_instance_valid(ui),"verified original HUD"):
		await finish52(w)
		return
	for key in ["변신","마법인형","성물","skill_card523","equipment_collections","memory_places","card_swap523","quick_change523","quick_summon523","status_board","source_dungeons"]:
		await click(ui._menu_scene,"open_menu")
		await frames(3)
		var tile=h.workspace.find_child("MenuTile_"+key,true,false)
		if check(is_instance_valid(tile) and tile.is_visible_in_tree(),"menu button "+key):
			h.menu_scroll_view.ensure_control_visible(tile)
			await frames(3)
			if not check(root.get_visible_rect().has_point(center(tile)),"visible "+key):continue
			await tap(center(tile))
			check(h.active_section==("teleport" if key=="memory_places" else key),"active route "+key)
		if key=="source_dungeons":break
		if key in ["quick_change523","quick_summon523"]:
			var window=ui.feature_window("quick_change" if key=="quick_change523" else "quick_summon")
			if check(is_instance_valid(window) and window.is_open(),"quick installed "+key):
				if key=="quick_change523":
					for mode in ["edit","grade","quick"]:
						await click(window._scene,"_set_mode",[mode])
						check(window.mode==mode,"mode "+mode)
				else:
					for mode in ["list","quick"]:
						await click(window._scene,"_set_tab",[mode])
						check(window.tab==mode,"tab "+mode)
				await click(window._scene,"_close_requested")
				check(not window.is_open(),"close "+key)
		else:
			var b=pick(h,"_close_requested")
			if check(b!=null,"close target "+key):
				await tap(center(b))
				check(h.active_section.is_empty(),"return from "+key)
		if not h.active_section.is_empty():h._close_workspace()
		await frames(3)
	await frames()
	var view=ui.dungeon_window()
	var gold=w.gold
	var diamonds=w.inventory.get("다이아",0)
	var area=w.active_map_id
	if check(ui.dungeon_window_is_open(),"mounted"):
		for tag in ["orim","world","master","special"]:
			await click(view._scene,"_set_tab",[tag])
			check(view.tab==tag and view.last_result.get("ok",false),"active "+tag)
			if tag=="orim":
				if check(pick(view._scene,"_next_hero")!=null,"Orim hero button"):
					await click(view._scene,"_next_hero")
					check(view.hero>=0,"hero selected")
					await click(view._scene,"_clear_hero")
					check(view.hero==-1,"hero cleared")
				if check(pick(view._scene,"_toggle_story")!=null,"Orim story button"):
					await click(view._scene,"_toggle_story")
					check(view.story_open,"story open")
					await click(view._scene,"_toggle_story")
					check(not view.story_open,"story close")
			if tag=="special":
				if check(pick(view._scene,"_open_time")!=null,"time button"):
					await click(view._scene,"_open_time")
					check(view.time_open,"time shown")
					await click(view._scene,"_close_time")
					check(not view.time_open,"time closed")
				h.message_label.text=""
				await click(view._scene,"_special_pressed",[0])
				var box=h.get_node_or_null("Root/TwilightConfirmation")
				if is_instance_valid(box):
					await tap(center(box.cancel_button))
					check(not is_instance_valid(h.get_node_or_null("Root/TwilightConfirmation")),"cancel entry")
				else:
					var reason: String=w.dungeon_play.special_block(view.rows[0])
					check(not reason.is_empty() and h.message_label.text==reason,"show precise admission refusal")
		# Btn_Close spans the whole background. Its center is obscured by
		# the dungeon list. Tap the visible upper-right area of the button.
		var close=pick(view._scene,"_close_requested")
		if check(close!=null,"dungeon close area"):
			var top_right=Vector2(root.get_visible_rect().end.x-24.0,32.0)
			check(Rect2(Vector2.ZERO,close.size).has_point(close.get_global_transform_with_canvas().affine_inverse()*top_right),"close inside viewport and source button")
			await tap(top_right)
		check(not ui.dungeon_window_is_open() and w.gold==gold and w.inventory.get("다이아",0)==diamonds and w.active_map_id==area,"exit no travel")
	h._close_workspace()
	await frames()
	var ctx=func():return {"ok":true,"field_map":field,"offered_world_id":MapTest.WORLD_ID,"world_label":"아덴"}
	var sink=func(_event,_ctx):return {"ok":false}
	check(ui.bind_world_map(MapTest.AreaOffer.new(),ctx,sink).get("ok",false),"area")
	if check(h.open_world_map_from_minimap(),"map entry"):
		await frames()
		var m=ui._world_map
		var sc=m._scene
		if await click(sc,"open_hadin_from_map"):
			var win=ui.teleport_window()
			if check(win!=null and win.is_open() and not sc.visible,"hadin covers map"):
				check(win.selected().is_empty() and not win._rows.is_empty(),"unselected")
				await click(win._scene,"_select")
				check(not win.selected().is_empty(),"selected")
				var back=InputEventKey.new()
				back.keycode=KEY_ESCAPE
				back.pressed=true
				root.push_input(back,true)
				await frames()
				check(not win.is_open() and sc.visible and m._scene==sc,"return")
				check(w.gold==gold and w.inventory.get("다이아",0)==diamonds and w.active_map_id==area,"no movement charge")
	await finish52(w)
func pick(parent,method,args=null):
	if not is_instance_valid(parent):return null
	for n in parent.find_children("*","Node2D",true,false):
		if not n.has_meta("source_button"):continue
		var b=n.get_meta("source_button")
		if b._activation.get_method()!=method or not b._input_available():continue
		if args!=null and b._activation.get_bound_arguments()!=args:continue
		if not root.get_visible_rect().has_point(center(b._input_area)):continue
		if b._hit_viewport(center(b._input_area)):return b._input_area
	return null
func click(parent,method,args=null):
	var b=pick(parent,method,args)
	if not check(b!=null,"button "+method+" "+str(args)):return false
	await tap(center(b))
	return true
func finish52(w):
	print("FIELD_UI52_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	w.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
