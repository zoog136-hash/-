extends SceneTree
## 진단용 세이브 내보내기: the exported copy is the committed save byte for
## byte, the save itself is never changed, and a missing or broken save
## exports nothing. The Downloads publisher is replaced by a capture.
const EXPORT = preload("res://scripts/boot/save_copy_export.gd")
const PATH: String = "user://save_copy_export_test.json"
var checks: int = 0
var failures: Array[String] = []
var published: Array = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SAVE_COPY_EXPORT_FAIL: ", label)

func _initialize() -> void: _run.call_deferred()

func _capture(name_value: String, payload: String) -> bool:
	published.append([name_value, payload])
	return true

func _write(text: String) -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _run() -> void:
	var save_text: String = JSON.stringify({"version":20,"inventory":{"이계의 파편":5000},"item_instances":{}})
	_write(save_text)
	var before: String = FileAccess.get_sha256(PATH)
	var name_value: String = EXPORT.export_copy(PATH, _capture)
	check(name_value.begins_with("twilight_save_") and name_value.ends_with("Z.json") and not ":" in name_value, "file name: " + name_value)
	check(published.size() == 1 and published[0][1] == save_text, "the copy is the save text")
	check(FileAccess.get_sha256(PATH) == before, "the save file is unchanged")
	published.clear()
	_write("{broken")
	check(EXPORT.export_copy(PATH, _capture).is_empty() and published.is_empty(), "a broken save exports nothing")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check(EXPORT.export_copy(PATH, _capture).is_empty() and published.is_empty(), "a missing save exports nothing")
	check(not FileAccess.file_exists(PATH), "export never creates the save")
	check(EXPORT.export_copy(PATH, func(_n: String, _p: String) -> bool: return false).is_empty(), "a failed publish reports nothing")
	print("SAVE_COPY_EXPORT_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
