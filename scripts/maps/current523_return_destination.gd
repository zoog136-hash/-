extends RefCounted

const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const START = preload("res://scripts/maps/current523_start_village.gd")
const COMPETITION = preload("res://scripts/dungeons/competition_dungeon523.gd")

## The return scrolls' ItemBonus rows give only TeleportTypeID 2 ("마을 귀환").
## Where a place returns to comes from the original restart rows, in this order:
##  1. a named restart Location of the Land (REGIONAL_VILLAGES);
##  2. on the mainland, for a death the restart zone the cell lies in
##     (RESTART_ZONES), for a return scroll and outside every zone the nearest
##     restart point (NC's guide: the return scroll leads to the nearby
##     village; docs/START_VILLAGE523.md);
##  3. CompetitionDungeonLand -> CompetitionDungeon.HomeTerritoriesID, the home
##     territory of a world or master dungeon (dungeon_home);
##  4. the Land-wide "[리스타트 좌표] [지역] 이름" box of a town's own dungeon
##     (REGION_LANDS).
## A Land without any of these keeps 기란 마을 (사용자 결정 2026-11-17). The
## tables name these rows; no row states outright that a death reads them.
const FORGOTTEN_SCROLL := 126424
const NEARBY_POLICY := "OWN_523_NEAREST_RESTART_CELL_V1"
const REGIONAL_POLICY := "OWN_523_NAMED_RESTART_LOCATION_V1"
## Locations.ID → TerritoriesVillage.ID for the mainland restart villages and
## the 설벽 camp of 고룡의 성지 ("[리스타트 좌표] 야영지"). 페트라 마을 has no
## Location: a negative key is the Territories.ID of its restart box.
## Sorted IDs give ties a stable result; the client distance/tie rule is unknown.
const MAINLAND_VILLAGES := {
	467:1362, 468:1364, 469:1370, 470:1369, 471:1366, 472:1365,
	473:1367, 474:1368, 475:1371, 476:1372, 477:1373,
	43561:128261, -256972:256972,
}
## The "[리스타트 좌표] [지역] 이름" boxes that divide the mainland (Territories
## 1851-1862, and 128101 of 고룡의 성지) → the restart Location of the village
## each names. 용의 계곡 has no village: its region is 기란, as the row says
## (추정). In the rows two boxes share their edge cells: the first one counts.
const RESTART_ZONES := {
	128101:43561, 1851:467, 1852:468, 1853:469, 1854:470, 1855:471, 1856:472,
	1857:473, 1858:473, 1859:474, 1860:475, 1861:476, 1862:477,
}
const ZONE_POLICY := "ORIGINAL_523_RESTART_ZONE_V1"
## Named restart rows of one Land: [Locations.ID (negative = a Territories.ID,
## its centre), TerritoriesVillage.ID], or an explicit match to NC's 7/8 patch
## note for the two distinct Flame Sanctum Lands.
const REGIONAL_VILLAGES := {
	0:[51,1344], 7783:[153,1350],
	22701:[11241,1372],
	22801:[11491,1373], # "[리스타트]몽환의섬"
	43183:[41913,1372], 43193:[41913,1372], 43203:[41913,1372],
	43213:[41913,1372], 49654:[41913,1372],
	44544:[43014,154142], # "[잊혀진 섬][리스타트 좌표] 시작 마을"
	46401:[-159033,1371], 46411:[-159033,1371], # "[화염던전] 1층 2층 리스타트 좌표"
	47962:[-201112,1371], # "[리스타트 좌표] 화염 웅덩이 웰던"
	48401:[-215341,1365], 48411:[-215341,1365], 48421:[-215341,1365], 48431:[-215341,1365], # "[어둠의 수련던전][리스타트] 은기사 마을 부활"
	51191:[473,1367], 51201:[473,1367],
}
## Lands whose own Land-wide restart box (Territories 78, 79, 1356, 1359, 1438,
## 1850, 1864-1867, 1883-1896, 1908) names a region with one village. The
## 윈다우드 boxes (수련 던전, 침묵의 동굴) name a region with two: left at 기란.
const REGION_LANDS := {
	1:[51,1344], 2:[51,1344], 3:[51,1344],
	5140:[153,1350], 12146:[153,1350], 12149:[153,1350],
	17:[470,1369], 19:[470,1369], 20:[470,1369], 21:[470,1369],
	59:[474,1368], 60:[474,1368], 61:[474,1368], 62:[474,1368], 63:[474,1368], 65:[474,1368],
	75:[476,1372], 76:[476,1372], 77:[476,1372], 280:[476,1372], 281:[476,1372], 282:[476,1372], 283:[476,1372], 284:[476,1372],
	1931:[477,1373],
}
const DUNGEON_POLICY := "ORIGINAL_523_COMPETITION_HOME_TERRITORY_V1"
## The tower lobby's home territory is the whole lobby; inside it the original
## marks one "부활 리스타트" box per tower.
const TOWER_LOBBY_HOME := 160312
const PRIDE_RESTART := 160332
const FAITH_RESTART := 200431
const FAITH_LANDS := [47914, 48274, 48774]
## Shown names; the rows are named for the client's developers.
const HOME_NAMES := {
	127824:"침묵의 동굴", 127834:"테베 대기방", 127844:"잊혀진 섬 대기 마을", 158793:"격돌의 탑 경유지",
	160332:"오만의 탑 입구", 170312:"기르타스 레이드 입구", 171662:"티칼 대기 지점", 200431:"신념의 탑 입구",
	201094:"비탄의 동굴", 206791:"아틀란티스 종료 마을", 217552:"에오딘 성채 입구", 247042:"공허의 성역",
	264238:"혼돈의 개미굴 야영지", 264248:"해적섬 마을", 264258:"수호자의 거점 항구", 264268:"지배의 탑 입구",
	264278:"지구라트 출구", 264288:"마족들의 땅", 287481:"기억의 섬 대기마을",
}

static func start_village() -> Dictionary:
	return {"location":START.LOCATION.duplicate(), "village":_bounds(START.VILLAGE_TERRITORY),
		"name":START.NAME, "policy":START.POLICY}

## `item_id` 0 is a death, else the return scroll that is read.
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
	if land_id != START.LAND_ID:
		var home: Dictionary = dungeon_home(land_id)
		if not home.is_empty(): return home
		if REGION_LANDS.has(land_id):
			var pair: Array = REGION_LANDS[land_id]
			var village: Dictionary = _verified(pair[0],pair[1],REGIONAL_POLICY)
			if not village.is_empty(): return village
		return start_village()
	if item_id == 0:
		var zone: Dictionary = _restart_zone(source_cell)
		if not zone.is_empty(): return zone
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

## The village of the mainland restart zone around `cell`, {} outside of all.
static func _restart_zone(cell: Vector2i) -> Dictionary:
	for id: int in RESTART_ZONES:
		var box: Dictionary = SOURCE.row("Territories",id)
		if box.is_empty() or int(box.LandID) != START.LAND_ID or not _bounds(box).has_point(cell): continue
		return _verified(RESTART_ZONES[id],MAINLAND_VILLAGES[RESTART_ZONES[id]],ZONE_POLICY)
	return {}

## The home territory of the world/master dungeon a Land belongs to; {} when no
## row links the Land or the original gives no home. Several rows can hold one
## Land: a row in service (DungeonState 4) before an ended one, then the newer.
static func dungeon_home(land_id: int) -> Dictionary:
	var best: Dictionary = {}
	for link: Dictionary in SOURCE.related("CompetitionDungeonLand","LandID",land_id):
		var dungeon: Dictionary = SOURCE.row("CompetitionDungeon",int(link.CompetitionDungeonID))
		if int(dungeon.get("HomeTerritoriesID",0)) <= 0: continue
		if best.is_empty() or _service_rank(dungeon) > _service_rank(best): best = dungeon
	if best.is_empty(): return {}
	var id: int = int(best.HomeTerritoriesID)
	if id == TOWER_LOBBY_HOME: id = FAITH_RESTART if land_id in FAITH_LANDS else PRIDE_RESTART
	var box: Dictionary = SOURCE.row("Territories",id)
	if box.is_empty() or int(box.LandID) < 0: return {}
	# A dungeon that ends in Giran town uses the usual restart point.
	if int(box.LandID) == START.LAND_ID: return start_village() if START.in_village(_center(box)) else {}
	return {"location":_box_location(box), "village":_home_bounds(box), "name":str(HOME_NAMES.get(id,str(box.Name))),
		"policy":DUNGEON_POLICY, "entry_waive":[COMPETITION.POLICY], "in_land_rules":true}

static func _service_rank(dungeon: Dictionary) -> int:
	return int(dungeon.ID)+(1000000 if int(dungeon.get("DungeonState",0)) == 4 else 0)

## Clear cells are looked for around the box: in its village when the original
## marks one there, else within a few cells of the box.
static func _home_bounds(box: Dictionary) -> Rect2i:
	var home: Rect2i = _bounds(box)
	var best: Rect2i = home.grow(8)
	var found: bool = false
	for village: Dictionary in SOURCE.related("TerritoriesVillage","LandID",int(box.LandID)):
		if village.get("IsVillage") != true: continue
		var bounds: Rect2i = _bounds(village)
		if not bounds.encloses(home) or mini(bounds.size.x,bounds.size.y) < 8: continue
		if not found or bounds.get_area() < best.get_area(): best = bounds; found = true
	return best

static func _center(box: Dictionary) -> Vector2i:
	return Vector2i((int(box.StartX)+int(box.EndX))/2,(int(box.StartY)+int(box.EndY))/2)

static func _box_location(box: Dictionary) -> Dictionary:
	var at: Vector2i = _center(box)
	return {"ID":int(box.ID), "Name":str(box.Name), "LandID":int(box.LandID), "X":at.x, "Y":at.y}

static func _verified(location_id: int, village_id: int, policy: String) -> Dictionary:
	var location: Dictionary = SOURCE.row("Locations",location_id) if location_id >= 0 else {}
	if location_id < 0:
		var box: Dictionary = SOURCE.row("Territories",-location_id)
		if not box.is_empty(): location = _box_location(box)
	var village: Dictionary = SOURCE.row("TerritoriesVillage",village_id)
	if location.is_empty() or village.get("IsVillage") != true or village.LandID != location.LandID: return {}
	var bounds: Rect2i = _bounds(village)
	if not bounds.has_point(Vector2i(location.X,location.Y)): return {}
	var name: String = str(location.Name).get_slice("] ",1)
	match village_id:
		1372: name = "오렌 마을"
		1373: name = "아덴 마을"
		1371: name = "웰던 마을"
		1365: name = "은기사 마을"
		128261: name = "설벽 야영지"
		256972: name = "페트라 마을"
		154142: name = "잊혀진 섬 시작 마을"
	return {"location":location, "village":bounds, "name":name, "policy":policy, "in_land_rules":int(location.LandID) != START.LAND_ID}

static func _bounds(village: Dictionary) -> Rect2i:
	var first := Vector2i(village.StartX,village.StartY)
	return Rect2i(first,Vector2i(village.EndX,village.EndY)-first+Vector2i.ONE)
