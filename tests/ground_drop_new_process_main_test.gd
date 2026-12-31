extends "res://tests/ground_drop_after_restart_main_test.gd"
## The same over a real restart: a character of a new account saves with what
## two bosses left on the floor, then a second process of the game enters with
## that save and takes every piece. Needs the original pack and an empty
## profile.
##   godot --headless --path . --script res://tests/ground_drop_new_process_main_test.gd -- --source523-pack=<root>
const ACCOUNT := preload("res://scripts/characters/account_store.gd")
const CLASSES := preload("res://scripts/characters/class_catalog.gd")
const SECOND := "--second-start="
const TAKEN := "GROUND_DROP_SECOND_START "

func run() -> void:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(SECOND):
			await _second(value.trim_prefix(SECOND))
			return
	if PRESENCE.absent(self, "GROUND_DROP_NEW_PROCESS_RESULT", "floor drops of a boss taken by a second start of the game"): return
	if OS.get_environment("TWILIGHT_CHARACTER_REGRESSION_ISOLATED") != "1" or FileAccess.file_exists(ACCOUNT.DEFAULT_PATH):
		printerr("GROUND_DROP_NEW_PROCESS_FAIL a fresh isolated profile is required")
		quit(2)
		return
	await _first()
	print("GROUND_DROP_NEW_PROCESS_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func _enter(id: String) -> bool:
	var store := ACCOUNT.new()
	if not check(store.open().get("ok", false) and store.select_character(id).get("ok", false), "the lobby selects the character"): return false
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.save_timer = -100000
	await QA.wait_for_aden_source(self, world)
	for i: int in 10: await process_frame
	world.field_population.set_process(false)
	world.player.set_auto_enabled(false)
	return check(ACCOUNT.session.id == id and not bool(world.source_save_blocked), "the game runs on the save")

func _first() -> void:
	var classes := CLASSES.new()
	var store := ACCOUNT.new()
	if not check(classes.configure() and store.open().get("ok", false), "class tables and a new account"): return
	var made: Dictionary = store.create_character("바닥확인", 1, 1, classes)
	if not check(made.get("ok", false), "a character") or not await _enter(str(made.id)): return
	var left: int = 0
	for boss: int in BOSSES:
		for entry: Dictionary in left_by(boss):
			left += int(world._spawn_ground_drop(str(entry.item_name), world.player.global_position, 1, "restart", D.ground_metadata(entry)) != null)
	if not check(left >= 6 and world._save_game_durable(true) == OK, "%d pieces on the floor are saved" % left): return
	world.queue_free()
	for i: int in 4: await process_frame
	var output: Array = []
	var arguments: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/ground_drop_new_process_main_test.gd", "--"]
	arguments.append_array(OS.get_cmdline_user_args())
	arguments.append(SECOND + str(made.id))
	var code: int = OS.execute(OS.get_executable_path(), arguments, output, true)
	var line: String = ""
	for part: String in "\n".join(output).split("\n"):
		if part.begins_with(TAKEN): line = part.trim_prefix(TAKEN)
	var second: Variant = JSON.parse_string(line) if not line.is_empty() else null
	evidence["second start"] = second
	if not check(code == 0 and second is Dictionary, "the game starts again (exit %d)" % code): return
	check(second.failures.is_empty() and int(second.taken) == left and int(second.floor) == 0, "all %d pieces are taken: %s" % [left, second])

func _second(id: String) -> void:
	var taken: int = 0
	var said: Array = []
	if await _enter(id):
		for boss: int in BOSSES: check(not D.data().npcs.has(str(boss)), "%d has not appeared" % boss)
		for view: Button in world.ground_loot.views.values():
			var record: Dictionary = world.ground_loot.records[str(view.get_meta("id"))]
			view.set("visible_since", Time.get_ticks_msec() - 900)
			world.player.global_position = Vector2(record.position[0], record.position[1])
			world.hud.message_label.text = ""
			if world._collect_ground_drop(view): taken += 1
			else: said.append(world.hud.message_label.text)
	print(TAKEN, JSON.stringify({"taken":taken, "floor":world.ground_loot.records.size() if world != null else -1, "refusals":said, "failures":failures}))
	quit(0)
