extends SceneTree
## Old maps were removed (2026-12-09, original 523 only). On the actual Main:
## a save still on an old map (here Oman 3F) that was not moved to 523 Aden -
## no 523 pack, so old_map_save_relocation523 does not run - is held: the
## load stops with "구 지도 저장: 원본 523 팩이 필요합니다 · 저장 파일을
## 보존합니다", saving is refused and the file keeps every byte. A save on the
## Aden host id is not held by this rule.
const QA := preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("OLD_MAP_SAVE_REFUSAL_FAIL: ", label)
	return ok

func _initialize() -> void:
	call_deferred("run")

func write_save(path: String, data: Dictionary) -> String:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	return FileAccess.get_sha256(path)

func run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	check(QA.enter_game(world), "actual Main entry")
	for i: int in 4: await process_frame
	check(world._save_game(true) == OK, "real initial save")
	var path: String = world.save_path()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if check(data is Dictionary, "the save parses"):
		var host_requested: bool = world.CURRENT523_HOST.requested()
		var old: Dictionary = (data as Dictionary).duplicate(true)
		old["map_id"] = "oman_03"
		old["position"] = [1200.0, 640.0]
		old["native_png_plan_sha256"] = "a".repeat(64)
		old["native_png_review_sha256"] = "a".repeat(64)
		old.erase("old_map_relocation523")
		var sha: String = write_save(path, old)
		world.source_save_blocked = false
		world.hud.message_label.text = ""
		world._load_game(true)
		if host_requested:
			# With the 523 pack the old save is moved to 523 Giran instead
			# (old_map_save_relocation523_test); this rule does not apply.
			check(not world.source_save_blocked, "with the 523 pack the old map save is moved, not held")
			print("VALIDATION_SCOPE 523 pack installed: the relocation path ran; the no-pack hold needs an install without the pack")
		else:
			check(world.source_save_blocked, "an unmoved old map save is held")
			check(str(world.hud.message_label.text).contains("구 지도 저장: 원본 523 팩이 필요합니다"), "the player is told why: " + str(world.hud.message_label.text))
			check(FileAccess.get_sha256(path) == sha, "loading did not touch the save file")
			check(world._save_game(true) != OK and FileAccess.get_sha256(path) == sha, "a held save is never written")
			# The same character on the Aden host id is not held by this rule.
			var aden: Dictionary = old.duplicate(true)
			aden["map_id"] = "aden_world"
			write_save(path, aden)
			world.source_save_blocked = false
			world.hud.message_label.text = ""
			world._load_game(true)
			check(not str(world.hud.message_label.text).contains("구 지도 저장"), "an Aden host save is not held as an old map save")
	world.queue_free()
	for i: int in 2: await process_frame
	print("OLD_MAP_SAVE_REFUSAL_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
