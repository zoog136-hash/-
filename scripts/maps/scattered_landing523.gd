extends RefCounted
## Arrivals whose one original Territory box covers several closed rooms:
## 듀펠게넌 잔당 토벌 (six Lands) and 무너지는 섬 1라운드. Taking the first clear
## cell always chose the same room, so the monsters and bosses of the others
## were never met on foot. The tables name no room, door or second arrival, so
## a random cell of the box is a TWILIGHT approximation. Only these Lands with
## exactly their own arrival box; a saved spot, a return or any other box lands
## as before.
const CONTENT = preload("res://scripts/content523/content523.gd")
const SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
const PURGE_BOX: Array = [32760, 32945, 32976, 33018]
const ARRIVALS: Dictionary = {
	51122: PURGE_BOX, 51132: PURGE_BOX, 51142: PURGE_BOX, 51152: PURGE_BOX, 51162: PURGE_BOX, 51172: PURGE_BOX,
	44631: [32448, 32832, 32831, 33215],
}
const TRIES: int = 400
## A room is at least this many connected cells; the pockets between walls in
## these boxes have 20 or fewer, the smallest room with monsters over 400.
const ROOM_CELLS: int = 256

## The arrival box a move into `land_id` asks for, or []. The content travel
## (content523.landing_windows) asks for the middle of the same box first.
static func box_for(land_id: int, bounds: Array) -> Array:
	var box: Array = ARRIVALS.get(land_id, [])
	if box.is_empty() or bounds.size() != 4: return []
	var asked: Array = bounds.map(func(value: Variant) -> int: return int(value))
	return box if asked == box or asked == CONTENT.landing_windows(box)[0] else []

## A random clear cell of the arrival box from which a monster area can be walked to,
## in the shape choose_source_landing returns, or {} when none was found.
static func choose(field: Object, land_id: int, bounds: Array, random: RandomNumberGenerator) -> Dictionary:
	var box: Array = box_for(land_id, bounds)
	if box.is_empty(): return {}
	if not SPAWNS.apply(field).ok: return {}
	var areas: Array = field.data.monster_spawn.map(func(region: Dictionary) -> Rect2i: return region.source_rect)
	var walker: RefCounted = field._new_path_navigator()
	var trapped: Dictionary = {}
	for attempt: int in TRIES:
		var cell := Vector2i(random.randi_range(box[0], box[2]), random.randi_range(box[1], box[3]))
		if trapped.has(cell): continue
		var landing: Dictionary = field.choose_source_landing([cell.x, cell.y, cell.x, cell.y])
		if landing.get("ok", false) and _in_room(field, walker, cell, areas, trapped): return landing
	return {}

## Whether `cell` stands in a room with a monster area. The cells of a pocket
## or an empty room are added to `trapped`.
static func _in_room(field: Object, walker: RefCounted, cell: Vector2i, areas: Array, trapped: Dictionary) -> bool:
	var origin: Vector2i = field.coordinates.origin
	var seen: Dictionary = {cell: true}
	var open: Array[Vector2i] = [cell]
	var monsters: bool = false
	var next: int = 0
	while next < open.size():
		var at: Vector2i = open[next]
		next += 1
		monsters = monsters or areas.any(func(area: Rect2i) -> bool: return area.has_point(at))
		if monsters and seen.size() >= ROOM_CELLS: return true
		for heading: int in walker.DIRECTIONS.size():
			var to: Vector2i = at + walker.DIRECTIONS[heading]
			if seen.has(to) or not walker.can_step(at - origin, heading): continue
			seen[to] = true
			open.append(to)
	trapped.merge(seen)
	return false
