extends "res://tests/schedule_presets_main_test.gd"
## Installed 523 source field + UI52, including Aden 33334,32446.
## Disposable profile only. No movement fallback if the map is incomplete.
const TRAVEL=preload("res://scripts/maps/current523_map_teleport.gd")
const AREA="m523area:10249"
const TIME=preload("res://scripts/warehouse/schedule_return.gd")
var refused_writes:=0

func select_crossroads(win):
	var row=pick(win._scene,"_select",[34])
	if not check(row!=null,"visible row to swipe"):return false
	var at=center(row)
	for key in win._scrolls:
		var view=win._scrolls[key]
		if view.get("count",0)>10:
			var step=view.pitch*absf(view.content.get_global_transform_with_canvas().get_scale().y)
			for i in 3:await gesture(at,at-Vector2(0,2.5*step),0.0)
			check(win.selected==-1,"swipes do not press rows")
	return await click(win._scene,"_select",[104])

func exercise(w,h,m,win):
	w.level=99
	w.gold=9876543
	var before=holdings(w)
	var normal=TRAVEL.quote(w,AREA)
	print("ADEN_NORMAL ",normal.get("reason","ok")," ",w.orim_current_land())
	if not check(normal.ok and normal.row.land_teleport_id==85 and normal.price==11000,"installed ordinary map quote"):return
	check(w.auto_hunting_move(104,782).code=="LOCAL_POLICY_DISABLED","disabled by default")
	if not await select_crossroads(win):return
	await click(win._scene,"_start")
	await review(h,false)
	check(not w.auto_hunting_local_settings().enabled and holdings(w)==before,"decline opt-in")
	# The one start confirmation turns the local movement on. The move itself
	# is read again and refuses here: nothing is paid.
	await click(win._scene,"_start")
	w.gold=10999
	await review(h,true)
	w.gold=before[2]
	win.refresh()
	await frames()
	check(w.auto_hunting_local_settings().enabled and holdings(w)==before,"explicit opt-in only")
	await click(win._scene,"_select",[104])
	await review(h,true)
	await click(win._scene,"_select_saved",[104])
	check(m.schedule_settings().presets.lists[0]==[104],"saved field destination")
	var q=win._assess(win._entry(104))
	print("ADEN_QUOTE ",q)
	if not check(q.ok and q.area_id==AREA and q.price==normal.price and q.source_cell==Vector2i(33334,32446),"matches normal route"):return
	var compared=0
	var ready=0
	for entry in win._grounds.values():
		if int(entry.category.ID)!=11:continue
		var assessed=win._assess(entry)
		for row in TRAVEL.destinations():
			if row.land_teleport_id!=int(entry.teleport.ID):continue
			var normal_row=TRAVEL.quote(w,row.id)
			compared+=1
			if assessed.ok:
				check(normal_row.ok and assessed.area_id==row.id and assessed.price==normal_row.price,"allowed route "+row.id)
				ready+=1
			else:
				check(not normal_row.ok or assessed.code=="NO_SAFE_CELL","closed route "+row.id)
			break
	print("ADEN_FIELD ",compared," ready=",ready)
	check(compared==49,"every Aden Field entry joined")
	var start_settings=m.schedule_settings()
	start_settings.enabled=true
	var limit=TIME.category_limit(m.schedule_definitions(),11)
	print("ADEN_LIMIT ",limit)
	if not check(limit>0 and m.schedule_save(TIME.add_time(start_settings,11,m.schedule_day(),limit)),"exhausted field time fixture"):return
	check(w.auto_hunting_move(104,782).code=="SCHEDULE_TIME_EXPIRED" and holdings(w)==before,"time guard")
	check(m.schedule_save(start_settings),"restore field time")
	check(w.auto_hunting_move(104,662).code=="UNKNOWN_LANDING_LINK","wrong link")
	check(w.auto_hunting_move(484,1422).code=="GEM_WALLET_DISABLED","Hadin requires own opt-in")
	check(holdings(w)==before and not m.schedule_edit_locked(),"invalid selection no action")
	await click(win._scene,"_start")
	await review(h,false)
	check(holdings(w)==before,"cancel is free")
	await click(win._scene,"_start")
	w.gold=10999
	await review(h,true)
	check(w.gold==10999 and not w.player.auto_enabled and not m.schedule_started and w.player.global_position==before[1],"rechecks balance")
	w.gold=before[2]
	win.refresh()
	await frames()
	check(w._save_game_durable(true)==OK,"baseline save")
	var digest=FileAccess.get_sha256(w.save_path())
	w.equipment_collections.test_save_writer=func(_path:String,_data:Dictionary)->Error:
		refused_writes+=1
		return ERR_CANT_CREATE
	await click(win._scene,"_start")
	await review(h,true)
	w.equipment_collections.test_save_writer=Callable()
	print("ADEN_FAILURE ",refused_writes," ",w.orim_current_land()," ",w.gold)
	check(refused_writes==1 and holdings(w)==before and not m.schedule_edit_locked() and FileAccess.get_sha256(w.save_path())==digest,"writer refusal rolls back")
	await click(win._scene,"_start")
	await review(h,true)
	w._finish_background_save(true)
	print("ADEN_ARRIVED ",w.orim_current_land()," ",w.gold," ",w.player.auto_enabled," ",m.schedule_started)
	check(w.orim_current_land().cell==[33334,32446] and w.player.global_position==q.destination and w.gold==before[2]-q.price,"same cell, one fee")
	check(w.player.auto_enabled and m.schedule_started and m.schedule_edit_locked() and m.schedule_settings().hunt_category==11,"schedule running in Field category")
	var cursor=w.character_cursor_snapshot()
	print("ADEN_CURSOR ",cursor)
	check(cursor.native_land_id==4 and int(cursor.source_position[0])==33334 and int(cursor.source_position[1])==32446,"character travel cursor")
	check(not w.auto_hunting_move(104,782).ok and w.gold==before[2]-q.price,"repeat refused")
	var clock=[int(Time.get_unix_time_from_system())]
	m.test_unix_time=func():return clock[0]
	m._time_tick()
	clock[0]+=2
	m._time_tick()
	check(TIME.time_used(m.schedule_settings(),11,m.schedule_day())==2,"field hunt charged two seconds")
	await click(win._scene,"_stop")
	check(not w.player.auto_enabled and not m.schedule_started and not m.schedule_edit_locked(),"stopped")
	var auto_button=h.original_main_ui_controller._combat_scene.source_nodes[COMBAT.ROOTS[COMBAT.PAD].auto].get_meta("source_button")
	await click(win._scene,"_close_requested")
	await tap(center(auto_button._input_area))
	check(w.player.auto_enabled and not m.schedule_edit_locked() and not m.schedule_started,"normal AUTO after stop")
	m._time_tick()
	clock[0]+=3
	m._time_tick()
	print("ADEN_AUTO ",m.schedule_settings().hunt_category)
	check(m.schedule_settings().hunt_category==0 and TIME.time_used(m.schedule_settings(),11,m.schedule_day())==2,"normal AUTO preserves remaining paid hunt time")
	m.test_unix_time=Callable()
	await tap(center(auto_button._input_area))
	w._load_game(true)
	await frames()
	print("ADEN_RELOAD ",w.orim_current_land()," ",w.gold)
	check(not w.source_save_blocked and w.gold==before[2]-q.price and w.orim_current_land().cell==[33334,32446],"saved debit and source cursor")
	# Optional second region on the same installed map. Use the ordinary
	# teleport itself as the control for the preset test's first destination.
	var forest=TRAVEL.quote(w,"m523area:10649")
	var prior=holdings(w)
	var control=w.current523_map_teleport("m523area:10649")
	print("ADEN_FOREST_CONTROL ",control," ",w.orim_current_land())
	if forest.ok:
		var cell=w.orim_current_land().cell
		check(control.ok and control.saved and w.gold==prior[2]-8000 and cell[0] in [32850,32851] and cell[1] in [33002,33003],"normal forest travel")
	else:
		check(not control.ok and holdings(w)==prior,"normal missing forest refusal")
	exercise_finished=true
