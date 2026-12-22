extends SceneTree
## Synthetic callback-delivery boundaries, never a device/GPU timing benchmark.
## Run headless; actual signal connections are inspected without awaiting draws.
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const PROBE = preload("res://scripts/boot/frame_hitch_probe.gd")
const DIR := "user://frame_hitch_draw_phases_test"
const ORIGIN: int = 1000000
var checks: int = 0
var failures: Array[String] = []

class FakeHost extends Node:
	var active_map_id: String = "paused_menu_fixture"
	var processes: int = 0
	var saw_probe_before: bool = false
	var saw_tail_before: bool = false
	func _process(_delta: float) -> void:
		processes += 1
		saw_probe_before = HITCH._last_frame > 0
		saw_tail_before = HITCH._process_tail_count > 0

class PressedWindows extends Node:
	var opened: String = "enchant"
	func open_window_name() -> String: return opened

class PressedHud extends Node:
	var original_main_ui_controller: Node

class PressedHost extends Node:
	var hud := PressedHud.new()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FRAME_HITCH_DRAW_PHASES_FAIL: " + label)

func _initialize() -> void:
	_run.call_deferred()

func _clean() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for name: String in [HITCH.FILE_NAME, HITCH.PREV_NAME, HITCH.FILE_NAME + ".part"]:
		DirAccess.remove_absolute(DIR.path_join(name))

func _reset(delivery: int = 1) -> void:
	HITCH.reset_for_test(DIR)
	if delivery >= 0: HITCH.configure_draw_delivery(delivery == 1)

func _latest() -> Dictionary:
	var result: Dictionary = {}
	for entry: Dictionary in HITCH.summary().worst:
		if int(entry.frame) > int(result.get("frame", -1)): result = entry
	check(not result.is_empty(), "fixture produced a recorded hitch")
	return result

func _callbacks(entry: Dictionary) -> Dictionary:
	return entry.get("diagnostics", {}).get("draw_callbacks", {})

func _pair(pre: int, post: int) -> void:
	HITCH.draw_at_for_test(true, pre)
	HITCH.draw_at_for_test(false, post)

func _check_wall(sample: Dictionary, expected: Dictionary, label: String) -> void:
	check(sample.get("status") == "ordered_synchronous_pair", label + " has an ordered synchronous pair")
	check(sample.get("delivery") == "main_thread", label + " identifies synchronous delivery")
	var wall: Dictionary = sample.get("wall_usec", {})
	check(wall.size() == 3, label + " has exactly three wall intervals")
	var total: int = 0
	for key: String in expected:
		var value: int = int(wall.get(key, -1))
		check(value == int(expected[key]), label + " exact " + key)
		total += value
	check(total == int(sample.get("next_probe_usec", 0)) - int(sample.get("probe_usec", 0)), label + " intervals partition the raw probe span")

func _ordered_boundaries() -> void:
	_reset()
	HITCH.frame_at_for_test(ORIGIN, "start")
	_pair(ORIGIN + 20000, ORIGIN + 150000)
	HITCH.frame_at_for_test(ORIGIN + 200000, "draw_interval")
	var entry: Dictionary = _latest()
	check(int(entry.get("ms", 0)) == 200 and HITCH.summary().frames == 1, "one exact 200 ms probe span is retained")
	_check_wall(_callbacks(entry), {"probe_to_pre":20000, "pre_to_post":130000, "post_to_probe":50000}, "draw interval")
	_pair(ORIGIN + 210000, ORIGIN + 220000)
	HITCH.frame_at_for_test(ORIGIN + 400000, "after_draw_interval")
	_check_wall(_callbacks(_latest()), {"probe_to_pre":10000, "pre_to_post":10000, "post_to_probe":180000}, "after-draw interval")
	# Equal boundaries are valid zero-duration intervals, not missing callbacks.
	_pair(ORIGIN + 400000, ORIGIN + 600000)
	HITCH.frame_at_for_test(ORIGIN + 600000, "equal_boundaries")
	_check_wall(_callbacks(_latest()), {"probe_to_pre":0, "pre_to_post":200000, "post_to_probe":0}, "equal boundaries")

func _post_draw_dispatch() -> void:
	_reset()
	HITCH.frame_at_for_test(ORIGIN)
	HITCH.scene_dispatch_at_for_test(true, ORIGIN + 1000)
	_pair(ORIGIN + 3000, ORIGIN + 6000)
	HITCH.scene_dispatch_at_for_test(true, ORIGIN + 196000)
	HITCH.scene_dispatch_at_for_test(true, ORIGIN + 197000)
	HITCH.scene_dispatch_at_for_test(false, ORIGIN + 199800)
	HITCH._details["save.write"] = [42000, 2, 29000]
	HITCH._detail_peak_start["save.write"] = ORIGIN + 78000
	HITCH.frame_at_for_test(ORIGIN + 200000)
	var row: Dictionary = _latest().diagnostics
	var dispatch: Dictionary = row.next_scene_dispatch
	check(dispatch.signal == "physics" and dispatch.post_to_dispatch_usec == 190000
		and dispatch.dispatch_to_probe_usec == 4000 and dispatch.process_to_probe_usec == 200,
		"first next SceneTree signal separates the long wait from subsequent physics and process delivery")
	check(dispatch.post_to_dispatch_usec + dispatch.dispatch_to_probe_usec == row.draw_callbacks.wall_usec.post_to_probe,
		"next dispatch partitions the same existing post draw span")
	check(row.detail_spans == [["save.write", 78000, 107000]], "absolute longest detail is located in the recorded probe interval")
	check(HITCH._detail_peak_start.is_empty(), "detail location resets between probe spans")
	var started: int = HITCH.now() - 20000
	HITCH.detail("save.write", started)
	check(HITCH._details["save.write"].size() == 3 and HITCH._detail_peak_start["save.write"] == started,
		"production timing preserves the bounded total/calls/max tuple with a separate peak location")
	HITCH.detail("save.write", HITCH.now())
	check(HITCH._detail_peak_start["save.write"] == started, "shorter calls keep the recorded peak location")
	_pair(ORIGIN + 201000, ORIGIN + 202000)
	HITCH.frame_at_for_test(ORIGIN + 400000)
	check(_latest().diagnostics.next_scene_dispatch.status == "missing", "a later interval cannot reuse an earlier dispatch")
	_pair(ORIGIN + 401000, ORIGIN + 402000)
	HITCH.scene_dispatch_at_for_test(false, ORIGIN + 410000)
	HITCH.draw_at_for_test(false, ORIGIN + 420000)
	HITCH.frame_at_for_test(ORIGIN + 600000)
	check(_latest().diagnostics.next_scene_dispatch.status == "unpaired_draw", "ambiguous post-draw marker suppresses dispatch split")

func _invalid_boundaries() -> void:
	var cases: Array = [
		{"label":"no callbacks", "events":[], "status":"no_draw_callbacks"},
		{"label":"pre only", "events":[[true, 20000]], "status":"incomplete_callbacks"},
		{"label":"post only", "events":[[false, 150000]], "status":"incomplete_callbacks"},
		{"label":"post before pre", "events":[[false, 20000], [true, 150000]], "status":"out_of_order"},
		{"label":"duplicate pre", "events":[[true, 20000], [true, 30000], [false, 150000]], "status":"multiple_callbacks"},
		{"label":"duplicate post", "events":[[true, 20000], [false, 150000], [false, 160000]], "status":"multiple_callbacks"},
		{"label":"pre older than probe", "events":[[true, -1], [false, 150000]], "status":"out_of_order"},
		{"label":"negative pre timestamp", "events":[[true, -ORIGIN - 1], [false, 150000]], "status":"out_of_order"},
		{"label":"post beyond next probe", "events":[[true, 20000], [false, 200001]], "status":"out_of_order"},
	]
	for row: Dictionary in cases:
		_reset()
		HITCH.frame_at_for_test(ORIGIN)
		for event: Array in row.events: HITCH.draw_at_for_test(bool(event[0]), ORIGIN + int(event[1]))
		HITCH.frame_at_for_test(ORIGIN + 200000, str(row.label))
		var sample: Dictionary = _callbacks(_latest())
		check(sample.get("status") == row.status, str(row.label) + " reports its invalid sequence")
		check(not sample.has("wall_usec"), str(row.label) + " does not fabricate a wall partition")
		_pair(ORIGIN + 220000, ORIGIN + 250000)
		HITCH.frame_at_for_test(ORIGIN + 400000, "recovered")
		check(_callbacks(_latest()).get("status") == "ordered_synchronous_pair", str(row.label) + " cannot contaminate the following interval")
	_reset()
	_pair(ORIGIN - 20000, ORIGIN - 10000)
	HITCH.frame_at_for_test(ORIGIN)
	HITCH.frame_at_for_test(ORIGIN + 200000)
	check(_callbacks(_latest()).get("status") == "no_draw_callbacks", "callbacks before the first probe are discarded")
	# A delayed delivery from the preceding interval cannot become a valid pair.
	_pair(ORIGIN + 150000, ORIGIN + 250000)
	HITCH.frame_at_for_test(ORIGIN + 400000)
	check(_callbacks(_latest()).get("status") == "out_of_order", "stale prior-interval callback remains invalid")
	for mode: int in [-1, 0]:
		_reset(mode)
		HITCH.frame_at_for_test(ORIGIN)
		_pair(ORIGIN + 20000, ORIGIN + 150000)
		HITCH.frame_at_for_test(ORIGIN + 200000)
		var sample: Dictionary = _callbacks(_latest())
		check(sample.get("status") == ("unknown_delivery" if mode == -1 else "threaded_delivery"), "unverified or separate-thread delivery is explicit")
		check(sample.get("delivery") == ("unknown" if mode == -1 else "separate_thread") and not sample.has("wall_usec"), "delivery uncertainty suppresses inferred wall intervals")

func _accounting_and_logger() -> void:
	_reset()
	HITCH.frame_at_for_test(ORIGIN, "start", 140000)
	var before: int = HITCH.nested()
	var started: int = HITCH.now() - 100000
	HITCH.add("quests", HITCH.now() - 60000)
	HITCH.add_self("world", started, before)
	HITCH.detail("spawn.setup", HITCH.now() - 120000)
	HITCH.count("fixture.cache_miss", 2)
	var sections: Dictionary = HITCH._sections.duplicate()
	var nested: int = HITCH.nested()
	var details: Dictionary = HITCH._details.duplicate(true)
	_pair(ORIGIN + 20000, ORIGIN + 150000)
	check(HITCH._sections == sections and HITCH.nested() == nested and HITCH._details == details, "draw callbacks do not alter nested/exclusive/inclusive accounting")
	HITCH.frame_at_for_test(ORIGIN + 200000, "logger_raw", 30000)
	var entry: Dictionary = _latest()
	check(int(entry.get("ms", 0)) == 200 and HITCH.summary().hitches == 1, "logger overhead does not lower raw frame duration or hitch eligibility")
	check(int(entry.get("diagnostics", {}).get("logger_usec", -1)) == 140000, "prior probe logger duration is attributed to the next raw interval")
	var recorded: Dictionary = {}
	for part: Array in entry.get("sections", []): recorded[part[0]] = int(part[1])
	for key: String in sections:
		check(int(recorded.get(key, -1)) == int(sections[key]) / 1000, "draw attribution leaves exclusive section unchanged: " + key)
	check(entry.get("counters", {}) == {"fixture.cache_miss":2} and entry.get("details", []).size() == 1, "logger overhead is not recursively instrumented as a section/detail/counter")
	HITCH.frame_at_for_test(ORIGIN + 400000, "logger_next")
	check(int(_latest().get("diagnostics", {}).get("logger_usec", -1)) == 30000, "each interval retains only its preceding probe's logger duration")
	HITCH.frame_at_for_test(ORIGIN + 600000, "logger_reset")
	check(int(_latest().get("diagnostics", {}).get("logger_usec", -1)) == 0, "synthetic logger overhead resets instead of accumulating")
	_reset()
	HITCH.frame_at_for_test(ORIGIN, "threshold", 90000)
	HITCH.frame_at_for_test(ORIGIN + HITCH.THRESHOLD_USEC - 1)
	check(HITCH.summary().hitches == 0, "raw interval below threshold remains unrecorded")
	HITCH.frame_at_for_test(ORIGIN + 2 * HITCH.THRESHOLD_USEC - 1)
	check(HITCH.summary().hitches == 1 and int(_latest().get("ms", 0)) == 100, "raw interval exactly at threshold remains a hitch")
	# Automatic flush is already part of the enclosing probe measurement.
	_reset()
	HITCH.frame_at_for_test(6000000)
	HITCH._last_flush = 0
	HITCH.frame_at_for_test(6200000, "automatic_flush", 17)
	check(FileAccess.file_exists(DIR.path_join(HITCH.FILE_NAME)), "automatic flush exercised the real write path")
	check(HITCH._logger_usec == 17 and not HITCH._inside_probe, "automatic flush cannot recursively add another logger measurement")
	HITCH._flush_periodic(6300000)
	var worker: Thread = HITCH._flush_worker
	check(worker != null, "Android periodic writer stages a detached snapshot on a worker")
	# Record an additional frame before joining; an explicit exit flush must
	# win over the previously staged checkpoint regardless of worker timing.
	HITCH.frame_at_for_test(6400000)
	HITCH.flush()
	var persisted: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join(HITCH.FILE_NAME)))
	check(HITCH._flush_worker == null and persisted.frames == HITCH.summary().frames,
		"explicit flush joins the periodic writer before publishing newer data")
	_reset()
	var real_started: int = HITCH.now()
	HITCH.frame("real_probe")
	var real_elapsed: int = HITCH.now() - real_started
	check(HITCH._logger_usec >= 0 and HITCH._logger_usec <= real_elapsed, "real probe logger scalar is bounded by its enclosing wall interval")
	var logger_before: int = HITCH._logger_usec
	real_started = HITCH.now()
	HITCH.flush()
	real_elapsed = HITCH.now() - real_started
	var flush_elapsed: int = HITCH._logger_usec - logger_before
	check(flush_elapsed >= 0 and flush_elapsed <= real_elapsed, "external flush adds only its bounded elapsed duration")
	check(HITCH.summary().frames == 0 and HITCH._sections.is_empty() and HITCH._details.is_empty() and HITCH._counters.is_empty(), "real logger work creates no recursive frame, section or operation diagnostics")

func _disabled_reset_and_bounds() -> void:
	_reset()
	HITCH.frame_at_for_test(ORIGIN, "discard", 77)
	_pair(ORIGIN + 20000, ORIGIN + 150000)
	HITCH.add("discard", HITCH.now() - 1000)
	HITCH.detail("discard", HITCH.now() - 1000)
	HITCH.count("discard")
	HITCH.slow_spawn({"usec":150000, "npc":1})
	HITCH.enabled = false
	_pair(ORIGIN + 220000, ORIGIN + 250000)
	HITCH.frame_at_for_test(ORIGIN + 400000, "off", 999)
	check(HITCH.summary().frames == 0 and HITCH.summary().hitches == 0, "disabled probe and callbacks record nothing")
	HITCH.enabled = true
	HITCH.frame_at_for_test(ORIGIN + 600000)
	HITCH.frame_at_for_test(ORIGIN + 800000)
	var entry: Dictionary = _latest()
	check(_callbacks(entry).get("status") == "no_draw_callbacks" and int(entry.get("diagnostics", {}).get("logger_usec", -1)) == 0, "re-enable discards prior anchor, callbacks and logger duration")
	check(entry.get("sections", []) == [["other", 200]] and not entry.has("details") and not entry.has("counters") and not entry.has("slow_spawn"), "re-enable discards all pending gameplay diagnostics")
	HITCH.frame_at_for_test(ORIGIN + 1000000, "before_reset", 88)
	_pair(ORIGIN + 1020000, ORIGIN + 1050000)
	_reset(-1)
	HITCH.frame_at_for_test(ORIGIN)
	_pair(ORIGIN + 20000, ORIGIN + 150000)
	HITCH.frame_at_for_test(ORIGIN + 200000)
	entry = _latest()
	check(_callbacks(entry).get("status") == "unknown_delivery" and int(entry.get("diagnostics", {}).get("logger_usec", -1)) == 0 and HITCH.summary().frames == 1, "reset clears delivery verification, pending duration, callbacks and frame history")
	_reset()
	HITCH.frame_at_for_test(ORIGIN)
	for index: int in 5000: _pair(ORIGIN + 20000 + index, ORIGIN + 150000 + index)
	HITCH.frame_at_for_test(ORIGIN + 200000)
	var crowded: Dictionary = _callbacks(_latest())
	check(crowded.get("status") == "multiple_callbacks" and int(crowded.get("pre_count", 0)) == 5000 and int(crowded.get("post_count", 0)) == 5000, "many callbacks are represented by scalar counts")
	check(crowded.size() == 8 and not crowded.has("wall_usec"), "many callbacks keep a fixed-size diagnostic sample")
	for index: int in 20:
		var at: int = ORIGIN + 200000 * (index + 1)
		_pair(at + 20000, at + 150000)
		HITCH.frame_at_for_test(at + 200000)
	var summary: Dictionary = HITCH.summary()
	check(summary.worst.size() == HITCH.KEEP and summary.hitches == 21, "callback diagnostics preserve bounded worst-frame retention and total hitch count")
	for kept: Dictionary in summary.worst:
		var diag: Dictionary = kept.get("diagnostics", {})
		check(diag.size() == 7 and diag.next_scene_dispatch.size() <= 7 and diag.physics.size() == 4 and _callbacks(kept).size() <= 9 and diag.process_tail.size() <= 5 and diag.lifecycle.size() == 7 and diag.record_snapshot.size() == 4, "retained diagnostics have fixed-size callback, lifecycle, tail and record-time fields")
	check(JSON.stringify(summary).length() < 65536, "bounded callback fixture remains readable under the previous-record size limit")

func _persistence() -> void:
	_clean()
	_reset()
	HITCH.frame_at_for_test(ORIGIN, "start", 321)
	HITCH.process_tail_at_for_test(ORIGIN + 10000)
	HITCH.lifecycle_at_for_test(0, ORIGIN + 80000)
	_pair(ORIGIN + 20000, ORIGIN + 150000)
	HITCH.frame_at_for_test(ORIGIN + 200000, "persisted")
	HITCH.flush()
	_reset()
	HITCH.start()
	var previous: Dictionary = HITCH.read_previous()
	var rows: Array = previous.get("worst", [])
	check(rows.size() == 1, "phase record survives atomic write and next-start rotation")
	if not rows.is_empty():
		check(int(rows[0].get("diagnostics", {}).get("logger_usec", -1)) == 321, "persisted logger scalar preserves the original interval attribution")
		_check_wall(_callbacks(rows[0]), {"probe_to_pre":20000, "pre_to_post":130000, "post_to_probe":50000}, "persisted boundaries")
		var saved_tail: Dictionary = rows[0].diagnostics.process_tail.wall_usec
		var saved_events: Array = rows[0].diagnostics.lifecycle.counts_pause_resume_out_in
		check(int(saved_tail.probe_to_tail) == 10000 and int(saved_tail.tail_to_probe) == 190000 and PackedInt64Array(saved_events) == PackedInt64Array([1,0,0,0]), "tail partition and lifecycle counts survive JSON rotation")
	check(HITCH.previous_line().contains("20/130/50ms"), "loading line identifies the three measured callback intervals")
	check(HITCH.previous_line().contains("후순위표식 10/190ms") and HITCH.previous_line().contains("앱알림 1/0/0/0(정지/재개/이탈/복귀)"), "loading line exposes persisted tail and lifecycle context")
	_clean()
	var file := FileAccess.open(DIR.path_join(HITCH.FILE_NAME), FileAccess.WRITE)
	check(file != null, "legacy fixture file opens")
	if file != null:
		file.store_string(JSON.stringify({"schema":1, "frames":3, "hitches":2, "worst":[{"ms":200, "sections":[["quests",180],["other",20]], "map":"legacy", "frame":1}]}))
		file.close()
	_reset()
	HITCH.start()
	check(int(HITCH.read_previous().get("schema", 0)) == 1, "legacy schema-1 records without diagnostics remain readable")
	var line: String = HITCH.previous_line()
	check(line.begins_with("지난 실행 끊김 2회 · 최대 200ms") and line.contains("퀘스트 180ms"), "legacy loading line preserves count, duration and section attribution")
	check(not line.contains("콜백 구간"), "legacy record does not invent missing callback intervals")
	check(line.contains("콜백 미기록") and line.contains("기록빌드 미상"), "legacy record explicitly identifies missing draw diagnostics and build")

func _tail_and_lifecycle() -> void:
	_reset()
	# Startup notifications establish state but cannot become interval events.
	HITCH.lifecycle_at_for_test(3, ORIGIN - 10)
	HITCH.frame_at_for_test(ORIGIN)
	HITCH.process_tail_at_for_test(ORIGIN + 30000)
	_pair(ORIGIN + 50000, ORIGIN + 150000)
	for event: int in 4: HITCH.lifecycle_at_for_test(event, ORIGIN + 60000 + event * 10000)
	var snapshot_before: int = HITCH.now()
	HITCH.frame_at_for_test(ORIGIN + 200000)
	var snapshot_after: int = HITCH.now()
	var entry: Dictionary = _latest()
	var diag: Dictionary = entry.diagnostics
	check(entry.ms == 200 and entry.sections == [["other",200]], "lifecycle context never excludes background/focus time from raw hitch or residual")
	check(diag.process_tail.status == "ordered_marker" and diag.process_tail.wall_usec == {"probe_to_tail":30000,"tail_to_probe":170000} and diag.process_tail.tail_to_pre_usec == 20000, "ordered tail partitions raw span and safely subdivides the validated pre-draw span")
	check(diag.lifecycle.counts_pause_resume_out_in == PackedInt64Array([1,1,1,1]) and diag.lifecycle.first_usec == ORIGIN + 60000 and diag.lifecycle.last_usec == ORIGIN + 90000, "all four lifecycle event types retain fixed counts and first/last times")
	check(diag.lifecycle.paused_start == -1 and diag.lifecycle.paused_end == 0 and diag.lifecycle.focused_start == 1 and diag.lifecycle.focused_end == 1, "lifecycle captures observed state at both window boundaries")
	check(diag.record_snapshot.sampled_usec >= snapshot_before and diag.record_snapshot.sampled_usec <= snapshot_after and diag.record_snapshot.static_memory_bytes >= 0 and diag.record_snapshot.nodes >= 0 and diag.record_snapshot.objects >= 0, "memory/node/object snapshot is sampled during record creation, not invented interval peaks")
	HITCH.frame_at_for_test(ORIGIN + 400000)
	var next: Dictionary = _latest().diagnostics
	check(next.lifecycle.counts_pause_resume_out_in == PackedInt64Array([0,0,0,0]) and next.lifecycle.paused_start == 0 and next.lifecycle.focused_start == 1, "next window carries state but resets event counts")
	check(diag.lifecycle.counts_pause_resume_out_in == PackedInt64Array([1,1,1,1]), "retained lifecycle counts do not alias mutable pending state")
	check(next.process_tail.status == "missing" and not next.process_tail.has("wall_usec"), "next window cannot reuse an earlier tail marker")
	for row: Dictionary in [
		{"times":[],"status":"missing"},
		{"times":[ORIGIN+10000,ORIGIN+20000],"status":"multiple"},
		{"times":[ORIGIN-1],"status":"out_of_order"},
		{"times":[ORIGIN+200001],"status":"out_of_order"}]:
		_reset()
		HITCH.frame_at_for_test(ORIGIN)
		for at: int in row.times: HITCH.process_tail_at_for_test(at)
		HITCH.frame_at_for_test(ORIGIN + 200000)
		var tail: Dictionary = _latest().diagnostics.process_tail
		check(tail.status == row.status and not tail.has("wall_usec") and not tail.has("tail_to_pre_usec"), "invalid tail retains raw markers without derived durations: " + row.status)
	for mode: int in [-1,0,1]:
		_reset(mode)
		HITCH.frame_at_for_test(ORIGIN)
		HITCH.process_tail_at_for_test(ORIGIN + 60000)
		_pair(ORIGIN + 50000, ORIGIN + 150000)
		HITCH.frame_at_for_test(ORIGIN + 200000)
		var tail: Dictionary = _latest().diagnostics.process_tail
		check(tail.status == "ordered_marker" and not tail.has("tail_to_pre_usec"), "tail after pre or uncertain delivery cannot produce a tail-to-pre duration")
	_reset()
	HITCH.frame_at_for_test(ORIGIN)
	for index: int in 5000:
		HITCH.lifecycle_at_for_test(index % 4, ORIGIN + index)
		HITCH.process_tail_at_for_test(ORIGIN + index)
	HITCH.frame_at_for_test(ORIGIN + 200000)
	diag = _latest().diagnostics
	check(diag.lifecycle.size() == 7 and diag.lifecycle.counts_pause_resume_out_in == PackedInt64Array([1250,1250,1250,1250]) and diag.process_tail.count == 5000, "many lifecycle/tail callbacks remain fixed-size")
	HITCH.enabled = false
	HITCH.lifecycle_at_for_test(0, ORIGIN + 250000)
	HITCH.process_tail_at_for_test(ORIGIN + 260000)
	HITCH.enabled = true
	HITCH.frame_at_for_test(ORIGIN + 400000)
	HITCH.frame_at_for_test(ORIGIN + 600000)
	diag = _latest().diagnostics
	check(diag.lifecycle.paused_start == -1 and diag.lifecycle.focused_start == -1 and diag.lifecycle.counts_pause_resume_out_in == PackedInt64Array([0,0,0,0]) and diag.process_tail.count == 0, "enable/disable resets lifecycle state and pending tail markers")
	_reset()
	check(HITCH._process_tail_count == 0 and HITCH._application_paused == -1 and HITCH._application_focused == -1, "test reset clears all new state")

func _previous_diagnostic_labels() -> void:
	_reset()
	HITCH._build = {"version_name":"current-header-must-not-appear"}
	var top: Dictionary = {"ms":200,"sections":[["other",200]],"build":{"version_name":"523.434","commit":"1234567890abcdef"}}
	HITCH._previous = {"schema":1,"build":{"version_name":"summary-build"},"worst":[top]}
	var line: String = HITCH.previous_line()
	check(line.contains("기록빌드 523.434@12345678") and not line.contains("current-header") and not line.contains("summary-build"), "saved hitch build wins over both current APK and summary")
	top.erase("build")
	check(HITCH.previous_line().contains("기록빌드 summary-build"), "saved summary build is fallback for old entries")
	for row: Array in [["no_draw_callbacks","없음"],["multiple_callbacks","중복"],["incomplete_callbacks","누락"],["out_of_order","역순"],["threaded_delivery","별도스레드"],["unknown_delivery","스레드미상"]]:
		top["diagnostics"] = {"draw_callbacks":{"status":row[0],"delivery":"separate_thread","pre_count":1,"post_count":0}}
		line = HITCH.previous_line()
		check(line.contains("콜백 " + row[1] + " 1/0(별도)") and not line.contains("콜백 구간"), "non-partition draw status is visible: " + row[0])
	top["diagnostics"] = {"draw_callbacks":{"status":"unrecognized","pre_count":50000,"post_count":-1}}
	check(HITCH.previous_line().contains("콜백 미확인 9999/0(미상)"), "unexpected draw statuses and huge counts have bounded display")
	top["diagnostics"] = "invalid"
	check(HITCH.previous_line().contains("콜백 미기록"), "malformed diagnostics remain readable as missing")
	for row: Array in [["missing","없음"],["multiple","중복"],["out_of_order","역순"]]:
		top["diagnostics"] = {"process_tail":{"status":row[0],"count":2}}
		check(HITCH.previous_line().contains("후순위표식 " + row[1] + "(2)"), "invalid tail status has a short visible label: " + row[0])
	for state: int in [-1,0]:
		top["diagnostics"] = {"lifecycle":{"counts_pause_resume_out_in":[0,0,0,0],"paused_start":state,"paused_end":state,"focused_start":-1 if state == -1 else 1,"focused_end":-1 if state == -1 else 1}}
		line = HITCH.previous_line()
		check(not line.contains("앱알림") and not line.contains("앱상태"), "unknown or foreground state without events does not crowd loading line")
	top["diagnostics"] = {"lifecycle":{"counts_pause_resume_out_in":[0,0,0,0],"paused_start":1,"paused_end":1,"focused_start":0,"focused_end":0}}
	check(HITCH.previous_line().contains("앱상태 정지/이탈"), "persisted background state remains visible without new events")
	top.diagnostics.lifecycle.counts_pause_resume_out_in = [0,1,0,1]
	check(HITCH.previous_line().contains("앱알림 0/1/0/1(정지/재개/이탈/복귀)"), "resume and focus-return events have understandable compact labels")

func _connections(signal_name: StringName, callback: Callable) -> int:
	var count: int = 0
	for connection: Dictionary in RenderingServer.get_signal_connection_list(signal_name):
		if connection.get("callable") == callback: count += 1
	return count

func _probe_lifecycle() -> void:
	_clean()
	_reset()
	var host := FakeHost.new()
	root.add_child(host)
	var probe := PROBE.new()
	host.add_child(probe)
	var pre := Callable(probe, "_on_pre_draw")
	var post := Callable(probe, "_on_post_draw")
	check(probe.process_priority == -2147483647 and probe.process_mode == Node.PROCESS_MODE_ALWAYS, "actual probe remains first-priority and active while paused")
	check(physics_frame.is_connected(probe._on_physics_dispatch) and process_frame.is_connected(probe._on_process_dispatch), "probe connects both SceneTree dispatch markers")
	check(_connections("frame_pre_draw", pre) == 1 and _connections("frame_post_draw", post) == 1, "probe connects each callback once on tree entry")
	var tail: Node = probe._tail
	check(tail != null and tail.process_priority == 2147483647 and tail.process_mode == Node.PROCESS_MODE_ALWAYS, "probe owns one late-priority always-processing tail child")
	check(probe.process_physics_priority == -2147483647 and tail.process_physics_priority == 2147483647, "probe and tail bracket every physics step")
	await process_frame
	await process_frame
	check(host.saw_probe_before and not host.saw_tail_before and HITCH._process_tail_count == 1 and HITCH._process_tail_usec >= HITCH._last_frame, "actual main-group order is probe then ordinary host then tail")
	var pre_before: int = HITCH._pre_draw_count
	var post_before: int = HITCH._post_draw_count
	pre.call()
	post.call()
	check(HITCH._pre_draw_count == pre_before + 1 and HITCH._post_draw_count == post_before + 1, "actual probe callbacks forward exactly one marker each")
	var frames_before: int = int(HITCH.summary().frames)
	var host_before: int = host.processes
	paused = true
	await process_frame
	await process_frame
	check(probe.can_process() and int(HITCH.summary().frames) > frames_before, "actual probe continues closing intervals for a paused menu")
	check(host.processes == host_before, "paused fixture parent actually stops gameplay processing")
	check(tail.can_process() and HITCH._process_tail_count == 1, "tail keeps recording while gameplay tree is paused")
	paused = false
	var lifecycle_before: PackedInt64Array = HITCH._lifecycle_counts.duplicate()
	for notification_id: int in [Node.NOTIFICATION_APPLICATION_PAUSED,Node.NOTIFICATION_APPLICATION_RESUMED,Node.NOTIFICATION_APPLICATION_FOCUS_OUT,Node.NOTIFICATION_APPLICATION_FOCUS_IN]: probe.notification(notification_id)
	for event: int in 4: check(HITCH._lifecycle_counts[event] == lifecycle_before[event] + 1, "actual probe forwards lifecycle notification " + str(event))
	for notification_id: int in [Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_WM_CLOSE_REQUEST]:
		DirAccess.remove_absolute(DIR.path_join(HITCH.FILE_NAME))
		probe.notification(notification_id)
		check(FileAccess.file_exists(DIR.path_join(HITCH.FILE_NAME)), "probe notification flushes current record: " + str(notification_id))
	host.remove_child(probe)
	check(not physics_frame.is_connected(probe._on_physics_dispatch) and not process_frame.is_connected(probe._on_process_dispatch), "probe does not leave SceneTree listeners behind")
	check(_connections("frame_pre_draw", pre) == 0 and _connections("frame_post_draw", post) == 0, "probe disconnects both callbacks on tree exit")
	host.add_child(probe)
	check(_connections("frame_pre_draw", pre) == 1 and _connections("frame_post_draw", post) == 1, "probe reconnects once on re-entry without another ready call")
	check(probe._tail == tail and probe.get_child_count() == 1, "probe re-entry preserves exactly one tail child")
	DirAccess.remove_absolute(DIR.path_join(HITCH.FILE_NAME))
	probe.free()
	check(not is_instance_valid(tail), "probe deletion also frees tail child")
	check(FileAccess.file_exists(DIR.path_join(HITCH.FILE_NAME)), "probe deletion still flushes the current record")
	host.free()

## Catch-up physics steps after a long frame: count, total, longest step and
## the section time charged inside steps, persisted and shown on the next boot.
func _physics_steps() -> void:
	_clean()
	_reset()
	HITCH.frame_at_for_test(ORIGIN, "start")
	# A head without a frame start or a tail without a head is not a step.
	HITCH.physics_at_for_test(false, ORIGIN + 1000)
	for step: int in 3:
		var at: int = ORIGIN + 100000 + step * 30000
		HITCH.physics_at_for_test(true, at)
		HITCH.physics_at_for_test(false, at + 10000 + step * 5000)
	HITCH.frame_at_for_test(ORIGIN + 300000, "catch_up")
	var physics: Dictionary = _latest().get("diagnostics", {}).get("physics", {})
	check(int(physics.get("steps", -1)) == 3, "three catch-up physics steps are counted")
	check(int(physics.get("usec", -1)) == 45000 and int(physics.get("max_step_usec", -1)) == 20000, "physics total and longest step are exact")
	HITCH.frame_at_for_test(ORIGIN + 500000, "no_physics")
	check(int(_latest().diagnostics.physics.steps) == 0, "physics counters are per probe interval")
	# Sections added inside a step are attributed to physics.
	HITCH.physics_head()
	var started: int = HITCH.now() - 7000
	HITCH.add("player", started)
	HITCH.physics_tail()
	HITCH.backdate_frame_for_test(250000)
	HITCH.frame("charged")
	var charged: Dictionary = _latest().diagnostics.physics
	check(int(charged.steps) == 1 and int(charged.sections_usec) >= 7000, "section time inside a physics step is charged to physics")
	HITCH.flush()
	_reset()
	HITCH.start()
	check(HITCH.previous_line().contains("물리 3회 45ms(최대 20ms)"), "loading line names the slowest frame's catch-up physics steps")
	_clean()

func _window_events() -> void:
	const Trace = preload("res://scripts/ui/original_ui/source_action_timing.gd")
	var owner := preload("res://scripts/ui/original_ui/source_main_card_gacha_window.gd").new()
	_reset()
	var t := maxi(1, HITCH.now() - 4000)
	HITCH.frame_at_for_test(t)
	_pair(t+1, t+2)
	var outer := Trace.button(Callable(owner, "_retry").bind(987654321))
	var inner := Trace.window(owner, false)
	Trace.finish(inner)
	Trace.finish(outer)
	for i: int in 9:
		Trace.finish(Trace.button(Callable(self, "_window_events")))
	var end := HITCH.now() + 200000
	HITCH.scene_dispatch_at_for_test(false, end-1)
	HITCH.frame_at_for_test(end)
	var event := _latest()
	var counts: Dictionary = event.get("counters", {})
	var tap := "ui.trace.button.1.card_gacha.retry."
	var window := "ui.trace.window.1.card_gacha.open."
	check(int(counts.get("ui.trace.button", 0)) == 10 and counts.size() == 12, "only four callbacks plus one window retain timing fields")
	check(counts.has(tap+"duration_us") and counts.has(window+"duration_us"), "independent callback and window duration")
	var draw: Dictionary = event.diagnostics.draw_callbacks
	var when: int = int(draw.probe_usec) + int(counts.get(window+"at_us", -10000))
	check(when >= int(draw.post_usec) and when < int(event.diagnostics.next_scene_dispatch.dispatch_usec), "window start is comparable to the existing draw and signal clock")
	check(counts.has("ui.trace.button.2.other.other.at_us") and not str(counts).contains("_window_events") and not str(counts).contains("987654321"), "no unlisted methods, bindings or caller names")
	HITCH.frame_at_for_test(end+200000)
	check(not _latest().has("counters"), "no interaction data in next interval")
	HITCH.enabled = false
	check(Trace.window(owner, true).is_empty(), "disabled logger ignores windows")
	HITCH.enabled = true

const BANDS = preload("res://scripts/boot/frame_hitch_bands.gd")
## The probe's order: bands read the open frame, then the log closes it.
func _close(at: int) -> void:
	BANDS._close(at)
	HITCH.frame_at_for_test(at)

## One frame from `at`, lasting `total` µs, with every marker in order.
func _phase_frame(at: int, total: int, input_offset: int = -1) -> void:
	HITCH.process_tail_at_for_test(at + 4000)
	HITCH.draw_at_for_test(true, at + 5000)
	HITCH.draw_at_for_test(false, at + 8000)
	if input_offset >= 0:
		BANDS._mark_input(at + input_offset)
		BANDS._mark_input(at + input_offset + 10)
	HITCH.scene_dispatch_at_for_test(false, at + total - 1000)
	_close(at + total)

func _bands() -> void:
	_reset()
	BANDS.reset_for_test()
	HITCH.configure_draw_delivery(true)
	var at: int = maxi(1, HITCH.now() - 10000000)
	_close(at)
	check(BANDS.band_summary().is_empty(), "no slow frame, no band")
	_phase_frame(at, 16667)
	at += 16667
	check(BANDS.band_summary().is_empty(), "16.667 ms is on budget")
	_phase_frame(at, 20000)
	at += 20000
	HITCH.add("world", HITCH.now() - 9000)
	HITCH.detail("world.tick", HITCH.now() - 7000)
	HITCH.detail("tick.ain_hud", HITCH.now() - 3000)
	_phase_frame(at, 33001, 20000)
	at += 33001
	HITCH.add("monsters", HITCH.now() - 6000)
	HITCH.add("world", HITCH.now() - 2000)
	_phase_frame(at, 50000)
	at += 50000
	_phase_frame(at, 50001)
	at += 50001
	# Exactly 100 ms belongs to the band below, one more to the hitch band.
	_phase_frame(at, 100000)
	at += 100000
	_phase_frame(at, 100001)
	at += 100001
	var bands: Array = BANDS.band_summary()
	check(bands.map(func(b: Dictionary) -> Array: return [int(b.over_usec), int(b.frames), int(b.usec)])
		== [[16667, 1, 20000], [33000, 2, 83001], [50000, 2, 150001], [100000, 1, 100001]], "each slow frame is in exactly one band: " + str(bands))
	check(bands[0].phases == [4000, 1000, 3000, 11000, 0, 0, 1000] and not bands[0].has("sections"), "phases of a frame without input: " + str(bands[0].phases))
	check(bands[1].phases == [8000, 2000, 6000, 12000 + 41000, 12001, 0, 2000], "the first input event splits swap from input handlers: " + str(bands[1].phases))
	for band: Dictionary in bands:
		var sum: int = 0
		for value: int in band.phases: sum += value
		check(sum == int(band.usec), "phases add up to the band's wall time")
	var rows: Dictionary = {}
	for row: Array in bands[1].sections: rows[row[0]] = row
	check(rows.world[1] >= 11000 and rows.world[2] >= 9000 and rows.world[2] < rows.world[1] and rows.world[3] == 1 and rows.monsters[3] == 1, "section total, longest frame and frames it led: " + str(rows))
	check(bands[1].details[0][0] == "world.tick" and bands[1].details[0][3] == 1 and bands[1].details[1][3] == 0, "details are ranked by total time")
	check(int(bands[1].unattributed_usec) <= 83001 - 17000, "time outside sections stays unattributed")
	check(bands[2].sections.is_empty(), "sections of one frame do not leak into the next")
	# Unusable markers keep the frame, all of it as "rest".
	_close(at + 40000)
	at += 40000
	check(BANDS.band_summary()[1].phases[6] == 2000 + 40000, "a frame without draw markers is kept as rest")
	# Bounded output, and input outside the swap-to-callback span is ignored.
	BANDS._mark_input(at + 10)
	check(BANDS._first_input_usec == 0, "input before the draw is part of its own phase")
	for i: int in 40: HITCH.detail("op.%d" % i, HITCH.now() - 1000 - i)
	_close(at + 40000)
	check(BANDS.band_summary()[1].details.size() == BANDS.BAND_ROWS, "ten rows per band")
	const REPORT = preload("res://scripts/boot/performance_report_session.gd")
	var raw: Dictionary = HITCH.summary()
	raw["bands"] = BANDS.band_summary()
	raw.bands[1].sections.append(["/sdcard/secret", 1, 1, 1])
	raw.bands[1].details.append("secret")
	raw.bands[1]["private"] = "secret"
	var first: Dictionary = REPORT.clean_snapshot({"session":"x", "hitch_log":raw})
	var second: Dictionary = REPORT.clean_snapshot(JSON.parse_string(JSON.stringify(first)))
	check(first.hitch_log.bands[1].phases.keys() == BANDS.PHASES and int(first.hitch_log.bands[1].phases.input) == 12001, "the report names every phase")
	check(not JSON.stringify(first).contains("secret"), "the report keeps labels and numbers only")
	check(JSON.stringify(JSON.parse_string(JSON.stringify(first.hitch_log.bands))) == JSON.stringify(second.hitch_log.bands), "a recovered report keeps its bands")
	# Worst case size: every row full with the longest labels.
	var row: Array = ["m".repeat(48), 9999999999, 999999999, 999999]
	for band: Dictionary in raw.bands:
		for kind: String in ["sections", "details"]:
			band[kind] = []
			for i: int in 50: band[kind].append(row)
	check(JSON.stringify(REPORT.clean_snapshot({"session":"x", "hitch_log":raw}).hitch_log.bands).length() < 10000, "bands stay far below the report limit")
	_reset()
	BANDS.reset_for_test()
	check(BANDS.band_summary().is_empty(), "reset clears the bands")

func _causes() -> void:
	_reset()
	BANDS.reset_for_test()
	HITCH.configure_draw_delivery(true)
	var at: int = maxi(1, HITCH.now() - 60000000)
	_close(at)
	# 2 s between the draw and the next callback: the second event ran longest.
	HITCH.process_tail_at_for_test(at + 4000)
	HITCH.draw_at_for_test(true, at + 5000)
	HITCH.draw_at_for_test(false, at + 8000)
	BANDS._mark_input(at + 20000, "drag")
	BANDS._mark_input(at + 30000, "touch_up", "source_main_shop_window")
	BANDS._mark_input(at + 1930000, "drag")
	HITCH.scene_dispatch_at_for_test(false, at + 2000000)
	_close(at + 2001000)
	at += 2001000
	# A long frame of process work is not such a stall.
	HITCH.process_tail_at_for_test(at + 300000)
	HITCH.draw_at_for_test(true, at + 301000)
	HITCH.draw_at_for_test(false, at + 302000)
	HITCH.scene_dispatch_at_for_test(false, at + 303000)
	_close(at + 304000)
	at += 304000
	var stalls: Array = BANDS.cause_summary().stalls
	check(stalls.size() == 1 and stalls[0].swap_usec == 12000 and stalls[0].input_usec == 1980000 and stalls[0].events == 3, "a stall splits swap from input: " + str(stalls))
	check(stalls[0].event == "touch_up" and stalls[0].screen == "source_main_shop_window" and stalls[0].event_usec == 1900000, "the longest event and its screen are named")
	for i: int in 12: _phase_frame(at, 110000 + i * 1000, 10000); at += 110000 + i * 1000
	stalls = BANDS.cause_summary().stalls
	check(stalls.size() == BANDS.STALL_KEEP and stalls[0].usec == 2001000 and stalls[-1].usec == 115000, "the longest stalls are kept in order")
	check(stalls[1].event == "other" and stalls[1].events == 2, "events of one frame do not leak into the next")
	# Fault windows: first reading is the base, unknown readings add nothing.
	BANDS._window_counts = PackedInt64Array([5, 4, 3]); BANDS.close_window(100, false)
	check(BANDS.cause_summary().faults.is_empty(), "no window before a base reading")
	BANDS._window_counts = PackedInt64Array([50, 4, 0]); BANDS.close_window(103, false)
	BANDS._window_counts = PackedInt64Array([20, 15, 9]); BANDS.close_window(2103, false)
	BANDS._window_counts = PackedInt64Array([9, 9, 9]); BANDS.close_window(-1, false)
	check(BANDS.cause_summary().faults == [[0, 1, 3, 50, 4, 0], [10, 0, 0, 0, 0, 0], [100, 0, 0, 0, 0, 0], [1000, 1, 2000, 20, 15, 9]], "windows are counted by their faults: " + str(BANDS.cause_summary().faults))
	BANDS.reset_for_test()
	for reading: Array in [[1, 0], [2, 0], [3, 500], [4, 510]]:
		BANDS._window_counts = PackedInt64Array([reading[0], 0, 0]); BANDS.close_window(reading[1], true)
	check(BANDS.cause_summary().faults.map(func(r: Array) -> int: return r[3]) == [1, 3, 2, 0], "a delayed reading belongs to the window before: " + str(BANDS.cause_summary().faults))
	const LOG = preload("res://scripts/boot/boot_progress_log.gd")
	var parts: PackedStringArray = LOG._status_fields("VmSwap:\t  2048 kB\n77 (a) b) S 1 1 1 0 -1 4 900 0 321 0 5 6")
	check(parts == PackedStringArray(["vmswap_kb=2048", "majflt=321"]), "swap and major faults are read with any process name: " + str(parts))
	check(LOG.marked_number("a=1 majflt=321 b=2", "majflt") == 321 and LOG.marked_number("a=1", "majflt") == -1, "marked number")
	const PROBE = preload("res://scripts/boot/frame_hitch_probe.gd")
	var touch := InputEventScreenTouch.new()
	check(PROBE.input_kind(touch) == "touch_up" and PROBE.input_kind(InputEventScreenDrag.new()) == "drag", "event kinds")
	var holder: Node = PROBE.new()
	var leaf := Control.new()
	holder.add_child(leaf)
	check(PROBE.input_screen(leaf) == "frame_hitch_probe" and PROBE.input_screen(null) == "", "a control is named by its nearest script")
	holder.free()
	var host := PressedHost.new()
	host.hud.original_main_ui_controller = PressedWindows.new()
	var probe: Node = PROBE.new()
	probe.set_process(false)
	host.add_child(probe)
	root.add_child(host)
	check(probe._pressed_screen() == "enchant", "a touch names the open original window")
	host.hud.original_main_ui_controller.opened = ""
	check(probe._pressed_screen() == PROBE.input_screen(root.gui_get_hovered_control()), "without one the control is named")
	host.hud.original_main_ui_controller.free()
	host.hud.free()
	host.free()
	const REPORT = preload("res://scripts/boot/performance_report_session.gd")
	var raw: Dictionary = {"causes":{"stalls":[{"usec":5, "event":"drag", "screen":"/sdcard/secret", "private":"secret"}, "secret"], "faults":[[0, 1, 2, 3, 4, "secret"], ["secret"]]}}
	var clean: Dictionary = REPORT.clean_snapshot({"session":"x", "hitch_log":raw}).hitch_log
	check(clean.causes == {"stalls":[{"usec":5, "event":"drag", "screen":""}], "faults":[[0, 1, 2, 3, 4, 0]]}, "the report keeps labels and numbers only: " + str(clean.get("causes")))
	BANDS.reset_for_test()
	_reset()

func _run() -> void:
	_clean()
	_window_events()
	_physics_steps()
	_bands()
	_causes()
	_ordered_boundaries()
	_post_draw_dispatch()
	_invalid_boundaries()
	_accounting_and_logger()
	_disabled_reset_and_bounds()
	_persistence()
	_tail_and_lifecycle()
	_previous_diagnostic_labels()
	await _probe_lifecycle()
	_clean()
	HITCH.reset_for_test(DIR)
	print("FRAME_HITCH_DRAW_PHASES_RESULT " + JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
