extends Node
## Removes startup data (seeds) that older add-ons left behind.
##
## Every add-on installs its own seed folders, about 1 GB, under
## startup_bakes/ and records them in source523_addons.json ("startup").
## Nothing ever took them out of that record, so user_data_gc.gd kept all of
## them: a phone with add-ons a3 to a8 holds six.
##
## Kept, always:
##   - the seeds this build's receipt names, and the game pack's own;
##   - the newest complete earlier add-on seed: a sealed update that starts
##     before its own add-on is installed reads it (startup_bake_carry.gd);
##   - seeds recorded after this build's own: an add-on installed ahead of the
##     update it belongs to.
## Removed: other seed folders the add-on record lists. A folder it does not
## list, saves, the game pack and everything else an add-on installed are not
## looked at.
##
## When: only on a sealed build whose own seeds are installed in full (every
## file present with its size) and that has just finished loading the game with
## them, and never on a start that recovered from failed starts. Only time in
## play counts. Opening the add-on installer ends it until the next start: the
## player may be installing a folder the plan names.
##
## How: the plan is logged before anything is removed. Then one file at a time
## on a worker thread, with a pause between files. A folder loses its index
## first, so no reader takes a half-removed folder for a seed, and leaves the
## add-on record last. A run that is cut short therefore resumes at the next
## finished start: the record still lists the folder.
const SEEDS := preload("res://scripts/boot/startup_bake_pack.gd")
const LOG := preload("res://scripts/boot/boot_progress_log.gd")
const CARRY := preload("res://scripts/boot/startup_bake_carry.gd")
const GUARD := preload("res://scripts/boot/boot_guard.gd")
const EXIT_TASKS := preload("res://scripts/boot/exit_task_drain.gd")
const ADDONS := "source523_addons.json"
const DESCRIPTOR := "source523_pack.json"
const NODE_NAME := "StartupSeedCleanup"
## Play settles first, then a file every PAUSE_SECONDS (about 500 per seed).
const START_SECONDS := 60.0
const PAUSE_SECONDS := 0.25

var base: String = ""
var pins: PackedStringArray = []
var pause_seconds: float = PAUSE_SECONDS
## True when nothing is left to do in this run (tests).
var done: bool = false
var plan_result: Dictionary = {}
var _wait: float = START_SECONDS
var _task: int = -1
var _result: Dictionary = {}
var _mutex: Mutex = Mutex.new()
var _folders: PackedStringArray = []
var _files: PackedStringArray = []
var _opened: bool = false
var _freed: int = 0
var _skipped: int = 0
var _stopped: bool = false

## The loading screen finished the game scene (loading_screen.gd).
static func on_game_ready(tree: SceneTree) -> void:
	var pack: Node = tree.root.get_node_or_null("Source523Pack")
	if pack == null or not pack.has_method("exported_install") or not pack.exported_install(): return
	if bool(GUARD.started.get("recovered", false)) or tree.root.has_node(NODE_NAME): return
	begin(tree, ProjectSettings.globalize_path(str(pack.root)))

## Starts one cleanup for `installed`, or does nothing when this build did not
## load with a sealed receipt of its own.
static func begin(tree: SceneTree, installed: String) -> Node:
	var own: PackedStringArray = sealed_pins()
	# What this start itself read: an add-on installed since then counts only
	# after the next start has loaded with it.
	if own.is_empty() or installed.is_empty() or not CARRY.sealed_complete(): return null
	var node: Node = (load("res://scripts/boot/startup_seed_cleanup.gd") as Script).new()
	node.name = NODE_NAME
	node.base = installed
	node.pins = own
	# The installer pauses the tree while it is open; this must still see it.
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(node)
	return node

## The seed indexes of the receipt select() accepted; none otherwise.
static func sealed_pins() -> PackedStringArray:
	var own: PackedStringArray = []
	var published: Dictionary = SEEDS._published
	for row: Variant in published.get("pins", []):
		if not row is Dictionary or not SEEDS._sha(row.get("index_sha256")): return PackedStringArray()
		own.append(str(row.index_sha256))
	return own

static func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path) or FileAccess.get_size(path) > 4 * 1024 * 1024: return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}

static func _seed_list(value: Variant) -> PackedStringArray:
	var list: PackedStringArray = []
	if value is Array:
		for index: Variant in value:
			if SEEDS._sha(index) and not list.has(index): list.append(index)
	return list

## Every file of an installed seed is there with its stored size.
static func _complete(directory: String, entries: Dictionary) -> bool:
	if entries.is_empty(): return false
	for name: String in entries:
		var path: String = directory.path_join(name + ".bin")
		if not FileAccess.file_exists(path) or FileAccess.get_size(path) != SEEDS.storage_size(entries[name]): return false
	return true

## {ok, reason, own, pack, previous, ahead: kept; remove: oldest first}.
## Reads only; runs on a worker thread.
static func plan(installed: String, own: PackedStringArray) -> Dictionary:
	var folder: String = installed.path_join(SEEDS.FOLDER)
	if own.is_empty(): return {"ok": false, "reason": "no_sealed_receipt"}
	for index: String in own:
		if not _complete(folder.path_join(index), SEEDS._read_index(folder.path_join(index), index)):
			return {"ok": false, "reason": "own_seed_incomplete"}
	var descriptor: Dictionary = _json(installed.path_join(DESCRIPTOR))
	if not descriptor.get("game_pack") is Dictionary: return {"ok": false, "reason": "no_game_pack"}
	var pack: PackedStringArray = _seed_list(descriptor.game_pack.get("startup"))
	var listed: PackedStringArray = _seed_list(_json(installed.path_join(ADDONS)).get("startup"))
	# The record keeps the order of first installation.
	var own_at: int = -1
	for index: String in own: own_at = maxi(own_at, listed.find(index))
	var earlier: Array[Dictionary] = []
	var ahead: PackedStringArray = []
	var remove: PackedStringArray = []
	for at: int in listed.size():
		var index: String = listed[at]
		if own.has(index) or pack.has(index): continue
		if at > own_at:
			ahead.append(index)
			continue
		var directory: String = folder.path_join(index)
		var marker: String = directory.path_join(SEEDS.INDEX)
		var entries: Dictionary = SEEDS._read_index(directory, index) if FileAccess.file_exists(marker) else {}
		# No index: an earlier cleanup was cut short, or it never was a seed.
		if entries.is_empty(): remove.append(index)
		else: earlier.append({"index": index, "at": at, "time": FileAccess.get_modified_time(marker), "names": entries, "complete": _complete(directory, entries)})
	# Newest first, as startup_bake_carry.gd reads them.
	earlier.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time > b.time or (a.time == b.time and a.at > b.at))
	# One add-on's seed is several folders with different names in each; the
	# first repeated name is the next older add-on's.
	var generations: Array = []
	var seen: Dictionary = {}
	for row: Dictionary in earlier:
		var repeated: bool = generations.is_empty()
		for name: String in row.names:
			if seen.has(name): repeated = true
		if repeated:
			generations.append([])
			seen = {}
		(generations[-1] as Array).append(row)
		seen.merge(row.names)
	var kept: int = 0 if not generations.is_empty() else -1
	for at: int in generations.size():
		if (generations[at] as Array).all(func(row: Dictionary) -> bool: return row.complete):
			kept = at
			break
	var previous: PackedStringArray = []
	for at: int in range(generations.size() - 1, -1, -1):
		for row: Dictionary in generations[at]:
			if at == kept: previous.append(row.index)
			else: remove.append(row.index)
	return {"ok": true, "reason": "", "own": own, "pack": pack, "previous": previous, "ahead": ahead, "remove": remove}

static func _short(list: PackedStringArray) -> String:
	var out: PackedStringArray = []
	for index: String in list: out.append(index.left(8))
	return ",".join(out)

func _process(delta: float) -> void:
	if done: return
	if _installer_busy(): _stopped = true
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task): return
		EXIT_TASKS.untrack(_task)
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_advance(_take())
		return
	if _stopped:
		_finish("installer_opened")
		return
	# The title and any other pause: play has not gone on.
	if get_tree().paused: return
	_wait -= delta
	if _wait <= 0.0: _next()

func _installer_busy() -> bool:
	var pack: Node = get_node_or_null("/root/Source523Pack")
	return pack != null and pack.has_method("installer_open") and bool(pack.installer_open())

func _start(work: Callable) -> void:
	_task = WorkerThreadPool.add_task(work, false, "startup seed cleanup")
	EXIT_TASKS.track(_task)

func _store(value: Dictionary) -> void:
	_mutex.lock()
	_result = value
	_mutex.unlock()

func _take() -> Dictionary:
	_mutex.lock()
	var value: Dictionary = _result
	_result = {}
	_mutex.unlock()
	return value

func _next() -> void:
	if plan_result.is_empty():
		var installed: String = base
		var own: PackedStringArray = pins
		_start(func() -> void: _store({"plan": plan(installed, own)}))
	elif _folders.is_empty(): _finish("finished")
	elif not _opened:
		var directory: String = _directory()
		_start(func() -> void: _store(_open_folder(directory)))
	elif not _files.is_empty():
		var path: String = _directory().path_join(_files[-1])
		_start(func() -> void: _store(_remove_file(path)))
	else:
		var directory: String = _directory()
		_start(func() -> void: _store(_remove_folder(directory)))

func _directory() -> String:
	return base.path_join(SEEDS.FOLDER).path_join(_folders[0])

func _advance(result: Dictionary) -> void:
	_wait = pause_seconds
	if result.has("plan"):
		plan_result = result.plan
		LOG.mark("startup_seed_cleanup_plan", {"ok": plan_result.ok, "reason": plan_result.reason, "own": _short(plan_result.get("own", PackedStringArray())),
			"pack": _short(plan_result.get("pack", PackedStringArray())), "previous": _short(plan_result.get("previous", PackedStringArray())),
			"ahead": _short(plan_result.get("ahead", PackedStringArray())),
			"remove": _short(plan_result.get("remove", PackedStringArray()))})
		if not plan_result.ok or plan_result.remove.is_empty(): _finish("nothing_to_do" if plan_result.ok else str(plan_result.reason))
		else: _folders = plan_result.remove.duplicate()
	elif not result.get("ok", false):
		# Left in the record for the next start; the other folders go on.
		LOG.mark("startup_seed_cleanup_skipped", {"seed": _folders[0].left(8), "step": str(result.get("step", ""))})
		_skipped += 1
		_folders.remove_at(0)
		_files = PackedStringArray()
		_opened = false
	elif result.step == "open":
		_opened = true
		_files = result.files
		_freed += int(result.bytes)
	elif result.step == "file":
		_freed += int(result.bytes)
		_files.remove_at(_files.size() - 1)
	elif not _forget(_folders[0]): _finish("failed:record")
	else:
		LOG.mark("startup_seed_removed", {"seed": _folders[0].left(8), "freed_mb": _freed >> 20})
		_folders.remove_at(0)
		_opened = false

## The index goes first: without it the folder is no seed to any reader.
static func _open_folder(directory: String) -> Dictionary:
	var parent := DirAccess.open(directory.get_base_dir())
	if parent == null or parent.is_link(directory.get_file()): return {"ok": false, "step": "open"}
	if not DirAccess.dir_exists_absolute(directory): return {"ok": true, "step": "open", "files": PackedStringArray(), "bytes": 0}
	var removed: Dictionary = _remove_file(directory.path_join(SEEDS.INDEX))
	if not removed.ok: return {"ok": false, "step": "open"}
	return {"ok": true, "step": "open", "files": DirAccess.get_files_at(directory), "bytes": removed.bytes}

static func _remove_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {"ok": true, "step": "file", "bytes": 0}
	var size: int = maxi(FileAccess.get_size(path), 0)
	return {"ok": DirAccess.remove_absolute(path) == OK, "step": "file", "bytes": size}

static func _remove_folder(directory: String) -> Dictionary:
	return {"ok": not DirAccess.dir_exists_absolute(directory) or DirAccess.remove_absolute(directory) == OK, "step": "folder"}

## Takes a removed folder out of the add-on record; everything else in the
## record stays as it is. Main thread only, like the installer's own writes.
func _forget(index: String) -> bool:
	var path: String = base.path_join(ADDONS)
	var record: Dictionary = _json(path)
	if not record.get("startup") is Array: return false
	record.startup = (record.startup as Array).filter(func(value: Variant) -> bool: return value != index)
	var pending: String = path + ".pending"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(record, "\t", true))
	file.flush()
	var status: Error = file.get_error()
	file.close()
	return status == OK and DirAccess.rename_absolute(pending, path) == OK

func _finish(reason: String) -> void:
	done = true
	LOG.mark("startup_seed_cleanup", {"result": reason, "freed_mb": _freed >> 20, "left": _folders.size() + _skipped})
	queue_free.call_deferred()

func _exit_tree() -> void:
	if _task < 0: return
	EXIT_TASKS.untrack(_task)
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
