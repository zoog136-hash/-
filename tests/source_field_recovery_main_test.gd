extends "res://tests/clan_original_touch_main_test.gd"
## Fresh profile only. Enter through the tray and native TextField buttons.
func run() -> void:
	if FileAccess.file_exists("user://twilight_v20_save.json") or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	root.size=Vector2i(2408,1080)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	hud=world.hud
	if check(QA.enter_game(world),"enter"):
		await frames()
		world.field_population.set_process(false)
		world.player.set_physics_process(false)
		world.player.auto_enabled=false
		world._clear_monsters()
		await QA.wait_for_aden_source(self,world)
		await frames(8)
		controller=hud.original_main_ui_controller
		if check(is_instance_valid(controller),"installed original UI"):
			await exercise()
	print("FIELD_INPUT_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	world.queue_free()
	await frames()
	quit(0 if failures.is_empty() else 1)

func type_keys(value: String) -> void:
	for letter in value:
		var event:=InputEventKey.new()
		event.pressed=true
		event.unicode=letter.unicode_at(0)
		root.push_input(event,true)
		await process_frame
	await frames(3)

func exercise() -> void:
	var coins=world.gold
	var pack=world.inventory.duplicate(true)
	for id in ["clan523","exchange","변신","마법인형","성물"]:
		if not await menu(id):continue
		if id!="clan523" and not await press("_open_keypad"):continue
		var field_name="Clan523OriginalName" if id=="clan523" else "TradeWindowSearch" if id=="exchange" else "ChangeWindowCardSearch"
		var editor=hud.find_child(field_name,true,false)
		if not await tap(editor,id):continue
		var field=editor.get_parent()
		if not check(field.has_method("input_control") and field.input_control()==editor,id+" original TextField"):continue
		var limit=editor.max_length
		var font=editor.get_theme_font("font")
		if not check(not font.has_char(0x1f680),id+" unsupported by original font"):continue
		await type_keys("검")
		check(editor.text=="검",id+" initial Hangul")
		await type_keys(String.chr(0x1f680))
		print("FIELD_STATE ",id," visible=",editor.is_visible_in_tree()," attached=",field.input_control()==editor," length=",editor.text.length())
		if not check(field.input_control()==editor and editor.is_visible_in_tree() and editor.has_focus(),id+" original input retained"):continue
		check(editor.text.is_empty() and editor.max_length==limit,id+" reject unsupported edit")
		await type_keys("검증")
		check(editor.text=="검증",id+" next Hangul")
		if id=="clan523":
			if not await press("_close_requested"):continue
			if await menu(id):
				var again=hud.find_child(field_name,true,false)
				check(is_instance_valid(again) and again.is_visible_in_tree() and again.text.is_empty(),"cancel and reopen clan")
		else:
			if not await press("_apply_query"):continue
			if not await press("_open_keypad"):continue
			var again=hud.find_child(field_name,true,false)
			check(is_instance_valid(again) and again.is_visible_in_tree() and again.text=="검증",id+" applied query on reopen")
			await press("_clear_query")
			check(again.text.is_empty(),id+" clear")
	hud._close_workspace()
	await frames()
	check(world.gold==coins and world.inventory==pack,"no payment or consumption")
