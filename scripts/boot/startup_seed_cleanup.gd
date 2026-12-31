extends Node
## Removes startup data (seeds) that older add-ons left behind.
##
## Every add-on installs its own seed folders, about 1 GB, under
## startup_bakes/ and records them in source523_addons.json ("startup").
## Nothing ever took them out of that record, so user_data_gc.gd kept all of
## them: a phone with add-ons a3 to a8 holds six.
##
## Kept, always:
##   - the seeds this build's receipt names;
##   - the game pack's own, except PACK_SEEDS once this build is proven and its
##     seeds hold every name in them. Nothing reads them then: a start looks a
##     name up in the newest add-on seed that has it, so not even an update
##     whose own add-on is still to be installed gets to the pack's;
##   - until this build is proven (below), the newest complete earlier add-on
##     seed, with the seed it only changes when it is such an addition;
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
## Proven: an earlier start of this same build with these same seeds loaded the
## world, missed none of the bakes they hold and then stored a save. That start
## writes PROOF next to the add-on record; the next start that also misses none
## removes the earlier seed as well. Nothing needs it then: a later update that
## starts before its own add-on reads this build's seeds, and an APK running
## without its update builds what its seeds lack, as on any missing seed.
##
## How: the plan is logged before anything is removed. Then one file at a time
## on a worker thread, with a pause between files, the largest first. While the
## player fights it waits; a player who hunts without a break would keep it
## waiting for good, so after HELD_SECONDS of that in one start it goes on
## during fights too, far slower and the smallest file first. A boss fight
## always holds it. A folder loses its index first, so no reader takes a
## half-removed folder for a seed, and leaves the add-on record last. A run
## that is cut short therefore resumes at the next finished start.
const SEEDS := preload("res://scripts/boot/startup_bake_pack.gd")
const LOG := preload("res://scripts/boot/boot_progress_log.gd")
const CARRY := preload("res://scripts/boot/startup_bake_carry.gd")
const GUARD := preload("res://scripts/boot/boot_guard.gd")
const EXIT_TASKS := preload("res://scripts/boot/exit_task_drain.gd")
const ADDONS := "source523_addons.json"
const DESCRIPTOR := "source523_pack.json"
## The seeds inside game pack 47cdd35e (about 983 MB), by folder. No other
## folder of the pack is ever removed.
const PACK_SEEDS: Array[String] = [
	"f56b533f1532fb244d409da24fa02b34fc74c905f86b2cebcd1a9afa27476349",
	"cd16c07b8d00fbb23a2259a77c2f56b8c8a2389c94f7fdc4a39658b4bf5dbcef",
]
const PROOF := "startup_seed_proof.json"
const NODE_NAME := "StartupSeedCleanup"
## Play settles first, then a file every PAUSE_SECONDS (about 500 per seed).
const START_SECONDS := 60.0
const PAUSE_SECONDS := 0.25
## Waiting for fights to end before going on at SLOW_SECONDS per file.
const HELD_SECONDS := 300.0
const SLOW_SECONDS := 3.0
enum Fight {NONE, FIELD, BOSS}
## A provoked monster this near counts as the player's fight; the field's other
## hunters provoke monsters all the time.
const FIGHT_RADIUS := 900.0

var base: String = ""
var pins: PackedStringArray = []
var pause_seconds: float = PAUSE_SECONDS
var slow_seconds: float = SLOW_SECONDS
## True when nothing is left to do in this run (tests).
var done: bool = false
var plan_result: Dictionary = {}
var _wait: float = START_SECONDS
var _task: int = -1
var _result: Dictionary = {}
var _mutex: Mutex = Mutex.new()
var _folders: PackedStringArray = []
## Of the opened folder, smallest first.
var _files: PackedStringArray = []
var _file: String = ""
var _held: float = 0.0
## The step under way was started during a fight.
var _slow: bool = false
var _slowest_msec: int = 0
var _opened: bool = false
var _freed: int = 0
var _folder_freed: int = 0
var _skipped: int = 0
var _stopped: bool = false
## This build and these seeds, as PROOF names them.
var _build: String = ""
var _proven: bool = false
## This start may still write PROOF, once the world has stored a save.
var _proving: bool = false
var _world: Node
var _writes: int = 0
## One process proves a build at most once and never uses its own proof.
static var _proved_here: bool = false
## Variables only so tests can use their own files.
static var build_info: String = SEEDS.BUILD_INFO_PATH
static var pack_seeds: Array[String] = PACK_SEEDS.duplicate()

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
	node._build = build_id()
	var clean: bool = not node._build.is_empty() and missed_own().is_empty()
	node._proven = clean and not _proved_here and proven(installed, own, node._build)
	node._proving = clean and not node._proven and not _proved_here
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

## The running build: its version stamp changes with every update. "" without one.
static func build_id() -> String:
	var bytes: PackedByteArray = SEEDS._bounded_bytes(build_info, 4096)
	return "" if bytes.is_empty() else SEEDS._hash(bytes)

## The bakes this build's seeds hold that this start still had to do without.
## The log keeps the first names only; more misses than names count as one.
static func missed_own() -> PackedStringArray:
	var summary: Dictionary = LOG.summary()
	var missed: PackedStringArray = []
	for row: Array in summary.missed:
		for index: String in SEEDS._published.get("indexes", {}):
			if SEEDS._published.indexes[index].has(row[0]) and not missed.has(row[0]): missed.append(row[0])
	if int(summary.cache_misses) > (summary.missed as Array).size(): missed.append("unlisted")
	return missed

static func proven(installed: String, own: PackedStringArray, build: String) -> bool:
	var proof: Dictionary = _json(installed.path_join(PROOF))
	return not own.is_empty() and not build.is_empty() and proof.get("build") == build and _seed_list(proof.get("startup")) == own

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

## True when `own_names` has every bake of the pack seed at `directory`. The
## files count too: a removal cut short has no index any more.
static func _covered(directory: String, own_names: Dictionary) -> bool:
	var parent := DirAccess.open(directory.get_base_dir())
	if parent == null or not DirAccess.dir_exists_absolute(directory) or parent.is_link(directory.get_file()): return false
	if FileAccess.file_exists(directory.path_join(SEEDS.INDEX)):
		var entries: Dictionary = SEEDS._read_index(directory, directory.get_file())
		if entries.is_empty() or not own_names.has_all(entries.keys()): return false
	for file: String in DirAccess.get_files_at(directory):
		if file != SEEDS.INDEX and not (file.ends_with(".bin") and own_names.has(file.trim_suffix(".bin"))): return false
	return true

## {ok, reason, own, pack, previous, ahead: kept; remove: oldest first}.
## `is_proven`: no earlier seed is kept, nor PACK_SEEDS (removed last).
## Reads only; runs on a worker thread.
static func plan(installed: String, own: PackedStringArray, is_proven: bool = false) -> Dictionary:
	var folder: String = installed.path_join(SEEDS.FOLDER)
	if own.is_empty(): return {"ok": false, "reason": "no_sealed_receipt"}
	var own_names: Dictionary = {}
	for index: String in own:
		var held: Dictionary = SEEDS._read_index(folder.path_join(index), index)
		if not _complete(folder.path_join(index), held):
			return {"ok": false, "reason": "own_seed_incomplete"}
		own_names.merge(held)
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
	# An add-on can carry only the bakes it changes: the older folders that hold
	# all of those names and more are what it was added to.
	var last: int = kept
	while last >= 0 and last + 1 < generations.size() and _only_changes(generations[last], generations[last + 1]): last += 1
	if is_proven: last = -1
	var previous: PackedStringArray = []
	for at: int in range(generations.size() - 1, -1, -1):
		for row: Dictionary in generations[at]:
			if at <= last and at >= kept: previous.append(row.index)
			else: remove.append(row.index)
	if is_proven:
		for index: String in pack_seeds:
			if not pack.has(index) or own.has(index) or listed.has(index) or not _covered(folder.path_join(index), own_names): continue
			pack.remove_at(pack.find(index))
			remove.append(index)
	return {"ok": true, "reason": "", "own": own, "pack": pack, "previous": previous, "ahead": ahead, "remove": remove}

static func _names(generation: Array) -> Dictionary:
	var names: Dictionary = {}
	for row: Dictionary in generation: names.merge(row.names)
	return names

static func _only_changes(newer: Array, older: Array) -> bool:
	var changed: Dictionary = _names(newer)
	var base_names: Dictionary = _names(older)
	return changed.size() < base_names.size() and base_names.has_all(changed.keys())

static func _short(list: PackedStringArray) -> String:
	var out: PackedStringArray = []
	for index: String in list: out.append(index.left(8))
	return ",".join(out)

func _process(delta: float) -> void:
	if _installer_busy(): _stopped = true
	if _proving and not _stopped: _watch_save()
	if done:
		if not _proving or _stopped: queue_free()
		return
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
	if _wait > 0.0: return
	var fight: Fight = _fight()
	if fight == Fight.BOSS or (fight == Fight.FIELD and _held < HELD_SECONDS):
		_held += delta + pause_seconds
		_wait = pause_seconds
		return
	_slow = fight != Fight.NONE
	_next()

## The player has a target, or a provoked monster is near.
func _fight() -> Fight:
	var world: Node = get_tree().current_scene
	if world == null: return Fight.NONE
	var fight := Fight.NONE
	var target: Variant = world.get("auto_target")
	if is_instance_valid(target) and not bool(target.dead):
		if target.get("is_boss") == true: return Fight.BOSS
		fight = Fight.FIELD
	var player: Variant = world.get("player")
	var monsters: Variant = world.get("monsters_root")
	if not is_instance_valid(player) or not is_instance_valid(monsters): return fight
	for monster: Node in monsters.get_children():
		# By name: this file is loaded with the first screen, before the game's classes.
		var provoked: Variant = monster.get("aggro_remaining")
		if provoked is float and provoked > 0.0 and not bool(monster.get("dead")) \
			and monster.global_position.distance_to(player.global_position) < FIGHT_RADIUS:
			if monster.get("is_boss") == true: return Fight.BOSS
			fight = Fight.FIELD
	return fight

## Waits for the world of this start to store a save; its own counter goes up
## only after the written file was read back and matched.
func _watch_save() -> void:
	var world: Node = get_tree().current_scene
	var runtime: Variant = world.get("equipment_collections") if world != null else null
	var writes: Variant = runtime.get("save_writes") if runtime is Object else null
	if not writes is int: return
	if world != _world:
		_world = world
		_writes = writes
	elif writes > _writes and not str(runtime.get("_last_payload_hash")).is_empty():
		_proving = false
		# A bake first read in play may have been missed since the start.
		if not missed_own().is_empty(): return
		_proved_here = true
		var stored: bool = _write_json(base.path_join(PROOF), {"build": _build, "startup": Array(pins)})
		LOG.mark("startup_seed_proven", {"stored": stored, "own": _short(pins)})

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
		_proven = _proven and missed_own().is_empty()
		var is_proven: bool = _proven
		_start(func() -> void: _store({"plan": plan(installed, own, is_proven)}))
	elif _folders.is_empty(): _finish("finished")
	elif not _opened:
		var directory: String = _directory()
		_start(func() -> void: _store(_open_folder(directory)))
	elif not _files.is_empty():
		_file = _files[0 if _slow else -1]
		var path: String = _directory().path_join(_file)
		_start(func() -> void: _store(_remove_file(path)))
	else:
		var directory: String = _directory()
		_start(func() -> void: _store(_remove_folder(directory)))

func _directory() -> String:
	return base.path_join(SEEDS.FOLDER).path_join(_folders[0])

func _advance(result: Dictionary) -> void:
	_wait = slow_seconds if _slow else pause_seconds
	_slowest_msec = maxi(_slowest_msec, int(result.get("msec", 0)))
	if result.has("plan"):
		plan_result = result.plan
		LOG.mark("startup_seed_cleanup_plan", {"ok": plan_result.ok, "reason": plan_result.reason, "proven": _proven, "missed": ",".join(missed_own()).left(120), "own": _short(plan_result.get("own", PackedStringArray())),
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
		_folder_freed = 0
		_files = result.files
		_freed += int(result.bytes)
		_folder_freed += int(result.bytes)
	elif result.step == "file":
		_freed += int(result.bytes)
		_folder_freed += int(result.bytes)
		_files.remove_at(_files.find(_file))
	elif not _forget(_folders[0]): _finish("failed:record")
	else:
		LOG.mark("startup_seed_removed", {"seed": _folders[0].left(8), "freed_mb": _folder_freed >> 20, "game_pack": pack_seeds.has(_folders[0])})
		_folders.remove_at(0)
		_opened = false

## The index goes first: without it the folder is no seed to any reader.
static func _open_folder(directory: String) -> Dictionary:
	var parent := DirAccess.open(directory.get_base_dir())
	if parent == null or parent.is_link(directory.get_file()): return {"ok": false, "step": "open"}
	if not DirAccess.dir_exists_absolute(directory): return {"ok": true, "step": "open", "files": PackedStringArray(), "bytes": 0}
	var removed: Dictionary = _remove_file(directory.path_join(SEEDS.INDEX))
	if not removed.ok: return {"ok": false, "step": "open"}
	return {"ok": true, "step": "open", "files": _by_size(directory), "bytes": removed.bytes}

static func _by_size(directory: String) -> PackedStringArray:
	var rows: Array = []
	for name: String in DirAccess.get_files_at(directory): rows.append([FileAccess.get_size(directory.path_join(name)), name])
	rows.sort()
	return PackedStringArray(rows.map(func(row: Array) -> String: return row[1]))

static func _remove_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {"ok": true, "step": "file", "bytes": 0}
	var size: int = maxi(FileAccess.get_size(path), 0)
	var began: int = Time.get_ticks_msec()
	var removed: bool = DirAccess.remove_absolute(path) == OK
	return {"ok": removed, "step": "file", "bytes": size, "msec": Time.get_ticks_msec() - began}

static func _remove_folder(directory: String) -> Dictionary:
	return {"ok": not DirAccess.dir_exists_absolute(directory) or DirAccess.remove_absolute(directory) == OK, "step": "folder"}

## Takes a removed folder out of the add-on record; everything else in the
## record stays as it is. Main thread only, like the installer's own writes.
func _forget(index: String) -> bool:
	var path: String = base.path_join(ADDONS)
	var record: Dictionary = _json(path)
	if not record.get("startup") is Array: return false
	if not record.startup.has(index): return true # the game pack's own
	record.startup = (record.startup as Array).filter(func(value: Variant) -> bool: return value != index)
	return _write_json(path, record)

static func _write_json(path: String, value: Dictionary) -> bool:
	var pending: String = path + ".pending"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(value, "\t", true))
	file.flush()
	var status: Error = file.get_error()
	file.close()
	# A full disk can cut the file short without an error (save_file_writer.gd).
	if status == OK and FileAccess.get_size(pending) != JSON.stringify(value, "\t", true).to_utf8_buffer().size(): status = ERR_FILE_CANT_WRITE
	return status == OK and DirAccess.rename_absolute(pending, path) == OK

func _finish(reason: String) -> void:
	done = true
	LOG.mark("startup_seed_cleanup", {"result": reason, "freed_mb": _freed >> 20, "held_s": int(_held), "slowest_ms": _slowest_msec, "left": _folders.size() + _skipped})

func _exit_tree() -> void:
	if _task < 0: return
	EXIT_TASKS.untrack(_task)
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
