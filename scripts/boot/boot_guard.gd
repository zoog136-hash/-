extends RefCounted
## Crash-loop recovery for the device caches (phone 523.1433-1450, 2026-12-09:
## every start died within seconds of the loading screen, at a different line
## each time, on the state the first 1433 run left on disk).
##
## Every start counts itself as unfinished before anything reads a cache; the
## loading screen clears the count once its scene is ready (loading_ready).
## After FAILED_STARTS starts in a row that never got there, the derived
## caches below are moved aside before anything opens them, so this start
## rebuilds them from the installed packs. Saves, the installed 523 pack
## (user://source523, its startup archives included), the add-on and every
## setting are never touched: nothing has to be downloaded again.
##
## A recovery is tried at most MAX_RECOVERIES times without a finished start
## in between, so a crash the caches do not cause never turns every start into
## a cold rebuild. A start that the system or the user ended (out of memory, app
## swiped away or stopped) says nothing about the caches, and the rebuild needs
## more memory than any other start: where Android names the reason, such starts
## only count once there are KILLED_STARTS in a row. The moved-aside copies are deleted after the next finished
## start (in the background), or replaced by the next recovery.
##
## Kept out of the bake cache, the startup pack and the boot log: those are
## inputs of the sealed startup models' keys.
## Paths are variables only so tests can use their own folders.
static var state_path: String = "user://boot_guard.json"
const FAILED_STARTS := 2
const MAX_RECOVERIES := 2
const KILLED_STARTS := 5
## ApplicationExitInfo reasons: low memory, user requested, user stopped,
## package updated; and "signaled" with SIGKILL, which is how a system that
## does not report low memory names the same end.
const ENDED_FROM_OUTSIDE: Array[int] = [3, 10, 11, 16]
const SIGNALED := 2
const SIGKILL := 9
## Tests only: the exits (newest first) in place of Android's list.
static var exits: Callable = Callable()
## Derived from the installed packs and rebuilt on demand.
static var caches: PackedStringArray = ["user://current523_bake", "user://original_ui_pages", "user://sp2_parse_cache"]
const SUFFIX := ".quarantine"
const EXIT_TASKS := preload("res://scripts/boot/exit_task_drain.gd")

static var started: Dictionary = {}

## First autoload's _init (map_usage_pump.gd): before any cache is opened.
## Exported builds only: editor runs (tests, desktop tools) never count.
static func on_start() -> Dictionary:
	if not armed(): return {}
	var state: Dictionary = _read()
	var unfinished: int = int(state.get("unfinished", 0))
	var recoveries: int = int(state.get("recoveries", 0))
	var moved: PackedStringArray = []
	var killed: int = _killed(unfinished) if unfinished >= FAILED_STARTS and recoveries < MAX_RECOVERIES else 0
	if unfinished - killed >= FAILED_STARTS and recoveries < MAX_RECOVERIES or killed > 0 and unfinished >= KILLED_STARTS:
		moved = quarantine()
		recoveries += 1
		unfinished = 0
	started = {"unfinished_before": int(state.get("unfinished", 0)), "recovered": unfinished == 0 and int(state.get("unfinished", 0)) >= FAILED_STARTS,
		"moved": ",".join(moved), "recoveries": recoveries, "killed": killed}
	_write({"unfinished": unfinished + 1, "recoveries": recoveries})
	return started

## How many of the last `count` runs were ended from outside. 0 when the system
## does not tell (not Android 11 or later): every start counts as before.
static func _killed(count: int) -> int:
	# Loaded only after unfinished starts: an ordinary start reads nothing more.
	var rows: Array = exits.call(count) if exits.is_valid() else load("res://scripts/boot/previous_exit.gd").android_exit_reasons(count)
	var killed: int = 0
	for row: Dictionary in rows.slice(0, count):
		var reason: int = int(row.get("reason", 0))
		if reason in ENDED_FROM_OUTSIDE or reason == SIGNALED and int(row.get("status", 0)) == SIGKILL: killed += 1
	return killed

## For the performance report: numbers only.
static func summary() -> Dictionary:
	return clean(started)

static func clean(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not value is Dictionary: return result
	for name: String in ["unfinished_before", "recoveries", "killed"]:
		if value.get(name) is int or value.get(name) is float: result[name] = int(value[name])
	if value.get("recovered") is bool: result["recovered"] = value.recovered
	return result

static func armed() -> bool:
	return not OS.has_feature("editor") or OS.get_environment("TWILIGHT_BOOT_GUARD") == "1"

## The loading screen reached its ready scene.
static func on_finished() -> void:
	if not armed(): return
	_write({"unfinished": 0, "recoveries": 0})
	if _has_quarantine():
		var task: int = WorkerThreadPool.add_task(_delete_quarantine, true, "boot guard: delete moved-aside caches")
		if task >= 0: EXIT_TASKS.track(task)

## Moves every present cache aside (an older moved-aside copy is deleted first).
static func quarantine() -> PackedStringArray:
	var moved: PackedStringArray = []
	for cache: String in caches:
		if not DirAccess.dir_exists_absolute(cache): continue
		if DirAccess.dir_exists_absolute(cache + SUFFIX): remove_tree(cache + SUFFIX)
		if DirAccess.rename_absolute(cache, cache + SUFFIX) == OK: moved.append(cache)
		else: remove_tree(cache) # cannot rename: rebuild from nothing all the same
	return moved

static func _has_quarantine() -> bool:
	for cache: String in caches:
		if DirAccess.dir_exists_absolute(cache + SUFFIX): return true
	return false

static func _delete_quarantine() -> void:
	for cache: String in caches:
		if DirAccess.dir_exists_absolute(cache + SUFFIX): remove_tree(cache + SUFFIX)

## Deletes `path` and everything under it (links are removed, not followed).
static func remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	dir.include_hidden = true
	for sub: String in dir.get_directories():
		if dir.is_link(sub): DirAccess.remove_absolute(path.path_join(sub))
		else: remove_tree(path.path_join(sub))
	for file: String in dir.get_files(): DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)

static func _read() -> Dictionary:
	if not FileAccess.file_exists(state_path): return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(state_path))
	return parsed if parsed is Dictionary else {}

static func _write(state: Dictionary) -> void:
	var part := state_path + ".part"
	var file := FileAccess.open(part, FileAccess.WRITE)
	if file == null: return
	file.store_string(JSON.stringify(state))
	file.flush()
	file.close()
	DirAccess.rename_absolute(part, state_path)
