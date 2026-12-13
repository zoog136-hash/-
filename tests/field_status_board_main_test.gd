extends "res://tests/original_ui_minimap_memory_main_test.gd"
## Run against installed UI52/523 in a disposable, empty profile.
func run() -> void:
	root.size=Vector2i(2048,919)
	await examine()
	if is_instance_valid(world):world.queue_free()
	await frames()
	print("FIELD_STATUS_BOARD_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func board_from_menu() -> bool:
	if not ck(is_instance_valid(area(source._menu_scene, TOP.ALL)),"original menu"): return false
	await tap_physical(area(source._menu_scene, TOP.ALL))
	var tile: Control = h.workspace.find_child("MenuTile_status_board",true,false)
	if not ck(is_instance_valid(tile) and tile.is_visible_in_tree(),"status board tile"): return false
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames()
	await tap_physical(tile)
	return ck(h.active_section == "status_board" and source.status_board_is_open(),"original board")

func examine() -> void:
	if not ck(not FileAccess.file_exists("user://twilight_v20_save.json") and not OS.get_environment("XDG_DATA_HOME").is_empty(),"fresh isolated profile"): return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	world.save_timer = -100000
	if not ck(QA.enter_game(world),"normal Main entry"): return
	for i in 200:
		if world.hud.original_main_ui_controller != null and world.loading_readiness().get("ready",false): break
		await process_frame
	await frames(14)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	h = world.hud
	source = h.original_main_ui_controller
	if not ck(is_instance_valid(source),"original HUD mounted"): return
	for target in [4,5]:
		if not await board_from_menu(): return
		var board = source._status_board
		var row: Dictionary=world.routines.todo_board("daily" if target==4 else "weekly")[0]
		var original: Dictionary=board.SourceRows.row("ToDoList",row.entry.id)
		var anchors: Dictionary=world.routines.contract().complete_by_type
		ck(board.mission_type(row.entry,row.status,anchors,original)==target,"positive mapping")
		ck(board.mission_type(row.entry,row.status,{},original)==0,"missing goal anchor")
		ck(board.mission_type(row.entry,{"known":true,"done":true},anchors,original)==0,"completed goal")
		ck(board.mission_type(row.entry,row.status,anchors,original.merged({"IsShortcut":false},true))==0,"disabled shortcut")
		ck(board.mission_type(row.entry,row.status,anchors,original.merged({"ShortcutValue":123},true))==0,"other destination")
		var buttons: Array[Node] = []
		original_buttons(board._scene, board.ROW_CONTENTS,2916,buttons)
		if not ck(buttons.size()==2, "only the two pending mission shortcuts, got %d" % buttons.size()): return
		buttons.sort_custom(func(a,b): return a.get_global_transform_with_canvas().origin.x < b.get_global_transform_with_canvas().origin.x)
		var button: Control = buttons[target-4]._input_area
		var save_hash := FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""
		var before: Dictionary = world.routines.state.duplicate(true)
		var gold: int = world.gold
		var inventory: Dictionary = world.inventory.duplicate(true)
		await drag_out(button.get_global_transform_with_canvas()*(button.size*.5))
		ck(board.is_open() and not source.quest_window_is_open(),"drag on shortcut never navigates")
		await tap_physical(button)
		if not ck(h.active_section=="quests" and source.quest_window_is_open() and not board.is_open(),"mission replaces board"): return
		var quest = source._quest_window
		var page = quest._routine_page
		var anchor: int = world.routines.contract().complete_by_type[target]
		ck(quest._category=="mission" and page.last_result.type==target and page.last_result.complete_id==anchor and page.last_result.rows>0,"correct populated mission tab")
		var label := "%s(%d/%d)" % ["일간 미션 달성" if target==4 else "주간 미션 달성",0,7 if target==4 else 10]
		ck(has_label(quest._scene,label),"original mission label "+label)
		await tap_physical(area(quest._scene,quest.CLOSE))
		ck(not source.quest_window_is_open(),"original close")
		ck(gold==world.gold and inventory==world.inventory and before==world.routines.state,"no progress, claim or payment")
		ck(save_hash==(FileAccess.get_sha256(world.save_path()) if FileAccess.file_exists(world.save_path()) else ""),"no save change")

func has_label(item: Node, value: String) -> bool:
	if item is CanvasItem and not item.is_visible_in_tree(): return false
	if item.has_meta("source_text") and item.get_meta("source_text").original_options.get("text","")==value: return true
	for child in item.get_children():
		if has_label(child,value):return true
	return false
