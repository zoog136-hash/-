extends "res://tests/field_ui52_main_test.gd"
const COMBAT=preload("res://scripts/ui/original_ui/source_main_combat_bindings.gd")

var exercise_finished:=false

func run():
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
	var m=w.inventory_automation.maintenance
	var win=await open_schedule(h)
	if win!=null:await exercise(w,h,m,win)
	check(exercise_finished,"Main exercise completed")
	print("SCHEDULE_PRESETS_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	w.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func open_schedule(h):
	var ui=h.original_main_ui_controller
	await click(ui._menu_scene,"open_menu")
	var tile=h.workspace.find_child("MenuTile_auto",true,false)
	if not check(is_instance_valid(tile) and tile.is_visible_in_tree(),"schedule tile"):return null
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames(3)
	await tap(center(tile))
	var win=ui.feature_window("schedule")
	if not check(win!=null and win.is_open() and win._editor,"original schedule editor"):return null
	return win

func review(h,accept: bool):
	var dialog=h.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(dialog) and dialog.is_visible_in_tree(),"review visible"):return
	await tap(center(dialog.confirm_button if accept else dialog.cancel_button))
	check(not h.has_node("Root/TwilightConfirmation"),"review closed")

func holdings(w):
	return [w.active_map_id,w.player.global_position,w.gold,w.inventory.duplicate(true),w.player.auto_enabled]

func exercise(w,h,m,win):
	var original=holdings(w)
	var before=m.schedule_settings()
	check(not before.has("presets"),"legacy settings start without lists")
	await click(win._scene,"_select",[4])
	check(win.selected==4,"select first original field ground")
	await click(win._scene,"_select",[4])
	await review(h,false)
	check(m.schedule_settings()==before,"cancel preserves legacy settings")
	await click(win._scene,"_select",[4])
	await review(h,true)
	if not check(m.schedule_settings().get("presets",{})=={"active":1,"lists":[[4],[],[]]},"confirmed first list"):return
	check(pick(win._scene,"_select_saved",[4])!=null,"saved ground appears in right list")
	await click(win._scene,"_options")
	await click(win._scene,"_tab",["hunt"])
	check(pick(win._scene,"_select_saved",[4])!=null,"option tab round trip preserves list")
	await click(win._scene,"_switch_set",[2])
	await click(win._scene,"_select",[14])
	await click(win._scene,"_select",[14])
	await review(h,true)
	await click(win._scene,"_switch_set",[3])
	await click(win._scene,"_category",[21])
	await click(win._scene,"_select")
	var third=win.selected
	await click(win._scene,"_select",[third])
	await review(h,true)
	await click(win._scene,"_category",[1])
	await click(win._scene,"_select")
	var special=win.selected
	await click(win._scene,"_select",[special])
	await review(h,true)
	check(m.schedule_settings().presets.lists[2]==[third,special] and pick(win._scene,"_select_saved",[special])!=null,"different original categories append in touch order")
	var expected={"active":3,"lists":[[4],[14],[third,special]]}
	check(m.schedule_settings().presets==expected and third>0,"independent presets including Hadin")
	await click(win._scene,"_select_saved",[third])
	await click(win._scene,"_remove_selected")
	await review(h,false)
	check(m.schedule_settings().presets==expected,"remove cancelled")
	await click(win._scene,"_review_edit",["reset",-1])
	await review(h,true)
	check(win._active_ids(win._presets).is_empty(),"only SET3 reset")
	await click(win._scene,"_switch_set",[2])
	await click(win._scene,"_select_saved",[14])
	await click(win._scene,"_remove_selected")
	w.source_save_blocked=true
	await review(h,true)
	w.source_save_blocked=false
	check(win._active_ids(win._presets)==[14] and m.schedule_settings().presets.lists[1]==[14],"write refusal preserves list")
	await click(win._scene,"_remove_selected")
	await review(h,true)
	check(m.schedule_settings().presets=={"active":2,"lists":[[4],[],[]]},"retry removes exact entry")
	check(holdings(w)==original,"settings do not move, charge or start")
	await click(win._scene,"_close_requested")
	w._load_game(true)
	await frames()
	check(not w.source_save_blocked,"settings accepted after reload")
	win=await open_schedule(h)
	if win==null:return
	check(win._presets=={"active":2,"lists":[[4],[],[]]},"selection and lists survive reload")
	await click(win._scene,"_close_requested")
	var auto_button=h.original_main_ui_controller._combat_scene.source_nodes[COMBAT.ROOTS[COMBAT.PAD].auto].get_meta("source_button")
	await tap(center(auto_button._input_area))
	win=await open_schedule(h)
	if win==null:return
	await click(win._scene,"_switch_set",[1])
	check(w.player.auto_enabled and win._presets.active==1 and pick(win._scene,"_select_saved",[4])!=null,"ordinary AUTO permits switching")
	await click(win._scene,"_close_requested")
	await tap(center(auto_button._input_area))
	check(not w.player.auto_enabled,"ordinary AUTO turned off")
	# Disposable account, opt in to the existing local Aden movement policy.
	var options=w.auto_hunting_local_settings()
	options.enabled=true
	check(w.auto_hunting_set_local_settings(options).ok,"enable existing policy")
	w.level=99
	w.gold=9876543
	win=await open_schedule(h)
	if win==null:return
	await click(win._scene,"_select_saved",[4])
	var quote=win._assess(win._entry(4))
	print("SCHEDULE_START ",quote.get("code","")," ",quote.get("reason","")," map=",w.active_map_id," field=",w.field_map.get_script().resource_path," land=",win._entry(4).destinations[0].land.ID)
	var starting=holdings(w)
	await click(win._scene,"_start")
	if quote.ok:
		await review(h,false)
		check(holdings(w)==starting and not m.schedule_edit_locked(),"cancelling move does not lock or charge")
		await click(win._scene,"_start")
		await review(h,true)
		print("SCHEDULE_ARRIVAL ",w.orim_current_land()," price=",quote.price," debit=",starting[2]-w.gold)
		check(w.gold==starting[2]-quote.price and w.player.global_position==quote.destination and w.player.auto_enabled,"start reaches actual quoted cell and charges once")
	else:
		var ordinary=preload("res://scripts/maps/current523_map_teleport.gd").quote(w,"m523area:10649")
		check(not ordinary.ok and quote.code=="MAP_REFUSED" and quote.reason==ordinary.reason and not h.has_node("Root/TwilightConfirmation"),"uninstalled terrain refused by both routes")
		check(holdings(w)==starting and not m.schedule_edit_locked(),"rejected start preserves position, costs and editability")
		# Separate fixture for the UI during hunting. No landing or debit.
		print("SCHEDULE_LOCK_FIXTURE post-start state only")
		h.auto_pressed.emit()
		m.schedule_started=true
		win.refresh()
		await frames()
	await click(win._scene,"_switch_set",[3])
	check(m.schedule_edit_locked() and m.schedule_settings().presets.active==1,"active hunt rejects SET changes")
	await click(win._scene,"_review_edit",["reset",-1])
	check(not h.has_node("Root/TwilightConfirmation") and m.schedule_settings().presets.lists[0]==[4],"active hunt rejects reset")
	await click(win._scene,"_stop")
	check(not w.player.auto_enabled and not m.schedule_edit_locked(),"schedule stop releases edit lock")
	await click(win._scene,"_switch_set",[3])
	check(win._presets.active==3,"editable after stop")
	exercise_finished=true
