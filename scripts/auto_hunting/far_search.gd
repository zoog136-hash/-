extends RefCounted
## AUTO's search beyond the near monsters, over the rest of 탐색 범위. It runs
## only while nobody is near, one small slice a frame, and AUTO goes on roaming
## meanwhile: the route is searched from the place where it began to the place
## where the monster stood, then joined over the way the hunter has walked since.
## A monster whose way is closed is left out this long (only here: one that
## comes near is taken by the near search at once).
const SKIP_MS: int = 30000
## Every ROUTES closed ways the search rests, twice as long each time.
const ROUTES: int = 3
const PAUSE_MS: int = 3000
const PAUSE_MAX_MS: int = 12000
## A way this many times the straight distance goes round a wall: the monster is
## put after the others for DEFER_MS from the first such one on, then walked to.
const DETOUR_RATIO: int = 2
const DEFER_MS: int = 2000
## So long after that the next long way is a new case.
const DEFER_STALE_MS: int = 10000
## Time of one slice: looking through the monsters, or one route.
const SLICE_USEC: int = 700
## How far along the route a straight walk to it is looked for.
const JOIN_POINTS: int = 6
const GROUND := preload("res://scripts/auto_hunting/ground_reader.gd")
## No slice gets further than this from where it began; the straight line to
## the monster is read at this step too.
const GROUND_CELLS: int = 40
var target: TwilightMonster
var retry_ms: int = 0
var routes: int = 0
var _pause_ms: int = PAUSE_MS
var _skipped: Dictionary[String, int] = {}
var _detoured: Dictionary[String, int] = {}
var _defer_until: int = 0
## The last look found nobody at all in the range beyond the near monsters.
var nobody: bool = false
## Besides the best one there was another to try.
var _others: bool = false
var _actor: int = 0
var _life: int = -1
var _from: Vector2
var _goal: Vector2
var _work: Dictionary = {}
var _found: PackedVector2Array
var _ground := GROUND.new()
var _line: int = 0
var _field: int = 0
var _combat: int = -1
## The corners walked since `_from`, and the last place seen from the last one.
var _trail: PackedVector2Array
var _last: Vector2
## The look through the monsters: who is left, and the best so far.
var _scan: Array[int] = []
var _scan_index: int = 0
var _best: int = 0
var _nearest: float = INF
var _closed: int = 0

## A new range, or AUTO switched: everything is open again.
func reset() -> void:
	stop()
	retry_ms = 0
	routes = 0
	_pause_ms = PAUSE_MS
	_skipped.clear()
	_detoured.clear()
	_defer_until = 0

func stop() -> void:
	target = null
	_actor = 0
	_drop_work()
	_line = 0
	_ground.stop()
	_found = PackedVector2Array()
	_scan.clear()
	_trail = PackedVector2Array()

func skipped(key: String, now: int) -> bool: return _skipped.get(key, 0) > now

## One slice. When it finds somebody, `target` is set and the way returned.
func step(world: Node, now: int) -> PackedVector2Array:
	target = null
	nobody = false
	var field: PlayableField = world.field_map
	var field_id: int = field.get_instance_id() if field != null else 0
	if (_actor != 0 or not _scan.is_empty()) and (_field != field_id or _combat != world.combat_generation): stop()
	if _actor == 0:
		if now > _defer_until + DEFER_STALE_MS: _defer_until = 0
		if now < retry_ms: return PackedVector2Array()
		if _scan.is_empty():
			_field = field_id
			_combat = world.combat_generation
			_begin(world)
		_look(world, now)
		return PackedVector2Array()
	var monster := instance_from_id(_actor) as TwilightMonster if is_instance_id_valid(_actor) else null
	if monster == null or monster.life_id != _life or not _wanted(world, monster, now) or not _follow(world):
		stop()
		return PackedVector2Array()
	if not _found.is_empty():
		var way: PackedVector2Array = _join(world)
		stop()
		target = monster
		_defer_until = 0
		return way
	var route: PackedVector2Array
	if field is Current523AdenSourceField:
		if Engine.get_process_frames() == world._auto_source_search_frame: return PackedVector2Array()
		if not _ground_ready(field): return PackedVector2Array()
		world._auto_source_search_frame = Engine.get_process_frames()
		var slice: Dictionary = small_step(field, _from, _goal, _work)
		if slice.pending:
			_work = slice.work
			return PackedVector2Array()
		route = slice.path
	else:
		route = world.find_world_path(_from, _goal)
		if world._native_route_pending(): return PackedVector2Array()
	_drop_work()
	if route.is_empty():
		stop()
		_close(world, monster, now)
		return route
	_pause_ms = PAUSE_MS
	var key: String = world._auto_target_life_key(monster)
	if _others and (_defer_until == 0 or now < _defer_until) and _detoured.get(key, 0) <= now and _round_a_wall(world, route):
		if _detoured.size() >= 256: _detoured.clear()
		_detoured[key] = now + SKIP_MS
		if _defer_until == 0: _defer_until = now + DEFER_MS
		stop()
		return PackedVector2Array()
	# Joined on the next frame.
	_found = route
	return PackedVector2Array()

func _round_a_wall(world: Node, route: PackedVector2Array) -> bool:
	var first: Vector2i = world._world_to_cell(_from)
	var last: Vector2i = first
	var cells: int = 0
	for corner: Vector2 in route:
		var next: Vector2i = world._world_to_cell(corner)
		cells += maxi(absi(next.x - last.x), absi(next.y - last.y))
		last = next
	return cells > maxi(world.AUTO_DETOUR_CELLS, DETOUR_RATIO * maxi(absi(last.x - first.x), absi(last.y - first.y)))

## The chunks the next slice can touch: first the line to the monster, which
## the field tries before a route, then around the front of the search.
func _ground_ready(field: Current523AdenSourceField) -> bool:
	if not _work.is_empty():
		var frontier: Array[Vector4i] = _work.search.frontier
		return frontier.is_empty() or _ground.ready(field, Vector2i(frontier[0].x, frontier[0].y), GROUND_CELLS)
	var from: Vector2i = field.world_to_cell(_from)
	var to: Vector2i = field.world_to_cell(_goal)
	var steps: int = ceili(maxi(absi(to.x - from.x), absi(to.y - from.y)) / float(GROUND_CELLS))
	while _line <= steps:
		if not _ground.ready(field, from + Vector2i(Vector2(to - from) * (float(_line) / maxi(1, steps))), GROUND_CELLS / 2): return false
		_line += 1
	return true

## A search that looked at thousands of cells takes 2-3 ms to free.
func _drop_work() -> void:
	if _work.has("search") and _work.search.visited.size() > 1000 and _ground.JOBS.accept_new_work():
		var box: Dictionary = {"search":_work.search}
		_work = {}
		_ground.JOBS.retire(WorkerThreadPool.add_task(_empty.bind(box), false, "AUTO far search end"), box)
	else: _work = {}

static func _empty(box: Dictionary) -> void: box.clear()

static func small_step(field: Current523AdenSourceField, from: Vector2, to: Vector2, work: Dictionary) -> Dictionary:
	field.hunt_search_budget_usec = SLICE_USEC
	var slice: Dictionary = field.hunt_path_step(from, to, work)
	field.hunt_search_budget_usec = field.HUNT_SEARCH_BUDGET_USEC
	return slice

## Keeps the way back to `_from`. False when there is none (moved by force).
func _follow(world: Node) -> bool:
	var here: Vector2 = world.player.global_position
	if here == _last: return true
	if not world._has_walk_line(_trail[-1], here):
		if not world._has_walk_line(_last, here) or not world._has_walk_line(_trail[-1], _last): return false
		_trail.append(_last)
	_last = here
	return true

func _join(world: Node) -> PackedVector2Array:
	var here: Vector2 = world.player.global_position
	for index: int in range(mini(JOIN_POINTS, _found.size()) - 1, -1, -1):
		if world._has_walk_line(here, _found[index]): return _found.slice(index)
	for index: int in _trail.size():
		if index == _trail.size() - 1 or world._has_walk_line(here, _trail[index]):
			var back: PackedVector2Array = _trail.slice(0, index + 1)
			back.reverse()
			back.append_array(_found)
			return back
	return _found

func _close(world: Node, monster: TwilightMonster, now: int) -> void:
	if _skipped.size() >= 256: _skipped.clear()
	_skipped[world._auto_target_life_key(monster)] = now + SKIP_MS
	routes += 1
	if routes % ROUTES == 0: _rest(now)

func _rest(now: int) -> void:
	retry_ms = now + _pause_ms
	_pause_ms = mini(_pause_ms * 2, PAUSE_MAX_MS)

func _wanted(world: Node, monster: TwilightMonster, now: int) -> bool:
	if monster.dead or monster.is_queued_for_deletion() or monster.get_parent() != world.monsters_root or not monster.permits_auto_selection(): return false
	var key: String = world._auto_target_life_key(monster)
	return not skipped(key, now) and not world._auto_stall_watch.excluded(key, now) and not world._auto_target_stuck(monster, now) and world.equipment523_can_detect(monster)

func _begin(world: Node) -> void:
	for node: Node in world.monsters_root.get_children(): _scan.append(node.get_instance_id())
	_scan_index = 0
	_best = 0
	_nearest = INF
	_closed = 0
	_others = false

## The nearest one in the range that is not near. One whose way was closed
## before comes after all others, so a crowd of those hides nobody; one behind a
## long way round comes between the two.
func _look(world: Node, now: int) -> void:
	var until: int = Time.get_ticks_usec() + SLICE_USEC
	var here: Vector2 = world.player.global_position
	var cell: Vector2i = world._world_to_cell(here)
	while _scan_index < _scan.size():
		if Time.get_ticks_usec() >= until: return
		var id: int = _scan[_scan_index]
		_scan_index += 1
		var monster := instance_from_id(id) as TwilightMonster if is_instance_id_valid(id) else null
		if monster == null or monster.dead: continue
		var away: float = here.distance_squared_to(monster.global_position)
		if _best != 0 and _closed == 0 and away >= _nearest:
			if not _others: _others = not world._near_auto_target(cell, monster.global_position) and world._in_auto_target_range(monster.global_position) and _wanted(world, monster, now)
			continue
		if world._near_auto_target(cell, monster.global_position) or not world._in_auto_target_range(monster.global_position): continue
		var last: int = _skipped.get(world._auto_target_life_key(monster), 0) if not _skipped.is_empty() else 0
		if last == 0 and now < _defer_until and _detoured.get(world._auto_target_life_key(monster), 0) > now: last = 1
		if _best != 0 and (last > _closed or (last == _closed and away >= _nearest)): continue
		if not _wanted(world, monster, now): continue
		if world.field_map != null and world.field_map.is_safe(monster.global_position): continue
		_others = _others or _best != 0
		_best = id
		_nearest = away
		_closed = last
	_scan.clear()
	var best := instance_from_id(_best) as TwilightMonster if _best != 0 and is_instance_id_valid(_best) else null
	if best == null:
		nobody = true
		_rest(now)
		return
	_actor = _best
	_life = best.life_id
	_from = here
	_last = here
	_trail = PackedVector2Array([here])
	_goal = best.global_position
	world.auto_target_path_checks += 1
