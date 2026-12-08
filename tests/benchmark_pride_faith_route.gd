extends SceneTree
## Stage costs of the 오만과 신념의 탑 route the player takes, in actual Main
## with the original 523 pack (not registered in the core gate; it measures):
##   1. 던전 > 월드 던전 > 오만과 신념의 탑 (CompetitionDungeon 182) under the
##      shown dungeon cover -> village (Land 46952)
##   2. the village's 오만의 탑 1층 포털 (LandTeleport 13023) -> 1층 (Land 22792)
##   3. 귀환 주문서 -> 기란 (Land 4)
## Each leg prints PRIDE_ROUTE_LEG: wall time, the cover's timeline (first
## paint / operation / arrival ready / destination paint), the frames inside
## the leg (count, longest, slowest five), and the inclusive frame hitch
## details ("land.*", "pop.*", "spawn.*", "map.*", "boss.*", "drop.*",
## "town_npc*") and section totals summed over the leg. Needs a display for
## the arrival readiness (xvfb-run, gl_compatibility):
##   xvfb-run -a godot --path <repo> --audio-driver Dummy --rendering-method gl_compatibility \
##     -s res://tests/benchmark_pride_faith_route.gd -- --source523-pack=<root> --phone=1 [--passes=2]
## --phone=1 applies the phone's loader and no-screen-copy compositor settings
## (as benchmark_land_entry_stages.gd). Test-only funds; nothing is kept:
## everything written under user:// is put back.
const QA = preload("res://tests/qa_class_selection.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const LOADER = preload("res://scripts/boot/dungeon_loading.gd")
const TOWER: int = 182
const PORTAL_SPAWN: int = 27323
const STAGES := ["land.", "pop.", "spawn.", "map.", "boss.", "drop.", "town_npc", "cooked", "sp2", "ground"]
var world: Node
var frame_times: Array[int] = []
var last_frame: int = 0
var recording: bool = false
var user_files: Dictionary = {}

class FrameClock extends Node:
	var bench: Object
	func _init() -> void:
		process_priority = -1000000
		process_mode = Node.PROCESS_MODE_ALWAYS
	func _process(_delta: float) -> void: bench.tick()

func _initialize() -> void: _run.call_deferred()

func tick() -> void:
	var now: int = Time.get_ticks_usec()
	if recording and last_frame > 0: frame_times.append(now - last_frame)
	last_frame = now

func arg(name: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--" + name + "="): return value.split("=", true, 1)[1]
	return fallback

func snapshot_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for file: String in dir.get_files(): user_files[path.path_join(file)] = FileAccess.get_file_as_bytes(path.path_join(file))
	for sub: String in dir.get_directories(): snapshot_user(path.path_join(sub))

func restore_user(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	for sub: String in dir.get_directories(): restore_user(path.path_join(sub))
	for file: String in dir.get_files():
		var full: String = path.path_join(file)
		if not user_files.has(full): DirAccess.remove_absolute(full)
	for full: String in user_files:
		if full.get_base_dir() != path: continue
		var current: PackedByteArray = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else PackedByteArray()
		if current != user_files[full]:
			var out := FileAccess.open(full, FileAccess.WRITE)
			if out != null: out.store_buffer(user_files[full]); out.close()

## Accumulated detail/section windows while a leg runs (the probe flushes
## each frame's rows into the window; the window is taken here only).
var leg_details: Dictionary = {}
var leg_sections: Dictionary = {}
var leg_window: Dictionary = {}

func drain() -> void:
	for key: String in HITCH._window_details:
		var row: Array = HITCH._window_details[key]
		var keep: bool = false
		for prefix: String in STAGES:
			if key.begins_with(prefix): keep = true; break
		if not keep and int(row[0]) < 20000: continue
		var sum: Array = leg_details.get(key, [0, 0])
		sum[0] += int(row[0]); sum[1] += int(row[1])
		leg_details[key] = sum
	for key: String in HITCH._window_sections:
		leg_sections[key] = int(leg_sections.get(key, 0)) + int(HITCH._window_sections[key])
	leg_window = HITCH.take_window(1)

func begin_leg() -> void:
	HITCH.take_window(1)
	leg_details = {}
	leg_sections = {}
	frame_times = []
	recording = true

func end_leg(label: String, started: int, result: Dictionary) -> void:
	recording = false
	drain()
	var wall: float = float(Time.get_ticks_usec() - started) / 1000.0
	var sorted: Array[int] = frame_times.duplicate()
	sorted.sort()
	sorted.reverse()
	var details: Array = []
	for key: String in leg_details:
		var row: Array = leg_details[key]
		if int(row[0]) >= 3000: details.append([key, snappedf(float(row[0]) / 1000.0, 0.1), int(row[1])])
	details.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	var sections: Dictionary = {}
	for key: String in leg_sections:
		if int(leg_sections[key]) >= 5000: sections[key] = snappedf(float(leg_sections[key]) / 1000.0, 0.1)
	var total_frames: int = 0
	for value: int in frame_times: total_frames += value
	print("PRIDE_ROUTE_LEG ", JSON.stringify({"leg": label, "ok": result.get("ok"), "reason": str(result.get("reason", "")).left(80),
		"wall_ms": snappedf(wall, 0.1), "loading": result.get("loading", {}), "frames": frame_times.size(),
		"frames_sum_ms": snappedf(float(total_frames) / 1000.0, 0.1),
		"slowest_frames_ms": sorted.slice(0, 6).map(func(v: int) -> float: return snappedf(float(v) / 1000.0, 0.1)),
		"render_ms_per_frame": leg_window.get("render_ms"), "details_ms_calls": details.slice(0, 40), "sections_ms": sections, "at": world.orim_current_land()}))

func _run() -> void:
	if arg("phone", "0") == "1":
		preload("res://scripts/resources/sp2_background_loader.gd").enabled = false
		preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
		preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	snapshot_user("user://")
	root.size = Vector2i(2048, 919)
	var clock := FrameClock.new(); clock.bench = self; root.add_child(clock)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	if not QA.enter_game(world): print("PRIDE_ROUTE_FAIL enter"); await _quit(1); return
	await QA.wait_for_aden_source(self, world)
	if not world.current523_aden_source_active(): print("PRIDE_ROUTE_FAIL no source map"); await _quit(1); return
	for child: Node in world.get_children():
		if child.get_script() == preload("res://scripts/boot/frame_hitch_probe.gd"): child.set("_alive_at", 1 << 60)
	for frame: int in 120: await process_frame
	world.level = 90
	begin_leg()
	var idle_started: int = Time.get_ticks_usec()
	for frame: int in 60: await process_frame
	end_leg("idle_aden_60_frames", idle_started, {"ok": true})
	for pass_index: int in int(arg("passes", "1")):
		world.gold = 5000000
		await _village("village#%d" % pass_index)
		await _first_floor("first_floor#%d" % pass_index)
		await _return("return#%d" % pass_index)
	await _quit(0)

func _quit(code: int) -> void:
	if is_instance_valid(world): world.queue_free()
	await process_frame
	restore_user("user://")
	print("PRIDE_ROUTE_DONE")
	quit(code)

func _settle() -> void:
	var deadline: int = Time.get_ticks_msec() + 20000
	while (LOADER.busy(world) or float(world.portal_cooldown) > 0.0) and Time.get_ticks_msec() < deadline: await process_frame
	for frame: int in 60: await process_frame

func _village(label: String) -> void:
	await _settle()
	var quote: Dictionary = world.competition523_quote(TOWER)
	if not quote.get("ok", false): print("PRIDE_ROUTE_FAIL quote ", quote.get("reason")); return
	begin_leg()
	var started: int = Time.get_ticks_usec()
	var result: Dictionary = await world.run_dungeon_loading(Callable(world, "competition523_enter_loading").bind(TOWER, quote.ticket))
	await process_frame
	end_leg(label, started, result)

func _first_floor(label: String) -> void:
	await _settle()
	var portal: Dictionary = {}
	for npc: Dictionary in world.field_map.data.get("npc_spawn", []):
		if int(npc.get("source523_earth_object_spawn_id", -1)) == PORTAL_SPAWN: portal = npc
	if portal.is_empty(): print("PRIDE_ROUTE_FAIL no portal"); return
	# Stand beside the portal (the walk is not part of the map entry).
	var feet: Vector2 = Vector2(float(portal.position[0]), float(portal.position[1]))
	var route: PackedVector2Array = world.find_world_path(world.player.global_position, feet)
	for waypoint: Vector2 in route:
		if world.player.global_position.distance_to(feet) < 60.0: break
		world.player.global_position = waypoint
	world.player.clear_click_path()
	for frame: int in 30: await process_frame
	begin_leg()
	var started: int = Time.get_ticks_usec()
	var result: Dictionary = await world._run_teleport_preparation(world._use_placed_portal.bind(str(portal.id)))
	await process_frame
	end_leg(label, started, result)

func _return(label: String) -> void:
	await _settle()
	var scroll: String = ""
	for name: Variant in world.inventory.keys():
		if str(name).begins_with("귀환 주문서") and int(world.inventory[name]) > 0: scroll = str(name)
	if scroll.is_empty(): print("PRIDE_ROUTE_FAIL no return scroll"); return
	begin_leg()
	var started: int = Time.get_ticks_usec()
	world._use_quick_item(scroll)
	await process_frame
	var deadline: int = Time.get_ticks_msec() + 60000
	while LOADER.busy(world) and Time.get_ticks_msec() < deadline: await process_frame
	await process_frame
	end_leg(label, started, {"ok": int(world.orim_current_land().get("land_id", -1)) == 4, "reason": str(world.hud.message_label.text)})
