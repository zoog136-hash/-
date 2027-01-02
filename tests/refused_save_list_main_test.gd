extends SceneTree
## A save whose contents a check refuses while the character list accepts it
## (통합 점검 2027-01-02). Actual Main and the real Loading, with or without the pack:
## Loading never opens the empty character behind it, it is never saved, and the
## player goes back to the character list and enters another character. A
## collection notice that still waits for its next page when the player leaves for
## the list ends there without a script error.
const MARK := "REFUSED_SAVE_LIST_RESULT"
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const WRITER = preload("res://scripts/skills/save_writer.gd")
const LOADER = preload("res://scripts/boot/loading_screen.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
class Catalog extends RefCounted:
	var problem: String = ""
	func profile(id: int, gender: int) -> Dictionary:
		return {"name": ACCOUNT.JOBS[id], "stats": {"str": 16, "dex": 13, "con": 16, "int": 8, "wis": 7, "cha": 8}, "source": {"ID": id}} if ACCOUNT.JOBS.has(id) and gender in [1, 2] else {}
## Counts the script errors of the run.
class Errors extends Logger:
	var told: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT: told.append("%s:%d %s %s %s" % [file, line, function, code, rationale])
var errors := Errors.new()
var checks: int = 0
var failures: Array[String] = []
var path: String
var outcomes: Array[bool] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("REFUSED_SAVE_LIST_FAIL: ", label)
	return ok

func _initialize() -> void:
	OS.add_logger(errors)
	run.call_deferred()

func run() -> void:
	await story()
	OS.remove_logger(errors)
	print(MARK, " ", JSON.stringify({"checks": checks, "failures": failures, "pack": PRESENCE.definitions()}))
	quit(0 if failures.is_empty() else 1)

func frames(count: int) -> void:
	for i: int in count: await process_frame

func world() -> Node:
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w); current_scene = w
	w.save_timer = -1000000.0
	for i: int in 4000:
		if w._boot_loading_finished: break
		await process_frame
	await frames(5)
	return w

func gone(w: Node) -> void:
	w._finish_background_save(true)
	w.queue_free(); current_scene = null
	await frames(5)

func put(data: Dictionary) -> String:
	check(WRITER.write(path, data) == OK, "the save is written")
	return FileAccess.get_sha256(path)

func story() -> void:
	var w: Node = await world()
	path = w.save_path()
	if not check(not FileAccess.file_exists(path), "an empty profile"): return
	QA.enter_game(w)
	await frames(10)
	w.level = 77; w.gold = 5555
	if not check(w._save_game(true) == OK, "the first save"): return
	await gone(w)
	var store: RefCounted = ACCOUNT.new()
	store.path = path
	store.open()
	check(store.migrate_legacy().get("ok", false), "it becomes an account")
	var first: String = store.open().characters[0].id
	var second: Dictionary = store.create_character("새요정", 2, 2, Catalog.new())
	if not check(second.get("ok", false) and store.select_character(second.id).ok, "a second character"): return
	w = await world()
	check(w.job_class == "요정" and not w.loading_readiness().get("save_refused", false), "a good save of a new character is accepted")
	check(w._save_game(true) == OK, "and saved")
	await gone(w)
	check(store.open().ok and store.select_character(first).ok, "back to the first")
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	ACCOUNT.expand(good)
	# Each owner's check refuses in its own way; the world must not need to know whose.
	for field: String in ["title523", "growth96", "half_elixir523", "monsterbook523", "patch523_transaction_rng"]:
		var broken: Dictionary = good.duplicate(true)
		broken[field] = {"schema": 77}
		var sealed: Dictionary = ACCOUNT.seal_payload(broken)
		if not check(sealed.get("ok", false), "%s: the account accepts it" % field): continue
		var sha: String = put(sealed.payload)
		var opened: Dictionary = store.open()
		if not check(opened.ok and store.select_character(first).ok, "%s: the list shows it as usual: %s" % [field, opened.get("problem", "")]): continue
		sha = FileAccess.get_sha256(path)
		w = await world()
		var answer: Dictionary = w.loading_readiness()
		check(int(w.level) != 77 and answer.failed and not answer.ready and answer.get("save_refused", false), "%s: Loading is told the save was refused: %s" % [field, answer])
		check(w._save_game(true) != OK and w._save_game(true, {}, {}, false, true) != OK, "%s: the empty character is not saved" % field)
		w._notification(NOTIFICATION_APPLICATION_PAUSED)
		w._finish_background_save(true)
		check(FileAccess.get_sha256(path) == sha, "%s: the file keeps every byte" % field)
		if field != "title523": await gone(w); continue
		await gone(w)
		await on_loading(field, sha)
	# The same world goes on once a good save is loaded.
	var mended: Dictionary = ACCOUNT.seal_payload(good.duplicate(true))
	put(mended.payload)
	store.open(); store.select_character(first)
	w = await world()
	check(int(w.level) == 77 and not w.loading_readiness().get("save_refused", false) and w._save_game(true) == OK, "the good save loads and saves")
	await leave_with_notice(w)
	for name: String in DirAccess.get_files_at(path.get_base_dir()):
		if name.begins_with(path.get_file()): DirAccess.remove_absolute(path.get_base_dir().path_join(name))

## The real screen over the refused save, its button, and the other character.
func on_loading(field: String, sha: String) -> void:
	var empty := Node.new()
	root.add_child(empty); current_scene = empty
	var loader: Control = LOADER.open(self, LOADER.MAIN, false)
	loader.finished.connect(func(ok: bool) -> void: outcomes.append(ok))
	var until: int = Time.get_ticks_msec() + 300000
	while outcomes.is_empty() and Time.get_ticks_msec() < until: await process_frame
	check(outcomes == [false] and paused, "%s: Loading stops: %s" % [field, outcomes])
	var words: Array = loader.find_children("*", "Label", true, false).map(func(label: Node) -> String: return label.text)
	check(words.any(func(text: String) -> bool: return "저장 파일은 그대로 보존했습니다" in text), "%s: the player is told: %s" % [field, words])
	var button: Button = loader.find_child("ToCharacterList", true, false)
	check(loader._retry.visible and loader._dismiss.visible == not PRESENCE.definitions(), "%s: 다시 시도 stays, the empty character is offered only on the way to a missing pack" % field)
	if not check(button != null and button.visible, "%s: 캐릭터 목록으로 is there" % field): loader._close(); return
	var world_id: int = current_scene.get_instance_id()
	button.pressed.emit(); button.pressed.emit()
	until = Time.get_ticks_msec() + 60000
	while (is_instance_valid(loader) or current_scene == null or not current_scene.has_method("_show_roster")) and Time.get_ticks_msec() < until: await process_frame
	check(current_scene != null and current_scene.has_method("_show_roster") and not is_instance_id_valid(world_id) and not is_instance_valid(loader) and not paused, "%s: the list opens, the world is gone and nothing stays paused" % field)
	check(FileAccess.get_sha256(path) == sha, "%s: leaving writes nothing" % field)
	current_scene.queue_free(); current_scene = null
	await frames(5)

## Two pages of effects: the second still waits when the scene is left.
func leave_with_notice(w: Node) -> void:
	w.hud._queue_collection_notice("컬렉션 완성 · 시험", PackedStringArray(["공격 +1", "방어 +1", "명중 +1"]))
	await frames(3)
	check(w.hud._collection_notices.size() == 1, "a page waits")
	var before: int = errors.told.size()
	check(w.return_to_character_lobby(), "the player leaves: %s" % w.hud.message_label.text)
	var id: int = w.get_instance_id()
	for i: int in 600:
		if not is_instance_id_valid(id): break
		await process_frame
	await frames(10)
	check(errors.told.size() == before, "no script error on leaving: %s" % str(errors.told.slice(before)))
	check(not is_instance_id_valid(id), "the world is gone")
	if current_scene != null: current_scene.queue_free(); current_scene = null
	await frames(3)
