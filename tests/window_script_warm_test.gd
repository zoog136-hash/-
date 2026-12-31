extends SceneTree
## Everyday window scripts are read on a worker while the player is in play
## (source_window_script_warm.gd), so the first open of a window compiles
## nothing in the tap. Counts what a first open still has to read, and checks
## that a bound HUD stays cold at start, while the class choice is shown and
## while the world is held.
const HUD_PATH := "res://scripts/ui/original_ui/source_main_hud.gd"
const WARM_PATH := "res://scripts/ui/original_ui/source_window_script_warm.gd"
const ITEM_BOOK := "res://scripts/ui/original_ui/source_main_item_book_window.gd"
## The windows of the phone record's input stalls (523.2278).
const TAPPED: Array[String] = [
	"res://scripts/ui/original_ui/source_main_item_tooltip.gd",
	ITEM_BOOK,
	"res://scripts/ui/original_ui/source_main_skill_window.gd",
	"res://scripts/ui/original_ui/source_main_store_window.gd",
	"res://scripts/ui/renewal_shop.gd",
	"res://scripts/ui/original_ui/source_main_shop_window.gd",
	"res://scripts/ui/original_ui/source_main_quest_window.gd",
	"res://scripts/ui/original_ui/source_main_change_window.gd",
	"res://scripts/dungeons/source_dungeon_view.gd",
	"res://scripts/ui/original_ui/source_main_schedule_window.gd",
	"res://scripts/ui/original_ui/source_main_attendance_window.gd",
	"res://scripts/ui/original_ui/source_main_refine_window.gd",
	"res://scripts/ui/renewal_warehouse.gd",
]

class FixtureWorld extends Node:
	func _process(_delta: float) -> void: pass

class FixtureHud extends Node:
	var class_picker_initial := true

var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WINDOW_SCRIPT_WARM_FAIL: ", label)

func _cold() -> Array:
	return TAPPED.filter(func(path: String) -> bool: return not ResourceLoader.has_cached(path))

func _run() -> void:
	var world := FixtureWorld.new()
	root.add_child(world)
	world.set_process(false)
	var hud := FixtureHud.new()
	world.add_child(hud)
	var controller: Node = (load(HUD_PATH) as Script).new()
	controller._hud = weakref(hud)
	controller._coordinates = Node2D.new()
	controller.add_child(controller._coordinates)
	hud.add_child(controller)
	controller.set_process(false)
	var all_cold: int = TAPPED.size()
	check(_cold().size() == all_cold, "loading the HUD reads no window script")
	var step := func(seconds: float) -> void:
		if controller.has_method("_warm_window_scripts"): controller._warm_window_scripts(hud, seconds)
	for _i: int in 5: step.call(10.0)
	check(_cold().size() == all_cold, "nothing is read during the class choice")
	hud.class_picker_initial = false
	for _i: int in 5: step.call(10.0)
	check(_cold().size() == all_cold, "nothing is read while the world is held")
	world.set_process(true)
	step.call(1.0)
	step.call(1.0)
	check(_cold().size() == all_cold, "nothing is read in the first seconds of play")
	step.call(10.0)
	# A frame never waits for the worker: the script is asked for and the frame
	# goes on.
	step.call(0.016)
	check(_cold().size() >= all_cold - 1, "one script is asked for at a time")
	# The save is a low-priority pool task: a script being read must not hold the
	# place it needs (one on a 4-core device).
	var warm_script: Script = load(WARM_PATH) as Script if FileAccess.file_exists(WARM_PATH) else null
	var free_place := false
	var frames := 0
	while _cold().size() > 0 and frames < 6000 and controller.has_method("_warm_window_scripts"):
		frames += 1
		step.call(0.016)
		if warm_script != null and not free_place and warm_script.call("reading"):
			var task: int = WorkerThreadPool.add_task(func() -> void: pass, false, "stands for the save")
			WorkerThreadPool.wait_for_task_completion(task)
			free_place = warm_script.call("reading")
		await process_frame
	check(free_place, "a save task runs while a script is being read")
	check(_cold().is_empty(), "a first open has no script left to read: %s" % str(_cold()))
	if controller.has_method("_warm_window_scripts"):
		var warm: RefCounted = controller._window_script_warm
		while not warm.done() and frames < 6000:
			frames += 1
			step.call(0.016)
			await process_frame
		check(warm.done() and warm.kept().size() == warm.PATHS.size() and not warm.kept().has(null), "every listed script is kept")
		for path: String in warm.PATHS:
			check(FileAccess.file_exists(path), "listed script exists: " + path)
			check((load(path) as Script).can_instantiate(), "listed script compiles: " + path)
		check(load(ITEM_BOOK) in warm.kept(), "an open uses the very script the worker read")
		check(controller._item_tooltip == null and controller._skill_window == null and controller._store_window == null and controller._shop_window == null and controller._feature_windows.is_empty(), "no window was built")
		# A later HUD finds them read already; a request during a read joins it.
		var second: RefCounted = (load(WARM_PATH) as Script).new()
		second.tick(10.0)
		for _i: int in second.PATHS.size(): second.tick(0.016)
		check(second.done() and second.kept() == warm.kept(), "a rebound HUD keeps the same scripts without reading")
	print("WINDOW_SCRIPT_WARM_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "frames": frames}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
