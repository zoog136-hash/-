extends "res://tests/original_ui_minimap_memory_main_test.gd"
## Run against installed UI52/523 in a disposable, empty profile.
func run() -> void:
	if preload("res://tests/pack_presence.gd").absent(self,"FIELD_STATUS_BOARD_RESULT","the original 현황판 on actual Main"): return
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
		var arrows: Array = [[],[]]
		for item: Node in buttons: arrows[0 if item._input_area.get_global_transform_with_canvas().origin.x < root.size.x*.5 else 1].append(item)
		for column: int in 2:
			var expected: int = world.routines.todo_board(["daily","weekly"][column]).filter(func(r: Dictionary) -> bool: return board._mission_destination(r)!=0 or not board._route(r).is_empty()).size()
			ck(arrows[column].size()==expected and expected>1, "one arrow per row that leads somewhere, got %d of %d" % [arrows[column].size(),expected])
			arrows[column].sort_custom(func(a,b): return a._input_area.get_global_transform_with_canvas().origin.y < b._input_area.get_global_transform_with_canvas().origin.y)
		# The mission row is the first of its board.
		var button: Control = arrows[target-4][0]._input_area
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

	await contents()

## The rows' original pictures and badges, the attendance line, an arrow to a
## craft recipe, and presses that keep the mounted window.
func contents() -> void:
	world.level = 60
	h.open_status_board()
	await frames()
	var board = source._status_board
	ck(count_assets(board._scene)>=2*(world.routines.todo_board("daily").size()+world.routines.todo_board("weekly").size()),"every row has its category icon and board")
	ck(has_label(board._scene,"계정") and has_label(board._scene,"서버"),"account and server badges")
	var today: Dictionary = {}
	for row: Dictionary in world.routines.todo_board("daily"):
		if row.entry.link.get("kind","")=="attendance": today = row
	ck(today.get("status",{}).get("known",false) and today.status.done==world.unconfirmed523.attended_today(),"출석 체크 follows the attendance")
	var recipe: Dictionary = {}
	for row: Dictionary in world.routines.todo_board("weekly"):
		if recipe.is_empty() and not board._route(row).is_empty() and board._route(row)[0]=="craft": recipe = row
	if ck(not recipe.is_empty(),"a craft row with a known recipe"):
		var result: Dictionary = board._move_to_content("weekly",int(recipe.entry.id),board._route(recipe))
		await frames()
		ck(result.get("ok",false) and source.production_window_is_open() and not board.is_open(),"its arrow opens the recipe")
		h._close_workspace()
		await frames()
	h.open_status_board()
	board._set_mode("custom")
	var frame: Node = board._scene
	board._open_setting("daily")
	var first: int = board._category
	var types: Dictionary = board._type_rows.duplicate()
	board._select_category(board._type_rows.keys().back())
	ck(board._category!=first and board._scene==frame and board._type_rows==types,"a category press keeps the window and refills its list")
	var id: int = board._catalog_rows.keys()[0]
	var row_scene: Node = board._catalog_rows[id].scene
	board._toggle(id)
	ck(board.last_result.filled.registered==1 and board._catalog_rows[id].scene==row_scene and has_label(board._scene,"등록된 일일 콘텐츠 (1/30)"),"registering changes the mark, the list and its title only")
	ck(has_label(board._scene,"콘텐츠 리스트") and has_label(board._scene,"이벤트 콘텐츠 자동 등록") and has_label(board._scene,"원하는 콘텐츠를 추가해주세요."),"the current client's words")
	await create_timer(1.5).timeout
	ck(mark_alpha(board,id)>100,"the registered row's original mark is drawn: %d" % mark_alpha(board,id))
	board._select_category(first)
	board._select_category(board._type_rows.keys().back())
	ck(mark_alpha(board,id)>100,"and still when its category is listed again")
	board._toggle(id)
	ck(board.last_result.filled.registered==0 and mark_alpha(board,id)==0,"a second press takes it out")
	board._back()
	board._set_mode("recommend")
	h._close_workspace()

func mark_alpha(board: Object, id: int) -> int:
	var row: Dictionary = board._catalog_rows[id]
	var at: Dictionary = board.RoutineTree.locate(row.scene,row.out,"Nd_Select/Img_Select")
	var node: Node2D = at.player.source_nodes[at.offset]
	return int(node.get_meta("source_rgba")[3]) if node.visible else 0

func count_assets(item: Node) -> int:
	if item is CanvasItem and not item.is_visible_in_tree(): return 0
	var total: int = 1 if item.has_meta("source523_original_asset") and item.has_meta("original_ui_source") else 0
	for child in item.get_children(): total += count_assets(child)
	return total

func has_label(item: Node, value: String) -> bool:
	if item is CanvasItem and not item.is_visible_in_tree(): return false
	if item.has_meta("source_text") and item.get_meta("source_text").original_options.get("text","")==value: return true
	for child in item.get_children():
		if has_label(child,value):return true
	return false
