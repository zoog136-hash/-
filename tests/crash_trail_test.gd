extends SceneTree
## The crash trail prints sections only while armed after loading.
##   godot --headless --path <repo> --script res://tests/crash_trail_test.gd
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const TRANSFER = preload("res://scripts/ui/pointer_transfer.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("CRASH_TRAIL_FAIL: " + label)

func _initialize() -> void:
	check(HITCH._trail_until_msec == 0, "trail is off until loading finishes")
	var before: int = HITCH._trail_seq
	HITCH.trail("ignored")
	check(HITCH._trail_seq == before, "an unarmed trail prints nothing")
	HITCH.arm_trail(5)
	check(HITCH._trail_until_msec > Time.get_ticks_msec(), "arming opens a bounded window")
	var armed: int = HITCH._trail_seq
	HITCH.add("monsters", HITCH.now())
	HITCH.count("spawn.rate_capped")
	check(HITCH._trail_seq == armed + 2, "measured sections and counters are traced while armed")
	# A frame prints at most TRAIL_LINES_PER_FRAME lines; the boundary still prints.
	var capped: int = HITCH._trail_seq
	for index: int in range(HITCH.TRAIL_LINES_PER_FRAME * 3): HITCH.detail("detail.%d" % index, HITCH.now())
	check(HITCH._trail_seq - capped <= HITCH.TRAIL_LINES_PER_FRAME and HITCH._trail_skipped > 0, "one frame prints a bounded number of trail lines")
	var before_frame: int = HITCH._trail_seq
	HITCH.trail("frame")
	check(HITCH._trail_seq == before_frame + 1 and HITCH._trail_skipped == 0, "the frame boundary prints and reports the skipped lines")
	# What runs on every input event is measured without a line: a drag would
	# use up the lines of the frame.
	HITCH._trail_frame = -1
	var idle: Node = TRANSFER.new()
	idle.hud = Node.new()
	var dragged: int = HITCH._trail_seq
	for index: int in range(4):
		var drag := InputEventScreenDrag.new()
		drag.position = Vector2(index, 0)
		idle._input(drag)
	check(HITCH._trail_seq == dragged and HITCH._details.get("input.slots", [0, 0])[1] == 4, "four drag events are four measured spans and no trail line: %d" % (HITCH._trail_seq - dragged))
	idle.hud.free()
	idle.free()
	for path: String in ["ui/original_ui/source_main_hud.gd", "ui/pointer_transfer.gd", "input/world_interactions.gd"]:
		check(not FileAccess.get_file_as_string("res://scripts/" + path).contains("FRAME_HITCH.detail(\"input."), "no input span of %s prints trail lines" % path)
	HITCH._trail_until_msec = Time.get_ticks_msec() - 1
	HITCH.trail("late")
	check(HITCH._trail_until_msec == 0, "the window closes by itself")
	var closed: int = HITCH._trail_seq
	HITCH.add("monsters", HITCH.now())
	check(HITCH._trail_seq == closed, "nothing is traced after the window")
	check(FileAccess.get_file_as_string("res://scripts/boot/loading_screen.gd").contains("FRAME_HITCH.arm_trail()"), "loading completion arms the trail")
	check(FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd").contains("FRAME_HITCH.arm_trail(WINDOW_TRAIL_SECONDS)"), "opening a window arms the trail")
	print("CRASH_TRAIL_RESULT " + JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
