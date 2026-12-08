extends SceneTree
## 메뉴 → 세이브 내보내기 (진단용): the exported copy is the committed save
## byte for byte, the save itself is never changed, a missing or broken save
## exports nothing, and the actual menu tile shows the result on the HUD.
## The Downloads publisher is replaced by a capture.
const EXPORT = preload("res://scripts/boot/save_copy_export.gd")
const QA = preload("res://tests/qa_class_selection.gd")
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
	# Actual Main: the tile exports the world's own save file (save_path():
	# profile namespace + per-character file), not a fixed path. Phone
	# 2026-12-08: "세이브 내보내기 실패: 저장 파일을 읽을 수 없습니다".
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world), "actual Main entry")
	world.set_process(false); world.save_timer = -100000
	check(world._save_game(true) == OK, "a committed save")
	var actual: String = world.save_path()
	published.clear()
	var tile: Dictionary = world.hud.export_save_copy(_capture, true)
	check(tile.get("ok",false) and str(tile.path) == actual, "the tile reads the world's save file %s: %s" % [actual, str(tile.get("message",""))])
	check(published.size() == 1 and published[0][1] == FileAccess.get_file_as_string(actual), "the copy is that file's text")
	check(str(world.hud.message_label.text).begins_with(EXPORT.DONE), "the HUD names the result: " + str(world.hud.message_label.text))
	var missing: Dictionary = EXPORT.export_copy("user://no_such_save_for_test.json", _capture, true)
	check(str(missing.message).contains("user://no_such_save_for_test.json"), "a failure names the path: " + str(missing.message))
	world.queue_free()
	await process_frame
	print("SAVE_COPY_EXPORT_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
