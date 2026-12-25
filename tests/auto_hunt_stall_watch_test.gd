extends SceneTree
## The AUTO hunt beside obstacles without the original pack (user 2026-12-21:
## "스킬은 쓰는데 타격이 안되거나 ... 조작할때까지 계속 가만히 서있어"). Synthetic cells
## on the production 523 field, player, monster and World rules:
## - a route leg on an exact cell diagonal is walked, never a leg of length 0;
## - a spell flight is admitted by the same sight gate as its cast, and a wall
##   still stops it;
## - a hunter that neither moves nor lands an attack steps aside once, then
##   hunts another target; a chosen target is kept and the player is told;
## - a monster in reach without sight walks on.
## auto_hunt_obstacle_stall_main_test.gd measures the same on the original maps.
const FIELD = preload("res://scripts/maps/current523_aden_source_field.gd")
const SERVICE = preload("res://scripts/skills/skill_service.gd")
const WALK = preload("res://scripts/maps/source_walk_speed.gd")
const WATCH = preload("res://scripts/auto_hunting/stall_watch.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var numbers: Dictionary = {}

class TestField extends FIELD:
	var blocked: Dictionary[Vector2i, bool] = {}
	func _cell_allowed(cell: Vector2i) -> bool: return in_bounds(cell) and not blocked.has(cell)
	func _ray_cell_allowed(cell: Vector2i) -> bool: return _cell_allowed(cell)
	func static_pursuit_epoch() -> int: return 0
	func is_safe(_point: Vector2) -> bool: return false

	## The foot points of a large Land lie beyond 65536 px, where one float
	## step is 1/128 px; the same cells near the origin round differently.
	func prepare() -> void:
		width = 4096
		height = 4096
		coordinates.configure([0, 0], [4096, 4096], {"translation":[0, 12]})
		policy = {"attribute_rule":CLIENT_RULE, "path_search_limit":2048}
		set_meta("current523_source_field", true)
		loaded = true

class Host extends Node2D:
	var field_map: TestField
	var hud: Node = null
	var world: TwilightWorld
	func constrain_original_motion(actor: CharacterBody2D) -> void: world.constrain_original_motion(actor)

class Body extends Node2D:
	func combat_hit_position() -> Vector2: return global_position + Vector2(0, -30)

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("AUTO_HUNT_STALL_WATCH_FAIL ", label)

func _run() -> void:
	var field := TestField.new()
	field.prepare()
	await diagonal_legs(field)
	flights(field)
	await corner_monster(field)
	await stalled_hunt(field)
	print("AUTO_HUNT_STALL_WATCH_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "numbers":numbers}))
	quit(0 if failures.is_empty() else 1)

## Diagonal steps past one blocked side cell, from foot points around the
## halts found on the original Aden map (grid fraction .5375/.5374 -> centre).
func diagonal_legs(field: TestField) -> void:
	var world := TwilightWorld.new()
	world.field_map = field
	var host := Host.new()
	host.world = world
	host.field_map = field
	root.add_child(host)
	var player: TwilightPlayer = load("res://scenes/Player.tscn").instantiate()
	host.add_child(player)
	player.set_physics_process(false)
	var random := RandomNumberGenerator.new()
	random.seed = 523
	var zero_legs: int = 0
	var halted: int = 0
	var crossed_wall: int = 0
	var walks: int = 0
	for turn: int in 320:
		var cell := Vector2i(random.randi_range(1700, 2100), random.randi_range(900, 1100))
		var heading := Vector2i(1 if turn & 1 else -1, 1 if turn & 2 else -1)
		field.blocked.clear()
		field.blocked[cell + (Vector2i(heading.x, 0) if turn & 4 else Vector2i(0, heading.y))] = true
		var back: float = random.randf_range(0.0, 0.9)
		var start: Vector2 = field.coordinates.grid_to_world(cell.x + 0.5 - heading.x * back * 0.5 + random.randf_range(-0.0002, 0.0002), cell.y + 0.5 - heading.y * back * 0.5)
		var goal: Vector2 = field.cell_to_world(cell + heading)
		if not field.line_clear(start, goal): continue
		var leg: Dictionary = WALK.cell_leg(field.coordinates, start, goal, field.line_clear)
		if not leg.is_empty() and float(leg.length) < 0.05: zero_legs += 1
		walks += 1
		if turn % 8 == 0: await physics_frame
		player.global_position = start
		player.velocity = Vector2.ZERO
		player.set_click_path(PackedVector2Array([goal]), goal)
		for step: int in 240:
			if player.path_index >= player.click_path.size(): break
			player._physics_step(1.0 / 60.0)
			if not field.walkable(player.global_position): crossed_wall += 1
		if player.path_index < player.click_path.size(): halted += 1
	field.blocked.clear()
	numbers["diagonal"] = {"walks":walks, "zero_legs":zero_legs, "halted":halted}
	check(walks > 200, "diagonal steps the field allows: %d" % walks)
	check(zero_legs == 0, "no walk leg has length 0 (%d)" % zero_legs)
	check(halted == 0, "every allowed diagonal step is walked to its end (%d of %d halted)" % [halted, walks])
	check(crossed_wall == 0, "no step entered the blocked cell")
	host.queue_free()
	world.free()

func flights(field: TestField) -> void:
	var world := TwilightWorld.new()
	world.field_map = field
	var service: RefCounted = SERVICE.new()
	service.world = world
	var target := Body.new()
	root.add_child(target)
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var admitted: int = 0
	var stopped: int = 0
	for turn: int in 6000:
		if turn % 200 == 0:
			field.blocked.clear()
			for i: int in 60: field.blocked[Vector2i(1700 + random.randi_range(0, 15), 900 + random.randi_range(0, 15))] = true
		var a := Vector2(1700 + random.randf_range(3, 12), 900 + random.randf_range(3, 12))
		var reach: float = 1.5 if turn & 1 else 4.0
		var feet: Vector2 = field.coordinates.grid_to_world(a.x, a.y)
		target.global_position = field.coordinates.grid_to_world(a.x + random.randf_range(-reach, reach), a.y + random.randf_range(-reach, reach))
		if not field.walkable(feet) or not field.walkable(target.global_position): continue
		var release: Vector2 = feet + Vector2(14, -42)
		var end: Vector2 = target.combat_hit_position()
		var steps: int = maxi(1, ceili(release.distance_to(end) / 17.5))
		var arrives: bool = true
		for step: int in steps:
			arrives = arrives and service._flight_clear(release.lerp(end, float(step) / steps), release.lerp(end, float(step + 1) / steps), release, feet, weakref(target))
		if world._has_line_of_sight_world(feet, target.global_position):
			admitted += 1
			if not arrives: stopped += 1
	field.blocked.clear()
	# A closed wall between caster and target, crossed at any angle.
	var walled: int = 0
	var through: int = 0
	for y: int in range(880, 940): field.blocked[Vector2i(1710, y)] = true
	for turn: int in 400:
		var feet: Vector2 = field.coordinates.grid_to_world(random.randf_range(1705, 1709.9), random.randf_range(900, 910))
		target.global_position = field.coordinates.grid_to_world(random.randf_range(1711.1, 1716), random.randf_range(900, 910))
		var release: Vector2 = feet + Vector2(14, -42)
		var end: Vector2 = target.combat_hit_position()
		var steps: int = maxi(1, ceili(release.distance_to(end) / 17.5))
		var arrives: bool = true
		for step: int in steps:
			arrives = arrives and service._flight_clear(release.lerp(end, float(step) / steps), release.lerp(end, float(step + 1) / steps), release, feet, weakref(target))
		walled += 1
		if arrives: through += 1
	field.blocked.clear()
	numbers["flights"] = {"admitted":admitted, "stopped":stopped, "walled":walled, "through":through}
	check(admitted > 1000 and stopped == 0, "a flight whose cast the sight gate admits arrives (%d of %d stopped)" % [stopped, admitted])
	check(walled > 100 and through == 0, "a wall still stops the flight (%d of %d passed)" % [through, walled])
	target.free()
	world.free()

## A monster in reach of the player with a wall between: it must walk, not wait.
func corner_monster(field: TestField) -> void:
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	check(QA.enter_game(world, "기사"), "Main entered")
	# With the original pack Main opens its 523 field deferred after entry. Let
	# that finish and close it before the synthetic field takes its place: the
	# open found a field that is not the game's and has no map data.
	await QA.wait_for_aden_source(self, world)
	if world.current523_aden_play_active: world.close_current523_aden_play(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world.original_population.set_process(false)
	world._clear_monsters()
	world.field_map = field
	var cell := Vector2i(1800, 1000)
	field.blocked.clear()
	for y: int in range(-2, 3): field.blocked[cell + Vector2i(1, y)] = true
	world.player.global_position = field.cell_to_world(cell)
	var actor: TwilightMonster = spawn(world, field.cell_to_world(cell + Vector2i(2, 0)))
	actor.configured_attack_range = 200.0
	actor.aggro_remaining = 10.0
	check(not world._has_line_of_sight_world(actor.global_position, world.player.global_position), "the wall blocks sight in reach")
	var start: Vector2 = actor.global_position
	for step: int in 60:
		if step % 20 == 0: await physics_frame
		actor._tick_ai(1.0 / 30.0)
	check(actor.global_position.distance_to(start) > 12.0, "a monster in reach without sight walks around the wall (%.1f px)" % actor.global_position.distance_to(start))
	actor.free()
	# A diagonal step refused at its corner continues over the open side cell.
	field.blocked.clear()
	field.blocked[cell + Vector2i(1, 0)] = true
	actor = spawn(world, field.cell_to_world(cell))
	var side: Vector2 = actor._open_corner_side(field.cell_to_world(cell + Vector2i(1, 1)))
	check(side.is_equal_approx(field.cell_to_world(cell + Vector2i(0, 1))), "the open side of a blocked corner")
	field.blocked[cell + Vector2i(0, 1)] = true
	check(not actor._open_corner_side(field.cell_to_world(cell + Vector2i(1, 1))).is_finite(), "a corner closed on both sides offers no way")
	actor.free()
	field.blocked.clear()
	shared_world = world

var shared_world: TwilightWorld

func spawn(world: TwilightWorld, at: Vector2) -> TwilightMonster:
	var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"정지 감시 과녁", "hp":90000, "lv":1, "mr":0, "ac":0, "ai":{"aggressive":true}}, world.player, world, null)
	actor.set_physics_process(false)
	actor.global_position = at
	actor.home_position = at
	return actor

func stalled_hunt(field: TestField) -> void:
	var world: TwilightWorld = shared_world
	var watch: RefCounted = world._auto_stall_watch
	var cell := Vector2i(1900, 1000)
	world.player.global_position = field.cell_to_world(cell)
	world.player.set_auto_enabled(true)
	var near: TwilightMonster = spawn(world, field.cell_to_world(cell + Vector2i(1, 1)))
	var other: TwilightMonster = spawn(world, field.cell_to_world(cell + Vector2i(4, 4)))
	await physics_frame
	await physics_frame
	# In reach and in sight, but no attack ever lands.
	var now: int = 1000000
	check(watch.tick(world, near, now) == "" and watch.tick(world, near, now + WATCH.STALL_MS - 1) == "", "no reaction before the time limit")
	world.player_attacks_landed += 1
	check(watch.tick(world, near, now + WATCH.STALL_MS) == "", "a landed attack is progress")
	now += WATCH.STALL_MS
	# Landed attacks that take no HP (기란 감옥's 카운터 배리어) are progress too.
	for hit: int in 20:
		now += 500
		world.player_attacks_landed += 1
		check(watch.tick(world, near, now) == "", "a hit without damage is progress")
	world.auto_attack_timer = 0.0
	var reaction: String = ""
	for wait: int in 12:
		now += 500
		reaction = watch.tick(world, near, now)
		if reaction != "": break
	check(reaction == "step" and world.player.path_index < world.player.click_path.size(), "the first stall steps aside")
	if not world.player.click_path.is_empty():
		check(field.line_clear(world.player.global_position, world.player.click_path[0]) and world._has_line_of_sight_world(world.player.click_path[-1], near.global_position), "the step is legal and keeps the target in sight")
		world.player.global_position = world.player.click_path[-1]
	world.player.clear_click_path()
	var dropped: String = ""
	for wait: int in 12:
		now += 500
		dropped = watch.tick(world, near, now)
		if dropped != "": break
	check(dropped == "drop" and watch.excluded(world._auto_target_life_key(near), now), "no hit after the step sets the target aside")
	check(not watch.excluded(world._auto_target_life_key(other), now), "only that target")
	# The search takes the farther monster now, and the first one again later.
	world._clear_auto_target_search()
	world.auto_target = null
	watch.excluded_until[world._auto_target_life_key(near)] = Time.get_ticks_msec() + 60000
	for tick: int in 40:
		world._acquire_auto_target()
		if world.auto_target != null: break
		await process_frame
	check(world.auto_target == other, "AUTO hunts another target meanwhile")
	watch.excluded_until[world._auto_target_life_key(near)] = 0
	check(not watch.excluded(world._auto_target_life_key(near), Time.get_ticks_msec()), "the exclusion ends")
	# A reason the player is told about is not a stall.
	watch.clear()
	world.player.movement_locked = true
	now += 100000
	for wait: int in 20: check(watch.tick(world, near, now + wait * 500) == "", "a locked player is not stalled")
	world.player.movement_locked = false
	# A cast that is still running is waited for once, a stuck one is not.
	watch.clear()
	now += 100000
	world.pending_attack = {"id": 7}
	var waited: Array = []
	for wait: int in 15:
		waited.append(watch.tick(world, near, now + wait * 500))
		if waited[-1] != "": break
	check(waited.size() > 2 * WATCH.STALL_MS / 500 and waited[-1] == "step", "a running cast gets one more wait %s" % str(waited))
	world.pending_attack = {}
	# A target the player chose is never set aside, only reported.
	watch.clear()
	world.player.clear_click_path()
	now += 100000
	var kept: bool = true
	for wait: int in 40:
		var answer: String = watch.tick(world, near, now + wait * 500, true)
		if answer == "step": world.player.clear_click_path()
		kept = kept and answer != "drop"
	check(kept and watch.excluded_until.is_empty(), "a chosen target is not replaced however long nothing lands")
	check(watch._noticed_ms >= now, "the player is told why AUTO stands")
	# A chosen monster behind walls without a way: AUTO stays with it.
	watch.clear()
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			if x != 0 or y != 0: field.blocked[cell + Vector2i(-5 + x, y)] = true
	near.global_position = field.cell_to_world(cell + Vector2i(-5, 0))
	world.player.global_position = field.cell_to_world(cell)
	world.player.clear_click_path()
	world.auto_target = null
	world.world_interactions.select_monster(near)
	var changed: bool = false
	var clock: int = Time.get_ticks_msec()
	for tick: int in 120:
		clock += 100
		world.auto_repath_timer = 0.0
		world._run_auto_hunt(clock)
		changed = changed or (world.auto_target != null and world.auto_target != near)
		if tick % 10 == 0: await process_frame
	check(not changed and watch.excluded_until.is_empty(), "AUTO does not change a chosen target it cannot reach")
	check(watch._noticed_ms > 0, "the player is told that the way is blocked")
	check(world.world_interactions.primary_monster() == near, "the player's selection itself stays")
	world.player.set_auto_enabled(false)
	check(watch.excluded_until.is_empty(), "switching AUTO off forgets the exclusions")
	field.blocked.clear()
	world.field_map = null
	world.queue_free()
	await process_frame
