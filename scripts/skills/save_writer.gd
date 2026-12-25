extends RefCounted
## Only for current523_map_usage.gd, which the first autoload reads before the
## Updater mounts an update: the phone keeps its APK's copy of this file. Every
## other script uses save_file_writer.gd (tests/scripts_before_update_test.gd).
## Read when called, never preloaded, so the writer is the update's own.
static func _writer() -> Script: return load("res://scripts/skills/save_file_writer.gd")

static func write(path: String, data: Dictionary) -> Error:
	return _writer().write(path, data)

static func write_text(path: String, text: String) -> Error:
	return _writer().write_text(path, text)

static func write_text_if_unchanged(path: String, text: String, expected_hash: String) -> Error:
	return _writer().write_text_if_unchanged(path, text, expected_hash)
