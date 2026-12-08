extends SceneTree
## Phone 2026-12-08 (sixth critical report, after #1315): a critical overlay
## that never reached the screen must be named on the HUD. #1315 counted the
## spawn frame as drawn (before any render) and never checked the camera, so
## the notice could not fire. No pack needed: the
## overlay is a real original_source_preview instance with one textured layer,
## registered through world._watch_critical_overlay() exactly as
## monster_combat_feedback does after a successful spawn.
const PREVIEW = preload("res://scripts/animation/original_source_preview.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const NOTICE := "크리티컬 효과를 표시하지 못했습니다"
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CRITICAL_UNDRAWN_NOTICE_FAIL: " + label)

## Mirrors _spawn_current523_source_effect's tail for a critical overlay.
func spawn_fake_critical(world: Node, point: Vector2) -> Node2D:
	var preview: Node = world.player.original_source_preview
	var overlay: Node2D = PREVIEW.new()
	overlay._is_overlay = true
	overlay._reference_overlay_parent = {"consumer":"weapon_critical"}
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 1))
	var sprite := Sprite2D.new()
	sprite.texture = ImageTexture.create_from_image(image)
	overlay.add_child(sprite)
	overlay._layers.append(sprite)
	world.player.add_child(overlay)
	overlay.set_as_top_level(true)
	TwilightWorldRenderScale.follow_world(overlay)
	overlay.global_position = point
	overlay.z_index = PREVIEW.CRITICAL_Z
	preview._overlay_nodes.append(overlay)
	world._watch_critical_overlay()
	return overlay

func _run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world), "game entered")
	world.set_process(false)
	world.player.set_auto_enabled(false)
	world.save_timer = -100000
	for i: int in 5: await process_frame
	# Case A: freed in the frame it was spawned (clear_current523_combat_feedback,
	# _abort_reference_source, a combat reset): it was never rendered.
	world._critical_effect_report_msec = -1000000
	world.hud.message_label.text = ""
	var a: Node2D = spawn_fake_critical(world, world.player.global_position)
	world.player.original_source_preview.clear_current523_combat_feedback()
	await process_frame
	await process_frame
	print("CRITICAL_UNDRAWN_NOTICE case A drawn_frames-at-free=", a.get("feedback_drawn_frames") if is_instance_valid(a) else "freed", " undrawn=", world.critical_effect_undrawn, " msg='", world.hud.message_label.text, "'")
	check(int(world.critical_effect_undrawn) == 1, "A: a critical freed before any rendered frame counts as undrawn: %d" % int(world.critical_effect_undrawn))
	check(str(world.hud.message_label.text).begins_with(NOTICE), "A: HUD names it: '%s'" % world.hud.message_label.text)
	# Case B: lives its whole track far outside the camera's view.
	world._critical_effect_report_msec = -1000000
	world.hud.message_label.text = ""
	var before: int = int(world.critical_effect_undrawn)
	var b: Node2D = spawn_fake_critical(world, world.player.global_position + Vector2(100000, 100000))
	for i: int in 10: await process_frame
	var counted: int = int(b.feedback_drawn_frames)
	b.queue_free()
	await process_frame
	print("CRITICAL_UNDRAWN_NOTICE case B drawn_frames=", counted, " undrawn+=", int(world.critical_effect_undrawn) - before, " msg='", world.hud.message_label.text, "'")
	check(counted == 0, "B: an off-screen critical counts no drawn frame: %d" % counted)
	# A critical on a monster outside the camera is not a missing effect
	# (pack field run 2026-12-08: auto-hunt hits up to ~1000 px away).
	check(int(world.critical_effect_undrawn) == before and int(world.critical_effect_offscreen) == 1, "B: an off-camera critical is counted apart, not as a missing effect")
	# Case C: an on-screen critical counts its rendered frames and is not
	# reported.
	before = int(world.critical_effect_undrawn)
	var c: Node2D = spawn_fake_critical(world, world.player.global_position)
	for i: int in 3:
		await process_frame
		c.note_feedback_drawn()
	var shown: int = int(c.feedback_drawn_frames)
	c.queue_free()
	await process_frame
	check(shown > 0, "C: an on-screen critical counts drawn frames: %d" % shown)
	check(int(world.critical_effect_undrawn) == before, "C: an on-screen critical is not reported")
	# The off-screen check itself (B can also pass through _process).
	var d: Node2D = spawn_fake_critical(world, world.player.global_position + Vector2(100000, 100000))
	await process_frame
	check(not d.note_feedback_drawn(), "D: a frame off camera is not counted as drawn")
	d.queue_free()
	await process_frame
	print("CRITICAL_UNDRAWN_NOTICE_RESULT ", JSON.stringify({"result":"PASS" if failures.is_empty() else "FAIL","checks":checks,"failures":failures}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
