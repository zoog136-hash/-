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
	for p: Vector2 in [player.global_position if player!=null else Vector2.INF,Vector2(3550,4300)]:
		if _fits(f,p,offsets): return p
	return Vector2.INF
