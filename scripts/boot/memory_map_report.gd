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
			fields[group + "_rss_mb"] = int(_result[group][0]) / 1024
			fields[group + "_swap_mb"] = int(_result[group][1]) / 1024
		_result = {}
		if not fields.is_empty(): fields["read_ms"] = _read_msec
		if not fields.is_empty(): _maps.append({"at_s": int(played_seconds)}.merged(fields))
		return fields
	if _sampled >= SAMPLE_AT_SECONDS.size() or played_seconds < SAMPLE_AT_SECONDS[_sampled]: return {}
	_sampled += 1
	if not FileAccess.file_exists(path): return {}
	_task = WorkerThreadPool.add_task(func() -> void:
		var started: int = Time.get_ticks_msec()
		_result = measure(path)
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
## Frames over this are judged. Reading the thread's counters costs a file read,
## so it only happens for WATCH_FRAMES frames after a slow one (they come in
## groups); a slow frame without a reading right before it is counted "unread".
const SLOW_USEC: int = 50000
const WATCH_FRAMES: int = 60
const PAGED_FAULTS: int = 16
const BUSY_SHARE: float = 0.6
static var _watch: int = 0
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
	if after[0] - before[0] >= PAGED_FAULTS: return "paged"
	return "busy" if float(after[1] - before[1]) / 1000.0 >= float(elapsed_usec) * BUSY_SHARE else "waited"

static func frame(elapsed_usec: int, folder: String = OWN_THREAD) -> void:
	var slow: bool = elapsed_usec >= SLOW_USEC
	if not slow and _watch <= 0: return
	var now: PackedInt64Array = thread_counters(folder)
	if slow:
		var kind: String = judge(elapsed_usec, _before, now)
		for counts: Dictionary in [_slow, _slow_total]:
			var row: Array = counts.get_or_add(kind, [0, 0])
			row[0] += 1
			row[1] += elapsed_usec / 1000
		_watch = WATCH_FRAMES
	else: _watch -= 1
	_before = now if _watch > 0 else PackedInt64Array()

static func take_slow() -> Dictionary:
	var fields: Dictionary = {}
	for kind: String in _slow:
		fields["slow_" + kind + "_n"] = _slow[kind][0]
		fields["slow_" + kind + "_ms"] = _slow[kind][1]
	_slow = {}
	return fields

# --- Performance report --------------------------------------------------------
const KINDS: Array[String] = ["paged", "busy", "waited", "unread"]

## {"maps": [one row per sample], "slow": {kind: [frames, milliseconds]}} of
## this run, or {} when nothing was measured.
static func summary() -> Dictionary:
	if _maps.is_empty() and _slow_total.is_empty(): return {}
	return {"maps": _maps.duplicate(true), "slow": _slow_total.duplicate(true), "loop_is_first": _loop_is_first}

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
	if maps.is_empty() and slow.is_empty(): return {}
	var first: Variant = value.get("loop_is_first")
	return {"maps": maps, "slow": slow, "loop_is_first": clampi(int(first), -1, 1) if first is int or first is float else -1}

static func _field_names() -> Array[String]:
	var names: Array[String] = ["at_s", "read_ms"]
	for group: String in GROUPS.map(func(row: Array) -> String: return row[0]) + ["file", "anon"]:
		names.append(group + "_rss_mb")
		names.append(group + "_swap_mb")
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
