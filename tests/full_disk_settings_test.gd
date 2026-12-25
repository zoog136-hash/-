extends "res://tests/game_pack_install_test.gd"
## A device with no room left must not cost the settings or the install record
## (tests/full_disk_save_test.gd has the same for the character save). The game
## runs again in a child process with a real file size limit:
## - screen, sound and option settings keep the last stored file, and the same
##   change is stored once there is room again;
## - the map position keeps its file whole and the run goes on with its values;
## - an install whose record cannot be written stops with the reason, keeps the
##   parts recorded before, and goes on when the same file is picked again.
const WINDOW = preload("res://scripts/ui/original_ui/source_main_option_window.gd")
const PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const OPTIONS = preload("res://scripts/maps/current523_aden_play_options.gd")
const RENEWAL = preload("res://scripts/ui/renewal_settings.gd")

func _initialize() -> void:
	if "--limited" in OS.get_cmdline_user_args(): run_limited.call_deferred()
	else: relaunch.call_deferred()

## Past the limit a write gets SIGXFSZ; ignored, it fails like a full disk.
func relaunch() -> void:
	var output: Array = []
	# execute() hands a piped command to sh: no $ or " may be in it.
	var code: int = OS.execute("bash", ["-c", "trap '' XFSZ; exec '%s' --headless --path '%s' --script res://tests/full_disk_settings_test.gd -- --limited" % [
		OS.get_executable_path(), ProjectSettings.globalize_path("res://")]], output, true)
	print("".join(output))
	quit(code)

func room(bytes: int) -> void:
	var limit: String = "unlimited" if bytes < 0 else str(bytes)
	check(OS.execute("prlimit", ["--pid", str(OS.get_process_id()), "--fsize=%s:unlimited" % limit]) == 0, "file size limit set")

func run_limited() -> void:
	settings_part()
	map_part()
	await install_part()
	for failure: String in failures: printerr("FULL_DISK_SETTINGS_FAIL: ", failure)
	print("FULL_DISK_SETTINGS_RESULT ", JSON.stringify({"passed":failures.is_empty(), "checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

func settings_part() -> void:
	var window = WINDOW.new()
	var panel = RENEWAL.new()
	var cases: Array = [
		["sound", WINDOW.SETTINGS_PATH, "audio", "volume", 40.0, func() -> void: window._store_volume(40.0)],
		["screen", WINDOW.SETTINGS_PATH, "visual", "limit_effect_count", true, func() -> void: window._store_visual({"limit_effect_count":true})],
		["panel", RENEWAL.SETTINGS_PATH, "interface", "combat_log", false, func() -> void: panel._store("interface", "combat_log", false)],
		["option", PREFS.OPTION_PATH, PREFS.SECTION, "full_disk", "on", func() -> void: PREFS.store("full_disk", "on")],
	]
	for row: Array in cases:
		room(-1)
		var before := ConfigFile.new()
		before.set_value("kept", "text", "가나다")
		before.set_value(row[2], row[3], "before")
		before.save(row[1])
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(row[1])
		panel.config = ConfigFile.new(); panel.config.load(RENEWAL.SETTINGS_PATH)
		PREFS.reload_saved()
		room(0)
		row[5].call()
		check(FileAccess.get_file_as_bytes(row[1]) == bytes, "%s: no room: the stored settings stay" % row[0])
		room(-1)
		row[5].call()
		before.set_value(row[2], row[3], row[4])
		before.save("user://full_disk_expected.cfg")
		check(FileAccess.get_file_as_bytes(row[1]) == FileAccess.get_file_as_bytes("user://full_disk_expected.cfg"), "%s: with room again the same file as before this change" % row[0])
	for path: String in [WINDOW.SETTINGS_PATH, PREFS.OPTION_PATH, "user://full_disk_expected.cfg"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	if window is Node: window.free()
	panel.free()

## Where the player is on the 523 map: written at every start and every move.
func map_part() -> void:
	if FileAccess.file_exists(OPTIONS.PATH): DirAccess.remove_absolute(OPTIONS.PATH)
	var tables: String = BASE + ".tables"
	write_file(tables, "tables".to_utf8_buffer())
	var selected: Dictionary = {"environment":{}, "bank":{}, "start_land_id":4, "tables":tables,
		"maps":{"raw_root":"/raw", "tile_root":"/tile", "source_manifest_sha256":"a".repeat(64), "tile_manifest_sha256":"b".repeat(64)}}
	PACK.apply(selected)
	var here: Dictionary = OPTIONS.read()
	here.source_position = [100.5, 200.5]
	check(here.enabled and OPTIONS.write(here) == OK, "the start selects the map")
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(OPTIONS.PATH)
	room(0)
	check(str(PACK.apply(selected).get("reason", "")) != "source523_pack_map_settings_unwritable" and FileAccess.get_file_as_bytes(OPTIONS.PATH) == bytes, "no room: a start leaves the same file alone")
	var there: Dictionary = here.duplicate(true)
	there.native_land_id = 22701; there.source_position = [300.5, 400.5]
	check(not OPTIONS.take_unsaved_notice(), "nothing to tell yet")
	check(OPTIONS.write(there) == OK and OPTIONS.read() == OPTIONS.validate(there), "no room: the move goes on with its values: %s" % [OPTIONS.read()])
	check(FileAccess.get_file_as_bytes(OPTIONS.PATH) == bytes, "no room: the stored file stays whole")
	check(OPTIONS.take_unsaved_notice() and not OPTIONS.take_unsaved_notice(), "told once")
	check(OPTIONS.write(here) == OK and OPTIONS.read().native_land_id == 4 and not OPTIONS.take_unsaved_notice(), "no room: moving back too, not told again")
	room(-1)
	check(OPTIONS.write(there) == OK and OPTIONS._unsaved.is_empty() and OPTIONS.read() == OPTIONS.validate(there), "with room again the next move is stored")
	for path: String in [OPTIONS.PATH, tables]: DirAccess.remove_absolute(path)

func install_part() -> void:
	remove_tree(BASE)
	DirAccess.make_dir_recursive_absolute(BASE.path_join("in"))
	var pack_id: String = "ef".repeat(32)
	for part: int in [2, 3]:
		write_part(BASE.path_join("in/g%d.zip" % part), pack_id, part, 3, {"maps/part%d.bin" % part:PackedByteArray([part])})
	var target: String = BASE.path_join("root")
	var node: Node = new_node(target, "tables".to_utf8_buffer())
	await install(node, [BASE.path_join("in/g2.zip")])
	var record: String = target.path_join("installed_parts.json")
	var stored: String = FileAccess.get_file_as_string(record)
	check(node._state().get("done", []) == [2], "one part is recorded: " + stored)
	room(0)
	check(not node._save_state({"pack_id":pack_id, "parts":3, "done":[2, 3]}) and FileAccess.get_file_as_string(record) == stored, "no room: the record stays")
	room(-1)
	# Only the record cannot be written.
	DirAccess.make_dir_absolute(record + ".tmp")
	await install(node, [BASE.path_join("in/g3.zip")])
	check(FileAccess.get_file_as_string(record) == stored and node._status.text.contains("저장 공간을 비운 뒤"), "the install stops with the reason: " + node._status.text)
	DirAccess.remove_absolute(record + ".tmp")
	await install(node, [BASE.path_join("in/g3.zip")])
	check(node._state().get("done", []) == [2, 3] and FileAccess.file_exists(target.path_join("maps/part3.bin")), "the same file picked again goes on")
	node.queue_free()
	remove_tree(BASE)
