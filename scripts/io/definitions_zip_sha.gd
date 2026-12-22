extends RefCounted
## SHA-256 checks of the 25 MB original definitions archive without hashing
## it again in every reader (523 warm launch: about nine full reads of the
## same file, one per reader).
##
## The shared definitions reader (current523_definition_rows.gd) hashes the
## archive when it opens it, once per process, so the first launch after an
## install or update measures the new file. A reader asking about that same
## path, with the same size, gets the measured value. Any other path goes
## through verified_stamps.gd: hashed unless this device already hashed
## exactly these bytes to the expected digest and the file's size and
## modification time are unchanged since.
const DEFINITIONS := preload("res://scripts/resources/current523_definition_rows.gd")
const STAMPED := preload("res://scripts/io/verified_stamps.gd")

## Diagnostics and tests: answers taken from the shared reader / hashed here.
static var shared_reused: int = 0
static var hashed: int = 0

## The shared reader's measured SHA-256 for `path`, or "" when it has not
## opened that path in this process or the file's size differs from what it
## measured. Never opens the archive itself.
static func shared_sha256(path: String) -> String:
	if DEFINITIONS._archive == null or DEFINITIONS._verified_sha.length() != 64: return ""
	if ProjectSettings.globalize_path(path) != ProjectSettings.globalize_path(DEFINITIONS._archive_path): return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return ""
	var size: int = int(file.get_length())
	file = null
	return DEFINITIONS._verified_sha if size == DEFINITIONS._verified_bytes else ""

## The archive's SHA-256: the shared reader's value when it applies, else the
## file's bytes hashed here.
static func sha256(path: String) -> String:
	var shared: String = shared_sha256(path)
	if not shared.is_empty():
		shared_reused += 1
		return shared
	hashed += 1
	return FileAccess.get_sha256(path)

## True when `path` hashes to `expected` (see the header for what is reused).
static func matches(path: String, expected: String) -> bool:
	if expected.length() != 64 or not FileAccess.file_exists(path): return false
	var shared: String = shared_sha256(path)
	if not shared.is_empty():
		shared_reused += 1
		return shared == expected
	hashed += 1
	var ok: bool = STAMPED.matches(path, expected)
	STAMPED.flush()
	return ok
