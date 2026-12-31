extends RefCounted
## Castle siege rules read from the original 523 tables: castle, cost, places,
## objects and hold times, for each castle of CASTLES (user decision 2026-12-23:
## 켄트 first, as in the original). What the tables do not tell stands in
## CASTLES, so that a castle is data and castle_war.gd has no castle of its own.
## The constant types carry no name in the client; the four used here are matched
## by value to the official rules (30/20 minutes held, 50 minutes of siege, level
## 55, 3,000 adena for a move to the siege ground).
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const KENT: int = 3
const GIRAN: int = 54
const ADEN: int = 68
const PLACES: Dictionary = {"left":"LeftLocationID","center":"CenterLocationID","right":"RightLocationID","gate":"GateLocationID","tower":"TowerLocationID"}
const PLACE_NAMES: Dictionary = {"left":"좌측","center":"중앙","right":"우측","gate":"성문 안쪽","tower":"수호탑"}
## key: the save's own entry. land / inner: the siege ground and the inner castle
## (of the player's own server: the Land whose InnerCastle attribute names the
## castle; it has the merchants and the castle's dungeon). own_ground: the ground
## is a Land of its own, open during the siege only.
## kinds: SiegeObjectDataType -> the name of an object here, or the names of
## several of that type in the order of the table. layers: the gates of
## each wall from the outside in; a wall is open once one of its gates is broken.
## seals: what must also fall before the tower can be struck. wards: for each
## wall the cells behind it (켄트 성: everything east of its 성문). front: for each
## gate the cell it is reached from, seen from the gate.
## hit: what a landed hit takes (TWILIGHT, siege_object.gd). 아덴 성's own HP, 3200
## + 8000 + 4x800 + 1200 on the way to the crown, is for the clans of all servers:
## at the measured 5 hits a second of a player with four AI users 1 a hit is the
## whole 50 minutes; with 4 it is about as long as 기란 성 (user decision
## 2026-12-25 "추천대로 해": 4 stays).
## every_weeks / week: which Sundays (week 0: 1970-01-04). The original's own help
## (Siege_Popup_HelpBox): 기란 성 every other week in turn with 켄트 성, 아덴 성
## every five weeks; which weeks is TWILIGHT's. start: second of the day.
## owner_free: whoever holds another castle declares without a fee.
## needs_castle: only the holder of that castle declares (0: anyone).
## entry_waive: rules of a siege ground of its own that a paid move passes.
## death_exempt: no experience or item is lost on the siege ground. The original
## loses items in 기란 성 and 아덴 성; not here (user decision 2026-12-24).
## seal_buffs: seal -> BuffClass of the side that broke it, for that siege; the
## four are one original buff group, so one of them counts.
const OWN_GROUND_WAIVE: Array = ["SiegeItemDrop","SiegeItemDropGrade3","SiegeItemDropGrade4","SiegeItemDropGrade5","SiegeItemDropGrade6","SiegeItemDropGrade7","RemoveBuffOnLeave","PccheckLog"]
const CASTLES: Dictionary = {KENT:{"key":"kent_castle","land":4,"inner":22803,"own_ground":false,"hit":1,
	"kinds":{13:"main",23:"west",33:"east",3:"tower",43:"flag"},
	"titles":{"main":"성문","west":"서문","east":"동문","tower":"수호탑"},
	"layers":[["main","west","east"]],"seals":[],"wards":[[Rect2i(33111,0,1000000,1000000)]],
	"front":{"main":Vector2i(-1,0),"west":Vector2i(-1,0),"east":Vector2i(-1,0)},"guard_npc":17213,
	"every_weeks":2,"week":1,"start":START_SECOND,
	"owner_free":false,"needs_castle":0,"entry_waive":[],"death_exempt":true,"seal_buffs":{},"mark":157974},
	GIRAN:{"key":"giran_castle","land":45194,"inner":45204,"own_ground":true,"hit":1,
	"kinds":{81:"left",13:"right",23:"side_left",33:"side_right",64:"inner",3:"tower"},
	"titles":{"left":"외성문(좌)","right":"외성문(우)","side_left":"쪽문(좌)","side_right":"쪽문(우)","inner":"내성문","tower":"수호탑"},
	"layers":[["left","right","side_left","side_right"],["inner"]],"seals":[],
	"wards":[[Rect2i(33575,32627,112,116)],[Rect2i(33601,32655,62,57)]],
	"front":{"left":Vector2i(-2,0),"right":Vector2i(0,1),"side_left":Vector2i(0,1),"side_right":Vector2i(0,1),"inner":Vector2i(0,2)},"guard_npc":0,
	"every_weeks":2,"week":0,"start":START_SECOND,
	"owner_free":true,"needs_castle":0,"entry_waive":OWN_GROUND_WAIVE,"death_exempt":true,"seal_buffs":{},"mark":181304},
	ADEN:{"key":"aden_castle","land":49128,"inner":47311,"own_ground":true,"hit":4,
	"kinds":{13:"outer",64:"inner_right",178:"inner_left",148:["atun","jow","gillian","crister"],3:"tower"},
	"titles":{"outer":"외성문","inner_right":"내성문(우)","inner_left":"내성문(좌)","atun":"아툰의 석상","jow":"조우의 석상","gillian":"질리언의 석상","crister":"크리스터의 석상","tower":"수호탑"},
	"layers":[["outer"],["inner_right","inner_left"]],"seals":["atun","jow","gillian","crister"],
	"wards":[[Rect2i(33800,33200,300,266)],[Rect2i(33904,33316,94,108)]],
	"front":{"outer":Vector2i(0,1),"inner_right":Vector2i(0,1),"inner_left":Vector2i(-1,0)},"guard_npc":0,
	"every_weeks":5,"week":2,"start":START_SECOND,
	"owner_free":false,"needs_castle":GIRAN,"entry_waive":OWN_GROUND_WAIVE,"death_exempt":true,
	"seal_buffs":{"atun":75718,"jow":75708,"gillian":75728,"crister":75738},"mark":328048}}
const INNER_CASTLE: int = 123
## BonusType -> [key of world.gd _active_item_buff_total, divisor].
const RECEIVERS: Dictionary = preload("res://scripts/loot/equipment_buff523.gd").RECEIVERS
## DeclareCostCurrencyID -> the key of the bag that holds it ("" = adena).
const WALLETS: Dictionary = {1:"",21:"명예 코인"}
## Currency 21 AssetID.
const COIN_PICTURE: int = 47861
## BonusType PVPDamageReduction and PVPMeleeAdditionDamage -> the keys the
## world reads against AI users.
const LORD_BONUS: Dictionary = {301:"pvp_damage_reduction",311:"pvp_melee_damage"}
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

static func data(castle: int = KENT) -> Dictionary:
	if SOURCE.not_installed(): return {}
	if _generation != SOURCE.cache_generation():
		_generation = SOURCE.cache_generation()
		_data = {}
	if not _data.has(castle): _data[castle] = _read(castle)
	return _data[castle]

static func _constant(type: int, unit: int) -> int:
	for row: Dictionary in SOURCE.related("SiegeConstantData","SiegeConstantTypeID",type):
		if int(row.get("UnitID",0)) == unit: return int(row.get("Value",0))
	return 0

static func _box(id: int, land: int) -> Rect2i:
	var row: Dictionary = SOURCE.row("Territories",id)
	if row.is_empty() or int(row.get("LandID",-1)) != land: return Rect2i()
	return Rect2i(int(row.StartX),int(row.StartY),int(row.EndX)-int(row.StartX)+1,int(row.EndY)-int(row.StartY)+1)

## {} when any part is missing: no siege is opened on guessed values.
static func _read(id: int) -> Dictionary:
	var castle: Dictionary = SOURCE.row("CastleClass",id)
	var own: Dictionary = CASTLES.get(id,{})
	var cost: int = int(castle.get("DeclareCost",0))
	if own.is_empty() or int(castle.get("LandID",-1)) != int(own.land) or cost > 0 and not WALLETS.has(int(castle.get("DeclareCostCurrencyID",0))): return {}
	var out: Dictionary = own.duplicate(true)
	out.merge({"id":id,"name":str(castle.get("Name","")),"cost":cost,"wallet":str(WALLETS.get(int(castle.get("DeclareCostCurrencyID",0)),"")),"keep":_constant(3,17),"take":_constant(13,17),
		"seconds":_constant(53,17),"level":_constant(163,1),"travel":_constant(481,1),"places":{},"objects":{},"flags":[],"guards":[]})
	if out.keep <= 0 or out.take <= 0 or out.seconds <= 0 or out.level <= 0: return {}
	out.gates = []
	for layer: Array in out.layers: out.gates.append_array(layer)
	# Everything with HP, in the order it is shown.
	out.solid = out.gates+out.seals+["tower"]
	for key: String in PLACES:
		var row: Dictionary = SOURCE.row("Locations",int(castle.get(PLACES[key],0)))
		if int(row.get("LandID",-1)) != int(own.land): return {}
		out.places[key] = Vector2i(int(row.X),int(row.Y))
	# The inner castle (내성 귀환 지점) and the holder's title.
	# 기란 성 and 아덴 성 name the other servers' copy of the same map there.
	out.erase("inner")
	var inner: Dictionary = SOURCE.row("Locations",int(castle.get("InnerCastleLocationID",0)))
	var belongs: bool = SOURCE.related("LandAttribute","LandID",int(own.inner)).any(func(row: Dictionary) -> bool: return int(row.get("LandAttributeTypeID",0)) == INNER_CASTLE and int(row.get("Value",0)) == id)
	if belongs and not inner.is_empty(): out.inner = {"land":int(own.inner),"cell":Vector2i(int(inner.X),int(inner.Y))}
	# 성주의 위엄 (BuffClass 52544): +3 PvP reduction and +3 PvP melee damage.
	out.lord = {}
	for link: Dictionary in SOURCE.related("BuffBonus","BuffClassID",_constant(254,1)):
		var bonus: Dictionary = SOURCE.row("Bonus",int(link.BonusID))
		if LORD_BONUS.has(int(bonus.get("BonusTypeID",0))): out.lord[LORD_BONUS[int(bonus.BonusTypeID)]] = int(bonus.Value)
	out.title = text("DescData_Korean",int(castle.get("OwnerTitleDescID",0)),"성주")
	for row: Dictionary in SOURCE.related("SiegeObjectData","SiegeCastleID",id):
		var named: Variant = own.kinds.get(int(row.get("ObjectDataType",0)),"")
		# Several of one type: the first name that is not taken yet.
		var kind: String = str(named) if not named is Array else str((named.filter(func(name: String) -> bool: return not out.objects.has(name))+[""])[0])
		if kind.is_empty():
			if named is Array: return {}
			continue
		var spot: Rect2i = _box(int(row.get("SpawnTerritoryID",0)),own.land)
		var npc: Dictionary = SOURCE.row("NpcClass",int(row.get("NpcClassID",0)))
		if not spot.has_area() or npc.is_empty(): return {}
		if kind == "flag":
			out.flags.append({"npc":int(npc.ID),"cell":spot.position})
			continue
		var edge: Rect2i = _box(int(row.get("EdgeTerritoryID",0)),own.land)
		if not edge.has_area(): return {}
		out.objects[kind] = {"npc":int(npc.ID),"cell":spot.position,"box":edge,"hp":int(npc.HP)}
	for view: Dictionary in SOURCE.related("NpcSpawnPackNpcClassView","NpcClassID",int(own.guard_npc)) if int(own.guard_npc) > 0 else []:
		for link: Dictionary in SOURCE.related("NpcSpawnPackTerritory","NpcSpawnPackID",int(view.NpcSpawnPackID)):
			var post: Rect2i = _box(int(link.TerritoriesID),own.land)
			if post.has_area() and int(view.get("IsSpawn",0)) == 1: out.guards.append({"cell":post.position,"level":int(view.NpcLevel)})
	out.seal_effects = {}
	for seal: String in own.seal_buffs:
		var given: Dictionary = {}
		for link: Dictionary in SOURCE.related("BuffBonus","BuffClassID",int(own.seal_buffs[seal])):
			var bonus: Dictionary = SOURCE.row("Bonus",int(link.BonusID))
			var field: Variant = RECEIVERS.get(str(SOURCE.row("BonusType",int(bonus.get("BonusTypeID",0))).get("Name","")))
			if field != null: given[field[0]] = int(bonus.Value)/int(field[1])
		out.seal_effects[seal] = given
	for zone: Dictionary in SOURCE.related("SiegeZoneData","CastleClassID",id):
		if int(zone.get("SiegeZoneDataTypeID",0)) == 3: out.zone = _box(int(zone.TerritoryID),own.land)
	if out.objects.size() != out.solid.size() or not out.objects.has_all(out.solid) or not out.has("zone"): return {}
	return out

## SpellBonus CannotUseSiegeZone, and the client's own words for it.
const NO_SIEGE_ZONE: int = 933
const NO_SIEGE_SPELL: Array = ["UIErrorTextData_Korean",1591,"공성지역에선 사용할 수 없는 스펠입니다."]
static var _refused: Dictionary = {}
static var _refused_generation: int = -1

## Whether the original forbids this SpellClass on a siege ground (a row of
## value 0, 골든 플레이트 73102, forbids nothing).
static func refuses_spell(spell: int) -> bool:
	if spell <= 0 or SOURCE.not_installed(): return false
	if _refused_generation != SOURCE.cache_generation():
		_refused_generation = SOURCE.cache_generation()
		_refused = {}
	if not _refused.has(spell):
		_refused[spell] = SOURCE.related("SpellBonus","SpellClassID",spell).any(func(link: Dictionary) -> bool:
			var bonus: Dictionary = SOURCE.row("Bonus",int(link.get("BonusID",0)))
			return int(bonus.get("BonusTypeID",0)) == NO_SIEGE_ZONE and int(bonus.get("Value",0)) != 0)
	return _refused[spell]

## How many walls lie between the open ground and `cell`.
static func ward(rules: Dictionary, cell: Vector2) -> int:
	var behind: int = 0
	for areas: Array in rules.wards:
		for area: Rect2i in areas:
			if area.has_point(Vector2i(cell.floor())):
				behind += 1
				break
	return behind

## UITextData_Korean / UIErrorTextData_Korean row, or the same words.
static func text(table: String, id: int, fallback: String, values: Array = []) -> String:
	var line: String = str(SOURCE.row(table,id).get("Description","")).strip_edges() if not SOURCE.not_installed() else ""
	if line.is_empty(): line = fallback
	for index: int in values.size(): line = line.replace("{%d}" % index,str(values[index]))
	return line

static func period(castle: int = KENT) -> int: return int(CASTLES[castle].every_weeks) * WEEK

## The siege Sunday this moment belongs to: from a siege Sunday's 19:00 until
## the next one's 19:00 it is that Sunday's start (unix time, 20:00 KST).
static func start_of(unix_time: int, castle: int = KENT) -> int:
	# 1970-01-04 was a Sunday.
	var first: int = 3 * DAY + int(CASTLES[castle].week) * WEEK + int(CASTLES[castle].start) - KST
	return floori(float(unix_time - first + PREPARE_SECONDS) / period(castle)) * period(castle) + first

static func phase(unix_time: int, seconds: int = 3000, castle: int = KENT) -> String:
	var start: int = start_of(unix_time,castle)
	if unix_time < start: return "prepare"
	return "war" if unix_time < start + seconds else "none"

static func next_start(unix_time: int, seconds: int = 3000, castle: int = KENT) -> int:
	var start: int = start_of(unix_time,castle)
	return start if unix_time < start + seconds else start + period(castle)

## "매주 일요일 20:00", and the hour of declarations "일요일 19:00부터 20:00까지".
static func when(castle: int) -> String:
	var weeks: int = int(CASTLES[castle].every_weeks)
	return "%s 일요일 %s" % ["매주" if weeks == 1 else "%d주마다" % weeks,hour(int(CASTLES[castle].start))]

static func declare_hours(castle: int) -> String:
	return "일요일 %s부터 %s까지" % [hour(int(CASTLES[castle].start)-PREPARE_SECONDS),hour(int(CASTLES[castle].start))]

static func hour(second: int) -> String: return "%02d:%02d" % [second / 3600,second % 3600 / 60]

static func clock(seconds: int) -> String:
	seconds = maxi(0,seconds)
	if seconds >= DAY: return "%d일 %d시간" % [seconds / DAY,seconds % DAY / 3600]
	if seconds >= 3600: return "%d시간 %d분" % [seconds / 3600,seconds % 3600 / 60]
	return "%d분 %02d초" % [seconds / 60,seconds % 60]
