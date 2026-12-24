extends RefCounted
## AUTO's search beyond the near monsters, over the rest of 탐색 범위. It runs
## only while nobody is near, one route slice a frame, and AUTO goes on roaming
## meanwhile: the route is searched from the place where it began to the place
## where the monster stood, then joined from where the hunter is.
## A monster whose way is closed is left out this long (only here: one that
## comes near is taken by the near search at once).
const SKIP_MS: int = 30000
## Every ROUTES closed ways the search rests, twice as long each time.
const ROUTES: int = 3
const PAUSE_MS: int = 3000
const PAUSE_MAX_MS: int = 12000
var target: TwilightMonster
var retry_ms: int = 0
var routes: int = 0
var _pause_ms: int = PAUSE_MS
var _skipped: Dictionary[String, int] = {}
var _actor: int = 0
var _life: int = -1
var _from: Vector2
var _goal: Vector2
var _work: Dictionary = {}
var _field: int = 0
var _combat: int = -1

## A new range, or AUTO switched: everything is open again.
func reset() -> void:
	stop()
	retry_ms = 0
	routes = 0
	_pause_ms = PAUSE_MS
	_skipped.clear()

func stop() -> void:
	target = null
	_actor = 0
	_work = {}

func skipped(key: String, now: int) -> bool: return _skipped.get(key, 0) > now

## One slice. When it finds somebody, `target` is set and the way returned
## (empty when the hunter must search its own way from here).
func step(world: Node, now: int) -> PackedVector2Array:
	target = null
	var field: PlayableField = world.field_map
	var field_id: int = field.get_instance_id() if field != null else 0
	if _actor != 0 and (_field != field_id or _combat != world.combat_generation): stop()
	if _actor == 0:
		if now < retry_ms or not _begin(world, now): return PackedVector2Array()
		_field = field_id
		_combat = world.combat_generation
	var monster := instance_from_id(_actor) as TwilightMonster if is_instance_id_valid(_actor) else null
	if monster == null or monster.life_id != _life or not _wanted(world, monster, now):
		stop()
		return PackedVector2Array()
	var route: PackedVector2Array
	if field is Current523AdenSourceField:
		if Engine.get_process_frames() == world._auto_source_search_frame: return PackedVector2Array()
		world._auto_source_search_frame = Engine.get_process_frames()
		var slice: Dictionary = field.hunt_path_step(_from, _goal, _work)
		if slice.pending:
			_work = slice.work
			return PackedVector2Array()
		route = slice.path
	else:
		_from = world.player.global_position
		route = world.find_world_path(_from, monster.global_position)
		if world._native_route_pending(): return PackedVector2Array()
	stop()
	if route.is_empty():
		_close(world, monster, now)
		return route
	_pause_ms = PAUSE_MS
	target = monster
	var here: Vector2 = world.player.global_position
	if here == _from: return route
	if world._has_walk_line(here, route[0]): return route
	if world._has_walk_line(here, _from):
		route.insert(0, _from)
		return route
	return PackedVector2Array()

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

## The nearest one in the range that is not near. One whose way was closed
## before comes after all others, so a crowd of those hides nobody.
func _begin(world: Node, now: int) -> bool:
	var here: Vector2 = world.player.global_position
	var cell: Vector2i = world._world_to_cell(here)
	var best: TwilightMonster = null
	var nearest: float = INF
	var closed: int = 0
	for node: Node in world.monsters_root.get_children():
		var monster := node as TwilightMonster
		if monster == null or monster.dead: continue
		var away: float = here.distance_squared_to(monster.global_position)
		var last: int = _skipped.get(world._auto_target_life_key(monster), 0) if not _skipped.is_empty() else 0
		if best != null and (last > closed or (last == closed and away >= nearest)): continue
		if world._near_auto_target(cell, monster.global_position) or not world._in_auto_target_range(monster.global_position) or not _wanted(world, monster, now): continue
		if world.field_map != null and world.field_map.is_safe(monster.global_position): continue
		best = monster
		nearest = away
		closed = last
	if best == null:
		_rest(now)
		return false
	_actor = best.get_instance_id()
	_life = best.life_id
	_from = here
	_goal = best.global_position
	world.auto_target_path_checks += 1
	return true
