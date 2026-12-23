extends RefCounted
## Removes app data nothing reads any more (phone 2026-12: 22 GB of app data).
##
## Runs once when an install finishes and once per start (source523_pack.gd
## _ready, before any bake writer or seed adoption starts). Only derived or
## left-over files are removed, each class by an exact rule:
##   install     incoming-*.zip, startup-recovery-download.zip.part, a stale
##               source523_pack.pending.json / *.pending next to an active
##               descriptor, install_rows/ of a finished install
##   cooked      cooked/<other format tag>/ (older cooked generations)
##   feedback    cooked-feedback/<other id>/ and *.staging folders
##   startup     startup_bakes/<index>/ no pin of this build and no installed
##               game pack or add-on names (only with a game pack installed),
##               and unfinished *.part files inside kept ones
##               (seeds older add-ons left are taken out of that record by
##               startup_seed_cleanup.gd after a finished start)
##   replaced    a pack section folder (ui/, world_map/) a v2 add-on bound to this
##               pack (source523_addons.json entry with its pack_id) replaces from
##               its own folder; only with a finished install, the add-on's
##               manifest present and no other selection under that folder
##   bake        (start only) current523_bake generation files (<name>.g<16 hex>.bin) and
##               *.part files the bake's metadata does not point to
## Never touched: saves, settings, the installed originals and add-ons, the
## current cooked actors and feedback files, the boot guard's moved-aside
## caches (boot_guard.gd deletes those after the next finished start), OTA
## updates (updater.gd) and anything outside these folders.
## Paths are parameters so tests use their own folders.

const LOG := preload("res://scripts/boot/boot_progress_log.gd")
const PINS := preload("res://scripts/boot/cooked_actor_pins.gd")
const FORMAT := preload("res://scripts/resources/cooked_actor_format.gd")
const FEEDBACK := preload("res://scripts/boot/cooked_feedback_supplement.gd")
const STARTUP := preload("res://scripts/boot/startup_bake_pack.gd")
const BAKE_ROOT := "user://current523_bake"

## Last run's result: {category: {files, bytes}} (settings / tests).
static var last: Dictionary = {}

## `reason` is "install" or "boot". `keep_startup` adds index SHA-256s that
## must stay (the build pins the caller resolved for its source).
static func run(base: String, reason: String, keep_startup: PackedStringArray = PackedStringArray(), bake_root: String = BAKE_ROOT) -> Dictionary:
	var started: int = Time.get_ticks_msec()
	var result: Dictionary = {}
	var descriptor: Dictionary = _json(base.path_join("source523_pack.json"))
	var active: bool = not descriptor.is_empty()
	# install leftovers
	for name: String in _files(base):
		if (name.begins_with("incoming-") and name.ends_with(".zip")) or name == "startup-recovery-download.zip.part":
			_remove_file(base.path_join(name), "install", result)
		elif active and name.ends_with(".pending") or active and name == "source523_pack.pending.json":
			_remove_file(base.path_join(name), "install", result)
	if active and _install_complete(base, descriptor): _remove_tree(base.path_join("install_rows"), "install", result)
	# cooked generations
	if active:
		var cooked: String = base.path_join(PINS.COOKED_DIR)
		for name: String in _dirs(cooked):
			if name != FORMAT.FORMAT_TAG: _remove_tree(cooked.path_join(name), "cooked", result)
		var feedback: String = base.path_join(FEEDBACK.DIR)
		for name: String in _dirs(feedback):
			if name != FEEDBACK.ARCHIVE_SHA: _remove_tree(feedback.path_join(name), "feedback", result)
		for name: String in _dirs(base.path_join("cooked-feedback")):
			if name.ends_with(".staging"): _remove_tree(base.path_join("cooked-feedback").path_join(name), "feedback", result)
	# pack section folders a bound add-on replaced (e.g. ui50's ui/ under ui51)
	if active and descriptor.get("game_pack") is Dictionary and _install_complete(base, descriptor):
		_replaced(base, descriptor, _json(base.path_join("source523_addons.json")), result)
	# startup seeds
	var game: Variant = descriptor.get("game_pack")
	var startup_root: String = base.path_join(STARTUP.FOLDER)
	if game is Dictionary:
		var keep: Dictionary = {}
		for index: Variant in game.get("startup", []): keep[str(index)] = true
		for index: String in keep_startup: keep[index] = true
		var pin: Dictionary = STARTUP.pin()
		if not pin.is_empty(): keep[str(pin.index_sha256)] = true
		var addons: Dictionary = _json(base.path_join("source523_addons.json"))
		for index: Variant in addons.get("startup", []): keep[str(index)] = true
		for name: String in _dirs(startup_root):
			if not keep.has(name): _remove_tree(startup_root.path_join(name), "startup", result)
	for name: String in _dirs(startup_root):
		for file: String in _files(startup_root.path_join(name)):
			if file.ends_with(".part"): _remove_file(startup_root.path_join(name).path_join(file), "startup", result)
	# Bake generations nothing points to: at start only, before any writer
	# runs (an install can finish while a worker is still writing a bake).
	if reason == "boot": _bake(bake_root, result)
	last = result
	var fields: Dictionary = {"reason": reason, "ms": Time.get_ticks_msec() - started}
	for category: String in result:
		fields[category + "_files"] = result[category].files
		fields[category + "_mb"] = int(result[category].bytes) >> 20
	LOG.mark("user_data_gc", fields)
	return result

## Sections whose pack folder an add-on may make unused (presentation data
## only; selections fall back to nothing else inside these folders).
const REPLACEABLE: Array[String] = ["ui", "world_map"]

static func _replaced(base: String, descriptor: Dictionary, addons: Dictionary, result: Dictionary) -> void:
	var pack_id: String = str(descriptor.get("pack_id", ""))
	if pack_id.length() != 64: return
	for section: String in REPLACEABLE:
		var own: Variant = descriptor.get(section)
		var added: Variant = addons.get(section)
		if not own is Dictionary or not added is Dictionary or str(added.get("pack_id", "")) != pack_id: continue
		var folder: String = str(own.get("root", ""))
		var other: String = str(added.get("root", ""))
		if not folder.is_valid_filename() or folder in [".", ".."] or other.is_empty() or other == folder or other.begins_with(folder + "/"): continue
		var manifest: String = base.path_join(str(added.get("manifest", "")))
		if not str(added.get("manifest", "")).begins_with(other + "/") or not FileAccess.file_exists(manifest) or FileAccess.get_size(manifest) <= 0: continue
		if _shared(folder, section, descriptor) or _shared(folder, section, addons): continue
		_remove_tree(base.path_join(folder), "replaced", result)

## True when any other selection names something inside `folder`.
static func _shared(folder: String, section: String, entries: Dictionary) -> bool:
	for key: Variant in entries:
		var entry: Variant = entries[key]
		if key == section or not entry is Dictionary: continue
		for field: String in ["root", "manifest", "path"]:
			var value: String = str(entry.get(field, ""))
			if value == folder or value.begins_with(folder + "/"): return true
	return false

## Every part of the installed pack is recorded as done.
static func _install_complete(base: String, descriptor: Dictionary) -> bool:
	var state: Dictionary = _json(base.path_join("installed_parts.json"))
	return state.get("pack_id") == descriptor.get("pack_id") and state.get("done", []).size() >= int(state.get("parts", 1 << 30))

static func _bake(root: String, result: Dictionary) -> void:
	var files: PackedStringArray = _files(root)
	var current: Dictionary = {}
	for name: String in files:
		if not name.ends_with(".json"): continue
		var meta: Dictionary = _json(root.path_join(name))
		var file: Variant = meta.get("file")
		if file is String: current[file] = true
	for name: String in files:
		if name.ends_with(".part"):
			_remove_file(root.path_join(name), "bake", result)
			continue
		var generation: bool = name.ends_with(".bin") and name.contains(".g")
		if not generation or current.has(name): continue
		var token: String = name.get_slice(".g", name.get_slice_count(".g") - 1).trim_suffix(".bin")
		if token.length() == 16 and token.is_valid_hex_number(): _remove_file(root.path_join(name), "bake", result)

static func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path) or FileAccess.get_size(path) > 4 * 1024 * 1024: return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}

static func _files(path: String) -> PackedStringArray:
	return DirAccess.get_files_at(path) if DirAccess.dir_exists_absolute(path) else PackedStringArray()

static func _dirs(path: String) -> PackedStringArray:
	return DirAccess.get_directories_at(path) if DirAccess.dir_exists_absolute(path) else PackedStringArray()

static func _count(result: Dictionary, category: String, bytes: int) -> void:
	var row: Dictionary = result.get(category, {"files": 0, "bytes": 0})
	row.files = int(row.files) + 1
	row.bytes = int(row.bytes) + bytes
	result[category] = row

static func _remove_file(path: String, category: String, result: Dictionary) -> void:
	var size: int = FileAccess.get_size(path) if FileAccess.file_exists(path) else 0
	if DirAccess.remove_absolute(path) == OK: _count(result, category, maxi(size, 0))

static func _remove_tree(path: String, category: String, result: Dictionary) -> void:
	var dir := DirAccess.open(path)
	if dir == null: return
	dir.include_hidden = true
	for sub: String in dir.get_directories():
		if dir.is_link(sub): DirAccess.remove_absolute(path.path_join(sub))
		else: _remove_tree(path.path_join(sub), category, result)
	for file: String in dir.get_files(): _remove_file(path.path_join(file), category, result)
	DirAccess.remove_absolute(path)
