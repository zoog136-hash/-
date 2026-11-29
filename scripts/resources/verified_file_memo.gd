extends RefCounted
## In-process record of files whose bytes were already SHA-256 verified.
## A later read of the same path skips hashing again only while the file is
## unchanged since that verification (same size and modified time) and the
## caller expects the same digest; any change hashes the bytes as before.
## Original UI atlas pages were re-hashed (~30 ms each on PC) every time a
## window decoded them again after the page cache released them.
static var _verified: Dictionary = {}
const LIMIT: int = 4096

static func _stamp(path: String) -> Array:
	if not FileAccess.file_exists(path): return []
	return [FileAccess.get_size(path), FileAccess.get_modified_time(path)]

## True when `path` was verified as `expected_sha` and is unchanged since.
static func known(path: String, expected_sha: String) -> bool:
	var entry: Variant = _verified.get(path)
	if not entry is Array or str(entry[0]) != expected_sha: return false
	var stamp: Array = _stamp(path)
	return not stamp.is_empty() and stamp == [entry[1], entry[2]]

## Records that `path` hashed to `sha` at its current size and time.
static func remember(path: String, sha: String) -> void:
	var stamp: Array = _stamp(path)
	if stamp.is_empty(): return
	if _verified.size() >= LIMIT and not _verified.has(path): _verified.clear()
	_verified[path] = [sha, stamp[0], stamp[1]]

static func forget(path: String) -> void:
	_verified.erase(path)

static func clear() -> void:
	_verified.clear()
