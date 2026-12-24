extends SceneTree
## 설정 > 탐색 범위 on actual Main: "자동 사냥 시작 지점부터 탐색할 최대 범위" in the
## cells the row shows (30 / 60 / 90 / Off). It was a sixth of that and followed
## the player. Near monsters stay first, the start point is taken again after a
## jump, another map or a walk by hand, and AUTO neither turns back and forth
## at the edge nor stands before a field of monsters it cannot reach.
const QA = preload("res://tests/qa_class_selection.gd")
const Prefs = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
## Open ground; `solid` cells cannot be walked, nothing in `cut` is reachable.
class OpenField extends PlayableField:
	var solid: Dictionary[Vector2i, bool] = {}
	var cut: Rect2i
	var path_search_limit_override: int = -1
	var limits: Array[int] = []
	func _init() -> void:
		bounds = Rect2(0, 0, 9600, 9600)
		data = {"map_id":"range_test", "map_name":"범위 시험", "npc_spawn":[]}
	func walkable(p: Vector2) -> bool: return bounds.has_point(p) and not solid.has(world_to_cell(p))
	func point_clear(p: Vector2, _padding: float = 24.0) -> bool: return walkable(p)
	func is_safe(_p: Vector2) -> bool: return false
	func line_clear(_from: Vector2, to: Vector2) -> bool: return walkable(to) and not cut.has_point(world_to_cell(to))
	func path(from: Vector2, to: Vector2) -> PackedVector2Array:
		limits.append(path_search_limit_override)
		return PackedVector2Array([to]) if line_clear(from, to) else PackedVector2Array()
	func region_at(_p: Vector2) -> Dictionary: return {"id":"field", "type":"combat"}

const HOME := Vector2i(150, 150)
var world: TwilightWorld
var field: OpenField
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("AUTO_SEARCH_RANGE_FAIL ", label)
	return ok

func reset() -> void:
	DirAccess.remove_absolute(Prefs.OPTION_PATH)
	Prefs.reload_saved()

func run() -> void:
	var kept: PackedByteArray = FileAccess.get_file_as_bytes(Prefs.OPTION_PATH) if FileAccess.file_exists(Prefs.OPTION_PATH) else PackedByteArray()
	reset()
	root.size = Vector2i(2000, 897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000.0
	for i: int in 6: await process_frame
	if check(QA.enter_game(world, "기사"), "Main entered"):
		await QA.wait_for_aden_source(self, world)
		if world.current523_aden_play_active: world.close_current523_aden_play(false)
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world._clear_monsters()
		world._clear_drops()
		field = OpenField.new()
		world.field_map = field
		range_cells()
		near_first()
		start_point()
		edge()
		roaming()
		unreachable()
		closed_way_opens()
		attacker()
		chosen_far()
		moved_by_hand()
		crowd()
		way_back()
	world.queue_free()
	await process_frame
	reset()
	if not kept.is_empty():
		var file := FileAccess.open(Prefs.OPTION_PATH, FileAccess.WRITE)
		file.store_buffer(kept)
		file.close()
	print("AUTO_SEARCH_RANGE_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func stand(cell: Vector2i) -> void: world.player.global_position = world._cell_to_world(cell)

func monster(cell: Vector2i) -> TwilightMonster:
	var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"범위", "hp":900000, "lv":1, "mr":0, "ac":0, "ai":{"aggressive":false}}, world.player, world, null)
	actor.set_physics_process(false)
	actor.global_position = world._cell_to_world(cell)
	return actor

func start(cell: Vector2i = HOME) -> void:
	world.player.set_auto_enabled(false)
	stand(cell)
	world.player.set_auto_enabled(true)
	world.auto_target_failed_paths.clear()
	world.auto_target_stuck_until.clear()

func ticks(count: int = 6) -> TwilightMonster:
	for i: int in count:
		world._auto_target_refresh_ms = 0
		world.auto_target_next_search_ms = 0
		world.auto_far.retry_ms = 0
		world.auto_attack_timer = 1.0
		world._run_auto_hunt()
	return world.auto_target if is_instance_valid(world.auto_target) else null

## Walks the hunter there a few cells at a time, as AUTO does.
func walk(to: Vector2i) -> void:
	var cell: Vector2i = world._world_to_cell(world.player.global_position)
	while cell != to:
		cell += (to - cell).clamp(Vector2i(-5, -5), Vector2i(5, 5))
		stand(cell)
		ticks(1)

func range_cells() -> void:
	for row: Array in [["30", 28, 33], ["60", 58, 63], ["90", 88, 93], ["off", 140, 0], ["", 58, 63]]:
		reset()
		if row[0] != "": Prefs.store(Prefs.SEARCH_KEY, row[0])
		for column: int in [1, 2]:
			if row[column] == 0: continue
			var actor: TwilightMonster = monster(HOME + Vector2i(row[column], 0))
			start()
			check((ticks() == actor) == (column == 1), "%s 셀: a monster %d cells from the start" % [row[0] if row[0] != "" else "untouched, 60", row[column]])
			actor.free()
	reset()

func near_first() -> void:
	var near: TwilightMonster = monster(HOME + Vector2i(6, 0))
	var far: TwilightMonster = monster(HOME + Vector2i(-30, 0))
	start()
	check(ticks() == near, "the near monster first")
	near.dead = true
	check(ticks() == far, "then the far one")
	var newcomer: TwilightMonster = monster(HOME + Vector2i(0, 5))
	check(world._auto_target_refresh_ms <= Time.get_ticks_msec() + world.AUTO_FAR_REFRESH_MS, "on the way to it AUTO looks again within a second")
	check(ticks() == newcomer, "a near one that turns up comes first")
	for actor: Node in [near, far, newcomer]: actor.free()

func start_point() -> void:
	var beyond: TwilightMonster = monster(HOME + Vector2i(75, 0))
	start()
	ticks(1)
	walk(HOME + Vector2i(50, 0))
	check(ticks() == null and world.auto_range.start == HOME, "the range stays where AUTO started %s %s" % [world.auto_range.start, world.auto_target])
	# A jump inside the map (teleport, revival, schedule return).
	start()
	ticks(1)
	stand(HOME + Vector2i(50, 0))
	check(ticks() == beyond and world.auto_range.start == HOME + Vector2i(50, 0), "a jump starts a new range")
	start()
	ticks(1)
	var map: String = world.active_map_id
	stand(HOME + Vector2i(5, 0))
	world.active_map_id = "another floor"
	ticks(1)
	check(world.auto_range.start == HOME + Vector2i(5, 0), "another map starts a new range")
	world.active_map_id = map
	start()
	ticks(1)
	world.player.set_manual_click_path(PackedVector2Array([world._cell_to_world(HOME + Vector2i(12, 0))]), world._cell_to_world(HOME + Vector2i(12, 0)))
	stand(HOME + Vector2i(8, 0))
	world._run_auto_hunt()
	world.player.clear_click_path()
	ticks(1)
	check(world.auto_range.start == HOME + Vector2i(8, 0), "a walk by hand takes the range along")
	beyond.free()

func edge() -> void:
	var actor: TwilightMonster = monster(HOME + Vector2i(58, 0))
	start()
	ticks()
	walk(HOME + Vector2i(55, 0))
	var changes: int = 0
	for step: int in 20:
		actor.global_position = world._cell_to_world(HOME + Vector2i(59 + (step % 2) * 4, 0))
		changes += int(ticks(1) != actor)
	check(changes == 0, "a target crossing the edge is kept (%d changes)" % changes)
	actor.global_position = world._cell_to_world(HOME + Vector2i(70, 0))
	check(ticks() == null, "one that left for good is dropped")
	actor.free()

## A step whose inner ways are all taken by bodies may lead out once.
func roaming() -> void:
	Prefs.store(Prefs.SEARCH_KEY, "30")
	start()
	ticks(1)
	walk(HOME + Vector2i(30, 0))
	var outside: int = 0
	var steps: int = 0
	for i: int in 60:
		world._auto_roam_retry_ms = 0
		ticks(1)
		if not world.player.click_path.is_empty():
			steps += 1
			world.player.global_position = world.player.click_path[-1]
			world.player.clear_click_path()
		outside = maxi(outside, world.auto_range.distance(world._world_to_cell(world.player.global_position), HOME))
	check(steps > 40 and outside <= 30 + world.AUTO_ROAM_CELLS, "roaming goes on and stays inside (%d steps, %d cells)" % [steps, outside])
	# Walls on every inner side: another way out is taken instead of standing.
	stand(HOME + Vector2i(30, 0))
	for y: int in range(-1, 2):
		for x: int in range(-1, 1):
			if x != 0 or y != 0: field.solid[HOME + Vector2i(30 + x, y)] = true
	var moved: bool = false
	for i: int in 30:
		world._auto_roam_retry_ms = 0
		ticks(1)
		moved = moved or not world.player.click_path.is_empty()
	check(moved, "a wall at the edge does not hold AUTO")
	field.solid.clear()
	world.player.clear_click_path()
	reset()

func unreachable() -> void:
	var actors: Array[TwilightMonster] = []
	for i: int in 24: actors.append(monster(HOME + Vector2i(20 + i % 6 * 3, i / 6 * 3)))
	field.cut = Rect2i(HOME + Vector2i(15, -5), Vector2i(40, 40))
	start()
	var routes: int = world.auto_target_path_checks
	var roamed: int = -1
	for i: int in 40:
		world._auto_target_refresh_ms = 0
		world.auto_target_next_search_ms = 0
		world.auto_attack_timer = 1.0
		world._run_auto_hunt()
		if roamed < 0 and not world.player.click_path.is_empty(): roamed = i
	routes = world.auto_target_path_checks - routes
	evidence["unreachable"] = {"monsters":24, "routes":routes, "roams_after_ticks":roamed}
	check(routes <= world.auto_far.ROUTES and roamed >= 0 and roamed <= 10, "24 unreachable monsters: %d routes, roams after %d ticks" % [routes, roamed])
	# The next search goes on with others: the one that can be reached is found
	# behind the ones that cannot, and no monster costs a second route.
	var open_one: TwilightMonster = monster(HOME + Vector2i(-50, 0))
	var searches: int = 0
	routes = world.auto_target_path_checks
	while world.auto_target != open_one and searches < 20:
		searches += 1
		world.auto_far.retry_ms = 0
		for i: int in 8:
			world.auto_target_next_search_ms = 0
			world._run_auto_hunt()
	evidence["behind_unreachable"] = {"searches":searches, "routes":world.auto_target_path_checks - routes}
	check(world.auto_target == open_one and world.auto_target_path_checks - routes <= 24, "a reachable one behind them is found: %s" % str(evidence.behind_unreachable))
	open_one.free()
	for actor: TwilightMonster in actors: actor.free()
	field.cut = Rect2i()
	world.player.set_auto_enabled(false)

## A far monster whose way was closed waits, but not once it comes near.
func closed_way_opens() -> void:
	var actor: TwilightMonster = monster(HOME + Vector2i(30, 0))
	field.cut = Rect2i(HOME + Vector2i(29, -1), Vector2i(3, 3))
	start()
	ticks()
	var routes: int = world.auto_target_path_checks
	check(world.auto_far.skipped(world._auto_target_life_key(actor), Time.get_ticks_msec()), "a closed far way is remembered")
	check(ticks() == null and world.auto_target_path_checks == routes, "and not searched again at once")
	actor.global_position = world._cell_to_world(HOME + Vector2i(6, 0))
	check(ticks() == actor, "the same monster is taken as soon as it comes near")
	actor.global_position = world._cell_to_world(HOME + Vector2i(30, 0))
	field.cut = Rect2i()
	start()
	check(ticks() == actor, "switching AUTO on again opens every way")
	Prefs.store(Prefs.SEARCH_KEY, "30")
	start()
	field.cut = Rect2i(HOME + Vector2i(29, -1), Vector2i(3, 3))
	ticks()
	field.cut = Rect2i()
	Prefs.store(Prefs.SEARCH_KEY, "90")
	check(ticks() == actor, "so does another range")
	reset()
	actor.free()

## Beyond the edge only one that attacks the hunter is fought.
func attacker() -> void:
	Prefs.store(Prefs.SEARCH_KEY, "30")
	var actor: TwilightMonster = monster(HOME + Vector2i(38, 0))
	start()
	ticks(1)
	walk(HOME + Vector2i(30, 0))
	check(ticks() == null, "a calm monster over the edge is left alone")
	actor.aggro_remaining = 5.0
	check(ticks() == actor, "one that attacks from there is answered")
	actor.returning_home = true
	check(ticks() == null, "until it goes home")
	reset()
	actor.free()

## A target AUTO follows by itself or for the player keeps the usual capped
## route search; the wide one is the far search's own, in small slices.
func chosen_far() -> void:
	var actor: TwilightMonster = monster(HOME + Vector2i(30, 0))
	field.solid[HOME + Vector2i(15, 0)] = true
	start()
	field.limits.clear()
	world._auto_pursuit_path(actor, false)
	check(field.limits == [world.AUTO_PURSUIT_SEARCH_NODES], "a chosen far target: %s" % str(field.limits))
	field.solid.clear()
	var slices := SliceField.new()
	world.field_map = slices
	start()
	for i: int in 12:
		world._auto_source_search_frame = -1
		world.auto_target_next_search_ms = Time.get_ticks_msec() + 60000
		world.auto_target_failed_search_actor_count = world.monsters_root.get_child_count()
		world._run_auto_hunt()
	check(slices.budgets.size() >= 2 and slices.budgets.max() <= 1000, "far slices stay under 1 ms: %s" % str(slices.budgets))
	check(slices.hunt_search_budget_usec == slices.HUNT_SEARCH_BUDGET_USEC, "the usual slice comes back after them")
	check(world.auto_target == actor, "and they find the far monster")
	# On the way a near one round a corner: its search outlives a change of cell.
	var near: TwilightMonster = monster(HOME)
	near.global_position = slices.cell_to_world(slices.world_to_cell(world.player.global_position) + Vector2i(8, 0))
	slices.slices_left = 4
	var began: int = slices.starts
	for i: int in 8:
		world._auto_source_search_frame = -1
		world.auto_target_next_search_ms = 0
		world._auto_target_refresh_ms = 0
		world.player.global_position += Vector2(0, 32)
		world._run_auto_hunt()
		if world.auto_target == near: break
	check(world.auto_target == near and slices.starts == began + 1, "one near search while the hunter walks on (%d)" % (slices.starts - began))
	near.free()
	# A body in the way: the monster is set aside after the stuck time.
	start()
	world._run_auto_hunt()
	world.auto_target = actor
	world.selected_monster = actor
	world.player.set_click_path(PackedVector2Array([actor.global_position]), actor.global_position)
	world._auto_target_refresh_ms = Time.get_ticks_msec() + 60000
	world.auto_stuck_time = 0.5
	world.auto_repath_timer = 0.0
	world._run_auto_hunt()
	check(world.auto_target == actor and world.auto_stuck_time == 0.5, "a short stop does not end the far walk")
	world.auto_stuck_time = 2.1
	world.auto_repath_timer = 0.0
	world._run_auto_hunt()
	check(world.auto_target == null and world._auto_target_stuck(actor, Time.get_ticks_msec()), "a long one sets the monster aside")
	world.auto_target_stuck_until.clear()
	world.field_map = field
	actor.free()
	world.player.set_auto_enabled(false)

class SliceField extends Current523AdenSourceField:
	var budgets: Array[int] = []
	var slices_left: int = 1
	var starts: int = 0
	func _init() -> void:
		bounds = Rect2(0, 0, 9600, 9600)
		data = {"map_id":"range_test", "map_name":"범위 시험", "npc_spawn":[]}
	func walkable(p: Vector2) -> bool: return bounds.has_point(p)
	func point_clear(p: Vector2, _padding: float = 24.0) -> bool: return walkable(p)
	func is_safe(_p: Vector2) -> bool: return false
	func line_clear(_from: Vector2, _to: Vector2) -> bool: return true
	func region_at(_p: Vector2) -> Dictionary: return {"id":"field", "type":"combat"}
	func world_to_cell(p: Vector2) -> Vector2i: return Vector2i((p / 32.0).floor())
	func cell_to_world(c: Vector2i) -> Vector2: return (Vector2(c) + Vector2(0.5, 0.5)) * 32.0
	func hunt_path_step(_from: Vector2, to: Vector2, work: Dictionary = {}) -> Dictionary:
		budgets.append(hunt_search_budget_usec)
		if work.is_empty():
			starts += 1
			return {"pending":true, "work":{"search":OriginalSourceNavigation.PathSearch.new(), "left":slices_left}}
		work.left -= 1
		if work.left > 0: return {"pending":true, "work":work}
		return {"pending":false, "path":PackedVector2Array([to])}

## The route found is joined over the way walked meanwhile, round a corner too.
class CornerField extends OpenField:
	var corner: Vector2i
	func line_clear(from: Vector2, to: Vector2) -> bool:
		var a: Vector2i = world_to_cell(from)
		var b: Vector2i = world_to_cell(to)
		return walkable(to) and (a.x == b.x or a.y == b.y)
	func path(from: Vector2, to: Vector2) -> PackedVector2Array:
		return PackedVector2Array([cell_to_world(Vector2i(world_to_cell(to).x, world_to_cell(from).y)), to])

func way_back() -> void:
	var corners := CornerField.new()
	world.field_map = corners
	var actor: TwilightMonster = monster(HOME + Vector2i(30, 20))
	start()
	var far: Object = world.auto_far
	far.step(world, 0) # chooses
	stand(HOME + Vector2i(0, -3))
	far.step(world, 0) # the route
	stand(HOME + Vector2i(-3, -3))
	var way: PackedVector2Array = far.step(world, 0)
	check(far.target == actor and way.size() >= 3, "a route is joined after roaming: %s" % str(way))
	var at: Vector2 = world.player.global_position
	var open: bool = not way.is_empty() and way[-1] == actor.global_position
	for point: Vector2 in way:
		open = open and corners.line_clear(at, point)
		at = point
	check(open, "every leg of it can be walked %s" % str(way))
	start()
	far.step(world, 0)
	stand(HOME + Vector2i(-5, -5))
	far.step(world, 0)
	check(far.target == null and far.step(world, 0).is_empty() and far.target == null, "a push out of sight starts it anew")
	world.field_map = field
	actor.free()

## What AUTO was hunting before a walk by hand or a jump is left there.
func moved_by_hand() -> void:
	var old: TwilightMonster = monster(HOME + Vector2i(4, 0))
	start()
	check(ticks() == old, "the hunt before the jump")
	var here: TwilightMonster = monster(HOME + Vector2i(-42, 0))
	stand(HOME + Vector2i(-30, 0))
	check(ticks() == here, "after a jump the closer one is hunted, not the old one")
	start()
	check(ticks() == old, "the hunt before the walk")
	world.player.set_manual_click_path(PackedVector2Array([world._cell_to_world(HOME + Vector2i(-31, 0))]), world._cell_to_world(HOME + Vector2i(-31, 0)))
	for cell: int in [-10, -20, -30]:
		stand(HOME + Vector2i(cell, 0))
		world._run_auto_hunt()
	world.player.clear_click_path()
	check(ticks() == here, "nor after a walk by hand")
	# A look for near monsters does not throw a route search to the target away.
	var work: Dictionary = {"actor":here.get_instance_id()}
	world._auto_pursuit_work = work
	world.auto_target_next_search_ms = 0
	world._refresh_auto_hunt_target(Time.get_ticks_msec())
	check(world.auto_target == here and world._auto_pursuit_work == work, "a refresh keeps the pending route search")
	world._auto_pursuit_work = {}
	old.free()
	here.free()

## Closed ways that may be tried again come after the ones never tried.
func crowd() -> void:
	var actors: Array[TwilightMonster] = []
	for i: int in 3: actors.append(monster(HOME + Vector2i(20 + i * 3, 0)))
	var open_one: TwilightMonster = monster(HOME + Vector2i(-50, 0))
	field.cut = Rect2i(HOME + Vector2i(15, -5), Vector2i(20, 10))
	start()
	ticks(1)
	world.auto_far.stop()
	for actor: TwilightMonster in actors: world.auto_far._skipped[world._auto_target_life_key(actor)] = 1
	var routes: int = world.auto_target_path_checks
	check(ticks(4) == open_one and world.auto_target_path_checks == routes + 1, "one never tried comes before closed ones")
	open_one.free()
	for actor: TwilightMonster in actors: actor.free()
	field.cut = Rect2i()
	world.player.set_auto_enabled(false)
