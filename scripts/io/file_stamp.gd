extends RefCounted
## Size and modification time of a file whose bytes this process already read
## (and, for pinned inputs, verified by SHA-256). Equal stamps let a reader skip
## reading an unchanged file again; any change means the bytes are read again.
## Modification times have whole-second resolution, so a file modified in the
## current second gets no stamp (it is always read again): a later write in
## that same second would otherwise keep both size and time.
static func of(path: String) -> Array:
	if not FileAccess.file_exists(path): return []
	var modified: int = int(FileAccess.get_modified_time(path))
	if modified <= 0 or modified >= int(Time.get_unix_time_from_system()): return []
	return [FileAccess.get_size(path), modified]
