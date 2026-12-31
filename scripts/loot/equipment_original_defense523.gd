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
##    horn's PVPDamageReductionPercent (baked pvp_damage_reduction_pct: Value / 10000).
##    It joins the existing PvP-only pvp_damage_reduction_pct (world._pvp_stat,
##    user decision 2026-12-07: read only against player combatants / AI users).
##  - KarmaLife (생명, Value), HPPlusPercent (최대 HP), PierceMagicShieldPercent
##    (마법 관통), EinasadBlessAbsolutePercent (아인하사드의 축복 충전 보너스) and
##    IncreaseNpcItemDropAmount (아데나 드롭량): Unit 211 "ValuePercent", UIUnit
##    Denominator 1 -> 20 = 20%. MPRegenOverWeightProbability (MP회복 페널티
##    무시): Percentage, 200000 = 20%. Summed by world._worn_totals when the
##    equipped records are rebuilt; read through world.worn_bonus or as the
##    record fields their owners already sum.
##  - HitSpecialResistanceScale (상태 이상 적중 증폭): Percentage, 50000 = 5%. Its
##    target is SpecialResistanceTypeGroup 14 (글루딘의 환희 #328364), whose members
##    no table lists: stun, silence, hold and fear (user decision 2026-12-31), as
##    the level-96 collection's row of the same type (growth96_runtime.status_scale).
## Only direct rows (IsPossession false, BonusApplicationType 0 "Character",
## target 0) with a positive whole value are read; anything else reads 0. The
## Adena row may also name its item (type 5 "ItemClass", target 26 아데나), the
## status row names its group (type 252 "SpecialResistanceTypeGroup", target 14).
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
## BonusType name -> [stat key, Unit name]
const TYPES := {
	"RangeDamageReduction":["ranged_damage_reduction","Value"],
	"PVPDamageReductionPercent":["pvp_damage_reduction_pct","Percentage"],
	"IgnorePVPDamageReductionPercent":["pvp_reduction_ignore_pct","Percentage"],
	"KarmaLife":["worn_life","Value"],
	"HPPlusPercent":["max_hp_pct","ValuePercent"],
	"PierceMagicShieldPercent":["magic_penetration_pct","ValuePercent"],
	"EinasadBlessAbsolutePercent":["blessing_charge_pct","ValuePercent"],
	"IncreaseNpcItemDropAmount":["worn_adena_drop_pct","ValuePercent"],
	"MPRegenOverWeightProbability":["mp_regen_over_weight_pct","Percentage"],
	"IgnorePercentOfMoveSpeedDecrease":["slow_ignore_pct","Percentage"],
	"HitSpecialResistanceScale":["status_hit_scale_pct","Percentage"],
}
## SpecialResistance rows (Unit 3 "Percentage", UIUnit Denominator 10000;
## application type 2 "SpecialResistanceType", the status as target) for the
## statuses only original monster spells roll (patch523_npc_combat.apply_status
## through worn_resistance; shown on the character sheet). Stun/Hold/Fear/Poison/Silence stay with
## the native projection's status_field.
## SpecialResistanceType name -> stat key (44812 마요 얼음 부츠, 515 메두사 방패,
## 658 심연의 반지, 215472 나그바스의 투구).
const SPECIAL_RESISTANCE := {
	"Ice":"ice_resistance",
	"Lapidification":"stone_resistance",
	"Sleep":"sleep_resistance",
	"Dark":"dark_resistance",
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
		if link is Dictionary and str(link.get("bonus_type",""))=="SpecialResistance":
			var status: Array = _special_resistance(link)
			if not status.is_empty(): out[status[0]] = float(out.get(status[0], 0.0)) + float(status[1])
			continue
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
	return _bonus_value(bonus, type_name, unit_name)

static func _bonus_value(bonus: Dictionary, type_name: String, unit_name: String) -> float:
	var direct: bool = bonus.get("BonusApplicationTypeID")==0 and bonus.get("BonusApplicationTargetID")==0
	if type_name=="IncreaseNpcItemDropAmount" and bonus.get("BonusApplicationTypeID")==5 and bonus.get("BonusApplicationTargetID")==26: direct = true
	if type_name=="HitSpecialResistanceScale": direct = bonus.get("BonusApplicationTypeID")==252 and bonus.get("BonusApplicationTargetID")==14
	if not direct or not _integer(bonus.get("Value")) or int(bonus.Value)<=0 or not _integer(bonus.get("BonusTypeID")): return 0.0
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

## [stat key, percent] of one SpecialResistance row for a SPECIAL_RESISTANCE
## status, or [] (Percentage, Denominator 10000: 50000 = 5%).
static func _special_resistance(link: Dictionary) -> Array:
	if not _integer(link.get("item_bonus_id")) or not _integer(link.get("bonus_id")): return []
	var row: Dictionary = SOURCE.row("ItemBonus", int(link.item_bonus_id))
	var bonus: Dictionary = SOURCE.row("Bonus", int(link.bonus_id))
	if row.is_empty() or bonus.is_empty() or row.get("IsPossession")!=false or int(row.get("BonusID",-1))!=int(bonus.get("ID",-2)): return []
	if not _integer(bonus.get("Value")) or int(bonus.Value)<=0 or not _integer(bonus.get("BonusTypeID")) or not _integer(bonus.get("BonusApplicationTypeID")) or not _integer(bonus.get("BonusApplicationTargetID")): return []
	if str(SOURCE.row("BonusApplicationType", int(bonus.BonusApplicationTypeID)).get("Name",""))!="SpecialResistanceType": return []
	var status: String = str(SOURCE.row("SpecialResistanceType", int(bonus.BonusApplicationTargetID)).get("Name",""))
	if not SPECIAL_RESISTANCE.has(status): return []
	var kind: Dictionary = SOURCE.row("BonusType", int(bonus.BonusTypeID))
	if kind.get("Name")!="SpecialResistance" or not _integer(kind.get("UnitID")): return []
	if SOURCE.row("Unit", int(kind.UnitID)).get("Name")!="Percentage": return []
	var display: Array[Dictionary] = SOURCE.related("UIUnit", "UnitID", int(kind.UnitID))
	if display.size()!=1 or not _integer(display[0].get("Denominator")) or int(display[0].Denominator)<=0 or int(bonus.Value)%int(display[0].Denominator)!=0: return []
	return [SPECIAL_RESISTANCE[status], int(bonus.Value)/int(display[0].Denominator)]

const PIERCE := "PierceMagicShieldPercent"
static var _pierce_memo: Dictionary = {}
static var _pierce_generation: int = -1

static func _pierce(key: Array, read: Callable) -> float:
	if SOURCE.not_installed(): return 0.0
	if _pierce_generation != SOURCE.cache_generation() or _pierce_memo.size() >= MEMO_LIMIT:
		_pierce_memo.clear()
		_pierce_generation = SOURCE.cache_generation()
	if not _pierce_memo.has(key): _pierce_memo[key] = read.call()
	return _pierce_memo[key]

## 마법 관통 of one item's ItemAdditionalWeaponTypeBonus rows for the worn
## weapon type (말하는 섬의 마력 with a staff: 5).
static func weapon_type_pierce(item_id: int, weapon_type_id: int) -> float:
	return _pierce(["type", item_id, weapon_type_id], func() -> float:
		var total: float = 0.0
		for link: Dictionary in SOURCE.related("ItemAdditionalWeaponTypeBonus", "ItemClassID", item_id):
			if int(link.get("WeaponTypeID", 0)) == weapon_type_id: total += _bonus_value(SOURCE.row("Bonus", int(link.get("BonusID", 0))), PIERCE, "ValuePercent")
		return total)

## 마법 관통 of a worn item's ItemEnchantBonus rows at its rank (영웅의 빛나는
## 지식 견갑 / 티셔츠); BlessCode 0 is every blessing, as in enchant_stats().
static func enchant_pierce(record: Dictionary, rank: int) -> float:
	if record.get("source_m_native_item") != true or rank <= 0: return 0.0
	var bless: int = int(record.get("source_bless_raw", 1))
	if record.get("bless_state") in ["blessed", "축복"]: bless = 2
	elif record.get("bless_state") in ["cursed", "저주"]: bless = 3
	var groups: Array = record.get("source_enchant_group_ids", [])
	return _pierce(["rank", int(record.get("source_item_class_id", 0)), rank, bless, groups], func() -> float:
		var total: float = 0.0
		for group: Variant in groups:
			for row: Dictionary in SOURCE.related("ItemEnchantBonus", "ItemEnchantBonusGroupID", int(group)):
				if int(row.get("EnchantLevel", -1)) == rank and int(row.get("BlessCode", -1)) in [0, bless]: total += _bonus_value(SOURCE.row("Bonus", int(row.get("BonusID", 0))), PIERCE, "ValuePercent")
		return total)

## ConstantData 52701 MaxLifeAttribute: the most 생명 a character has.
static func max_life() -> int:
	var row: Dictionary = {} if SOURCE.not_installed() else SOURCE.row("ConstantData", 52701)
	return int(row.Value) if row.get("Name") == "MaxLifeAttribute" and _integer(row.get("Value")) else 50

## The BuffClass a SpellClass casts, {} when it casts none.
static func spell_buff_class(spell_id: int) -> Dictionary:
	if spell_id <= 0 or SOURCE.not_installed(): return {}
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", spell_id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", 0)))
		if SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name") == "BuffClassID": return SOURCE.row("BuffClass", int(bonus.get("Value", 0)))
	return {}
