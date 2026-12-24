extends RefCounted
## 켄트 성 공성전 rules read from the original 523 tables: castle, cost, places,
## objects and hold times (user decision 2026-12-23: 켄트 first, as in the
## original). The constant types carry no name in the client; the four used here
## are matched by value to the official rules (30/20 minutes held, 50 minutes of
## siege, level 55, 3,000 adena for a move to the siege ground).
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const CASTLE: int = 3
const LAND: int = 4
const GATES: Array[String] = ["main","west","east"]
const TITLES: Dictionary = {"main":"성문","west":"서문","east":"동문","tower":"수호탑"}
const KINDS: Dictionary = {13:"main",23:"west",33:"east",3:"tower",43:"flag"}
const PLACES: Dictionary = {"left":"LeftLocationID","center":"CenterLocationID","right":"RightLocationID","gate":"GateLocationID","tower":"TowerLocationID"}
const PLACE_NAMES: Dictionary = {"left":"좌측","center":"중앙","right":"우측","gate":"성문 안쪽","tower":"수호탑"}
## BonusType PVPDamageReduction and PVPMeleeAdditionDamage -> the keys the
## world reads against AI users.
const LORD_BONUS: Dictionary = {301:"pvp_damage_reduction",311:"pvp_melee_damage"}
## 켄트 내성.
const INNER: int = 22803
const GUARD_NPC: int = 17213
## Sunday (KST): declarations 19:00-20:00, siege from 20:00. The start hour is
## the client's own Sunday 20:00 window of the 공성 던전 (WeeklyOpenTimeEntity
## 4508); the preparation hour is the official notice's.
const DAY: int = 86400
const WEEK: int = 7 * DAY
const KST: int = 9 * 3600
const START_SECOND: int = 20 * 3600
const PREPARE_SECONDS: int = 3600

static var _data: Dictionary = {}
static var _generation: int = -1

static func data() -> Dictionary:
	if SOURCE.not_installed(): return {}
	if _generation != SOURCE.cache_generation():
		_generation = SOURCE.cache_generation()
		_data = _read()
	return _data

static func _constant(type: int, unit: int) -> int:
	for row: Dictionary in SOURCE.related("SiegeConstantData","SiegeConstantTypeID",type):
		if int(row.get("UnitID",0)) == unit: return int(row.get("Value",0))
	return 0

static func _box(id: int) -> Rect2i:
	var row: Dictionary = SOURCE.row("Territories",id)
	if row.is_empty() or int(row.get("LandID",-1)) != LAND: return Rect2i()
	return Rect2i(int(row.StartX),int(row.StartY),int(row.EndX)-int(row.StartX)+1,int(row.EndY)-int(row.StartY)+1)

## {} when any part is missing: no siege is opened on guessed values.
static func _read() -> Dictionary:
	var castle: Dictionary = SOURCE.row("CastleClass",CASTLE)
	if int(castle.get("LandID",-1)) != LAND or int(castle.get("DeclareCostCurrencyID",0)) != 1: return {}
	var out: Dictionary = {"name":str(castle.get("Name","켄트 성")),"cost":int(castle.DeclareCost),"keep":_constant(3,17),"take":_constant(13,17),
		"seconds":_constant(53,17),"level":_constant(163,1),"travel":_constant(481,1),"places":{},"objects":{},"flags":[],"guards":[]}
	if out.keep <= 0 or out.take <= 0 or out.seconds <= 0 or out.level <= 0: return {}
	for key: String in PLACES:
		var row: Dictionary = SOURCE.row("Locations",int(castle.get(PLACES[key],0)))
		if int(row.get("LandID",-1)) != LAND: return {}
		out.places[key] = Vector2i(int(row.X),int(row.Y))
	# The inner castle (켄트 내성 귀환 지점) and the holder's title.
	var inner: Dictionary = SOURCE.row("Locations",int(castle.get("InnerCastleLocationID",0)))
	if int(inner.get("LandID",-1)) == INNER: out.inner = {"land":int(inner.LandID),"cell":Vector2i(int(inner.X),int(inner.Y))}
	# 성주의 위엄 (BuffClass 52544): +3 PvP reduction and +3 PvP melee damage.
	out.lord = {}
	for link: Dictionary in SOURCE.related("BuffBonus","BuffClassID",_constant(254,1)):
		var bonus: Dictionary = SOURCE.row("Bonus",int(link.BonusID))
		if LORD_BONUS.has(int(bonus.get("BonusTypeID",0))): out.lord[LORD_BONUS[int(bonus.BonusTypeID)]] = int(bonus.Value)
	out.title = text("DescData_Korean",int(castle.get("OwnerTitleDescID",0)),"켄트 성주")
	for row: Dictionary in SOURCE.related("SiegeObjectData","SiegeCastleID",CASTLE):
		var kind: String = KINDS.get(int(row.get("ObjectDataType",0)),"")
		if kind.is_empty(): continue
		var spot: Rect2i = _box(int(row.get("SpawnTerritoryID",0)))
		var npc: Dictionary = SOURCE.row("NpcClass",int(row.get("NpcClassID",0)))
		if not spot.has_area() or npc.is_empty(): return {}
		if kind == "flag":
			out.flags.append({"npc":int(npc.ID),"cell":spot.position})
			continue
		var edge: Rect2i = _box(int(row.get("EdgeTerritoryID",0)))
		if not edge.has_area(): return {}
		out.objects[kind] = {"npc":int(npc.ID),"cell":spot.position,"box":edge,"hp":int(npc.HP)}
	for view: Dictionary in SOURCE.related("NpcSpawnPackNpcClassView","NpcClassID",GUARD_NPC):
		for link: Dictionary in SOURCE.related("NpcSpawnPackTerritory","NpcSpawnPackID",int(view.NpcSpawnPackID)):
			var post: Rect2i = _box(int(link.TerritoriesID))
			if post.has_area() and int(view.get("IsSpawn",0)) == 1: out.guards.append({"cell":post.position,"level":int(view.NpcLevel)})
	for zone: Dictionary in SOURCE.related("SiegeZoneData","CastleClassID",CASTLE):
		if int(zone.get("SiegeZoneDataTypeID",0)) == 3: out.zone = _box(int(zone.TerritoryID))
	if out.objects.size() != 4 or not out.has("zone"): return {}
	return out

## UITextData_Korean / UIErrorTextData_Korean row, or the same words.
static func text(table: String, id: int, fallback: String, values: Array = []) -> String:
	var line: String = str(SOURCE.row(table,id).get("Description","")).strip_edges() if not SOURCE.not_installed() else ""
	if line.is_empty(): line = fallback
	for index: int in values.size(): line = line.replace("{%d}" % index,str(values[index]))
	return line

## The siege Sunday this moment belongs to: from a Sunday's 19:00 until the
## next Sunday's 19:00 it is that Sunday's start (unix time of 20:00 KST).
static func start_of(unix_time: int) -> int:
	# 1970-01-04 was a Sunday.
	var since: int = unix_time + KST - 3 * DAY - START_SECOND + PREPARE_SECONDS
	return floori(float(since) / WEEK) * WEEK + 3 * DAY + START_SECOND - KST

static func phase(unix_time: int, seconds: int = 3000) -> String:
	var start: int = start_of(unix_time)
	if unix_time < start: return "prepare"
	return "war" if unix_time < start + seconds else "none"

static func next_start(unix_time: int, seconds: int = 3000) -> int:
	var start: int = start_of(unix_time)
	return start if unix_time < start + seconds else start + WEEK

static func clock(seconds: int) -> String:
	seconds = maxi(0,seconds)
	if seconds >= DAY: return "%d일 %d시간" % [seconds / DAY,seconds % DAY / 3600]
	if seconds >= 3600: return "%d시간 %d분" % [seconds / 3600,seconds % 3600 / 60]
	return "%d분 %02d초" % [seconds / 60,seconds % 60]
