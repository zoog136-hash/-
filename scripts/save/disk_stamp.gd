extends RefCounted
## Cheap identity of a file this process wrote and hashed: [modified time,
## byte length]. A save used to SHA-256 the whole save file several times per
## save only to prove nobody else replaced it since our own write. While the
## stamp is the one taken right after that write, the file's recorded hash
## still stands; any other stamp (another writer, a restored copy, a different
## length or time) falls back to hashing the file as before.

## [] when the file is missing or cannot be opened.
static func of(path: String) -> Array:
	if not FileAccess.file_exists(path): return []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return []
	var length: int = file.get_length()
	file.close()
	return [FileAccess.get_modified_time(path), length]

## The recorded `hash` of `path` when `stamp` (taken with it) still matches,
## otherwise the file's current SHA-256 ("" when missing).
static func current_hash(path: String, stamp: Array, hash: String) -> String:
	if not FileAccess.file_exists(path): return ""
	if not hash.is_empty() and not stamp.is_empty() and stamp == of(path): return hash
	return FileAccess.get_sha256(path)
