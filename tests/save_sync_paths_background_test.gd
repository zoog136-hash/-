extends SceneTree
## Quiet explicit saves remain direct even when the worker is enabled.
## Auto-hunting moves opt in through staged data. The moved position
## and its fee are one payload: a failed worker write keeps the previous file
## with BOTH the old position and the old fee, then re-saves the adopted
## state. Durable flushes (pause/quit, character lobby) and non-quiet manual
## saves stay synchronous. Any save restarts the periodic autosave clock.
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var _prior_files: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SAVE_SYNC_PATHS_BACKGROUND_FAIL: ", label)

func _initialize() -> void: call_deferred("run")

func disk(world: Node) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	return value if value is Dictionary else {}

func wait_worker(world: Node) -> void:
	while world.background_save_pending() and not WorkerThreadPool.is_task_completed(world._background_save_task): OS.delay_usec(200)

func run() -> void:
	var directory: String = ProjectSettings.globalize_path("user://")
	for name: String in DirAccess.get_files_at(directory):
		if name.begins_with("twilight_v20_save"): _prior_files[name] = FileAccess.get_file_as_bytes(directory.path_join(name))
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000.0
	check(QA.enter_game(world), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false); world.player.auto_enabled = false
	world.level = 99
	world.gold = 1234567
	check(world._save_game(true) == OK and not world.background_save_pending(), "headless default: a quiet explicit save is still direct")
	world.background_save_enabled = true
	world.background_transactions_enabled = true

	# 1. Quiet explicit save of already-changed live state must be durable.
	world.gold += 5
	var gold_a: int = int(world.gold)
	check(world._save_game(true) == OK and not world.background_save_pending(), "quiet explicit save returns only once written")
	check(not world.autosave_pending(), "explicit save leaves no worker pending")
	check(int(disk(world).get("gold", -1)) == gold_a and not world.background_save_pending(), "save_path() readers see the written file")

	# 2. Durable flush and manual save stay synchronous.
	world.gold += 1
	check(world._save_game_durable(true) == OK and not world.background_save_pending(), "durable flush is written before it returns")
	check(int(disk(world).get("gold", -1)) == int(world.gold), "durable flush is on disk")
	check(not world._save_sync_required, "durable flag is released")
	var staged_gold: int = int(world.gold) + 17
	check(world._save_game_durable(true, {"gold":staged_gold}) == OK and not world.background_save_pending(),
		"an explicitly durable staged result never enters the background queue")
	check(int(disk(world).get("gold", -1)) == staged_gold, "staged outcome is on disk before success")
	world.gold = staged_gold
	world.gold += 1
	check(world._save_game(false) == OK and not world.background_save_pending(), "non-quiet manual save is written before it returns")
	world._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(not world.background_save_pending(), "pause flush is synchronous")

	# 3. Autosave clock restarts on any save; a disabled clock stays disabled.
	world.save_timer = 42.0
	check(world._save_game(true) == OK, "save for the autosave clock")
	check(is_equal_approx(world.save_timer, 0.0), "a save restarts the periodic autosave clock")
	world._finish_background_save(true)
	world.save_timer = -100000.0
	check(world._save_game(true, {}, {}, false, true) == OK and world.save_timer < -1000.0, "a disabled autosave clock stays disabled")
	world._finish_background_save(true)

	# 4. Auto-hunting move: fee and destination in one worker write.
	check(world.auto_hunting_set_local_settings({"enabled": true, "end_inclusive": true,
		"search_order": "center_first", "gem_wallet_enabled": false, "allow_entry_area": false}).ok, "explicit movement policy")
	var quote: Dictionary = world.auto_hunting_movement_assessment(174, 882)
	# The move needs the installed Aden source field (not in every stage).
	# Without it the move must be refused before any save or charge.
	var movement: String = "exercised" if bool(quote.get("ok", false)) else "unavailable:" + str(quote.get("code", ""))
	if not bool(quote.get("ok", false)):
		var gold_now: int = int(world.gold)
		var sha_now: String = FileAccess.get_sha256(world.save_path())
		check(not bool(world.auto_hunting_move(174, 882).get("ok", true)) and int(world.gold) == gold_now
			and FileAccess.get_sha256(world.save_path()) == sha_now and not world.background_save_pending(),
			"an unavailable move charges and saves nothing")
	if bool(quote.get("ok", false)):
		var before_gold: int = int(world.gold)
		var before_position: Vector2 = world.player.global_position
		var moved: Dictionary = world.auto_hunting_move(174, 882)
		check(bool(moved.get("ok", false)) and world.background_save_pending() and world._background_save_transaction,
			"a move returns once the worker owns its transaction write")
		check(world.player.global_position == quote.destination and int(world.gold) == before_gold - int(quote.price),
			"the move adopts its destination and fee once")
		var written: Dictionary = disk(world)
		check(int(written.get("gold", -1)) == before_gold - int(quote.price), "fee is durable with the move")
		check(written.get("position") is Array and Vector2(float(written.position[0]), float(written.position[1])) == quote.destination,
			"destination is durable with the fee")
		# A failing worker write keeps the complete previous file: old place AND old fee.
		world._finish_background_save(true)
		var sha: String = FileAccess.get_sha256(world.save_path())
		var back: Dictionary = world.auto_hunting_movement_assessment(174, 882)
		check(not bool(back.get("ok", true)) and str(back.get("code", "")) == "ALREADY_THERE", "a second identical move is not charged")
		world.player.global_position = before_position
		world._save_game_durable(true)
		sha = FileAccess.get_sha256(world.save_path())
		var prior: Dictionary = disk(world)
		check(DirAccess.make_dir_absolute(world.save_path() + ".tmp") == OK, "temporary-file failure fixture")
		var gold_before_fail: int = int(world.gold)
		var failed_move: Dictionary = world.auto_hunting_move(174, 882)
		check(bool(failed_move.get("ok", false)) and world.background_save_pending(), "move handed to the worker")
		var job: Dictionary = world._background_save_job
		wait_worker(world)
		world._finish_background_save(true)
		check(int(job.get("error", OK)) != OK, "worker write failed")
		check(FileAccess.get_sha256(world.save_path()) == sha, "failed write keeps the previous complete file")
		var kept: Dictionary = disk(world)
		check(int(kept.get("gold", -1)) == int(prior.get("gold", -2)) and kept.get("position") == prior.get("position"),
			"the kept file has the old fee and the old position together")
		check(world.deferred_save.pending(), "the adopted move is queued for another save")
		DirAccess.remove_absolute(world.save_path() + ".tmp")
		check(world._save_game_durable(true) == OK, "retry succeeds")
		var retried: Dictionary = disk(world)
		check(int(retried.get("gold", -1)) == gold_before_fail - int(quote.price) and int(world.gold) == int(retried.gold)
			and Vector2(float(retried.position[0]), float(retried.position[1])) == quote.destination,
			"the retry writes the adopted fee and destination together, fee charged once")
		world._load_game(true)
		check(int(world.gold) == int(retried.gold) and world.player.global_position == quote.destination, "reload restores the moved state")
	world.queue_free()
	await process_frame
	for name: String in DirAccess.get_files_at(directory):
		if name.begins_with("twilight_v20_save") and not _prior_files.has(name): DirAccess.remove_absolute(directory.path_join(name))
	for name: String in _prior_files:
		var file := FileAccess.open(directory.path_join(name), FileAccess.WRITE)
		if file != null: file.store_buffer(_prior_files[name]); file.close()
	print("SAVE_SYNC_PATHS_BACKGROUND_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "movement": movement}))
	quit(0 if failures.is_empty() else 1)
