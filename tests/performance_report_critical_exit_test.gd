extends SceneTree
## Phone 523.1380 (2026-12-08): the exported performance report carried none
## of the critical-effect counters (#1371 measured them; the export kept only
## its METRICS whitelist), and a run that ended at ~696 s could not be told a
## low-memory kill or a crash. Headless, no pack:
## 1. a heartbeat sample with crit_* fields and probe rows survives
##    clean_snapshot as "critical" (numbers, ASCII labels, sprite draw paths);
## 2. the previous run's end survives as "previous_exit": Android exit rows
##    (reason name, PSS/RSS, importance) and the ASCII tail of the previous
##    boot/heartbeat record; non-ASCII becomes '?', long lines are cut;
## 3. off Android the system exit list is empty (no bridge), never an error;
## 4. the critical rows stay out of the heartbeat line (world.critical_fields).
const REPORT = preload("res://scripts/boot/performance_report_session.gd")
const EXIT = preload("res://scripts/boot/previous_exit.gd")
const ERRORS = preload("res://scripts/diag/error_logger.gd")
var checks: int = 0
var failures: Array[String] = []

func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PERFORMANCE_REPORT_CRITICAL_EXIT_FAIL ", label)

func check_recovered_critical(clean: Dictionary) -> void:
	var saved := clean.duplicate(true)
	saved.session = "2030-01-02T030400Z-000000000000000000000001"
	saved.capture = "checkpoint"
	var next := "2030-01-02T030401Z-000000000000000000000002"
	var dir := "user://critical_recovery_test_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	ck(REPORT.write_private(dir, saved), "first run writes its projected critical flags")
	var recovered: Array[Dictionary] = []
	REPORT.recover_reports(dir, next, func(_directory: String, report: Dictionary) -> bool:
		recovered.append(report)
		return false)
	var report: Dictionary = recovered[0] if recovered.size() == 1 else {}
	var rows: Array = report.get("critical", {}).get("rows", [])
	var row: Dictionary = rows[0] if rows.size() == 1 else {}
	var sprites: Array = row.get("sprites", [])
	var sprite: Dictionary = sprites[0] if sprites.size() == 1 else {}
	ck(report.get("capture") == "recovered_checkpoint" and row.get("cooked") == 0 and row.get("render_scale") == 1,
		"next run recovers the on-disk row and preserves both flag values")
	var flags: Array = []
	for key: String in ["z_rel", "top_level", "root_draws", "scaled_draws", "back_buffer", "region"]:
		flags.append(sprite.get(key))
	ck(flags == [1, 1, 0, 1, 0, 0], "next run preserves the six sprite flags: " + str(flags))
	DirAccess.remove_absolute(dir.path_join(REPORT._file_name(saved.session)))
	DirAccess.remove_absolute(dir)

func _initialize() -> void:
	REPORT.force = true
	var row: Dictionary = {"sprite":13410, "consumer":"weapon_critical", "cooked":false, "verdict":"blank", "changed":12,
		"control_changed":0, "area":7176, "first_drawn_frame":1, "render_scale":true, "renderer":"opengl3",
		"adapter":"Adreno (TM) 650", "draw":"canvas_blend_1 · SubViewport",
		"sprites":[{"material":"canvas_blend_1", "texture":"ImageTexture", "tex_size":[51,89], "z":0, "z_rel":true, "layer":0,
			"vis":1, "top_level":true, "root_draws":false, "scaled_draws":true, "back_buffer":false, "a":1.0, "region":false, "light_mask":1, "clip":0}]}
	REPORT.sample({"fps":58, "crit_n":5, "crit_fx":5, "crit_undrawn":0, "crit_off":1, "crit_blank":1, "crit_probe":2,
		"crit_warm":"raw", "crit_probe_last":"blank 12/7176 canvas_blend_1 · SubViewport", "crit_rows":[row]}, "vmrss_kb=1000 memavailable_kb=69000")
	var tail_path: String = "user://performance_report_critical_exit_prev.log"
	var file := FileAccess.open(tail_path, FileAccess.WRITE)
	for i: int in 20: file.store_line("BOOT_PROGRESS run=1-1 seq=%d ev=alive map=aden_world memavailable_kb=%d" % [i, 69000 - i])
	file.store_line("BOOT_PROGRESS run=1-1 seq=99 ev=touch at=상점 " + "x".repeat(400))
	file.close()
	var previous: Dictionary = {"android_exits":[EXIT.exit_row(3, "low memory (lmkd) 상점", 1765190000000, 1200000, 1235000, 100, 9)],
		"previous_log_tail":EXIT.previous_log_tail(tail_path), "previous_unfinished":""}
	var clean: Dictionary = REPORT.clean_snapshot({"session":"s", "capture":"recovered_checkpoint", "last_sample":{},
		"critical":REPORT._latest_critical, "previous_exit":previous})
	# 1. Critical counters and samples.
	var critical: Dictionary = clean.get("critical", {})
	ck(int(critical.get("crit_n", -1)) == 5 and int(critical.get("crit_blank", -1)) == 1 and int(critical.get("crit_probe", -1)) == 2 and int(critical.get("crit_off", -1)) == 1, "critical counters exported: " + str(critical))
	ck(critical.get("crit_warm") == "raw", "warm result exported")
	var rows: Array = critical.get("rows", [])
	ck(rows.size() == 1 and rows[0].get("verdict") == "blank" and int(rows[0].get("changed", -1)) == 12 and int(rows[0].get("area", -1)) == 7176, "probe sample exported: " + str(rows))
	ck(not rows.is_empty() and rows[0].get("adapter") == "Adreno (TM) 650" and rows[0].get("renderer") == "opengl3" and int(rows[0].get("render_scale", 0)) == 1, "GPU and path exported")
	var sprites: Array = rows[0].get("sprites", []) if not rows.is_empty() else []
	ck(sprites.size() == 1 and sprites[0].get("material") == "canvas_blend_1" and sprites[0].get("texture") == "ImageTexture" and int(sprites[0].get("scaled_draws", 0)) == 1 and int(sprites[0].get("root_draws", 1)) == 0 and int(sprites[0].get("top_level", 0)) == 1, "sprite draw path exported: " + str(sprites))
	ck(not JSON.stringify(clean).contains("·"), "no non-ASCII text in the report")
	check_recovered_critical(clean)
	# 2. Previous exit.
	var exit_part: Dictionary = clean.get("previous_exit", {})
	var exits: Array = exit_part.get("android_exits", [])
	ck(exits.size() == 1 and exits[0].get("reason_name") == "low_memory" and int(exits[0].get("reason", 0)) == 3 and int(exits[0].get("rss_kb", 0)) == 1235000 and exits[0].get("importance_name") == "foreground", "android exit exported: " + str(exits))
	ck(not exits.is_empty() and str(exits[0].get("description", "")).begins_with("low memory (lmkd) ") and not str(exits[0].get("description", "")).contains("상"), "exit description ASCII")
	var tail: Array = exit_part.get("previous_log_tail", [])
	ck(tail.size() == EXIT.TAIL_LINES and str(tail[-1]).contains("ev=touch at=??") and str(tail[-1]).length() == EXIT.LINE_CHARS, "previous log tail: last %d lines, ASCII, cut" % EXIT.TAIL_LINES)
	ck(str(tail[0]).contains("seq=9 "), "tail keeps the newest lines: " + str(tail[0]))
	# A phone heartbeat line (523.1433): the process memory is written last,
	# after ~20 engine counters, and the 220-character cut dropped it.
	var phone: String = "BOOT_PROGRESS run=1796770386-12735 seq=6 t=2649 ev=cache stage=original_ui_loading_d8a5d843528c16ff result=miss reason=key_changed cur=- static_kb=69284 static_max_kb=101946 physical_kb=-1 free_kb=-1 available_kb=-1 stack_kb=8192 objects=1767 tex_kb=7203 buf_kb=6260 vid_kb=13463 vmhwm_kb=262144 vmrss_kb=250112 rssanon_kb=198000 memavailable_kb=1048576"
	var kept: String = EXIT.ascii(EXIT.key_fields_first(phone), EXIT.LINE_CHARS)
	ck(kept.begins_with("seq=6 t=2649 ev=cache stage=original_ui_loading_d8a5d843528c16ff cur=- vmhwm_kb=262144 vmrss_kb=250112 rssanon_kb=198000 memavailable_kb=1048576 "), "key fields and process memory come first: " + kept.left(160))
	ck(not kept.contains("_kb=-1") and not kept.contains("BOOT_PROGRESS") and not kept.contains("run="), "-1 engine fields and the run prefix are left out")
	ck(kept.contains("reason=key_changed") and kept.contains("objects=1767"), "the other fields follow as written")
	# 3. Off Android: no system list, no error, and the report says why.
	ck(EXIT.android_exit_reasons() == [] and EXIT.last_android_status == "not_android", "no Android exit list off Android, status not_android")
	ck(EXIT.collect().get("android_exits_status") == "not_android", "collect() carries the exit list status")
	var status_kept: Dictionary = REPORT.clean_snapshot({"session":"s", "previous_exit":{"android_exits":[], "android_exits_status":"sdk_29"}})
	ck(status_kept.get("previous_exit", {}).get("android_exits_status") == "sdk_29", "the report keeps the exit list status: " + str(status_kept.get("previous_exit")))
	# 4. Error text of the previous run (error_logger.gd): engine/script errors
	# with their first script frame, capped, rotated at the next start.
	ERRORS.install("user://")
	ck(ERRORS.installed(), "the error log installs (world.gd calls this when the game scene starts)")
	ck(FileAccess.get_file_as_string("res://scripts/world.gd").contains('load("res://scripts/diag/error_logger.gd").install()'), "the game scene installs it")
	ck(not FileAccess.get_file_as_string("res://scripts/boot/boot_progress_log.gd").contains("error_logger"), "not from a startup-model producer")
	var dir: String = "user://performance_report_error_log_test"
	DirAccess.make_dir_recursive_absolute(dir)
	for name: String in [ERRORS.FILE_NAME, ERRORS.PREV_NAME]:
		if FileAccess.file_exists(dir.path_join(name)): DirAccess.remove_absolute(dir.path_join(name))
	var saved_dir: String = ERRORS._dir
	ERRORS._dir = dir
	var logger: Logger = ERRORS.new()
	OS.add_logger(logger)
	push_warning("probe warning for the error log")
	var empty: Array[ScriptBacktrace] = []
	for i: int in 25:
		logger._log_error("_run", "core/x.cpp", 10, "", "Invalid access to property 'ItemClass' %d" % i, false, 2, empty)
	OS.remove_logger(logger)
	var current: String = FileAccess.get_file_as_string(dir.path_join(ERRORS.FILE_NAME))
	ck(current.contains("WARNING: probe warning for the error log") and current.contains("SCRIPT ERROR: Invalid access to property 'ItemClass' 24 @ core/x.cpp:10 _run"), "errors and warnings are kept with type and place: " + current.left(200))
	DirAccess.rename_absolute(dir.path_join(ERRORS.FILE_NAME), dir.path_join(ERRORS.PREV_NAME))
	var last: Array = EXIT.previous_errors(dir)
	ck(last.size() == EXIT.ERROR_LINES and str(last[-1]).contains("'ItemClass' 24") and str(last[0]).contains("'ItemClass' 5"), "the next report carries the last %d error lines: %s" % [EXIT.ERROR_LINES, str(last.slice(0, 1))])
	var with_errors: Dictionary = REPORT.clean_snapshot({"session":"s", "previous_exit":{"errors":last}})
	ck((with_errors.get("previous_exit", {}).get("errors", []) as Array).size() == EXIT.ERROR_LINES, "the report keeps them")
	ck(ERRORS.MAX_BYTES == 2 * 1024 * 1024, "the error file is capped at 2 MB")
	for name: String in [ERRORS.FILE_NAME, ERRORS.PREV_NAME]: DirAccess.remove_absolute(dir.path_join(name))
	ERRORS._dir = saved_dir
	# 5. The report stays under its size cap with everything filled.
	clean["previous_exit"]["errors"] = last
	ck(JSON.stringify(clean).to_utf8_buffer().size() < REPORT.MAX_REPORT_BYTES, "report under its size cap")
	DirAccess.remove_absolute(tail_path)
	REPORT.force = false
	print("PERFORMANCE_REPORT_CRITICAL_EXIT_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
