extends RefCounted
## What fills the app's memory on this phone, and what a slow frame waited for.
## Diagnostics only: numbers for boot_progress.log and the performance report.
##
## The 523.2006 record had 731 MB resident plus 1,718 MB swapped out and no way
## to tell the game's own heap from the graphics driver, Java or code; and a
## third of its 50-100 ms frames was "swap" (the buffer swap), which can be the
## GPU, the display's pace, or this app's memory being read back from storage.

# --- Memory map ----------------------------------------------------------------
## Seconds of play before each sample: once settled, and once well into a session.
const SAMPLE_AT_SECONDS: Array[int] = [60, 1200]
## Part of a mapping's name -> group; the first match counts. Everything else is
## "file" (a path) or "anon" (no name).
const GROUPS: Array = [
	["heap", ["[heap]", "[anon:scudo", "[anon:libc_malloc", "[anon:gwp", "[anon:partition"]],
	["gpu", ["kgsl", "/dev/mali", "dmabuf", "/dev/dri", "/dev/pvr", "[anon:mali", "gralloc", "/dev/ion"]],
	["java", ["dalvik", ".art", ".oat", ".odex", ".vdex", ".jar", ".apk"]],
	["code", [".so"]],
	["stack", ["[stack", "stack_and_tls", "[anon:thread"]],
]
static var _sampled: int = 0
static var _task: int = -1
static var _result: Dictionary = {}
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
	var totals: Dictionary = {}
	for stat: String in ANDROID_STATS:
		var value: Variant = list[0].getMemoryStat(stat)
		if value is String and (value as String).is_valid_int(): totals[ANDROID_STATS[stat]] = int(value)
	_status = "" if not totals.is_empty() else "no_memory_stats"
	if bridge.has("debug") and not totals.is_empty(): totals["native_alloc"] = int(bridge.debug.getNativeHeapAllocatedSize()) / 1024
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
## are returned once, by the heartbeat after it finished.
static func heartbeat(played_seconds: float, path: String = "/proc/self/smaps") -> Dictionary:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task): return {}
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		var fields: Dictionary = {}
		for group: String in _result:
			if _result[group] is int:
				fields[group + "_mb"] = int(_result[group]) / 1024
				continue
			fields[group + "_rss_mb"] = int(_result[group][0]) / 1024
			fields[group + "_swap_mb"] = int(_result[group][1]) / 1024
		_result = {}
		if not fields.is_empty(): fields["read_ms"] = _read_msec
		if not fields.is_empty(): _maps.append({"at_s": int(played_seconds)}.merged(fields))
		return fields
	if _sampled >= SAMPLE_AT_SECONDS.size() or played_seconds < SAMPLE_AT_SECONDS[_sampled]: return {}
	_sampled += 1
	var bridge: Dictionary = _android()
	if bridge.is_empty() and not FileAccess.file_exists(path):
		if _status.is_empty(): _status = "no_file"
		return {}
	_task = WorkerThreadPool.add_task(func() -> void:
		var started: int = Time.get_ticks_msec()
		_result = measure_android(bridge) if not bridge.is_empty() else measure(path)
		_read_msec = Time.get_ticks_msec() - started, false, "memory map")
	return {}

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
	_sampled -= 1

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
	if _maps.is_empty() and _slow_total.is_empty() and _status.is_empty() and _thread_status.is_empty(): return {}
	var result: Dictionary = {"maps": _maps.duplicate(true), "slow": _slow_total.duplicate(true), "loop_is_first": _loop_is_first}
	if not _status.is_empty(): result["status"] = _status
	if not _thread_status.is_empty(): result["thread_status"] = _thread_status
	if _cost[0] > 0: result["read_cost"] = _cost.duplicate()
	return result

## The same from a saved report: known names and numbers only.
static func clean(value: Variant) -> Dictionary:
	if not value is Dictionary: return {}
	var maps: Array = []
	if value.get("maps") is Array:
		for sample: Variant in (value.maps as Array).slice(0, SAMPLE_AT_SECONDS.size()):
			if not sample is Dictionary: continue
			var row: Dictionary = {}
			for name: String in _field_names():
				if sample.get(name) is int or sample.get(name) is float: row[name] = int(sample[name])
			if not row.is_empty(): maps.append(row)
	var slow: Dictionary = {}
	if value.get("slow") is Dictionary:
		for kind: String in KINDS:
			var row: Variant = value.slow.get(kind)
			if row is Array and row.size() == 2 and row.all(func(part: Variant) -> bool: return part is int or part is float): slow[kind] = [int(row[0]), int(row[1])]
	var reasons: Dictionary = {}
	for name: String in ["status", "thread_status"]:
		if value.get(name) is String and value[name] in REASONS: reasons[name] = value[name]
	if maps.is_empty() and slow.is_empty() and reasons.is_empty(): return {}
	# [readings, total µs, longest µs]
	var cost: Variant = value.get("read_cost")
	if cost is Array and cost.size() == 3 and cost.all(func(part: Variant) -> bool: return part is int or part is float): reasons["read_cost"] = cost.map(func(part: Variant) -> int: return int(part))
	var first: Variant = value.get("loop_is_first")
	return {"maps": maps, "slow": slow, "loop_is_first": clampi(int(first), -1, 1) if first is int or first is float else -1}.merged(reasons)

static func _field_names() -> Array[String]:
	var names: Array[String] = ["at_s", "read_ms"]
	for group: String in GROUPS.map(func(row: Array) -> String: return row[0]) + ["file", "anon"]:
		names.append(group + "_rss_mb")
		names.append(group + "_swap_mb")
	for name: String in ANDROID_STATS.values() + ["native_alloc"]: names.append(name + "_mb")
	return names

static func reset_for_tests() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_sampled = 0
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
