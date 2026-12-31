extends RefCounted
## Small, kill-safe boot progress record (Android "정리 중" investigation).
##
## Each event is one short `key=value` line appended to user://boot_progress.log
## and flushed at once, so after the OS kills the process the last line still
## names the stage that was running (`cur=`) and the memory seen at that
## boundary. The same line is printed with PREFIX for logcat / headless logs.
##
## Files (all in user://, i.e. on Android the app's own data dir
## /data/data/<package>/files, or the editor's app_userdata dir):
##   boot_progress.log       this run
##   boot_progress.over.log  earlier part of this run once the cap was reached
##   boot_progress.prev.log  the previous run (moved aside when a run starts)
## Each file stays under CAP_BYTES. Nothing is buffered beyond one line.
##
## The recorder never stops boot: a file that cannot be opened or written only
## turns file output off (print output continues). It holds no game data.
## Static only; no autoload, no node, safe to call from any script.

const PREFIX := "BOOT_PROGRESS "
const FILE_NAME := "boot_progress.log"
const OVER_NAME := "boot_progress.over.log"
const PREV_NAME := "boot_progress.prev.log"
const CAP_BYTES: int = 262144
## Coarse row counter step for the big loops (progress() logs every ROW_STEP rows).
const ROW_STEP: int = 5000
## Cache/IO outcome vocabulary. Anything else is recorded as "other".
const REASONS: PackedStringArray = ["hit", "ok", "missing", "no_key", "key_changed", "schema_changed",
	"corrupt", "verify_fail", "write_fail", "open_fail", "rename_fail", "meta_fail", "other"]

static var _mutex: Mutex = Mutex.new()
static var _dir: String = "user://"
static var _cap: int = CAP_BYTES
static var _echo: bool = true
static var _started: bool = false
static var _file: FileAccess = null
static var _file_failed: bool = false
static var _written: int = 0
static var _seq: int = 0
static var _run: String = ""
static var _stack: PackedStringArray = PackedStringArray()
static var _previous_unfinished: String = ""
static var _proc_readable: bool = true
static var _android_needs_exec: bool = false

## Starts a stage; returns the start time for end().
static func begin(stage: String, fields: Dictionary = {}) -> int:
	_mutex.lock()
	_stack.append(_clean(stage))
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		var opened: String = _clean(stage)
		_worker_open[opened] = int(_worker_open.get(opened, 0)) + 1
	_mutex.unlock()
	_emit("begin", stage, fields, true)
	return Time.get_ticks_msec()

## Ends the innermost open stage named `stage` (ms = since begin()).
static func end(stage: String, started_msec: int, fields: Dictionary = {}) -> void:
	_mutex.lock()
	var name: String = _clean(stage)
	if _worker_open.has(name) and OS.get_thread_caller_id() != OS.get_main_thread_id():
		_worker_open[name] = int(_worker_open[name]) - 1
		if int(_worker_open[name]) <= 0: _worker_open.erase(name)
	for position: int in range(_stack.size() - 1, -1, -1):
		if _stack[position] == name:
			_stack.remove_at(position)
			break
	var parent: String = _stack[_stack.size() - 1] if not _stack.is_empty() else "-"
	var elapsed: int = Time.get_ticks_msec() - started_msec
	_note_slow(name, elapsed, parent)
	_mutex.unlock()
	var with_time: Dictionary = fields.duplicate()
	with_time["ms"] = elapsed
	_emit("end", stage, with_time, true)

## A bake lookup outcome: reason "hit" or a miss reason from REASONS.
static func cache(name: String, reason: String, fields: Dictionary = {}) -> void:
	var with_reason: Dictionary = fields.duplicate()
	var normalized: String = normalize_reason(reason)
	with_reason["result"] = "hit" if normalized == "hit" else "miss"
	with_reason["reason"] = normalized
	_mutex.lock()
	if normalized == "hit": _summary_hits += 1
	else:
		_summary_misses += 1
		if _summary_missed.size() < SUMMARY_MISSED: _summary_missed.append([_clean(name), normalized])
	_mutex.unlock()
	_emit("cache", name, with_reason, true)

## A bake write/commit/rename/verify outcome ("ok" or a failure reason).
## Bake store events per bake name this process (every write, commit and
## failed publish of current523_bake_cache.gd reports here). The loading
## screen's table check reuses a first-pass result only while this count is
## unchanged (loading_tables_memo.gd), so it never relies on mtime alone.
static var _io_counts: Dictionary = {}
static func io_count(name: String) -> int:
	_mutex.lock()
	var count: int = int(_io_counts.get(name, 0))
	_mutex.unlock()
	return count

static func io(name: String, op: String, reason: String, fields: Dictionary = {}) -> void:
	_mutex.lock()
	_io_counts[name] = int(_io_counts.get(name, 0)) + 1
	_mutex.unlock()
	var with_reason: Dictionary = fields.duplicate()
	with_reason["op"] = op
	with_reason["reason"] = normalize_reason(reason)
	_emit("io", name, with_reason, true)

## Coarse row counter: records only every ROW_STEP rows (cheap to call per row).
static func progress(stage: String, rows: int, fields: Dictionary = {}) -> void:
	if rows <= 0 or rows % ROW_STEP != 0: return
	var with_rows: Dictionary = fields.duplicate()
	with_rows["rows"] = rows
	_emit("rows", stage, with_rows, true)

## Sequential steps of one long function: ends the previous step (if any)
## and begins `name`; step("") only ends the previous one.
static var _step_name: String = ""
static var _step_started: int = 0
static func step(name: String, fields: Dictionary = {}) -> void:
	if not _step_name.is_empty(): end(_step_name, _step_started)
	_step_name = name
	if not name.is_empty(): _step_started = begin(name, fields)

## In-memory summary of this run for the performance report (the phone
## record had boot hitch frames but not which stages or bake misses made a
## first launch slow). Bounded: the SUMMARY_SLOWEST longest stage ends with
## their enclosing stage, bake lookup hit/miss counts and the first
## SUMMARY_MISSED missed bake names with the miss reason. Names are code
## stage and bake identifiers only; no game data or paths.
const SUMMARY_SLOWEST: int = 24
const SUMMARY_MISSED: int = 40
static var _summary_slowest: Array = []
static var _summary_hits: int = 0
static var _summary_misses: int = 0
static var _summary_missed: Array = []
static var _summary_last_end_msec: int = 0
## Memory over this run (phone report 523.1319: VmHWM 1.43 GB with no stage
## to blame). From the same samples the lines carry: the highest VmRSS and
## static memory with the innermost stage open when each was seen, the last
## VmHWM, and the SUMMARY_GROWTH largest VmRSS rises between consecutive
## samples, each credited to the stage open at the later sample, or with no
## stage open to the gap between the two samples (_growth_label).
const SUMMARY_GROWTH: int = 12
static var _summary_memory: Dictionary = {}
static var _summary_growth: Array = []
static var _last_rss_kb: int = -1
## Diagnostics for the VmRSS rows (523.1884: 334 MB credited to
## shop_cash_bind, which allocates ~21 MB on the desktop harness): per
## credited stage, the anonymous and file-backed parts of the same samples
## (RssAnon / RssFile; a page-in of a mapped file is not an allocation) and
## the worker-thread stages that were open at those samples.
## [stage, rss_kb, anon_kb, file_kb, [open worker stages]]
static var _summary_detail: Array = []
static var _last_anon_kb: int = -1
static var _last_file_kb: int = -1
## Stages begun on a worker thread and not yet ended -> open count.
static var _worker_open: Dictionary = {}
## loading_tables_check passes of this run (at most 4): open / loop timing.
static var _summary_tables: Array = []
## "reused": tables whose first-pass result this pass reused (loading_tables_memo.gd).
const TABLES_CHECK_FIELDS: Array[String] = ["open_ms", "loop_ms", "checked", "reused", "tables", "lookups_est", "slowest_table_ms"]

## One loading_tables_check pass, kept for the performance report.
static func note_tables_check(fields: Dictionary) -> void:
	var row: Dictionary = {"archive_reused": bool(fields.get("archive_reused", false))}
	for key: String in TABLES_CHECK_FIELDS: row[key] = int(fields.get(key, -1))
	_mutex.lock()
	if _summary_tables.size() < 4: _summary_tables.append(row)
	_mutex.unlock()
## Name of the previous memory sample's own event (for gap labels).
static var _last_sample_name: String = "-"

## Caller holds _mutex. Who a VmRSS rise up to this sample is credited to:
## the innermost open stage; with no stage open, the stretch between the two
## samples ("gap-<previous event>--<this event>") rather than this event alone
## (phone report 523.1335 blamed 156-183 MB on definition tables of a few KB
## that were merely the next event after Land entry). A sample taken on a
## worker thread is marked "worker-" since the open stage is the main thread's.
static func _growth_label(event_name: String) -> String:
	var label: String = _stack[_stack.size() - 1] if not _stack.is_empty() else "gap-" + _last_sample_name.left(19) + "--" + event_name.left(19)
	_last_sample_name = event_name
	if OS.get_thread_caller_id() != OS.get_main_thread_id(): label = "worker-" + label
	# The performance report keeps labels of [A-Za-z0-9_.-], at most 48 chars.
	return label.left(48)

## Caller holds _mutex. `memory` is a _memory() string, `stage` the open one.
static func _note_memory(memory: String, stage: String) -> void:
	var values: Dictionary = {}
	for item: String in memory.split(" ", false):
		var pair: PackedStringArray = item.split("=", false, 1)
		if pair.size() == 2 and pair[0] in ["vmrss_kb", "vmhwm_kb", "static_kb", "available_kb", "memavailable_kb", "rssanon_kb", "rssfile_kb"] and pair[1].is_valid_int():
			values[pair[0]] = int(pair[1])
	var rss: int = int(values.get("vmrss_kb", -1))
	if rss > 0:
		if rss > int(_summary_memory.get("rss_peak_kb", 0)):
			_summary_memory["rss_peak_kb"] = rss
			_summary_memory["rss_peak_stage"] = stage
		if _last_rss_kb > 0 and rss > _last_rss_kb:
			_note_growth(stage, rss - _last_rss_kb)
			var anon: int = int(values.get("rssanon_kb", -1))
			var mapped: int = int(values.get("rssfile_kb", -1))
			_note_detail(stage, rss - _last_rss_kb, anon - _last_anon_kb if anon >= 0 and _last_anon_kb >= 0 else 0, mapped - _last_file_kb if mapped >= 0 and _last_file_kb >= 0 else 0)
		_last_rss_kb = rss
		if int(values.get("rssanon_kb", -1)) >= 0: _last_anon_kb = int(values.rssanon_kb)
		if int(values.get("rssfile_kb", -1)) >= 0: _last_file_kb = int(values.rssfile_kb)
		_summary_memory["rss_last_kb"] = rss
	if int(values.get("vmhwm_kb", -1)) > 0: _summary_memory["hwm_kb"] = int(values.vmhwm_kb)
	var static_kb: int = int(values.get("static_kb", -1))
	if static_kb > int(_summary_memory.get("static_peak_kb", 0)):
		_summary_memory["static_peak_kb"] = static_kb
		_summary_memory["static_peak_stage"] = stage
	for key: String in ["available_kb", "memavailable_kb"]:
		var available: int = int(values.get(key, -1))
		if available >= 0 and (not _summary_memory.has(key + "_min") or available < int(_summary_memory[key + "_min"])):
			_summary_memory[key + "_min"] = available

## Caller holds _mutex. One row per stage (summed), largest first, bounded.
static func _note_growth(stage: String, delta_kb: int) -> void:
	for row: Array in _summary_growth:
		if row[0] == stage:
			row[1] = int(row[1]) + delta_kb
			_summary_growth.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
			return
	_summary_growth.append([stage, delta_kb])
	_summary_growth.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	if _summary_growth.size() > SUMMARY_GROWTH: _summary_growth.resize(SUMMARY_GROWTH)

## Caller holds _mutex. Summed per stage like _note_growth, with the worker
## stages open at any of its credited samples (at most 4 names).
static func _note_detail(stage: String, rss_kb: int, anon_kb: int, file_kb: int) -> void:
	var workers: Array = _worker_open.keys()
	workers.sort()
	for row: Array in _summary_detail:
		if row[0] == stage:
			row[1] = int(row[1]) + rss_kb
			row[2] = int(row[2]) + anon_kb
			row[3] = int(row[3]) + file_kb
			for worker: Variant in workers:
				if not (row[4] as Array).has(worker) and (row[4] as Array).size() < 4: (row[4] as Array).append(str(worker).left(48))
			_summary_detail.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
			return
	var names: Array = []
	for worker: Variant in workers.slice(0, 4): names.append(str(worker).left(48))
	_summary_detail.append([stage, rss_kb, anon_kb, file_kb, names])
	_summary_detail.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	if _summary_detail.size() > SUMMARY_GROWTH: _summary_detail.resize(SUMMARY_GROWTH)

## Caller holds _mutex.
static func _note_slow(stage: String, elapsed: int, parent: String) -> void:
	_summary_last_end_msec = Time.get_ticks_msec()
	var count: int = _summary_slowest.size()
	if count >= SUMMARY_SLOWEST and elapsed <= int(_summary_slowest[count - 1][1]): return
	var at: int = count
	while at > 0 and int(_summary_slowest[at - 1][1]) < elapsed: at -= 1
	_summary_slowest.insert(at, [stage, elapsed, parent])
	if _summary_slowest.size() > SUMMARY_SLOWEST: _summary_slowest.resize(SUMMARY_SLOWEST)

static func summary() -> Dictionary:
	_mutex.lock()
	var result: Dictionary = {"slowest":_summary_slowest.duplicate(true), "cache_hits":_summary_hits, "cache_misses":_summary_misses,
		"missed":_summary_missed.duplicate(true), "last_end_msec":_summary_last_end_msec,
		"memory":_summary_memory.duplicate(), "rss_growth":_summary_growth.duplicate(true),
		"rss_detail":_summary_detail.duplicate(true), "tables_check":_summary_tables.duplicate(true)}
	_mutex.unlock()
	return result

## A one-off event (e.g. "boot_done").
static func mark(event: String, fields: Dictionary = {}) -> String:
	return _emit(event, "-", fields, true)

static func normalize_reason(reason: String) -> String:
	return reason if REASONS.has(reason) else "other"

## Innermost running stage ("" when none).
static func current_stage() -> String:
	_mutex.lock()
	var name: String = _stack[_stack.size() - 1] if not _stack.is_empty() else ""
	_mutex.unlock()
	return name

## The stage the previous run was inside when its record stopped ("" when it
## had none open, e.g. it finished booting or there is no previous record).
static func previous_unfinished() -> String:
	_mutex.lock()
	_start()
	var value: String = _previous_unfinished
	_mutex.unlock()
	return value

## Fields of the previous run's last complete record line ({} when none).
## Gameplay writes an "alive" line every few seconds and one per touch
## (frame_hitch_probe.gd), so after the app is closed by the system this is
## what it was doing and how much memory it held just before.
static func previous_last_fields() -> Dictionary:
	_mutex.lock()
	_start()
	_mutex.unlock()
	var file := FileAccess.open(_dir.path_join(PREV_NAME), FileAccess.READ)
	if file == null: return {}
	var length: int = file.get_length()
	var start: int = maxi(0, length - 4096)
	file.seek(start)
	var tail: String = file.get_buffer(length - start).get_string_from_utf8()
	file.close()
	var lines: PackedStringArray = tail.split("\n", false)
	var last: Dictionary = {}
	for position: int in range(lines.size() - 1, -1, -1):
		var fields: Dictionary = parse_line(lines[position])
		if not fields.has("ev") or not fields.has("t"): continue
		if last.is_empty(): last = fields
		# The memory breakdown comes from the latest heartbeat at or before it.
		if fields.ev == "alive":
			for key: String in fields:
				if key.begins_with("sp2_") or key.begins_with("r_") or key in ["nodes", "resources", "tables", "tex_kb", "objects", "actors", "field_chunks", "fps", "frame_ms", "cpu_top", "detail_top", "max_fps", "cook_mb", "uipage_mb"]: last["alive_" + key] = fields[key]
			break
	return last

static func parse_line(line: String) -> Dictionary:
	var fields: Dictionary = {}
	for part: String in line.split(" ", false):
		var at: int = part.find("=")
		if at > 0: fields[part.left(at)] = part.substr(at + 1)
	return fields

## One loading-screen line for previous_last_fields(), or "".
static func previous_end_line() -> String:
	var fields: Dictionary = previous_last_fields()
	if fields.is_empty(): return ""
	var event: String = str(fields.get("ev", "-"))
	var what: String
	match event:
		"alive": what = "게임 중(%s)" % str(fields.get("map", "-"))
		"touch": what = "터치 %s" % str(fields.get("at", "-"))
		"begin": what = "시작 %s" % str(fields.get("stage", "-"))
		"end": what = "완료 %s" % str(fields.get("stage", "-"))
		_: what = event if str(fields.get("stage", "-")) == "-" else event + " " + str(fields.stage)
	var line: String = "지난 실행 마지막 기록 %d초: %s" % [int(fields.get("t", "0")) / 1000, what]
	var rss: int = int(fields.get("vmrss_kb", "-1"))
	if rss > 0: line += " · 앱 메모리 %dMB(최대 %dMB)" % [rss / 1024, int(fields.get("vmhwm_kb", "0")) / 1024]
	else:
		# Android may refuse /proc/self/status; the engine's own count remains.
		var engine: int = int(fields.get("static_kb", "-1"))
		if engine > 0: line += " · 엔진 메모리 %dMB(최대 %dMB)" % [engine / 1024, int(fields.get("static_max_kb", "0")) / 1024]
	if fields.has("alive_fps"):
		line += " · %sfps(상한 %s, 프레임 %sms)" % [fields.alive_fps, fields.get("alive_max_fps", "-"), fields.get("alive_frame_ms", "-")]
		if fields.has("alive_cpu_top"): line += " · CPU 초당 " + str(fields.alive_cpu_top).replace(":", " ").replace(",", "ms, ") + "ms"
		# name:ms_per_second*calls_per_second
		if fields.has("alive_detail_top"): line += " · 세부 초당 " + str(fields.alive_detail_top).replace(":", " ").replace("*", "ms×").replace(",", "회, ") + "회"
	if fields.has("alive_sp2_parsed_mb"):
		line += " · 몬스터 그림 해석 %sMB(%s) · 그림 텍스처 %sMB(%s)" % [fields.alive_sp2_parsed_mb, fields.get("alive_sp2_parsed_n", "-"), fields.get("alive_sp2_texture_mb", "-"), fields.get("alive_sp2_texture_n", "-")]
		var gpu: int = int(fields.get("alive_tex_kb", "-1"))
		if gpu >= 0: line += " · GPU 텍스처 %dMB" % (gpu / 1024)
		line += " · 노드 %s · 리소스 %s · 원본 표 %s" % [fields.get("alive_nodes", "-"), fields.get("alive_resources", "-"), fields.get("alive_tables", "-")]
		if fields.has("alive_objects"): line += " · 객체 %s · 몬스터 %s" % [fields.alive_objects, fields.get("alive_actors", "-")]
		if fields.has("alive_r_raw_chunks"):
			line += " · 지도 조각 %s/명령 %s/아틀라스 %s/정적 %s" % [fields.alive_r_raw_chunks, fields.get("alive_r_frame_commands", "-"), fields.get("alive_r_frame_atlases", "-"), fields.get("alive_r_static_tails", "-")]
			if fields.has("alive_r_blocks"): line += "/덩어리 %s" % fields.alive_r_blocks
		if fields.has("alive_cook_mb"): line += " · 변환 액터 %sMB · UI 페이지 %sMB" % [fields.alive_cook_mb, fields.get("alive_uipage_mb", "-")]
	var available: int = int(fields.get("available_kb", "-1"))
	if available < 0: available = int(fields.get("memavailable_kb", "-1"))
	if available >= 0: line += " · 기기 여유 %dMB" % (available / 1024)
	return line

static func log_path() -> String: return _dir.path_join(FILE_NAME)
static func previous_path() -> String: return _dir.path_join(PREV_NAME)

## Tests only: point the recorder at another directory/cap and start a new run.
static func reset_for_test(directory: String, cap: int = CAP_BYTES, echo: bool = false) -> void:
	_mutex.lock()
	if _file != null: _file.close()
	_file = null
	_dir = directory
	_cap = maxi(cap, 1024)
	_echo = echo
	_started = false
	_file_failed = false
	_written = 0
	_seq = 0
	_stack = PackedStringArray()
	_step_name = ""
	_previous_unfinished = ""
	_summary_slowest = []
	_summary_hits = 0
	_summary_misses = 0
	_summary_missed = []
	_summary_last_end_msec = 0
	_summary_memory = {}
	_summary_growth = []
	_last_rss_kb = -1
	_summary_detail = []
	_last_anon_kb = -1
	_last_file_kb = -1
	_worker_open = {}
	_summary_tables = []
	_last_sample_name = "-"
	_mutex.unlock()

# --- internals ---------------------------------------------------------------

## Told the name of each line that carries memory, after it is stored
## (memory_map_report.gd note_heap, set by the frame probe).
static var memory_listener: Callable = Callable()

static func _emit(event: String, stage: String, fields: Dictionary, memory: bool) -> String:
	_mutex.lock()
	_start()
	_seq += 1
	var parts: PackedStringArray = ["run=" + _run, "seq=" + str(_seq), "t=" + str(Time.get_ticks_msec()),
		"ev=" + _clean(event), "stage=" + _clean(stage)]
	for key: Variant in fields: parts.append(_clean(str(key)) + "=" + _clean(str(fields[key])))
	parts.append("cur=" + (_stack[_stack.size() - 1] if not _stack.is_empty() else "-"))
	var memory_fields: String = _memory() if memory else ""
	if memory:
		parts.append(memory_fields)
		# A stage event names its stage; a one-off event (mark: "alive",
		# "title_shown", "crit_probe", ...) has stage "-" and names itself.
		# Before, every mark was "-", so all rises between two marks (the
		# whole play session's heartbeats included) were summed as
		# "gap-----" (523.1868: 1.26 GB with no name).
		_note_memory(memory_fields, _growth_label(_clean(stage) if stage != "-" and not stage.is_empty() else _clean(event)))
	var line: String = " ".join(parts)
	_store(line)
	_mutex.unlock()
	if _echo: print(PREFIX + line)
	if memory and memory_listener.is_valid(): memory_listener.call(_clean(stage) + "." + _clean(event) if stage != "-" and not stage.is_empty() else _clean(event))
	return memory_fields

## Values never carry spaces, '=' or ':' (keeps lines parseable and keeps the
## CI log scanner's error patterns out of them).
static func _clean(value: String) -> String:
	if value.is_empty(): return "-"
	var result: String = value.replace(" ", "_").replace("\t", "_").replace("\n", "_").replace("\r", "_").replace("=", "-").replace(":", ".")
	# 320, not 120: the eight per-second detail rows (#828) were cut mid-name.
	return result.substr(0, 320)

static func _start() -> void:
	if _started: return
	_started = true
	_run = "%d-%d" % [int(Time.get_unix_time_from_system()), OS.get_process_id()]
	var current: String = _dir.path_join(FILE_NAME)
	if FileAccess.file_exists(current):
		_previous_unfinished = _last_open_stage(current)
		var previous: String = _dir.path_join(PREV_NAME)
		if FileAccess.file_exists(previous): DirAccess.remove_absolute(previous)
		DirAccess.rename_absolute(current, previous)
	var over: String = _dir.path_join(OVER_NAME)
	if FileAccess.file_exists(over): DirAccess.remove_absolute(over)
	_open_new()

static func _open_new() -> void:
	_written = 0
	_file = FileAccess.open(_dir.path_join(FILE_NAME), FileAccess.WRITE)
	if _file == null: _file_failed = true

static func _store(line: String) -> void:
	if _file_failed or _file == null: return
	var size: int = line.to_utf8_buffer().size() + 1
	if _written + size > _cap:
		# Keep the earlier part of this run once, then continue in a fresh file.
		_file.close()
		_file = null
		var current: String = _dir.path_join(FILE_NAME)
		var over: String = _dir.path_join(OVER_NAME)
		if FileAccess.file_exists(over): DirAccess.remove_absolute(over)
		DirAccess.rename_absolute(current, over)
		_open_new()
		if _file == null: return
	_file.store_line(line)
	_file.flush()
	if _file.get_error() != OK:
		_file.close()
		_file = null
		_file_failed = true
		return
	_written += size

## `cur=` of the last complete line of a previous record ("" when none open).
static func _last_open_stage(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return ""
	var length: int = file.get_length()
	var start: int = maxi(0, length - 4096)
	file.seek(start)
	var tail: String = file.get_buffer(length - start).get_string_from_utf8()
	file.close()
	var lines: PackedStringArray = tail.split("\n", false)
	for position: int in range(lines.size() - 1, -1, -1):
		var marker: int = lines[position].find(" cur=")
		if marker < 0: continue
		var value: String = lines[position].substr(marker + 5).get_slice(" ", 0)
		return "" if value == "-" else value
	return ""

static func _memory() -> String:
	var parts: PackedStringArray = []
	parts.append("static_kb=" + str(int(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024))
	parts.append("static_max_kb=" + str(int(Performance.get_monitor(Performance.MEMORY_STATIC_MAX)) / 1024))
	var info: Dictionary = OS.get_memory_info()
	for key: String in ["physical", "free", "available", "stack"]:
		var value: int = int(info.get(key, -1))
		parts.append(key + "_kb=" + (str(value / 1024) if value >= 0 else "-1"))
	parts.append("objects=" + str(int(Performance.get_monitor(Performance.OBJECT_COUNT))))
	# Renderer counters only on the main thread of a real (non-headless) display.
	if OS.get_thread_caller_id() == OS.get_main_thread_id() and DisplayServer.get_name() != "headless":
		parts.append("tex_kb=" + str(int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1024))
		parts.append("buf_kb=" + str(int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)) / 1024))
		parts.append("vid_kb=" + str(int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1024))
	if _proc_readable and OS.get_name() in ["Linux", "Android"]:
		var status_parts := PackedStringArray()
		if not _android_needs_exec:
			status_parts = _status_fields(_read_status_file())
			if status_parts.is_empty():
				_android_needs_exec = OS.get_name() == "Android"
				_proc_readable = _android_needs_exec
		# Android FileAccess can see an empty size-zero procfs file. The
		# fallback child process never runs under the frame/logging mutex.
		if _android_needs_exec: status_parts = _status_fields(_exec_status())
		parts.append_array(status_parts)
	return " ".join(parts)

static var _exec_text: String = ""
static var _exec_msec: int = -100000
static var _exec_task: int = -1
static var _exec_result_lock := Mutex.new()
const EXEC_STATUS_MSEC: int = 3000

static func _read_status_file() -> String:
	var status := FileAccess.open("/proc/self/status", FileAccess.READ)
	if status == null: return ""
	var rows: PackedStringArray = []
	while not status.eof_reached() and rows.size() < 80:
		rows.append(status.get_line())
	status.close()
	var counters := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if counters != null: rows.append(counters.get_line())
	return "\n".join(rows)

static func _exec_status() -> String:
	var now_msec: int = Time.get_ticks_msec()
	if _exec_task >= 0 and WorkerThreadPool.is_task_completed(_exec_task):
		WorkerThreadPool.wait_for_task_completion(_exec_task)
		_exec_task = -1
	if _exec_task < 0 and now_msec - _exec_msec >= EXEC_STATUS_MSEC:
		_exec_msec = now_msec
		_exec_task = WorkerThreadPool.add_task(_collect_status, false, "TWILIGHT proc status")
	_exec_result_lock.lock()
	var cached: String = _exec_text
	_exec_result_lock.unlock()
	return cached

static func _collect_status() -> void:
	var output: Array = []
	# Own pid: /proc/self in a child would describe cat itself.
	var succeeded: bool = OS.execute("/system/bin/cat", ["/proc/%d/status" % OS.get_process_id(), "/proc/meminfo", "/proc/%d/stat" % OS.get_process_id()], output, true) == 0
	_exec_result_lock.lock()
	if succeeded and not output.is_empty(): _exec_text = str(output[0])
	_exec_result_lock.unlock()

## `key`'s number in a marked line, -1 when it is not there.
static func marked_number(line: String, key: String) -> int:
	for part: String in line.split(" ", false):
		if part.begins_with(key + "="):
			var value: String = part.trim_prefix(key + "=")
			return value.to_int() if value.is_valid_int() else -1
	return -1

## VmRSS/VmHWM/RssAnon/RssFile/VmSwap and major page faults of this process and, when present, MemAvailable.
static func _status_fields(text: String) -> PackedStringArray:
	var parts: PackedStringArray = []
	for row: String in text.split("\n"):
		# /proc/<pid>/stat: "pid (name) state ppid ...", majflt is field 12.
		if not row.is_empty() and row[0] in "0123456789" and row.contains(") "):
			var counters: PackedStringArray = row.substr(row.rfind(") ") + 2).split(" ", false)
			if counters.size() > 9 and counters[9].is_valid_int(): parts.append("majflt=" + counters[9])
		for field: String in ["VmRSS:", "VmHWM:", "RssAnon:", "RssFile:", "VmSwap:"]:
			if row.begins_with(field):
				parts.append(field.trim_suffix(":").to_lower() + "_kb=" + row.trim_prefix(field).strip_edges().get_slice(" ", 0))
		if row.begins_with("MemAvailable:"):
			parts.append("memavailable_kb=" + row.trim_prefix("MemAvailable:").strip_edges().get_slice(" ", 0))
	return parts
