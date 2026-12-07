extends "res://scripts/maps/field_population.gd"
class_name OriginalSourcePopulation
const MAX_ACTIVE: int=96
## Live actors farther than this from the player return to the pool.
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
	return (field as OriginalPlayableField).sample_source_spawn(region,world.player.global_position,world.rng,SPAWN_DISTANCE) if field!=null else Vector2.INF
func _process(delta: float) -> void:
	if field==null: return
	if wake_clock<=0:
		for slot: Dictionary in _wake_list():
			if not is_instance_valid(slot.monster): continue
			var monster: TwilightMonster=slot.monster as TwilightMonster
			if monster.dead or monster.global_position.distance_squared_to(world.player.global_position)<=PARK_DISTANCE*PARK_DISTANCE: continue
			if str(slot.region.get("mode","")) == "boss":
				boss_director.capture(str(field.data.map_id),slot.region,monster)
			slot.monster=null
			monster.set_physics_process(false)
			if available.size()<MAX_POOL:
				monster.hide()
				monster.reparent(pool_root,false)
				available.append(monster)
			else:
				world.monsters_root.remove_child(monster)
				monster.queue_free()
	super._process(delta)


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
