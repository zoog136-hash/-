extends "res://tests/item_stacking523_test.gd"

func frames(n: int=4) -> void:
	for i in n: await process_frame

func press(control: Control, label: String) -> bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),label+" visible"): return false
	var p := control.get_global_transform_with_canvas()*(control.size*.5)
	print("PLAY_TAP ",label," ",p)
	for down: bool in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=9
		e.pressed=down
		e.position=p
		root.push_input(e,true)
		await process_frame
	await frames()
	return true

func click_node(scene: Node, offset: int) -> bool:
	if not check(is_instance_valid(scene) and scene.source_nodes.has(offset),"node "+str(offset)):return false
	return await press(scene.source_nodes[offset].get_meta("source_button")._input_area,str(offset))

func supply(w: Node,id:int,qty:int=1) -> bool:
	return INVENTORY.commit(w,[{"item_class_id":id,"amount":qty,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})

func run()->void:
	if not check(not FileAccess.file_exists("user://twilight_v20_save.json"),"isolated profile"):
		quit(1)
		return
	root.size=Vector2i(2048,919)
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	w.save_timer=-100000
	check(QA.enter_game(w),"entry")
	w.field_population.set_process(false)
	w.player.set_physics_process(false)
	w._clear_monsters()
	w._clear_drops()
	await frames(60)
	if "--floor" in OS.get_cmdline_user_args():await exercise_floor(w)
	else:await exercise_chat(w)
	w.queue_free()
	await frames()
	print("PLAY_SYSTEM_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func exercise_chat(w:Node)->void:
	var hud:Node=w.hud
	var ctrl:Node=hud.original_main_ui_controller
	for pair: Array in [[4,"Grade4"],[5,"Grade5"],[32,"Grade6"],[52,"Grade7"]]:
		var grade: Dictionary=SOURCE.row("Grade",pair[0])
		var rgb: Dictionary=SOURCE.row("ColorTable",grade.get("ColorID",0))
		check(grade.get("Name")==pair[1] and not rgb.is_empty(),"original grade and colour "+str(pair[0]))
	check(supply(w,308),"rare actual item")
	await frames()
	check(hud.system_loot.is_empty(),"no rare message")
	var save:=FileAccess.get_sha256(w.save_path())
	var tmp:String=w.save_path()+".tmp"
	if not check(DirAccess.make_dir_absolute(tmp)==OK,"block isolated writer"):return
	var failed:=supply(w,274)
	DirAccess.remove_absolute(tmp)
	await frames()
	check(not failed and hud.system_loot.is_empty() and save==FileAccess.get_sha256(w.save_path()),"failed write silent")
	w._load_game(true)
	await frames()
	for id:int in [274,274,262,322]:
		check(supply(w,id,2 if id==274 else 1),"actual committed grant "+str(id))
		await frames()
		print("PLAY_HIST ",hud.system_loot.size()," ",str(hud.system_loot.back()) if not hud.system_loot.is_empty() else "")
	var notice:Node2D=ctrl._loot_notice
	print("PLAY_CENTER ",is_instance_valid(notice)," ",hud.active_section)
	if check(is_instance_valid(notice) and notice.is_visible_in_tree(),"original center"):
		var pos: Vector2=notice.source_nodes[180].get_global_transform_with_canvas().origin
		check(pos.distance_to(root.get_visible_rect().get_center())<1.0,"notice is centred")
	check(hud.system_loot.size()==4 and slots(w,274)==[4],"one line per award including existing stack")
	for i in 20:
		check(supply(w,262),"repeat actual stack")
		await frames(2)
	var quick:RefCounted=ctrl._quickslot_view
	if not check(quick!=null,"real QuickSlot"):return
	var opened:=await press(quick._chat_button,"HUD chat")
	print("PLAY_HUD ",opened," ",hud.active_section," ",str(hud.original_main_ui_status.get("combat_log_window",{})).left(220))
	if not check(ctrl.feature_window_is_open("combat_log"),"mounted Chat_All"):return
	var chat:RefCounted=ctrl.feature_window("combat_log")
	check(chat.system_only,"HUD chat opens directly on System")
	for pair: Array in [[26756,1784,true],[26756,1044,false],[17932,1044,true]]:
		if not await click_node(chat._scene,36344):return
		if not await click_node(chat._filters,pair[0]):return
		if not await click_node(chat._filters,pair[1]):return
		check(chat.system_only==pair[2],"filter cancel/confirm")
	check(chat.history.get_parsed_text().contains("캔슬레이션"),"visible system item text")
	var history: RichTextLabel=chat.history
	var bar:=history.get_v_scroll_bar()
	var initial:float=bar.value
	var at:=history.get_global_transform_with_canvas()*(history.size*.5)
	var touch:=InputEventScreenTouch.new()
	touch.index=7
	touch.pressed=true
	touch.position=at
	root.push_input(touch,true)
	await process_frame
	var drag:=InputEventScreenDrag.new()
	drag.index=7
	drag.relative=Vector2(0,85)
	drag.position=at+drag.relative
	root.push_input(drag,true)
	await process_frame
	touch.pressed=false
	touch.position=drag.position
	root.push_input(touch,true)
	await frames()
	print("PLAY_SCROLL ",initial," ",bar.value," ",bar.max_value," ",bar.page)
	check(bar.value<initial,"drag scroll")
	await click_node(chat._scene,65088)
	check(not chat.is_open(),"chat closed")
	w._load_game(true)
	await frames()
	check(hud.system_loot.is_empty() and slots(w,274)==[4],"reload without replay")

func exercise_floor(w: Node) -> void:
	var hud: Node=w.hud
	var probe: Dictionary=_floor_entry(274)
	if probe.is_empty():
		admit_droppers(274)
		probe=_floor_entry(274)
	if not check(not probe.is_empty(),"original eligible drop"):return
	var floor_item: Button=w._spawn_ground_drop(probe.item_name,w.player.global_position,1,"",D.ground_metadata(probe))
	if not check(is_instance_valid(floor_item),"original map drop"):return
	var floor_id:=str(floor_item.get_meta("id"))
	await create_timer(float(w.ground_loot.MIN_VISIBLE_MS)/1000.0+0.2).timeout
	if not await press(floor_item,"actual drop input"):return
	if not check(w.loot_pickup.selected_id==floor_id,"floor item selected"):return
	if not await press(floor_item,"repeat selected drop to pick up"):return
	await frames()
	print("PLAY_PICKED ",hud.system_loot," ",slots(w,274))
	if not check(hud.system_loot.size()==1 and hud.system_loot[0].id==274 and slots(w,274)==[1],"single pickup published"):return
	var uid: String=""
	for id:String in w.item_instances:
		if w.item_instances[id].get("name")==probe.item_name:uid=id
	w._warehouse_transfer(probe.item_name,1,"deposit",uid)
	await frames()
	var held:String=""
	for id:String in w.warehouse.instances:
		if w.warehouse.instances[id].get("name")==probe.item_name:held=id
	if not check(not held.is_empty(),"exact deposit"):return
	w._warehouse_transfer(probe.item_name,1,"withdraw",held)
	await frames()
	check(slots(w,274)==[1] and hud.system_loot.size()==1,"warehouse is not an award")
	check(w._save_game(true)==OK,"save existing bag")
	w._load_game(true)
	await frames()
	check(hud.system_loot.is_empty() and slots(w,274)==[1],"no replay")
	for pair: Array in [[32,425],[52,160062]]:
		var before: int=hud.system_loot.size()
		check(supply(w,pair[1]),"issue upper grade "+str(pair[0]))
		await frames()
		check(hud.system_loot.size()==before+1 and hud.system_loot.back().grade==pair[0],"one upper grade line "+str(pair[0]))
