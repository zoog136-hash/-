extends RefCounted
## Which side of a fight an original percent row counts for, where the baked
## field holds two rows together. Read at runtime from the original rows and
## kept per item and rank or per buff; the baked models stay unchanged (the
## same pattern as enchant_attack_spell523).
##  - An item's DamageReductionPercent ("대미지 감소", every attacker) shares
##    pve_damage_reduction_pct with PVEDamageReductionPercent (monsters only).
##  - An enchant's PVEPierceDamageReductionPercent ("PVE 대미지 증가", monsters
##    only) shares damage_amp_pct with PierceDamageReductionPercent.
##  - A buff's PVPPierceDamageReductionPercent ("PVP 대미지 증가": 전투의 뿔피리
##    3%, 그랑카인의 신탁서 2%) is listed by its item owner and read here.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const GROUPS = preload("res://scripts/crafting/defence_spell523.gd")
const PERCENT_DENOMINATOR: float = 10000.0
const PARTS: Dictionary = {"DamageReductionPercent":"general_reduction","PVEPierceDamageReductionPercent":"pve_amplification"}
const MEMO_LIMIT: int = 512
static var _items: Dictionary = {}
static var _buffs: Dictionary = {}

static func _percent(bonus_id: Variant, type_name: String = "") -> Array:
	var bonus: Dictionary = SOURCE.row("Bonus", int(bonus_id)) if bonus_id is int or bonus_id is float else {}
	if bonus.is_empty() or int(bonus.get("BonusApplicationTypeID", -1)) != 0 or int(bonus.get("BonusApplicationTargetID", -1)) != 0: return []
	var name: String = str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name", ""))
	if name != type_name if not type_name.is_empty() else not PARTS.has(name): return []
	return [name, float(bonus.get("Value", 0)) / PERCENT_DENOMINATOR]

## {general_reduction, pve_amplification}: percent points of one item's own
## rows and of its enchant rows at exactly this rank (its bless code, else 0).
static func item_parts(item_class_id: int, rank: int, bless: int) -> Dictionary:
	var key: String = "%s|%d|%d|%d" % [SOURCE.verified_key(), item_class_id, rank, bless]
	if _items.has(key): return _items[key]
	var out: Dictionary = {"general_reduction":0.0,"pve_amplification":0.0}
	for row: Dictionary in SOURCE.related("ItemBonus", "ItemClassID", item_class_id):
		var part: Array = _percent(row.get("BonusID")) if row.get("IsPossession") == false else []
		if not part.is_empty(): out[PARTS[part[0]]] += part[1]
	for group: int in GROUPS.groups(item_class_id):
		var rows: Array[Dictionary] = SOURCE.related("ItemEnchantBonus", "ItemEnchantBonusGroupID", group)
		var code: int = bless if rows.any(func(row: Dictionary) -> bool: return int(row.get("BlessCode", -1)) == bless) else 0
		for row: Dictionary in rows:
			if int(row.get("EnchantLevel", -1)) != rank or int(row.get("BlessCode", -1)) != code: continue
			var part: Array = _percent(row.get("BonusID"))
			if not part.is_empty(): out[PARTS[part[0]]] += part[1]
	if _items.size() >= MEMO_LIMIT: _items.clear()
	_items[key] = out
	return out

## The part `name` inside `field` of the worn items' stat records.
static func worn_part(world: Node, field: String, name: String) -> float:
	var total: float = 0.0
	if SOURCE.not_installed(): return total
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Variant = world.equipped_items.get(slot, {})
		if not worn is Dictionary or worn.get("source_m_native_item") != true: continue
		var held: float = float(world._equipment_record_for_stats(slot, worn).get(field, 0.0))
		if held <= 0.0: continue
		var owned: Dictionary = world.item_instances.get(str(worn.get("instance_id", "")), {})
		var rank: int = world._item_instance_level(str(worn.get("instance_id", "")), str(worn.get("name", "")))
		total += minf(held, float(item_parts(int(worn.get("source_item_class_id", 0)), rank, int(world.patch523_equipment.bless_code(owned)))[name]))
	return total

static func _buff_pvp_damage(buff_class_id: int) -> float:
	var key: String = "%s|%d" % [SOURCE.verified_key(), buff_class_id]
	if _buffs.has(key): return _buffs[key]
	var total: float = 0.0
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff_class_id):
		if int(link.get("CharacterLevel", 0)) != 0 or int(link.get("CharacterClass", 0)) != 0 or int(link.get("MinSpellLevel", 0)) != 0: continue
		var part: Array = _percent(link.get("BonusID"), "PVPPierceDamageReductionPercent")
		if not part.is_empty(): total += part[1]
	if _buffs.size() >= MEMO_LIMIT: _buffs.clear()
	_buffs[key] = total
	return total

## "PVP 대미지 증가" percent of one running item buff (0 for any other buff).
static func buff_pvp_damage(buff: Variant) -> float:
	if not buff is Dictionary or not buff.get("source_buff_class") is Dictionary or SOURCE.not_installed(): return 0.0
	return _buff_pvp_damage(int(buff.source_buff_class.get("ID", 0)))
