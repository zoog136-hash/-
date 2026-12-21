extends SceneTree
## Phone reports 523.1854-1868: three World boot frames of 6-10 s each
## (boot.shop + equipment523 + patch523_equipment; boot.quests + cards +
## awakening + field_services; boot.load_game). Real Main under the real boot
## condition (the tree paused, a "twilight_loading" node present, as
## loading_screen.gd hands over): a recorder that keeps running while paused
## notes every frame boundary during World._ready, its wall time and the boot
## step that was last started before it (BootProgressLog step). Each of the
## named long steps must end its own frame. The longest frame and the frame
## count are reported (desktop numbers; the phone is several times slower).
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
## A frame boundary must follow each of these steps (the next step starts in
## a new frame).
const ENDS_FRAME: Array[String] = ["world_equipment523", "world_protection", "world_shop", "world_patch523_equipment",
	"world_expedition", "world_cards", "world_awakening", "world_field_services", "world_set_map"]
var checks: int = 0
var failures: Array[String] = []

class Recorder extends Node:
	var frames: Array = []
	var last_usec: int = 0
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		add_to_group("twilight_loading")
	func _process(_delta: float) -> void:
		var now: int = Time.get_ticks_usec()
		if last_usec > 0: frames.append([now - last_usec, str(BOOT_LOG._step_name)])
		last_usec = now

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WORLD_BOOT_FRAMES_FAIL ", label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var recorder := Recorder.new()
	root.add_child(recorder)
	await process_frame
	await process_frame
	paused = true
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(bool(world.get("_boot_overlay_active")), "World boots under the paused loading overlay")
	var waited: int = 0
	while not bool(world.get("_boot_loading_finished")) and waited < 20000:
		await process_frame
		waited += 1
	check(bool(world.get("_boot_loading_finished")), "World boot finished")
	var frames: Array = recorder.frames.duplicate()
	var ended: Dictionary = {}
	var longest: Array = [0, ""]
	for frame: Array in frames:
		ended[frame[1]] = true
		if int(frame[0]) > int(longest[0]): longest = frame
	for step: String in ENDS_FRAME:
		check(ended.has(step), "a frame ends after " + step)
	var slow: Array = []
	for frame: Array in frames:
		if int(frame[0]) >= 100000: slow.append([int(frame[0]) / 1000, frame[1]])
	paused = false
	print("WORLD_BOOT_FRAMES_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "frames":frames.size(),
		"longest_ms":int(longest[0]) / 1000, "longest_after":longest[1], "slow_frames_ms":slow}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
