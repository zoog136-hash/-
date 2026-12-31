extends SceneTree

# The full menu is built once and re-mounted. Reopening must reuse the same
# tiles, start on the full category at the top, and keep tiles working.
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		printerr("MENU_PAGE_REUSE_FAIL: " + message)

func _frames(count: int = 3) -> void:
	for frame: int in range(count): await process_frame

func _tiles(hud: Node) -> Array[Node]:
	# Tiles only, in every menu grid (MenuGrid and, with the original tray,
	# the MenuExtraGrid groups); the original block's empty cells
	# (OriginalMenuSpace_*) are placeholders, never tiles.
	if hud.workspace.find_child("MenuGrid",true,false) == null: return []
	var tiles: Array[Node] = []
	tiles.assign(hud.menu_page.find_children("MenuTile_*","",true,false))
	return tiles

func _run() -> void:
	root.size = Vector2i(1280,720)
	var world: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(4)
	check(QA.enter_game(world),"real class picker enters game")
	world.set_process(false)
	world.set_physics_process(false)
	world.source_save_blocked = true
	world.save_timer = -10000
	var hud: Node = world.hud
	var started: int = Time.get_ticks_usec()
	hud.toggle_menu()
	var first_open_usec: int = Time.get_ticks_usec() - started
	await _frames()
	var first_tiles: Array[Node] = _tiles(hud)
	# Every live section is one tile (the menu has grown past the 20 tiles this
	# test once pinned): the grid holds each tile once and the category filter
	# tracks exactly those tiles.
	var total: int = first_tiles.size()
	var names: Dictionary = {}
	for node: Node in first_tiles: names[str(node.name)] = true
	check(total >= 20 and names.size() == total,"menu shows each tile once (%d tiles, %d names)" % [total, names.size()])
	check(hud.menu_tiles.size() == total and hud.menu_tiles.all(func(tile: Control) -> bool: return first_tiles.has(tile)),"category filter tracks each tile once (%d)" % hud.menu_tiles.size())
	var filter: Control = hud.workspace.find_child("MenuCategoryFilter",true,false) as Control
	check(filter != null,"category filter is mounted")
	if filter == null:
		_finish(world)
		return
	(hud.menu_category_buttons[3] as Button).pressed.emit()
	var shown: int = first_tiles.filter(func(tile: Node) -> bool: return (tile as Control).visible).size()
	check(shown > 0 and shown < total,"category filter narrows tiles (shown %d of %d)" % [shown, total])
	hud.menu_scroll_view.scroll_vertical = 40
	var side: Control = hud.lineage_side_ui.character_panel
	check(side.get_parent() == hud.lineage_side_ui and not side.is_visible_in_tree(),"a character panel no window has mounted stays hidden in its side UI")
	var page_moves: Array[int] = [0]
	hud.menu_page.tree_exiting.connect(func() -> void: page_moves[0] += 1)
	var controller: Variant = hud.original_main_ui_controller
	check(not is_instance_valid(controller) or controller._domination_window == null,"the menu draws the 지배석 tile without its window")
	hud.toggle_menu()
	await _frames()
	check(str(hud.active_section) != "menu","second toggle closes the menu")
	check(is_instance_valid(hud.menu_page),"closing parks the cached page instead of freeing it")
	started = Time.get_ticks_usec()
	hud.toggle_menu()
	var reopen_usec: int = Time.get_ticks_usec() - started
	await _frames()
	var reopened: Array[Node] = _tiles(hud)
	check(reopened.size() == total and reopened[0] == first_tiles[0],"reopen reuses the same tile nodes")
	check(page_moves[0] == 0 and hud.menu_page.is_visible_in_tree(),"reopening leaves the page in the window: moved %d times" % page_moves[0])
	check(hud.menu_category_index == 0 and hud.menu_category_buttons[0].button_pressed,"reopen resets the filter to the full list")
	check(reopened.all(func(tile: Node) -> bool: return (tile as Control).visible),"reopen shows every tile")
	check(hud.menu_scroll_view.scroll_vertical == 0,"reopen starts at the top")
	var tile: Button = hud.workspace.find_child("MenuTile_settings",true,false) as Button
	check(tile != null,"settings tile is reachable after reopen")
	if tile != null:
		tile.pressed.emit()
		await _frames()
		check(page_moves[0] == 1 and not hud.menu_page.is_visible_in_tree(),"another window parks the page")
		check(str(hud.active_section) == "settings","reused tile still navigates")
		hud.toggle_menu()
		await _frames()
		check(_tiles(hud).size() == total and str(hud.active_section) == "menu","menu reopens from another window")
	print("MENU_PAGE_REUSE_TIMING first_open_usec=%d reopen_usec=%d" % [first_open_usec,reopen_usec])
	_finish(world)

func _finish(world: Node) -> void:
	world.queue_free()
	await process_frame
	print("MENU_PAGE_REUSE_OK checks=%d" % checks if failures.is_empty() else "MENU_PAGE_REUSE_FAILED %d/%d" % [failures.size(),checks])
	print("MENU_PAGE_REUSE_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
