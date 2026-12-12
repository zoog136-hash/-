extends "res://tests/quickslot_register523_main_test.gd"
## Optional installed-pack test. Use only with a disposable Godot user directory.
const Search = preload("res://scripts/ui/original_ui/source_main_inventory_search.gd")

func run() -> void:
	if FileAccess.file_exists("user://twilight_v20_save.json") or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	root.size = Vector2i(2048,919)
	var world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	check(QA.enter_game(world), "Main character entry")
	for wait_frame in 240:
		if is_instance_valid(world.hud.original_main_ui_controller) and world.loading_readiness().get("ready",false):break
		await process_frame
	await frames(14)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world._clear_monsters()
	var hud: Node = world.hud
	if check(is_instance_valid(hud.original_main_ui_controller),"original HUD"):
		for category: String in ["변신","마법인형","성물"]:
			hud._navigate(category)
			await frames()
			await exercise(hud,category)
			hud._close_workspace()
			await frames()
	print("CARD_KEYPAD_MAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func press_source(host: Node, method: String) -> bool:
	for node in host.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var button = node.get_meta("source_button")
		if button._activation.get_method()!=method or not button._input_available():continue
		var point := center(button._input_area)
		if not button._hit_viewport(point):continue
		await tap(point)
		return true
	return check(false,"visible original button "+method)

func exercise(hud: Node, category: String) -> void:
	if not await press_source(hud,"_collection_requested"):return
	var view: RefCounted = hud.original_main_ui_controller.feature_window("card_collection")
	if not check(view!=null and view.is_open() and view.category==category,category+" collection"):return
	var before: int = view._filtered_rows.size()
	if not check(before>1,category+" rows available"):return
	var needle: String = str(view._filtered_rows[0].name).left(24)
	for cancel in [true,false]:
		if not await press_source(view._scene,"_search"):return
		if not check(view.has_method("search_is_open") and view.search_is_open(),category+" actual keypad"):return
		var popup: Dictionary = view.search_presentation()
		check(popup.renderer.source_member==Search.ITEM_BOOK_KEYPAD,category+" keypad identity")
		var editor: LineEdit = popup.editor
		await tap(center(editor))
		check(editor.has_focus() and editor.is_visible_in_tree() and editor.text.is_empty(),category+" editor focus without stale draft")
		editor.insert_text_at_caret(needle)
		await frames()
		check(view.query.is_empty() and view._filtered_rows.size()==before,category+" draft does not rebuild rows")
		if cancel:
			await press_source(popup.scene,"_clear_query_editor")
			check(editor.text.is_empty(),category+" clear")
			editor.insert_text_at_caret(needle)
			await press_source(popup.scene,"_close_requested")
			check(not view.search_is_open() and view.is_open() and view.query.is_empty() and view._filtered_rows.size()==before,category+" discard draft")
		else:
			await press_source(popup.scene,"apply_query")
			check(not view.search_is_open() and view.query==needle and view._filtered_rows.size()>0 and view._filtered_rows.size()<before,category+" filtered result")
			await press_source(view._scene,"_reset")
			check(view.query.is_empty() and view._filtered_rows.size()==before,category+" reset")
	var previous: bool = view.showing_status
	await press_source(view._scene,"_toggle_status")
	check(view.showing_status!=previous,category+" status")
	await press_source(view._scene,"_toggle_status")
	check(view.showing_status==previous,category+" effects")
	await press_source(view._scene,"_close_requested")
	check(not view.is_open() and not is_instance_valid(view._search_editor),category+" release editor on close")
