extends SceneTree
## Real loading controller integration with a synthetic, delayed destination.
## No original resource packs, character accounts, saves or rendering proof.
## Recovery note: roster-plan and timeout assertions were newly replayed from
## the parent's recorded requirements; this is not an exact old-file SHA claim.
const LOADER = preload("res://scripts/boot/loading_screen.gd")
const DESTINATION := "res://tests/fixtures/loading/delayed_ready.tscn"
var checks: int = 0
var failures: Array[String] = []
var events: Array[Dictionary] = []
var outcomes: Array[bool] = []
var premature_complete: bool = false
var observed_overlay: bool = false
var stable_waits: int = 0
var previous_wait_percent: int = -1

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _watch(loader: Control) -> void:
	loader.progress_changed.connect(func(value: Dictionary) -> void:
		events.append(value.duplicate(true))
		if int(value.percent) == 100:
			var target: Node = current_scene
			if target == null or not target.has_method("loading_readiness") or not target.call("loading_readiness").get("ready", false): premature_complete = true)
	loader.finished.connect(func(ok: bool) -> void: outcomes.append(ok))

## Bounded wait: at least 180 frames and up to 60 s of wall time. Headless
## frames are not capped, and with the original pack (--source523-pack) the
## loader really prepares the map and tile lists, which spans more than 180
## uncapped frames (the result was then never reached and the test ran into
## the 900 s CI timeout).
const WAIT_MIN_FRAMES: int = 180
const WAIT_MAX_MSEC: int = 60000

func _wait_outcome(loader: Control, expected: int) -> void:
	var started: int = Time.get_ticks_msec()
	var index: int = 0
	while index < WAIT_MIN_FRAMES or Time.get_ticks_msec() - started < WAIT_MAX_MSEC:
		index += 1
		if outcomes.size() >= expected: return
		if is_instance_valid(loader):
			var target: Node = current_scene
			if target != null and target.has_method("loading_readiness") and not target.call("loading_readiness").get("ready", false):
				var value: Dictionary = loader.snapshot()
				observed_overlay = observed_overlay or (loader.is_inside_tree() and loader.get_parent() is CanvasLayer and loader.get_parent().get_parent() == root)
				if str(value.current) == "scene_ready":
					if previous_wait_percent >= 0:
						check(int(value.percent) == previous_wait_percent and int(value.percent) < 100, "readiness wait advances no invented progress")
						stable_waits += 1
					previous_wait_percent = int(value.percent)
		await process_frame
	check(false, "loader completes within bounded fixture frames")

func _reset_observations() -> void:
	events.clear()
	outcomes.clear()
	premature_complete = false
	observed_overlay = false
	stable_waits = 0
	previous_wait_percent = -1

func _run() -> void:
	for variable: String in ["TWILIGHT_SOURCE523_IMAGES", "TWILIGHT_SOURCE_UI"]:
		OS.set_environment(variable, "")
		OS.set_environment(variable + "_SHA256", "")
	OS.set_environment("TWILIGHT_LOADING_TEST_REJECT_READY", "")
	OS.set_environment("TWILIGHT_LOADING_TEST_NEVER_READY", "")
	var planned: Array[Dictionary] = [{"id":"images"}, {"id":"ui"}, {"id":"maps"}, {"id":"tiles"}]
	# User decision 2026-11-13: loading finishes completely before the touch
	# that opens the character screen, so the roster also verifies maps/tiles.
	check(LOADER.plan_steps(planned, LOADER.CHARACTERS) == planned, "roster loading verifies every selected item, maps and tiles included")
	check(LOADER.plan_steps(planned, LOADER.MAIN) == planned, "Main keeps every selected verification item")
	check(planned.size() == 4, "planning leaves the pending verification list intact")
	# With the installed 523 pack its autoload (Source523Pack) writes this file
	# on start: the pack's map/tile manifests and an empty source_position.
	# A player's map selection would carry a position; none may exist here.
	var map_options := ConfigFile.new()
	var no_selection: bool = not FileAccess.file_exists(LOADER.PREBAKE.OPTIONS.PATH) \
		or (map_options.load(LOADER.PREBAKE.OPTIONS.PATH) == OK and map_options.get_value("play", "source_position", [0]) == [])
	check(no_selection, "test has isolated user data without map selection")
	# Fresh recovery regression: the prior measured hitch stays visible.
	LOADER.FRAME_HITCH._previous = {"schema":1,"hitches":2,"worst":[{"ms":345,"sections":[["world",200]]}]}
	var expected_hitch: String = LOADER.FRAME_HITCH.previous_line() + " · 기록 " + LOADER.FRAME_HITCH.PREV_NAME
	var origin := Node.new()
	origin.name = "SyntheticLobbyOrigin"
	root.add_child(origin)
	current_scene = origin
	check(quit_on_go_back, "the project keeps the engine's setting (a change would stop over-the-air updates)")
	var loader: Control = LOADER.open(self, "res://tests/fixtures/loading/absent_destination.tscn")
	check(not ResourceLoader.has_cached("res://scripts/ui/source523_image_assets.gd"),
		"opening the loading screen and checking icon availability does not load the game image owner")
	_watch(loader)
	check(not quit_on_go_back, "the first screen turns the engine's own quit on a back press off")
	var hitch_labels: Array[Node] = loader.find_children("*", "Label", true, false).filter(func(node: Node) -> bool: return (node as Label).text == expected_hitch)
	check(hitch_labels.size() == 1 and (hitch_labels[0] as Label).visible, "previous measured hitch diagnostic remains visible")
	check(hitch_labels.size() == 1 and (hitch_labels[0] as Label).autowrap_mode == TextServer.AUTOWRAP_WORD_SMART, "previous hitch diagnostic retains original word wrapping")
	check(LOADER.open(self, DESTINATION) == loader, "repeated open reuses the one active overlay")
	check(loader.title_after_loading, "the first loading shows the title after it finishes")
	await _wait_outcome(loader, 1)
	check(outcomes == [false], "missing destination emits explicit failure")
	check(current_scene == origin and not paused, "load failure preserves the previous scene and its pause state")
	# Without the pack nothing is verified before the scene load: 0 percent.
	# With it, the pack verification steps complete first (3 of 6, 50%); the
	# missing destination still fails at scene_load with no scene work done.
	var failed_at: Dictionary = loader.snapshot()
	var no_work: bool = int(failed_at.percent) == 0 if int(failed_at.completed) == 0 \
		else (str(failed_at.current) == "scene_load" and int(failed_at.scene_completed) == 0 and int(failed_at.completed) < int(failed_at.total) and int(failed_at.percent) < 100)
	check(failed_at.failed and no_work and not failed_at.ready, "missing destination never completes work")
	check(loader.get("_retry").visible, "load failure exposes retry")
	loader.destination = DESTINATION
	loader.call("_boot")
	await _wait_outcome(loader, 2)
	check(outcomes == [false, true], "retry uses the real controller and succeeds")
	# A wrong scene is a reported failure, never a script error that leaves the
	# test without its result (and the CI run waiting for its timeout).
	check(not premature_complete and current_scene != null and current_scene.has_method("loading_readiness") and current_scene.call("loading_readiness").ready, "100 and successful finish require explicit destination readiness")
	check(observed_overlay, "root overlay survives scene replacement")
	check(stable_waits >= 3, "delayed fixture exercises multiple frames with the same measured percent")
	check(loader.snapshot().percent == 100 and loader.snapshot().completed == loader.snapshot().total, "only the finished target completes the plan")
	check(paused, "target remains paused while the completed overlay is drawn")
	await process_frame
	await process_frame
	check(not is_instance_valid(loader) and not paused, "automatic close frees overlay and restores pause")
	check(is_instance_valid(current_scene), "automatic close leaves ready destination alive")
	# A destination can reject initialization after change_scene, too. Its
	# failure must keep progress below 100 until retry or explicit dismissal.
	_reset_observations()
	OS.set_environment("TWILIGHT_LOADING_TEST_REJECT_READY", "1")
	loader = LOADER.open(self, DESTINATION)
	_watch(loader)
	await _wait_outcome(loader, 1)
	check(outcomes == [false] and loader.snapshot().failed, "explicit readiness rejection emits failure")
	check(loader.snapshot().percent < 100 and not premature_complete, "failed deferred initialization cannot display 100")
	check(paused and loader.get("_dismiss").visible, "failed initialized target stays behind dismissible overlay")
	loader.call("_close")
	await process_frame
	await process_frame
	check(not paused and not is_instance_valid(loader), "dismissal restores pause and releases overlay")
	OS.set_environment("TWILIGHT_LOADING_TEST_REJECT_READY", "")
	# A destination that never opens its readiness gate must fail honestly,
	# offer recovery controls and restore pause after explicit dismissal.
	_reset_observations()
	OS.set_environment("TWILIGHT_LOADING_TEST_NEVER_READY", "1")
	loader = LOADER.open(self, DESTINATION)
	loader.readiness_timeout_msec = 1
	_watch(loader)
	await _wait_outcome(loader, 1)
	check(outcomes == [false] and loader.snapshot().failed, "missing readiness response reaches an explicit timeout failure")
	check(loader.snapshot().percent < 100 and not premature_complete, "readiness timeout cannot invent completion")
	check(loader.get("_retry").visible and loader.get("_dismiss").visible, "readiness timeout exposes retry and error dismissal")
	loader.call("_close")
	await process_frame
	await process_frame
	check(not paused and not is_instance_valid(loader), "timeout dismissal restores pause and releases overlay")
	OS.set_environment("TWILIGHT_LOADING_TEST_NEVER_READY", "")
	# Exercise Loading.tscn's own startup path. Destination is injected before
	# _ready, so no real Main or account/save code is executed by this test.
	_reset_observations()
	var target: Node = current_scene
	current_scene = null
	target.queue_free()
	var bank_path := "user://loading_unavailable_bank.json"
	var settings: String = LOADER.PREBAKE.SOURCE_BANK.SETTINGS
	var file := FileAccess.open(bank_path, FileAccess.WRITE)
	file.store_string("unverified input")
	file.close()
	file = FileAccess.open(settings, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema":1,"source_snapshot":"patch523","enabled":true,
		"manifest_path":bank_path,"manifest_sha256":"0".repeat(64),"tables_zip":"unused"}))
	file.close()
	var initial: Control = (load("res://scenes/boot/Loading.tscn") as PackedScene).instantiate()
	initial.destination = DESTINATION
	root.add_child(initial)
	current_scene = initial
	_watch(initial)
	await _wait_outcome(initial, 1)
	check(outcomes == [true] and not premature_complete, "initial Loading.tscn completes the explicit readiness contract")
	check(events.any(func(value: Dictionary) -> bool: return value.current == "sp2_manifest"), "an unverified optional bank runs without blocking entry")
	DirAccess.remove_absolute(settings)
	DirAccess.remove_absolute(bank_path)
	check(observed_overlay and initial.get_parent() is CanvasLayer, "initial scene reparents itself before replacing current_scene")
	await process_frame
	await process_frame
	check(not paused and not is_instance_valid(initial), "initial scene releases its overlay after readiness")
	# Entering the world from the character screen: progress only, no title.
	_reset_observations()
	var entering: Control = LOADER.open(self, DESTINATION, false)
	_watch(entering)
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	check(is_instance_valid(entering) and entering.get_node_or_null("TwilightConfirmation") == null, "loading ignores the phone's back button")
	check(not entering.title_after_loading, "the character screen's world loading skips the title")
	await _wait_outcome(entering, 1)
	await process_frame
	await process_frame
	check(not is_instance_valid(entering) and not paused, "world loading from the character screen closes by itself when ready")
	# Title stage: after loading, only the title picture stays until a touch.
	_reset_observations()
	var titled: Control = (load("res://scenes/boot/Loading.tscn") as PackedScene).instantiate()
	titled.destination = DESTINATION
	titled.title_in_headless = true
	var previous_scene: Node = current_scene
	current_scene = null
	if is_instance_valid(previous_scene): previous_scene.queue_free()
	root.add_child(titled)
	current_scene = titled
	_watch(titled)
	await _wait_outcome(titled, 1)
	for _frame: int in 6: await process_frame
	check(is_instance_valid(titled) and titled.is_awaiting_title(), "the title stays after loading until a touch")
	check(paused, "the ready scene stays paused behind the title")
	# The title offers the add-on installer so packs can be installed before
	# entering the game; a press on that button does not start the game.
	var addon_button: Button = titled.get_node_or_null("TitleAddonInstall") as Button
	if root.get_node_or_null("Source523Pack") != null:
		check(addon_button != null and addon_button.visible, "the title offers the add-on installer")
		if addon_button != null:
			var notices: Array[Node] = titled.get_children().filter(func(node: Node) -> bool: return node is Label and (node as Label).visible and (node as Label).anchor_top == 0.0 and not (node as Label).text.is_empty())
			check(not notices.is_empty() and notices.all(func(node: Node) -> bool: return (node as Label).get_global_rect().end.y <= addon_button.get_global_rect().position.y + 1.0), "the installer button covers neither the version nor the pack notice")
		if addon_button != null:
			var on_button := InputEventMouseButton.new()
			on_button.button_index = MOUSE_BUTTON_LEFT
			on_button.pressed = true
			on_button.position = addon_button.get_global_rect().get_center()
			titled._input(on_button)
			check(is_instance_valid(titled) and titled.is_awaiting_title() and paused, "a press on the installer button keeps the title")
	# The phone's back button and Escape ask whether to quit there; neither
	# starts the game and a second press is 취소.
	for way: String in ["back", "escape"]:
		for shown: bool in [true, false]:
			if way == "back": root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			else: preload("res://scripts/ui/back_key.gd").press_escape(root)
			for _frame: int in 4: await process_frame
			check(is_instance_valid(titled) and titled.is_awaiting_title() and paused, "%s keeps the title" % way)
			check((titled.get_node_or_null("TwilightConfirmation") != null) == shown, "%s: the quit prompt %s" % [way, "opens" if shown else "closes"])
	var touch := InputEventMouseButton.new()
	touch.button_index = MOUSE_BUTTON_LEFT
	touch.pressed = true
	touch.position = Vector2(100, 100)
	root.push_input(touch)
	await process_frame
	await process_frame
	check(not paused and not is_instance_valid(titled), "a touch closes the title and resumes the scene")
	OS.set_environment("TWILIGHT_LOADING_TEST_NEVER_READY", "")
	print("LOADING_SCREEN_RESULT " + JSON.stringify({"checks":checks,"failures":failures,"fixture":"synthetic_delayed_scene_only"}))
	quit(0 if failures.is_empty() else 1)
