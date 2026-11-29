extends SceneTree
## The 수호 star graph plans every slot and line but mounts only those near
## its view (a star graph mounted ~3,000 nodes at once), and mounts more as it
## is dragged. Source text and window state; no private pack.
const WINDOW = preload("res://scripts/ui/original_ui/source_main_guardian_window.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("GUARDIAN_GRAPH_VISIBLE_FAIL: ", label)

func _initialize() -> void:
	var window = WINDOW.new()
	window._layout = {"column_pitch": 100.0}
	window._graph = Node2D.new()
	check(window._mount_graph_window().get("mounted", -1) == 0, "nothing planned mounts nothing")
	var source: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_guardian_window.gd")
	var fill_at: int = source.find("func _fill_graph(")
	var mount_at: int = source.find("func _mount_graph_window(")
	check(fill_at >= 0 and not source.substr(fill_at, mount_at - fill_at).contains("_scene_of("), "planning the graph builds no slot or line scene")
	check(source.contains("var low: float=-_graph_x-pitch*2.0") and source.contains("var high: float=-_graph_x+_graph_view+pitch*2.0"), "mounting covers the view plus two columns")
	var input_at: int = source.find("func _graph_input(")
	check(input_at >= 0 and source.find("_mount_graph_window()", input_at) > input_at, "dragging the graph mounts what comes into view")
	check(source.contains("line_layer.name=\"Lines\"") and source.find("line_layer") < source.find("slot_layer"), "lines stay under slots in their own layer")
	check(source.contains("\"slots\":plan_slots.size()") and source.contains("\"lines\":plan_lines.size()"), "the result still counts the whole graph")
	window._graph.free()
	print("GUARDIAN_GRAPH_VISIBLE_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
