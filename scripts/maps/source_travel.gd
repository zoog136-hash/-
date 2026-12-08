extends RefCounted
## Source-grid position helpers for the current original field (the 523 host
## Aden is an OriginalPlayableField): the save keeps the player's source cell
## and grid identity, and restores it only on the same grid.
##
## The L1J source-travel maps (l1_* catalog, field loader, portals and the
## getback return) were removed (user rule 2026-12-08: original 523 only).
static func read_object(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary: return {}
	return parser.data

static func snapshot(world: Node) -> Dictionary:
	if not (world.field_map is OriginalPlayableField): return {}
	var field: OriginalPlayableField = world.field_map
	return {"source_map_id":field.definition.source_map_id,"source":field.coordinates.source_components(world.player.global_position),"grid_sha256":field.definition.source_sha256}

static func restore_position(world: Node, record: Dictionary) -> Array:
	var field: OriginalPlayableField = world.field_map
	if int(record.get("source_map_id",-1)) != int(field.definition.source_map_id) or str(record.get("grid_sha256","")) != str(field.definition.source_sha256): return []
	var source: Array = record.get("source",[])
	if source.size() != 2: return []
	var p: Vector2 = field.coordinates.components_to_world(source)
	return [p.x,p.y] if p.is_finite() and field.walkable(p) and field.point_clear(p) else []
