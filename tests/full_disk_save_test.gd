extends SceneTree
## A device with no room left must not cost the character save.
## FileAccess keeps up to 4 KB back, so on a full disk the end of a file is lost
## while every call still answers OK. The game runs again in a child process with
## a real file size limit (RLIMIT_FSIZE), which cuts a write short exactly there:
## - save_writer.gd: a write cut short is an error, the last good file stays
##   byte for byte, no temporary file is left, and the same write works after;
## - Main: direct and background saves keep the file, the player is told once,
##   no extra retry is queued, and saving works again in the same run;
## - a save that is there but cannot be read is kept: nothing overwrites it,
##   Loading stops with the reason, and the lobby offers no new character;
## - a backup cut short is made again instead of refusing every later load.
const WRITER = preload("res://scripts/skills/save_file_writer.gd")
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PROBE: String = "user://full_disk_probe.json"
var checks: int = 0
var failures: Array[String] = []
var world: Node

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("FULL_DISK_SAVE_FAIL: ", label)
	return condition

func _initialize() -> void:
	if "--limited" in OS.get_cmdline_user_args(): run.call_deferred()
	else: relaunch.call_deferred()

## Past the limit a write gets SIGXFSZ; ignored, it fails like a full disk.
func relaunch() -> void:
	var output: Array = []
	# execute() hands a piped command to sh: no $ or " may be in it.
	var code: int = OS.execute("bash", ["-c", "trap '' XFSZ; exec '%s' --headless --path '%s' --script res://tests/full_disk_save_test.gd -- --limited" % [
		OS.get_executable_path(), ProjectSettings.globalize_path("res://")]], output, true)
	print("".join(output))
	quit(code)

func room(bytes: int) -> void:
	var limit: String = "unlimited" if bytes < 0 else str(bytes)
	check(OS.execute("prlimit", ["--pid", str(OS.get_process_id()), "--fsize=%s:unlimited" % limit]) == 0, "file size limit set")

func put(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes); file.close()

func writer_part() -> void:
	var old: String = JSON.stringify({"level":77})
	for row: Array in [[61, 0], [4091, 0], [5021, 4096], [9021, 8192], [90000, 8192]]:
		var text: String = JSON.stringify({"이름":"가".repeat(3), "pad":"x".repeat(int(row[0]))}, "", true, true)
		room(-1)
		check(WRITER.write_text(PROBE, old) == OK, "the first file is written")
		room(int(row[1]))
		for expected: Variant in [null, old.sha256_text()]:
			var error: Error = WRITER.write_text(PROBE, text) if expected == null else WRITER.write_text_if_unchanged(PROBE, text, expected)
			check(WRITER.out_of_space(error), "%s: a write cut short is an error: %s" % [row, error_string(error)])
			check(FileAccess.get_file_as_string(PROBE) == old, "%s: the last good file stays" % [row])
			check(not FileAccess.file_exists(PROBE + ".tmp"), "%s: no temporary file is left" % [row])
		room(-1)
		check(WRITER.write_text(PROBE, text) == OK and FileAccess.get_file_as_bytes(PROBE) == text.to_utf8_buffer(), "%s: with room again the exact bytes are written" % [row])
	DirAccess.remove_absolute(PROBE)

func start() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world); current_scene = world
	world.save_timer = -1000000.0
	for i: int in 40: await process_frame

func stop() -> void:
	world._finish_background_save(true)
	world.queue_free()
	for i: int in 5: await process_frame

func save(background: bool) -> Error:
	var error: Error = world._save_game(true, {}, {}, false, background)
	world._finish_background_save(true)
	return error

func run() -> void:
	writer_part()
	await start()
	var path: String = world.save_path()
	for name: String in DirAccess.get_files_at(path.get_base_dir()):
		if name.begins_with(path.get_file()): DirAccess.remove_absolute(path.get_base_dir().path_join(name))
	check(not world.save_file_unreadable, "no save file: a new character starts as before")
	QA.enter_game(world)
	for i: int in 30: await process_frame
	world.background_save_enabled = true
	world.level = 77; world.gold = 5555555
	check(save(false) == OK, "ordinary save")
	var good: PackedByteArray = FileAccess.get_file_as_bytes(path)
	check(good.size() > 4096, "the save is longer than one buffer: %d" % good.size())
	world.gold = 6666666
	room(good.size() / 4096 * 4096)
	for background: bool in [false, true]:
		world._no_space_notice_at = -world.NO_SPACE_NOTICE_MSEC
		world.deferred_save.cancel()
		for turn: int in 2:
			world.hud.message_label.text = ""
			save(background)
			check(FileAccess.get_file_as_bytes(path) == good, "no room (background %s): the last good save stays" % background)
			check((world.hud.message_label.text == world.NO_SPACE_NOTICE) == (turn == 0), "no room (background %s): told once, not again: %s" % [background, world.hud.message_label.text])
		check(not world.deferred_save.pending(), "no room (background %s): no extra retry" % background)
		check(str(world.patch523_owner_state_problem).is_empty() and not world.equipment_collections.save_blocked, "no room (background %s): saving is not blocked" % background)
	room(-1)
	check(save(true) == OK and int(JSON.parse_string(FileAccess.get_file_as_string(path)).gold) == 6666666, "with room again the same run saves in the background")
	world.gold = 7777777
	check(save(false) == OK and int(JSON.parse_string(FileAccess.get_file_as_string(path)).gold) == 7777777, "and directly")
	good = FileAccess.get_file_as_bytes(path)
	await stop()
	# A backup of these very bytes that was cut short.
	var sha: String = FileAccess.get_sha256(path)
	var short_copy: String = path + ".pre-test-" + sha
	var whole_copy: String = path + ".pre-whole-" + sha
	var other_copy: String = path + ".pre-test-" + "0".repeat(64)
	put(short_copy, good.slice(0, 4096)); put(whole_copy, good); put(other_copy, good.slice(0, 10))
	await start()
	check(int(world.level) == 77 and int(world.gold) == 7777777 and not world.source_save_blocked, "the save loads after a restart")
	check(not FileAccess.file_exists(short_copy) and FileAccess.get_file_as_bytes(whole_copy) == good and FileAccess.file_exists(other_copy), "only the short copy of this save is dropped")
	await stop()
	# Files an earlier version left cut short.
	for broken: PackedByteArray in [PackedByteArray(), good.slice(0, 4096), "[1,2]".to_utf8_buffer()]:
		put(path, broken)
		await start()
		check(world.source_save_blocked and world.save_file_unreadable, "%d bytes: the start is stopped" % broken.size())
		check(world.loading_readiness().reason == world.UNREADABLE_SAVE and not world.loading_readiness().ready, "%d bytes: Loading gives the reason: %s" % [broken.size(), world.loading_readiness()])
		for background: bool in [false, true]: check(save(background) != OK, "%d bytes: saving is refused" % broken.size())
		world._notification(NOTIFICATION_APPLICATION_PAUSED)
		world._finish_background_save(true)
		check(FileAccess.get_file_as_bytes(path) == broken, "%d bytes: the file is not overwritten" % broken.size())
		var store = ACCOUNT.new(); store.path = path
		check(not store.open().ok and FileAccess.get_file_as_bytes(path) == broken, "%d bytes: the lobby refuses it too" % broken.size())
		await stop()
	put(path, good)
	await start()
	check(int(world.level) == 77 and not world.source_save_blocked and save(false) == OK, "a readable file loads and saves")
	await stop()
	for name: String in DirAccess.get_files_at(path.get_base_dir()):
		if name.begins_with(path.get_file()): DirAccess.remove_absolute(path.get_base_dir().path_join(name))
	print("FULL_DISK_SAVE_RESULT ", JSON.stringify({"passed":failures.is_empty(), "checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
