extends SceneTree
## Per-stage cost of 523 Land travel in the actual Main (run with the original
## pack and --fixed-fps 60). Travels a fixed route of Lands and arrival points
## twice (first visits, then revisits) and prints each arrival's wall time and
## the frame hitch details of the travel call ("land.*", "pop.*", "spawn.*").
## Test-only: player HP reserve; nothing is saved.
##   godot --headless --path <repo> --fixed-fps 60 -s res://tests/benchmark_land_entry_stages.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
## [label, land, source x, source y]
const ROUTE := [
	["oman_entry0", 46952, 32787, 32715],
	["crossroads", 4, 33267, 32414],
	["oman2", 22802, 32730, 32803],
	["giran", 4, 33441, 32813],
	["oman_entry", 46952, 32787, 32715],
]
const STAGES := ["land.", "pop.", "spawn.", "town_npc", "map."]
var world: Node
var marks: Dictionary = {}
class LastProcess extends Node:
	var owner_tree: Object
	func _init() -> void: process_priority = 1000000
	func _process(_delta: float) -> void:
		if owner_tree.marks.has("armed") and not owner_tree.marks.has("process_end"): owner_tree.marks["process_end"] = Time.get_ticks_usec()
func mark(label: String) -> void:
	if not marks.has(label): marks[label] = Time.get_ticks_usec()

func _initialize() -> void: call_deferred("run")

## Raw detail rows since the last call: name -> "ms*calls" (stages only).
func details() -> Dictionary:
	var result: Dictionary = {}
	for key: String in HITCH._window_details:
		for prefix: String in STAGES:
			if key.begins_with(prefix):
				var row: Array = HITCH._window_details[key]
				result[key] = "%.1f*%d" % [float(row[0]) / 1000.0, int(row[1])]
				break
	HITCH.take_window(1)
	return result

func run() -> void:
	root.size = Vector2i(1280, 720)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 30: await process_frame
	if not QA.enter_game(world): print("LAND_ENTRY_FAIL enter"); quit(1); return
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	var tail_node := LastProcess.new(); tail_node.owner_tree = self; root.add_child(tail_node)
	for frame: int in 120: await process_frame
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand"]
	for pass_index: int in 2:
		for stop: Array in ROUTE:
			world.hp = world.max_hp
			details()
			var started: int = Time.get_ticks_usec()
			var result: Dictionary = world.content523_enter_land(int(stop[1]), [int(stop[2]) - 2, int(stop[3]) - 2, int(stop[2]) + 2, int(stop[3]) + 2], waive)
			var call_ms: float = float(Time.get_ticks_usec() - started) / 1000.0
			var call_end: int = Time.get_ticks_usec()
			marks = {"armed": true}
			mark.call_deferred("deferred_end")
			# Details flush into the window at the end of the frame.
			var nodes_before: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			var objects_before: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
			var flush_started: int = Time.get_ticks_usec()
			await physics_frame
			var to_physics_ms: float = float(Time.get_ticks_usec() - flush_started) / 1000.0
			var tail: Dictionary = {}
			for key: String in ["process_end", "deferred_end"]:
				if marks.has(key): tail[key] = snappedf(float(int(marks[key]) - call_end) / 1000.0, 0.1)
			tail["physics_start"] = snappedf(float(Time.get_ticks_usec() - call_end) / 1000.0, 0.1)
			await process_frame
			var engine: Dictionary = {"to_physics_ms": snappedf(to_physics_ms, 0.1), "physics_ms": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1),
				"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1),
				"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - nodes_before, "objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)) - objects_before}
			var first_frame_ms: float = float(Time.get_ticks_usec() - flush_started) / 1000.0
			var heavy: Dictionary = {}
			for key: String in HITCH._window_details:
				var row: Array = HITCH._window_details[key]
				if int(row[0]) >= 5000: heavy[key] = "%.1f*%d" % [float(row[0]) / 1000.0, int(row[1])]
			var sections: Dictionary = {}
			for key: String in HITCH._window_sections:
				if int(HITCH._window_sections[key]) >= 5000: sections[key] = snappedf(float(HITCH._window_sections[key]) / 1000.0, 0.1)
			var entry: Dictionary = details()
			var worst: float = 0.0
			var last: int = Time.get_ticks_usec()
			for frame: int in 180:
				world.hp = world.max_hp
				await process_frame
				var now: int = Time.get_ticks_usec()
				worst = maxf(worst, float(now - last) / 1000.0)
				last = now
			var after: Dictionary = details()
			print("LAND_ENTRY ", JSON.stringify({"pass": pass_index, "stop": stop[0], "ok": result.get("ok"), "reason": result.get("reason"),
				"call_ms": snappedf(call_ms, 0.1), "first_frame_ms": snappedf(first_frame_ms, 0.1), "worst_frame_after_ms": snappedf(worst, 0.1), "entry": entry, "first_frame_heavy": heavy, "engine": engine, "tail": tail, "first_frame_sections": sections, "after": after}))
	print("LAND_ENTRY_DONE")
	world.queue_free()
	await process_frame
	quit(0)
