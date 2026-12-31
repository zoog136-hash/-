extends RefCounted
## Original 523 town NPCs on a current523 source field and their original talk.
## Placement: EarthObjectSpawn -> its one-cell Territories row on the field's
## Land; identity: EarthObjectClass + DescData_Korean name ("title^name");
## functions: EarthObjectDialogActions -> DialogActionType.
## Talk text: DialogData_Korean rows named by data/npc/source523_npc_dialog_links.json
## (row identities only; the client tables have no NPC->dialog column, see
## tools/npc/build_source523_npc_dialog_links.py). Text is read from the
## installed original archive; nothing is invented when a link is missing.
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
const LINKS_PATH: String = "res://data/npc/source523_npc_dialog_links.json"
const INPUTS = preload("res://scripts/npc/source523_town_npc_inputs.gd")
const MAP_AREAS = preload("res://scripts/maps/current523_map_areas.gd")
const MAINLAND: int = 4
const MAINLAND_WORLD: int = 5
const MAINLAND_AREA_CELLS: float = 40.0
const MAP_TELEPORT = preload("res://scripts/maps/current523_map_teleport.gd")
const FISHING = preload("res://scripts/content523/angling_removed523.gd")
const LAND_TRAVEL = preload("res://scripts/content523/escaros523.gd")
const TRAVEL_PAYMENT = preload("res://scripts/maps/current523_map_travel_payment.gd")
const ID_PREFIX: String = INPUTS.ID_PREFIX
const PLACEMENT: String = INPUTS.PLACEMENT
const ACTIONS: Dictionary = INPUTS.ACTIONS
const EXCLUDED_NAME_TAGS: Array[String] = INPUTS.EXCLUDED_NAME_TAGS
const APPROX_NAME_TAGS: Array[String] = INPUTS.APPROX_NAME_TAGS
const APPROX_CATEGORIES: Array[String] = INPUTS.APPROX_CATEGORIES
## A tapped NPC opens one function directly, without the talk window (user
## request 2026-11-19 "NPC는 누르면 대화 안나오고 바로 상점 메뉴로"); with
## several, the shop first.
const PRIMARY_ORDER: Array[String] = ["shop", "warehouse", "teleport", "craft", "buyback", "restore", "quest"]
const INTERACT_DISTANCE: float = 190.0
## Original placeable portal visuals used by RequestTeleport. The same
## action on a character sprite must keep that NPC's service window.
const GIRTAS = preload("res://scripts/dungeons/girtas_raid523.gd")
const PORTAL_SPRITES: Array[int] = [16044,16046,16048,16050,16051,16052,16053,16054,16980,19099,19710,25849,28852]
static var _links: Dictionary = {}
static var _links_loaded: bool = false

static func is_town_npc_id(id: String) -> bool:
	return id.begins_with(ID_PREFIX)

static func _first(table: String, id: int) -> Dictionary:
	return INPUTS._first(table, id)

static func _tagged(text: String, tags: Array[String] = EXCLUDED_NAME_TAGS) -> bool:
	return INPUTS._tagged(text, tags)

static func local_server_set(set_id: int) -> bool:
	return INPUTS.local_server_set(set_id)

static func display_name(full: String) -> Dictionary:
	return INPUTS.display_name(full)

static func actions_for_class(class_id: int) -> Array[String]:
	return INPUTS.actions_for_class(class_id)

## 화염의 성소 (Land 51191) and its 핵 (51201) have monsters and portals of their
## own (EarthObjectClass 10381 "정시생성", 10391 "듀펠게넌"; 100,000 adena, level
## 80), which the server creates in 숨겨진 결계의 숲 by the clock and when 듀펠게넌
## falls. The tables do not say when, so they always stand at the authored
## places 화염의 성소 포탈 1-3 (user decision 2026-12-24, TWILIGHT approximation).
## [EarthObjectSpawn ID unused in the original, EarthObjectClass, Territories].
const STANDING_PORTALS: Array = [[30402,10381,289311],[30403,10391,289321],[30404,10381,289331]]

## Their records on this Land, in the shape of INPUTS.region(); none when the
## original spawns that class itself.
static func standing_portals(land_id: int) -> Array:
	var out: Array = []
	if land_id != MAINLAND: return out
	var categories: Dictionary = {}
	for row: Dictionary in DEF.rows("EarthObjectCategory"): categories[int(row.ID)] = str(row.Name)
	for entry: Array in STANDING_PORTALS:
		var territory: Dictionary = _first("Territories", int(entry[2]))
		if int(territory.get("LandID", -1)) != land_id or not DEF.related("EarthObjectSpawn", "EarthObjectClassID", int(entry[1])).is_empty(): continue
		out.append(INPUTS._project({"ID": int(entry[0]), "Name": "", "EarthObjectClassID": int(entry[1]), "DirectionID": 6, "TerritoriesID": int(entry[2]), "ServerLimitSetID": 0},
			territory, land_id, categories, INPUTS._action_names()))
	return out

## Rebuilds field.data.npc_spawn from the original town NPC rows of its Land.
static func apply(field: Object, memo: Variant = null) -> Dictionary:
	var summary: Dictionary = {"ok": false, "placed": 0, "skipped": {}, "placement_policy": PLACEMENT}
	if field == null or not field.get("data") is Dictionary: summary.reason = "no_field"; return summary
	field.data.npc_spawn = []
	var identity: Dictionary = SPAWNS.land_identity(field)
	if identity.is_empty():
		summary.reason = "definition_unavailable"
		field.set_meta("current523_town_npc_summary", summary)
		return summary
	var land_id: int = int(identity.land_id)
	var candidates: Variant = INPUTS.region(land_id)
	if candidates == null:
		if DEF.row_count("EarthObjectSpawn") <= 0:
			summary.reason = "definition_unavailable"
			field.set_meta("current523_town_npc_summary", summary)
			return summary
		# The prepared region always wins, including a valid empty region.
		# Only the expensive direct projection is reusable. Bounds, occupied
		# cells, world positions and the copied records belong to this field.
		var scope: Array=[]
		if memo is Dictionary and land_id==SPAWNS.ADEN_LAND_ID and field.get_meta("current523_generic_field",false):
			var key:=INPUTS._selection()
			var terrain:=str(field.get("catalog_sha256"))
			if not key.is_empty() and not terrain.is_empty():
				scope=[identity,key,terrain,DEF.cache_generation(),INPUTS.LOCAL_SERVER_REGION,INPUTS.LOCAL_SERVER_WORLD]
		if not scope.is_empty() and memo.get("scope")==scope:
			memo.reuses=int(memo.get("reuses",0))+1
			candidates=memo.rows
		else:
			candidates = INPUTS.project_regions(land_id).get(land_id, [])
			if not scope.is_empty() and not candidates.is_empty() and INPUTS.REQUIRED_TABLES.all(func(table: String) -> bool:return DEF.row_count(table)>0):
				memo.scope=scope
				memo.rows=candidates
	var standing: Array = standing_portals(land_id)
	if not standing.is_empty(): candidates = candidates + standing
	var bounds: Rect2i = field.get("source_bounds") if field.get("source_bounds") is Rect2i else Rect2i()
	var cells: Dictionary = {}
	var placed: Array = []
	for candidate: Dictionary in candidates:
		var reason: String = str(candidate.get("skip", ""))
		if reason.is_empty() and int(candidate.get("source523_earth_object_class_id", 0)) in FISHING.NPC_CLASS_IDS: reason = "fishing"
		if not reason.is_empty():
			summary.skipped[reason] = int(summary.skipped.get(reason, 0)) + 1
			continue
		var cell := Vector2i(candidate.source_position[0], candidate.source_position[1])
		if bounds.has_area() and not bounds.has_point(cell): reason = "outside_field"
		elif cells.has(cell): reason = "same_cell"
		if not reason.is_empty():
			summary.skipped[reason] = int(summary.skipped.get(reason, 0)) + 1
			continue
		var point: Vector2 = field.coordinates.to_world(Vector2(cell))
		if not point.is_finite(): summary.skipped["invalid_point"] = int(summary.skipped.get("invalid_point", 0)) + 1; continue
		cells[cell] = true
		var record: Dictionary = candidate.duplicate(true)
		record.position = [point.x, point.y]
		placed.append(record)
		if not record.twilight_approximation.is_empty(): summary.approximated = int(summary.get("approximated", 0)) + 1
	field.data.npc_spawn = placed
	summary.placed = placed.size()
	summary.ok = true
	field.set_meta("current523_town_npc_summary", summary)
	return summary

static func _load_links() -> Dictionary:
	if _links_loaded: return _links
	_links_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LINKS_PATH)) if FileAccess.file_exists(LINKS_PATH) else null
	if not parsed is Dictionary or parsed.get("schema") != "twilight.source523.npc-dialog-links.v1" or parsed.get("source_zip_sha256") != DEF.SOURCE_SHA: return _links
	for link: Variant in parsed.get("links", []):
		if link is Dictionary and link.get("pages") is Array: _links[int(link.get("earth_object_class_id", -1))] = link
	return _links

## Original talk pages of one EarthObjectClass: [{id, name, text}] (empty when unlinked).
static func pages_for_class(class_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var link: Dictionary = _load_links().get(class_id, {})
	for page: Variant in link.get("pages", []):
		if not page is Dictionary: continue
		var row: Dictionary = INPUTS._first("DialogData_Korean", int(page.get("id", -1)))
		# The archive row must still carry the linked name: otherwise nothing is shown.
		if row.is_empty() or str(row.get("Name", "")) != str(page.get("name", "")):
			result.clear()
			return result
		result.append({"id": int(row.ID), "name": str(row.Name), "text": clean_text(str(row.get("Description", "")))})
	return result

## Original text markup (CRLF, <br></br>, <font ...>) as plain wrapped text.
static func clean_text(text: String) -> String:
	var value: String = text.replace("\r\n", "\n").replace("\r", "\n").replace("<br></br>", "\n").replace("<br/>", "\n").replace("<br>", "\n")
	var tags := RegEx.create_from_string("<[^>]*>")
	value = tags.sub(value, "", true)
	return value.strip_edges()

static func record(world: Node, npc_id: String) -> Dictionary:
	if not is_instance_valid(world) or world.get("field_map") == null: return {}
	for npc: Dictionary in world.field_map.data.get("npc_spawn", []):
		if str(npc.get("id", "")) == npc_id and npc.has("source523_earth_object_class_id"): return npc
	return {}

static func nearby(world: Node, npc: Dictionary) -> bool:
	if npc.is_empty() or not is_instance_valid(world.get("player")): return false
	var p: Array = npc.get("position", [])
	return p.size() == 2 and world.player.global_position.distance_to(Vector2(float(p[0]), float(p[1]))) <= INTERACT_DISTANCE

static func is_placed_portal(npc: Dictionary) -> bool:
	return int(npc.get("source523_sprite_id",0)) in PORTAL_SPRITES and "teleport" in npc.get("source523_actions",[])

## DialogActionType 19 RequestTeleport and 5 TeleportList are different original
## functions: the first moves to the object's own LandTeleport (EarthObjectUnit
## 32), the second opens the list of areas. Both used to open the list on a
## character sprite, so 해적섬, 그림자 신전, the castle dungeons and every other
## place reached only through such an NPC could not be entered.
const REQUEST_TELEPORT_ACTION: int = 19
const TELEPORT_LIST_ACTION: int = 5
## Destinations that the original opens only for a siege, an event, a raid or a
## PvP season (or never): their NPC keeps the area list, as before.
const CLOSED_DESTINATION_TAGS: Array[String] = ["이벤트", "공성", "점령전", "레이드", "VS", "격돌의 탑", "테스트", "미사용"]
static var _own_travel: Dictionary = {}
static var _own_travel_generation: int = -1
static func has_own_destination(npc: Dictionary) -> bool:
	if not "teleport" in npc.get("source523_actions",[]): return false
	if is_placed_portal(npc): return true
	if _own_travel_generation != DEF.cache_generation():
		_own_travel.clear()
		_own_travel_generation = DEF.cache_generation()
	var class_id: int = int(npc.get("source523_earth_object_class_id",-1))
	if not _own_travel.has(class_id):
		var types: Array = DEF.related("EarthObjectDialogActions","EarthObjectClassID",class_id).map(func(row: Dictionary) -> int: return int(row.EarthActionTypeID))
		_own_travel[class_id] = REQUEST_TELEPORT_ACTION in types and not TELEPORT_LIST_ACTION in types and _open_destination(class_id)
	return _own_travel[class_id]

static func _open_destination(class_id: int) -> bool:
	var targets: Array = DEF.related("EarthObjectUnit","EarthObjectClassID",class_id).filter(func(row: Dictionary) -> bool: return row.UnitID == 32)
	if targets.size() != 1: return false
	var route: Dictionary = LAND_TRAVEL.teleport(DEF,int(targets[0].Value))
	if int(route.get("targets",0)) != 1 or int(route.get("land_id",-1)) < 0: return false
	# The one raid that is open: its camps' own teleporters.
	if int(route.land_id) == GIRTAS.CASTLE: return true
	var land: String = str(_first("Land",int(route.land_id)).get("Name",""))
	return not land.is_empty() and not CLOSED_DESTINATION_TAGS.any(func(tag: String) -> bool: return land.contains(tag))

## The 특수 던전 an NPC's own teleport enters, {} for every other NPC:
## {id, land_id, name, cost, min_level}. Its LandTeleport has several arrival
## boxes on one Land (the original uses one of them), so it is no own
## destination above; the SpecialDungeon row with the same LandTeleportID is
## the dungeon window's entry with the Land's time limit.
static var _special: Dictionary = {}
static var _special_generation: int = -1
static func special_dungeon(npc: Dictionary) -> Dictionary:
	if not "teleport" in npc.get("source523_actions",[]): return {}
	if _special_generation != DEF.cache_generation():
		_special.clear()
		_special_generation = DEF.cache_generation()
	var class_id: int = int(npc.get("source523_earth_object_class_id",-1))
	if not _special.has(class_id): _special[class_id] = _special_dungeon(class_id)
	return _special[class_id]

static func _special_dungeon(class_id: int) -> Dictionary:
	var types: Array = DEF.related("EarthObjectDialogActions","EarthObjectClassID",class_id).map(func(row: Dictionary) -> int: return int(row.EarthActionTypeID))
	if not REQUEST_TELEPORT_ACTION in types or TELEPORT_LIST_ACTION in types: return {}
	var targets: Array = DEF.related("EarthObjectUnit","EarthObjectClassID",class_id).filter(func(row: Dictionary) -> bool: return row.UnitID == 32)
	if targets.size() != 1: return {}
	var teleport_id: int = int(targets[0].Value)
	var boxes: Array = DEF.related("LandTeleportTerritories","LandTeleportID",teleport_id)
	if boxes.size() < 2: return {}
	var entries: Array = DEF.related("SpecialDungeon","LandTeleportID",teleport_id).filter(func(row: Dictionary) -> bool: return int(row.ServerLimitSetID) == 0 or local_server_set(int(row.ServerLimitSetID)))
	if entries.size() != 1: return {}
	var land_id: int = -1
	for box: Dictionary in boxes:
		var here: int = int(_first("Territories",int(box.TerritoryID)).get("LandID",-1))
		if here < 0 or (land_id >= 0 and here != land_id): return {}
		land_id = here
	var route: Dictionary = LAND_TRAVEL.teleport(DEF,teleport_id)
	return {"id":int(entries[0].ID),"land_id":land_id,"name":MAP_TELEPORT._strip_tags(str(_first("Land",land_id).get("Name",""))),"cost":int(route.cost),"min_level":int(route.min_level)}

static func special_review(special: Dictionary) -> Dictionary:
	return {"title":"텔레포트","action":"이동하기",
		"body":"%s\n텔레포트 비용: %s\n이동하시겠습니까?" % [str(special.name),"무료" if int(special.cost)<=0 else _number(int(special.cost))+" 아데나"]}

## What the player is asked before a teleport NPC takes them: where to (the
## arrival's original Korean name) and for how much.
static func travel_review(route: Dictionary, from_land: int=-1) -> Dictionary:
	var price: int = int(route.get("cost",0))
	return {"title":"텔레포트","action":"이동하기",
		"body":"%s\n텔레포트 비용: %s\n이동하시겠습니까?" % [destination_name(route,from_land),"무료" if price<=0 else _number(price)+" 아데나"]}

static func _number(value: int) -> String:
	var text: String = str(value)
	for at: int in range(text.length()-3,0,-3): text = text.insert(at,",")
	return text

static func destination_name(route: Dictionary, from_land: int=-1) -> String:
	var territory: Dictionary = route.get("territory",{})
	# The way back to the mainland is described as the place it leaves
	# (잊혀진 섬 -> "잊혀진 섬"): name the mainland area it arrives in.
	if int(route.get("land_id",-1))==MAINLAND and from_land!=MAINLAND:
		var at := Vector2(int(territory.StartX)+int(territory.EndX),int(territory.StartY)+int(territory.EndY))*0.5
		var area: Dictionary = MAP_AREAS.nearest(MAINLAND_WORLD,MAINLAND,at)
		return str(area.name) if not area.is_empty() and float(area.distance)<=MAINLAND_AREA_CELLS else "아덴 대륙"
	var described: String = str(_first("DescData_Korean",int(territory.get("DescID",0))).get("Description","")).strip_edges() if int(territory.get("DescID",0))>0 else ""
	if not described.is_empty(): return described
	# The oldest Lands are named in English ("Gludio_Dungeon_1"); their arrival
	# rows are not.
	var land: String = MAP_TELEPORT._strip_tags(str(route.get("land_name","")))
	for index: int in land.length():
		if land.unicode_at(index)>=0xAC00 and land.unicode_at(index)<=0xD7A3: return land
	return MAP_TELEPORT._strip_tags(str(territory.get("Name",land))).trim_suffix(" Tel")

## The ordinary interaction radius is still required. A portal with an
## authored Range (type 15, cells) also checks the exact same-Land cell.
static func portal_in_range(field: Object, npc: Dictionary, point: Vector2) -> bool:
	var placed: Array = npc.source_position
	var pos: Vector2 = field.coordinates.to_source(point)
	if placed.size()!=2 or not pos.is_finite(): return false
	for row: Dictionary in DEF.related("EarthObjectAttribute","EarthObjectClassID",int(npc.source523_earth_object_class_id)):
		if int(row.EarthObjectAttributeTypeID)==15:
			return LAND_TRAVEL.cell_distance([floori(pos.x),floori(pos.y)],placed)<=int(row.Value)
	return true

## The 용오름 to 기억의 섬 asks for a world boss raid the server has to clear
## first (RequiredWorldBossRaid 431, 441). TWILIGHT has no world boss raid, so
## nobody could ever pass (user decision 2026-12-24). Its level and price stay.
const WAIVED_PREREQUISITES: Array[String] = ["RequiredWorldBossRaid"]

## An EarthObject's RequestTeleport has its own tariff and destination.
## AllowMapTeleport=false keeps it out of the generic world map/Hadin list.
static func portal_quote(world: Node, npc_id: String) -> Dictionary:
	var npc: Dictionary = record(world,npc_id)
	if not has_own_destination(npc): return {"ok":false,"reason":"이 포털은 이용할 수 없습니다."}
	if not nearby(world,npc) or not portal_in_range(world.field_map,npc,world.player.global_position):
		return {"ok":false,"reason":"현재 지역의 포털에 가까이 가세요."}
	var class_id: int = int(npc.source523_earth_object_class_id)
	if class_id == GIRTAS.PORTAL:
		var shut: String = GIRTAS.portal_refusal(world)
		if not shut.is_empty(): return {"ok":false,"reason":shut}
	var portal: bool = is_placed_portal(npc)
	if DEF.row_count("EarthObjectAttribute")<=0:
		return {"ok":false,"reason":"포털의 원본 접근 조건을 확인할 수 없습니다."}
	var actions: Array[Dictionary] = DEF.related("EarthObjectDialogActions","EarthObjectClassID",class_id)
	if not actions.any(func(row: Dictionary) -> bool: return row.EarthActionTypeID == REQUEST_TELEPORT_ACTION) or actions.any(func(row: Dictionary) -> bool: return row.EarthActionTypeID == TELEPORT_LIST_ACTION):
		return {"ok":false,"reason":"포털의 원본 이동 동작을 확인할 수 없습니다."}
	var units: Array[Dictionary] = DEF.related("EarthObjectUnit","EarthObjectClassID",class_id)
	var targets: Array[Dictionary] = units.filter(func(row: Dictionary) -> bool: return row.UnitID == 32)
	if targets.size()!=1: return {"ok":false,"reason":"이 포털은 이용할 수 없습니다."}
	var route: Dictionary = LAND_TRAVEL.teleport(DEF,int(targets[0].Value))
	if int(route.get("targets",0))>1:
		return {"ok":false,"reason":"원본 도착 지점이 여러 곳이라 이 포털의 이동 조건을 확인할 수 없습니다."}
	if route.is_empty() or route.territory.is_empty() or _first("Land",int(route.land_id)).is_empty():
		return {"ok":false,"reason":"이 포털은 이용할 수 없습니다."}
	# The words of the arrival name it without the client's work labels
	# ("[이벤트][마스터던전] 지배의 탑 정상").
	route = route.duplicate()
	route.land_name = MAP_TELEPORT._strip_tags(str(route.land_name))
	if not route.other_prerequisites.all(func(condition: Dictionary) -> bool: return condition.type in WAIVED_PREREQUISITES): return {"ok":false,"reason":"포털의 원본 입장 조건을 확인할 수 없습니다." if portal else MAP_TELEPORT.arrival_refusal("native_")}
	if world.level<int(route.min_level): return {"ok":false,"reason":"이 포털은 %d레벨부터 이용할 수 있습니다." % int(route.min_level) if portal else MAP_TELEPORT.arrival_refusal("actor_level_requirement_not_met:MinLevel")}
	if int(route.max_level)>0 and world.level>int(route.max_level): return {"ok":false,"reason":"이 포털은 %d레벨까지 이용할 수 있습니다." % int(route.max_level) if portal else MAP_TELEPORT.arrival_refusal("native_")}
	var price: int = int(route.cost)
	if int(route.currency)!=TRAVEL_PAYMENT.CURRENCY_ID and (int(route.currency)!=0 or price!=0):
		return {"ok":false,"reason":"포털의 원본 이동 화폐를 지원하지 않습니다."}
	var missing: String = world.dungeon523_land_ready(int(route.land_id))
	if not missing.is_empty(): return {"ok":false,"reason":missing}
	var paid: Dictionary = TRAVEL_PAYMENT.quote(world,price)
	if not paid.get("ok",false):
		if int(paid.get("save_error",OK))==ERR_UNAVAILABLE: return {"ok":false,"reason":adena_shortage_text()}
		return paid
	var changes: Dictionary = paid.changes if price>0 else {"gold":world.gold}
	return {"ok":true,"route":route,"changes":changes}

## Original teleport refusal for missing adena: ErrorMessage 13991 (ProtocolID
## 1005, the protocol whose other codes are 텔레포트 실패/텔레포트 지역이 없습니다/
## 텔레포트 할 수 없습니다, ErrorCode 2) -> UIErrorTextData_Korean 4511
## "아데나가 부족합니다". The fallback is the same sentence for a missing row.
const ADENA_SHORTAGE_TEXT_ID: int = 4511
static func adena_shortage_text() -> String:
	var text: String = str(_first("UIErrorTextData_Korean", ADENA_SHORTAGE_TEXT_ID).get("Description", "")).strip_edges()
	return text if not text.is_empty() else "아데나가 부족합니다"

## One talk page: {ok, npc_id, npc_name, node_id, text, choices}. Page i links
## to page i+1; the last page carries the NPC's original function (if any).
static func resolve(world: Node, npc_id: String, node_id: String) -> Dictionary:
	var npc: Dictionary = record(world, npc_id)
	if npc.is_empty(): return {"ok": false, "reason": "원본 NPC가 아닙니다"}
	if not nearby(world, npc): return {"ok": false, "reason": "NPC와의 거리가 멉니다"}
	var pages: Array[Dictionary] = pages_for_class(int(npc.source523_earth_object_class_id))
	var index: int = 0
	if not node_id.is_empty():
		index = int(node_id.trim_prefix("p")) - 1 if node_id.begins_with("p") and node_id.trim_prefix("p").is_valid_int() else -1
		if index < 0 or index >= maxi(1, pages.size()): return {"ok": false, "reason": "등록되지 않은 대화 단계입니다"}
	var choices: Array = []
	var actions: Array = npc.get("source523_actions", [])
	if index + 1 < pages.size(): choices.append({"label": "", "next": "p%d" % (index + 2), "action": ""})
	elif not actions.is_empty(): choices.append({"label": "", "next": "", "action": str(actions[0])})
	var text: String = str(pages[index].text) if index < pages.size() else ""
	var player_name: Variant = world.get("character_name")
	if player_name is String and not str(player_name).is_empty(): text = text.replace("%user%", str(player_name))
	return {"ok": true, "npc_id": npc_id, "npc_name": str(npc.get("name", "")), "node_id": "p%d" % (index + 1),
		"text": text, "choices": choices, "source_dialog_rows": pages.map(func(page: Dictionary) -> int: return int(page.id)),
		"source_earth_object_class_id": int(npc.source523_earth_object_class_id), "text_basis": "DialogData_Korean" if not pages.is_empty() else "none"}

## The function a tap opens ("" when the NPC only talks), from the NPC's own
## original DialogActionType rows; the player must stand next to it. Reads no
## DialogData (talk text).
static func primary_action(world: Node, npc_id: String) -> String:
	var npc: Dictionary = record(world, npc_id)
	if npc.is_empty() or not nearby(world, npc): return ""
	var actions: Array = npc.get("source523_actions", [])
	for action: String in PRIMARY_ORDER:
		if actions.has(action): return action
	return ""

## 아지트 대여 / 아지트 텔레포터 have no owner here (no 아지트 can be rented):
## the original refusal lines say why. "" for every other NPC.
static func hideout_refusal(world: Node, npc: Dictionary) -> String:
	var lines: Dictionary = {661:"아지트가 없습니다.",3361:"아지트 대여는 혈맹 레벨 4이상의 혈맹만 가능합니다.",3381:"가입된 혈맹이 없습니다.",16572:"지금은 이용할 수 없습니다."}
	var id: int = 0
	match str(npc.get("source523_category","")):
		"AgitTeleporter": id = 661
		"AgitMerchant":
			var clan: Object = world.get("clan523")
			id = 3381 if clan == null or not clan.has_clan() else (3361 if int(clan.level()) < 4 else 16572)
	if id == 0: return ""
	var text: String = str(DEF.row("UIErrorTextData_Korean",id).get("Description","")).strip_edges()
	return text if not text.is_empty() else lines[id]

static func allowed_action(world: Node, npc_id: String, node_id: String, action: String) -> bool:
	var resolved: Dictionary = resolve(world, npc_id, node_id)
	for choice: Dictionary in resolved.get("choices", []):
		if str(choice.get("action", "")) == action: return true
	return false
