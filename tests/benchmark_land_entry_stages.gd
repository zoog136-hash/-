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
	["crossroads", 4, 33267, 32414],
	["oman2", 22802, 32730, 32803],
	["giran", 4, 33441, 32813],
	["oman_entry", 46952, 32787, 32715],
]
const STAGES := ["land.", "pop.", "spawn.", "town_npc", "map."]
var world: Node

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
	for frame: int in 120: await process_frame
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand"]
	for pass_index: int in 2:
		for stop: Array in ROUTE:
			world.hp = world.max_hp
			details()
			var started: int = Time.get_ticks_usec()
			var result: Dictionary = world.content523_enter_land(int(stop[1]), [int(stop[2]) - 2, int(stop[3]) - 2, int(stop[2]) + 2, int(stop[3]) + 2], waive)
			var call_ms: float = float(Time.get_ticks_usec() - started) / 1000.0
			# Details flush into the window at the end of the frame.
			var flush_started: int = Time.get_ticks_usec()
			await process_frame
			var first_frame_ms: float = float(Time.get_ticks_usec() - flush_started) / 1000.0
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
				"call_ms": snappedf(call_ms, 0.1), "first_frame_ms": snappedf(first_frame_ms, 0.1), "worst_frame_after_ms": snappedf(worst, 0.1), "entry": entry, "after": after}))
	print("LAND_ENTRY_DONE")
	world.queue_free()
	await process_frame
	quit(0)
