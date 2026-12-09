extends RefCounted
## Original 523 equipment defense rows the native projection leaves in
## source_unhandled_bonuses, resolved at runtime from the same verified
## ItemBonus -> Bonus -> BonusType -> Unit/UIUnit rows (the projection and its
## native_item_templates startup model are pinned to the published archive, so
## they are not changed; the same pattern as
## current523_native_item_projection.RUNTIME_TYPED).
## docs/ITEMBONUS523_UNSUPPORTED.md lists every type and why it is or is not here.
##
## Units and divisors (523 tables, Unit/UIUnit):
##  - RangeDamageReduction: Unit 1 "Value", UIUnit Denominator 0 -> the raw value
##    is the shown number, the same unit as the projected flat DamageReduction
##    (9091 수호의 가더: DamageReduction Value 1 -> damage_reduction 1) and
##    MeleeDamage/RangeDamage. 신념의 가더 #185343/#185363: 5 -> ranged damage
##    reduction 5, subtracted from incoming ranged hits in the same flat stage
##    as the damage reduction stat (world._resolve_player_hit).
##  - PVPDamageReductionPercent: Unit 3 "Percentage", UIUnit Denominator 10000
##    ("%") -> 50000 = 5%, the same divisor the projection uses for
##    SpecialResistance (9091: Stun 50000 -> stun_resistance 5) and the clan
##    horn's PVPDamageReductionPercent (runtime_typed_effects: Value / 10000).
##    It joins the existing PvP-only pvp_damage_reduction_pct (world._pvp_stat,
##    user decision 2026-12-07: read only against player combatants / AI users).
## Only direct rows (IsPossession false, BonusApplicationType 0 "Character",
## target 0) with a positive whole value are read; anything else reads 0.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
## BonusType name -> [stat key, Unit name]
const TYPES := {
	"RangeDamageReduction":["ranged_damage_reduction","Value"],
	"PVPDamageReductionPercent":["pvp_damage_reduction_pct","Percentage"],
}
const MEMO_LIMIT := 256
static var _memo: Dictionary = {}

static func _integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value)==floorf(float(value)) and absf(float(value))<=9007199254740991.0

## {stat key: value} of one worn record ({} for a non-native record).
static func values_of(record: Dictionary) -> Dictionary:
	if record.get("source_m_native_item")!=true or not _integer(record.get("source_item_class_id")): return {}
	var key: String = "%s|%d" % [str(SOURCE.verified_key()), int(record.source_item_class_id)]
	if not _memo.has(key):
		if _memo.size() >= MEMO_LIMIT: _memo.clear()
		_memo[key] = values_from(FIELDS.field_view(record, "source_unhandled_bonuses", []))
	return _memo[key]

static func value(record: Dictionary, stat: String) -> float:
	return float(values_of(record).get(stat, 0.0))

## {stat key: value} of the TYPES rows among one record's unhandled links.
static func values_from(links: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not links is Array: return out
	for link: Variant in links:
		if not link is Dictionary or not TYPES.has(str(link.get("bonus_type",""))): continue
		var spec: Array = TYPES[str(link.bonus_type)]
		var amount: float = _row_value(link, str(link.bonus_type), str(spec[1]))
		if amount > 0.0: out[spec[0]] = float(out.get(spec[0], 0.0)) + amount
	return out

static func _row_value(link: Dictionary, type_name: String, unit_name: String) -> float:
	if not _integer(link.get("item_bonus_id")) or not _integer(link.get("bonus_id")): return 0.0
	var row: Dictionary = SOURCE.row("ItemBonus", int(link.item_bonus_id))
	var bonus: Dictionary = SOURCE.row("Bonus", int(link.bonus_id))
	if row.is_empty() or bonus.is_empty() or row.get("IsPossession")!=false or int(row.get("BonusID",-1))!=int(bonus.get("ID",-2)): return 0.0
	if not _integer(bonus.get("Value")) or int(bonus.Value)<=0 or bonus.get("BonusApplicationTypeID")!=0 or bonus.get("BonusApplicationTargetID")!=0 or not _integer(bonus.get("BonusTypeID")): return 0.0
	var kind: Dictionary = SOURCE.row("BonusType", int(bonus.BonusTypeID))
	if kind.get("Name")!=type_name or not _integer(kind.get("UnitID")): return 0.0
	var unit: Dictionary = SOURCE.row("Unit", int(kind.UnitID))
	if unit.get("Name")!=unit_name: return 0.0
	var display: Array[Dictionary] = SOURCE.related("UIUnit", "UnitID", int(kind.UnitID))
	if display.size()!=1 or not _integer(display[0].get("Denominator")): return 0.0
	var denominator: int = int(display[0].Denominator)
	# Value: Denominator 0 (shown as is); Percentage: Denominator 10000.
	if unit_name=="Value": return float(bonus.Value) if denominator==0 else 0.0
	if denominator<=0: return 0.0
	return float(bonus.Value)/float(denominator)
