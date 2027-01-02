extends Node
## One Android report per game run, independent of loading/world scene changes.
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const BANDS = preload("res://scripts/boot/frame_hitch_bands.gd")
const DRAWS = preload("res://scripts/boot/frame_hitch_draws.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const SEED_ADOPTION = preload("res://scripts/resources/current523_seed_adoption.gd")
const DOWNLOADS = preload("res://scripts/boot/performance_report_downloads.gd")
const PREVIOUS_EXIT = preload("res://scripts/boot/previous_exit.gd")
const BOOT_GUARD = preload("res://scripts/boot/boot_guard_exits.gd")
const MOVE_STOPS = preload("res://scripts/diag/move_stop_log.gd")
const MEMORY_MAP = preload("res://scripts/boot/memory_map_report.gd")
const UI_ACTIONS = preload("res://scripts/ui/original_ui/source_action_timing.gd")
const NODE_NAME := "TwilightPerformanceReport"
const DIRECTORY := "user://performance_reports"
const PREFIX := "TWILIGHT-performance-"
const CHECKPOINT_SECONDS: float = 15.0
const PAUSE_MIN_MSEC: int = 2000
const MAX_PRIVATE_REPORTS: int = 4
const MAX_REPORT_BYTES: int = 65536
const MEMORY := ["vmrss_kb", "vmhwm_kb", "static_kb", "static_max_kb", "available_kb", "memavailable_kb", "tex_kb", "vmswap_kb", "majflt"]
const METRICS := ["fps", "frame_ms", "render_ms", "draw_calls", "max_fps", "nodes", "resources", "objects", "tables", "actors",
	"sp2_parsed_mb", "sp2_parsed_n", "sp2_texture_mb", "sp2_texture_n", "cook_mb", "uipage_mb",
	"cook_read", "cook_ahead", "cook_ahead_late", "cook_ahead_unseen", "cook_ahead_again", "cook_ahead_stopped",
	"inv_builds", "inv_tex_kb", "inv_tex_kb_max", "inv_nodes", "inv_nodes_max", "inv_uipage_kb", "inv_uipage_kb_max",
	"field_chunks", "r_raw_chunks", "r_frame_atlases", "r_frame_commands", "r_static_tails", "r_chunk_rects", "r_blocks",
	"bag_rows", "use_rows", "journal_rows"]
## The heartbeat's busiest sections ("name:ms_per_s") and details
## ("name:ms_per_s*calls_per_s"): 523.1728's recovered report kept neither,
## so a 74% over-33 ms run could not be attributed (phone 2026-12-12).
## Exported as [name, ms per second(, calls per second)] rows.
const TOPS := ["cpu_top", "detail_top"]
const TOP_ROWS: int = 8

## Critical-effect counters of the world heartbeat (world.critical_fields):
## the export kept only METRICS, so 523.1380's report carried none of them
## although the build measured them (phone report 2026-12-08).
const CRITICAL := ["crit_n", "crit_fx", "crit_undrawn", "crit_off", "crit_blank", "crit_covered", "crit_probe"]
const CRITICAL_ROWS: int = 4
## UI trace counters kept per exported hitch row (window/button annotations).
const UI_TRACE_KEYS: int = 16
const CRITICAL_SPRITES: int = 4
static var _latest_metrics: Dictionary = {}
static var _latest_critical: Dictionary = {}
static var _over_50ms: int = 0
## Why the previous run ended (previous_exit.gd), gathered once per process.
static var _previous_exit: Dictionary = {}
## Test hook: sample on every platform.
static var force: bool = false
var _directory: String = DIRECTORY
var _session: String
var _started_unix: int
var _start_clock: Dictionary = {}
var _last_checkpoint_msec: int = -PAUSE_MIN_MSEC
var _worker: Thread
var _finished: bool = false

## Use the hitch recorder's exact previous and current timestamps. The
## report-only threshold does not affect that script or its bake keys.
static func observe_frame_elapsed(usec: int) -> void:
	if usec > 50000: _over_50ms += 1

static func ensure(tree: SceneTree) -> void:
	if not OS.has_feature("android") or tree == null: return
	_attach.call_deferred(tree.root)

static func _attach(root: Window) -> void:
	if not is_instance_valid(root) or root.has_node(NodePath(NODE_NAME)): return
	var session: Node = load("res://scripts/boot/performance_report_session.gd").new()
	session.name = NODE_NAME
	root.add_child(session)

static func sample(fields: Dictionary, memory: String) -> void:
	if not OS.has_feature("android") and not force: return
	var critical: Dictionary = {}
	for key: String in CRITICAL:
		var number: Variant = fields.get(key)
		if number is int or number is float: critical[key] = number
	if fields.get("crit_warm") is String: critical["crit_warm"] = fields.crit_warm
	if fields.get("crit_rows") is Array: critical["rows"] = (fields.crit_rows as Array).slice(0, CRITICAL_ROWS)
	_latest_critical = critical
	var result: Dictionary = {"at_usec":HITCH.now()}
	for key: String in METRICS:
		var value: Variant = fields.get(key)
		if value is int or value is float: result[key] = value
	for key: String in TOPS:
		if fields.get(key) is String and not (fields[key] as String).is_empty(): result[key] = (fields[key] as String).left(1024)
	for item: String in memory.split(" ", false):
		var pair: PackedStringArray = item.split("=", false, 1)
		if pair.size() == 2 and pair[0] in MEMORY and pair[1].is_valid_int():
			result[pair[0]] = int(pair[1])
	_latest_metrics = result

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start_clock = _sample_clock()
	_started_unix = int(int(_start_clock.realtime_usec) / 1000000)
	var stamp: String = Time.get_datetime_string_from_unix_time(_started_unix).replace(":", "")
	_session = stamp + "Z-" + Crypto.new().generate_random_bytes(12).hex_encode()
	# Loading can begin before the first world probe. Start also restores the
	# legacy previous hitch record exactly once per process.
	HITCH.start()
	_previous_exit = PREVIOUS_EXIT.collect()
	get_tree().root.close_requested.connect(_on_close_request)
	get_tree().root.go_back_requested.connect(_on_back_request)
	_checkpoint(true)
	var timer := Timer.new()
	timer.wait_time = CHECKPOINT_SECONDS
	timer.timeout.connect(_checkpoint)
	add_child(timer)
	timer.start()

func _notification(what: int) -> void:
	if _session.is_empty() or _finished: return
	if what == NOTIFICATION_APPLICATION_PAUSED and Time.get_ticks_msec() - _last_checkpoint_msec >= PAUSE_MIN_MSEC:
		_checkpoint()

func _on_close_request() -> void:
	if get_tree().auto_accept_quit: _finish()

func _on_back_request() -> void:
	if get_tree().quit_on_go_back: _finish()

func _exit_tree() -> void:
	var window: Window = get_tree().root
	if window.close_requested.is_connected(_on_close_request): window.close_requested.disconnect(_on_close_request)
	if window.go_back_requested.is_connected(_on_back_request): window.go_back_requested.disconnect(_on_back_request)
	_finish()

func _snapshot(state: String) -> Dictionary:
	var captured: Dictionary = _sample_clock()
	var hitch: Dictionary = HITCH.summary()
	hitch["bands"] = BANDS.band_summary()
	hitch["causes"] = BANDS.cause_summary()
	hitch["draws"] = DRAWS.summary()
	hitch["over_50ms"] = _over_50ms
	return {"schema":1, "session":_session, "started_unix_utc":_started_unix,
		"captured_unix_utc":int(int(captured.realtime_usec) / 1000000), "capture":state,
		"pid":OS.get_process_id(), "clock_sync":{"start":_start_clock,"capture":captured},
		"hitch_log":hitch, "last_sample":_latest_metrics.duplicate(), "boot":_boot_summary(),
		"critical":_latest_critical.duplicate(true), "previous_exit":_previous_exit.duplicate(true),
		"move_stops":MOVE_STOPS.summary(), "memory":MEMORY_MAP.summary(), "ui_actions":UI_ACTIONS.summary(), "boot_guard":BOOT_GUARD.summary()}

static func _boot_summary() -> Dictionary:
	var boot: Dictionary = BOOT_LOG.summary()
	boot["adopt"] = SEED_ADOPTION.summary()
	return boot

## Bracket a system realtime read in the same monotonic clock as frame
## boundaries. Called only at report capture, not once per frame. Width is
## exported so an offline tool can reject a preempted or shifted sample.
static func _sample_clock() -> Dictionary:
	var before: int = HITCH.now()
	var realtime: int = roundi(Time.get_unix_time_from_system()*1000000.0)
	var after: int = HITCH.now()
	return {"ticks_before_usec":before,"realtime_usec":realtime,"ticks_after_usec":after}

func _checkpoint(recover: bool = false) -> void:
	if _finished: return
	if _worker != null:
		if _worker.is_alive(): return
		_worker.wait_to_finish()
	_worker = Thread.new()
	var snapshot: Dictionary = _snapshot("checkpoint")
	if _worker.start(_checkpoint_job.bind(_directory, snapshot, recover), Thread.PRIORITY_LOW) == OK:
		_last_checkpoint_msec = Time.get_ticks_msec()
	else:
		_worker = null

func _finish() -> void:
	if _finished or _session.is_empty(): return
	_finished = true
	if _worker != null:
		_worker.wait_to_finish()
		_worker = null
	var report: Dictionary = clean_snapshot(_snapshot("regular_exit"))
	var exported: bool = false
	if write_private(_directory, report):
		exported = _publish_checkpoint(_directory, report)
	print("TWILIGHT_PERFORMANCE_REPORT ", "downloads" if exported else "export_failed", " session=", _session)

static func _checkpoint_job(directory: String, snapshot: Dictionary, recover: bool) -> void:
	write_private(directory, clean_snapshot(snapshot))
	if recover:
		# Recovery never publishes this run's live checkpoint.
		var history: Dictionary = snapshot.previous_exit.duplicate()
		history["observer_session"] = snapshot.session
		history["observed_unix_utc"] = snapshot.started_unix_utc
		recover_reports(directory, str(snapshot.session), _publish_checkpoint, history)

static func valid_session(value: String) -> bool:
	if value.length() != 43: return false
	if value[4] != "-" or value[7] != "-" or value[10] != "T" or value[17] != "Z" or value[18] != "-": return false
	for i: int in range(value.length()):
		if i in [4, 7, 10, 17, 18]: continue
		var ch: String = value[i]
		if not ch in ("0123456789" if i < 19 else "0123456789abcdef"): return false
	return true

static func _file_name(session: String) -> String:
	return PREFIX + session + ".json"

static func write_private(directory: String, report: Dictionary) -> bool:
	var session: String = str(report.get("session", ""))
	if not valid_session(session): return false
	var bytes: PackedByteArray = JSON.stringify(report).to_utf8_buffer()
	if bytes.size() > MAX_REPORT_BYTES and report.get("hitch_log") is Dictionary and report.hitch_log.get("draws") is Dictionary and DRAWS.shorten(report.hitch_log.draws):
		bytes = JSON.stringify(report).to_utf8_buffer()
	if bytes.size() > MAX_REPORT_BYTES and report.get("hitch_log") is Dictionary and report.hitch_log.erase("draws"):
		# The rest of the report is worth more than its newest part.
		bytes = JSON.stringify(report).to_utf8_buffer()
	if bytes.size() > MAX_REPORT_BYTES: return false
	if DirAccess.make_dir_recursive_absolute(directory) != OK: return false
	var path: String = directory.path_join(_file_name(session))
	var file := FileAccess.open(path + ".part", FileAccess.WRITE)
	if file == null: return false
	file.store_buffer(bytes)
	var ok: bool = file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(path + ".part", path) == OK

static func recover_reports(directory: String, active: String, publisher: Callable, history: Dictionary = {}) -> void:
	var observed := _recovery_history(history) if str(history.get("observer_session", "")) == active else {}
	var names: PackedStringArray = DirAccess.get_files_at(directory)
	names.sort()
	names.reverse()
	var retained: int = 0
	for name_value: String in names:
		var is_partial: bool = name_value.ends_with(".part")
		var name_without_partial: String = name_value.trim_suffix(".part")
		if not name_without_partial.begins_with(PREFIX) or not name_without_partial.ends_with(".json"): continue
		var session: String = name_without_partial.trim_prefix(PREFIX).trim_suffix(".json")
		if not valid_session(session) or session == active: continue
		var path: String = directory.path_join(name_value)
		if is_partial:
			DirAccess.remove_absolute(path)
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() > MAX_REPORT_BYTES:
			DirAccess.remove_absolute(path)
			continue
		var saved: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if not saved is Dictionary or saved.get("schema") != 1 or saved.get("session") != session:
			DirAccess.remove_absolute(path)
			continue
		var report: Dictionary = clean_snapshot(saved)
		if retained >= MAX_PRIVATE_REPORTS - 1:
			DirAccess.remove_absolute(path)
			continue
		if report.capture == "checkpoint": report.capture = "recovered_checkpoint"
		if report.capture == "recovered_checkpoint" and not observed.is_empty() and not report.has("recovery_exit_history"):
			report["recovery_exit_history"] = observed
			# Keep the first observer's bounded history across a failed public export.
			write_private(directory, report)
		if not bool(publisher.call(directory, report)):
			retained += 1

static func _publish_checkpoint(directory: String, report: Dictionary) -> bool:
	var filename: String = _file_name(report.session)
	if not DOWNLOADS.publish(filename, JSON.stringify(report, "\t")): return false
	DirAccess.remove_absolute(directory.path_join(filename))
	return true

## The public file only contains allowlisted performance fields. Reapply this
## projection to recovered files before using a shared-storage destination.
static func clean_snapshot(snapshot: Dictionary) -> Dictionary:
	var raw_log: Variant = snapshot.get("hitch_log", {})
	var raw_sample: Variant = snapshot.get("last_sample", {})
	var capture: String = str(snapshot.get("capture", "checkpoint"))
	var result: Dictionary = {"schema":1, "session":str(snapshot.get("session", "")),
		"started_unix_utc":_number(snapshot.get("started_unix_utc")),
		"captured_unix_utc":_number(snapshot.get("captured_unix_utc")),
		"capture":capture if capture in ["regular_exit", "recovered_checkpoint"] else "checkpoint",
		"hitch_log":{}, "last_sample":{}}
	if _number(snapshot.get("pid")) > 0: result["pid"] = int(snapshot.pid)
	if result.capture == "recovered_checkpoint":
		var history := _recovery_history(snapshot.get("recovery_exit_history"))
		if not history.is_empty(): result["recovery_exit_history"] = history
	var clock: Variant = snapshot.get("clock_sync")
	if clock is Dictionary:
		var first: Dictionary = _clean_clock(clock.get("start"))
		var last: Dictionary = _clean_clock(clock.get("capture"))
		if not first.is_empty() and not last.is_empty() and first.ticks_after_usec<=last.ticks_before_usec:
			result["clock_sync"] = {"start":first,"capture":last}
	var boot: Dictionary = _boot(snapshot.get("boot"))
	if not boot.is_empty(): result["boot"] = boot
	var critical: Dictionary = _critical(snapshot.get("critical"))
	if not critical.is_empty(): result["critical"] = critical
	var stops: Dictionary = MOVE_STOPS.clean(snapshot.get("move_stops"))
	if not stops.is_empty(): result["move_stops"] = stops
	var memory: Dictionary = MEMORY_MAP.clean(snapshot.get("memory"))
	if not memory.is_empty(): result["memory"] = memory
	var actions: Array = _rows(snapshot.get("ui_actions"), UI_ACTIONS.REPORT_ROWS, 4)
	if not actions.is_empty(): result["ui_actions"] = actions
	var guard: Dictionary = BOOT_GUARD.clean(snapshot.get("boot_guard"))
	if not guard.is_empty(): result["boot_guard"] = guard
	var previous: Dictionary = _previous(snapshot.get("previous_exit"))
	if not previous.is_empty(): result["previous_exit"] = previous
	if raw_sample is Dictionary:
		for key: String in METRICS + MEMORY + ["at_usec"]:
			if raw_sample.has(key): result.last_sample[key] = _number(raw_sample[key])
		for key: String in TOPS:
			var rows: Array = top_rows(raw_sample.get(key))
			if not rows.is_empty(): result.last_sample[key] = rows
	if not raw_log is Dictionary: return result
	var log: Dictionary = _numbers(raw_log, ["schema", "frames", "hitches", "threshold_ms", "over_16ms", "over_16667us", "over_33ms", "over_50ms", "at_least_4s"])
	log["build"] = _build(raw_log.get("build"))
	var worst: Array = []
	var entries: Variant = raw_log.get("worst", [])
	if entries is Array:
		for entry: Variant in entries.slice(0, HITCH.KEEP):
			if entry is Dictionary: worst.append(_hitch(entry))
	log["worst"] = worst
	var bands: Variant=raw_log.get("budget_examples")
	if bands is Array and bands.size()==2:
		var clean: Array=[[],[]]
		for index: int in 2:
			if not bands[index] is Array:continue
			for sample: Variant in bands[index].slice(0,HITCH.BUDGET_KEEP):
				if not sample is Dictionary:continue
				var row: Dictionary=_numbers(sample,["frame","total_usec","section_usec","unattributed_usec","detail_usec"])
				var us: int=int(row.get("total_usec",0))
				if us<=16000 or us>=HITCH.THRESHOLD_USEC or int(us>33000)!=index:continue
				for key: String in ["map","section","detail"]:row[key]=_label(sample.get(key))
				clean[index].append(row)
		log["budget_examples"]=clean
	var totals: Array = _bands(raw_log.get("bands"))
	if not totals.is_empty(): log["bands"] = totals
	var causes: Dictionary = _causes(raw_log.get("causes"))
	if not causes.is_empty(): log["causes"] = causes
	var draws: Dictionary = DRAWS.clean(raw_log.get("draws"), _label, _number)
	if not draws.is_empty(): log["draws"] = draws
	result.hitch_log = log
	return result

## Longest draw-to-callback stalls and page fault windows (cause_summary()).
static func _causes(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var result: Dictionary = {"stalls":[], "faults":[]}
	if value.get("stalls") is Array:
		for entry: Variant in (value.stalls as Array).slice(0, BANDS.STALL_KEEP):
			if not entry is Dictionary: continue
			var row: Dictionary = _numbers(entry, ["at_s", "usec", "swap_usec", "input_usec", "events", "event_usec"])
			for key: String in ["event", "screen"]: row[key] = _label(entry.get(key))
			result.stalls.append(row)
	if value.get("faults") is Array:
		for entry: Variant in (value.faults as Array).slice(0, BANDS.FAULT_STEPS.size()):
			if entry is Array and entry.size() == 6: result.faults.append((entry as Array).map(_number))
	return result

## Session totals of slow frames (frame_hitch_bands.band_summary()): numbers and
## operation names that pass _label; anything else is dropped.
static func _bands(value: Variant) -> Array:
	var result: Array = []
	if not value is Array: return result
	for band: Variant in (value as Array).slice(0, BANDS.BANDS_USEC.size()):
		if not band is Dictionary: continue
		var row: Dictionary = _numbers(band, ["over_usec", "frames", "usec", "unattributed_usec"])
		var phases: Variant = band.get("phases")
		if phases is Array and phases.size() == BANDS.PHASES.size():
			row["phases"] = {}
			for position: int in phases.size(): row.phases[BANDS.PHASES[position]] = _number(phases[position])
		# A recovered file holds the names already.
		elif phases is Dictionary: row["phases"] = _numbers(phases, BANDS.PHASES)
		for kind: String in ["sections", "details"]:
			var entries: Variant = band.get(kind)
			if not entries is Array: continue
			row[kind] = []
			for entry: Variant in (entries as Array).slice(0, BANDS.BAND_ROWS):
				if not entry is Array or entry.size() != 4: continue
				var label: String = _label(entry[0])
				if not label.is_empty(): row[kind].append([label, _number(entry[1]), _number(entry[2]), _number(entry[3])])
		result.append(row)
	return result

## Boot stage summary (boot_progress_log.summary()): stage and bake names
## that pass _label, millisecond and count numbers; anything else dropped.
static func _boot(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var out: Dictionary = _numbers(value, ["cache_hits", "cache_misses", "last_end_msec"])
	var slowest: Array = []
	var rows: Variant = value.get("slowest")
	if rows is Array:
		for row: Variant in (rows as Array).slice(0, BOOT_LOG.SUMMARY_SLOWEST):
			if not row is Array or row.size() != 3: continue
			var stage: String = _label(row[0])
			var parent: String = _label(row[2])
			if stage.is_empty() or parent.is_empty() or not (row[1] is int or row[1] is float): continue
			slowest.append([stage, int(_number(row[1])), parent])
	out["slowest"] = slowest
	var missed: Array = []
	rows = value.get("missed")
	if rows is Array:
		for row: Variant in (rows as Array).slice(0, BOOT_LOG.SUMMARY_MISSED):
			if not row is Array or row.size() != 2: continue
			var name: String = _label(row[0])
			var reason: String = _label(row[1])
			if not name.is_empty() and not reason.is_empty(): missed.append([name, reason])
	out["missed"] = missed
	# Boot memory: peak VmRSS / static with the stage open when seen, last
	# VmHWM, lowest available memory, and the largest VmRSS rises by stage.
	var memory: Variant = value.get("memory")
	if memory is Dictionary:
		var clean: Dictionary = _numbers(memory, ["rss_peak_kb", "rss_last_kb", "hwm_kb", "static_peak_kb", "available_kb_min", "memavailable_kb_min"])
		for key: String in ["rss_peak_stage", "static_peak_stage"]:
			var stage_name: String = _label(memory.get(key))
			if not stage_name.is_empty(): clean[key] = stage_name
		if not clean.is_empty(): out["memory"] = clean
	var growth: Array = []
	rows = value.get("rss_growth")
	if rows is Array:
		for row: Variant in (rows as Array).slice(0, BOOT_LOG.SUMMARY_GROWTH):
			if not row is Array or row.size() != 2: continue
			var stage_name: String = _label(row[0])
			if stage_name.is_empty() or not (row[1] is int or row[1] is float): continue
			growth.append([stage_name, int(_number(row[1]))])
	if not growth.is_empty(): out["rss_growth"] = growth
	# The same rises split into RssAnon / RssFile parts, with the worker-thread
	# stages open at those samples ([stage, rss, anon, file, [workers]]).
	var detail: Array = []
	rows = value.get("rss_detail")
	if rows is Array:
		for row: Variant in (rows as Array).slice(0, BOOT_LOG.SUMMARY_GROWTH):
			if not row is Array or row.size() != 5 or not row[4] is Array: continue
			var stage_name: String = _label(row[0])
			if stage_name.is_empty() or not (row[1] is int or row[1] is float) or not (row[2] is int or row[2] is float) or not (row[3] is int or row[3] is float): continue
			var workers: Array = []
			for worker: Variant in (row[4] as Array).slice(0, 4):
				var worker_name: String = _label(worker)
				if not worker_name.is_empty(): workers.append(worker_name)
			detail.append([stage_name, int(_number(row[1])), int(_number(row[2])), int(_number(row[3])), workers])
	if not detail.is_empty(): out["rss_detail"] = detail
	# loading_tables_check passes: archive open (SHA unless reused) vs table loop.
	var checks: Array = []
	rows = value.get("tables_check")
	if rows is Array:
		for row: Variant in (rows as Array).slice(0, 4):
			if not row is Dictionary: continue
			var clean_row: Dictionary = _numbers(row, BOOT_LOG.TABLES_CHECK_FIELDS)
			clean_row["archive_reused"] = row.get("archive_reused") == true
			checks.append(clean_row)
	if not checks.is_empty(): out["tables_check"] = checks
	# Whole-pack seed adoption after boot (current523_seed_adoption.gd).
	var adopt: Variant = value.get("adopt")
	if adopt is Dictionary:
		var keys: Array = ["seeds", "local", "queued", "by_cache"]
		keys.append_array(Array(SEED_ADOPTION.REASONS))
		var counts: Dictionary = _numbers(adopt, keys)
		if not counts.is_empty(): out["adopt"] = counts
	return out

static func _clean_clock(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	for key: String in ["ticks_before_usec","realtime_usec","ticks_after_usec"]:
		var raw: Variant = value.get(key)
		if not (raw is int or (raw is float and is_finite(raw))): return {}
	var out: Dictionary = _numbers(value,["ticks_before_usec","realtime_usec","ticks_after_usec"])
	if out.size()!=3 or out.ticks_before_usec<0 or out.ticks_after_usec<out.ticks_before_usec \
		or out.ticks_after_usec-out.ticks_before_usec>1000000 or out.realtime_usec<946684800000000 or out.realtime_usec>9007199254740991:
		return {}
	for v: Variant in out.values():
		if float(v)!=floor(float(v)): return {}
	return out

static func _hitch(entry: Dictionary) -> Dictionary:
	var result: Dictionary = _numbers(entry, ["ms", "at_s", "frame"])
	result["map"] = _label(entry.get("map"))
	result["sections"] = _rows(entry.get("sections"), 6, 2)
	result["details"] = _rows(entry.get("details"), 12, 4)
	result["build"] = _build(entry.get("build"))
	var diagnostics: Variant = entry.get("diagnostics")
	if diagnostics is Dictionary:
		var diag: Dictionary = _numbers(diagnostics, ["logger_usec"])
		for row: Array in [
			["record_snapshot", ["sampled_usec", "static_memory_bytes", "objects", "nodes"]],
			["draw_callbacks", ["probe_usec", "next_probe_usec", "pre_usec", "post_usec", "pre_count", "post_count"]],
			["process_tail", ["usec", "count", "tail_to_pre_usec"]],
			["next_scene_dispatch", ["dispatch_usec", "process_usec", "post_to_dispatch_usec", "dispatch_to_probe_usec", "process_to_probe_usec"]],
			["physics", ["steps", "usec", "max_step_usec", "sections_usec"]],
			["lifecycle", ["first_usec", "last_usec", "paused_start", "paused_end", "focused_start", "focused_end"]],
		]:
			var source: Variant = diagnostics.get(row[0])
			if not source is Dictionary: continue
			var part: Dictionary = _numbers(source, row[1])
			for key: String in ["status", "delivery", "signal"]:
				if source.has(key): part[key] = _label(source[key])
			var wall: Variant = source.get("wall_usec")
			if wall is Dictionary:
				part["wall_usec"] = _numbers(wall, ["probe_to_pre", "pre_to_post", "post_to_probe", "probe_to_tail", "tail_to_probe"])
			var events: Variant = source.get("counts_pause_resume_out_in")
			if (events is Array or events is PackedInt64Array) and events.size() == 4:
				part["counts_pause_resume_out_in"] = [_number(events[0]), _number(events[1]), _number(events[2]), _number(events[3])]
			diag[row[0]] = part
		diag["detail_spans"] = _rows(diagnostics.get("detail_spans"), 6, 3)
		result["diagnostics"] = diag
	# Which window or button the slow frame was in (source_action_timing:
	# "ui.trace.<window|button>.<n>.<screen>.<action>.<at_us|duration_us>",
	# renewal_hud "ui.trace.open.<section>"). 523.1870's 7.2 s frame at
	# t=2047 s named only record reads and page decodes, not the window.
	var counters: Variant = entry.get("counters")
	if counters is Dictionary:
		var trace: Dictionary = {}
		for key: Variant in counters:
			if trace.size() >= UI_TRACE_KEYS: break
			if not key is String or not (key as String).begins_with("ui.trace."): continue
			var label: String = _label((key as String).trim_prefix("ui.trace."))
			if not label.is_empty(): trace[label] = _number(counters[key])
		if not trace.is_empty(): result["ui_trace"] = trace
	var spawn: Variant = entry.get("slow_spawn")
	if spawn is Dictionary:
		var detail: Dictionary = _numbers(spawn, ["usec", "npc", "sprite", "start_offset_usec"])
		detail["accepted"] = spawn.get("accepted") == true
		var phases: Variant = spawn.get("phases_usec")
		if phases is Dictionary:
			var clean: Dictionary = {}
			for key: Variant in phases.keys().slice(0, 12):
				var label: String = _label(key)
				if not label.is_empty(): clean[label] = _number(phases[key])
			detail["phases_usec"] = clean
		result["slow_spawn"] = detail
	return result

static func _rows(value: Variant, limit: int, width: int) -> Array:
	var result: Array = []
	if not value is Array: return result
	for row: Variant in value.slice(0, limit):
		if not row is Array or row.size() < width: continue
		var label: String = _label(row[0])
		if label.is_empty(): continue
		var clean: Array = [label]
		for i: int in range(1, width): clean.append(_number(row[i]))
		result.append(clean)
	return result

static func _build(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	return {"version_name":_label(value.get("version_name")), "commit":_label(value.get("commit"))}

## Live samples use booleans. A saved report contains 0 or 1, which the JSON
## reader returns as floats when a later launch recovers the report.
static func _critical_flag(value: Variant) -> int:
	if value is bool: return int(value)
	if value is int or value is float: return int(value == 1)
	return 0

## Critical-effect counters and the screen samples (critical_screen_probe):
## verdict, changed/area pixels and each sprite's draw path, numbers and
## ASCII labels only.
static func _critical(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var out: Dictionary = _numbers(value, CRITICAL)
	if value.has("crit_warm"): out["crit_warm"] = _label(value.crit_warm)
	var rows: Array = []
	if value.get("rows") is Array:
		for row: Variant in (value.rows as Array).slice(0, CRITICAL_ROWS):
			if not row is Dictionary: continue
			var clean: Dictionary = _numbers(row, ["sprite", "changed", "control_changed", "area", "first_drawn_frame", "world_changed", "world_control_changed", "world_area"])
			for key: String in ["verdict", "consumer", "renderer"]: clean[key] = _label(row.get(key))
			clean["adapter"] = PREVIOUS_EXIT.ascii(row.get("adapter"), 80)
			for key: String in ["cooked", "render_scale"]: clean[key] = _critical_flag(row.get(key))
			var sprites: Array = []
			if row.get("sprites") is Array:
				for sprite: Variant in (row.sprites as Array).slice(0, CRITICAL_SPRITES):
					if not sprite is Dictionary: continue
					var one: Dictionary = _numbers(sprite, ["z", "layer", "vis", "light_mask", "clip"])
					for key: String in ["material", "texture"]: one[key] = _label(sprite.get(key))
					for key: String in ["z_rel", "top_level", "root_draws", "scaled_draws", "back_buffer", "region"]: one[key] = _critical_flag(sprite.get(key))
					one["a"] = _number(sprite.get("a"))
					sprites.append(one)
			clean["sprites"] = sprites
			rows.append(clean)
	if not rows.is_empty(): out["rows"] = rows
	return out

## Project OS rows identically for observations made at startup and at recovery.
static func _android_history(value: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var exits: Array = []
	if value.get("android_exits") is Array:
		for row: Variant in (value.android_exits as Array).slice(0, PREVIOUS_EXIT.MAX_REASONS):
			if not row is Dictionary: continue
			var clean: Dictionary = _numbers(row, ["reason", "timestamp_ms", "pss_kb", "rss_kb", "importance", "status", "pid"])
			for key: String in ["reason_name", "importance_name"]: clean[key] = _label(row.get(key))
			var process: Variant = row.get("process_name")
			if process is String and not _label(process.replace(":", ".")).is_empty():
				clean["process_name"] = process
			clean["description"] = PREVIOUS_EXIT.ascii(row.get("description"), 160)
			exits.append(clean)
	out["android_exits"] = exits
	out["android_exits_status"] = _label(value.get("android_exits_status"))
	if value.get("android_exits_counts") is Dictionary:
		var counts := _numbers(value.android_exits_counts, ["returned", "array_size", "converted"])
		counts["reported"] = exits.size()
		out["android_exits_counts"] = counts
	return out

## Rows queried by a later process can describe several different sessions.
static func _recovery_history(value: Variant) -> Dictionary:
	if not value is Dictionary or not value.get("android_exits_counts") is Dictionary: return {}
	if not valid_session(str(value.get("observer_session", ""))) or _number(value.get("observed_unix_utc")) <= 0: return {}
	var out := _android_history(value)
	out["observer_session"] = value.observer_session
	out["observed_unix_utc"] = _number(value.observed_unix_utc)
	out["attribution"] = "unverified"
	return out

static func _previous(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var out := _android_history(value)
	var tail: Array = []
	if value.get("previous_log_tail") is Array:
		for line: Variant in (value.previous_log_tail as Array).slice(-PREVIOUS_EXIT.TAIL_LINES):
			tail.append(PREVIOUS_EXIT.ascii(line, PREVIOUS_EXIT.LINE_CHARS))
	out["previous_log_tail"] = tail
	var errors: Array = []
	if value.get("errors") is Array:
		for line: Variant in (value.errors as Array).slice(-PREVIOUS_EXIT.ERROR_LINES):
			errors.append(PREVIOUS_EXIT.ascii(line, PREVIOUS_EXIT.ERROR_CHARS))
	out["errors"] = errors
	# Which run those lines are from (error_logger.gd).
	var run: Variant = value.get("errors_run")
	if run is Dictionary and not run.is_empty():
		out["errors_run"] = _build(run).merged(_numbers(run, ["started_unix_utc", "lines"]))
	out["previous_unfinished"] = _label(value.get("previous_unfinished"))
	return out

## "a:3,b.c:2*40" -> [["a",3],["b.c",2,40]]; rows whose name or numbers
## do not pass the allowlist are dropped.
static func top_rows(value: Variant) -> Array:
	var rows: Array = []
	if not value is String: return rows
	for item: String in (value as String).split(",", false):
		if rows.size() >= TOP_ROWS: break
		var pair: PackedStringArray = item.rsplit(":", false, 1)
		if pair.size() != 2 or _label(pair[0]).is_empty(): continue
		var numbers: PackedStringArray = pair[1].split("*", false)
		if numbers.is_empty() or numbers.size() > 2: continue
		var row: Array = [pair[0]]
		for number: String in numbers:
			if not number.is_valid_int(): row = []; break
			row.append(int(number))
		if not row.is_empty(): rows.append(row)
	return rows

static func _label(value: Variant) -> String:
	if not value is String or value.length() > 48: return ""
	for i: int in range(value.length()):
		if not value[i] in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-": return ""
	return value

static func _numbers(source: Dictionary, keys: Array) -> Dictionary:
	var result: Dictionary = {}
	for key: String in keys:
		if source.has(key): result[key] = _number(source[key])
	return result

static func _number(value: Variant) -> Variant:
	if value is int or (value is float and is_finite(value)): return value
	return 0
