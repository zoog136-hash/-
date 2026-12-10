extends SceneTree
## 시련의 탑 is closed (사용자 결정 2026-12-10, 3 "닫기"; trial_tower_closed.gd):
## the original floors have no monsters in the 523 tables, so no route enters
## the tower and the TWILIGHT "현재 지역 도전" adaptation is not offered.
## Always: the run service refuses every tower action, a run saved while it
## was open ends on load with no reward and no charge, and the dungeon window
## lists no 시련 tab. With --source523-pack=<root> (actual Main and the private
## UI pack): the opened original dungeon window has no 시련 tab and a request
## for it opens 특수 던전, the tower lists no floor, the world offers no tower
## host, and a saved active tower run is ended by an actual save load.
const CLOSED = preload("res://scripts/dungeons/trial_tower_closed.gd")
const RUNS = preload("res://scripts/dungeons/dungeon_run_service.gd")
const WINDOW = preload("res://scripts/ui/original_ui/source_main_dungeon_window.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("TRIAL_TOWER_CLOSED_FAIL: ", label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _pack_root() -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): return value.trim_prefix("--source523-pack=")
	return ""

func synthetic() -> void:
	check(CLOSED.CLOSED, "시련의 탑 is closed")
	var service = RUNS.new()
	var checked: Dictionary = service.check(4)
	check(not checked.ok and checked.reasons == [CLOSED.REASON], "every tower check is refused: " + str(checked))
	check(not service.buy_attempt(4).ok and not service.configure_local(true, 1).ok, "no attempt purchase and no local mode setting")
	var saved: Dictionary = RUNS.empty_state()
	saved.active = {"id":"tower:4:1","stage_id":4,"hard":false,"map_id":"aden_world","clock_contract":"twilight-local-kst05-v1","cycle":20000,"status":"active","counts":{"214":3},"events":{},"grantable_ids":[],"host_kind":"twilight_local","local_deadline":1800000000}
	saved.next_run = 2
	service.state = RUNS.empty_state()
	var restored: bool = service.restore(saved)
	check(restored and service.state.active.is_empty() and service.closed_on_load.get("id") == "tower:4:1", "a run saved while the tower was open ends on load: " + str(service.problem))
	check(service.state.next_run == 2, "the rest of the saved state is kept")
	var tabs: Array = WINDOW.TABS.map(func(t: Array) -> String: return str(t[0]))
	check(not tabs.has("tower") and WINDOW.shown_tabs() == WINDOW.TABS, "the dungeon window lists no 시련 tab: " + str(tabs))

func with_pack() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	check(QA.enter_game(world), "actual Main startup")
	await QA.wait_for_aden_source(self, world)
	check(world.source_dungeon_entries("tower", false).is_empty() and world.source_dungeon_entries("tower", true).is_empty(), "no tower floor is listed")
	check(world.source_dungeon_host_context(4).is_empty(), "the world offers no tower host (no TWILIGHT local mode)")
	var begun: Dictionary = world.source_dungeon_runs.begin(4)
	check(not begun.get("ok", true) and world.source_dungeon_runs.state.active.is_empty(), "a tower floor cannot begin: " + str(begun.get("reasons", [])))
	# The opened original dungeon window: no 시련 tab; a request for it opens 특수 던전.
	var view = load("res://scripts/dungeons/source_dungeon_view.gd").new()
	view.prepare_native(world, 4)
	var controller: Object = world.hud.original_main_ui_controller
	var opened: Dictionary = controller.try_open_dungeon_window(view, "tower", 0) if controller != null and controller.has_method("try_open_dungeon_window") else {}
	await process_frame
	var window: Object = controller.get("_dungeon_window") if controller != null else null
	evidence["window"] = {"opened":opened.get("ok", false), "tab":window.get("tab") if window != null else ""}
	if check(opened.get("ok", false) and window != null, "the original dungeon window opens: " + str(opened.get("code", ""))):
		check(str(window.tab) == "special", "a 시련 request opens 특수 던전: " + str(window.tab))
		check(not window._set_tab("tower").get("ok", true) and str(window.tab) == "special", "the 시련 tab cannot be selected")
		window.close()
	view.free()
	# An actual save load of a run saved while the tower was open: the run is
	# written into the saved JSON as an older save holds it (a save made now
	# refuses a run it cannot verify), then the game loads that file.
	var gold: int = int(world.gold)
	check(world._save_game(true) == OK, "a baseline save")
	var path: String = world.save_path()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if check(data is Dictionary and data.get("source_dungeon523") is Dictionary, "the save holds the dungeon run state"):
		var runs: Dictionary = data.source_dungeon523
		runs.active = {"id":"tower:4:%d" % int(runs.next_run),"stage_id":4,"hard":false,"map_id":str(world.active_map_id),"clock_contract":"twilight-local-kst05-v1","cycle":int(world.source_dungeon_local_cycle()),"status":"active","counts":{"214":0},"events":{},"grantable_ids":[],"host_kind":"twilight_local","local_deadline":int(Time.get_unix_time_from_system()) + 300}
		runs.next_run = int(runs.next_run) + 1
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(data)); file.close()
		world._load_game(true)
		evidence["closed_on_load"] = world.source_dungeon_runs.closed_on_load.get("id", "")
		check(not str(evidence.closed_on_load).is_empty() and world.source_dungeon_runs.state.active.is_empty() and not world.source_dungeon_runs.save_blocked and int(world.gold) == gold, "the load ends it with no reward or charge and the save stays usable: " + str(world.source_dungeon_runs.problem))
		check(world._save_game(true) == OK, "the next save writes the ended run")
	world.queue_free()
	await process_frame

func _run() -> void:
	synthetic()
	var skipped: bool = _pack_root().is_empty()
	if not skipped: await with_pack()
	print("TRIAL_TOWER_CLOSED_RESULT ", JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"pack_part":"skipped" if skipped else "run"}))
	quit(0 if failures.is_empty() else 1)
