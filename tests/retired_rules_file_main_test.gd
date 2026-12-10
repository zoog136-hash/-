extends SceneTree
## The private equipment-rules file install is retired (2026-12-10): rules are
## compiled from the installed original 523 definitions only. A profile that
## still holds the old active pointer and an installed rules folder must boot
## the actual Main without reading, trusting or deleting either of them, and
## the information screen has no rules-pack installer.
const QA = preload("res://tests/qa_class_selection.gd")
const POINTER := "user://patch523-equipment-active.json"
const RULES_DIR := "user://patch523-equipment/0000000000000000000000000000000000000000000000000000000000000000"
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RETIRED_RULES_FILE_FAIL: ", label)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	DirAccess.make_dir_recursive_absolute(RULES_DIR)
	var rules_path: String = RULES_DIR + "/rules.json"
	var stale_rules: String = JSON.stringify({"schema":"retired","recipes":{"patch523:1":{"id":"patch523:1"}}})
	var file: FileAccess = FileAccess.open(rules_path, FileAccess.WRITE)
	file.store_string(stale_rules)
	file.close()
	var pointer_text: String = JSON.stringify({"path":rules_path,"sha256":"0".repeat(64)})
	file = FileAccess.open(POINTER, FileAccess.WRITE)
	file.store_string(pointer_text)
	file.close()
	var pointer_sha: String = FileAccess.get_sha256(POINTER)
	var rules_sha: String = FileAccess.get_sha256(rules_path)
	var world: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	check(QA.enter_game(world), "actual Main boots with a leftover rules pointer and rules folder")
	await process_frame
	check(not world.has_method("install_patch523_equipment_file") and not world.get_script().get_script_constant_map().has("PATCH523_STORE"), "Main has no private rules-file installer")
	check(not world.patch523_equipment.recipes.has("patch523:1") and str(world.patch523_equipment.digest) != "0".repeat(64), "the leftover pointer's rules are never loaded")
	check(FileAccess.file_exists(POINTER) and FileAccess.get_sha256(POINTER) == pointer_sha, "the leftover pointer is kept unchanged (never deleted)")
	check(FileAccess.file_exists(rules_path) and FileAccess.get_sha256(rules_path) == rules_sha, "the leftover installed rules folder is kept unchanged (never deleted)")
	world.hud.open_patch523_equipment_info()
	await process_frame
	var info: Node = world.hud.workspace.find_child("Patch523EquipmentInfo", true, false) if world.hud.workspace != null else null
	check(info != null, "the equipment information screen still opens")
	if info != null:
		check(info.find_child("Patch523InstallPack", true, false) == null and info.find_child("Patch523PackSHA", true, false) == null and info.find_child("Patch523PackFileDialog", true, false) == null, "the information screen has no rules-pack installer, hash field or file picker")
		# The screen still builds its title and the craft catalog status row; the
		# installer status line is gone with the installer.
		var titled: bool = false
		for label: Node in info.find_children("*", "Label", true, false):
			if (label as Label).text == "원본523 장비 강화 정보": titled = true
		check(titled and info.find_child("Patch523CraftCatalogStatus", true, false) != null and info.find_child("Patch523PackInstallStatus", true, false) == null, "the information screen keeps its title and craft catalog status row without the installer status line")
	world.queue_free()
	await process_frame
	print("RETIRED_RULES_FILE_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
