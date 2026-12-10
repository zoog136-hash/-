extends SceneTree
## Transform walk/run loops travel one cell per loop on an original 523 Land
## (original_source_preview.gd facing_step_root_motion; user report
## 2026-12-10, 달의 질리언 and "제법 있는" transforms whose body ran ahead and
## jumped back at every loop). Without arguments: the facing step and the
## fallback rules on synthetic anchors. With --source523-pack=<root>: actual
## Main, transforms whose swaying anchors used to miss the fit cancel exactly
## one cell in every direction while walking and running.
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
## Cards whose walk or run missed the fit in some direction before (audit of
## all 402 original transforms, 2026-12-10): 흑장로, 경비병 (창), 하피, 발록,
## 바다 하피, 리칸트, 눈 사람, plus 달의 질리언 itself.
const CARDS: Array[String] = ["m508:1:81", "m508:1:85", "m508:1:132", "m508:1:231", "m508:1:133", "m508:1:261", "m508:1:167", "m508:1:10551"]
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("TRANSFORM_WALK_ROOT_MOTION_FAIL ", label)

func _initialize() -> void: run.call_deferred()

func pack_root() -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): return value.trim_prefix("--source523-pack=")
	return ""

func run() -> void:
	synthetic()
	var ran: bool = false
	if not pack_root().is_empty(): ran = await actual_main()
	print("TRANSFORM_WALK_ROOT_MOTION_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "evidence": evidence}, ran, "flagged transforms walk and run on actual Main")))
	quit(0 if failures.is_empty() else 1)

func synthetic() -> void:
	# The 523 Land cell steps (source px): E (48,0), SE (24,12), S (0,24)...
	var steps: Array[Vector2] = [Vector2(24, 12), Vector2(-24, -12), Vector2(-24, 12), Vector2(24, -12), Vector2(0, 24), Vector2(0, -24), Vector2(48, 0), Vector2(-48, 0)]
	var expected: Array[Vector2] = [Vector2(-24, -12), Vector2(0, -24), Vector2(24, -12), Vector2(48, 0), Vector2(24, 12), Vector2(0, 24), Vector2(-24, 12), Vector2(-48, 0)]
	for direction: int in 8:
		check(PREVIEW.facing_cell_step(direction, steps) == expected[direction], "stored direction %d walks its facing's step" % direction)
	# A swaying N walk: 17 px of a 24 px step end to end, far off a line.
	var sway: Array[Vector2] = [Vector2(7, -57), Vector2(9, -56), Vector2(8, -52), Vector2(8, -48), Vector2(8, -50), Vector2(8, -54), Vector2(8, -62), Vector2(8, -74)]
	check(PREVIEW.fit_root_motion(sway) == Vector2.ZERO, "the swaying loop misses the least-squares fit")
	check(PREVIEW.facing_step_root_motion(sway, Vector2(0, -24), Vector2.ZERO) == Vector2(0, -3), "its own travel near the step cancels exactly one cell per loop")
	var in_place: Array[Vector2] = [Vector2(0, -40), Vector2(1, -42), Vector2(0, -44), Vector2(-1, -42), Vector2(0, -40), Vector2(1, -42), Vector2(0, -44), Vector2(0, -41)]
	check(PREVIEW.facing_step_root_motion(in_place, Vector2(0, -24), Vector2.ZERO) == Vector2.ZERO, "an in-place cycle keeps its frames")
	var dash: Array[Vector2] = [Vector2(-62, -83), Vector2(-44, -90), Vector2(-3, -86), Vector2(18, -75), Vector2(26, -65), Vector2(35, -64), Vector2(42, -64), Vector2(49, -65)]
	check(PREVIEW.facing_step_root_motion(dash, Vector2(48, 0), Vector2(15.8, 4)) == Vector2(15.8, 4), "a loop far beyond one cell keeps its fitted drift")
	check(PREVIEW.facing_step_root_motion(sway, Vector2(48, 0), Vector2.ZERO) == Vector2.ZERO, "travel along another heading is not given this step")
	# 발록 run SE: 45 px E, 15 px S per loop used to snap to the E step.
	# A wing-flapping N walk drifts left while it steps up: the nearest step of
	# its fitted line is NW, but the host walks N.
	var slanted: Array[Vector2] = [Vector2(-1, -73), Vector2(2, -74), Vector2(-1, -76), Vector2(-15, -77), Vector2(-7, -79), Vector2(-17, -83), Vector2(-21, -88), Vector2(-14, -92)]
	var nearest: Vector2 = PREVIEW.snap_root_motion(PREVIEW.fit_root_motion(slanted), 8, [Vector2(0, -24), Vector2(-24, -12)] as Array[Vector2])
	check(nearest == Vector2(-3, -1.5), "the nearest-step snap alone picks NW")
	check(PREVIEW.facing_step_root_motion(slanted, Vector2(0, -24), nearest) == Vector2(0, -3), "the facing N step is cancelled instead")

func actual_main() -> bool:
	# The phone draws cooked actors without a screen copy (cooked entries are
	# made for that path); --phone-cooked checks their cooked-box anchors.
	if "--phone-cooked" in OS.get_cmdline_user_args():
		preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
		preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	root.size = Vector2i(1280, 720)
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	if not QA.enter_game(world, "기사"): return false
	for frame: int in 10: await process_frame
	world.set_process(false)
	var coordinates: Variant = preload("res://scripts/maps/source_walk_speed.gd").coordinates_of(world.get("field_map"))
	if not coordinates is Object: return false
	var cards: Dictionary = {}
	for value: Variant in world.catalog_db.get("변신", []):
		if value is Dictionary and str(value.get("sourceId", "")) in CARDS: cards[str(value.sourceId)] = value
	check(cards.size() == CARDS.size(), "every flagged transform is in the catalog (%d)" % cards.size())
	for id: String in CARDS:
		if not cards.has(id): continue
		world._apply_transform_visual(cards[id])
		var player: Node = world.player
		var preview: Node = player.original_source_preview
		player._root_motion_steps_key = ""
		player._sync_root_motion_cell_steps(coordinates)
		var steps: Array[Vector2] = preview.root_motion_cell_steps
		var exact: Dictionary = {}
		for role: String in ["walk", "run"]:
			if not preview._playback_tracks.has(role): continue
			preview._role = role
			var track: Dictionary = preview._playback_tracks[role]
			var forward: int = 0
			var hits: int = 0
			for direction: int in 8:
				var frames: Array = track.directions[direction]
				var points: Array[Vector2] = preview._walk_anchor_points(frames, direction)
				var step: Vector2 = PREVIEW.facing_cell_step(direction, steps)
				if points.size() < 3: continue
				var travel: Vector2 = (points[-1] - points[0]) * float(points.size()) / float(points.size() - 1)
				# In-place and longer (dash) loops keep their fitted drift.
				if travel.dot(step) / step.length() < step.length() * 0.5 or travel.length() > step.length() * 1.6: continue
				forward += 1
				if preview._fit_walk_root_motion(frames, direction) * float(frames.size()) == step: hits += 1
			exact[role] = [hits, forward]
			check(forward > 0 and hits == forward, "%s %s cancels one facing cell in every forward loop (%d/%d)" % [str(cards[id].get("name")), role, hits, forward])
		check(exact.has("walk"), "%s has its original walk" % str(cards[id].get("name")))
		exact["cooked"] = preview._cooked != null
		evidence[id] = exact
	world.queue_free()
	return true
