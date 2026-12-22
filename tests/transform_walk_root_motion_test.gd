extends SceneTree
## Transform walk/run loops travel one cell per loop on an original 523 Land
## (original_source_preview.gd loop_root_motion; user report
## 2026-12-10, 달의 질리언 and "제법 있는" transforms whose body ran ahead and
## jumped back at every loop). Without arguments: the facing step and the
## fallback rules on synthetic anchors. With --source523-pack=<root>: actual
## Main, transforms whose swaying anchors used to miss the fit cancel exactly
## one cell in every direction while walking and running. With
## --twilight-cooked-actors=<cooked root> every cooked walk/run direction of
## --cooked-kind=<transform|npc|class|doll|relic> is read: the body never jumps
## back by half a cell at a loop seam (--cooked-shard=i/n splits the files).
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
	if not argument("--twilight-cooked-actors", "").is_empty(): cooked_bundles(argument("--twilight-cooked-actors", ""))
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
	check(PREVIEW.loop_root_motion(sway, Vector2(0, -24)) == Vector2(0, -3), "its own travel near the step cancels exactly one cell per loop")
	var in_place: Array[Vector2] = [Vector2(0, -40), Vector2(1, -42), Vector2(0, -44), Vector2(-1, -42), Vector2(0, -40), Vector2(1, -42), Vector2(0, -44), Vector2(0, -41)]
	check(PREVIEW.loop_root_motion(in_place, Vector2(0, -24)) == Vector2.ZERO, "an in-place cycle keeps its frames")
	var dash: Array[Vector2] = [Vector2(-62, -83), Vector2(-44, -90), Vector2(-3, -86), Vector2(18, -75), Vector2(26, -65), Vector2(35, -64), Vector2(42, -64), Vector2(49, -65)]
	# 천상의 수호 기사 (22315) run E: the wings swing from behind the body to in
	# front of it, so the box middle goes 111 px; the body itself goes one cell.
	check(PREVIEW.loop_root_motion(dash, Vector2(48, 0)) == Vector2(6, 0), "swinging wings do not cancel more than the one cell the body travels")
	# 천상의 기사 (7959) bow run NE: the wing swings the other way.
	var wing: Array[Vector2] = [Vector2(54.5, -27.5), Vector2(54, -28), Vector2(53.5, -29.5), Vector2(48.5, -29.5), Vector2(36.5, -29.5), Vector2(8, -23.5), Vector2(-5.5, -18.5), Vector2(1, -19.5)]
	check(PREVIEW.loop_root_motion(wing, Vector2(24, -12)) == Vector2(3, -1.5), "a wing swinging backwards never cancels backwards: one cell")
	var lean: Array[Vector2] = [Vector2(0, -40), Vector2(-2, -40), Vector2(-4, -40), Vector2(-6, -40), Vector2(-8, -40), Vector2(-9, -40), Vector2(-10, -40), Vector2(-11, -40)]
	check(PREVIEW.loop_root_motion(lean, Vector2(48, 0)) == Vector2.ZERO, "a small backward sway is an in-place cycle")
	check(PREVIEW.loop_root_motion(sway, Vector2(48, 0)).x < 1.0, "travel along another heading is not given this step")
	glow()
	# 발록 run SE: 45 px E, 15 px S per loop used to snap to the E step.
	# A wing-flapping N walk drifts left while it steps up: the nearest step of
	# its fitted line is NW, but the host walks N.
	var slanted: Array[Vector2] = [Vector2(-1, -73), Vector2(2, -74), Vector2(-1, -76), Vector2(-15, -77), Vector2(-7, -79), Vector2(-17, -83), Vector2(-21, -88), Vector2(-14, -92)]
	check(PREVIEW.loop_root_motion(slanted, Vector2(0, -24)) == Vector2(0, -3), "the facing N step is cancelled, not the slanted one")

## What stays in the frames at the loop end, in facing steps: the smaller of
## the two readings of the body's travel, less what is cancelled.
func seam(points: Array[Vector2], step: Vector2, own_stride: bool = false) -> float:
	var n: int = points.size()
	var axis: Vector2 = step.normalized()
	var cancelled: float = PREVIEW.loop_root_motion(points, step, own_stride).dot(axis) * n
	var ends: float = (points[n - 1] - points[0]).dot(axis) * float(n) / float(n - 1)
	return minf(absf(ends - cancelled), absf(PREVIEW.median_travel(points, axis) - cancelled)) / step.length()

## Measured boxes of cooked transform 22258 (run NE), the user's 2026-12-22
## kind: [blend, z, x, y, width, height] of shadow, body and two glow layers.
## The glow swings, and its empty first frame is one pixel far off; the common
## box read no travel and the body ran one cell ahead at every loop.
const GLOW_RUN: Array = [
	[[0,0,-9,-3,47,23],[0,0,1,-67,48,81],[1,1,-84,-90,218,108],[1,3,232,150,1,1]],
	[[0,0,-6,-6,47,24],[0,0,5,-68,46,82],[1,1,-81,-92,219,113],[1,3,8,-58,40,71]],
	[[0,0,-4,-10,47,28],[0,0,7,-72,47,86],[1,1,-82,-103,228,121],[1,3,10,-65,44,78]],
	[[0,0,1,-12,46,28],[0,0,11,-75,46,87],[1,1,-65,-112,198,131],[1,3,11,-70,45,82]],
	[[0,0,6,-14,48,30],[0,0,10,-77,51,83],[1,1,-55,-117,183,132],[1,3,10,-71,50,77]],
	[[0,0,8,-15,52,30],[0,0,13,-77,51,79],[1,1,-55,-112,189,120],[1,3,13,-72,50,73]],
	[[0,0,11,-15,51,28],[0,0,16,-78,51,76],[1,1,-58,-111,201,142],[1,3,16,-73,50,71]],
	[[0,0,15,-16,44,29],[0,0,20,-77,50,80],[1,1,-64,-120,217,153],[1,3,19,-73,50,76]]]

func glow() -> void:
	var points: Array[Vector2] = []
	for frame: Array in GLOW_RUN:
		var items := PackedInt32Array()
		var images := PackedInt32Array()
		for index: int in frame.size():
			var row: Array = frame[index]
			items.append_array([index, row[2], row[3], row[0], row[1], -1, 0, 0])
			images.append_array([0, 0, 0, row[4], row[5]])
		points.append(PREVIEW.cooked_body_box(items, images).get_center())
		check(PREVIEW.cooked_body_box(items.slice(16), images.slice(0)).has_area(), "a frame of glow layers alone still has a box")
	var step := Vector2(24, -12)
	check(PREVIEW.loop_root_motion(points, step) == step / 8.0, "a glowing transform's run cancels exactly its one cell")
	check(seam(points, step) < 0.35, "its body does not jump back at the seam (%.2f)" % seam(points, step))

func argument(name: String, fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(name + "="): return value.trim_prefix(name + "=")
	return fallback

func cooked_bundles(folder: String) -> void:
	const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
	const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
	var kind: String = argument("--cooked-kind", "transform")
	var shard: PackedStringArray = argument("--cooked-shard", "0/1").split("/")
	var steps: Array[Vector2] = [Vector2(24, 12), Vector2(-24, -12), Vector2(-24, 12), Vector2(24, -12), Vector2(0, 24), Vector2(0, -24), Vector2(48, 0), Vector2(-48, 0)]
	var directions: int = 0
	var worst: float = 0.0
	var box_off: int = 0
	var jumping: Array = []
	var index: int = -1
	var root_path: String = folder.path_join(FORMAT.FORMAT_TAG).path_join("actors")
	for name: String in DirAccess.get_files_at(root_path):
		if not name.begins_with(kind + "_"): continue
		index += 1
		if index % int(shard[1]) != int(shard[0]): continue
		var read: Dictionary = FORMAT.read_index(FileAccess.open(root_path.path_join(name), FileAccess.READ))
		if not check_ok(bool(read.ok), "readable " + name): continue
		for entry: Dictionary in read.index.entries:
			for role: String in ["walk", "run"]:
				var track: Dictionary = entry.get("tracks", {}).get(role, {})
				if not bool(track.get("loop", false)): continue
				for direction: int in track.directions.size():
					var row: Dictionary = track.directions[direction]
					var points: Array[Vector2] = []
					for frame: int in row.durations.size():
						var body: Rect2 = PREVIEW.cooked_body_box(read.index.states[STORE.state_for(entry, role, direction, frame, 0.0, false)], read.index.images)
						if body.has_area(): points.append(body.get_center())
					if points.size() < 3 or points.size() != row.durations.size(): continue
					directions += 1
					var step: Vector2 = PREVIEW.facing_cell_step(direction, steps)
					var left: float = seam(points, step, kind == "npc")
					var cancelled: float = PREVIEW.loop_root_motion(points, step, kind == "npc").dot(step.normalized()) * points.size() / step.length()
					# The body walks one cell per loop. Where the box says other-
					# wise (wings, weapons) exactly that cell has to be cancelled.
					if left >= 0.5 and not is_equal_approx(cancelled, 1.0): jumping.append([name, role, direction, snappedf(left, 0.01)])
					elif left >= 0.5: box_off += 1
					else: worst = maxf(worst, left)
					if cancelled < 0.0 or cancelled > 1.001: jumping.append([name, role, direction, "cancels", snappedf(cancelled, 0.01)])
	evidence["cooked"] = {"kind":kind, "directions":directions, "worst_cells":snappedf(worst, 0.01), "box_off_one_cell_cancelled":box_off, "jumping":jumping.slice(0, 8)}
	check(directions > 0 and jumping.is_empty(), "no cooked %s body jumps back at its loop seam (%d of %d)" % [kind, jumping.size(), directions])

func check_ok(ok: bool, label: String) -> bool:
	check(ok, label)
	return ok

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
				# Every direction, in-place loops included: nothing is left to
				# jump back at the seam (or one cell went, whatever wings say).
				check(seam(points, step) < 0.5 or PREVIEW.loop_root_motion(points, step) * points.size() == step, "%s %s direction %d has no seam jump (%.2f)" % [str(cards[id].get("name")), role, direction, seam(points, step)])
				var ends: float = (points[-1] - points[0]).dot(step.normalized()) * float(points.size()) / float(points.size() - 1)
				if absf(ends - step.length()) > step.length() * 0.35 and absf(PREVIEW.median_travel(points, step.normalized()) - step.length()) > step.length() * 0.35: continue
				forward += 1
				if preview._fit_walk_root_motion(frames, direction) * float(frames.size()) == step: hits += 1
			exact[role] = [hits, forward]
			check(forward > 0 and hits == forward, "%s %s cancels one facing cell in every forward loop (%d/%d)" % [str(cards[id].get("name")), role, hits, forward])
		check(exact.has("walk"), "%s has its original walk" % str(cards[id].get("name")))
		exact["cooked"] = preview._cooked != null
		evidence[id] = exact
	world.queue_free()
	return true
