extends SceneTree
## Production S32 rules and automatic acquisition, driven by two synthetic rooms.
const FIELD = preload("res://scripts/maps/current523_source_field.gd")
var checks: int = 0
var failures: Array[String] = []

class Rooms extends FIELD:
	var searches: int = 0

	func _new_path_navigator() -> OriginalSourceNavigation:
		searches += 1
		return super._new_path_navigator()

	func populate(gap_y: int = -1, rule: String = CLIENT_RULE) -> void:
		close()
		width = 128
		height = 64
		coordinates.configure([0, 0], [width, height])
		policy = {"attribute_rule":rule, "path_search_limit":8192,
			"allowed_mask":0, "must_mask":0, "forbidden_mask":0}
		_use_allowlist = false
		path_search_limit_override = -1
		# Simulate an admitted reader; all cell bytes here are synthetic.
		catalog_sha256 = "fixture"
		set_meta("current523_generic_field", true)
		loaded = true
		searches = 0
		for chunk_x: int in [0, 64]:
			var origin := Vector2i(chunk_x, 0)
			var member: String = str(origin)
			var attrs := PackedByteArray()
			attrs.resize(16384)
			var floor_refs := PackedByteArray()
			floor_refs.resize(32768)
			for y: int in range(height):
				for x: int in range(chunk_x, chunk_x + 64):
					if (y >= 10 and y < 48 and ((x >= 30 and x < 63) or (x >= 64 and x < 101))) \
						or (x == 63 and y == gap_y):
						continue
					attrs.encode_u16((y * 64 + x - chunk_x) * 4, 1)
			_source_chunks[origin] = member
			_raw_cache[member] = {"sections":{"attributes":attrs,"floor":floor_refs}}
			_raw_recent.append(member)

class ProbeWorld extends TwilightWorld:
	func equipment523_can_detect(actor: TwilightMonster) -> bool:
		return not actor.concealed523

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("CURRENT523_AUTO_DISCONNECTED_FAIL ", label)

func route(field: Rooms, from: Vector2, to: Vector2) -> PackedVector2Array:
	var work: Dictionary = {}
	for _slice: int in range(256):
		var step: Dictionary = field.hunt_path_step(from, to, work)
		if not step.pending: return step.path
		work = step.work
	check(false, "cooperative route completed in the fixture")
	return PackedVector2Array()

func add_target(world: ProbeWorld, at: Vector2) -> TwilightMonster:
	var target: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(target)
	target.set_physics_process(false)
	target.global_position = at
	return target

func profile(world: ProbeWorld, winner: TwilightMonster, expected: PackedVector2Array) -> Dictionary:
	var field: Rooms = world.field_map
	var times: Array[int] = []
	var start_searches: int = field.searches
	var total_usec: int = 0
	for _frame: int in range(256):
		await process_frame
		var started: int = Time.get_ticks_usec()
		var actual: PackedVector2Array = world._acquire_auto_target()
		var elapsed: int = Time.get_ticks_usec() - started
		times.append(elapsed)
		total_usec += elapsed
		if not actual.is_empty():
			check(world.auto_target == winner and actual == expected, "world selects the same nearest reachable actor and waypoints")
			break
	check(world.auto_target == winner, "world acquisition finishes")
	times.sort()
	return {"searches":field.searches - start_searches, "callbacks":times.size(),
		"cpu_us":total_usec, "max_us":times[-1], "p95_us":times[ceili(times.size() * 0.95) - 1]}

func run() -> void:
	var field := Rooms.new()
	field.populate()
	check(field.static_pursuit_epoch() != 0, "fixture exercises the admitted 523 route navigator")
	var from: Vector2 = field.cell_to_world(Vector2i(62, 28))
	var across: Vector2 = field.cell_to_world(Vector2i(64, 28))
	check(route(field, from, across).is_empty(), "exhaustive search fails across the separating wall")
	var shifted: Vector2 = field.cell_to_world(Vector2i(61, 28))
	var opposite: Vector2 = field.cell_to_world(Vector2i(65, 29))
	check(route(field, shifted, opposite).is_empty() and field.searches == 1,
		"one complete component serves another start and goal")
	check(route(field, across, opposite) == field.path(across, opposite),
		"an origin outside the proven component keeps its own reachable routes")

	field.populate(45)
	field.path_search_limit_override = 32
	check(route(field, from, across).is_empty(), "low search cap alone can produce a failure")
	field.path_search_limit_override = -1
	var detour: PackedVector2Array = route(field, from, across)
	check(not detour.is_empty() and detour == field.path(from, across),
		"new admission and raised cap still find the exact detour")
	field.populate(-1, FIELD.OWN_RULE)
	check(route(field, from, across).is_empty() and route(field, shifted, opposite).is_empty() and field.searches == 2,
		"nonverified policy does not reuse the component")

	field.populate()
	var world := ProbeWorld.new()
	world.field_map = field
	world.player = load("res://scenes/Player.tscn").instantiate()
	world.monsters_root = Node2D.new()
	root.add_child(world.player)
	root.add_child(world.monsters_root)
	world.player.set_physics_process(false)
	world.player.global_position = from
	for i: int in range(24):
		add_target(world, field.cell_to_world(Vector2i(64 + i / 6, 25 + i % 6)))
	var goal: Vector2 = field.cell_to_world(Vector2i(53, 28))
	var winner: TwilightMonster = add_target(world, goal)
	add_target(world, goal) # Equal distance must preserve original child order.
	var expected: PackedVector2Array = field.path(from, goal)
	var cold: Dictionary = await profile(world, winner, expected)
	check(cold.searches == 1, "24 unreachable actors require only one real search")
	# Simulate expiration of the per-actor retry cache during the same field admission.
	world.auto_target_failed_paths.clear()
	var warm: Dictionary = await profile(world, winner, expected)
	check(warm.searches == 0, "subsequent acquisition reuses the same disconnected terrain proof")
	world.player.free()
	world.monsters_root.free()
	world.free()
	await main_routes()
	print("CURRENT523_AUTO_DISCONNECTED_RESULT ", JSON.stringify({"checks":checks,
		"failures":failures, "cold":cold, "warm":warm}))
	quit(0 if failures.is_empty() else 1)

## Compare reacquisition after a previously pursued actor is behind a wall.
## Main owns all selection, path, sight, range and attack decisions. Advance
## along validated waypoints explicitly so machine speed never moves the goal.
func main_routes() -> void:
	var saved_profile = preload("res://tests/pack_profile.gd")
	var aside: Dictionary = saved_profile.set_aside([preload("res://scripts/maps/current523_aden_play_options.gd").PATH])
	var world: TwilightWorld = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000
	check(preload("res://tests/qa_class_selection.gd").enter_game(world,"기사"), "enter Main for pursuit")
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(true)
	world.field_population.set_process(false)
	world._clear_monsters()
	var field := Rooms.new()
	world.field_map = field
	var times: Array[int] = []
	var report: Array = []
	for gap: int in [-1,31]:
		field.populate(gap)
		world.player.global_position = field.cell_to_world(Vector2i(62,28))
		world.player.clear_click_path()
		world.auto_target_failed_paths.clear()
		world._clear_auto_target_search()
		world.auto_repath_timer = 0
		world.auto_attack_timer = 0
		world.auto_target_next_search_ms = 0
		world._auto_target_refresh_ms = Time.get_ticks_msec() + 30000
		var targets: Array[TwilightMonster] = []
		for cell: Vector2i in [Vector2i(64,28),Vector2i(65,28),Vector2i(56,28)]:
			var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
			world.monsters_root.add_child(actor)
			actor.setup({"name":"route fixture","hp":90000,"lv":1,"mr":0,"ac":0},world.player,world,null)
			actor.set_physics_process(false)
			actor.global_position = field.cell_to_world(cell)
			targets.append(actor)
		world.auto_target = targets[0]
		var winner: TwilightMonster = targets[2] if gap == -1 else targets[0]
		var reached := false
		var ticks := 0
		var steps := 0
		for i: int in range(96):
			await process_frame
			var start := Time.get_ticks_usec()
			world._run_auto_hunt()
			times.append(Time.get_ticks_usec() - start)
			ticks += 1
			if not world.pending_attack.is_empty():
				reached = world.pending_attack.normal and world.pending_attack.target.get_ref() == winner
				world._release_player_attack(int(world.pending_attack.id))
				world.player.cancel_attack()
				break
			if world.player.path_index < world.player.click_path.size():
				var next: Vector2 = world.player.click_path[world.player.path_index]
				check(field.line_clear(world.player.global_position,next), "pursuit leg never crosses the wall")
				world.player.global_position = next
				world.player.path_index += 1
				steps += 1
		check(reached and steps > 0, "AUTO reaches and attacks the correct target, gap=%d" % gap)
		check(field.searches == 1, "pursuit and the next target share the closed-room proof, gap=%d" % gap)
		report.append({"gap":gap,"ticks":ticks,"searches":field.searches,"legs":steps,"attack":reached})
		world.auto_target = null
		world.selected_monster = null
		for actor in targets: actor.free()
	times.sort()
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"cases":report,"samples":times.size(),"max_us":times[-1],"p95_us":times[ceili(times.size()*0.95)-1],"over16":times.filter(func(v):return v>16000).size()}))
	await moving_corner(world, field)
	await interrupt_pursuit(world,field)
	world.field_map = null
	field.close()
	world.queue_free()
	await process_frame
	if saved_profile.moved(aside): check(saved_profile.restore(aside), "restore map selection")

func interrupt_pursuit(world: TwilightWorld, field: Rooms) -> void:
	field.populate()
	world.player.clear_click_path()
	world.player.global_position = field.cell_to_world(Vector2i(62,28))
	world.auto_repath_timer = 0.0
	world.auto_target_next_search_ms = 0
	world._auto_target_refresh_ms = Time.get_ticks_msec() + 30000
	world.auto_target_failed_paths.clear()
	world._clear_auto_target_search()
	var actors: Array[TwilightMonster] = []
	for x: int in [64,59,56]:
		var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
		world.monsters_root.add_child(actor)
		actor.set_physics_process(false)
		actor.global_position = field.cell_to_world(Vector2i(x,28))
		actors.append(actor)
	world.auto_target = actors[0]
	await process_frame
	world._run_auto_hunt()
	check(not world._auto_pursuit_work.is_empty() and world.auto_target_failed_paths.is_empty(), "pending pursuit is not a failed target")
	actors[0].dead = true
	await process_frame
	world._run_auto_hunt()
	check(world.auto_target == actors[1] and world._auto_pursuit_work.is_empty(), "target change drops old frontier and follows live actor")
	world.auto_stuck_time = 2.1
	world.auto_repath_timer = 0.0
	await process_frame
	world._run_auto_hunt()
	check(world.auto_target == null and world.player.click_path.is_empty(), "stalled route is released")
	await process_frame
	world._run_auto_hunt()
	check(world.auto_target == actors[2], "stalled actor cannot block the next reachable target")
	world.player.clear_click_path()
	actors[0].dead = false
	world.auto_target = actors[0]
	world.auto_repath_timer = 0.0
	world._auto_target_refresh_ms = Time.get_ticks_msec() + 30000
	await process_frame
	world._run_auto_hunt()
	check(not world._auto_pursuit_work.is_empty(), "another pursuit starts with a fresh frontier")
	world.player.set_auto_enabled(false)
	check(world._auto_pursuit_work.is_empty(), "stopping AUTO releases the pending field reader")

## Same living actor changes cells during pursuit, behind a long wall with a
## real passage. Keep the route legs and attack marker under Main's control.
func moving_corner(world: TwilightWorld, field: Rooms) -> void:
	field.populate(46)
	world.player.global_position = field.cell_to_world(Vector2i(62,11))
	world.player.clear_click_path()
	world._clear_auto_target_search()
	world.auto_target_failed_paths.clear()
	world.auto_repath_timer = 0.0
	world.auto_attack_timer = 0.0
	world._auto_target_refresh_ms = Time.get_ticks_msec() + 30000
	world.rng.seed = 5231752
	var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"moving corner","hp":90000,"lv":1,"mr":0,"ac":0},world.player,world,null)
	actor.set_physics_process(false)
	world.auto_target = actor
	var initial_hp: int = actor.hp
	var ticks: Array[int] = []
	var pending := 0
	var legs := 0
	var first_leg := 0
	var first_hit := 0
	var stops := 0
	for i: int in range(96):
		await process_frame
		if i < 8:
			actor.global_position = field.cell_to_world(Vector2i(64,11 + i % 2))
		var start := Time.get_ticks_usec()
		world._run_auto_hunt()
		ticks.append(Time.get_ticks_usec() - start)
		if i == 7: stops = field.searches
		if not world._auto_pursuit_work.is_empty(): pending += 1
		check(world.auto_target == actor and world.auto_target_failed_paths.is_empty(), "no false failure or dropped actor during interrupted pursuit")
		if not world.pending_attack.is_empty():
			check(world.pending_attack.normal and world.pending_attack.target.get_ref() == actor, "marker belongs to the moving actor")
			world._release_player_attack(int(world.pending_attack.id))
			world.player.cancel_attack()
			if actor.hp < initial_hp:
				first_hit = i + 1
				break
			world.auto_attack_timer = 0.0 # A miss may retry without measuring attack cadence.
		if world.player.path_index < world.player.click_path.size():
			var point: Vector2 = world.player.click_path[world.player.path_index]
			check(field.line_clear(world.player.global_position,point), "moving target never permits a wall crossing")
			if first_leg == 0: first_leg = i + 1
			world.player.global_position = point
			world.player.path_index += 1
			legs += 1
	check(pending > 0 and legs > 0 and first_hit > 0, "split pursuit reaches the same moving actor and deals damage")
	check(stops == 1 and field.searches == 1, "seven adjacent moves of the same actor do not restart the pursuit")
	ticks.sort()
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"moving_frontier":true,"changes":7,"searches_by_stop":stops,"searches":field.searches,"pending":pending,"first_leg":first_leg,"legs":legs,"hit_tick":first_hit,"max_us":ticks[-1],"p95_us":ticks[ceili(ticks.size()*0.95)-1],"over16":ticks.filter(func(v):return v>16000).size()}))
	world.auto_target = null
	world.selected_monster = null
	actor.free()
