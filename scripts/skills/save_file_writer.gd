extends RefCounted

## Replacing a validated temporary file prevents a truncated skill migration
## from destroying the last save. The pre-migration copy is retained separately.
static func write(path: String, data: Dictionary) -> Error:
	# Source coordinates and Unix boss deadlines must survive JSON unchanged.
	return write_text(path, JSON.stringify(data, "", true, true))

## Same atomic temp-file replace for a payload the caller already serialised
## with the exact arguments above, so a large save is not stringified twice.
static func write_text(path: String, text: String) -> Error:
	return _write_text(path,text,null)

## Background snapshots may spend time staging while an external file changes.
## Check their original disk identity after flushing the temp, before replacing.
static func write_text_if_unchanged(path: String, text: String, expected_hash: String) -> Error:
	return _write_text(path,text,expected_hash)

## True for the errors a write gives when the device has no room left.
static func out_of_space(error: int) -> bool:
	return error == ERR_FILE_CANT_WRITE or error == ERR_FILE_CANT_OPEN

## A backup cut short by a full disk keeps the name of the save it copied
## (<save><suffix><sha256>), and every later start refused the load over it.
## `path` itself is intact (`sha`, `size`): drop its shorter copies, so the
## migration that needs one makes it again.
static func drop_short_backups(path: String, sha: String, size: int) -> int:
	var dropped: int = 0
	var folder: String = path.get_base_dir()
	var prefix: String = path.get_file() + "."
	for name: String in DirAccess.get_files_at(folder):
		if not name.begins_with(prefix) or not name.ends_with(sha): continue
		if FileAccess.get_size(folder.path_join(name)) >= size: continue
		if DirAccess.remove_absolute(folder.path_join(name)) == OK: dropped += 1
	return dropped

static func _write_text(path: String, text: String, expected_hash: Variant) -> Error:
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	var bytes: PackedByteArray = text.to_utf8_buffer()
	file.store_buffer(bytes)
	file.flush()
	var result := file.get_error()
	file.close()
	# FileAccess keeps up to 4 KB back. On a full disk that last part is lost
	# after the call that stored it, and get_error() still answers OK. The size
	# on disk decides: a shorter file never replaces the last good one.
	if result == OK and FileAccess.get_size(temporary) != bytes.size(): result = ERR_FILE_CANT_WRITE
	if result != OK:
		DirAccess.remove_absolute(temporary)
		return result
	if expected_hash != null:
		var current_hash: String=FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
		if current_hash != expected_hash or (current_hash.is_empty() and FileAccess.file_exists(path)):
			DirAccess.remove_absolute(temporary)
			return ERR_BUSY
	return DirAccess.rename_absolute(temporary, path)
