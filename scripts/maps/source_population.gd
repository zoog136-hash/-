extends "res://scripts/maps/field_population.gd"
class_name OriginalSourcePopulation
const MAX_ACTIVE: int=96
## Live actors farther than this from the player are taken back.
const PARK_DISTANCE: float=1800.0
## New actors land inside the parking radius with a margin. The 81x81-cell
## sampling window reaches ~1944 px on its diagonal, so a corner spawn was
## parked at the next wake and its slot spawned again: a continuous
## spawn/park churn (~30 full setups a second near bosses, 523.1279).
const SPAWN_DISTANCE: float=PARK_DISTANCE-200.0
func _zone_active(region: Dictionary) -> bool:
	return field!=null and (field as OriginalPlayableField).source_spawn_active(region,world.player.global_position)
func _preadmit_region(region: Dictionary, at: Vector2) -> bool:
	return field!=null and (field as OriginalPlayableField).source_spawn_active(region,at if at.is_finite() else world.player.global_position)
func _spawn_slot(slot: Dictionary) -> void:
	if world.monsters_root.get_child_count()<MAX_ACTIVE: super._spawn_slot(slot)
func _spawn_point(region: Dictionary) -> Vector2:
	if field==null: return Vector2.INF
	var point: Vector2=(field as OriginalPlayableField).sample_source_spawn(region,world.player.global_position,world.rng,SPAWN_DISTANCE)
	if point.is_finite() or str(region.get("mode","normal"))!="boss": return point
	return beside_blocked_boss(field,region,world.player.global_position,SPAWN_DISTANCE)
## A boss area that has no open cell at all (신념의 탑 2층 탐욕의 여왕 벨리엘: one
## cell on her closed dais) never let its boss appear. TWILIGHT approximation:
## she stands on the open cell nearest to it, so she can be reached and fought.
const BLOCKED_BOSS_REACH: int=12
const BLOCKED_BOSS_CELLS: int=16
static func beside_blocked_boss(ground: Object, region: Dictionary, player_position: Vector2, max_distance: float) -> Vector2:
	var box: Rect2i=region.source_rect
	if box.get_area()>BLOCKED_BOSS_CELLS: return Vector2.INF
	var best: Vector2=Vector2.INF
	var nearest: int=0
	var search: Rect2i=box.grow(BLOCKED_BOSS_REACH)
	for y: int in range(search.position.y,search.end.y):
		for x: int in range(search.position.x,search.end.x):
			var away: Vector2i=Vector2i(maxi(maxi(box.position.x-x,x-box.end.x+1),0),maxi(maxi(box.position.y-y,y-box.end.y+1),0))
			var distance: int=away.length_squared()
			if best.is_finite() and distance>=nearest: continue
			var p: Vector2=ground.coordinates.to_world(Vector2(x,y))
			if not ground.walkable(p) or ground.is_safe(p): continue
			# An open cell of the area itself: it was only out of reach.
			if distance==0: return p if p.distance_to(player_position)<=max_distance else Vector2.INF
			best=p;nearest=distance
	return best if best.is_finite() and best.distance_to(player_position)<=max_distance else Vector2.INF
func _process(delta: float) -> void:
	if field==null: return
	# The step below counts wake_clock down and starts it again in one call, so
	# here it is never 0 after the first frame: look at what this frame leaves.
	# (Read as "wake_clock<=0" nobody was ever taken back; after some ten far
	# moves on Aden MAX_ACTIVE was full of them and no monster or boss came.)
	if wake_clock-delta<=0: _release_far()
	super._process(delta)

## Takes back the live actors the player has left behind. No death: no reward and
## no boss timer. A boss keeps its HP, place and form; an ordinary monster is
## placed anew when the player returns. One costs about 1 ms on a PC, so a jump
## away from a full place is spread over the next sweeps.
const RELEASES_PER_SWEEP: int=4
func _release_far() -> void:
	var started: int=FRAME_HITCH.now()
	var taken: int=0
	for slot: Dictionary in _wake_list():
		if taken>=RELEASES_PER_SWEEP: break
		if not is_instance_valid(slot.monster): continue
		var monster: TwilightMonster=slot.monster as TwilightMonster
		if monster.dead or monster.global_position.distance_squared_to(world.player.global_position)<=PARK_DISTANCE*PARK_DISTANCE: continue
		if _keeps_life(slot.region):
			# A boss returns to its saved place. While its area still reaches the
			# player it would be built there again at once and taken back again.
			if _zone_active(slot.region): continue
			boss_director.capture(str(field.data.map_id),slot.region,monster)
		else:
			# Nobody beat it: its next body is a first one, which may stand in
			# view. Kept as a respawn, an area smaller than the screen stayed
			# empty while the player stood in it.
			slot.has_spawned=false
		_clear_summons(monster.get_instance_id())
		slot.monster=null
		if world.selected_monster==monster: world.selected_monster=null
		if world.auto_target==monster: world.auto_target=null
		monster.set_physics_process(false)
		monster.hide()
		# Freed, not pooled (as put_away): it is not dead, so whoever still holds
		# it (an AI user, a summon, a late hit) must see that it is gone.
		monster.queue_free()
		taken+=1
	if taken==0: return
	FRAME_HITCH.count("population.far_released",taken)
	FRAME_HITCH.detail("population.far_release",started)

## Parked slots are indexed by the source cells (PARK_CELL squares) their
## grown zone rect covers; source_spawn_active grows the rect by 40 cells, so
## the player's cell is among the keys of every zone that contains the player.
const PARK_CELL: int = 64
const ZONE_GROW: int = 40
func _park_keys(region: Dictionary) -> Array:
	if field == null or not region.get("source_rect") is Rect2i: return []
	return park_keys_for(region.source_rect)

func _near_park_key() -> Variant:
	if field == null or not is_instance_valid(world) or not is_instance_valid(world.player): return null
	var point: Vector2 = (field as OriginalPlayableField).coordinates.to_source(world.player.global_position)
	if not point.is_finite(): return null
	return park_key_for(point)

static func park_keys_for(rect: Rect2i) -> Array:
	var box: Rect2i = rect.grow(ZONE_GROW)
	var keys: Array = []
	for x: int in range(floori(float(box.position.x) / PARK_CELL), floori(float(box.end.x) / PARK_CELL) + 1):
		for y: int in range(floori(float(box.position.y) / PARK_CELL), floori(float(box.end.y) / PARK_CELL) + 1):
			keys.append(Vector2i(x, y))
	return keys

static func park_key_for(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / PARK_CELL), floori(point.y / PARK_CELL))
