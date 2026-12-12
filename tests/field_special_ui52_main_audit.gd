extends "res://tests/original_map_travel_main_audit.gd"
## Optional Linux rendering test for a disposable single-character XDG profile.
## Use the same local inputs as hadin_transition_main_audit and installed land 22701.

func run() -> void:
	if OS.get_environment("TWILIGHT_HADIN_MAIN_AUDIT")!="1" or OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json") or DisplayServer.get_name()=="headless":
		quit(2)
		return
	root.size=Vector2i(960,432)
	preload("res://scripts/boot/build_flags.gd").release_screens_preview=true
	if await _enter_main():
		world.level=90
		world.gold=5000000
		world.mark_ownership_changed()
		world.save_timer=-100000
		if check(world._save_game(true)==OK,"funds"):
			await visit()
	if is_instance_valid(world):world.queue_free()
	await frames()
	print("SPECIAL52_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func visit():
	var before=_wallet_and_land()
	for step in ["cancel","enter","leave"]:
		if not ui.dungeon_window_is_open():
			world.hud.open_source_dungeons()
			await frames(8)
		var menu=ui.dungeon_window()
		if not check(menu!=null and menu.is_open(),"menu"):return
		if menu.tab!="special":
			if not await _hit(_button_for(menu._scene,"_set_tab",["special"]),"tab"):return
		var i=menu.rows.find_custom(func(row):return int(row.row.ID)==41)
		if not check(i>=0,"special entry 41"):return
		var fee=menu.rows[i].teleport.TeleportCost
		var button=_button_for(menu._scene,"_special_pressed",[i])
		if not await _hit(button,"special row"):return
		var box=world.hud.get_node_or_null("Root/TwilightConfirmation")
		if not check(is_instance_valid(box),"review "+world.hud.message_label.text):return
		if step=="cancel":
			if not await _hit(box.cancel_button,"cancel"):return
			check(_wallet_and_land()==before,"unchanged")
			continue
		if not await _confirm_travel():return
		var after=_wallet_and_land()
		print("U52_VISIT ",step," ",after[2]," ",fee," ",before[0]-after[0]," ",world.hud.message_label.text)
		check(before[0]-after[0]==fee and before[1]==after[1] and before[3]!=after[3],"cost once")
		if step=="enter":
			if not check(int(after[2].land_id)==22701 and world.dungeon_play.state.active.kind=="special","actual gate"):return
		else:
			check(int(after[2].land_id)==4 and world.dungeon_play.state.active.is_empty(),"village")
		await _field_works(step)
