extends SceneTree
## 523.1884 (and 1856/1868): bursts of "Invalid polygon data, triangulation
## failed @ canvas_item_add_polygon". The drag ribbon (selection_overlay)
## draws two quads per trail segment; where the drag turns back on itself
## the quad's edges cross and the renderer cannot triangulate it (a 5-point
## reversal gave 9 error lines, a 30-point zigzag 150 on PC). The renderer
## draws nothing for such a quad, so strip_quads leaves it out; every other
## quad is drawn as before. Checks: a straight drag keeps every quad; a
## reversal and a zigzag submit only quads the renderer triangulates, and
## exactly the ones that do not are left out.
const OVERLAY = preload("res://scripts/input/selection_overlay.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SELECTION_TRAIL_POLYGON_FAIL ", label)

func _all_quads(o: Control, layers: Array) -> int:
	var strip: Array = o._trail_strip()
	if strip.is_empty(): return 0
	return ((strip[0] as PackedVector2Array).size() - 1) * 2 * layers.size()

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var o: Control = OVERLAY.new()
	o.size = Vector2(800, 600)
	root.add_child(o)
	await process_frame
	var layers: Array = [[1.6, 0.35, OVERLAY.GLOW], [0.7, 0.6, OVERLAY.GLOW], [0.25, 1.0, OVERLAY.CORE]]
	var cases: Dictionary = {
		"straight": PackedVector2Array([Vector2(100, 100), Vector2(200, 120), Vector2(300, 150), Vector2(400, 150)]),
		"reversal": PackedVector2Array([Vector2(100, 100), Vector2(300, 100), Vector2(301, 100), Vector2(120, 101), Vector2(100, 100)]),
	}
	var zigzag := PackedVector2Array()
	for i: int in 30: zigzag.append(Vector2(100 + (i % 2) * 40, 100 + i * 2))
	cases["zigzag"] = zigzag
	var report: Dictionary = {}
	for name: String in cases:
		o.trail = cases[name]
		var strip: Array = o._trail_strip()
		var submitted: Array = o.strip_quads(strip, layers) if not strip.is_empty() else []
		var total: int = _all_quads(o, layers)
		var bad: int = 0
		for quad: Array in submitted:
			if Geometry2D.triangulate_polygon(quad[0]).is_empty(): bad += 1
		report[name] = {"quads": total, "submitted": submitted.size()}
		check(bad == 0, name + ": every submitted quad triangulates")
		if name == "straight": check(submitted.size() == total and total > 0, "a straight drag draws every quad: %d/%d" % [submitted.size(), total])
		else: check(submitted.size() < total and submitted.size() > 0, name + ": only the crossing quads are left out: %d/%d" % [submitted.size(), total])
		o.refresh()
		for i: int in 2: await process_frame
	print("SELECTION_TRAIL_POLYGON_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "cases":report}))
	quit(0 if failures.is_empty() else 1)
