extends RefCounted
## What fills the app's memory on this phone, and what a slow frame waited for.
## Diagnostics only: numbers for boot_progress.log and the performance report.
##
## The 523.2006 record had 731 MB resident plus 1,718 MB swapped out and no way
## to tell the game's own heap from the graphics driver, Java or code; and a
## third of its 50-100 ms frames was "swap" (the buffer swap), which can be the
## GPU, the display's pace, or this app's memory being read back from storage.

# --- Memory map ----------------------------------------------------------------
## Seconds of play before each sample. The first minute of the world is where a
## phone grows by 0.5-0.7 GB and a PC does not (phone records to 2026-12-30).
const SAMPLE_AT_SECONDS: Array[int] = [0, 5, 15, 30, 60, 390, 720, 1050, 1380, 1710, 2040, 2400, 3000, 3600, 4800, 6000, 7200]
## One more sample the first time the device has less than this left.
const LOW_KB: int = 200 * 1024
const LOW_AFTER_SECONDS: float = 300.0
const KEPT_DATA = preload("res://scripts/boot/kept_data_sizes.gd")
## Samples that also list the largest mappings by name (allocator small and
## large blocks, graphics driver, each library and file): the whole map is read,
## so only a few of them, and the one when memory is short.
const NAMED_AT_SECONDS: Array[int] = [0, 15, 30, 60, 390, 1710]
const NAMED_ROWS: int = 14
const MAX_MAP_BYTES: int = 32 * 1024 * 1024
## Part of a mapping's name -> group; the first match counts. Everything else is
## "file" (a path) or "anon" (no name).
const GROUPS: Array = [
	["heap", ["[heap]", "[anon:scudo", "[anon:libc_malloc", "[anon:gwp", "[anon:partition"]],
	["gpu", ["kgsl", "/dev/mali", "dmabuf", "/dev/dri", "/dev/pvr", "[anon:mali", "gralloc", "/dev/ion"]],
	["java", ["dalvik", ".art", ".oat", ".odex", ".vdex", ".jar", ".apk"]],
	["code", [".so"]],
	["stack", ["[stack", "stack_and_tls", "[anon:thread"]],
]
## Each world of a run (the character list and back) has its own samples: the
## 2027-01-01 record had 0.9 GB more in its second world and no row that said so.
const MAX_MAPS: int = 54
static var _world: int = 1
static var _played: float = 0.0
static var _sampled: int = 0
## Before the sample that is being read, to take it again.
static var _sampled_before: int = 0
## The world whose sample is being read.
static var _sample_world: int = 1
## 0 not yet, 1 asked for, 2 taken.
static var _low: int = 0
static var _low_running: bool = false
static var _last_sample_at: float = -LOW_AFTER_SECONDS
static var _task: int = -1
static var _result: Dictionary = {}
static var _named_rows: Array = []
## How long the worker read: the kernel holds this app's memory map meanwhile,
## which can delay other threads that ask for memory.
static var _read_msec: int = 0
static var _stop: bool = false
## The finished samples of this run, for the performance report.
static var _maps: Array[Dictionary] = []

static func group_of(name: String) -> String:
	if name.is_empty(): return "anon"
	for row: Array in GROUPS:
		for part: String in row[1]:
			if name.contains(part): return row[0]
	return "file" if name.begins_with("/") else "anon"

## The largest mappings of a whole smaps text, by name: [[name, resident KB,
## swapped KB], ...]. A file keeps only its own name, not where it lies.
static func named(bytes: PackedByteArray) -> Array:
	var totals: Dictionary = {}
	var row: Array = [0, 0]
	var at: int = 0
	while at < bytes.size() and not _stop:
		var end: int = mini(at + 262144, bytes.size())
		if end < bytes.size(): end = maxi(bytes.rfind(10, end), at) + 1
		for line: String in bytes.slice(at, end).get_string_from_ascii().split("\n", false):
			var first: int = line.unicode_at(0)
			if first >= 48 and first <= 57 or first >= 97 and first <= 102:
				var parts: PackedStringArray = line.split(" ", false, 5)
				row = totals.get_or_add(map_name(parts[5].strip_edges() if parts.size() > 5 else ""), [0, 0])
			elif line.begins_with("Rss:"): row[0] += _kb(line)
			elif line.begins_with("Swap:"): row[1] += _kb(line)
		if end <= at: break
		at = end
	var rows: Array = []
	for name: String in totals: rows.append([name, totals[name][0], totals[name][1]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] + a[2] > b[1] + b[2])
	return rows.slice(0, NAMED_ROWS)

## "[anon:scudo:primary]" -> "anon.scudo.primary", "/data/x/lib/y.so" -> "y.so",
## "[anon:stack_and_tls:123]" -> "anon.stack_and_tls".
static func map_name(name: String) -> String:
	if name.is_empty(): return "none"
	name = name.trim_suffix(" (deleted)")
	if name.begins_with("/"): name = "dev." + name.get_file() if name.begins_with("/dev/") else name.get_file()
	var clean: String = ""
	for part: String in name.lstrip("[").rstrip("]").split(":", false):
		if part.is_valid_int(): continue
		clean += ("." if not clean.is_empty() else "") + part
	for index: int in clean.length():
		var code: int = clean.unicode_at(index)
		if not (code >= 48 and code <= 57 or code >= 65 and code <= 90 or code >= 97 and code <= 122 or code in [45, 46, 95]): clean[index] = "_"
	return clean.left(48) if not clean.is_empty() else "none"

## The whole text of this process's own map. On a phone one call of the system's
## file reader; the engine's file access refuses /proc there.
static func _map_bytes(bridge: Dictionary, path: String) -> PackedByteArray:
	if bridge.is_empty():
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null: return PackedByteArray()
		var result := PackedByteArray()
		while result.size() < MAX_MAP_BYTES:
			var block: PackedByteArray = file.get_buffer(1048576)
			result.append_array(block)
			if block.is_empty(): break
		return result
	if bridge.get("files") == null or bridge.get("path") == null: return PackedByteArray()
	var opened: Variant = bridge.path.File("/proc/self/smaps")
	var place: Variant = opened.toPath() if opened != null else null
	var bytes: Variant = bridge.files.readAllBytes(place) if place != null else null
	return bytes if bytes is PackedByteArray else PackedByteArray()

## {group: [resident KB, swapped KB]} of one smaps text source, read line by line.
static func measure(path: String) -> Dictionary:
	var totals: Dictionary = {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return totals
	var row: Array = []
	while not _stop:
		var line: String = file.get_line()
		if line.is_empty(): break
		var first: String = line.get_slice(" ", 0)
		if first.ends_with(":"):
			if row.is_empty(): continue
			if first == "Rss:": row[0] += _kb(line)
			elif first == "Swap:": row[1] += _kb(line)
		elif first.contains("-"):
			# address perms offset dev inode name
			var parts: PackedStringArray = line.split(" ", false, 5)
			row = totals.get_or_add(group_of(parts[5].strip_edges() if parts.size() > 5 else ""), [0, 0])
	return totals

# --- Android -------------------------------------------------------------------
## The engine's file access refuses /proc on Android (it only opens files in the
## app's storage), so the phone's own numbers come through the stock Java bridge
## (previous_exit.gd uses the same one): the system's memory summary of this app
## and the calling thread's stat line and CPU time. The 523.2064 report had no
## memory record at all, and nothing said why: `_status` now does.
const ANDROID_STATS: Dictionary = {"summary.native-heap": "native", "summary.java-heap": "java", "summary.graphics": "graphics",
	"summary.code": "code", "summary.stack": "stack", "summary.private-other": "other", "summary.system": "system",
	"summary.total-pss": "total", "summary.total-swap": "swap"}
## {"debug": android.os.Debug, "manager": ActivityManager, "file": java.io.RandomAccessFile},
## {} when the bridge is missing, null before the first use.
static var _bridge: Variant = null
## Why there is no memory map / no thread reading ("" when there is one).
static var _status: String = ""
static var _thread_status: String = ""

static func _android() -> Dictionary:
	if _bridge is Dictionary: return _bridge
	_bridge = {}
	if not OS.has_feature("android"): return _bridge
	if not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
		_status = "no_bridge"
		return _bridge
	var java: Object = Engine.get_singleton("JavaClassWrapper")
	var context: Variant = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	var parts: Dictionary = {"debug": java.wrap("android.os.Debug"), "file": java.wrap("java.io.RandomAccessFile"),
		"files": java.wrap("java.nio.file.Files"), "path": java.wrap("java.io.File"),
		"manager": context.getSystemService("activity") if context != null else null}
	for part: String in parts:
		if parts[part] != null: _bridge[part] = parts[part]
	return _bridge

## {name: KB} of this process from the system's summary, plus the native heap
## the game holds (resident or swapped out). Runs on the worker.
static func measure_android(bridge: Dictionary) -> Dictionary:
	if not bridge.has("manager"):
		_status = "no_activity_manager"
		return {}
	var list: Variant = bridge.manager.getProcessMemoryInfo(PackedInt32Array([OS.get_process_id()]))
	if not list is Array or (list as Array).is_empty() or list[0] == null:
		_status = "no_memory_info"
		return {}
	# The manager repeats its last answer for five minutes; the process may read
	# its own numbers into the same object at any time.
	if bridge.has("debug"): bridge.debug.getMemoryInfo(list[0])
	var totals: Dictionary = {}
	for stat: String in ANDROID_STATS:
		var value: Variant = list[0].getMemoryStat(stat)
		if value is String and (value as String).is_valid_int(): totals[ANDROID_STATS[stat]] = int(value)
	_status = "" if not totals.is_empty() else "no_memory_stats"
	if bridge.has("debug") and not totals.is_empty():
		totals["native_alloc"] = int(bridge.debug.getNativeHeapAllocatedSize()) / 1024
		# Held by the allocator without being in use.
		totals["native_free"] = int(bridge.debug.getNativeHeapFreeSize()) / 1024
	return totals

## [major faults (-1 unknown), CPU nanoseconds] of the calling thread.
static func _android_counters(bridge: Dictionary) -> PackedInt64Array:
	if not bridge.has("debug"):
		if _thread_status.is_empty(): _thread_status = "no_debug"
		_stopped = true
		return PackedInt64Array()
	var cpu: int = int(bridge.debug.threadCpuTimeNanos())
	if cpu <= 0:
		_thread_status = "no_thread_time"
		_stopped = true
		return PackedInt64Array()
	var stat: String = ""
	# One refusal ends it for the run: each one also logs a Java exception.
	var opener: Variant = bridge.get("file")
	bridge.erase("file")
	if opener != null:
		var file: Variant = opener.RandomAccessFile(OWN_THREAD + "/stat", "r")
		if file != null:
			var line: Variant = file.readLine()
			if line is String: stat = line
			file.close()
	var after: PackedStringArray = stat.substr(stat.rfind(")") + 2).split(" ", false)
	if stat.is_empty() or after.size() < 13:
		_thread_status = "no_faults"
		return PackedInt64Array([-1, cpu])
	bridge["file"] = opener
	_thread_status = ""
	_loop_is_first = int(int(stat.get_slice(" ", 0)) == OS.get_process_id())
	return PackedInt64Array([int(after[9]), cpu])

static func _kb(line: String) -> int:
	return int(line.get_slice(":", 1).replace("kB", "").strip_edges())

## Called with the 5-second heartbeat. The reading runs on a worker; its fields
## are returned once, by the heartbeat after it finished. `counts` (the
## heartbeat's own fields) go into that sample's row of the report.
static func heartbeat(played_seconds: float, path: String = "/proc/self/smaps", counts: Dictionary = {}) -> Dictionary:
	var fields: Dictionary = {}
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task): return {}
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		for group: String in _result:
			if _result[group] is int:
				fields[group + "_mb"] = int(_result[group]) / 1024
				continue
			fields[group + "_rss_mb"] = int(_result[group][0]) / 1024
			fields[group + "_swap_mb"] = int(_result[group][1]) / 1024
		_result = {}
		if not fields.is_empty(): fields["read_ms"] = _read_msec
		if not fields.is_empty():
			# `at_s` counts from the entry into this world.
			var row: Dictionary = {"at_s": int(played_seconds), "world": _sample_world, "run_s": Time.get_ticks_msec() / 1000}.merged(fields)
			for name: String in COUNTS:
				if counts.get(name) is int: row[name] = counts[name]
			if _low_running: row["low"] = 1
			if not _named_rows.is_empty(): row["names"] = _named_rows
			_maps.append(row)
		_named_rows = []
	if played_seconds < _played:
		_world += 1
		_sampled = 0
		_last_sample_at = -LOW_AFTER_SECONDS
	_played = played_seconds
	_sampled_before = _sampled
	_low_running = _low == 1 and played_seconds - _last_sample_at >= LOW_AFTER_SECONDS
	if _maps.size() >= MAX_MAPS:
		_low_running = false
		return fields
	if _low_running: _low = 2
	elif _sampled >= SAMPLE_AT_SECONDS.size() or played_seconds < SAMPLE_AT_SECONDS[_sampled]: return fields
	else: _sampled += 1
	var with_names: bool = _low_running or SAMPLE_AT_SECONDS[_sampled - 1] in NAMED_AT_SECONDS
	# A late heartbeat takes one sample for all that are due.
	while not _low_running and _sampled < SAMPLE_AT_SECONDS.size() and played_seconds >= SAMPLE_AT_SECONDS[_sampled]:
		with_names = with_names or SAMPLE_AT_SECONDS[_sampled] in NAMED_AT_SECONDS
		_sampled += 1
	_last_sample_at = played_seconds
	_sample_world = _world
	var bridge: Dictionary = _android()
	if bridge.is_empty() and not FileAccess.file_exists(path):
		if _status.is_empty(): _status = "no_file"
		return fields
	_task = WorkerThreadPool.add_task(func() -> void:
		var started: int = Time.get_ticks_msec()
		_result = measure_android(bridge) if not bridge.is_empty() else measure(path)
		if with_names: _named_rows = named(_map_bytes(bridge, path))
		_read_msec = Time.get_ticks_msec() - started, false, "memory map")
	return fields

## The game closes (or the world is replaced) while a reading runs: the engine
## aborts when it ends with a script task still on a worker. The reading stops
## at its next line; the sample is taken again if play goes on.
static func finish() -> void:
	if _task < 0: return
	_stop = true
	WorkerThreadPool.wait_for_task_completion(_task)
	_stop = false
	_task = -1
	_result = {}
	_named_rows = []
	if _low_running: _low = 1
	else: _sampled = _sampled_before
	_last_sample_at = -LOW_AFTER_SECONDS

## The heartbeat's reading of what the device has left (KB, -1 unknown).
static func note_available(kb: int) -> void:
	if _low == 0 and kb >= 0 and kb < LOW_KB: _low = 1

# --- Native heap over the run --------------------------------------------------
## When the native heap in use changed by HEAP_STEP_KB or more since the last
## row, and what the game was doing: [second of the run, label, MB]. Read with
## each heartbeat and boot-log line, at most once in HEAP_MSEC, on the main
## thread; one number from the allocator. Elsewhere the engine's own count (0 in
## a release build, then nothing is kept).
const HEAP_STEP_KB: int = 20 * 1024
const HEAP_MSEC: int = 200
## Loading takes 1.5-2 GB, up and down: at most HEAP_LOADING_ROWS of the rows are
## written before the first world is in play, so the rest is left for playing.
const HEAP_ROWS: int = 240
## The phone's allocator walks its heap for the number: over COST_LIMIT_USEC on
## average it is read once per HEAP_SLOW_MSEC (the heartbeat) instead of ending
## for the run after 41 s, as in the 2027-01-01 record; over HEAP_STOP_USEC it ends.
const HEAP_SLOW_MSEC: int = 4500
const HEAP_STOP_USEC: int = 8000
const HEAP_LOADING_ROWS: int = 150
static var _heap: Array = []
static var _heap_kb: int = 0
static var _heap_at: int = -HEAP_MSEC
## [readings, total usec] and whether they were too expensive.
static var _heap_cost: Array[int] = [0, 0]
static var _heap_slow: bool = false
static var _heap_stopped: bool = false
## Tests only.
static var _heap_reader: Callable = Callable()

## The phone's model, Android version (API level) and memory page size, which
## decide how the allocator rounds and returns memory. No serial number or other
## identifier of the one device. {} elsewhere.
static var _device: Variant = null

static func device() -> Dictionary:
	if _device is Dictionary: return _device
	if not OS.has_feature("android") or not (Engine.has_singleton("AndroidRuntime") and Engine.has_singleton("JavaClassWrapper")): return {}
	var java: Object = Engine.get_singleton("JavaClassWrapper")
	_device = read_device(java.wrap("android.os.Build"), java.wrap("android.os.Build$VERSION"), java.wrap("android.system.Os"), java.wrap("android.system.OsConstants"))
	return _device

static func read_device(build: Variant, version: Variant, system: Variant, constants: Variant) -> Dictionary:
	var result: Dictionary = {}
	if build != null:
		for row: Array in [["maker", build.get("MANUFACTURER")], ["model", build.get("MODEL")]]:
			if row[1] is String and not (row[1] as String).is_empty(): result[row[0]] = map_name(row[1])
	if version != null and version.get("SDK_INT") != null: result["sdk"] = int(version.get("SDK_INT"))
	if system != null and constants != null and constants.get("_SC_PAGESIZE") != null: result["page_kb"] = int(system.sysconf(int(constants.get("_SC_PAGESIZE")))) / 1024
	return result

static func _clean_device(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not value is Dictionary: return result
	for name: String in ["maker", "model"]:
		if value.get(name) is String and _heap_label().search(value[name]) != null: result[name] = value[name]
	for name: String in ["sdk", "page_kb"]:
		if value.get(name) is int or value.get(name) is float: result[name] = int(value[name])
	return result

static func _heap_now_kb() -> int:
	if _heap_reader.is_valid(): return _heap_reader.call()
	if not OS.has_feature("android"): return int(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1024
	# Asked before the Java bridge is there: not a reason to give it up.
	if _bridge == null and not (Engine.has_singleton("AndroidRuntime") and Engine.has_singleton("JavaClassWrapper")): return 0
	var bridge: Dictionary = _android()
	return int(bridge.debug.getNativeHeapAllocatedSize()) / 1024 if bridge.has("debug") else 0

static func note_heap(label: String) -> void:
	var now: int = Time.get_ticks_msec()
	if _heap_stopped or now - _heap_at < (HEAP_SLOW_MSEC if _heap_slow else HEAP_MSEC) or _heap.size() >= HEAP_ROWS or OS.get_thread_caller_id() != OS.get_main_thread_id(): return
	_heap_at = now
	var started: int = Time.get_ticks_usec()
	var kb: int = _heap_now_kb()
	_heap_cost[0] += 1
	_heap_cost[1] += Time.get_ticks_usec() - started
	if _heap_cost[0] >= COST_CHECK_READS:
		_heap_slow = _heap_cost[1] > _heap_cost[0] * COST_LIMIT_USEC
		_heap_stopped = _heap_cost[1] > _heap_cost[0] * HEAP_STOP_USEC
	if kb <= 0 or absi(kb - _heap_kb) < HEAP_STEP_KB or (_maps.is_empty() and _heap.size() >= HEAP_LOADING_ROWS): return
	_heap_kb = kb
	label = label.left(48)
	_heap.append([now / 1000, label if _heap_label().search(label) != null else "other", kb / 1024])

# --- Slow frames ---------------------------------------------------------------
## Frames over this are judged. Reading the thread's counters costs a file read
## (on a phone several Java calls), so it is a sample: the first slow frame
## starts one batch of WATCH_FRAMES frames, at most one batch in BATCH_MSEC. That
## frame has no reading before it and counts as "unread"; slow frames outside a
## batch count as "skipped". A phone has slow frames every few seconds of a fight.
const SLOW_USEC: int = 50000
const WATCH_FRAMES: int = 60
const BATCH_MSEC: int = 60000
## Readings that cost more than this on average stop for the rest of the run.
const COST_LIMIT_USEC: int = 300
const COST_CHECK_READS: int = 20
const PAGED_FAULTS: int = 16
const BUSY_SHARE: float = 0.6
static var _watch: int = 0
static var _batch_at: int = -BATCH_MSEC
static var _stopped: bool = false
## [readings, total µs, longest µs] of this run.
static var _cost: Array[int] = [0, 0, 0]
static var _before: PackedInt64Array = PackedInt64Array()
## kind -> [frames, milliseconds] since the last heartbeat.
static var _slow: Dictionary = {}
static var _slow_total: Dictionary = {}

## The thread that asks: it must be the one running the game loop. On Android
## that is Godot's GLThread (GodotRenderer.onDrawFrame -> GodotLib.step), not
## the process's first thread, which is Java's and mostly idle. Without this
## file nothing is judged ("unread"); no other thread stands in for it.
const OWN_THREAD := "/proc/thread-self"
## 1 when the loop runs on the process's first thread (a PC), 0 when not (a
## phone), -1 before the first reading: shows in the report which one was read.
static var _loop_is_first: int = -1

## [major faults, CPU nanoseconds] of the calling thread, or empty.
static func thread_counters(folder: String = OWN_THREAD) -> PackedInt64Array:
	if folder == OWN_THREAD and not _android().is_empty(): return _android_counters(_android())
	var stat: String = _first_line(folder + "/stat")
	var after: PackedStringArray = stat.substr(stat.rfind(")") + 2).split(" ", false)
	if stat.is_empty() or after.size() < 13: return PackedInt64Array()
	_loop_is_first = int(int(stat.get_slice(" ", 0)) == OS.get_process_id())
	var cpu: int = int(_first_line(folder + "/schedstat").get_slice(" ", 0))
	# Without schedstat: user + system time in 10 ms ticks.
	if cpu <= 0: cpu = (int(after[11]) + int(after[12])) * 10000000
	return PackedInt64Array([int(after[9]), cpu])

static func _first_line(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_line() if file != null else ""

## "paged": the frame read this app's own memory back from storage. "busy": the
## loop thread computed. "waited": neither, so the GPU or the display's pace.
static func judge(elapsed_usec: int, before: PackedInt64Array, after: PackedInt64Array) -> String:
	if before.is_empty() or after.is_empty(): return "unread"
	if before[0] >= 0 and after[0] - before[0] >= PAGED_FAULTS: return "paged"
	return "busy" if float(after[1] - before[1]) / 1000.0 >= float(elapsed_usec) * BUSY_SHARE else "waited"

static func frame(elapsed_usec: int, folder: String = OWN_THREAD, now_msec: int = -1) -> void:
	var slow: bool = elapsed_usec >= SLOW_USEC
	if not slow and _watch <= 0: return
	if _watch <= 0:
		var at: int = now_msec if now_msec >= 0 else Time.get_ticks_msec()
		if _stopped or at - _batch_at < BATCH_MSEC:
			_count(elapsed_usec, "skipped")
			return
		_batch_at = at
		_watch = WATCH_FRAMES + 1
	var started: int = Time.get_ticks_usec()
	var now: PackedInt64Array = thread_counters(folder)
	_add_cost(Time.get_ticks_usec() - started)
	if slow: _count(elapsed_usec, judge(elapsed_usec, _before, now))
	_watch = 0 if _stopped else _watch - 1
	_before = now if _watch > 0 else PackedInt64Array()

static func _count(elapsed_usec: int, kind: String) -> void:
	for counts: Dictionary in [_slow, _slow_total]:
		var row: Array = counts.get_or_add(kind, [0, 0])
		row[0] += 1
		row[1] += elapsed_usec / 1000

static func _add_cost(usec: int) -> void:
	_cost[0] += 1
	_cost[1] += usec
	_cost[2] = maxi(_cost[2], usec)
	if _cost[0] >= COST_CHECK_READS and _cost[1] > _cost[0] * COST_LIMIT_USEC:
		_stopped = true
		_thread_status = "too_slow"

static func take_slow() -> Dictionary:
	var fields: Dictionary = {}
	for kind: String in _slow:
		fields["slow_" + kind + "_n"] = _slow[kind][0]
		fields["slow_" + kind + "_ms"] = _slow[kind][1]
	_slow = {}
	return fields

# --- Performance report --------------------------------------------------------
const REASONS: Array[String] = ["no_bridge", "no_activity_manager", "no_memory_info", "no_memory_stats", "no_file", "no_debug", "no_thread_time", "no_faults", "too_slow"]
const KINDS: Array[String] = ["paged", "busy", "waited", "unread", "skipped"]

## {"maps": [one row per sample], "slow": {kind: [frames, milliseconds]}} of
## this run with the reason for a missing part ("status", "thread_status"), or
## {} when nothing was measured or tried.
static func summary() -> Dictionary:
	var kept: Array = KEPT_DATA.summary()
	if _maps.is_empty() and _slow_total.is_empty() and _status.is_empty() and _thread_status.is_empty() and kept.is_empty() and _heap.is_empty(): return {}
	var result: Dictionary = {"maps": _maps.duplicate(true), "slow": _slow_total.duplicate(true), "loop_is_first": _loop_is_first}
	if not _status.is_empty(): result["status"] = _status
	if not _thread_status.is_empty(): result["thread_status"] = _thread_status
	if _cost[0] > 0: result["read_cost"] = _cost.duplicate()
	if not kept.is_empty(): result["kept_kb"] = kept
	if not _heap.is_empty(): result["heap_steps"] = _heap.duplicate(true)
	if _heap_cost[0] > 0: result["heap_cost"] = _heap_cost.duplicate()
	if not device().is_empty(): result["device"] = device().duplicate()
	return result

## The same from a saved report: known names and numbers only.
static func clean(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var maps: Array = []
	if value.get("maps") is Array:
		for sample: Variant in (value.maps as Array).slice(0, MAX_MAPS):
			if not sample is Dictionary: continue
			var row: Dictionary = {}
			for name: String in _field_names():
				if sample.get(name) is int or sample.get(name) is float: row[name] = int(sample[name])
			var names: Array = []
			if sample.get("names") is Array:
				for part: Variant in (sample.names as Array).slice(0, NAMED_ROWS):
					if part is Array and part.size() == 3 and part[0] is String and _heap_label().search(part[0]) != null and (part[1] is int or part[1] is float) and (part[2] is int or part[2] is float): names.append([part[0], int(part[1]), int(part[2])])
			if not names.is_empty(): row["names"] = names
			if not row.is_empty(): maps.append(row)
	var slow: Dictionary = {}
	if value.get("slow") is Dictionary:
		for kind: String in KINDS:
			var row: Variant = value.slow.get(kind)
			if row is Array and row.size() == 2 and row.all(func(part: Variant) -> bool: return part is int or part is float): slow[kind] = [int(row[0]), int(row[1])]
	var reasons: Dictionary = {}
	for name: String in ["status", "thread_status"]:
		if value.get(name) is String and value[name] in REASONS: reasons[name] = value[name]
	var kept: Array = []
	if value.get("kept_kb") is Array:
		for row: Variant in value.kept_kb:
			if row is Array and row.size() == 2 and row[0] is String and KEPT_DATA.KEPT.has(row[0]) and (row[1] is int or row[1] is float): kept.append([row[0], int(row[1])])
	if not kept.is_empty(): reasons["kept_kb"] = kept
	var steps: Array = []
	if value.get("heap_steps") is Array:
		for row: Variant in (value.heap_steps as Array).slice(0, HEAP_ROWS):
			if row is Array and row.size() == 3 and row[1] is String and _heap_label().search(row[1]) != null and (row[0] is int or row[0] is float) and (row[2] is int or row[2] is float): steps.append([int(row[0]), row[1], int(row[2])])
	if not steps.is_empty(): reasons["heap_steps"] = steps
	var asked: Variant = value.get("heap_cost")
	if asked is Array and asked.size() == 2 and asked.all(func(part: Variant) -> bool: return part is int or part is float): reasons["heap_cost"] = asked.map(func(part: Variant) -> int: return int(part))
	var phone: Dictionary = _clean_device(value.get("device"))
	if not phone.is_empty(): reasons["device"] = phone
	if maps.is_empty() and slow.is_empty() and reasons.is_empty(): return {}
	# [readings, total µs, longest µs]
	var cost: Variant = value.get("read_cost")
	if cost is Array and cost.size() == 3 and cost.all(func(part: Variant) -> bool: return part is int or part is float): reasons["read_cost"] = cost.map(func(part: Variant) -> int: return int(part))
	var first: Variant = value.get("loop_is_first")
	return {"maps": maps, "slow": slow, "loop_is_first": clampi(int(first), -1, 1) if first is int or first is float else -1}.merged(reasons)

static func _heap_label() -> RegEx:
	return RegEx.create_from_string("^[A-Za-z0-9_.-]{1,48}$")

## What of the heartbeat's fields a sample's row keeps.
const COUNTS: Array[String] = ["nodes", "objects", "resources", "tables", "actors", "tex_mb", "cook_mb", "sp2_parsed_mb", "sp2_texture_mb", "uipage_mb", "field_chunks", "r_raw_chunks",
	"bag_rows", "use_rows", "journal_rows", "save_kb"]

static func _field_names() -> Array[String]:
	var names: Array[String] = ["at_s", "world", "run_s", "read_ms", "low"]
	names.append_array(COUNTS)
	for group: String in GROUPS.map(func(row: Array) -> String: return row[0]) + ["file", "anon"]:
		names.append(group + "_rss_mb")
		names.append(group + "_swap_mb")
	for name: String in ANDROID_STATS.values() + ["native_alloc", "native_free"]: names.append(name + "_mb")
	return names

static func reset_for_tests() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_named_rows = []
	_world = 1
	_sample_world = 1
	_played = 0.0
	_sampled = 0
	_low = 0
	_low_running = false
	_last_sample_at = -LOW_AFTER_SECONDS
	_heap = []
	_heap_kb = 0
	_heap_at = -HEAP_MSEC
	_heap_cost = [0, 0]
	_heap_slow = false
	_heap_stopped = false
	_heap_reader = Callable()
	_device = null
	KEPT_DATA._sizes = {}
	_result = {}
	_watch = 0
	_before = PackedInt64Array()
	_slow = {}
	_slow_total = {}
	_maps.clear()
	_loop_is_first = -1
	_bridge = null
	_status = ""
	_thread_status = ""
	_stopped = false
	_batch_at = -BATCH_MSEC
	_cost = [0, 0, 0]
