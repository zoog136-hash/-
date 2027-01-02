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
## a cold rebuild. The moved-aside copies are deleted after the next finished
## start (in the background), or replaced by the next recovery.
##
## Kept out of the bake cache, the startup pack and the boot log: those are
## inputs of the sealed startup models' keys.
## Paths are variables only so tests can use their own folders.
static var state_path: String = "user://boot_guard.json"
const FAILED_STARTS := 2
const MAX_RECOVERIES := 2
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
	if unfinished >= FAILED_STARTS and recoveries < MAX_RECOVERIES:
		moved = quarantine()
		recoveries += 1
		unfinished = 0
	started = {"unfinished_before": int(state.get("unfinished", 0)), "recovered": unfinished == 0 and int(state.get("unfinished", 0)) >= FAILED_STARTS,
		"moved": ",".join(moved), "recoveries": recoveries}
	_write({"unfinished": unfinished + 1, "recoveries": recoveries})
	return started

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
