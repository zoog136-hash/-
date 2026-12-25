extends RefCounted
## Undead mark, size and declared resistances of an original NpcClass, read once
## per class. All values come from the original rows; nothing is named by hand.
##
## Undead (추정, the same method as npc_tendency523.gd): NpcAttributeType is not in
## the 523 tables, so the meaning of type 17 is read from the rows that carry it.
## Most of the 528 marked classes are 해골, 좀비, 구울, 스파토이, 유령, 데스 and
## similar, among them the "_턴언데드2/3" training monsters and "전투
## 테스트용(언데드)"; the rest follow the same mark (엘모어 병사, 먼지 정령, 저주받은
## 다크엘프, 추격자). Every row has Value 1. No name is read here.
##
## Size: NpcClass.Size is 100 for people and 200 for ogres, cyclopes and drakes
## (the smaller values are props and animals). 200 and more take the
## WeaponLargeDamage of a weapon, all others its WeaponSmallDamage.
const CATALOG = preload("res://scripts/monsters/patch523_npc_catalog.gd")
const DEFINITIONS = CATALOG.DEFINITIONS
const UNDEAD_ATTRIBUTE := 17
const LARGE_SIZE := 200
static var _undead: Dictionary = {}
static var _declared: Dictionary = {}
static var _generation: int = -1

static func _fresh() -> void:
	if _generation == DEFINITIONS.cache_generation(): return
	_generation = DEFINITIONS.cache_generation()
	_undead.clear()
	_declared.clear()

static func undead(npc_id: int) -> bool:
	if npc_id < 0: return false
	_fresh()
	if not _undead.has(npc_id):
		_undead[npc_id] = DEFINITIONS.related("NpcAttribute", "NpcClassID", npc_id).any(func(row: Dictionary) -> bool:
			return int(row.get("NpcAttributeTypeID", -1)) == UNDEAD_ATTRIBUTE and int(row.get("Value", 0)) == 1)
	return _undead[npc_id]

static func size_class(npc: Dictionary) -> String:
	var size: Variant = npc.get("Size")
	return "large" if (size is int or size is float) and int(size) >= LARGE_SIZE else "small"

## The same inputs for an actor whose host builds its own record and only names
## the original NpcClass (혈맹 레이드, 오림 던전): it has no projected record.
static func declared(npc_id: int) -> Dictionary:
	_fresh()
	if not _declared.has(npc_id):
		var npc: Dictionary = DEFINITIONS.row("NpcClass", npc_id)
		if npc.is_empty(): return {}
		var input: Dictionary = CATALOG.declared_resistances(npc)
		input["undead"] = undead(npc_id)
		input["size_class"] = size_class(npc)
		_declared[npc_id] = input
	return _declared[npc_id]
