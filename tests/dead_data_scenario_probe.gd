extends SceneTree
## Measurement scenario for the unused-data audit (not a pass/fail gate):
## actual Main with the installed original 523 pack -> world ready ->
## AUTO hunt for N seconds -> open the major windows -> save.
## Prints DEAD_DATA_PROBE {json}: boot ms, VmHWM/VmRSS (kB) at each stage,
## hunt frame-time stats and per-window open ms.
## Run: godot --headless --path . --script res://tests/dead_data_scenario_probe.gd -- --source523-pack=<root> [--hunt-seconds=30]
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
var report: Dictionary = {"stages": {}}
var world: Node

func _initialize() -> void: _run.call_deferred()

func _mem() -> Dictionary:
	var out: Dictionary = {}
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null: return out
	while not f.eof_reached():
		var line: String = f.get_line()
		for key: String in ["VmHWM", "VmRSS"]:
			if line.begins_with(key + ":"): out[key] = int(line.split(":")[1].strip_edges().split(" ")[0])
	return out

func _stage(name: String, extra: Dictionary = {}) -> void:
	var row: Dictionary = _mem()
	row["t_ms"] = Time.get_ticks_msec()
	row.merge(extra)
	report.stages[name] = row
	print("DEAD_DATA_STAGE ", name, " ", JSON.stringify(row))

func _arg(prefix: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return fallback

func _stats(values: Array) -> Dictionary:
	if values.is_empty(): return {}
	var s: Array = values.duplicate(); s.sort()
	var total: float = 0.0
	for v: float in s: total += v
	return {"mean_ms": snappedf(total / s.size(), 0.01), "p50_ms": snappedf(s[s.size() / 2], 0.01), "p95_ms": snappedf(s[int(s.size() * 0.95)], 0.01),
		"p99_ms": snappedf(s[int(s.size() * 0.99)], 0.01), "max_ms": snappedf(s[-1], 0.01), "frames": s.size()}

func _frames(n: int) -> void:
	for _i: int in n: await process_frame

func _run() -> void:
	if SOURCE.not_installed():
		print("DEAD_DATA_PROBE SKIPPED: run with --source523-pack=<root>")
		quit(2); return
	# Phone settings: --android_loader=1 (SP2 background worker builds off, as on
	# the phone) and --screen_copy=0 (no screen-copy compositor, as on Android).
	if _arg("--android_loader=", "0") == "1": preload("res://scripts/resources/sp2_background_loader.gd").enabled = false
	if _arg("--screen_copy=", "1") == "0":
		preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
		preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	report["phone_flags"] = {"android_loader": _arg("--android_loader=", "0"), "screen_copy": _arg("--screen_copy=", "1"), "cooked": _arg("--twilight-cooked-actors=", "")}
	_stage("start")
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	for _f: int in 6000:
		await process_frame
		if bool(world.get("_boot_loading_finished")): break
	_stage("boot_finished")
	report["entered"] = QA.enter_game(world)
	await QA.wait_for_aden_source(self, world)
	_stage("world_ready", {"aden_active": world.current523_aden_source_active()})
	await _frames(60)
	# AUTO hunt in the real frame loop.
	world.player.set_auto_enabled(true)
	var seconds: float = _arg("--hunt-seconds=", "30").to_float()
	var frame_ms: Array = []
	var start: int = Time.get_ticks_msec()
	var last: int = Time.get_ticks_usec()
	while Time.get_ticks_msec() - start < int(seconds * 1000.0):
		world.hp = world.max_hp
		await process_frame
		var now: int = Time.get_ticks_usec()
		frame_ms.append(float(now - last) / 1000.0)
		last = now
	world.player.set_auto_enabled(false)
	report["hunt"] = _stats(frame_ms)
	_stage("hunt_done")
	# Major windows, each opened then closed (escape) through the HUD.
	var hud: Node = world.get_node_or_null("HUD")
	var windows: Dictionary = {}
	for method: String in ["toggle_inventory", "open_character", "open_quests", "open_shop", "open_warehouse", "open_settings_info", "toggle_menu", "open_schedule", "toggle_inventory"]:
		if hud == null or not hud.has_method(method): continue
		var t0: int = Time.get_ticks_usec()
		hud.call(method)
		await process_frame
		windows[method + "#" + str(windows.size())] = snappedf(float(Time.get_ticks_usec() - t0) / 1000.0, 0.1)
		await _frames(10)
		if hud.has_method("close_workspace"): hud.call("close_workspace")
		await _frames(5)
	report["windows_ms"] = windows
	_stage("windows_done")
	var t1: int = Time.get_ticks_usec()
	world._save_game(true)
	report["save_ms"] = snappedf(float(Time.get_ticks_usec() - t1) / 1000.0, 0.1)
	_stage("saved")
	print("DEAD_DATA_PROBE ", JSON.stringify(report))
	quit(0)
