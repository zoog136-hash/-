extends RefCounted
## The arrow a weapon brings itself (ItemBonus ShotWithoutArrow: 사이하의 활
## 853, 5331 -> item 2712), as the damage profile world._roll_ammo_profile
## rolls. {} for every other weapon. Read once per weapon.
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
static var _arrows: Dictionary = {}

static func profile(weapon: Dictionary) -> Dictionary:
	if not weapon.get("source_m_native_item", false): return {}
	var id: int = int(weapon.get("source_item_class_id", 0))
	if _arrows.has(id): return _arrows[id]
	var definition: Dictionary = D.item_definition(weapon)
	if definition.is_empty(): return {}
	var arrow: Dictionary = {}
	var item: int = int(_values(definition).get("ShotWithoutArrow", 0))
	if item > 0:
		var values: Dictionary = _values(D.definition_id(str(item)))
		arrow = {"item_class_id":item, "small_damage":int(values.get("WeaponSmallDamage", 0)), "large_damage":int(values.get("WeaponLargeDamage", 0))}
	_arrows[id] = arrow
	return arrow

static func _values(definition: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for row: Dictionary in definition.get("item_bonus", []):
		if row.get("IsPossession") == false and int(row.bonus.BonusApplicationTypeID) == 0 and int(row.bonus.BonusApplicationTargetID) == 0: result[str(row.bonus_type.Name)] = int(row.bonus.Value)
	return result
