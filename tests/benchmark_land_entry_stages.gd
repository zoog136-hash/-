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
## --route=oman: 오만의 탑 1층..정상 (bosses), each landing in its largest Territory.
const OMAN_ROUTE := [["oman1", 22792], ["oman2", 22802], ["oman3", 22812], ["oman4", 22822], ["oman5", 22832], ["oman6", 22842], ["oman7", 22852], ["oman8", 22862], ["oman9", 22872], ["oman10", 22882], ["oman_top", 22901]]
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const STAGES := ["land.", "pop.", "spawn.", "town_npc", "map.", "boss.", "drop."]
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

func arg(name: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--" + name + "="): return value.split("=", true, 1)[1]
	return fallback

func population_stats() -> Dictionary:
	var population: Variant = world.get("field_population")
	if population == null: return {}
	var bosses: int = 0
	var field: Variant = population.get("field")
	if field != null:
		for region: Variant in field.data.get("monster_spawn", []):
			if region is Dictionary and str(region.get("mode", "normal")) == "boss": bosses += 1
	return {"boss_regions": bosses, "last_boss_prewarm": population.get("last_boss_prewarm"), "queue": (population.get("_boss_prewarm_queue") as Array).size() if population.get("_boss_prewarm_queue") is Array else -1}

func run() -> void:
	# --android_loader=1: the phone's loader setting (worker role builds off).
	if arg("android_loader", "0") == "1": preload("res://scripts/resources/sp2_background_loader.gd").enabled = false
	# --phone=1: the loader setting above plus Android's no-screen-copy
	# compositor policy, which is also what the cooked actor pack was made with.
	if arg("phone", "0") == "1":
		preload("res://scripts/resources/sp2_background_loader.gd").enabled = false
		preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
		preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	var loading: bool = arg("loading", "0") == "1"
	root.size = Vector2i(1280, 720)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for frame: int in 30: await process_frame
	if not QA.enter_game(world): print("LAND_ENTRY_FAIL enter"); quit(1); return
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	# The heartbeat probe takes the detail window every few seconds; keep it
	# from emptying the window during a (loading) travel call.
	for child: Node in world.get_children():
		if child.get_script() == preload("res://scripts/boot/frame_hitch_probe.gd"): child.set("_alive_at", 1 << 60)
	var tail_node := LastProcess.new(); tail_node.owner_tree = self; root.add_child(tail_node)
	for frame: int in 120: await process_frame
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel", "LandCondition", "CompetitionDungeonLand"]
	var route: Array = ROUTE
	if arg("route", "") == "oman":
		route = []
		for stop: Array in OMAN_ROUTE:
			var best: Array = []
			var best_area: int = -1
			for territory: Dictionary in DEF.related("Territories", "LandID", int(stop[1])):
				var box: Array = [int(territory.get("StartX", 0)), int(territory.get("StartY", 0)), int(territory.get("EndX", 0)), int(territory.get("EndY", 0))]
				var area: int = (box[2] - box[0]) * (box[3] - box[1])
				if area > best_area and box[2] >= box[0] and box[3] >= box[1]: best = box; best_area = area
			if not best.is_empty(): route.append([stop[0], stop[1], (best[0] + best[2]) / 2, (best[1] + best[3]) / 2, best])
	for pass_index: int in int(arg("passes", "2")):
		for stop: Array in route:
			world.hp = world.max_hp
			details()
			var started: int = Time.get_ticks_usec()
			var bounds: Array = stop[4] if stop.size() > 4 else [int(stop[2]) - 2, int(stop[3]) - 2, int(stop[2]) + 2, int(stop[3]) + 2]
			var result: Dictionary
			if arg("cover", "0") == "1":
				# The shown dungeon/portal loading cover (dungeon_loading.run): the
				# population prepares kinds, boss bodies and drops under it.
				result = await world.run_dungeon_loading(Callable(world, "content523_enter_land_loading").bind(int(stop[1]), bounds, waive, {}))
			elif loading: result = await world.content523_enter_land_loading(int(stop[1]), bounds, waive, {})
			else: result = world.content523_enter_land(int(stop[1]), bounds, waive)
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
				"call_ms": snappedf(call_ms, 0.1), "first_frame_ms": snappedf(first_frame_ms, 0.1), "worst_frame_after_ms": snappedf(worst, 0.1), "boss": population_stats(), "entry": entry, "first_frame_heavy": heavy, "engine": engine, "tail": tail, "first_frame_sections": sections, "after": after}))
	var population: Variant = world.get("field_population")
	if population != null: print("LAND_ENTRY_BOSS ", JSON.stringify({"last_boss_prewarm": population.get("last_boss_prewarm"), "queue": (population.get("_boss_prewarm_queue") as Array).size() if population.get("_boss_prewarm_queue") is Array else -1}))
	print("LAND_ENTRY_COOKED ", JSON.stringify({"available": preload("res://scripts/resources/cooked_actor_store.gd").available(), "counters": preload("res://scripts/resources/cooked_actor_store.gd")._counters}))
	print("LAND_ENTRY_DONE")
	world.queue_free()
	await process_frame
	quit(0)
