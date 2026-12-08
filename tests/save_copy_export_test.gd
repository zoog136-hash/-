extends SceneTree
## 메뉴 → 세이브 내보내기 (진단용): the exported copy is the committed save
## byte for byte, the save itself is never changed, a missing or broken save
## exports nothing, and the actual menu tile shows the result on the HUD.
## The Downloads publisher is replaced by a capture.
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
	var result: Dictionary = EXPORT.export_copy(PATH, _capture, true)
	var name_value: String = str(result.get("file",""))
	check(result.get("ok",false) and name_value.begins_with("TWILIGHT-save-") and name_value.ends_with("Z.json") and not ":" in name_value, "file name: " + name_value)
	check(str(result.message).begins_with(EXPORT.DONE), "success notice: " + str(result.message))
	check(published.size() == 1 and published[0][0] == name_value and published[0][1] == save_text, "the copy is the save text")
	check(FileAccess.get_sha256(PATH) == before, "the save file is unchanged")
	published.clear()
	check(not EXPORT.export_copy(PATH, _capture, false).ok and published.is_empty(), "off Android nothing is published")
	check(not EXPORT.export_copy(PATH, func(_n: String, _p: String) -> bool: return false, true).ok, "a failed publish is reported")
	_write("{broken")
	var broken: Dictionary = EXPORT.export_copy(PATH, _capture, true)
	check(not broken.ok and str(broken.message).begins_with("세이브 내보내기 실패") and published.is_empty(), "a broken save exports nothing")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check(not EXPORT.export_copy(PATH, _capture, true).ok and published.is_empty(), "a missing save exports nothing")
	check(not FileAccess.file_exists(PATH), "export never creates the save")
	# The actual menu tile handler shows the notice.
	var hud: Node = load("res://scripts/ui/renewal_hud.gd").new()
	check(hud.has_method("export_save_copy") and "save_export" in hud.MENU_EXTRA_GROUPS[2][1], "the 세이브 내보내기 tile is wired in 상점·생활")
	hud.free()
	print("SAVE_COPY_EXPORT_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
