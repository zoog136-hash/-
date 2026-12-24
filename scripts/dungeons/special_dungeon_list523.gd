extends RefCounted
## The cards of the 특수 던전 list that differ from the original SpecialDungeon
## table (user decision 2026-12-24). The projection itself stays the original 22
## rows: whoever is already inside a hidden dungeon keeps its session, its time
## and its way out.
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")

## Cards that lead to a Land without any monster of this server.
## 301, 314, 422: 과거의 말하는 섬 (Lands 49721, 51084, 51242); #262 stays.
## 324: Land 51094, 432: Land 51232, 423: Land 49693.
## 404: 서커스 광장 (Land 49334). Twelve ended event quests name it, but a quest
## here is done once obtained and none leads there.
const HIDDEN: Array[int] = [301, 314, 422, 324, 432, 423, 404]
## SpecialDungeonType "ElfForestDefense": the six 듀펠게넌 잔당 토벌, one per win
## of 요정 숲 방어전. They are entered from that window (elf_entry_cards.gd).
const ELF_DEFENSE_TYPE: int = 12

## 화염의 웅덩이 (Land 47962) has monsters, a LandTeleport with its own price and
## level and a daily hour, but no SpecialDungeon row. The card's ID is its
## LandTeleport's, which no SpecialDungeon row uses.
const PUDDLE: int = 14151
const PUDDLE_ENTRANCE_ASSET: int = 268131
## SpecialDungeonType "Common".
const COMMON_TYPE: int = 2

static var _puddle: Dictionary = {}
static var _generation: int = -1

## The listed cards, from the original rows.
static func shown(rows: Array) -> Array:
	if rows.is_empty(): return rows
	var out: Array = rows.filter(func(entry: Dictionary) -> bool: return int(entry.row.ID) not in HIDDEN and int(entry.row.get("SpecialDungeonTypeID", 0)) != ELF_DEFENSE_TYPE)
	var added: Dictionary = puddle()
	if not added.is_empty(): out.append(added.duplicate(true))
	return out

## One card by its ID, hidden ones too, or {}.
static func entry(rules: Object, id: int) -> Dictionary:
	return puddle() if id == PUDDLE else rules.special_by_id.get(id, {})

## In the shape of source_dungeon_projection._special(), or {}.
static func puddle() -> Dictionary:
	if _generation != DEF.cache_generation():
		_puddle = {}
		_generation = DEF.cache_generation()
	if _puddle.is_empty(): _puddle = _read(PUDDLE, PUDDLE_ENTRANCE_ASSET)
	return _puddle

static func _read(teleport_id: int, asset_id: int) -> Dictionary:
	var teleport: Dictionary = DEF.row("LandTeleport", teleport_id)
	if teleport.is_empty(): return {}
	var conditions: Array = []
	for link: Dictionary in DEF.related("LandTeleportPrerequisite", "LandTeleportID", teleport_id):
		var condition: Dictionary = DEF.row("Prerequisite", int(link.PrerequisiteID))
		if condition.is_empty(): return {}
		conditions.append({"link": link, "row": condition, "type": DEF.row("PrerequisiteType", int(condition.PrerequisiteTypeID)).get("Name", "")})
	var destinations: Array = []
	for link: Dictionary in DEF.related("LandTeleportTerritories", "LandTeleportID", teleport_id):
		var place: Dictionary = _place(int(link.TerritoryID))
		if place.is_empty(): return {}
		destinations.append({"link": link, "place": place})
	var currency: Dictionary = DEF.row("Currency", int(teleport.CurrencyID))
	if destinations.is_empty() or currency.is_empty(): return {}
	return {"row": {"ID": teleport_id, "LandTeleportID": teleport_id, "EntranceAssetID": asset_id, "DisplayPriority": 0, "ServerLimitSetID": 0, "HelpBoxAssetID": 0,
			"ShowEvent": false, "ShowNew": false, "NoticeDescID": 0, "SpecialDungeonTypeID": COMMON_TYPE},
		"type": DEF.row("SpecialDungeonType", COMMON_TYPE), "teleport": teleport,
		"currency": {"row": currency, "name": _name(currency), "sources": DEF.related("CurrencyUnitClass", "CurrencyID", int(currency.ID))},
		"destinations": destinations, "prerequisites": conditions}

static func _place(id: int) -> Dictionary:
	var territory: Dictionary = DEF.row("Territories", id)
	var land: Dictionary = DEF.row("Land", int(territory.get("LandID", 0)))
	if territory.is_empty() or land.is_empty(): return {}
	var attributes: Array = []
	for original: Dictionary in DEF.related("LandAttribute", "LandID", int(land.ID)):
		attributes.append({"row": original, "type": DEF.row("LandAttributeType", int(original.LandAttributeTypeID)).get("Name", "")})
	var time_groups: Array = []
	for link: Dictionary in DEF.related("LandTimeLimit", "LandID", int(land.ID)):
		var group: Dictionary = DEF.row("LandTimeLimitGroup", int(link.LandTimeLimitGroupID))
		if group.is_empty(): return {}
		time_groups.append({"row": group, "name": _text(int(group.DescID)), "reset": DEF.row("ContentsResetScheduleType", int(group.ContentsResetScheduleTypeID)), "start": null, "end": null})
	return {"territory": territory, "land": land, "name": _name(territory), "attributes": attributes, "time_groups": time_groups}

static func _name(row: Dictionary) -> String:
	var text: String = _text(int(row.get("DescID", 0)))
	return text if not text.is_empty() else str(row.get("Name", ""))

static func _text(id: int) -> String:
	var rows: Array = DEF.related("DescData_Korean", "ID", id) if id > 0 else []
	return str(rows[-1].get("Description", "")) if not rows.is_empty() else ""
