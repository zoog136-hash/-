extends RefCounted
## Equipped card rows the baked card catalog leaves aside, resolved when the
## worn card is read (the catalog projection is a bake input, so it is not
## changed; the same pattern as equipment_original_defense523). One catalog
## record is resolved once and reused; a card with none of these rows is
## returned as it is.
##  - DamageReductionPercent ("대미지 감소") counts against every attacker. The
##    projection adds it to pve_damage_reduction_pct, read for monsters; the
##    part that also counts against AI users is repeated in
##    damage_reduction_pct (13763 파푸리온 3%, 24992 세계수의 현신 2%).
##  - A plain Value stat that carries a left-over target: 24071 벚꽃 소녀 HPPlus
##    100 and 22334 알비노 악어거북 MeleeDamage 1 with SpecialResistanceType 6,
##    22172 가드리아의 활 RangeHit 2 with the DescID of the row above it (its
##    sister card 22162 has the same option, MagicHit 2, without a target). A
##    resistance type or a text cannot limit such a stat, so it is the
##    ordinary stat its tooltip line shows.
##  - LootDistanceAbsolute (지배자 기르타스의 뿔, 5): how many cells farther the
##    wearer picks items up ("5 만큼 증가된 범위로 아이템 획득 가능").
##  - NpcTendencyToPassive ("선공 인식 불가") with an NpcGroup: the group's NPC IDs.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const VALUE_FIELDS: Dictionary = {"HPPlus":"hpFlat","MPPlus":"mpFlat"}
## Read from the row itself (lineagem_base508.flat_bonus).
const VALUE_ROWS: Array[String] = ["MeleeDamage","RangeDamage","MagicDamage","MeleeHit","RangeHit","MagicHit"]
const PERCENT_DENOMINATOR: float = 10000.0
const LEFT_OVER_TARGETS: Array[String] = ["SpecialResistanceType","DescID"]
const MEMO_LIMIT: int = 256
static var _memo: Dictionary = {}

static func _buff_id(record: Dictionary) -> int:
	var variant: Variant = record.get("source_class_variant")
	if variant is Dictionary and variant.has("buff_class_id"): return int(variant.buff_class_id)
	var raw: Variant = record.get("source_original_card")
	return int(raw.get("BuffClassID", 0)) if raw is Dictionary else 0

static func apply(record: Dictionary) -> Dictionary:
	var id: String = str(record.get("sourceId", ""))
	if not id.begins_with("m5"): return record
	var kept: Variant = _memo.get(id)
	if kept is Array and is_same(kept[0], record): return kept[1]
	if SOURCE.not_installed(): return record
	var result: Dictionary = _resolve(record, _buff_id(record))
	if _memo.size() >= MEMO_LIMIT: _memo.clear()
	_memo[id] = [record, result]
	return result

static func _resolve(record: Dictionary, buff_id: int) -> Dictionary:
	if buff_id <= 0: return record
	var added: Dictionary = {}
	var rows: Dictionary = {}
	var passive: Dictionary = {}
	var general: float = 0.0
	var loot: int = 0
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff_id):
		if int(link.get("CharacterLevel", 0)) != 0 or int(link.get("CharacterClass", 0)) != 0 or int(link.get("MinSpellLevel", 0)) != 0: continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		var kind: Dictionary = SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0)))
		var name: String = str(kind.get("Name", ""))
		var application: int = int(bonus.get("BonusApplicationTypeID", 0))
		if name == "DamageReductionPercent" and application == 0 and int(bonus.get("BonusApplicationTargetID", 0)) == 0:
			general += float(bonus.get("Value", 0)) / PERCENT_DENOMINATOR
		elif name == "LootDistanceAbsolute" and application == 0: loot = maxi(loot, int(bonus.get("Value", 0)))
		elif application != 0 and (VALUE_FIELDS.has(name) or VALUE_ROWS.has(name) or name == "NpcTendencyToPassive"):
			var target: String = str(SOURCE.row("BonusApplicationType", application).get("Name", ""))
			if VALUE_FIELDS.has(name) and target in LEFT_OVER_TARGETS:
				added[VALUE_FIELDS[name]] = float(added.get(VALUE_FIELDS[name], 0.0)) + float(bonus.get("Value", 0))
			elif VALUE_ROWS.has(name) and target in LEFT_OVER_TARGETS:
				rows[int(link.get("ID", 0))] = true
			elif name == "NpcTendencyToPassive" and target == "NpcGroup" and int(bonus.get("Value", 0)) == 1:
				for member: Dictionary in SOURCE.related("NpcClassForNpcGroup", "NpcGroupID", int(bonus.BonusApplicationTargetID)):
					if int(member.get("ServerLimitSetID", -1)) == 0: passive[int(member.get("NpcClassID", 0))] = true
	general = minf(general, float(record.get("pve_damage_reduction_pct", 0.0)))
	if added.is_empty() and rows.is_empty() and passive.is_empty() and general <= 0.0 and loot <= 0: return record
	var result: Dictionary = record.duplicate(false)
	for field: String in added: result[field] = record.get(field, 0) + int(added[field])
	if not rows.is_empty(): result["source_bonuses"] = (record.get("source_bonuses", []) as Array).map(func(detail: Dictionary) -> Dictionary: return detail.merged({"application":"unconditional_native_value"}, true) if rows.has(int(detail.get("buff_bonus", {}).get("ID", 0))) else detail)
	if not passive.is_empty(): result["source_card_passive_npcs"] = passive
	if loot > 0: result["source_card_loot_cells"] = loot
	if general > 0.0:
		result["damage_reduction_pct"] = general
	return result
