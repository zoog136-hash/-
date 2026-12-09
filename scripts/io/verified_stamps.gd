extends RefCounted
## SHA-256 results that survive a restart. A file whose bytes this device
## already hashed to the expected SHA-256 is not hashed again while its stamp
## (size and modification time, file_stamp.gd) is unchanged; any change, a
## missing record or another expected digest hashes the bytes as before, and
## a mismatch drops the record.
##
## Warm boots re-hashed about 360 MB on every start for the original main UI
## alone (original_ui.json 69 MB, its 108 MB scene bake and 2,026 original
## files, 182 MB) before the HUD could bind. The installer and the first open
## still hash every byte; later boots trust only an unchanged stamp of a file
## that hashed correctly here. A file modified in the current second gets no
## stamp (file_stamp.gd), so a write right after a check is always re-hashed.
##
## The record is one small JSON file in user://. It is read once per process
## and written back by flush() (callers flush after a batch of checks).
const STAMP = preload("res://scripts/io/file_stamp.gd")
const PATH := "user://verified_stamps.json"
const SCHEMA := "twilight-verified-stamps-v1"
## A bound on the record (each original UI file is one entry).
const LIMIT := 16384

static var _entries: Dictionary = {}
static var _loaded: bool = false
static var _dirty: bool = false
static var _mutex := Mutex.new()
## Hashes skipped / performed in this process (diagnostics and tests).
static var skipped: int = 0
static var hashed: int = 0
static var enabled: bool = true

static func _load_locked() -> void:
	if _loaded: return
	_loaded = true
	if not FileAccess.file_exists(PATH): return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary or parsed.get("schema") != SCHEMA or not parsed.get("entries") is Dictionary: return
	for path: Variant in parsed.entries:
		var entry: Variant = parsed.entries[path]
		if path is String and entry is Array and entry.size() == 3 and entry[0] is String and str(entry[0]).length() == 64:
			_entries[path] = [str(entry[0]), int(entry[1]), int(entry[2])]

## True when `path` hashes to `expected_sha` (lower-case hex). Hashes only
## when no unchanged verified stamp for that digest is on record.
static func matches(path: String, expected_sha: String) -> bool:
	if expected_sha.length() != 64: return false
	var key: String = ProjectSettings.globalize_path(path)
	var stamp: Array = STAMP.of(path)
	if enabled and not stamp.is_empty():
		_mutex.lock()
		_load_locked()
		var entry: Variant = _entries.get(key)
		var known: bool = entry is Array and entry[0] == expected_sha and entry[1] == stamp[0] and entry[2] == stamp[1]
		if known: skipped += 1
		_mutex.unlock()
		if known: return true
	var actual: String = FileAccess.get_sha256(path)
	_mutex.lock()
	hashed += 1
	_mutex.unlock()
	if actual != expected_sha:
		forget(path)
		return false
	# Stamp taken before the hash: a change during the read leaves another one.
	if enabled and not stamp.is_empty() and stamp == STAMP.of(path):
		_mutex.lock()
		_load_locked()
		if _entries.size() >= LIMIT and not _entries.has(key): _entries.clear()
		_entries[key] = [expected_sha, int(stamp[0]), int(stamp[1])]
		_dirty = true
		_mutex.unlock()
	return true

static func forget(path: String) -> void:
	var key: String = ProjectSettings.globalize_path(path)
	_mutex.lock()
	_load_locked()
	if _entries.erase(key): _dirty = true
	_mutex.unlock()

## Writes the record when it changed. Safe to call often.
static func flush() -> bool:
	_mutex.lock()
	if not _dirty:
		_mutex.unlock()
		return true
	var text: String = JSON.stringify({"schema": SCHEMA, "entries": _entries})
	_dirty = false
	_mutex.unlock()
	var temporary: String = PATH + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null: return false
	file.store_string(text)
	file.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(PATH)) == OK

## Drops every record (tests, and a repair that must re-hash everything).
static func clear() -> void:
	_mutex.lock()
	_entries.clear()
	_loaded = true
	_dirty = true
	skipped = 0
	hashed = 0
	_mutex.unlock()
	flush()
