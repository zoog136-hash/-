extends RefCounted
## Original town spawn inputs keyed by Land. The live field still applies its
## bounds, coordinates and source-order placement before showing an NPC.
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const RECORDS = preload("res://scripts/resources/current523_keyed_records.gd")
const NAME := "source523_town_npc_regions"
const SCHEMA := "twilight.source523.town-npc-regions.v1"
const SECTION := "lands"
const REQUIRED_TABLES: Array[String] = ["EarthObjectSpawn", "Territories", "EarthObjectClass",
	"EarthObjectCategory", "DescData_Korean", "DialogActionType", "EarthObjectDialogActions", "ServerLimit"]
static var _selection_key: String = ""
static var _prepared: RECORDS.Store

const ID_PREFIX: String = "m523npc:"
const PLACEMENT: String = "EARTH_OBJECT_SPAWN_TERRITORY_CELL_V1"
## Test and unused rows stay out.
const EXCLUDED_NAME_TAGS: Array[String] = ["[테스트]", "[미사용]"]
## Territories rows the original names "[특수던전전용] ..." (special dungeon
## only): the special dungeon's own copies of a town's NPCs, on the same Land
## cells next to the town's own spawn. Placed on the field they stood a few
## cells beside the real 잡화상인/아덴상단 of 오렌 and 기란 (user 523.1883
## screenshot: "[잡화상인] 세린" twice in 오렌, a selection ring on empty
## ground). 4 rows in the 523 tables (EarthObjectSpawn 23982, 23992, 24752,
## 24762).
const SPECIAL_DUNGEON_TERRITORY_TAG: String = "[특수던전전용]"
## Event, rotating, fishing, clan and hideout NPCs: the user asked for them to
## be placed too (2026-11-16 "근사치로 다 넣어"); recorded as TWILIGHT 근사.
const APPROX_NAME_TAGS: Array[String] = ["[이벤트]", "[랜덤]", "[낚시]", "혈맹", "아지트", "할로윈"]
const APPROX_CATEGORIES: Array[String] = ["AgitMerchant", "AgitTeleporter"]
## Server-set NPCs are placed when their set names the KR world 1 server
## (ServerLimit rows) — the local game stands in for that server (TWILIGHT 근사).
const LOCAL_SERVER_REGION: String = "KR"
const LOCAL_SERVER_WORLD: int = 1
## DialogActionType -> existing TWILIGHT service. Quest rows open the quest
## window (accept/complete stay there) and RestoreItemsAndExps the death
## recovery window. Other action types (buff, agit, landmark) have no local
## owner and stay unconnected.
const ACTIONS: Dictionary = {"SellList": "shop", "BuyList": "buyback", "CraftList": "craft",
	"TeleportList": "teleport", "RequestTeleport": "teleport",
	"ShowCanStorageItems": "warehouse", "ShowCanPickupItems": "warehouse", "StorageItems": "warehouse",
	"PickupItems": "warehouse", "UseAccountStorage": "warehouse",
	"QuestAccept": "quest", "QuestRewardGet": "quest", "QuestLvAchievement": "quest",
	"RestoreItemsAndExps": "restore"}

## 원본 스폰 행 누락 보충(사용자 결정, 2026-12-21): the 523 pack 63fb1355 has
## no EarthObjectSpawn row for EarthObjectClass 5091 "[오만과 신념의 탑 입구]
## 신념의 탑 1층 포털" (SpriteID 19099; EarthObjectUnit 6231 UnitID 32 ->
## LandTeleport 14051, 300,000 아데나 -> LandTeleportTerritories 4901 ->
## Territories 199524 "[신념의 탑] 입구"; EarthObjectDialogActions 5191
## RequestTeleport; EarthObjectAttribute 5471 Range 5), although its own
## Territories 200341 "[오만과 신념의 탑 입구] 신념의 탑 입구포탈" (Land 46952,
## 32805,32729) is there. One row is supplied at that territory in the format
## of its 오만 counterpart EarthObjectSpawn 27323 (class 4103 @ Territories
## 161173: Name "", DirectionID 6, UIMapAreaID 0, taxes off, not manual,
## ServerLimitSetID 0, LinkUIMapAreaID 0). The ID 30401 has no original basis
## (the unused slot between the village rows 30391 and 30411). Skipped when
## the pack already spawns that class at that territory, or uses the ID.
const SUPPLEMENT_SPAWNS: Array[Dictionary] = [
	{"ID": 30401, "Name": "", "EarthObjectClassID": 5091, "DirectionID": 6, "UIMapAreaID": 0, "TerritoriesID": 200341,
		"WarTaxOn": false, "SiegeTaxOn": false, "SpawnManually": false, "ServerLimitSetID": 0, "LinkUIMapAreaID": 0},
]

## The supplement rows the installed tables still lack.
static func supplement_spawns() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for extra: Dictionary in SUPPLEMENT_SPAWNS:
		if not DEF.related("EarthObjectSpawn", "ID", int(extra.ID)).is_empty(): continue
		if DEF.related("EarthObjectSpawn", "EarthObjectClassID", int(extra.EarthObjectClassID)).any(
				func(row: Dictionary) -> bool: return int(row.get("TerritoriesID", -1)) == int(extra.TerritoriesID)): continue
		result.append(extra)
	return result

static func _first(table: String, id: int) -> Dictionary:
	# related() does not record a missing-ID problem in the shared reader.
	var found: Array[Dictionary] = DEF.related(table, "ID", id)
	return found[0] if found.size() == 1 else {}

static func _tagged(text: String, tags: Array[String] = EXCLUDED_NAME_TAGS) -> bool:
	for tag: String in tags:
		if text.contains(tag): return true
	return false

static func local_server_set(set_id: int) -> bool:
	for row: Dictionary in DEF.related("ServerLimit", "ServerLimitSetID", set_id):
		if str(row.get("ServiceRegionCode", "")) == LOCAL_SERVER_REGION and int(row.get("WorldNo", -1)) == LOCAL_SERVER_WORLD: return true
	return false

## "title^name" -> {name, title, display}; DialogData NPC name rows use "[title] name".
static func display_name(full: String) -> Dictionary:
	var parts: PackedStringArray = full.split("^")
	var name: String = parts[parts.size() - 1].strip_edges()
	var title: String = parts[0].strip_edges() if parts.size() > 1 else ""
	return {"name": name, "title": title, "display": ("[%s] %s" % [title, name]) if not title.is_empty() else name}

static func actions_for_class(class_id: int) -> Array[String]:
	return _actions_for_class(class_id, _action_names())

static func _action_names() -> Dictionary:
	var names: Dictionary = {}
	for row: Dictionary in DEF.rows("DialogActionType"): names[int(row.ID)] = str(row.Name)
	return names

static func _actions_for_class(class_id: int, names: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for link: Dictionary in DEF.related("EarthObjectDialogActions", "EarthObjectClassID", class_id):
		var action: String = str(ACTIONS.get(names.get(int(link.EarthActionTypeID), ""), ""))
		if not action.is_empty() and not result.has(action): result.append(action)
	return result

## A private build resolves every original Land once. A runtime miss only
## resolves names/actions for the current Land.
static func project_regions(only_land: int = -1) -> Dictionary:
	var categories: Dictionary = {}
	for row: Dictionary in DEF.rows("EarthObjectCategory"): categories[int(row.ID)] = str(row.Name)
	var action_names: Dictionary = _action_names()
	var groups: Dictionary = {}
	var count: int = DEF.row_count("EarthObjectSpawn")
	var extra: Array[Dictionary] = supplement_spawns() if count > 0 else []
	for index: int in count + extra.size():
		var spawn: Dictionary = DEF.row_at("EarthObjectSpawn", index) if index < count else extra[index - count]
		var territory: Dictionary = _first("Territories", int(spawn.get("TerritoriesID", -1)))
		if territory.is_empty(): continue
		var land_id: int = int(territory.get("LandID", -1))
		if land_id < 0 or (only_land >= 0 and land_id != only_land): continue
		if not groups.has(land_id): groups[land_id] = []
		(groups[land_id] as Array).append(_project(spawn, territory, land_id, categories, action_names))
	return groups

static func _project(spawn: Dictionary, territory: Dictionary, land_id: int, categories: Dictionary, action_names: Dictionary) -> Dictionary:
	var reason: String = ""
	var object_class: Dictionary = _first("EarthObjectClass", int(spawn.get("EarthObjectClassID", -1)))
	var description: Dictionary = _first("DescData_Korean", int(object_class.get("DescID", -1))) if not object_class.is_empty() else {}
	var full_name: String = str(description.get("Description", ""))
	var approximations: Array[String] = []
	if object_class.is_empty() or full_name.is_empty(): reason = "class_or_name_missing"
	elif str(territory.get("Name", "")).begins_with(SPECIAL_DUNGEON_TERRITORY_TAG): reason = "special_dungeon_only"
	elif _tagged(str(spawn.get("Name", ""))) or _tagged(str(object_class.get("Name", ""))) or _tagged(full_name): reason = "excluded_content"
	elif int(spawn.get("ServerLimitSetID", 0)) != 0:
		if local_server_set(int(spawn.ServerLimitSetID)): approximations.append("server_set_kr_world1")
		else: reason = "server_limited"
	if reason.is_empty() and not object_class.is_empty():
		if spawn.get("SpawnManually") == true: approximations.append("spawn_manually_always_placed")
		if _tagged(str(spawn.get("Name", "")), APPROX_NAME_TAGS) or _tagged(str(object_class.get("Name", "")), APPROX_NAME_TAGS) or _tagged(full_name, APPROX_NAME_TAGS) \
				or APPROX_CATEGORIES.has(str(categories.get(int(object_class.get("EarthObjectCategoryID", -1)), ""))):
			approximations.append("event_clan_hideout_or_fishing_included")
	var cell := Vector2i((int(territory.StartX) + int(territory.EndX)) / 2, (int(territory.StartY) + int(territory.EndY)) / 2)
	if not reason.is_empty(): return {"skip": reason}
	var named: Dictionary = display_name(full_name)
	var actions: Array[String] = _actions_for_class(int(object_class.ID), action_names)
	return {"id": ID_PREFIX + str(int(spawn.ID)), "name": named.display, "role": actions[0] if not actions.is_empty() else "dialogue",
		"source523_earth_object_spawn_id": int(spawn.ID), "source523_earth_object_class_id": int(object_class.ID),
		"source523_category": str(categories.get(int(object_class.get("EarthObjectCategoryID", -1)), "")),
		"source523_sprite_id": int(object_class.get("SpriteID", 0)), "source523_direction_id": int(spawn.get("DirectionID", -1)), "source523_actions": actions,
		"source_land_id": land_id, "source_position": [cell.x, cell.y],
		"placement_policy": PLACEMENT, "twilight_approximation": approximations}

static func _selection() -> String:
	var source: String = DEF.verified_key()
	return "" if source.is_empty() else BAKE.producer_key(NAME, NAME, SCHEMA, source)

## Compilation is invoked by the private startup preparation tool. Never
## publish a region list built from a missing or incomplete source table.
static func prepare() -> Dictionary:
	var key: String = _selection()
	if key.is_empty(): return {"ok": false, "reason": "no_verified_definitions"}
	for table: String in REQUIRED_TABLES:
		var count: int = DEF.row_count(table)
		if count <= 0 or count != int(DEF.table_metadata(table).get("row_count", -1)):
			return {"ok": false, "reason": "town_npc_source_incomplete:" + table}
	var groups: Dictionary = project_regions()
	if groups.is_empty(): return {"ok": false, "reason": "no_town_npc_regions"}
	var head: Dictionary = {"schema": SCHEMA, "regions": groups.size()}
	_prepared = RECORDS.write(NAME, key, head, {SECTION: groups}, 1)
	_selection_key = key
	return {"ok": _prepared != null, "regions": groups.size(), "reason": "" if _prepared != null else "town_npc_region_write_failed"}

## null means fall back to the direct original projection. An admitted index
## with no record for this Land is authoritative: there are no town spawns.
## A device whose stored regions do not match (a seed built for another
## original or code) used to project the Land again on every map entry and
## never kept the result; the first miss of a process now stores every
## region once (prepare()), so later entries and launches read it.
static var _prepare_tried: String = ""
static func region(land_id: int) -> Variant:
	var key: String = _selection()
	if key != _selection_key:
		_selection_key = key
		_prepared = RECORDS.open(NAME, key, 1)
	if _prepared == null and not key.is_empty() and _prepare_tried != key:
		_prepare_tried = key
		prepare()
	if _prepared == null or not _prepared.head is Dictionary or _prepared.head.get("schema") != SCHEMA:
		return null
	if _prepared.head.get("regions") != _prepared.section_keys(SECTION).size(): return null
	var land: String = str(land_id)
	if not _prepared.has(SECTION, land): return []
	var rows: Variant = _prepared.value(SECTION, land)
	if not rows is Array: return null
	for row: Variant in rows:
		if not row is Dictionary: return null
		if row.has("skip"):
			# Every skip reason _project() writes (special_dungeon_only was missing,
			# so a stored Land with a special dungeon spawn always read as null).
			if row.skip not in ["class_or_name_missing", "special_dungeon_only", "excluded_content", "server_limited"]: return null
			continue
		var point: Variant = row.get("source_position")
		if row.get("source_land_id") != land_id or not point is Array or point.size() != 2 or not point[0] is int or not point[1] is int:
			return null
		if not row.get("source523_actions") is Array or not row.get("twilight_approximation") is Array: return null
	return rows
