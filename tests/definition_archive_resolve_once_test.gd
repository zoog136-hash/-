extends SceneTree
## current523_definition_rows._open() resolves the original-definition archive
## once per frame: with the archive open, the same frame and an unchanged
## TWILIGHT_PATCH523_CONTENT it answers without touching the file system; a
## changed environment resolves again and reset() forgets the resolution.
## Synthetic stand-in archive, no original ZIP.
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DEFINITION_ARCHIVE_RESOLVE_ONCE_FAIL: ", label)

func _opened_reader() -> ZIPReader:
	var path: String = "user://definition_archive_resolve_once_stand_in.zip"
	var packer := ZIPPacker.new()
	packer.open(path)
	packer.start_file("stand_in.txt")
	packer.write_file("stand-in".to_utf8_buffer())
	packer.close_file()
	packer.close()
	var reader := ZIPReader.new()
	reader.open(path)
	return reader

func _initialize() -> void:
	var had: bool = OS.has_environment("TWILIGHT_PATCH523_CONTENT")
	var before: String = OS.get_environment("TWILIGHT_PATCH523_CONTENT")
	ROWS.reset()
	OS.set_environment("TWILIGHT_PATCH523_CONTENT", "user://definition_archive_resolve_once_missing.zip")
	check(not ROWS._open(), "a missing explicit archive does not open")
	# Stand in for an archive opened earlier in this frame.
	ROWS._archive = _opened_reader()
	ROWS._archive_path = "user://definition_archive_resolve_once_missing.zip"
	ROWS._resolved_frame = Engine.get_process_frames()
	ROWS._resolved_env = "1:user://definition_archive_resolve_once_missing.zip"
	check(ROWS._open(), "the same frame and environment reuse the open archive without resolving again")
	OS.set_environment("TWILIGHT_PATCH523_CONTENT", "user://definition_archive_resolve_once_other.zip")
	check(not ROWS._open(), "a changed environment resolves again")
	ROWS._archive = _opened_reader()
	ROWS._resolved_frame = Engine.get_process_frames() - 1
	ROWS._resolved_env = "1:user://definition_archive_resolve_once_other.zip"
	check(not ROWS._open(), "an earlier frame's resolution is not reused")
	ROWS.reset()
	check(ROWS._resolved_frame == -1 and ROWS._resolved_env == "" and ROWS._archive == null, "reset forgets the resolution")
	var source: String = FileAccess.get_file_as_string("res://scripts/resources/current523_definition_rows.gd")
	check(source.contains("static func _open_resolved(explicit: bool, path: String) -> bool:"), "the original resolution is unchanged under its own name")
	if had: OS.set_environment("TWILIGHT_PATCH523_CONTENT", before)
	else: OS.unset_environment("TWILIGHT_PATCH523_CONTENT")
	ROWS.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://definition_archive_resolve_once_stand_in.zip"))
	print("DEFINITION_ARCHIVE_RESOLVE_ONCE_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
