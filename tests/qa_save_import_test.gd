extends SceneTree
## scripts/boot/qa_save_import.gd with actual Main and synthetic saves only
## (the delivered review save itself is never a fixture).
const IMPORT = preload("res://scripts/boot/qa_save_import.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const WRITER = preload("res://scripts/skills/save_writer.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("QA_SAVE_IMPORT_FAIL: ", label)

func _initialize() -> void: call_deferred("run")

func entry_for(path: String, text: String, label: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.WRITE); file.store_string(text); file.close()
	return {"path":path,"sha256":FileAccess.get_sha256(path),"label":label}

func run() -> void:
	check(not IMPORT.automatic_allowed(), "a test SceneTree never triggers the automatic import")
	var world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false); world.save_timer = -100000.0
	check(QA.enter_game(world), "actual class confirmation")
	world.player.set_physics_process(false); world.field_population.set_process(false)
	check(world._save_game(true) == OK, "current-format save")
	var current: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	# A save from before the "events" content domain existed (12-08 form).
	var old: Dictionary = current.duplicate(true)
	old.level = int(current.level) + 7
	if old.get("unconfirmed523") is Dictionary: old.unconfirmed523.domains = {}
	var entry: Dictionary = entry_for("user://qa_import_ok.json", JSON.stringify(old), "합성 검수 세이브")
	world.level = 5
	check(world._save_game(true) == OK, "the player's own current save")
	var before_sha: String = FileAccess.get_sha256(world.save_path())
	check(IMPORT.pending([entry]) == entry, "an unrecorded pinned import is pending")
	var staged: Dictionary = IMPORT.stage(entry, world.save_path())
	check(staged.get("ok", false) and FileAccess.get_sha256(world.save_path()) == entry.sha256, "the import replaces the save file exactly")
	check(FileAccess.file_exists(str(staged.get("backup",""))) and FileAccess.get_sha256(str(staged.backup)) == before_sha, "the previous save is backed up byte for byte")
	world._load_game(true)
	var done: Dictionary = IMPORT.finish(world, staged)
	check(done.ok and int(world.level) == int(old.level) and str(world.job_class) == str(old.job_class), "a save without the later events domain loads as the imported character")
	check(IMPORT.pending([entry]).is_empty(), "an applied import is never applied again")
	var marker: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IMPORT.marker_path(entry.sha256)))
	check(marker.get("status") == "applied" and marker.get("backup") == staged.backup, "the marker records the applied import and its backup")
	# A changed file (SHA) or unreadable JSON is refused with nothing changed.
	var kept: String = FileAccess.get_sha256(world.save_path())
	var wrong: Dictionary = entry_for("user://qa_import_sha.json", JSON.stringify(old), "SHA 불일치")
	wrong.sha256 = "0".repeat(64)
	var refused: Dictionary = IMPORT.stage(wrong, world.save_path())
	check(not refused.ok and str(refused.reason).contains("SHA") and FileAccess.get_sha256(world.save_path()) == kept, "a different file is refused and the save is untouched")
	var broken: Dictionary = entry_for("user://qa_import_bad.json", "{not json", "손상 세이브")
	refused = IMPORT.stage(broken, world.save_path())
	check(not refused.ok and FileAccess.get_sha256(world.save_path()) == kept and IMPORT.pending([broken]).is_empty(), "unreadable JSON is refused once and the save is untouched")
	# A save the load refuses: the previous save comes back.
	var blocked: Dictionary = current.duplicate(true)
	blocked.unconfirmed523 = {"schema":99}
	var refusal: Dictionary = entry_for("user://qa_import_blocked.json", JSON.stringify(blocked), "보호되는 세이브")
	staged = IMPORT.stage(refusal, world.save_path())
	check(staged.get("ok", false), "a parseable save is staged")
	world._load_game(true)
	done = IMPORT.finish(world, staged)
	check(not done.ok and FileAccess.get_sha256(world.save_path()) == kept and str(done.message).contains("기존 세이브 유지"), "a refused load restores the previous save and says why")
	var restored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(IMPORT.marker_path(refusal.sha256)))
	check(restored.get("status") == "restored" and not str(restored.get("reason","")).is_empty(), "the marker records the restore and its reason")
	print("QA_SAVE_IMPORT_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
