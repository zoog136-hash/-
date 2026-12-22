extends SceneTree
## A quick tap on the movement pad's centre rotates the selected targets (NC
## Arc Selector). Its press length was read from the wall clock when the
## release was handled, so a frame longer than 0.3 s between the two events
## turned the tap into a hold and nothing happened. Actual Main, screen
## touches at 2000x897; the stall is a blocked frame with the release waiting
## behind it, as the phone delivers it. A finger really held for the detail
## time over normal frames still does not rotate.
const QA = preload("res://tests/qa_class_selection.gd")
const L = preload("res://scripts/ui/reference_layout.gd")
var world: Node
var checks: int = 0
var failures: Array[String] = []

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("JOYSTICK_STALLED_TAP_FAIL: ", label)
	return ok

func frames(count: int = 3) -> void:
	for i: int in count: await process_frame

func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 4
	event.position = at
	event.pressed = pressed
	root.push_input(event, true)

func run() -> void:
	root.size = Vector2i(2000, 897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await frames(6)
	check(QA.enter_game(world), "character ready")
	world.save_timer = -100000
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world.player.set_auto_enabled(false)
	var interaction: Node = world.world_interactions
	interaction.clear_selection()
	for i: int in 3:
		var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
		world.monsters_root.add_child(actor)
		actor.set_physics_process(false)
		interaction.append_target(interaction.monster_entry(actor))
	await frames()
	var pad: Control = world.hud.joystick
	var at: Vector2 = pad.get_global_transform_with_canvas() * (pad.size * 0.5)
	check(interaction.selections.size() == 3 and pad.is_visible_in_tree() and not world.hud.workspace.visible, "three targets and an open pad")
	if failures.is_empty():
		for stall: int in [0, 400, 900]:
			var order: Array = keys(interaction)
			touch(at, true)
			await process_frame
			if stall > 0: OS.delay_msec(stall)
			touch(at, false)
			await frames(2)
			check(keys(interaction) == [order[1], order[2], order[0]], "a tap over a %d ms frame rotates the targets" % stall)
		var before: Array = keys(interaction)
		touch(at, true)
		var until: int = Time.get_ticks_msec() + int(L.DETAIL_HOLD_SECONDS * 1000.0) + 250
		while Time.get_ticks_msec() < until: await process_frame
		touch(at, false)
		await frames(2)
		check(keys(interaction) == before, "a held centre is not a tap")
		check(not pad.is_processing() and not pad.is_held(), "the released pad does no per-frame work")
	print("JOYSTICK_STALLED_TAP_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	world.queue_free()
	await frames()
	quit(0 if failures.is_empty() else 1)

func keys(interaction: Node) -> Array:
	return interaction.selections.map(func(entry: Dictionary) -> String: return str(entry.key))
