extends SceneTree
## A completed background save records the file it wrote with shop state, as a
## synchronous save does, so the next save does not re-read and parse the
## whole previous save file on the main thread (source_shop prepare_load).
## A failed background save forgets it. The save stages carry trim/precheck
## markers for the phone performance record.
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
	var start: int = source.find("func _finish_background_save(wait: bool) -> void:")
	var body: String = source.substr(start, source.find("\nfunc ", start + 10) - start)
	check(body.contains("if completed == OK and bool(job.get(\"has_shop\",false)) and str(equipment_collections.get(\"_disk_path\"))==str(job.path):") and body.contains("_shop_key_saved_sha=str(equipment_collections.get(\"_disk_hash\"))"), "a completed background save records the written file")
	check(body.find("_shop_key_saved_sha=\"\"") > body.find("job[\"error\"]=completed"), "a failed background save forgets it")
	check(source.contains("\"has_shop\":data.has(SOURCE_SHOP.SAVE_KEY)"), "the job knows whether it carries shop state")
	check(source.contains("FRAME_HITCH.detail_next(\"save.trim\"") and source.contains("FRAME_HITCH.detail(\"save.precheck\""), "trim and precheck stages are recorded")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("BACKGROUND_SAVE_SHOP_SHA_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
