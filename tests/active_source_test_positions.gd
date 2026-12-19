extends RefCounted
## Test-only positions selected from active source spawn cells. No map edits.
## (The native PNG field helpers were removed with that field, 2026-12-09.)
static func _fits(f: PlayableField, p: Vector2, offsets: Array) -> bool:
	if not p.is_finite() or not f.walkable(p) or not f.point_clear(p) or f.is_safe(p): return false
	for value: Variant in offsets:
		if not value is Vector2: return false
		var q: Vector2 = p + value
		if not q.is_finite() or not f.walkable(q) or not f.point_clear(q) or f.is_safe(q): return false
		if not f.line_clear(p,q): return false
	return true

static func combat(world: Node, offsets: Array = [Vector2(30,0)], motion_distance: float = 0.0) -> Vector2:
	var f: PlayableField = world.get("field_map") as PlayableField
	if f == null: return Vector2.INF
	if f is RemakePlayableField:
		for region: Dictionary in f.data.get("monster_spawn",[]):
			var cells: PackedInt32Array = PackedInt32Array(region.get("source_cells",[]))
			if cells.is_empty(): continue
			var stride: int = maxi(1,ceili(float(cells.size()) / 768.0))
			for i: int in range(0,cells.size(),stride):
				var flat: int = cells[i]
				var p: Vector2 = f.cell_to_world(Vector2i(flat % f.width,flat / f.width))
				if _fits(f,p,offsets): return p
		return Vector2.INF
	var player: Node2D = world.get("player") as Node2D
	var here: Vector2 = player.global_position if player!=null else Vector2.INF
	for p: Vector2 in [here,Vector2(3550,4300)]:
		if _fits(f,p,offsets): return p
	# A new character stands in an original village, a safe zone since
	# 6fd700e2 (2026-12-10): take clear ground on the same field outside it,
	# from the field's own landing search (seeded, so every run is the same).
	if here.is_finite() and f.has_method("random_landing"):
		var random := RandomNumberGenerator.new()
		random.seed = 523
		for attempt: int in 64:
			var p: Vector2 = f.random_landing(random, here, 480.0, 4800.0)
			if _fits(f,p,offsets): return p
	return Vector2.INF

## The field input checks can run against just the starting village and
## Dragon Valley crossroads. The village ring then has no combat cell.
## Never substitute a grid for the map's own safety and collision tests.
static func input_corridor(world: Node, offsets: Array) -> Vector2:
	var field: PlayableField = world.get("field_map") as PlayableField
	if field is Current523AdenSourceField and world.current523_aden_source_active():
		var center: Vector2 = field.coordinates.to_world(Vector2(33267,32414))
		var found: Dictionary = field.nearest_clear_point(center, 10, func(point: Vector2) -> bool:
			return _fits(field, point, offsets))
		if found.get("ok",false): return found.position
	return combat(world, offsets)

## A new character stands in an original village, a safe zone since 64598c78
## (2026-12-10) where casts and attacks are refused before payment (8191b97e).
## A check that fights where the character entered moves it to the field's own
## clear combat ground outside the village first. Outside a village, or
## without a field, the position is kept as it is.
static func leave_village(world: Node, offsets: Array = [Vector2(30,0)]) -> Vector2:
	var player: Node2D = world.get("player") as Node2D
	var f: PlayableField = world.get("field_map") as PlayableField
	if player == null: return Vector2.INF
	if f == null or not f.is_safe(player.global_position): return player.global_position
	var p: Vector2 = combat(world, offsets)
	if p.is_finite(): player.global_position = p
	return player.global_position
