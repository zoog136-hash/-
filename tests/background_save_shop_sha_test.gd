extends SceneTree
## The previous-save re-read check (#1099 records the verified file after a
## background save) and the save.trim / save.precheck stage markers kept for
## the phone performance record.
const CHECK = preload("res://scripts/save/previous_save_check.gd")

var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("BACKGROUND_SAVE_SHOP_SHA_FAIL: ", label)

func _initialize() -> void:
	var path: String = "user://background_save_shop_sha_test.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{\"source_shop\":{}}")
	file.close()
	var sha: String = FileAccess.get_sha256(path)
	check(CHECK.needs_reading(path, ""), "an unknown file is read")
	check(not CHECK.needs_reading(path, sha), "the file last written with shop state is not read again")
	var source: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(source.contains("_shop_key_saved_sha = verified_sha if job.get(\"has_source_shop\", false) else \"\""), "a completed background save records the verified file (#1099)")
	check(source.contains("FRAME_HITCH.detail_next(\"save.trim\"") and source.contains("FRAME_HITCH.detail(\"save.precheck\""), "trim and precheck stages are recorded")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("BACKGROUND_SAVE_SHOP_SHA_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
