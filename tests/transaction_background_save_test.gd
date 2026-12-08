extends SceneTree
## Transactions (staged payloads) are checked and snapshotted on the main
## thread and written by the worker (user decision 2026-11-30: no synchronous
## saves). save_path() finishes a pending write first, so every reader of the
## save file sees what the game last wrote. Headless keeps direct writes.
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var _prior_files: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("TRANSACTION_BACKGROUND_SAVE_FAIL: ", label)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var directory: String = ProjectSettings.globalize_path("user://")
	for name: String in DirAccess.get_files_at(directory):
		if name.begins_with("twilight_v20_save"): _prior_files[name] = FileAccess.get_file_as_bytes(directory.path_join(name))
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false); world.player.auto_enabled = false
	check(world._save_game(true) == OK, "direct save while headless")
	world.background_save_enabled = true
	world.background_transactions_enabled = true
	var staged_gold: int = int(world.gold) + 37
	var started: int = Time.get_ticks_usec()
	var saved: Error = world._save_game(true, {"gold": staged_gold})
	var main_usec: int = Time.get_ticks_usec() - started
	check(saved == OK and world.background_save_pending(), "a transaction returns once the worker owns its write")
	check(not world.autosave_pending(), "a pending transaction write is not an autosave (taps wait instead of refusing)")
	check(int(world.gold) != staged_gold, "the staged value is not adopted by the save itself")
	world.gold = staged_gold
	var path: String = world.save_path()
	check(not world.background_save_pending(), "save_path() finishes the pending write first")
	var disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(disk is Dictionary and int((disk as Dictionary).get("gold", -1)) == staged_gold, "the file holds the transaction")
	var staged_book: Dictionary = world.monsterbook523.export_state()
	staged_book["snapshot_test_extension"] = {"counts":[2,3]}
	check(world._save_game(true, {"monsterbook523":staged_book}) == OK and world.background_save_pending(),
		"an already-detached transaction snapshot transfers to the worker")
	staged_book.snapshot_test_extension.counts[0]=99
	disk = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(disk is Dictionary and disk.monsterbook523.snapshot_test_extension.counts==[2.0,3.0],
		"later changes to a caller-owned nested array cannot change the written transaction")
	check(world._save_game(true, {"twilight_not_a_save_field": 1}) != OK and not world.background_save_pending(), "a refused transaction starts no write")
	check(world._save_game(true, {}, {}, false, true) == OK and world.autosave_pending(), "an autosave is reported as one")
	world.save_path()
	check(world.background_save_pending(), "save_path() leaves an autosave's timing unchanged")
	world._finish_background_save(true)
	world.background_transactions_enabled = false
	check(world._save_game(true, {"gold": staged_gold + 1}) == OK and not world.background_save_pending(), "with transactions off the worker, the direct write is unchanged")
	world.queue_free()
	for name: String in DirAccess.get_files_at(directory):
		if name.begins_with("twilight_v20_save") and not _prior_files.has(name): DirAccess.remove_absolute(directory.path_join(name))
	for name: String in _prior_files:
		var file := FileAccess.open(directory.path_join(name), FileAccess.WRITE)
		if file != null: file.store_buffer(_prior_files[name]); file.close()
	print("TRANSACTION_BACKGROUND_SAVE_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "main_usec": main_usec}))
	quit(0 if failures.is_empty() else 1)
