extends RefCounted

const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const START = preload("res://scripts/maps/current523_start_village.gd")
const COMPETITION = preload("res://scripts/dungeons/competition_dungeon523.gd")

## TWILIGHT 근사: 원본에 지역→마을 매핑 없음. The return scrolls' ItemBonus
## rows give only TeleportTypeID 2 ("마을 귀환"); the destinations below are
## original Locations "[리스타트 좌표]" rows checked against original
## TerritoriesVillage rectangles, but which region returns to which village is
## this local policy (audit (b), user rule: keep the current regional return).
const FORGOTTEN_SCROLL := 126424
const NEARBY_POLICY := "OWN_523_NEAREST_RESTART_CELL_V1"
const REGIONAL_POLICY := "OWN_523_NAMED_RESTART_LOCATION_V1"
## Locations.ID → TerritoriesVillage.ID for the mainland restart villages.
## Sorted IDs give ties a stable result; the client distance/tie rule is unknown.
const MAINLAND_VILLAGES := {
	467:1362, 468:1364, 469:1370, 470:1369, 471:1366, 472:1365,
	473:1367, 474:1368, 475:1371, 476:1372, 477:1373,
}
## Named local and special-dungeon restart Locations, or an explicit match
## to NC's 7/8 patch note for the two distinct Flame Sanctum Lands.
const REGIONAL_VILLAGES := {
	0:[51,1344], 7783:[153,1350],
	22701:[11241,1372],
	43183:[41913,1372], 43193:[41913,1372], 43203:[41913,1372],
	43213:[41913,1372], 49654:[41913,1372],
	51191:[473,1367], 51201:[473,1367],
}

static func start_village() -> Dictionary:
	return {"location":START.LOCATION.duplicate(), "village":_bounds(START.VILLAGE_TERRITORY),
		"name":START.NAME, "policy":START.POLICY}

static func for_scroll(item_id: int, land_id: int, source_cell: Vector2i) -> Dictionary:
	if item_id == FORGOTTEN_SCROLL:
		# The waiting village is a different Land from the old field's
		# internal restart point 43014. Its Location 43004 lies in the
		# current competition entrance territory 123071.
		var lobby: Dictionary = _verified(43004,123071,REGIONAL_POLICY)
		if not lobby.is_empty():
			lobby["name"] = "잊혀진 섬 대기 마을"
			lobby["entry_waive"] = [COMPETITION.POLICY]
		return lobby
	if REGIONAL_VILLAGES.has(land_id):
		var pair: Array = REGIONAL_VILLAGES[land_id]
		return _verified(pair[0],pair[1],REGIONAL_POLICY)
	if land_id != START.LAND_ID: return start_village()
	var best: Dictionary = {}
	var best_distance: float = INF
	for id: int in MAINLAND_VILLAGES:
		var village: Dictionary = _verified(id,MAINLAND_VILLAGES[id],NEARBY_POLICY)
		if village.is_empty(): continue
		var distance: float = Vector2(source_cell).distance_squared_to(Vector2(village.location.X,village.location.Y))
		if distance < best_distance:
			best = village
			best_distance = distance
	return best

static func _verified(location_id: int, village_id: int, policy: String) -> Dictionary:
	var location: Dictionary = SOURCE.row("Locations",location_id)
	var village: Dictionary = SOURCE.row("TerritoriesVillage",village_id)
	if location.is_empty() or village.get("IsVillage") != true or village.LandID != location.LandID: return {}
	var bounds: Rect2i = _bounds(village)
	if not bounds.has_point(Vector2i(location.X,location.Y)): return {}
	var name: String = str(location.Name).get_slice("] ",1)
	if village_id == 1372: name = "오렌 마을"
	return {"location":location, "village":bounds, "name":name, "policy":policy}

static func _bounds(village: Dictionary) -> Rect2i:
	var first := Vector2i(village.StartX,village.StartY)
	return Rect2i(first,Vector2i(village.EndX,village.EndY)-first+Vector2i.ONE)
