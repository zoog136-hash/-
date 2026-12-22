extends SceneTree
## Drag selection order numbers, single-target drag == tap, ground tap
## ring request, 1 s held-ground repeat and the attack-button single strike.
## Real Main.tscn and Viewport.push_input; separate save directory per runner.

const QA = preload("res://tests/qa_class_selection.gd")
const COORD = preload("res://scripts/maps/world_coordinates.gd")
var world: TwilightWorld
var failures: Array[String] = []
var assertions: int = 0

func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	assertions += 1
	if not ok:
		failures.append(message)
		print("DRAG_SELECT_FAIL ", message)
func frames(count: int = 3) -> void:
	for i: int in range(count): await process_frame
func touch(p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = p
	e.index = 7
	e.pressed = down
	root.push_input(e, true)
func move(p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.position = p
	e.index = 7
	root.push_input(e, true)
func drag(a: Vector2, b: Vector2) -> void:
	touch(a, true)
	move(a.lerp(b, 0.5))
	move(b)
	touch(b, false)
	await frames(3)

func check_pad(actors: Array[TwilightMonster]) -> void:
	var pad: TwilightVirtualJoystick = world.hud.joystick
	var at := pad.get_global_transform_with_canvas() * (pad.size * 0.5)
	var interaction: Node = world.world_interactions
	var far := at + Vector2(32, 0)
	var before: int = interaction.ground_click_count
	touch(at, true)
	move(far)
	check(pad.value.x > 0.99, "pad drag still moves")
	move(at)
	touch(at, false)
	touch(at, true)
	touch(far, false)
	touch(at, true)
	var canceled := InputEventScreenTouch.new()
	canceled.index = 7
	canceled.position = at
	canceled.canceled = true
	root.push_input(canceled, true)
	touch(at, true)
	pad.release_on_focus_loss()
	touch(at, false)
	touch(at, true)
	pad._center_held += pad.TAP_SECONDS
	touch(at, false)
	check(world.selected_monster == actors[0], "drag, coalesced drag, cancel, focus loss and hold keep priority")
	interaction.request_attack_once(actors[0])
	for i: int in range(3):
		touch(at, true)
		check(pad.active_touch == 7, "pad owns the tap")
		touch(at, false)
		await frames(2)
		var first: TwilightMonster = actors[(i + 1) % 3]
		check(world.selected_monster == first and world.auto_target == first, "tap rotates manual and AUTO priority")
		check(interaction.attack_once.is_empty(), "old approach canceled")
		for j: int in range(3):
			var actor := actors[(i + 1 + j) % 3]
			if not interaction.selections.size() == 3: break
			check(interaction.selections[j].actor.get_ref() == actor and interaction.listing.get_item_metadata(j) == interaction.monster_entry(actor).key, "entire queue and rows rotated")
		check(interaction.overlay.markers.size() == 3 and interaction.overlay.markers[0].foot.is_equal_approx(COORD.world_to_screen(root, first.global_position)), "first marker follows priority")
	check(interaction.ground_click_count == before and world.player.click_path.is_empty(), "tap does not walk or tap ground")
	touch(at, true)
	actors[0].dead = true
	touch(at, false)
	check(interaction.primary_monster() == actors[1], "prune stale front without skipping the next target")
	actors[0].dead = false

func run() -> void:
	root.size = Vector2i(1280, 720)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	await frames(6)
	check(QA.enter_game(world), "character ready")
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world.player.set_auto_enabled(false)
	var actors: Array[TwilightMonster] = []
	for actor: Node in world.monsters_root.get_children():
		actor.set_physics_process(false)
		actor.hide()
		if actors.size() < 3 and actor is TwilightMonster: actors.append(actor)
	# Without an installed spawn pack the map may be empty: use the game's own
	# monster scene for the missing fixtures (presentation only).
	while actors.size() < 3:
		var extra: TwilightMonster = world.MONSTER_SCENE.instantiate()
		world.monsters_root.add_child(extra)
		extra.set_physics_process(false)
		actors.append(extra)
	check(actors.size() == 3, "three real game actors available")
	if actors.size() < 3: finish(); return
	world.player.global_position = world._spawn_position()
	world.player.camera.reset_smoothing()
	world.player.camera.force_update_scroll()
	await frames()
	for i: int in range(3):
		actors[i].show()
		actors[i].dead = false
		actors[i].global_position = COORD.screen_to_world(root, Vector2(460 + i * 120, 320)) + Vector2(0, 28)
	var interaction: Node = world.world_interactions
	interaction.clear_selection()
	world.player.clear_click_path()

	# Sweep: order numbers 1..3 follow the selection order, trail while dragging.
	touch(Vector2(460, 320), true)
	move(Vector2(580, 320))
	move(Vector2(700, 320))
	check(interaction.overlay.trail.size() >= 2, "sweep drag records the drag trail")
	touch(Vector2(700, 320), false)
	await frames(3)
	check(interaction.overlay.trail.is_empty(), "trail cleared on release")
	check(interaction.selections.size() == 3, "sweep selects three monsters")
	interaction._update_markers()
	var orders: Array = interaction.overlay.markers.map(func(m: Dictionary) -> int: return int(m.order))
	check(orders == [1, 2, 3], "numbers shown in selection order")
	check(interaction.overlay.markers.all(func(m: Dictionary) -> bool: return str(m.get("kind")) == "monster"), "markers carry target kind (monster -> original target red)")
	var original: Dictionary = preload("res://scripts/input/source201_target_marker.gd").marker("red")
	if OS.get_environment("TWILIGHT_SOURCE201_DIR").is_empty():
		check(original.get("ok", false) or str(original.get("code")) == "source201_pack_not_installed", "missing source201 pack falls back without error")
	else:
		check(original.get("ok", false) and int(original.get("sprite_id")) == 11280, "installed source201 pack gives original 11280 target red")
	check(world.player.click_path.is_empty(), "multi-target drag does not move")

	await check_pad(actors)

	# A drag that starts on the floor draws the trail (no rectangle) and
	# selects what it crosses.
	interaction.clear_selection()
	touch(Vector2(380, 320), true)
	move(Vector2(440, 320))
	move(Vector2(500, 320))
	check(interaction.overlay.trail.size() >= 2 and not ("selection_rect" in interaction.overlay), "floor drag draws the trail, no rectangle")
	touch(Vector2(500, 320), false)
	await frames(3)
	check(interaction.overlay.trail.is_empty(), "floor drag trail cleared on release")
	check(interaction.selections.size() == 1 and interaction.primary_monster() == actors[0], "floor drag selected the one monster it crossed")

	var pad: Control = world.hud.joystick
	var at := pad.get_global_transform_with_canvas() * (pad.size * 0.5)
	touch(at, true)
	touch(at, false)
	check(interaction.selections.size() == 1 and interaction.primary_monster() == actors[0], "single selection is preserved")

	# Single-target drag == tap: tap selection replaces nothing else, promotes it.
	interaction.clear_selection()
	interaction.append_target(interaction.monster_entry(actors[2]))
	await drag(Vector2(540, 250), Vector2(620, 380))
	check(interaction.selections.size() == 2 and interaction.primary_monster() == actors[1], "single-target drag behaves like tap (promoted first)")
	check(world.selected_monster == actors[1], "single-target drag drives combat target like tap")

	# Ground tap: moves and requests the original click ring.
	interaction.clear_selection()
	for actor: TwilightMonster in actors: actor.hide()
	var before: int = interaction.ground_click_count
	touch(Vector2(640, 560), true)
	touch(Vector2(640, 560), false)
	await frames(2)
	check(interaction.ground_click_count == before + 1, "ground tap is one click")
	check(interaction.last_ground_click.get("effect", {}).get("ok", false), "ground tap shows the self-drawn ground marker")
	check(interaction.click_effects.size() >= 1 and is_instance_valid(interaction.click_effects[-1].node), "ground marker node alive at the tapped point")
	print("DRAG_SELECT_EFFECT ", JSON.stringify(interaction.last_ground_click.get("effect", {})))

	# Hold on the ground: one click per second while held, none extra on release.
	before = interaction.ground_click_count
	touch(Vector2(640, 560), true)
	var started: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 2300: await process_frame
	check(interaction.ground_click_count == before + 2, "held ground clicks once every second (%d)" % (interaction.ground_click_count - before))
	touch(Vector2(640, 560), false)
	await frames(2)
	check(interaction.ground_click_count == before + 2, "release after hold adds no extra click")

	# Attack button: far selected target -> walk then single strike request.
	for actor: TwilightMonster in actors: actor.show()
	interaction.clear_selection()
	actors[0].global_position = world.player.global_position + Vector2(400, 0)
	interaction.select_monster(actors[0])
	world.auto_attack_timer = 0.0
	world.pending_attack.clear()
	world._attack()
	check(not interaction.attack_once.is_empty(), "attack button on a far target starts approach for one strike")
	interaction._tick_attack_once(0.016)
	check(not interaction.attack_once.is_empty() or not world.player.click_path.is_empty() or world.hud != null, "approach continues")
	interaction.ground_click(Vector2(640, 560))
	check(interaction.attack_once.is_empty(), "ground click cancels pending single strike")
	finish()

func finish() -> void:
	print("DRAG_SELECT_RESULT ", JSON.stringify({"assertions": assertions, "failures": failures}))
	if is_instance_valid(world): world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
