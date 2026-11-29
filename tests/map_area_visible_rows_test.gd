extends SceneTree
## The 지도 area list mounts only the rows near its view (a whole world's area
## list used to build ~11,000 nodes at once) and remounts them as it scrolls.
## Synthetic state, no private pack.
const TAB = preload("res://scripts/ui/original_ui/source_main_map_area_tab.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("MAP_AREA_VISIBLE_ROWS_FAIL: ", label)

func _initialize() -> void:
	var tab = TAB.new()
	var areas: Array = []
	for index: int in 300: areas.append({"area_id": index + 1})
	tab._areas = areas
	tab._row_height = 40.0
	tab._list_size = Vector2(300, 400)
	tab._scroll = 0.0
	var top: Vector2i = tab.visible_row_range()
	check(top == Vector2i(0, 10 + TAB.ROW_MARGIN), "at the top only the first screen and a margin are mounted")
	tab._scroll = -4000.0
	var middle: Vector2i = tab.visible_row_range()
	check(middle == Vector2i(100 - TAB.ROW_MARGIN, 110 + TAB.ROW_MARGIN), "a scrolled list mounts the rows under its view")
	tab._scroll = -(40.0 * 300 - 400.0)
	check(tab.visible_row_range().y == 299, "the last row is reachable at the scroll end")
	tab._areas = []
	check(tab.visible_row_range() == Vector2i(0, -1), "an empty filter mounts nothing")
	check(middle.y - middle.x + 1 < 30, "a screen holds a few dozen rows, not the whole world")
	var source: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_map_area_tab.gd")
	var input_at: int = source.find("func _list_input(")
	check(input_at >= 0 and source.find("_ensure_rows()", input_at) > input_at, "scrolling remounts the visible rows")
	check(source.contains("_tree.add_row(_content,ROW,built.scene,index,_list_size)"), "each row keeps its original placement by index")
	print("MAP_AREA_VISIBLE_ROWS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
