extends RefCounted
## Current ItemData -> existing game DTO. This supplies no ownership or save.
## Slot/stat/formula mappings retain the public patch523_item_definitions.py ABI.
## TWILIGHT 근사 switches (LuckyBag, docs/items523_remaining_missing_rules.md 18).
const RETIRED_ITEMS = preload("res://scripts/loot/retired_enhancement_items523.gd")
const APPROX_BAG_DROP_TEST_REWARDS: bool = true
const APPROX_BAG_RENORMALIZE: bool = true
## TWILIGHT 근사 (2) — 남은 막힌 상자 (docs/items523_remaining_missing_rules.md 18.2).
const APPROX_BAG_ROWS: bool = true
## Rows that only steer the live client/server (화면 필터·서버 공지·주문 재료 표시) or
## that another owner handles (Life → item_life523): ignored for opening.
const APPROX_BAG_IGNORED := ["UIShowFilter","NoAnnounce","SpellMaterialTypeID","Life","ItemPossessionAppellationID"]
## Test reward rows are replaced by a non-test item with the same functional
## row, or (a card item) by the card itself.
const APPROX_BAG_SUBSTITUTE: bool = true
const SUBSTITUTE_TYPES := ["LuckyBagClassID","SelectRewardID","ComplexRewardID","BuffCardID"]
static var _substitutes: Dictionary = {}
static var _substitutes_identity: String = ""

const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const SERVER=preload("res://scripts/loot/current523_server_profile.gd")
const SLOT_MAP={"Head":"helmet","Torso":"body","Shirt":"tshirt","Cloak":"cloak","Leg":"gaiters","Foot":"boots","Hand":"gloves","WeaponHold":"weapon","Finger":"ring","Neck":"necklace","Waist":"belt","Ear":"earring","ShieldHold":"offhand","Quiver":"offhand","Rune":"rune","SpellRune":"rune","Badge":"seal","Insignia":"badge","Spaulder":"shoulder","Bangle_normal":"bracelet","Bangle_BM":"bracelet","Crest":"crystal","Catalyst":"catalyst","DominationStone":"domination_stone","Relic":"relic_item","FishingRod":"fishing_rod"}
const FLAT={"WeaponSmallDamage":"small_damage","WeaponLargeDamage":"large_damage","WeaponHitBonus":"hit","WeaponDamageBonus":"additionalDamage","ArmorClass":"def","ArmorClassBonus":"def","Strength":"strFlat","Dexterity":"dexFlat","Constitution":"conFlat","Intelligence":"intFlat","Wisdom":"wisFlat","Charisma":"chaFlat","HPPlus":"hpFlat","MPPlus":"mpFlat","MagicResist":"mr","DamageReduction":"damage_reduction","SpellPower":"sp","MeleeDamage":"meleeDamage","RangeDamage":"rangedDamage","MagicDamage":"magicDamage","MeleeHit":"meleeHit","RangeHit":"rangedHit","MagicHit":"magicHit","PVEDamageReduction":"pve_damage_reduction","PVPDamageReduction":"pvp_damage_reduction","PVPMeleeAdditionDamage":"pvp_melee_damage","PVPRangeAdditionDamage":"pvp_ranged_damage","PVPMagicAdditionDamage":"pvp_magic_damage","PVEMeleeAdditionDamage":"pve_melee_damage","PVERangeAdditionDamage":"pve_ranged_damage","PVEMagicAdditionDamage":"pve_magic_damage","PierceMeleeEvasion":"melee_evasion_ignore","PierceRangeEvasion":"ranged_evasion_ignore","PierceMeleeDamageReduction":"melee_reduction_ignore","PierceRangeDamageReduction":"ranged_reduction_ignore","PierceMagicDamageReduction":"magic_reduction_ignore","HPPotionIncreaseStatic":"potionHealFlat"}
const HP=["HPRestoration","HPRestorationDiceNumber","HPRestorationDiceSpotCount"]
const MP=["MPRestoration","MPRestorationDiceNumber","MPRestorationDiceSpotCount"]
const ENCHANT_WEAPON_SCROLL := 355153
const ENCHANT_WEAPON_BUFF := 94003
const ENCHANT_WEAPON_GROUP := 81

static func integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value)==floorf(float(value)) and absf(float(value))<=9007199254740991.0
## Table JSON numbers are floats. `in`, `match` and Array/Dictionary equality
## are type-strict, so an integral one is compared as the int it is; any other
## value (fractional, string, null) is returned unchanged and still fails.
static func whole(value: Variant) -> Variant:
	return int(value) if typeof(value)==TYPE_FLOAT and integer(value) else value
static func label(id: Variant) -> String:
	if not integer(id) or int(id)<=0:return ""
	return str(SOURCE.row("DescData_Korean",int(id)).get("Description","")).strip_edges()
## SpecialResistance / HitSpecialResistance on equipment: application type
## SpecialResistanceType with the status as target, unit Percentage shown
## through its UIUnit Denominator (50000 -> 5). The statuses TWILIGHT has
## (stun/hold/fear/poison/silence) feed the existing *_resistance/_accuracy
## record fields; Ice/Lapidification/Sleep/Dark etc. stay unhandled.
const STATUS_BONUS={"SpecialResistance":"_resistance","HitSpecialResistance":"_accuracy"}
const STATUS_PREFIX={"Stun":"stun","Hold":"hold","Fear":"fear","Poison":"poison","Silence":"silence"}
static func status_field(row: Dictionary) -> Dictionary:
	var bonus: Dictionary=row.get("bonus",{})
	if row.get("IsPossession")!=false or not integer(bonus.get("Value")) or int(bonus.Value)<=0 or not integer(bonus.get("BonusApplicationTypeID")) or not integer(bonus.get("BonusApplicationTargetID")):return {}
	if str(SOURCE.row("BonusApplicationType",int(bonus.BonusApplicationTypeID)).get("Name",""))!="SpecialResistanceType":return {}
	var type: String=str(SOURCE.row("SpecialResistanceType",int(bonus.BonusApplicationTargetID)).get("Name",""))
	if not STATUS_PREFIX.has(type):return {}
	var display: Array[Dictionary]=SOURCE.related("UIUnit","UnitID",int(row.get("unit",{}).get("ID",-1)))
	if display.size()!=1 or not integer(display[0].get("Denominator")) or int(display[0].Denominator)<=0 or int(bonus.Value)%int(display[0].Denominator)!=0:return {}
	return {"field":STATUS_PREFIX[type]+STATUS_BONUS[str(row.bonus_type.Name)],"value":int(bonus.Value)/int(display[0].Denominator),"type":type,"denominator":int(display[0].Denominator)}

## Direct (Character, target 0) equipment rows of effects the enchantment
## projection (patch523_enchantment_projection EXTRA) already writes, into the
## same record fields and display scale, read by the existing combat owners
## (_player_critical_rate, _record_er, _equipment_additional_damage,
## _pve_reduction_percent, _critical_resistance_stat, _player_critical_damage,
## equipment523 elemental reduction, cooldown factor, DOT reduction, STR/DEX/INT
## percent, undead bonus). [record field, unit name]; the value is divided by the
## unit's UIUnit Denominator (Percentage 10000 -> 50000 = 5, ValuePercent 1).
## FinalBlow*, AttackDrain*, Regen* and conditional rows have their own
## owners (patch523_final_blow.base, patch523_passive_items) or no PvE reader.
const TYPED={"RangeEvasion":["er","Value"],"MeleeEvasion":["dg","Value"],
	"PierceDamageReduction":["damage_reduction_ignore","Value"],
	"ElementalDamageReduction":["equipment523_element_reduction","Value"],
	"CriticalMeleeDamage":["melee_critical_damage","Value"],"CriticalRangeDamage":["ranged_critical_damage","Value"],"CriticalMagicDamage":["magic_critical_damage","Value"],
	"UndeadAdditionalMaxDamage":["source_undead_damage_max","Value"],
	"MeleeCritical":["melee_crit","ValuePercent"],"RangeCritical":["ranged_crit","ValuePercent"],"MagicCritical":["magic_crit","ValuePercent"],
	"PierceDamageReductionPercent":["damage_amp_pct","Percentage"],
	# Original Ignore*DamageReductionPercent (지배의 룬 #226348: 8% each) lowers
	# the target's percent reduction at the reduction step, floored at 0, never
	# damage (user decision 2026-12-10); read by world._damage_reduction_ignore_percent.
	"IgnoreDamageReductionPercent":["reduction_ignore_pct","Percentage"],
	"IgnoreMeleeDamageReductionPercent":["melee_reduction_ignore_pct","Percentage"],"IgnoreRangeDamageReductionPercent":["ranged_reduction_ignore_pct","Percentage"],"IgnoreMagicDamageReductionPercent":["magic_reduction_ignore_pct","Percentage"],
	"DamageReductionPercent":["pve_damage_reduction_pct","Percentage"],"PVEDamageReductionPercent":["pve_damage_reduction_pct","Percentage"],
	"MeleeDamageReductionPercent":["melee_damage_reduction_pct","Percentage"],"RangeDamageReductionPercent":["ranged_damage_reduction_pct","Percentage"],"MagicDamageReductionPercent":["magic_damage_reduction_pct","Percentage"],
	"MeleeCriticalResist":["melee_critical_resistance","Percentage"],"RangeCriticalResist":["ranged_critical_resistance","Percentage"],
	"CastSpeedBonus":["castSpeed","Percentage"],"PoisonDamageReductionPercent":["dot_damage_reduction_pct","Percentage"],
	"StrengthScale":["strPercent","Percentage"],"DexterityScale":["dexPercent","Percentage"],"IntelligenceScale":["intPercent","Percentage"],
	# PvP-only (user decision 2026-12-07, reverting 2026-11-13): read through
	# base_integer() by patch523_equipment_combat.pvp_flat_ignore /
	# status_caster_level against player combatants (AI users) only.
	"PiercePVPDamageReduction":["source_pvp_flat_reduction_ignore","Value"],"PVPSpellByLevelAdditionLevel":["source_pvp_status_success_level","Value"]}
static func typed_value(row: Dictionary) -> Variant:
	return _typed_value(row,TYPED.get(str(row.get("bonus_type",{}).get("Name","")),[]))
static func _typed_value(row: Dictionary,spec: Array) -> Variant:
	var bonus: Dictionary=row.get("bonus",{})
	if spec.is_empty() or not direct(row) or str(row.get("unit",{}).get("Name",""))!=spec[1] or not integer(bonus.get("Value")) or int(bonus.Value)<=0:return null
	if spec[1]=="Value":return int(bonus.Value)
	var display: Array[Dictionary]=SOURCE.related("UIUnit","UnitID",int(row.get("unit",{}).get("ID",-1)))
	if display.size()!=1 or not integer(display[0].get("Denominator")) or int(display[0].Denominator)<=0:return null
	var denominator: int=int(display[0].Denominator)
	return int(bonus.Value)/denominator if int(bonus.Value)%denominator==0 else float(bonus.Value)/float(denominator)

## CON/WIS/CHA percent on equipment (로웬델의 망토 #335782/#335792: STR/CON/
## WIS/CHA +5% each), read at runtime, not projected: the native_item_templates
## startup model is pinned to the published archive, so these rows stay in the
## baked record's source_unhandled_bonuses and are resolved here from the same
## verified ItemBonus -> Bonus -> BonusType -> Unit/UIUnit rows with the same
## rule as TYPED (direct row, positive value over the UIUnit Denominator).
## world._effective_attribute_uncached adds the sum like STR/DEX/INT percent.
const RUNTIME_TYPED:={"ConstitutionScale":["conPercent","Percentage"],"WisdomScale":["wisPercent","Percentage"],"CharismaScale":["chaPercent","Percentage"]}
static var _runtime_typed_memo: Dictionary={}
static func runtime_typed_value(record: Dictionary,field: String) -> float:
	if record.get("source_m_native_item")!=true or not integer(record.get("source_item_class_id")):return 0.0
	var key: String="%s|%d"%[str(SOURCE.verified_key()),int(record.source_item_class_id)]
	if not _runtime_typed_memo.has(key):
		if _runtime_typed_memo.size()>=256:_runtime_typed_memo.clear()
		_runtime_typed_memo[key]=runtime_typed_fields(FIELDS.field_view(record,"source_unhandled_bonuses",[]))
	return float(_runtime_typed_memo[key].get(field,0.0))
## {field: value} of the RUNTIME_TYPED rows among one record's unhandled links.
static func runtime_typed_fields(links: Variant) -> Dictionary:
	var out: Dictionary={}
	if not links is Array:return out
	for link: Variant in links:
		if not link is Dictionary:continue
		if str(link.get("bonus_type",""))=="ElementalCriticalProbability":
			var crit: float=_runtime_element_crit_row(link)
			if crit>0.0:out["equipment523_element_crit_pct"]=float(out.get("equipment523_element_crit_pct",0.0))+crit
			continue
		var spec: Array=RUNTIME_TYPED.get(str(link.get("bonus_type","")),[])
		if spec.is_empty():continue
		var value: float=_runtime_typed_row(link,spec)
		if value>0.0:out[spec[0]]=float(out.get(spec[0],0.0))+value
	return out
static func _runtime_typed_row(link: Dictionary,spec: Array) -> float:
	if not integer(link.get("item_bonus_id")) or not integer(link.get("bonus_id")):return 0.0
	var row: Dictionary=SOURCE.row("ItemBonus",int(link.item_bonus_id)).duplicate()
	var bonus: Dictionary=SOURCE.row("Bonus",int(link.bonus_id))
	if row.is_empty() or bonus.is_empty() or int(row.get("BonusID",-1))!=int(bonus.get("ID",-2)) or not integer(bonus.get("BonusTypeID")):return 0.0
	var kind: Dictionary=SOURCE.row("BonusType",int(bonus.BonusTypeID))
	if kind.is_empty() or str(kind.get("Name",""))!=str(link.get("bonus_type","")) or not integer(kind.get("UnitID")):return 0.0
	row["bonus"]=bonus;row["bonus_type"]=kind;row["unit"]=SOURCE.row("Unit",int(kind.UnitID))
	var value: Variant=_typed_value(row,spec)
	return float(value) if value!=null else 0.0

## ElementalCriticalProbability on equipment (수령/풍령/지령/화령의 귀걸이 2%,
## 에바/사이하/마프르/파아그리오의 귀걸이 5%): the source targets one element
## (ElementalResistanceType 1-4). TWILIGHT policy (user decision): the element
## is not distinguished, the rows add to the single elemental critical chance
## equipment523_element_crit_pct in percentage points (Value / 10000, the same
## scale as the elemental smith's untargeted row).
static func _runtime_element_crit_row(link: Dictionary) -> float:
	if not integer(link.get("item_bonus_id")) or not integer(link.get("bonus_id")):return 0.0
	var row: Dictionary=SOURCE.row("ItemBonus",int(link.item_bonus_id));var bonus: Dictionary=SOURCE.row("Bonus",int(link.bonus_id))
	if row.get("IsPossession")!=false or int(row.get("BonusID",-1))!=int(bonus.get("ID",-2)) or not integer(bonus.get("BonusTypeID")) or not integer(bonus.get("Value")) or int(bonus.Value)<=0:return 0.0
	var kind: Dictionary=SOURCE.row("BonusType",int(bonus.BonusTypeID))
	if kind.get("Name")!="ElementalCriticalProbability" or not integer(kind.get("UnitID")) or SOURCE.row("Unit",int(kind.UnitID)).get("Name")!="Percentage":return 0.0
	if SOURCE.row("BonusApplicationType",int(bonus.get("BonusApplicationTypeID",-1))).get("Name")!="ElementalResistanceType":return 0.0
	if not ELEMENT_CHANNELS.has(str(SOURCE.row("ElementalType",int(bonus.get("BonusApplicationTargetID",-1))).get("Name",""))):return 0.0
	return float(bonus.Value)/10000.0

## TargetDamageBonus on equipment (드래곤 슬레이어 #127793 / (각인) #129653:
## +40 against NpcGroup 11063 "드래곤"): BonusApplicationType NpcGroup, unit
## Value, the same {NpcClassID: amount} shape (ServerLimitSetID 0 members) as
## the card owner's source_card_npc_group_damage that world._deal_damage adds
## per hit. Read at runtime from the record's unhandled rows like RUNTIME_TYPED.
static var _runtime_npc_damage_memo: Dictionary={}
static func runtime_npc_group_damage(record: Dictionary) -> Dictionary:
	if record.get("source_m_native_item")!=true or not integer(record.get("source_item_class_id")):return {}
	var key: String="%s|%d"%[str(SOURCE.verified_key()),int(record.source_item_class_id)]
	if not _runtime_npc_damage_memo.has(key):
		if _runtime_npc_damage_memo.size()>=256:_runtime_npc_damage_memo.clear()
		_runtime_npc_damage_memo[key]=npc_group_damage_from(FIELDS.field_view(record,"source_unhandled_bonuses",[]))
	return _runtime_npc_damage_memo[key]
static func npc_group_damage_from(links: Variant) -> Dictionary:
	var out: Dictionary={}
	if not links is Array:return out
	for link: Variant in links:
		if not link is Dictionary or str(link.get("bonus_type",""))!="TargetDamageBonus" or not integer(link.get("item_bonus_id")) or not integer(link.get("bonus_id")):continue
		var row: Dictionary=SOURCE.row("ItemBonus",int(link.item_bonus_id));var bonus: Dictionary=SOURCE.row("Bonus",int(link.bonus_id))
		if row.get("IsPossession")!=false or int(row.get("BonusID",-1))!=int(bonus.get("ID",-2)) or not integer(bonus.get("BonusTypeID")) or not integer(bonus.get("Value")) or int(bonus.Value)<=0:continue
		var kind: Dictionary=SOURCE.row("BonusType",int(bonus.BonusTypeID))
		if kind.get("Name")!="TargetDamageBonus" or not integer(kind.get("UnitID")) or SOURCE.row("Unit",int(kind.UnitID)).get("Name")!="Value":continue
		if SOURCE.row("BonusApplicationType",int(bonus.get("BonusApplicationTypeID",-1))).get("Name")!="NpcGroup" or not integer(bonus.get("BonusApplicationTargetID")):continue
		for member: Dictionary in SOURCE.related("NpcClassForNpcGroup","NpcGroupID",int(bonus.BonusApplicationTargetID)):
			var npc_id: int=int(member.get("NpcClassID",0))
			if npc_id>0 and int(member.get("ServerLimitSetID",-1))==0:out[npc_id]=int(out.get(npc_id,0))+int(bonus.Value)
	return out

## ElementalResistance / ElementalDamage on equipment: BonusApplicationType 3
## "ElementalResistanceType" with an ElementalType ID as target. Channel names
## are the ones the NPC spell path already uses for ElementalType.Name
## (Fire/Water/Air/Earth -> fire/water/wind/earth); target 5 "All" = those four.
## Resistance is Percentage over its UIUnit Denominator (500000 -> 50, the
## existing element_resist_<channel> percent read by _player_element_resistance,
## the same scale as the set-effect owner); damage is a Value read as the
## enchantment's source_elemental_flat_<channel> by _source_elemental_flat_damage.
const ELEMENT_CHANNELS={"Fire":"fire","Water":"water","Air":"wind","Earth":"earth"}
static func elemental_fields(row: Dictionary) -> Dictionary:
	var bonus: Dictionary=row.get("bonus",{});var name_value: String=str(row.get("bonus_type",{}).get("Name",""))
	if name_value not in ["ElementalResistance","ElementalDamage"] or row.get("IsPossession")!=false or not integer(bonus.get("Value")) or int(bonus.Value)<=0 or not integer(bonus.get("BonusApplicationTypeID")) or not integer(bonus.get("BonusApplicationTargetID")):return {}
	if str(SOURCE.row("BonusApplicationType",int(bonus.BonusApplicationTypeID)).get("Name",""))!="ElementalResistanceType":return {}
	var element: String=str(SOURCE.row("ElementalType",int(bonus.BonusApplicationTargetID)).get("Name",""))
	var channels: Array=ELEMENT_CHANNELS.values() if element=="All" and name_value=="ElementalResistance" else ([ELEMENT_CHANNELS[element]] if ELEMENT_CHANNELS.has(element) else [])
	if channels.is_empty():return {}
	var amount: Variant=int(bonus.Value)
	if name_value=="ElementalResistance":
		var display: Array[Dictionary]=SOURCE.related("UIUnit","UnitID",int(row.get("unit",{}).get("ID",-1)))
		if str(row.get("unit",{}).get("Name",""))!="Percentage" or display.size()!=1 or not integer(display[0].get("Denominator")) or int(display[0].Denominator)<=0:return {}
		amount=int(bonus.Value)/int(display[0].Denominator) if int(bonus.Value)%int(display[0].Denominator)==0 else float(bonus.Value)/float(display[0].Denominator)
	elif str(row.get("unit",{}).get("Name",""))!="Value":return {}
	var out: Dictionary={}
	for channel: String in channels:out[("element_resist_" if name_value=="ElementalResistance" else "source_elemental_flat_")+channel]=amount
	return {"fields":out,"element":element}

## Equipment CarryPlus in host weight points: Value / UIUnit Denominator of
## its unit (Weight = 100); 0 when the row is not a whole, positive, direct one.
## Original ItemAdditionalWeaponTypeBonus (ID, ItemClassID, WeaponTypeID,
## BonusID): an item's extra bonuses that apply only while the worn weapon is
## of that WeaponTypeID. Read at runtime (not baked) into the same record
## fields and scale as the item's own ItemBonus rows: status rows, TYPED,
## then FLAT Value rows. {} without the original or without a matching row.
static func weapon_type_bonus_fields(item_class_id: int, weapon_type_id: int) -> Dictionary:
	var out: Dictionary={}
	if item_class_id<=0 or weapon_type_id<=0 or SOURCE.not_installed():return out
	for link: Dictionary in SOURCE.related("ItemAdditionalWeaponTypeBonus","ItemClassID",item_class_id):
		if not integer(link.get("WeaponTypeID")) or int(link.WeaponTypeID)!=weapon_type_id or not integer(link.get("BonusID")):continue
		if not SOURCE.declared_exclusion("ItemAdditionalWeaponTypeBonus",link).is_empty():continue
		var bonus: Dictionary=SOURCE.row("Bonus",int(link.BonusID))
		if bonus.is_empty() or not SOURCE.declared_exclusion("Bonus",bonus).is_empty() or not integer(bonus.get("BonusTypeID")):continue
		var kind: Dictionary=SOURCE.row("BonusType",int(bonus.BonusTypeID))
		if not integer(kind.get("UnitID")):continue
		var row: Dictionary={"IsPossession":false,"bonus":bonus,"bonus_type":kind,"unit":SOURCE.row("Unit",int(kind.UnitID))}
		var name_value: String=str(kind.get("Name",""));var unit: String=str(row.unit.get("Name",""))
		if STATUS_BONUS.has(name_value) and unit=="Percentage":
			var status: Dictionary=status_field(row)
			if not status.is_empty():out[status.field]=int(out.get(status.field,0))+int(status.value)
			continue
		if not direct(row) or not integer(bonus.get("Value")):continue
		if TYPED.has(name_value) and not FLAT.has(name_value):
			var typed: Variant=typed_value(row)
			if typed!=null:out[TYPED[name_value][0]]=out.get(TYPED[name_value][0],0)+typed
		elif unit=="Value" and FLAT.has(name_value):
			out[FLAT[name_value]]=int(out.get(FLAT[name_value],0))+int(bonus.Value)
	return out

static func carry_bonus(row: Dictionary) -> int:
	var bonus: Dictionary=row.get("bonus",{})
	if not direct(row) or not integer(bonus.get("Value")) or int(bonus.Value)<=0:return 0
	var display: Array[Dictionary]=SOURCE.related("UIUnit","UnitID",int(row.get("unit",{}).get("ID",-1)))
	if display.size()!=1 or not integer(display[0].get("Denominator")) or int(display[0].Denominator)<=0 or int(bonus.Value)%int(display[0].Denominator)!=0:return 0
	return int(bonus.Value)/int(display[0].Denominator)

static func direct(row: Dictionary) -> bool:
	return row.get("IsPossession")==false and row.get("bonus",{}).get("BonusApplicationTypeID")==0 and row.get("bonus",{}).get("BonusApplicationTargetID")==0
static func values(rows: Array,names: Array) -> Dictionary:
	var result: Dictionary={}
	for row: Dictionary in rows:
		var name_value: String=str(row.get("bonus_type",{}).get("Name",""))
		if name_value not in names or not direct(row) or row.get("unit",{}).get("Name")!="Value" or not integer(row.get("bonus",{}).get("Value")):continue
		if not result.has(name_value):result[name_value]=[]
		result[name_value].append(int(row.bonus.Value))
	return result
static func formula(rows: Array,names: Array) -> Dictionary:
	var grouped: Dictionary=values(rows,names);var result: Dictionary={}
	for name_value: String in grouped:
		if grouped[name_value].size()!=1:return {}
		result[name_value]=int(grouped[name_value][0])
	if result.is_empty():return {}
	var base: int=int(result.get(names[0],0));var count: int=int(result.get(names[1],0));var sides: int=int(result.get(names[2],0))
	if base<0 or count<0 or count>1000 or sides<0 or sides>1000000 or (count>0)!=(sides>0) or base+count*sides<=0 or base>9007199254740991-count*sides:return {}
	return result
static func consume_metadata(rows: Array,raw: Dictionary,category: Dictionary,permitted: Dictionary={},require_delay: bool=true) -> Dictionary:
	var reasons: Array=[];var grouped: Dictionary={}
	var units: Dictionary={"MPRestoration":"Value","MPRestorationDiceNumber":"Value","MPRestorationDiceSpotCount":"Value","ItemConsumeDelay":"MilliSeconds","ItemConsumeEffectSpriteID":"SpriteID"}
	if not permitted.is_empty():units=permitted.duplicate(true)
	if category.get("IsConsumable")!=true:reasons.append("source_category_not_consumable")
	if raw.get("TargettingTypeID")!=1:reasons.append("unsupported_targetting_type")
	if not str(raw.get("ServiceRegionCode","")).is_empty():reasons.append("source_service_region_context_required")
	for row: Dictionary in rows:
		var name_value: String=str(row.get("bonus_type",{}).get("Name",""))
		# Item lifetime: record() projects DeleteTime to source_delete_time_raw
		# and use eligibility refuses the item once it is reached (the client's
		# expiry). Only a lifetime that cannot be resolved still blocks use.
		if name_value=="DeleteTime":
			if delete_time_stamp(row)<=0:reasons.append("source_item_lifetime_unresolved")
			continue
		# The game has no lifetime extension, so this flag only forbids one.
		if name_value=="CannotExtendDeleteTime":
			if not direct(row) or row.get("unit",{}).get("Name")!="TrueFalse" or whole(row.get("bonus",{}).get("Value")) not in [0,1]:reasons.append("unsupported_item_bonus_unit_or_value:"+name_value)
			continue
		if not direct(row):reasons.append("conditional_or_possession_item_bonus:"+name_value);continue
		if not units.has(name_value):reasons.append("source_item_lifetime_unresolved" if name_value=="DeleteTime" else "source_infinite_amount_not_supported" if name_value=="InfiniteAmount" else "unsupported_item_bonus:"+name_value);continue
		if row.get("unit",{}).get("Name")!=units[name_value] or not integer(row.get("bonus",{}).get("Value")):reasons.append("unsupported_item_bonus_unit_or_value:"+name_value);continue
		if not grouped.has(name_value):grouped[name_value]=[]
		grouped[name_value].append(int(row.bonus.Value))
	if grouped.get("ItemConsumeDelay",[]).size()>1 or (require_delay and grouped.get("ItemConsumeDelay",[]).is_empty()):reasons.append("missing_or_ambiguous_consume_delay")
	elif not grouped.get("ItemConsumeDelay",[]).is_empty() and int(grouped.ItemConsumeDelay[0])<0:reasons.append("invalid_consume_delay")
	if grouped.get("ItemConsumeEffectSpriteID",[]).size()>1:reasons.append("ambiguous_consume_sprite")
	return {"targetting_type_id":raw.get("TargettingTypeID"),"can_use_when_invisible":raw.get("CanUseWhenInvisible"),"consume_delay_ms":grouped.get("ItemConsumeDelay",[null])[0],"consume_effect_sprite_id":grouped.get("ItemConsumeEffectSpriteID",[0])[0],"blocked_reasons":reasons}

## The original witch mana potion family has a 1-second consume cue and
## a separate item-class reuse interval. Both exact Korean stories specify
## instantaneous 1000 MP and a 30-minute wait. No other interval is inferred.
static func documented_mana_reuse(raw: Dictionary, category: Dictionary, rows: Array, mp: Dictionary) -> int:
	if whole(raw.get("ID")) not in [2501,183493] or category.get("Name")!="Potion" or mp!={"MPRestoration":1000}:return 0
	var story: String=label(raw.get("StoryDescID")).replace("\r","").strip_edges()
	if story!="MP1000을 즉시 회복\n(재사용 시간 30분)":return 0
	var count: int=0
	for item: Dictionary in rows:
		if item.get("bonus_type",{}).get("Name")!="ClassUsageInterval":continue
		if not direct(item) or item.get("unit",{}).get("Name")!="Seconds" or whole(item.get("bonus",{}).get("Value"))!=1800:return 0
		count+=1
	return 1800 if count==1 else 0

static func date_value(raw: Dictionary) -> int:
	for field: String in ["Year","Month","Day","Hour","Minute"]:
		if not integer(raw.get(field)):return 0
	var text: String="%04d-%02d-%02dT%02d:%02d:00" % [int(raw.Year),int(raw.Month),int(raw.Day),int(raw.Hour),int(raw.Minute)]
	if int(raw.Year)<1 or int(raw.Year)>9999 or int(raw.Month)<1 or int(raw.Month)>12 or int(raw.Day)<1 or int(raw.Day)>31 or int(raw.Hour)<0 or int(raw.Hour)>23 or int(raw.Minute)<0 or int(raw.Minute)>59:return 0
	var stamp: int=Time.get_unix_time_from_datetime_string(text)
	if Time.get_datetime_string_from_unix_time(stamp)!=text:return 0
	return int("%04d%02d%02d%02d%02d" % [int(raw.Year),int(raw.Month),int(raw.Day),int(raw.Hour),int(raw.Minute)])

## A DeleteTime bonus as the local yyyymmddhhmm deadline the client applies,
## or 0 when its representation is not resolved: either a DateTimes_Korean
## reference (BonusApplicationTypeID 298, Value 0) or a direct yyyymmddhh value.
static func delete_time_stamp(row: Dictionary) -> int:
	if row.get("bonus_type",{}).get("Name")!="DeleteTime" or row.get("IsPossession")!=false or row.get("unit",{}).get("Name")!="Time":return 0
	var bonus: Dictionary=row.get("bonus",{})
	if bonus.get("BonusApplicationTypeID")==298 and bonus.get("Value")==0 and integer(bonus.get("BonusApplicationTargetID")):
		return date_value(SOURCE.row("DateTimes_Korean",int(bonus.BonusApplicationTargetID)))
	if direct(row) and integer(bonus.get("Value")) and str(int(bonus.Value)).length()==10:
		var encoded: String=str(int(bonus.Value))
		return date_value({"Year":int(encoded.substr(0,4)),"Month":int(encoded.substr(4,2)),"Day":int(encoded.substr(6,2)),"Hour":int(encoded.substr(8,2)),"Minute":0})
	return 0

static func record(definition: Dictionary) -> Dictionary:
	var raw: Dictionary=definition.get("original_item",{});var category: Dictionary=definition.get("category",{});var grade: Dictionary=definition.get("grade",{})
	if SOURCE.identity().is_empty() or raw.is_empty() or raw.get("TestItem")!=false or definition.get("source_input_identity")!=SOURCE.identity() or SOURCE.row("ItemClass",int(raw.get("ID",0)))!=raw or category.is_empty() or grade.is_empty() or definition.get("excluded",false):return {}
	var item_id: int=int(raw.ID);var display: String=label(raw.get("IdentifiedDescID"))
	if display.is_empty():display=label(raw.get("DescID"))
	var grade_label: String=label(grade.get("DescID"))
	if display.is_empty() or grade_label.is_empty():return {}
	var equips: Array=definition.get("equip_rows",[]);var classes: Array=definition.get("class_rows",[]);var rows: Array=definition.get("item_bonus",[])
	if definition.get("source_reference",{}).get("ok")!=true:return {}
	for row: Dictionary in rows:
		if not row.get("bonus_type",{}).get("Name") is String or not row.get("unit",{}).get("Name") is String or not integer(row.get("ID")) or not integer(row.get("bonus",{}).get("ID")):return {}
	var slot_names: Array=[];var slot_ids: Array=[];var mapped: Dictionary={};var bad_slot: bool=false
	for equip: Dictionary in equips:
		var name_value: String=str(equip.get("equip_slot",{}).get("Name",""))
		slot_names.append(name_value);slot_ids.append(equip.get("EquipSlotID"))
		if not SLOT_MAP.has(name_value) or (name_value=="DominationStone" and equip.get("EquipSlotID")!=293):bad_slot=true
		else:mapped[SLOT_MAP[name_value]]=true
	var equipment: bool=not equips.is_empty() and mapped.size()==1 and not bad_slot
	var slot: String=str(mapped.keys()[0]) if equipment else "material"
	if equips.is_empty():
		if category.get("Name")=="Currency":slot="currency"
		elif category.get("Name")=="Potion" or category.get("IsConsumable")==true:slot="consumable"
	var class_ids: Array=[];var class_names: Array=[];var unresolved_classes: Array=[]
	for entry: Dictionary in classes:
		class_ids.append(entry.get("ClassID"));var source_class_label: String=label(entry.get("class",{}).get("DescID"));class_names.append(source_class_label)
		if source_class_label.is_empty():unresolved_classes.append(entry.get("ClassID"))
	var out: Dictionary={"name":display+" · 원본#"+str(item_id),"source_display_name":display,"source":"lineagem_patch523","source_snapshot":"patch523","source_item_class_id":item_id,"sourceId":"m523:item:"+str(item_id),"sourceUrl":"","source_m_native_item":true,"source_bless_raw":1,"grade":grade_label,"source_grade_id":grade.ID,"slot":slot,"type":label(category.get("DescID")),"source_category_id":category.ID,"source_category_name":category.Name,"source_test_item":false,"source_is_trash":raw.get("IsTrash",false),"source_label_status":"source_descriptor","source_category_is_activatable":category.get("IsActivatable",false),"source_is_stackable":category.get("IsStackable",false),"source_is_consumable":category.get("IsConsumable",false),"source_weight":raw.get("Weight",0),"source_weight_unit":"unverified_source_units","source_equip_slots":slot_names,"source_equip_slot_ids":slot_ids,"source_equipment_status":"mapped" if equipment else "unsupported_source_slot" if bad_slot else "ambiguous_source_equip_slots" if not equips.is_empty() else "no_source_equip_slot","source_class_ids":class_ids,"source_class_names":class_names,"source_unresolved_class_ids":unresolved_classes,"source_definition_archive":SOURCE.identity(),"source_projection":"current523_original_typed_game_dto_v1","source_original_item":raw.duplicate(true)}
	out["source_icon_id"]=raw.get("IconID",0)
	out["source_sprite_id"]=raw.get("SpriteID",0)
	out["source_sprite_animation_id"]=raw.get("SpriteAnimationID",0)
	out["source_image_status"]="current_original_image_owner_not_observed"
	if str(out.type).is_empty():out.type=category.Name
	if equipment:
		var slot_label: String=label(equips[0].equip_slot.get("DescID"))
		if not slot_label.is_empty():out.type=slot_label
	for suffix: String in ["min","max"]:
		out["source_level_limit_"+suffix]=raw.get("LevelLimit"+suffix.capitalize(),0)
		out["source_max_level_limit_"+suffix]=raw.get("MaxLevelLimit"+suffix.capitalize(),0)
	for key: String in ["Tradable","Storable","Droppable","Deletable"]:
		out[key.to_lower()]=raw.get("Is"+key,false);out["source_is_"+key.to_lower()]=raw.get("Is"+key,false)
	var pending_conditions: Array=[]
	if not str(raw.get("ServiceRegionCode","")).is_empty():pending_conditions.append("source_service_region_context_required")
	for field: String in ["ServerLimitSetID","ServerLimitsetID"]:
		if raw.has(field) and (not integer(raw[field]) or int(raw[field])!=0):pending_conditions.append("source_item_server_context_required")
	for pair: Array in [["StartDateTimeID","source_start_time_raw"],["EndDateTimeID","source_end_time_raw"]]:
		if not raw.has(pair[0]) or raw[pair[0]]==0:continue
		var stamp: int=date_value(SOURCE.row("DateTimes_Korean",int(raw[pair[0]]))) if integer(raw[pair[0]]) else 0
		if stamp<=0:pending_conditions.append("source_item_date_reference_unresolved")
		else:out[pair[1]]=stamp
	var deadlines: Array=[];var delete_unknown: bool=false
	for row: Dictionary in rows:
		if row.bonus_type.Name!="DeleteTime":continue
		var stamp: int=delete_time_stamp(row)
		if stamp<=0:delete_unknown=true
		else:deadlines.append(stamp)
	if delete_unknown:out["source_delete_time_unresolved"]=true
	elif not deadlines.is_empty():deadlines.sort();out["source_delete_time_raw"]=deadlines[0]
	for row: Dictionary in rows:
		if row.bonus_type.Name=="CannotExtendDeleteTime" and direct(row) and row.unit.Name=="TrueFalse" and whole(row.bonus.get("Value"))==1:out["source_cannot_extend_delete_time"]=true
	out["source_condition_pending"]=pending_conditions
	var handled: Dictionary={};var applied: Array=[];var unknown: Array=[]
	var has_mana: bool=false
	var has_buff: bool=false
	var has_card: bool=false
	var has_bag: bool=false
	var has_selection: bool=false
	for index: int in range(rows.size()):
		var row: Dictionary=rows[index];var name_value: String=str(row.get("bonus_type",{}).get("Name",""));var unit: String=str(row.get("unit",{}).get("Name",""));var amount: Variant=row.get("bonus",{}).get("Value")
		match name_value:
			"BuffClassID": has_buff=true
			"BuffCardID": has_card=true
			"LuckyBagClassID": has_bag=true
			"SelectRewardClassID": has_selection=true
			"MPRestoration", "MPRestorationDiceNumber", "MPRestorationDiceSpotCount": has_mana=true
		if equipment and name_value in STATUS_BONUS and unit=="Percentage":
			var status: Dictionary=status_field(row)
			if not status.is_empty():
				out[status.field]=int(out.get(status.field,0))+int(status.value);handled[index]=true;applied.append({"item_bonus_id":row.ID,"bonus_id":row.bonus.ID,"field":status.field,"value":status.value,"source_special_resistance_type":status.type,"source_denominator":status.denominator})
			continue
		if equipment and name_value in ["ElementalResistance","ElementalDamage"]:
			var elemental: Dictionary=elemental_fields(row)
			if elemental.is_empty():continue
			for field: String in elemental.fields:
				out[field]=out.get(field,0)+elemental.fields[field]
				applied.append({"item_bonus_id":row.ID,"bonus_id":row.bonus.ID,"field":field,"value":elemental.fields[field],"source_elemental_type":elemental.element})
			handled[index]=true
			continue
		if not direct(row) or not integer(amount):continue
		if equipment and TYPED.has(name_value) and not FLAT.has(name_value):
			var typed: Variant=typed_value(row)
			if typed==null:continue
			var typed_field: String=TYPED[name_value][0]
			out[typed_field]=out.get(typed_field,0)+typed;handled[index]=true;applied.append({"item_bonus_id":row.ID,"bonus_id":row.bonus.ID,"field":typed_field,"value":typed})
		elif equipment and unit=="Value" and FLAT.has(name_value):
			var field: String=FLAT[name_value];out[field]=int(out.get(field,0))+int(amount);handled[index]=true;applied.append({"item_bonus_id":row.ID,"bonus_id":row.bonus.ID,"field":field,"value":amount})
		elif equipment and unit=="Percentage" and name_value in ["MoveSpeedBonus","AttackSpeedBonus","HPPotionIncreasePercent","ExperienceAdditionPercent"]:
			var field: String={"MoveSpeedBonus":"speed","AttackSpeedBonus":"attackSpeed","HPPotionIncreasePercent":"potionHealPct","ExperienceAdditionPercent":"xp"}[name_value]
			if name_value=="ExperienceAdditionPercent":
				var ui: Array[Dictionary]=SOURCE.related("UIUnit","UnitID",int(row.unit.ID))
				if ui.size()!=1 or ui[0].get("Denominator")!=10000:continue
			var denominator: int=1000000 if name_value in ["MoveSpeedBonus","ExperienceAdditionPercent"] else 10000
			out[field]=float(out.get(field,1.0 if field=="speed" else 0.0))+float(amount)/denominator;handled[index]=true;applied.append({"item_bonus_id":row.ID,"bonus_id":row.bonus.ID,"field":field,"value":float(amount)/denominator,"source_denominator":denominator})
		elif equipment and name_value=="CarryPlus" and unit=="Weight":
			# BonusType CarryPlus (unit Weight) shown over its UIUnit Denominator
			# (100): 50000 -> "무게 보너스+500" in the original item text. Same
			# weightBonus field and rule as cards/collections/enchantment.
			var weight: int=carry_bonus(row)
			if weight<=0:continue
			out["weightBonus"]=int(out.get("weightBonus",0))+weight;handled[index]=true;applied.append({"item_bonus_id":row.ID,"bonus_id":row.bonus.ID,"field":"weightBonus","value":weight,"source_denominator":int(amount)/weight})
		elif equipment and name_value in ["IsTwoHanded","CanEquipWithTwoHanded"] and unit=="TrueFalse" and int(amount) in [0,1]:
			var field: String="source_is_two_handed" if name_value=="IsTwoHanded" else "source_can_equip_with_two_handed"
			if out.has(field) and out[field]!=bool(amount):return {}
			out[field]=bool(amount);handled[index]=true
		elif equipment and slot=="weapon" and name_value=="WeaponType" and unit=="WeaponTypeID":
			var weapon: Dictionary=SOURCE.row("WeaponType",int(amount));var weapon_label: String=label(weapon.get("DescID"))
			if weapon.is_empty() or weapon_label.is_empty():continue
			if out.has("source_weapon_type_id") and out.source_weapon_type_id!=weapon.ID:return {}
			out.type=weapon_label;out["source_weapon_type_id"]=weapon.ID;out["source_weapon_type_name"]=weapon.Name;handled[index]=true
		elif equipment and name_value=="EquipGroupID" and unit=="EquipGroupID" and int(amount)>0:
			# Duplication group read with EquipSlotConfig on equip (current523_equip_group_limit).
			if not out.has("source_equip_group_ids"):out["source_equip_group_ids"]=[]
			out.source_equip_group_ids.append(int(amount));handled[index]=true;applied.append({"item_bonus_id":row.ID,"bonus_id":row.bonus.ID,"field":"source_equip_group_ids","value":int(amount)})
		elif name_value=="EnchantBonusGroupID" and unit=="EnchantBonusGroupID":
			if not out.has("source_enchant_group_ids"):out["source_enchant_group_ids"]=[]
			out.source_enchant_group_ids.append(int(amount))
	var hp: Dictionary=formula(rows,HP) if category.Name=="Potion" else {}
	if slot=="consumable" and not hp.is_empty():
		hp["kind"]="source_hp_dice";hp["routing_policy"]="heal_is_base_or_positive_indicator_not_expected_value";out["heal_spec"]=hp;out["heal"]=maxi(1,int(hp.get("HPRestoration",0)))
		for index: int in range(rows.size()):
			if rows[index].bonus_type.Name in HP and direct(rows[index]) and rows[index].unit.Name=="Value":handled[index]=true
	var mp: Dictionary=formula(rows,MP) if has_mana else {}
	if not mp.is_empty():
		var full_reuse: int=documented_mana_reuse(raw,category,rows,mp)
		var spec: Dictionary=consume_metadata(rows,raw,category)
		if full_reuse>0:
			spec.blocked_reasons.erase("unsupported_item_bonus:ClassUsageInterval")
			spec["reuse_delay_seconds"]=full_reuse
		spec.merge(mp);spec["kind"]="source_mp_dice";spec["source_snapshot"]="patch523";spec["source_item_class_id"]=item_id;spec["base"]=int(mp.get("MPRestoration",0));spec["dice_number"]=int(mp.get("MPRestorationDiceNumber",0));spec["dice_spot_count"]=int(mp.get("MPRestorationDiceSpotCount",0));spec["source_item_bonus_ids"]=[]
		for row: Dictionary in rows:spec.source_item_bonus_ids.append(row.ID)
		spec["item_requirements"]={"targetting_type_id":raw.get("TargettingTypeID"),"service_region_code":raw.get("ServiceRegionCode",""),"can_use_when_invisible":raw.get("CanUseWhenInvisible",false)}
		spec["activation_status"]="unrestricted" if spec.blocked_reasons.is_empty() else "blocked";out["source_use_spec"]=spec
		if spec.blocked_reasons.is_empty():
			for index: int in range(rows.size()):handled[index]=true
	var timed: Dictionary=timed_buff(definition, true) if has_buff else {}
	if not timed.is_empty():
		out["source_use_spec"]=timed
		if timed.get("activation_status")=="unrestricted":
			for index: int in range(rows.size()):handled[index]=true
	var bag: Dictionary=reward_bag(definition,false) if has_bag else {}
	if bag.is_empty() and category.get("Name") == "LuckyBag":
		bag = described_event_box(definition)
	if not bag.is_empty():
		out["source_use_spec"]=bag
		if bag.get("activation_status")=="unrestricted":
			for index: int in range(rows.size()):handled[index]=true
	var skill_book: Dictionary=source_skill_book(definition) if has_card else {}
	if not skill_book.is_empty():
		out["source_use_spec"]=skill_book
		if skill_book.get("activation_status")=="unrestricted":
			for index: int in range(rows.size()):handled[index]=true
	var selection: Dictionary=selectable_reward(definition) if has_selection else {}
	if selection.is_empty() and category.get("Name")=="ComplexReward":
		selection=complex_card_selection(definition) if COMPLEX_CARD_BOXES.has(item_id) else complex_selectable_reward(definition)
	if not selection.is_empty():
		out["source_use_spec"]=selection
		if selection.get("activation_status")=="unrestricted":
			for index: int in range(rows.size()):handled[index]=true
	var fixed_card: Dictionary=source_fixed_card(definition) if has_card else {}
	if not fixed_card.is_empty():
		out["source_use_spec"]=fixed_card
		if fixed_card.get("activation_status")=="unrestricted":
			for index: int in range(rows.size()):handled[index]=true
	var bless_scroll: Dictionary=source_bless_scroll(definition)
	if not bless_scroll.is_empty():
		out["source_use_spec"]=bless_scroll
		if bless_scroll.get("activation_status")=="unrestricted":
			for index: int in range(rows.size()):handled[index]=true
	if category.get("Name")=="IntangibleItemRecharger":
		var bless_points: Dictionary=source_bless_points(definition,label(raw.get("StoryDescID"))+"\n"+label(raw.get("DescID")))
		if not bless_points.is_empty():
			out["source_use_spec"]=bless_points
			if bless_points.get("activation_status")=="unrestricted":
				for index: int in range(rows.size()):handled[index]=true
	var horn: Dictionary=source_clan_horn(definition)
	if not horn.is_empty():
		out["source_use_spec"]=horn
		if horn.get("activation_status")=="unrestricted":
			for index: int in range(rows.size()):handled[index]=true
	var time_recharge: Dictionary=source_time_recharge(definition)
	if not time_recharge.is_empty():
		out["source_use_spec"]=time_recharge
		if time_recharge.get("activation_status")=="unrestricted":
			for index: int in range(rows.size()):handled[index]=true
	var mastery: Dictionary=source_mastery_points(definition)
	if not mastery.is_empty():
		out["source_use_spec"]=mastery
		if mastery.get("activation_status")=="unrestricted":
			for index: int in range(rows.size()):handled[index]=true
	for index: int in range(rows.size()):
		if handled.has(index):continue
		var row: Dictionary=rows[index]
		unknown.append({"item_bonus_id":row.ID,"bonus_id":row.bonus.ID,"bonus_type":row.bonus_type.Name,"reason":"current_original_positive_or_conditional_effect_owner_required"})
	out["source_mapped_bonuses"]=applied;out["source_unhandled_bonuses"]=unknown;out["source_unhandled_bonus_ids"]=[]
	for row: Dictionary in unknown:out.source_unhandled_bonus_ids.append(row.bonus_id)
	out["source_effect_status"]="partial" if not unknown.is_empty() or (slot=="consumable" and not out.has("heal_spec") and not out.has("source_use_spec")) or not unresolved_classes.is_empty() or bad_slot else "represented_source_fields"
	out["source_effect_scope"]="existing_flat_equipment_hp_mp_finite_buff_original_bag_selection_and_book_learning_projection; other_typed_effects_preserved_pending"
	if slot=="consumable" and not out.has("source_use_spec") and not out.has("heal_spec"):out["source_use_spec"]={"kind":"current_source_effect_pending","activation_status":"blocked","blocked_reasons":["current_typed_effect_owner_required"]}
	out["source_catalog_eligible"]=true;out["source_acquisition_policy"]="verified_supplier_only_no_fabricated_supply"
	# Every native record names the same archive; one shared instance instead
	# of ~30,000 copies (records are replaced, never edited in place).
	out["source_definition_archive"]=_archive_identity()
	# source_entities (full original entity graphs) are read only by the
	# original selection claim. Lucky bags are drawn from their rewards and
	# never read their entity graphs, so bags do not keep a copy of them.
	var use_spec: Variant=out.get("source_use_spec")
	if use_spec is Dictionary and use_spec.get("kind") in ["guaranteed_bag","source_weighted_bag","mixed_rewards_bag"]:use_spec.erase("source_entities")
	return out

static var _identity_cache: Dictionary={}
static func _archive_identity() -> Dictionary:
	var current: Dictionary=_inputs().identity()
	if _identity_cache!=current:_identity_cache=current
	return _identity_cache

const BAKE=preload("res://scripts/resources/current523_bake_cache.gd")
const FIELDS=preload("res://scripts/loot/current523_native_fields.gd")
const TEMPLATE_BAKE:="native_item_templates"
const TEMPLATE_SCHEMA:="twilight.current523.native-item-templates.v3"

## The verified original as register() reads it. Production always uses this
## default (SOURCE); standalone tests substitute synthetic rows here.
class RegisterInputs extends RefCounted:
	func identity() -> Dictionary: return SOURCE.identity()
	func verified_key() -> String: return SOURCE.verified_key()
	func row_count(table: String) -> int: return SOURCE.row_count(table)
	func row_at(table: String,index: int) -> Dictionary: return SOURCE.row_at(table,index)
	func declared_exclusion(table: String,row: Dictionary) -> Dictionary: return SOURCE.declared_exclusion(table,row)
static var register_inputs: RegisterInputs=null
static var _default_inputs: RegisterInputs=null
static func _inputs() -> RegisterInputs:
	if register_inputs!=null:return register_inputs
	if _default_inputs==null:_default_inputs=RegisterInputs.new()
	return _default_inputs

## Test-only fault injection for the template writer (never set in
## production): "create", "write:<n>" (the n-th record write fails),
## "finish" (index/close fails), "commit" (publish fails), "reopen" (the
## committed file does not reopen).
static var template_fault: String=""

## Narrow producer key (current523_bake_producers.gd "native_item_templates"):
## the verified original, the template schema and the bytes of exactly the
## scripts/data the projection reads. An unrelated code change in an OTA keeps
## the templates; when the inputs cannot be established it is the global key.
static func _template_key() -> String:
	var original: String = _inputs().verified_key()
	if original.is_empty(): return ""
	return BAKE.producer_key(TEMPLATE_BAKE, TEMPLATE_BAKE, TEMPLATE_SCHEMA, original)

## Identity of the template *contents* for consumers that bake from them
## (equipment rules): the SHA-256 of the committed template file, recorded in
## its bake meta and re-verified on every open. _template_key() holds the
## global code key, so after any game update the templates are rebuilt; when
## the rebuilt file has the same bytes, its consumers keep their bakes
## (2026-11-17 Twm diag: an unrelated one-line update rebuilt the equipment
## rules, ~30 s on PC, ~60 s on the phone). Without a committed file this is
## the code key, as before.
static func template_content_key() -> String:
	var key: String=_template_key()
	if key.is_empty():return ""
	var meta: Variant=BAKE._meta_checked(TEMPLATE_BAKE,key)
	var digest: String=str(meta.get("sha256","")) if meta is Dictionary else ""
	return "content:"+TEMPLATE_SCHEMA+":"+digest if digest.length()==64 and digest.is_valid_hex_number(false) else key

## Baked native records by ItemClass ID (one var per record, offsets indexed).
class TemplateStore extends RefCounted:
	var file: FileAccess
	var offsets: Dictionary={}
	## One pool for every key and text read back, so ~30,000 decoded records
	## share their strings as the projected records shared their literals.
	var strings: Dictionary={}
	## Interning is for the ~30,000 records registration keeps; later reads
	## (template fields of one item) are short-lived and are not pooled.
	var interning: bool=true
	## The full record (light part + heavy fields, in the original key order).
	func record(id: String) -> Variant:
		if not offsets.has(id):return null
		file.seek(int(offsets[id]))
		var light: Variant=file.get_var()
		var heavy: Variant=file.get_var()
		if not light is Dictionary or not heavy is Dictionary or not heavy.get("keys") is Array or not heavy.get("fields") is Dictionary:return null
		var result: Dictionary={}
		for key: Variant in heavy.keys:
			if (light as Dictionary).has(key):result[key]=light[key]
			elif (heavy.fields as Dictionary).has(key):result[key]=heavy.fields[key]
		return _shared(result) if interning else result
	## Internal equipment serialization path. The normal record() then
	## FIELDS.full() build two full Dictionaries; these immutable rows can be
	## merged in one pass with the same key order and override/copy semantics.
	## A null result requests the unchanged generic full() fallback. This path
	## is used only after registration disables string interning.
	func _expanded_for_binding(id: String, own: Dictionary) -> Variant:
		# A subclass may override record(); never bypass its provider contract.
		if get_script().get_base_script() != null: return null
		if interning or not FIELDS.lazy(own) or not offsets.has(id): return null
		file.seek(int(offsets[id]))
		var light: Variant = file.get_var()
		var heavy: Variant = file.get_var()
		if not light is Dictionary or not heavy is Dictionary or not heavy.get("keys") is Array or not heavy.get("fields") is Dictionary: return null
		var result: Dictionary = {}
		for key: Variant in heavy.keys:
			# Malformed typed-Array keys retain the old path and diagnostics.
			if not (key is String or key is StringName): return null
			if not light.has(key) and not heavy.fields.has(key): continue
			if own.has(key): result[key] = own[key]
			# get_var() owns fresh containers on every read; transfer these
			# uncached fields instead of duplicating their entire nested values.
			elif FIELDS.is_heavy(key): result[key] = light[key] if light.has(key) else heavy.fields[key]
		# Preserve empty/missing-template caching through the generic path.
		if result.is_empty(): return null
		for key: Variant in own:
			if key != FIELDS.MARK and not result.has(key): result[key] = own[key]
		return result
	## Same selected values as _expanded_for_binding(), retaining fresh decoded
	## ownership, but no full detail Dictionary for the weight-only consumer.
	func _weight_fields_for_binding(id: String, own: Dictionary) -> Variant:
		return _selected_for_binding(id,own,FIELDS.WEIGHT_FIELDS)
	func _selected_for_binding(id: String, own: Dictionary, fields: Array[String]) -> Variant:
		if get_script().get_base_script() != null: return null
		if interning or not FIELDS.lazy(own) or not offsets.has(id): return null
		file.seek(int(offsets[id]))
		var light: Variant = file.get_var()
		var heavy: Variant = file.get_var()
		if not light is Dictionary or not heavy is Dictionary or not heavy.get("keys") is Array or not heavy.get("fields") is Dictionary: return null
		var expandable: bool = false
		for key: Variant in heavy.keys:
			if not (key is String or key is StringName): return null
			if not expandable and (light.has(key) or heavy.fields.has(key)):
				expandable = own.has(key) or FIELDS.is_heavy(key)
		if not expandable: return null
		var result: Dictionary = {}
		for key: String in fields:
			if own.has(key): result[key] = own[key]
			elif FIELDS.is_heavy(key) and key in heavy.keys:
				if light.has(key): result[key] = light[key]
				elif heavy.fields.has(key): result[key] = heavy.fields[key]
		return result
	## The light catalog form (FIELDS.slim() of the record) without decoding
	## the heavy fields.
	func light(id: String) -> Variant:
		if not offsets.has(id):return null
		file.seek(int(offsets[id]))
		var value: Variant=file.get_var()
		if not value is Dictionary:return null
		if (value as Dictionary).is_empty():return value # pending: no native record
		value[FIELDS.MARK]=true
		return _shared_record(value) if interning else value
	## _shared() of one record Dictionary in a single loop: the same keys, key
	## order and pooled Strings, nested containers still through _shared().
	## Registration interns ~19,000 light records; the per-key/value recursive
	## call was about 0.4 s of a warm item_register.
	func _shared_record(value: Dictionary) -> Dictionary:
		var result: Dictionary={}
		for key: Variant in value:
			# Same evaluation order as result[_shared(key)]=_shared(value[key]):
			# the value is pooled before its key.
			var item: Variant=value[key]
			if item is String:
				var pooled: Variant=strings.get(item)
				if pooled==null:
					strings[item]=item
				else:
					item=pooled
			elif item is Dictionary or item is Array:
				item=_shared(item)
			var pooled_key: Variant=key
			if key is String:
				pooled_key=strings.get(key)
				if pooled_key==null:
					strings[key]=key
					pooled_key=key
			result[pooled_key]=item
		return result
	func _shared(value: Variant) -> Variant:
		if value is String:
			var known: Variant=strings.get(value)
			if known==null:strings[value]=value;return value
			return known
		if value is Dictionary:
			var result: Dictionary={}
			for key: Variant in value:result[_shared(key)]=_shared(value[key])
			return result
		if value is Array and not (value as Array).is_typed():
			for index: int in (value as Array).size():value[index]=_shared(value[index])
		return value

## Streams native records into the template bake one at a time. Every step
## reports its result: add() returns the stored light fields, or null after a
## write failure. finish() is {ok, stage} and removes its part file on any
## failure; abort() discards it.
class TemplateWriter extends RefCounted:
	var file: FileAccess
	var part: String=""
	var ids: PackedStringArray=[]
	var positions: PackedInt64Array=[]
	var ok: bool=true
	## Injected fault (tests only; "" in production), see template_fault.
	var fault: String=""
	var fault_at: int=-1
	static func start(injected: String="") -> TemplateWriter:
		var path: String=BAKE.data_path(TEMPLATE_BAKE)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		if injected=="create":return null
		var writer:=TemplateWriter.new()
		writer.fault=injected
		writer.part=path+".part"
		writer.file=FileAccess.open(writer.part,FileAccess.WRITE)
		if injected.begins_with("write:"):writer.fault_at=int(injected.trim_prefix("write:"))
		return writer if writer.file!=null else null
	func add(id: String,record: Dictionary) -> Variant:
		if not ok or file==null:return null
		var light: Dictionary={};var fields: Dictionary={}
		for key: Variant in record:
			if FIELDS.is_heavy(key):fields[key]=record[key]
			else:light[key]=record[key]
		ids.append(id);positions.append(file.get_position())
		var stored: bool=file.store_var(light)
		stored=file.store_var({"keys":record.keys(),"fields":fields}) and stored
		ok=stored and file.get_error()==OK and ids.size()!=fault_at
		return light if ok else null
	func abort() -> void:
		if file!=null:file.close()
		file=null
		if not part.is_empty():DirAccess.remove_absolute(part)
		ok=false
	func finish(value_key: String) -> Dictionary:
		if not ok or file==null:
			abort()
			return {"ok":false,"stage":"write"}
		var index_position: int=file.get_position()
		var stored: bool=file.store_var({"schema":TEMPLATE_SCHEMA,"ids":ids,"offsets":positions})
		stored=file.store_64(index_position) and stored
		stored=stored and file.get_error()==OK and fault!="finish"
		file.close()
		file=null
		if not stored:
			DirAccess.remove_absolute(part)
			return {"ok":false,"stage":"finish"}
		if fault=="commit" or not BAKE.commit_file(TEMPLATE_BAKE,value_key,part):
			DirAccess.remove_absolute(part)
			return {"ok":false,"stage":"commit"}
		return {"ok":true}

static func _open_templates() -> TemplateStore:
	var file:=BAKE.open_verified_file(TEMPLATE_BAKE,_template_key())
	if file==null or file.get_length()<8:return null
	file.seek(file.get_length()-8)
	var index_position: int=file.get_64()
	if index_position<0 or index_position>=file.get_length()-8:return null
	file.seek(index_position)
	var index: Variant=file.get_var()
	if not index is Dictionary or index.get("schema")!=TEMPLATE_SCHEMA or not index.get("ids") is PackedStringArray or not index.get("offsets") is PackedInt64Array or (index.ids as PackedStringArray).size()!=(index.offsets as PackedInt64Array).size():return null
	var store:=TemplateStore.new()
	store.file=file
	for position: int in (index.ids as PackedStringArray).size():store.offsets[index.ids[position]]=index.offsets[position]
	return store

## Template store failure of this process, keyed by the template key: the
## same failed cold pass is not repeated by the second registration of this
## start (it is retried on the next start, or after clear_template_failure()).
static var _template_failure: Dictionary={}
static func template_problem() -> String:
	return str(_template_failure.get("message",""))
static func clear_template_failure() -> void:
	_template_failure={}

## Safe stop of a cold registration whose template bake could not be created,
## written, committed or reopened. The catalog and document are left exactly
## as they were (no native record is published without a readable template,
## and no full record is kept as a resident fallback); saved items, their
## quantity and enhancement are not touched. The partial file is removed.
static func _template_stop(stage: String,writer: TemplateWriter,identity: Dictionary,value_key: String) -> Dictionary:
	if writer!=null:writer.abort()
	# A failed commit publishes nothing and removes its own new generation
	# (current523_bake_cache._publish()); a previously accepted template bake
	# stays as it was (under its own key, so it is not read as this one).
	var message: String="원본 아이템 템플릿을 기기 저장소에 만들지 못했습니다(단계: "+stage+"). 저장 공간과 쓰기 권한을 확인한 뒤 게임을 다시 시작하면 다시 시도합니다. 보유 아이템·수량·강화 상태는 변경하지 않았습니다."
	_template_failure={"key":value_key,"stage":stage,"message":message}
	print("CURRENT523_NATIVE_TEMPLATE_STORE_STOPPED "+JSON.stringify({"stage":stage}))
	return {"ok":false,"reason":"native_item_template_store_failed","stage":stage,"message":message,"retry":"next_start","source_definition_archive":identity,"ownership_changed":false,"executed_gameplay":false}

## A Class domain is immutable for one verified original during registration.
## Bag/selection DTOs only ask its IDs; rebuilding all Class rows for each
## item repeats the same verified join thousands of times. The scope owns no
## game state and is released on every returned result, including failures.
class RegistrationScope extends RefCounted:
	var source_key: String = ""
	var source_generation: int = -1
	var classes: Dictionary = {}
	var ready: bool = false
	var builds: int = 0
	var hits: int = 0
	var describe_reader: Script = null
	var profile: bool = false
	var describe_us: int = 0
	var dto_us: int = 0
	var describe_calls: int = 0
	var dto_calls: int = 0
	var binding_text: String = ""
	var binding_ready: bool = false
	var binding_document: Variant = null
	var binding_builds: int = 0
	var binding_hits: int = 0
	var market_warmup_generation: int = -1
	var market_warmup_taken: bool = false
	func take_market_warmup(generation: int) -> bool:
		# Preserve one real public graph's table/index warmup, without retaining
		# its result. An explicit source reset requires a fresh warmup.
		if generation != market_warmup_generation:
			market_warmup_generation = generation
			market_warmup_taken = false
		if market_warmup_taken: return false
		market_warmup_taken = true
		return true
	func skill_binding_document(text: String) -> Variant:
		# Compare actual bytes each call: same-size edits and malformed/missing
		# files keep the original live-file behavior, without per-book parsing.
		if not binding_ready or binding_text != text:
			binding_text = text; binding_ready = true
			binding_builds += 1
			binding_document = JSON.parse_string(text)
		else: binding_hits += 1
		return binding_document
	func active_classes(reader: Variant, collect: Callable) -> Dictionary:
		var current_key: String = reader.verified_key()
		var generation: int = _generation(reader)
		if not current_key.is_empty() and ready and current_key == source_key and generation == source_generation:
			hits += 1
			return classes
		ready = false; classes = {}; source_key = current_key; source_generation = generation
		var rows: Array = reader.rows("Class")
		builds += 1
		var result: Dictionary = collect.call(rows)
		# Missing inputs are not memoized: the normal reader can retry them.
		if current_key.is_empty() or rows.is_empty(): return result
		# Re-resolve first: opening a different archive can itself call reset().
		if reader.verified_key() != current_key or _generation(reader) != generation: return result
		result.make_read_only()
		classes = result; ready = true
		return classes
	func _generation(reader: Variant) -> int:
		if reader == SOURCE: return SOURCE.cache_generation()
		return int(reader.call("cache_generation")) if reader.has_method("cache_generation") else 0

static func _collect_active_classes(rows: Array) -> Dictionary:
	var active: Dictionary = {}
	for row: Dictionary in rows:
		if integer(row.get("ID")) and int(row.ID)>0 and row.get("CanCreateClient")==true: active[int(row.ID)] = row
	return active

static var _scope_mutex: Mutex = Mutex.new()
static var _registration_scopes: Dictionary = {}

static func _swap_registration_scope(scope: RegistrationScope) -> RegistrationScope:
	var thread_id: int = OS.get_thread_caller_id()
	_scope_mutex.lock()
	var previous: RegistrationScope = _registration_scopes.get(thread_id)
	if scope == null: _registration_scopes.erase(thread_id)
	else: _registration_scopes[thread_id] = scope
	_scope_mutex.unlock()
	return previous

static func _start_registration_reader() -> void:
	# Start only on a cold, valid real-original registration. Synthetic owners,
	# rejected inputs and warm template reads retain their old dependency path.
	var identity: Dictionary = SOURCE.identity()
	if identity.is_empty() or identity != _inputs().identity(): return
	_scope_mutex.lock()
	var scope: RegistrationScope = _registration_scopes.get(OS.get_thread_caller_id())
	_scope_mutex.unlock()
	if scope == null or scope.describe_reader != null: return
	var path: String = "res://scripts/resources/current523_item_data.gd"
	if not preload("res://scripts/resources/retired_assets.gd").usable(path): return
	var reader: Script = load(path) as Script
	if reader == null: return
	# This is positive API validation only. No definition, graph or mutable
	# source state is memoized; every item still executes describe().
	for method: Dictionary in reader.get_script_method_list():
		if method.get("name") == "describe":
			scope.describe_reader = reader
			return

## No source data or definition result is cached here: only the already
## loaded script whose static describe API was checked above. Default reads
## outside registration keep their original optional-module checks.
## Optional diagnostics are owned by the current registration, never by
## item definitions or persistent data. Default play performs no clocks.
static func registration_profile_scope() -> RegistrationScope:
	_scope_mutex.lock()
	var scope: RegistrationScope = _registration_scopes.get(OS.get_thread_caller_id())
	_scope_mutex.unlock()
	return scope if scope != null and scope.profile else null

static func registration_item_reader() -> Script:
	_scope_mutex.lock()
	var scope: RegistrationScope = _registration_scopes.get(OS.get_thread_caller_id())
	var reader: Script = scope.describe_reader if scope != null else null
	_scope_mutex.unlock()
	return reader

static func registration_market_warmup() -> bool:
	_scope_mutex.lock()
	var scope: RegistrationScope = _registration_scopes.get(OS.get_thread_caller_id())
	_scope_mutex.unlock()
	return scope.take_market_warmup(SOURCE.cache_generation()) if scope != null else false

static func _active_classes() -> Dictionary:
	_scope_mutex.lock()
	var scope: RegistrationScope = _registration_scopes.get(OS.get_thread_caller_id())
	_scope_mutex.unlock()
	return scope.active_classes(SOURCE, _collect_active_classes) if scope != null else _collect_active_classes(SOURCE.rows("Class"))

const BOOT_LOG=preload("res://scripts/boot/boot_progress_log.gd")
## Boot progress wrapper: one begin/end line around the whole registration.
static func register(owner: Script,catalog: Dictionary,document: Dictionary) -> Dictionary:
	var boot_started: int=BOOT_LOG.begin("item_register",{})
	var scope := RegistrationScope.new()
	scope.profile = OS.get_environment("TWILIGHT_NATIVE_REGISTER_PROFILE") == "1"
	var previous_scope: RegistrationScope = _swap_registration_scope(scope)
	var result: Dictionary=_register_logged(owner,catalog,document)
	_swap_registration_scope(previous_scope)
	BOOT_LOG.end("item_register",boot_started,{"ok":bool(result.get("ok",false)),"reason":str(result.get("reason","")),"class_domain_builds":scope.builds,"class_domain_hits":scope.hits,"describe_us":scope.describe_us,"dto_us":scope.dto_us,"describe_calls":scope.describe_calls,"dto_calls":scope.dto_calls})
	return result
static func _register_logged(owner: Script,catalog: Dictionary,document: Dictionary) -> Dictionary:
	var src: RegisterInputs=_inputs()
	var identity := src.identity()
	if identity.is_empty() or not catalog.get("아이템",[]) is Array:return {"ok":false,"reason":"current_original_catalog_input_unavailable"}
	# World._load_data registers through the drop owner and again through the
	# craft catalog with the same inputs. The pass is deterministic and only
	# replaces native records with themselves, so an identical second pass on
	# the same catalog reuses the first result instead of describing ~34,700
	# items again (about 80 s on desktop, far longer on a phone).
	var contract: Variant=catalog.get("patch523_crafting_catalog_contract",{})
	if contract is Dictionary and contract.get("mode")=="current_original_native_projection" and contract.get("source_definition_archive")==identity and document.get("native_item_ids")==contract.get("registered_definition_ids") and document.get("current_registration_pending")==contract.get("pending"):
		var registered: int=0
		for record: Variant in catalog.get("아이템",[]):
			if record is Dictionary and record.get("source_m_native_item")==true and record.get("source_definition_archive")==identity:registered+=1
		if registered>=int(document.get("current_native_registered_count",-1)):
			return {"ok":true,"registered_count":int(document.current_native_registered_count),"pending":contract.pending.duplicate(),"source_definition_archive":identity,"ownership_changed":false,"executed_gameplay":false,"reused_registration":true}
	# TWILIGHT_NATIVE_FIELDS_EAGER=1 keeps full records resident (comparison/escape hatch).
	var lazy: bool=OS.get_environment("TWILIGHT_NATIVE_FIELDS_EAGER")!="1"
	# Item templates (Lineage M style): every native record is a pure function
	# of the verified original and this code, so it is baked once on the
	# device and read back by ID on later starts instead of describing every
	# item again. Any code/data change or damaged file rebuilds the bake.
	var template_started: int = BOOT_LOG.begin("item_templates_open")
	var templates: TemplateStore=_open_templates()
	var value_key: String=_template_key()
	BOOT_LOG.end("item_templates_open",template_started,{"hit":templates!=null})
	if templates==null and lazy and not _template_failure.is_empty() and _template_failure.get("key")==value_key:
		return _template_stop(str(_template_failure.stage),null,src.identity(),value_key)
	var writer: TemplateWriter=null if templates!=null else TemplateWriter.start(template_fault)
	if templates==null and writer==null and lazy:return _template_stop("create",null,src.identity(),value_key)
	# Records are replaced, never edited in place, so a shallow copy keeps the
	# input catalog untouched without a second deep copy of every record.
	var records: Array=RETIRED_ITEMS.catalog(catalog.get("아이템",[])).duplicate(false);var positions: Dictionary={};var pending: Dictionary={};var admitted: Array=[]
	for index: int in range(records.size()):
		if not records[index] is Dictionary:continue
		var key: String=str(records[index].get("sourceId",""))
		if not positions.has(key):positions[key]=[]
		positions[key].append(index)
	# The owner caches a full original description per item. Registering all
	# ~34,700 ItemClass rows kept every description (~185 KB each in memory),
	# >6 GB, and Android killed the game for LOW_MEMORY. Only the projected
	# record is needed here; descriptions this loop created are dropped again
	# and rebuilt on demand by definition_id(). Entries cached before (drop and
	# reward items) stay.
	# The owner keeps only a bounded definition cache plus an index of IDs
	# read before; its accessors answer exactly as the former dictionaries.
	var indexed: bool=owner.has_method("has_definition") and owner.has_method("transient_definition")
	var cache: Dictionary=owner.call("data") if not indexed else {}
	var references: Dictionary=cache.get("source_item_references",{})
	var definitions: Dictionary=cache.get("item_definitions",{})
	var placed: Array[int]=[]
	# Cold pass (no readable template): each record is built, written to the
	# template part file and immediately reduced to its light form, so at most
	# one full record is alive at a time (the batch is one record); the full
	# record is never kept until the end of the loop. The light records stay
	# local (`records`) and are published only after the template file is
	# committed, reopened and checked to hold every written ID. Their display
	# names (a template field) are kept beside them for identity comparisons
	# against later rows of this same pass, until the pass ends.
	var staged_display: Dictionary={}
	# Light baked records below are read through FIELDS.field(), so their
	# templates are reachable while registering (bound again after the loop).
	if templates!=null and lazy:FIELDS.bind(templates,TemplateStore)
	if templates == null: _start_registration_reader()
	# Use the verified column reader for the three fields the original
	# ItemClass admission predicate reads. Owners with injected rows and
	# missing/irregular columns retain the full-row path.
	var row_count := src.row_count("ItemClass")
	var item_ids: Variant = []
	var item_names: Variant = []
	var test_flags: Variant = []
	if register_inputs == null:
		item_ids = SOURCE.column("ItemClass", "ID")
		item_names = SOURCE.column("ItemClass", "Name")
		test_flags = SOURCE.column("ItemClass", "TestItem")
	var slim: bool = row_count > 0 and item_ids.size() == row_count and item_names.size() == row_count and test_flags.size() == row_count
	var archive_identity := _archive_identity()
	for row_index: int in row_count:
		var raw: Dictionary = SOURCE._view("ItemClass", {
			"ID":item_ids[row_index], "Name":item_names[row_index], "TestItem":test_flags[row_index],
		}) if slim else src.row_at("ItemClass", row_index)
		if not integer(raw.get("ID")) or int(raw.ID)<=0 or raw.get("TestItem")!=false or not src.declared_exclusion("ItemClass",raw).is_empty():continue
		# Ownership still resolves the pinned definition on demand. These rows
		# need neither a playable DTO nor a startup template.
		if RETIRED_ITEMS.DISPLAY_IDS.item(raw.ID) or preload("res://scripts/loot/item_period_aliases523.gd").MAP.has(int(raw.ID)): continue
		var id: String=str(int(raw.ID));var cached: bool=bool(owner.call("has_definition",id)) if indexed else (references.has(id) or definitions.has(id))
		var current: Dictionary={}
		var cold_light: Variant = null
		var baked: Variant=(templates.light(id) if lazy else templates.record(id)) if templates!=null else null
		if baked is Dictionary:
			current=baked
			if current.get("source_definition_archive") == archive_identity: current["source_definition_archive"] = archive_identity
		else:
			# An ID not read before is built without being remembered (the
			# former read-then-erase), so the bounded cache keeps its entries.
			var definition: Dictionary
			if cached or not indexed: definition=owner.call("definition_id",id)
			elif owner.resource_path == "res://scripts/loot/patch523_monster_drops.gd" and owner.has_method("_native_registration_definition"): definition=owner.call("_native_registration_definition",id)
			else: definition=owner.call("transient_definition",id)
			current=definition.get("native_record",{})
			definition={}
			if not cached and not indexed:
				references.erase(id);definitions.erase(id)
			if writer != null:
				var stored: Variant = writer.add(id,current)
				if stored == null:
					if lazy: return _template_stop("write",writer,src.identity(),value_key)
					writer.abort()
					writer = null
				elif lazy: cold_light = stored
		if current.is_empty():pending[id]="current_native_dto_unavailable";continue
		# Retain the canonical template for old receipts, never register it as playable.
		if RETIRED_ITEMS.item(raw.ID):continue
		# Reuse the light dictionary that just went to disk. Only the live
		# record receives the marker, leaving the serialized bytes identical.
		var placed_record: Dictionary = current if cold_light == null else cold_light
		if cold_light != null: placed_record[FIELDS.MARK] = true
		var key: String=str(current.sourceId);var previous: Array=positions.get(key,[])
		if previous.size()>1:pending[id]="ambiguous_registered_source_identity";continue
		if previous.size()==1:
			var saved: Dictionary=records[int(previous[0])]
			var typed_supply: bool = saved.get("source_current523_awakening_supply") == true and saved.get("source_definition_archive") == identity
			if typed_supply: typed_supply = saved.get("source_item") == (src.row_at("ItemClass", row_index) if slim else raw)
			if typed_supply:admitted.append(id);continue
			var saved_display: Variant=staged_display[int(previous[0])] if staged_display.has(int(previous[0])) else FIELDS.field(saved,"source_display_name")
			if saved.get("source")!="lineagem_patch523" or saved.get("source_snapshot")!="patch523" or saved.get("source_item_class_id")!=raw.ID or saved.get("source_m_native_item")!=true or saved.get("name")!=current.name or saved_display!=FIELDS.field(current,"source_display_name"):
				pending[id]="unverified_registered_source_identity_preserved";continue
			records[int(previous[0])]=placed_record.duplicate(true) if cached else placed_record
			if cold_light != null:staged_display[int(previous[0])]=FIELDS.field(current,"source_display_name")
			else:staged_display.erase(int(previous[0]))
			placed.append(int(previous[0]))
		else:
			records.append(placed_record.duplicate(true) if cached else placed_record);positions[key]=[records.size()-1]
			if cold_light != null:staged_display[records.size()-1]=FIELDS.field(current,"source_display_name")
			placed.append(records.size()-1)
		admitted.append(id)
		current={}
	staged_display={}
	var store: TemplateStore=templates
	if writer!=null:
		var finished: Dictionary=writer.finish(value_key)
		if not finished.ok and lazy:return _template_stop(str(finished.stage),writer,src.identity(),value_key)
		store=_open_templates() if finished.ok and template_fault!="reopen" else null
		# Two-phase publish: the light records built above are exposed only
		# when the committed template file reopens and holds every written ID.
		if lazy:
			var readable: bool=store!=null
			if readable:
				for written: String in writer.ids:
					if not store.offsets.has(written):readable=false;break
			if not readable:
				store=null
				BAKE.clear(TEMPLATE_BAKE)
				return _template_stop("reopen",null,src.identity(),value_key)
	elif templates==null:store=_open_templates()
	_template_failure={}
	# The catalog keeps the light identity of each record just registered; its
	# heavy fields are read from the baked template when used (FIELDS.full()).
	if store!=null:
		store.interning=false
		store.strings.clear()
	if store!=null and lazy:
		FIELDS.bind(store,TemplateStore)
		for index: int in placed:
			if not FIELDS.lazy(records[index]):records[index]=FIELDS.slim(records[index])
	# TWILIGHT 근사 2026-11-17 (patch523_craft_approx.BLESSED_STACK_OUTPUTS): the blessed
	# stack of each 세공 주문서 that an original craft gives blessed is registered too.
	# Also every other stackable an original craft names blessed (BLESSED_STACK_CRAFT_ITEMS).
	for blessed_id: int in preload("res://scripts/crafting/patch523_craft_approx.gd").BLESSED_STACK_OUTPUTS+BLESSED_STACK_CRAFT_ITEMS:
		if not admitted.has(str(blessed_id)):continue
		var base: Dictionary=owner.call("definition_id",str(blessed_id)).get("native_record",{})
		var variant: Dictionary=owner.call("variant_item",base,2) if not base.is_empty() else {}
		if variant.is_empty() or str(variant.get("sourceId",""))==str(base.get("sourceId","")) or positions.has(str(variant.sourceId)):continue
		records.append(variant);positions[str(variant.sourceId)]=[records.size()-1]
	catalog["아이템"]=records
	catalog["patch523_crafting_catalog_contract"]={"mode":"current_original_native_projection","source_definition_archive":identity,"registered_definition_ids":admitted.duplicate(),"normal_ids":admitted.size(),"pending":pending.duplicate(),"full_native_coverage_observed":false}
	document["native_item_ids"]=admitted.duplicate();document["current_registration_pending"]=pending.duplicate();document["current_native_registered_count"]=admitted.size()
	return {"ok":true,"registered_count":admitted.size(),"pending":pending,"source_definition_archive":identity,"ownership_changed":false,"executed_gameplay":false}

## 축복 재료·결과 (2026-12-20): the stackable items, besides
## patch523_craft_approx.BLESSED_STACK_OUTPUTS, that an original craft names
## blessed (ItemBlessCodeID 2 in ItemCraftInput / ItemCraftOutputView of an
## ItemCraftView craft, TestItem false). Without their blessed stack in the
## catalog 9 crafts were refused as stack_state_cannot_be_represented; the craft
## now takes and pays them as written (original rows, no state substitution).
##   inputs  137 / 6401 무기 마법 주문서 (각인): 100224, 131602, 252898 (태고의
##           무기 마법 주문서, the only source of #362518); 138 / 6411 갑옷 마법
##           주문서 (각인): 183648
##   outputs 227002 오림의 장신구 마법 주문서 (각인): 146002; 372058 / 372068 /
##           372078 / 372088 속성 코어(휘장): 259918 / 259928 / 259938 / 259948
const BLESSED_STACK_CRAFT_ITEMS := [137,138,6401,6411,227002,372058,372068,372078,372088]

## Runtime-only numeric rows. Never cache a physical record, its provenance,
## a character total, or a mutable dictionary returned to a caller.
const ENCHANT_CACHE_LIMIT := 256
static var _enchant_generation: int = -1
static var _enchant_stats: Dictionary = {}

# Existing equipment stat consumer, evaluated from the same current original
# ItemEnchantBonus/Bonus/BonusType/Unit rows as the public compiler. Saved item
# identity and enhancement level remain with the existing physical owner.
static func enchant_stats(item: Dictionary,level: int,bless: int) -> Dictionary:
	var id: Variant = item.get("source_item_class_id")
	if not integer(id) or int(id) <= 0 or level < 0 or bless not in [1,2,3]: return {}
	if item.get("source_projection") != "current523_original_typed_game_dto_v1": return {}
	var identity: Dictionary = SOURCE.identity()
	if identity.is_empty() or item.get("source_definition_archive") != identity: return {}
	var original: Dictionary = SOURCE.row("ItemClass", int(id))
	if original.is_empty() or FIELDS.field_view(item,"source_original_item") != original: return {}
	# Keep order and duplicates. A different instance of the same class can
	# supply a different list. Do not retain a reference to that list.
	var groups: Array[int] = []
	for group: Variant in item.get("source_enchant_group_ids", []):
		if integer(group) and int(group) > 0: groups.append(int(group))
	if groups.is_empty(): return {}
	var generation: int = SOURCE.cache_generation()
	if _enchant_generation != generation:
		_enchant_stats.clear()
		_enchant_generation = generation
	var key: Array = [int(id), level, bless, groups]
	if _enchant_stats.has(key): return _enchant_stats[key].duplicate()
	var complete: bool = true
	var names: Dictionary={"WeaponHitBonus":"accuracy","WeaponDamageBonus":"damage","ArmorClass":"defense","ArmorClassBonus":"defense","HPPlus":"hp","MPPlus":"mp","MagicResist":"mr","SpellPower":"sp","DamageReduction":"reduction","MeleeDamage":"melee_damage","RangeDamage":"ranged_damage","MeleeHit":"melee_accuracy","RangeHit":"ranged_accuracy","MagicHit":"magic_accuracy","Strength":"str","Dexterity":"dex","Constitution":"con","Intelligence":"int","Wisdom":"wis","Charisma":"cha","HPPotionIncreaseStatic":"potion_heal_flat"}
	var result: Dictionary={}
	for group: int in groups:
		var rows: Array[Dictionary] = SOURCE.related("ItemEnchantBonus","ItemEnchantBonusGroupID",group)
		if rows.is_empty(): complete = false
		for row: Dictionary in rows:
			if not SOURCE.declared_exclusion("ItemEnchantBonus",row).is_empty() or row.get("EnchantLevel")!=level or whole(row.get("BlessCode")) not in [0,bless]:continue
			if not integer(row.get("BonusID")):continue
			var bonus: Dictionary=SOURCE.row("Bonus",int(row.BonusID))
			if bonus.is_empty(): complete = false
			if not SOURCE.declared_exclusion("Bonus",bonus).is_empty() or bonus.get("BonusApplicationTypeID")!=0 or bonus.get("BonusApplicationTargetID")!=0 or not integer(bonus.get("BonusTypeID")) or not integer(bonus.get("Value")):continue
			var kind: Dictionary=SOURCE.row("BonusType",int(bonus.BonusTypeID))
			if kind.is_empty(): complete = false
			if not integer(kind.get("UnitID")):continue
			var unit: Dictionary=SOURCE.row("Unit",int(kind.UnitID))
			if unit.is_empty(): complete = false
			var stat: String=str(names.get(str(kind.get("Name","")),"")) if unit.get("Name")=="Value" else ""
			var divisor: int=1
			if kind.get("Name")=="HPPotionIncreasePercent" and unit.get("Name")=="Percentage":stat="potion_heal_pct";divisor=10000
			if not stat.is_empty():result[stat]=float(result.get(stat,0.0))+float(bonus.Value)/divisor
	# A missing table or join must be retried by the next read.
	if complete and generation == SOURCE.cache_generation():
		if _enchant_stats.size() >= ENCHANT_CACHE_LIMIT: _enchant_stats.clear()
		_enchant_stats[key] = result.duplicate()
	return result

## True when the item's original enchant groups hold any ItemEnchantBonus
## row (any level or blessing). Such an item's enchant values come only from
## those rows (original_enhancement.stats).
static func has_enchant_rows(item: Dictionary) -> bool:
	item=FIELDS.full(item)
	for group: Variant in item.get("source_enchant_group_ids",[]):
		if not integer(group) or int(group)<=0:continue
		for row: Dictionary in SOURCE.related("ItemEnchantBonus","ItemEnchantBonusGroupID",int(group)):
			if SOURCE.declared_exclusion("ItemEnchantBonus",row).is_empty():return true
	return false

# The seven original enabled issues (three ranks) share the same exact
# full-floor restrictions. The three rows marked 미사용 are not admitted.
const TRIAL_COIN_IDS=[137513,137523,137533,141664,141674,141684,154793,154803,154813,165143,165153,165163,180904,180914,180924,194274,194284,194294,200018,200028,200038]
const TRIAL_COIN_TERRITORY:int=10353

## The original ConsumeTerritoryClassID ids (사용 불가 지역) under this key are
## still written into the baked item templates (`template`), only so those
## stay byte-identical to the published startup archive the sealed OTA is
## proven against. Nothing reads them: buffs have no forbidden areas (user
## decision 2026-12-08) and current523_native_stack.profile() drops the key.
const LEGACY_TERRITORY_KEY := "forbidden_territory_class_ids"

# Port of the already-public _timed_buff_spec. The original read graph is
# supplied by ItemData -> current523_buff_data; no duplicate table loader.
static func timed_buff(definition: Dictionary, template: bool = false) -> Dictionary:
	var rows: Array=definition.get("item_bonus",[]);var references: Array=[]
	for row: Dictionary in rows:
		if row.get("bonus_type",{}).get("Name")=="BuffClassID":references.append(row)
	if references.size()!=1 or references[0].get("unit",{}).get("Name")!="BuffClassID" or not integer(references[0].get("bonus",{}).get("Value")):return {}
	var id: int=int(references[0].bonus.Value);var graphs: Array=[]
	for reference: Dictionary in definition.get("source_typed_references",[]):
		if reference.get("item_bonus_id")==references[0].get("ID") and reference.get("id")==id and reference.get("buff_definition") is Dictionary:graphs.append(reference.buff_definition)
	if graphs.size()!=1:return {}
	var graph: Dictionary=graphs[0]
	if graph.get("source")!=SOURCE.identity() or graph.get("ok")!=true or graph.get("excluded",false):return {}
	var buff: Dictionary=graph.get("buff_class",{});var group: Dictionary=graph.get("group",{})
	if buff.get("ID")!=id or group.get("ID")!=buff.get("BuffGroupID") or not SOURCE.declared_exclusion("BuffClass",buff).is_empty() or not SOURCE.declared_exclusion("BuffGroup",group).is_empty():return {}
	var raw: Dictionary=definition.original_item
	var acceleration: int=acceleration_stage(graph)
	var weapon_scroll: bool = whole(raw.get("ID")) == ENCHANT_WEAPON_SCROLL and id == ENCHANT_WEAPON_BUFF
	var tower:bool=whole(raw.get("ID")) in TRIAL_COIN_IDS and id in [57793,57803,57823] and group.get("ID")==1063 and group.get("IsAllowOverlap")==false
	var permitted: Dictionary={"BuffClassID":"BuffClassID","BuffDuration":"Seconds","ItemConsumeDelay":"MilliSeconds","ItemConsumeEffectSpriteID":"SpriteID"}
	permitted.merge(BUFF_ITEM_RULE_UNITS)
	if acceleration>0:permitted.merge(ACCELERATION_ITEM_UNITS)
	if tower:permitted["ConsumeTerritoryClassID"]="ConsumeTerritoryClassID"
	if weapon_scroll: permitted["WeaponGroup"] = "WeaponGroupID"
	# TWILIGHT 근사: an item without ItemConsumeDelay uses no consume delay.
	var spec: Dictionary=consume_metadata(rows,raw,definition.category,permitted,false)
	if spec.get("consume_delay_ms")==null:spec["consume_delay_ms"]=0
	var ignore_during: bool=false;var blocked_groups: Array=[]
	var item_weapon_groups: Array[int] = []
	for row: Dictionary in rows:
		if not direct(row) or not integer(row.get("bonus",{}).get("Value")):continue
		if row.bonus_type.Name=="IgnoreUseItemDuringBuff" and int(row.bonus.Value)==1:ignore_during=true
		elif row.bonus_type.Name=="CannotUseBuffGroup" and int(row.bonus.Value)>0:blocked_groups.append(int(row.bonus.Value))
		elif weapon_scroll and row.bonus_type.Name == "WeaponGroup" and row.unit.Name == "WeaponGroupID":
			item_weapon_groups.append(int(row.bonus.Value))
	var reasons: Array=spec.blocked_reasons;var durations: Array=[]
	for row: Dictionary in rows:
		if row.bonus_type.Name=="BuffDuration" and direct(row) and row.unit.Name=="Seconds" and integer(row.bonus.get("Value")):durations.append(int(row.bonus.Value))
	var duration: int=int(durations[0]) if durations.size()==1 else 0
	if duration<=0:reasons.append("missing_or_ambiguous_positive_duration")
	var fields: Dictionary={"ArmorClass":"def","ArmorClassBonus":"def","Strength":"strFlat","Dexterity":"dexFlat","Constitution":"conFlat","Intelligence":"intFlat","Wisdom":"wisFlat","Charisma":"chaFlat","HPPlus":"hp_flat","MPPlus":"mp_flat","MagicResist":"mr","DamageReduction":"damage_reduction","SpellPower":"sp","MeleeDamage":"melee_damage","RangeDamage":"ranged_damage","MagicDamage":"magic_damage","MeleeHit":"melee_accuracy","RangeHit":"ranged_accuracy","MagicHit":"magic_accuracy","PVEDamageReduction":"pve_damage_reduction","PVPDamageReduction":"pvp_damage_reduction"}
	# Percentage effects the existing buff consumers read as whole percent
	# points: the original value over its UIUnit Denominator (10000), e.g.
	# ExperienceAdditionPercent 100000 = 10 %. A fraction of a point is not
	# truncated; that effect stays unsupported.
	var percent_fields: Dictionary={"ExperienceAdditionPercent":"xp","MoveSpeedBonus":"move_speed","AttackSpeedBonus":"attack_speed"}
	# 물약·버프 (2026-11-21): 성장 물약의 AbsoluteExperienceAdditionPercent is
	# read as the same experience percent (TWILIGHT 근사), plus 물약 회복률,
	# 아인하사드 절약 and cast speed percent points.
	percent_fields.merge({"AbsoluteExperienceAdditionPercent":"xp","HPPotionIncreasePercent":"potion_heal_pct","EinasadSavingPercent":"ain_saving_pct","CastSpeedBonus":"cast_speed"})
	var erase_level: int=0
	var buff_deadline: int = 0
	var valid_tower_lands:Dictionary={}
	var buff_weapon_groups: Array[int] = []
	var linked: Array=[];var typed: Dictionary={}
	for effect: Dictionary in graph.get("bonuses",[]):
		var row: Dictionary=effect.get("link",{}).duplicate(true);var bonus: Dictionary=effect.get("bonus",{});var kind: Dictionary=effect.get("type",{});var unit: Dictionary=effect.get("unit",{})
		row["bonus"]=bonus;row["bonus_type"]=kind;row["unit"]=unit;linked.append(row)
		if not SOURCE.declared_exclusion("BuffBonus",effect.get("link",{})).is_empty() or not SOURCE.declared_exclusion("Bonus",bonus).is_empty() or not SOURCE.declared_exclusion("BonusType",kind).is_empty():reasons.append("source_declared_buff_effect_exclusion");continue
		var conditional: bool=bonus.get("BonusApplicationTypeID")!=0 or bonus.get("BonusApplicationTargetID")!=0
		for key: String in ["CharacterLevel","CharacterClass","MinSpellLevel"]:
			if row.get(key)!=0:conditional=true
		var name_value: String=str(kind.get("Name",""))
		if name_value == "DeleteTime" and row.get("CharacterLevel") == 0 and row.get("CharacterClass") == 0 and row.get("MinSpellLevel") == 0:
			var active_row := row.duplicate()
			active_row["IsPossession"] = false
			var stamp := delete_time_stamp(active_row)
			if stamp <= 0 or (buff_deadline > 0 and stamp != buff_deadline):
				reasons.append("source_buff_lifetime_unresolved")
			else:
				buff_deadline = stamp
			continue
		if tower and name_value=="ValidLand" and not conditional and unit.get("Name")=="LandID" and integer(bonus.get("Value")):
			var target_land:int=int(bonus.Value)
			if target_land<45374 or target_land>46364 or (target_land-45374)%10!=0 or valid_tower_lands.has(target_land):
				reasons.append("original_trial_tower_land_scope_mismatch")
			else:valid_tower_lands[target_land]=true
			continue
		if weapon_scroll and name_value == "WeaponGroup" and not conditional \
				and unit.get("Name") == "WeaponGroupID" and integer(bonus.get("Value")):
			buff_weapon_groups.append(int(bonus.Value))
			continue
		# The acceleration stage (RunSpritePoint, applied per RunSpriteLevel)
		# selects the run motion; the player reads it from the preserved
		# source_buff_class (scripts/animation/source_run_points.gd).
		if acceleration>0 and name_value=="RunSpritePoint" and run_sprite_level(effect)>0:
			typed["run_sprite_stage"]=maxi(int(typed.get("run_sprite_stage",0)),run_sprite_level(effect));continue
		# An elemental target selects a resistance channel, not a runtime
		# condition. Keep genuine BuffBonus character/class/spell limits blocked.
		if name_value=="ElementalResistance" and row.get("CharacterLevel")==0 and row.get("CharacterClass")==0 and row.get("MinSpellLevel")==0:
			var element_row: Dictionary=row.duplicate()
			element_row["IsPossession"]=false # BuffBonus is active while the buff runs.
			var element: Dictionary=elemental_fields(element_row)
			if not element.is_empty():
				for key: String in element.fields:typed[key]=typed.get(key,0)+element.fields[key]
				continue
		# ItemClass is the affected drop channel here, not a requirement on
		# the player. Only the four exact source growth-buff graphs are
		# supported; unrelated loot probability rows still block item use.
		if name_value=="IncreaseNpcItemDropAmount" and id in [75683,78858,83491,83664] and group.get("ID")==2903 and group.get("IsAllowOverlap")==false and kind.get("ID")==6322 and unit.get("ID")==211 and unit.get("Name")=="ValuePercent" and row.get("CharacterLevel")==0 and row.get("CharacterClass")==0 and row.get("MinSpellLevel")==0 and bonus.get("BonusApplicationTypeID")==5 and bonus.get("BonusApplicationTargetID")==26 and whole(bonus.get("Value"))==20 and label(raw.get("StoryDescID")).contains("아데나 드롭량 +20%"):
			if typed.has("source_npc_adena_drop_pct"):reasons.append("duplicate_npc_adena_drop_bonus")
			else:typed["source_npc_adena_drop_pct"]=20
			continue
		# #356301 reuses the same original growth buff as finite #355213.
		# Leave InfiniteAmount to the existing receipt-backed reusable owner.
		if whole(raw.get("ID")) == 356301 and id == 93993 and group.get("ID") == 5683 \
				and not conditional and row.get("ID") == 376863 and bonus.get("ID") == 2249143 \
				and name_value == "EinasadBlessAbsolutePercent" and unit.get("Name") == "ValuePercent" \
				and whole(bonus.get("Value")) == 5:
			typed["source_manual_blessing_charge_pct"] = int(bonus.Value)
			continue
		if conditional:reasons.append("conditional_buff_effect:"+name_value)
		elif (percent_fields.has(name_value) or acceleration>0 and ACCELERATION_PERCENT_FIELDS.has(name_value)) and unit.get("Name")=="Percentage" and integer(bonus.get("Value")):
			var scale: Array[Dictionary]=SOURCE.related("UIUnit","UnitID",int(unit.get("ID",-1)))
			var field: String=str(percent_fields.get(name_value,ACCELERATION_PERCENT_FIELDS.get(name_value,"")))
			if scale.size()!=1 or whole(scale[0].get("Denominator"))!=10000:reasons.append("unsupported_buff_effect:"+name_value)
			elif int(bonus.Value)%10000==0:typed[field]=typed.get(field,0)+int(bonus.Value)/10000
			# A fraction of a point (엘븐 와퍼 125000 = 12.5 %) is kept exact for
			# the acceleration speeds only; their readers sum it as a float.
			elif acceleration>0 and ACCELERATION_PERCENT_FIELDS.values().has(field):typed[field]=float(typed.get(field,0))+float(bonus.Value)/10000.0
			else:reasons.append("unsupported_buff_effect:"+name_value)
		elif name_value=="CarryPlus" and unit.get("Name")=="Weight" and integer(bonus.get("Value")):
			# 소지 무게: the value over its UIUnit Denominator (100).
			var weight_scale: Array[Dictionary]=SOURCE.related("UIUnit","UnitID",int(unit.get("ID",-1)))
			var denominator: Variant=whole(weight_scale[0].get("Denominator")) if weight_scale.size()==1 else null
			if denominator is int and denominator>0 and int(bonus.Value)%denominator==0:typed["carry"]=int(typed.get("carry",0))+int(bonus.Value)/denominator
			else:reasons.append("unsupported_buff_effect:"+name_value)
		elif name_value in ["RegenHP","RegenMP"] and unit.get("Name")=="Value" and integer(bonus.get("Value")) and int(bonus.Value)>0:
			# Recovered per regeneration tick; the tick is the existing TWILIGHT
			# regeneration interval (quest_regen523, 원본 주기 미확인).
			var regen_key: String="regen_hp" if name_value=="RegenHP" else "regen_mp"
			typed[regen_key]=int(typed.get(regen_key,0))+int(bonus.Value)
		elif name_value=="EraseBuffOnExperience" and unit.get("Name")=="CharacterLevel" and integer(bonus.get("Value")) and int(bonus.Value)>0:
			# The buff ends when the character reaches this level (원본 설명:
			# "버프 효과는 Lv.79까지만 적용 됨" with value 80).
			erase_level=int(bonus.Value) if erase_level==0 else mini(erase_level,int(bonus.Value))
		elif unit.get("Name")!="Value" or not integer(bonus.get("Value")) or not fields.has(name_value):reasons.append("unsupported_buff_effect:"+name_value)
		else:typed[fields[name_value]]=int(typed.get(fields[name_value],0))+int(bonus.Value)
	if linked.is_empty() or typed.is_empty():reasons.append("no_supported_buff_effects")
	if weapon_scroll:
		# The item gates casting and the buff gates its bonuses. Both refer to
		# group 81 in the pinned source. Other item variants keep their own rules.
		var weapon_types: Dictionary = {}
		if item_weapon_groups == [ENCHANT_WEAPON_GROUP] and buff_weapon_groups == [ENCHANT_WEAPON_GROUP]:
			for weapon_type: int in preload("res://scripts/skills/player_skills523.gd").weapon_group_types(ENCHANT_WEAPON_GROUP):
				if weapon_type > 0: weapon_types[str(weapon_type)] = true
		if weapon_types.is_empty():
			reasons.append("original_enchant_weapon_group_mismatch")
		else:
			spec["source_buff_weapon_types"] = weapon_types
	if tower:
		var territory:Array=[]
		for row:Dictionary in rows:
			if row.get("bonus_type",{}).get("Name")=="ConsumeTerritoryClassID" and direct(row) and row.get("unit",{}).get("Name")=="ConsumeTerritoryClassID":
				territory.append(whole(row.get("bonus",{}).get("Value")))
		var declaration:Dictionary=SOURCE.row("ConsumeTerritoryClass",TRIAL_COIN_TERRITORY)
		if valid_tower_lands.size()!=100 or territory!=[TRIAL_COIN_TERRITORY] or declaration.get("ConsumeTerritoryTypeId")!=1 or duration!=300 or not label(raw.get("StoryDescID")).contains("시련의 탑에서만 사용 가능"):
			reasons.append("original_trial_tower_territory_scope_mismatch")
		else:
			spec["source_trial_tower_territory_id"]=TRIAL_COIN_TERRITORY
	if buff.get("IsGood")!=true or buff.get("IsBuffGroup")!=true:reasons.append("unsupported_buff_kind")
	if buff.get("IsEraseOnTimeEnd")!=true:reasons.append("source_buff_timer_semantics_unresolved")
	for key: String in ["IsEraseOnAttack","IsEraseOnAttacked","IsEraseOnMove","IsEraseOnSpellCastAndShieldIt","IsEraseOnSkillCastAndShieldIt","IsEraseOnItemUse","IsEraseOnSpellAttacked","IsEraseOnSkillAttacked","IsEraseOnCast","IsEraseOnHealed","IsEraseOnTargetChanged","IsEraseOnAttackedLimitations"]:
		if buff.get(key,0):reasons.append("unsupported_buff_action_rule:"+key)
	for key: String in ["MaxHPPercent","MaxStackCount","MPCostPercent","MinMPCost","IsOverlapByPlayer","IsDecreaseStackOnTimeEnd","IsObtainItemBuff"]:
		if buff.get(key,0):reasons.append("unsupported_buff_state_rule:"+key)
	# EraseOnLevel: the buff ends at that level, like EraseBuffOnExperience.
	if integer(buff.get("EraseOnLevel",0)) and int(buff.get("EraseOnLevel",0))>0:erase_level=int(buff.EraseOnLevel) if erase_level==0 else mini(erase_level,int(buff.EraseOnLevel))
	elif buff.get("EraseOnLevel",0):reasons.append("unsupported_buff_state_rule:EraseOnLevel")
	if not buff.get("IsAbsoluteTimeBuff",false) is bool and buff.get("IsAbsoluteTimeBuff",0):reasons.append("unsupported_buff_state_rule:IsAbsoluteTimeBuff")
	# TWILIGHT 근사: an acceleration group without priority (IsAllowPriority
	# false, IsAllowOverlap false) keeps one buff and the newest replaces it,
	# whatever its BuffGroupPriority (강화 초록 물약·드래곤의 진주 carry 2).
	# The same approximation for every item buff group without overlap: the
	# newest buff of the group replaces the older one (2026-11-21).
	var priority_free: bool=group.get("IsAllowOverlap")==false and integer(buff.get("BuffGroupPriority")) and int(buff.BuffGroupPriority)>=1
	if group.get("IsAllowPriority")!=false or group.get("IsEraseBySpellLevel")!=false or (buff.get("BuffGroupPriority")!=1 and not priority_free):reasons.append("unsupported_buff_priority_or_spell_level_rule")
	if not group.get("IsAllowOverlap") is bool or not buff.get("IsImmuneToDead") is bool or not buff.get("IsImmuneToCancellation") is bool:reasons.append("missing_buff_lifecycle_flags")
	var unique: Array=[]
	for reason: String in reasons:
		if reason not in unique:unique.append(reason)
	spec["kind"]="source_timed_buff";spec["source_snapshot"]="patch523";spec["source_item_class_id"]=int(raw.ID);spec["buff_class_id"]=id;spec["duration_seconds"]=duration;spec["typed_effects"]=typed;spec["source_buff_class"]=buff.duplicate(true);spec["source_buff_group"]=group.duplicate(true);spec["source_buff_bonus"]=linked
	spec["source_item_bonus_ids"]=[]
	for row: Dictionary in rows:spec.source_item_bonus_ids.append(row.ID)
	spec["item_requirements"]={"targetting_type_id":raw.get("TargettingTypeID"),"service_region_code":raw.get("ServiceRegionCode",""),"can_use_when_invisible":raw.get("CanUseWhenInvisible",false)}
	if erase_level>0:spec["erase_at_level"]=erase_level
	if buff_deadline > 0: spec["buff_delete_time_raw"] = buff_deadline
	# IsAbsoluteTimeBuff: the duration runs in real time, also while the game is closed.
	if buff.get("IsAbsoluteTimeBuff",false)==true:spec["absolute_time"]=true
	if ignore_during:spec["ignore_use_during_buff"]=true
	if not blocked_groups.is_empty():spec["cannot_use_buff_groups"]=blocked_groups
	if acceleration>0:
		# The original ConsumeTerritoryClassID bonus (사용 불가 지역) is not
		# used: buffs have no forbidden areas (user decision 2026-12-08). The
		# template keeps the ids for bake identity only (LEGACY_TERRITORY_KEY).
		spec["acceleration_stage"]=acceleration
		if template:
			var territories: Array=[]
			for row: Dictionary in rows:
				if row.bonus_type.Name=="ConsumeTerritoryClassID" and direct(row) and integer(row.bonus.get("Value")):territories.append(int(row.bonus.Value))
			spec[LEGACY_TERRITORY_KEY]=territories
	spec["activation_status"]="unrestricted" if unique.is_empty() else "blocked";spec["blocked_reasons"]=unique
	return spec

## Original 523 acceleration buffs (1단 헤이스트·초록 물약, 2단 용기의 물약·
## 엘븐 와퍼·악마의 피, 3단 드래곤의 진주 ...): the BuffClass carries BonusType
## RunSpritePoint applied per BonusApplicationType RunSpriteLevel (target =
## stage). Only those buffs take the rules below; every other timed buff is
## projected exactly as before.
const ACCELERATION_PERCENT_FIELDS: Dictionary={"MoveSpeedBonus":"move_speed","AttackSpeedBonus":"attack_speed","CastSpeedBonus":"cast_speed"}
## Item rows of the acceleration potions besides the timed-buff ones:
## ConsumeTerritoryClassID (사용 불가 지역; admitted but not applied: buffs
## have no forbidden areas, user decision 2026-12-08) and
## SpellMaterialTypeID (엘븐 와퍼 is also the ElvenWhopper spell material; it
## has no effect on drinking it).
## Item rows of any timed buff item that only decide when it may be used:
## IgnoreUseItemDuringBuff (refused while the same buff runs) and
## CannotUseBuffGroup (refused while a buff of that group runs).
const BUFF_ITEM_RULE_UNITS: Dictionary={"IgnoreUseItemDuringBuff":"TrueFalse","CannotUseBuffGroup":"BuffGroupID"}
const ACCELERATION_ITEM_UNITS: Dictionary={"ConsumeTerritoryClassID":"ConsumeTerritoryClassID","SpellMaterialTypeID":"SpellMaterialTypeID"}

static func run_sprite_level(effect: Dictionary) -> int:
	var bonus: Dictionary=effect.get("bonus",{})
	if str(effect.get("type",{}).get("Name",""))!="RunSpritePoint" or not integer(bonus.get("Value")) or int(bonus.Value)<=0:return 0
	if not integer(bonus.get("BonusApplicationTypeID")) or not integer(bonus.get("BonusApplicationTargetID")):return 0
	var application: Dictionary=effect.get("application_type",{})
	if application.is_empty():application=SOURCE.row("BonusApplicationType",int(bonus.BonusApplicationTypeID))
	if str(application.get("Name",""))!="RunSpriteLevel":return 0
	var link: Dictionary=effect.get("link",{})
	for key: String in ["CharacterLevel","CharacterClass","MinSpellLevel"]:
		if link.get(key,0)!=0:return 0
	return maxi(0,int(bonus.BonusApplicationTargetID))

## Highest acceleration stage of a buff graph, 0 when it is not one.
static func acceleration_stage(graph: Dictionary) -> int:
	var stage: int=0
	for effect: Dictionary in graph.get("bonuses",[]):stage=maxi(stage,run_sprite_level(effect))
	return stage

## Item rows a lucky bag may carry. ResetAutoSlotByEmpty (TrueFalse) clears the
## auto-use slot when the stack runs out; a bag can only sit in one with an
## AutoUseRegistrable row, which is not admitted here (it still blocks), so
## the flag has nothing to clear and is satisfied as it stands.
const BAG_UNITS={"LuckyBagClassID":"LuckyBagClassID","ResetAutoSlotByEmpty":"TrueFalse"}
static func bag_flags_valid(rows: Array) -> bool:
	for row: Dictionary in rows:
		if str(row.get("bonus_type",{}).get("Name",""))=="ResetAutoSlotByEmpty" and whole(row.get("bonus",{}).get("Value")) not in [0,1]:return false
	return true

static func described_event_box(definition: Dictionary) -> Dictionary:
	var raw: Dictionary = definition.original_item
	var rule: Array = preload("res://scripts/loot/native_event_boxes523.gd").RULES.get(int(raw.ID),[])
	if rule.is_empty() or rule[0] != raw.get("StoryDescID"):
		return {}
	var rows: Array = definition.item_bonus
	if rows.size() != 1 or delete_time_stamp(rows[0]) <= 0:
		return {}
	var spec := consume_metadata(rows,raw,definition.category,{},false)
	if not spec.blocked_reasons.is_empty(): return {}
	var rewards := []
	var omitted := []
	for output: Array in rule[1]:
		var id: int = output[0]
		if output[3] == -1:
			if not preload("res://scripts/quests/retired_quest_items523.gd").IDS.has(id): return {}
			omitted.append(id)
			continue
		rewards.append({"item_class_id":id,"amount":output[1],"enchant":output[2],"class_ids":[output[3]] if output[3] > 0 else [],"bless_raw":1,"entity_type_id":1})
	if rewards.is_empty(): return {}
	spec.merge({"kind":"source_event_box","source_snapshot":"patch523","source_item_class_id":int(raw.ID),
		"story_desc_id":int(raw.StoryDescID),"source_item_bonus_ids":[rows[0].ID],"consume_delay_ms":0,
		"rewards":rewards,"omitted_quest_ids":omitted,"activation_status":"unrestricted",
		"approximation":"원본 설명을 따른 발록 이벤트 구성품 · 서버 지급 대상 ID와 일반 축복은 TWILIGHT 추정",
		"item_requirements":{"targetting_type_id":raw.TargettingTypeID,"service_region_code":raw.ServiceRegionCode,"can_use_when_invisible":raw.CanUseWhenInvisible}},true)
	return spec

# Same public compiler _source_reward_bag_spec contract, supplied by the
# existing ItemData -> RewardData graph. This does not grant any reward.
## The public helper retains its original evidence by default. record() drops
## these entity copies before returning, so its private false path avoids only
## those disposable copies; every source join and validation below still runs.
static func reward_bag(definition: Dictionary, retain_source_entities: bool = true) -> Dictionary:
	var rows: Array=definition.get("item_bonus",[]);var refs: Array=[]
	for row: Dictionary in rows:
		if row.get("bonus_type",{}).get("Name")=="LuckyBagClassID":refs.append(row)
	if refs.size()!=1 or refs[0].get("unit",{}).get("Name")!="LuckyBagClassID" or not integer(refs[0].get("bonus",{}).get("Value")):return {}
	var id: int=int(refs[0].bonus.Value);var graphs: Array=[]
	for reference: Dictionary in definition.get("source_typed_references",[]):
		if reference.get("item_bonus_id")==refs[0].ID and reference.get("id")==id and reference.get("bag") is Dictionary:graphs.append(reference.bag)
	if graphs.size()!=1:return {}
	var graph: Dictionary=graphs[0];var bag: Dictionary=graph.get("lucky_bag_class",{})
	if graph.get("identity")!=SOURCE.identity() or graph.get("join_complete")!=true or bag.get("ID")!=id or graph.get("entities",[]).is_empty() or not SOURCE.declared_exclusion("LuckyBagClass",bag).is_empty():return {}
	var selectable: int=0
	for entity: Dictionary in graph.entities:
		if whole(entity.get("row",{}).get("LuckyBagEntityTypeID"))==3:selectable+=1
	if selectable>0:
		if selectable!=graph.entities.size():return {}
		return selectable_bag(definition,graph,label(definition.original_item.get("StoryDescID")),_active_classes(),func(item_id: int) -> Array:return SOURCE.related("ItemEquipSlot","ItemClassID",item_id),func(table: String,row: Dictionary) -> Dictionary:return SOURCE.declared_exclusion(table,row))
	var spec: Dictionary=consume_metadata(rows,definition.original_item,definition.category,BAG_UNITS,false)
	if spec.get("consume_delay_ms")==null:spec.erase("consume_delay_ms")
	if APPROX_BAG_ROWS:_approx_bag_rows(rows,spec)
	var reasons: Array=spec.blocked_reasons;var distribution: Array=[];var active: Dictionary={};var domain: Array=[]
	if not bag_flags_valid(rows):reasons.append("unsupported_item_bonus_unit_or_value:ResetAutoSlotByEmpty")
	active = _active_classes()
	for row: Dictionary in definition.get("class_rows",[]):
		if not integer(row.get("ClassID")):distribution.append("unsupported_lucky_bag_root_class");continue
		if int(row.ClassID) not in domain:domain.append(int(row.ClassID))
	if domain.is_empty():domain=active.keys()
	domain.sort()
	for class_id: int in domain:
		if not active.has(class_id):distribution.append("unsupported_lucky_bag_root_class")
	var rewards: Array=[];var linked: Array=[];var types: Dictionary={};var weighted: Array=[];var dropped: Array=[]
	for entity: Dictionary in graph.entities:
		var row: Dictionary=entity.get("row",{});var type: Dictionary=entity.get("entity_type",{});var item: Dictionary=entity.get("item_class",{})
		if not integer(row.get("LuckyBagEntityTypeID")) or int(row.LuckyBagEntityTypeID) not in [0,1]:return {}
		var kind: int=int(row.LuckyBagEntityTypeID);types[kind]=true
		if type.get("ID")!=kind or type.get("Name")!=({0:"Probability",1:"IsGiven"}[kind]):distribution.append("unsupported_lucky_bag_entity_type")
		if not SOURCE.declared_exclusion("LuckyBagEntityView",row).is_empty() or not SOURCE.declared_exclusion("LuckyBagEntityType",type).is_empty():reasons.append("source_declared_bag_entity_exclusion")
		var classes: Array=[];var limits: Array=[]
		for limit: Dictionary in entity.get("class_limits",[]):
			var raw: Dictionary=limit.get("row",{});var character: Dictionary=limit.get("character_class",{})
			if not integer(raw.get("ClassID")) or character.get("ID")!=raw.get("ClassID"):distribution.append("unsupported_lucky_bag_entity_class");continue
			classes.append(int(raw.ClassID))
			if retain_source_entities:
				var original: Dictionary=raw.duplicate(true);original["class"]=character;limits.append(original)
		if (row.get("LimitClass")==10000 and not classes.is_empty()) or (row.get("LimitClass")!=10000 and whole(row.get("LimitClass")) not in classes):distribution.append("unresolved_lucky_bag_class_limit")
		for class_id: int in classes:
			if not active.has(class_id):distribution.append("unsupported_lucky_bag_entity_class")
		var eligible: bool=classes.is_empty()
		for class_id: int in classes:
			if class_id in domain:eligible=true
		var positive: bool=kind==1 or (integer(row.get("Probability")) and int(row.Probability)>0)
		# TWILIGHT 근사 (사용자 지시 2026-11-16 "근사치로 다 넣어", docs/items523_remaining_missing_rules.md 18):
		# a test/dummy reward item is dropped from the box instead of keeping the box;
		# the remaining probability rows are drawn over their own total.
		# The original entity stays in source_entities (complete evidence); only the reward is left out.
		var excluded_item: bool=item.get("TestItem")!=false or not SOURCE.declared_exclusion("ItemClass",item).is_empty()
		var substitute: Dictionary=_substitute_for(item) if excluded_item and APPROX_BAG_SUBSTITUTE else {}
		if not substitute.is_empty():excluded_item=false

		if excluded_item and APPROX_BAG_DROP_TEST_REWARDS:
			if retain_source_entities:
				var kept: Dictionary=row.duplicate(true);kept["entity_type"]=type.duplicate(true);kept["class_limits"]=limits;kept["approx_dropped"]=true;linked.append(kept)
			dropped.append(row.get("ItemClassID"))
			continue
		if eligible and positive and excluded_item:reasons.append("source_test_or_excluded_reward_item")
		var enchant: Variant=row.get("ItemEnchant");var level_ok: bool=integer(enchant) and int(enchant)>=0
		if substitute.has("item_class_id"):item=SOURCE.row("ItemClass",int(substitute.item_class_id))
		if level_ok and int(enchant)>0:
			var slots: Dictionary={};var equip_rows: Array=SOURCE.related("ItemEquipSlot","ItemClassID",int(item.get("ID",0)))
			if equip_rows.is_empty():level_ok=false
			for equip: Dictionary in equip_rows:
				var slot: Dictionary=SOURCE.row("EquipSlot",int(equip.get("EquipSlotID",-1)));var name_value: String=str(slot.get("Name",""));slots[equip.get("EquipSlotID")]=true
				if not SLOT_MAP.has(name_value) or (name_value=="DominationStone" and equip.get("EquipSlotID")!=293):level_ok=false
			if slots.size()!=1:level_ok=false
		if not integer(row.get("ItemAmount")) or int(row.ItemAmount)<1 or whole(row.get("ItemBlessCodeID")) not in [1,2,3] or not level_ok:reasons.append("unsupported_lucky_bag_reward_amount_or_variant")
		if retain_source_entities:
			var original: Dictionary=row.duplicate(true);original["entity_type"]=type.duplicate(true);original["class_limits"]=limits;linked.append(original)
		var reward: Dictionary={"source_entity_id":row.get("ID"),"item_class_id":row.get("ItemClassID"),"amount":row.get("ItemAmount"),"bless_raw":row.get("ItemBlessCodeID"),"enchant":enchant,"class_ids":classes,"entity_type_id":kind,"entity_type":type.get("Name"),"probability_raw":row.get("Probability")}
		if substitute.has("item_class_id"):reward["approx_substituted_from"]=row.get("ItemClassID");reward["item_class_id"]=float(substitute.item_class_id)
		elif substitute.has("card_id"):reward["approx_card"]=substitute.duplicate(true)
		rewards.append(reward)
		if kind==0:weighted.append(reward)
	var totals: Dictionary={};var renormalized: bool=false
	if not weighted.is_empty():
		if domain.is_empty():distribution.append("unresolved_lucky_bag_source_class_scope")
		for reward: Dictionary in weighted:
			if not integer(reward.probability_raw) or int(reward.probability_raw)<0:distribution.append("invalid_lucky_bag_probability")
		for class_id: int in domain:
			var total: int=0
			for reward: Dictionary in weighted:
				if (reward.class_ids.is_empty() or class_id in reward.class_ids) and integer(reward.probability_raw) and int(reward.probability_raw)>=0:total+=int(reward.probability_raw)
			totals[str(class_id)]=total
			# TWILIGHT 근사: a class total other than 10,000,000 (or one reduced by a
			# dropped test reward) is drawn over its own total (renormalized).
			# TWILIGHT 근사 (2): a class with no row of its own draws from every row.
			if total==0 and APPROX_BAG_RENORMALIZE and APPROX_BAG_ROWS:
				var whole_total: int=0
				for reward: Dictionary in weighted:
					if integer(reward.probability_raw) and int(reward.probability_raw)>0:whole_total+=int(reward.probability_raw)
				if whole_total>0:
					if not spec.has("approx_class_pool"):spec["approx_class_pool"]=[]
					spec.approx_class_pool.append(class_id);totals[str(class_id)]=whole_total;renormalized=true;continue

			if total!=10000000 and not (APPROX_BAG_RENORMALIZE and total>0):distribution.append("incomplete_lucky_bag_probability_for_class:"+str(class_id))
			elif total!=10000000:renormalized=true
	var unique: Array=[]
	for reason: String in reasons+distribution:
		if reason not in unique:unique.append(reason)
	spec["kind"]="guaranteed_bag" if weighted.is_empty() else ("source_weighted_bag" if types.size()==1 else "mixed_rewards_bag")
	spec["source_snapshot"]="patch523";spec["source_item_class_id"]=definition.original_item.ID;spec["lucky_bag_class_id"]=id;spec["original_lucky_bag_class"]=bag.duplicate(true);spec["source_entities"]=linked;spec["rewards"]=rewards;spec["source_item_bonus_ids"]=[]
	for row: Dictionary in rows:spec.source_item_bonus_ids.append(row.ID)
	spec["item_requirements"]={"targetting_type_id":definition.original_item.get("TargettingTypeID"),"service_region_code":definition.original_item.get("ServiceRegionCode",""),"can_use_when_invisible":definition.original_item.get("CanUseWhenInvisible",false)}
	spec["activation_status"]="unrestricted" if unique.is_empty() else "blocked";spec["blocked_reasons"]=unique
	if not weighted.is_empty():
		spec["class_probability_totals"]=totals;spec["source_class_domain"]=domain;spec["source_class_domain_origin"]="ItemClassLimit" if not definition.get("class_rows",[]).is_empty() else "Class.CanCreateClient";spec["reward_selection_model"]="local_single_weighted_draw";spec["random_draw_count"]=1;spec["draw_count_origin"]="local_policy_not_source_count";spec["selection_configuration_key"]="patch523_reward_bag_draw_count"
		if distribution.is_empty():spec["source_probability_denominator"]=10000000
		if distribution.is_empty() and renormalized:spec["approx_renormalized"]=true
	if not dropped.is_empty():spec["approx_dropped_test_rewards"]=dropped
	if rewards.is_empty() and spec.activation_status=="unrestricted":spec.activation_status="blocked";spec.blocked_reasons=["approx_all_rewards_dropped"]
	return spec

## TWILIGHT 근사 (2): the bag's own rows that the opening path did not accept.
##  - APPROX_BAG_IGNORED rows: ignored (listed in approx_ignored_rows);
##  - UsageInterval / ClassUsageInterval (Seconds; direct or BonusApplicationType
##    314 Account — one offline account) → reuse wait (consume_delay_ms);
##  - InfiniteAmount 1 → the bag is not consumed (approx_reusable), as the
##    quest/quick-slot owners already read the same column (quest_reusable523);
##  - LuckyBagLimitedItemPossession (BonusApplicationType 5 = ItemClass) → the bag
##    is refused while that many of the target item are owned (approx_possession_limits).
static func _approx_bag_rows(rows: Array, spec: Dictionary) -> void:
	var handled: Dictionary={};var ignored: Array=[];var limits: Array=[];var wait: int=0
	for row: Dictionary in rows:
		var name_value: String=str(row.get("bonus_type",{}).get("Name",""));var bonus: Dictionary=row.get("bonus",{})
		var unit: String=str(row.get("unit",{}).get("Name",""));var at: int=whole(bonus.get("BonusApplicationTypeID",0)) if integer(bonus.get("BonusApplicationTypeID",0)) else -1
		if name_value in APPROX_BAG_IGNORED:ignored.append(name_value);handled[name_value]=true
		elif name_value in ["UsageInterval","ClassUsageInterval"] and unit=="Seconds" and integer(bonus.get("Value")) and int(bonus.Value)>0 and at in [0,314] and row.get("IsPossession")!=true:
			wait=maxi(wait,int(bonus.Value));handled[name_value]=true
		elif name_value=="InfiniteAmount" and integer(bonus.get("Value")) and int(bonus.Value)==1:spec["approx_reusable"]=true;handled[name_value]=true
		elif name_value=="LuckyBagLimitedItemPossession" and at==5 and integer(bonus.get("Value")) and int(bonus.Value)>0 and integer(bonus.get("BonusApplicationTargetID")):
			limits.append({"item_class_id":int(bonus.BonusApplicationTargetID),"max":int(bonus.Value)});handled[name_value]=true
	if handled.is_empty():return
	var kept: Array=[]
	for reason: String in spec.get("blocked_reasons",[]):
		var name_value: String=reason.get_slice(":",1) if reason.contains(":") else ""
		if reason=="source_infinite_amount_not_supported" and handled.has("InfiniteAmount"):continue
		if (reason.begins_with("unsupported_item_bonus:") or reason.begins_with("conditional_or_possession_item_bonus:")) and handled.has(name_value):continue
		kept.append(reason)
	spec.blocked_reasons=kept
	if wait>0:spec["consume_delay_ms"]=maxi(int(spec.get("consume_delay_ms",0)),wait*1000);spec["approx_reuse_seconds"]=wait
	if not ignored.is_empty():spec["approx_ignored_rows"]=ignored
	if not limits.is_empty():spec["approx_possession_limits"]=limits

## A non-test ItemClass whose functional row (SUBSTITUTE_TYPES) equals the test
## item's and that the game still has, or the card itself for a test card item
## (BuffCardDrawer, deck 1/2/98).
static func _substitute_for(item: Dictionary) -> Dictionary:
	var identity: String=str(SOURCE.identity().get("source_sha256",""))
	if identity.is_empty() or not integer(item.get("ID")):return {}
	if _substitutes_identity!=identity:
		_substitutes={};_substitutes_identity=identity
		var types: Dictionary={}
		for row: Dictionary in SOURCE.rows("BonusType"):
			if str(row.get("Name","")) in SUBSTITUTE_TYPES:types[int(row.ID)]=str(row.Name)
		# Select both joins in source order. The first matching group still
		# wins, and that group's lowest usable original item remains the pick.
		var bonuses: Dictionary={}
		for row: Dictionary in SOURCE.rows_matching("Bonus","BonusTypeID",types):
			if int(row.get("BonusApplicationTypeID",0))==0:bonuses[int(row.ID)]=types[int(row.BonusTypeID)]+":"+str(int(row.Value))
		for row: Dictionary in SOURCE.rows_matching("ItemBonus","BonusID",bonuses):
			if row.get("IsPossession")==true:continue
			var key: String=bonuses[int(row.BonusID)];var owner: Dictionary=SOURCE.row("ItemClass",int(row.ItemClassID))
			var test: bool=owner.get("TestItem")!=false or not SOURCE.declared_exclusion("ItemClass",owner).is_empty() or not str(owner.get("ServiceRegionCode","")).is_empty()
			if not _substitutes.has(key):_substitutes[key]={"items":[],"test":{}}
			if test:_substitutes[key].test[int(row.ItemClassID)]=true
			else:_substitutes[key].items.append(int(row.ItemClassID))
		for key: String in _substitutes:_substitutes[key].items.sort()
	for key: String in _substitute_keys(int(item.ID)):
		var entry: Dictionary=_substitutes[key]
		# A removed item (event label, deletion date) would keep the whole box
		# closed; the original pool names an ordinary card, not that item.
		for id: int in entry.items:
			if not RETIRED_ITEMS.item(id) and not RETIRED_ITEMS.REMOVED.item(id):return {"item_class_id":id,"by":key}
		if key.begins_with("BuffCardID:"):
			var card: Dictionary=SOURCE.row("BuffCard",int(key.get_slice(":",1)))
			var deck: Variant=whole(card.get("BuffCardDeckID"))
			if CARD_DECKS.has(deck) and SOURCE.declared_exclusion("BuffCard",card).is_empty():return {"card_id":int(card.ID),"card_kind":CARD_DECKS[deck][1],"deck_id":deck,"by":key}
		if not entry.items.is_empty():return {"item_class_id":int(entry.items[0]),"by":key}
	return {}

## The groups that name a test item, in their order. A box asks for each of its
## entries: looking through every group each time took most of the reading of a
## world boss box (97 of 138 ms on a PC).
static var _substitute_groups: Dictionary = {} # test item ID -> [group keys]
static var _substitute_groups_of: Dictionary = {} # the index they were read from
static func _substitute_keys(item_id: int) -> Array:
	if not is_same(_substitute_groups_of,_substitutes):
		_substitute_groups={};_substitute_groups_of=_substitutes
		for key: String in _substitutes:
			for id: int in _substitutes[key].test:_substitute_groups.get_or_add(id,[]).append(key)
	return _substitute_groups.get(item_id,[])

## How many entries the item's own original description says are chosen
## ("다음 아이템 중 1종 선택 획득"): the one count it states, or 0 when it states
## none or more than one different count. Line breaks/spaces inside the
## phrase are ignored ("1종\n선택").
static func described_selection_count(text: String) -> int:
	var compact: String=""
	for index: int in range(text.length()):
		var character: String=text[index]
		if character not in [" ","\n","\r","\t"]:compact+=character
	var pattern:=RegEx.create_from_string("(?<![0-9])([0-9]+)종(?:을|를)?선택")
	var counts: Dictionary={}
	for found: RegExMatch in pattern.search_all(compact):counts[int(found.get_string(1))]=true
	return int(counts.keys()[0]) if counts.size()==1 else 0

## A lucky bag whose LuckyBagEntityView rows are all LuckyBagEntityType 3
## "Selectable": the player picks entries instead of a draw. The count comes
## from the item's original description (LuckyBagClass has no count column);
## each choice is the row's own item, amount, ItemBlessCodeID and ItemEnchant.
## Nothing is removed from the original list: one ineligible entry blocks it.
## `equip_slots(item_id)` and `exclusion(table,row)` read the original rows
## (synthetic in tests).
static func selectable_bag(definition: Dictionary,graph: Dictionary,description: String,active: Dictionary,equip_slots: Callable,exclusion: Callable) -> Dictionary:
	var rows: Array=definition.get("item_bonus",[]);var bag: Dictionary=graph.get("lucky_bag_class",{})
	var spec: Dictionary=consume_metadata(rows,definition.original_item,definition.category,BAG_UNITS,false)
	if spec.get("consume_delay_ms")==null:spec.erase("consume_delay_ms")
	var reasons: Array=spec.blocked_reasons;var domain: Array=[]
	if not bag_flags_valid(rows):reasons.append("unsupported_item_bonus_unit_or_value:ResetAutoSlotByEmpty")
	for row: Dictionary in definition.get("class_rows",[]):
		if not integer(row.get("ClassID")):reasons.append("unsupported_lucky_bag_root_class");continue
		if int(row.ClassID) not in domain:domain.append(int(row.ClassID))
	if domain.is_empty():domain=active.keys()
	domain.sort()
	for class_id: int in domain:
		if not active.has(class_id):reasons.append("unsupported_lucky_bag_root_class")
	var count: int=described_selection_count(description)
	if count!=1:reasons.append("unresolved_lucky_bag_selection_count")
	var rewards: Array=[];var linked: Array=[]
	for entity: Dictionary in graph.get("entities",[]):
		var row: Dictionary=entity.get("row",{});var type: Dictionary=entity.get("entity_type",{});var item: Dictionary=entity.get("item_class",{})
		if whole(type.get("ID"))!=3 or type.get("Name")!="Selectable":reasons.append("unsupported_lucky_bag_entity_type")
		if not exclusion.call("LuckyBagEntityView",row).is_empty() or not exclusion.call("LuckyBagEntityType",type).is_empty():reasons.append("source_declared_bag_entity_exclusion")
		var classes: Array=[];var limits: Array=[]
		for limit: Dictionary in entity.get("class_limits",[]):
			var raw: Dictionary=limit.get("row",{});var character: Dictionary=limit.get("character_class",{})
			if not integer(raw.get("ClassID")) or character.get("ID")!=raw.get("ClassID"):reasons.append("unsupported_lucky_bag_entity_class");continue
			classes.append(int(raw.ClassID));var original: Dictionary=raw.duplicate(true);original["class"]=character;limits.append(original)
		if (whole(row.get("LimitClass"))==10000 and not classes.is_empty()) or (whole(row.get("LimitClass"))!=10000 and whole(row.get("LimitClass")) not in classes):reasons.append("unresolved_lucky_bag_class_limit")
		for class_id: int in classes:
			if not active.has(class_id):reasons.append("unsupported_lucky_bag_entity_class")
		var eligible: bool=classes.is_empty()
		for class_id: int in classes:
			if class_id in domain:eligible=true
		if eligible and (item.get("TestItem")!=false or not exclusion.call("ItemClass",item).is_empty()):reasons.append("source_test_or_excluded_reward_item")
		var enchant: Variant=row.get("ItemEnchant");var level_ok: bool=integer(enchant) and int(enchant)>=0
		if level_ok and int(enchant)>0:
			var slots: Dictionary={};var equip_rows: Array=equip_slots.call(int(item.get("ID",0)))
			if equip_rows.is_empty():level_ok=false
			for equip: Dictionary in equip_rows:
				var slot: Dictionary=SOURCE.row("EquipSlot",int(equip.get("EquipSlotID",-1))) if not equip.has("slot") else equip.slot
				var name_value: String=str(slot.get("Name",""));slots[whole(equip.get("EquipSlotID"))]=true
				if not SLOT_MAP.has(name_value) or (name_value=="DominationStone" and whole(equip.get("EquipSlotID"))!=293):level_ok=false
			if slots.size()!=1:level_ok=false
		if not integer(row.get("ItemAmount")) or int(row.ItemAmount)<1 or whole(row.get("ItemBlessCodeID")) not in [1,2,3] or not level_ok:reasons.append("unsupported_lucky_bag_reward_amount_or_variant")
		var original_row: Dictionary=row.duplicate(true);original_row["entity_type"]=type.duplicate(true);original_row["class_limits"]=limits;linked.append(original_row)
		rewards.append({"source_entity_id":whole(row.get("ID")),"item_class_id":whole(row.get("ItemClassID")),"amount":whole(row.get("ItemAmount")),"bless_raw":whole(row.get("ItemBlessCodeID")),"enchant":whole(enchant),"class_ids":classes,"entity_type_id":3,"entity_type":"Selectable"})
	var counts: Dictionary={}
	for class_id: int in domain:
		var options: int=0
		for reward: Dictionary in rewards:
			if reward.class_ids.is_empty() or class_id in reward.class_ids:options+=1
		counts[str(class_id)]=options
		if options==0:reasons.append("no_eligible_lucky_bag_selection_for_source_class")
	var unique: Array=[]
	for reason: String in reasons:
		if reason not in unique:unique.append(reason)
	spec["kind"]="source_selectable_bag";spec["source_snapshot"]="patch523";spec["source_item_class_id"]=definition.original_item.ID;spec["lucky_bag_class_id"]=bag.get("ID");spec["original_lucky_bag_class"]=bag.duplicate(true)
	spec["select_max_count"]=count;spec["select_count_origin"]="ItemClass.StoryDescID";spec["select_count_description"]=description
	spec["source_entities"]=linked;spec["rewards"]=rewards;spec["source_class_domain"]=domain;spec["class_eligible_option_counts"]=counts;spec["selection_model"]="explicit_source_entity_choice";spec["source_item_bonus_ids"]=[]
	for row: Dictionary in rows:spec.source_item_bonus_ids.append(row.ID)
	spec["item_requirements"]={"targetting_type_id":definition.original_item.get("TargettingTypeID"),"service_region_code":definition.original_item.get("ServiceRegionCode",""),"can_use_when_invisible":definition.original_item.get("CanUseWhenInvisible",false)}
	spec["activation_status"]="unrestricted" if unique.is_empty() else "blocked";spec["blocked_reasons"]=unique
	return spec

# The original Korean StoryDesc for each of these selectors explicitly says
# pick one at use. Do not infer a global meaning for timing enum 2: pin
# each complete graph. The NC 2024-12-04 notice corroborates the 10,000-coin
# fishing exchange box (https://lounge.plaync.com/feed/17105).
const COIN_SELECTION_TIMING := {
	307781: {"desc":2066161,"root":328581,"group":10661,"amount":10000,"choices":{50971:[328591,3631],50981:[328601,3242],50991:[328611,3252],51001:[328621,246058]}},
	289702: {"desc":1844122,"root":298912,"group":9152,"amount":1,"choices":{44642:[298872,289842],44652:[298882,289862],44662:[298892,289852],44672:[298902,289872]}},
	# This root is timing 2 but its exact four subordinate boxes are timing 1.
	307971: {"desc":2067791,"root":328841,"group":10671,"amount":1,"child_timing":1,"choices":{51011:[328801,307931],51021:[328811,307941],51031:[328821,307951],51041:[328831,307961]}},
}

static func coin_selection_timing_at_use(definition: Dictionary,graph: Dictionary,root: Dictionary) -> int:
	var source: Dictionary=COIN_SELECTION_TIMING.get(whole(definition.original_item.get("ID")),{})
	if source.is_empty() or definition.original_item.get("StoryDescID")!=source.desc:return 0
	var description: String=label(source.desc)
	if not description.contains("사용 시") or described_selection_count(description)!=1:return 0
	if root.get("ID")!=source.root or root.get("RewardTypeID")!=111 or root.get("RewardClassID")!=source.group or root.get("Amount")!=1 or root.get("RewardGetTimeTypeID")!=2 or root.get("CharacterClassID")!=0:return 0
	var group: Dictionary=graph.get("selections",{}).get(str(source.group),{})
	if group.get("row",{}).get("ID")!=source.group or group.get("row",{}).get("SelectMaxCount")!=1:return 0
	var expected: Dictionary=source.choices.duplicate()
	for edge: Dictionary in group.get("entities",[]):
		var entity: Dictionary=edge.get("row",{})
		if not integer(entity.get("ID")):return 0
		var entity_id: int=int(entity.ID);var ids: Array=expected.get(entity_id,[])
		if ids.is_empty() or entity.get("SelectRewardID")!=source.group or entity.get("RewardID")!=ids[0]:return 0
		var child: Dictionary=graph.get("rewards",{}).get(str(ids[0]),{});var row: Dictionary=child.get("row",{})
		if row.get("ID")!=ids[0] or row.get("RewardTypeID")!=2 or row.get("RewardClassID")!=ids[1] or row.get("Amount")!=source.amount or row.get("RewardGetTimeTypeID")!=source.get("child_timing",2) or row.get("CharacterClassID")!=0 or row.get("ItemBlessCodeID")!=1 or child.get("item_class",{}).get("TestItem")!=false:return 0
		expected.erase(entity_id)
	return int(source.desc) if expected.is_empty() else 0

static func selectable_rule(node: Dictionary,active: Dictionary,reasons: Array,timing: int=1,display_only_test_wrapper: bool=false) -> void:
	var row: Dictionary=node.get("row",{})
	for pair: Array in [["RewardGetTimeTypeID",timing],["RewardEnhancementTypeID",1],["Ranking",0]]:
		if not integer(row.get(pair[0])) or int(row[pair[0]])!=pair[1]:reasons.append("unsupported_select_reward_rule:"+pair[0])
	for key: String in ["UseImmediately","ClanOnly"]:
		if not row.get(key) is bool or row[key]!=false:reasons.append("unsupported_select_reward_rule:"+key)
	if not node.get("attributes",[]).is_empty():reasons.append("unsupported_select_reward_attributes")
	var id: Variant=row.get("CharacterClassID")
	if not integer(id) or (int(id)!=0 and not active.has(int(id))):reasons.append("unsupported_select_reward_class")
	if (node.get("excluded",false) and not display_only_test_wrapper) or not SOURCE.declared_exclusion("Reward",row).is_empty():reasons.append("source_excluded_select_reward")

# The original StoryDesc gives one guaranteed material + one selected item,
# and the two branch DescIDs independently label the roles in Korean.
# No other ComplexRewardType, multi-branch or random case is admitted.
const COMPLEX_PAIRED_SELECT := {
	164623:[134593,33,963883,160463,22,3],
	164633:[134613,43,963913,160463,23,4],
	167404:[138714,74,981844,155994,9,4],
	167424:[138724,84,981904,155994,22,3],
}

static func complex_selectable_reward(definition: Dictionary) -> Dictionary:
	var raw: Dictionary=definition.original_item
	var source: Array=COMPLEX_PAIRED_SELECT.get(whole(raw.get("ID")),[])
	if source.is_empty() or raw.get("StoryDescID")!=source[2]:return {}
	var story: String=label(source[2])
	if not story.contains("사용 시") or not story.contains("1종") or not story.replace(" ","").contains("x"+str(source[4])+"개"):return {}
	var rows: Array=definition.get("item_bonus",[]);var refs: Array=[]
	for row: Dictionary in rows:
		if row.get("bonus_type",{}).get("Name")=="ComplexRewardClassID":refs.append(row)
	if refs.size()!=1 or refs[0].get("bonus",{}).get("Value")!=source[0]:return {}
	var graph: Dictionary={}
	for ref: Dictionary in definition.get("source_typed_references",[]):
		if ref.get("item_bonus_id")==refs[0].ID and ref.get("id")==source[0]:graph=ref.get("reward",{})
	if graph.get("identity")!=SOURCE.identity() or graph.get("join_complete")!=true:return {}
	var root_node: Dictionary=graph.get("rewards",{}).get(str(source[0]),{});var root: Dictionary=root_node.get("row",{})
	if root.get("ID")!=source[0] or root.get("RewardTypeID")!=124 or root_node.get("reward_type",{}).get("Name")!="ComplexReward" or root.get("RewardClassID")!=source[1] or root.get("CharacterClassID")!=0 or root.get("Amount")!=0:return {}
	var group: Dictionary=graph.get("complex_groups",{}).get(str(source[1]),{})
	if group.get("row",{}).get("ID")!=source[1] or group.get("groups",[]).size()!=2:return {}
	var active: Dictionary=_active_classes();var domain: Array=[]
	for row: Dictionary in definition.get("class_rows",[]):
		if integer(row.get("ClassID")) and int(row.ClassID) not in domain:domain.append(int(row.ClassID))
	if domain.is_empty():domain=active.keys()
	domain.sort()
	if domain.is_empty():return {}
	for class_id: int in domain:
		if not active.has(class_id):return {}
	var spec: Dictionary=consume_metadata(rows,raw,definition.category,{"ComplexRewardClassID":"RewardID","UIShowFilter":"Value"},false)
	if spec.get("consume_delay_ms")==null:spec.erase("consume_delay_ms")
	var reasons: Array=spec.blocked_reasons
	selectable_rule(root_node,active,reasons)
	var fixed: Array=[];var choices: Array=[];var linked: Array=[];var ids: Dictionary={}
	for branch: Dictionary in group.groups:
		var branch_row: Dictionary=branch.get("row",{});var role: int=whole(branch_row.get("ComplexRewardTypeID"))
		if role not in [4,14] or branch_row.get("ComplexRewardGroupID")!=source[1] or branch_row.get("MaxCount")!=1:return {}
		if label(branch_row.get("DescID"))!=("확정 보상" if role==4 else "선택 보상"):return {}
		var entities: Array=branch.get("entities",[])
		if entities.size()!=(1 if role==4 else int(source[5])):return {}
		for edge: Dictionary in entities:
			var entity: Dictionary=edge.get("row",{})
			if not integer(entity.get("ID")) or not integer(entity.get("RewardID")):return {}
			var entity_id: int=int(entity.ID)
			if entity_id<=0 or ids.has(entity_id) or entity.get("ComplexRewardID")!=branch_row.get("ID") or entity.get("Probability")!=0:return {}
			ids[entity_id]=true
			var child: Dictionary=graph.get("rewards",{}).get(str(whole(entity.get("RewardID"))),{});var original: Dictionary=child.get("row",{});var item: Dictionary=child.get("item_class",{})
			if original.get("ID")!=entity.get("RewardID") or original.get("RewardTypeID")!=2 or child.get("reward_type",{}).get("Name")!="Item" or original.get("CharacterClassID")!=0 or item.get("TestItem")!=false or item.get("ID")!=original.get("RewardClassID") or whole(original.get("Amount"))<1 or whole(original.get("ItemBlessCodeID")) not in [1,2,3]:return {}
			if not SOURCE.declared_exclusion("ItemClass",item).is_empty():return {}
			selectable_rule(child,active,reasons)
			var needs: bool=not SOURCE.related("ItemEquipSlot","ItemClassID",int(item.ID)).is_empty()
			var reward: Dictionary={"source_entity_id":entity_id,"reward_id":original.ID,"item_class_id":item.ID,"amount":original.Amount,"bless_raw":original.ItemBlessCodeID,"class_ids":[],"enchant":null,"requires_local_initial_enchant_rule":needs}
			if role==4:
				if item.ID!=source[3] or original.Amount!=source[4] or needs:return {}
				fixed.append(reward)
			else:
				if original.Amount!=1 or not needs:return {}
				choices.append(reward)
				var detail: Dictionary=entity.duplicate(true);detail["reward"]=original.duplicate(true);linked.append(detail)
	if fixed.size()!=1 or choices.size()!=source[5]:return {}
	spec.merge({"kind":"source_selectable_reward","source_snapshot":"patch523","source_item_class_id":raw.ID,"reward_id":root.ID,"original_reward":root_node.duplicate(true),"select_reward_id":group.row.ID,"original_select_reward":group.row.duplicate(true),"source_complex_reward":true,"select_max_count":1,"source_entities":linked,"rewards":choices,"fixed_rewards":fixed,"source_class_domain":domain,"selection_model":"explicit_source_entity_choice_with_fixed_reward","source_item_bonus_ids":[],"local_rule_required":"select_reward_initial_enchant","source_initial_enchant":null,"initial_enchant_configuration_key":"patch523_select_reward_initial_enchant","item_requirements":{"targetting_type_id":raw.get("TargettingTypeID"),"service_region_code":raw.get("ServiceRegionCode",""),"can_use_when_invisible":raw.get("CanUseWhenInvisible",false)},"activation_status":"unrestricted" if reasons.is_empty() else "blocked"})
	for row: Dictionary in rows:spec.source_item_bonus_ids.append(row.ID)
	return spec

## The two non-test complex card boxes have an authored description for each
## branch. Type 4 grants its fixed row and type 14 selects one from its lane.
## ItemClass and Reward still determine whether the outcome is a physical item.
const COMPLEX_CARD_BOXES := {
	164643: {
		"root": 134623, "group": 53, "story": 963943,
		"description_checks": ["필리아의성장물약x140개", "29종중1종"],
		"branches": {
			123: {"role": 4, "desc": 965623, "rows": 1, "item": 160463, "amount": 140},
			133: {"role": 14, "desc": 965633, "rows": 29, "grade": 4},
		},
	},
	165633: {
		"root": 135373, "group": 63, "story": 968163,
		"description_checks": ["[선택1]군왕&대법관변신카드11종중1종", "[선택2]다음아이템중1종"],
		"branches": {
			143: {"role": 14, "desc": 968233, "rows": 11, "grade": 3},
			153: {"role": 14, "desc": 968243, "rows": 3, "children": [165583, 165603, 165613]},
		},
	},
}

static func complex_card_selection(definition: Dictionary) -> Dictionary:
	var raw: Dictionary = definition.original_item
	var source: Dictionary = COMPLEX_CARD_BOXES.get(whole(raw.ID), {})
	if source.is_empty() or raw.get("StoryDescID") != source.story or raw.get("TestItem") != false: return {}
	var title: String = label(raw.get("DescID"))
	var story: String = label(source.story).replace(" ", "").replace("\r", "").replace("\n", "")
	if title.is_empty() or not story.begins_with("사용시,"): return {}
	for text: String in source.description_checks:
		if not story.contains(text): return {}
	var rows: Array = definition.get("item_bonus", [])
	var refs: Array = rows.filter(func(row: Dictionary) -> bool: return row.get("bonus_type", {}).get("Name") == "ComplexRewardClassID")
	if refs.size() != 1 or not direct(refs[0]) or refs[0].get("bonus", {}).get("Value") != source.root: return {}
	var graph: Dictionary = {}
	for ref: Dictionary in definition.get("source_typed_references", []):
		if ref.get("item_bonus_id") == refs[0].ID and ref.get("id") == source.root:
			graph = ref.get("reward", {})
	if graph.get("identity") != SOURCE.identity() or graph.get("join_complete") != true: return {}
	var root_node: Dictionary = graph.get("rewards", {}).get(str(source.root), {})
	var root: Dictionary = root_node.get("row", {})
	if root.get("ID") != source.root or root.get("RewardTypeID") != 124 or root_node.get("reward_type", {}).get("Name") != "ComplexReward" \
			or root.get("RewardClassID") != source.group or root.get("Amount") != 0 or root.get("CharacterClassID") != 0: return {}
	var group: Dictionary = graph.get("complex_groups", {}).get(str(source.group), {})
	if group.get("row", {}).get("ID") != source.group or group.get("groups", []).size() != source.branches.size(): return {}
	var active: Dictionary = _active_classes()
	if active.is_empty() or not definition.get("class_rows", []).is_empty(): return {}
	var domain: Array = active.keys()
	domain.sort()
	var spec: Dictionary = consume_metadata(rows,raw,definition.category,{"ComplexRewardClassID": "RewardID"},false)
	if spec.get("consume_delay_ms") == null: spec.erase("consume_delay_ms")
	var reasons: Array = spec.blocked_reasons
	selectable_rule(root_node, active, reasons)
	var fixed: Array = []
	var choices: Array = []
	var linked: Array = []
	var lanes: Array = []
	var remaining_branches: Dictionary = source.branches.duplicate()
	var identifiers: Dictionary = {}
	var outputs: Dictionary = {}
	for branch: Dictionary in group.groups:
		var branch_row: Dictionary = branch.get("row", {})
		var branch_id: int = int(branch_row.get("ID", 0))
		var rule: Dictionary = remaining_branches.get(branch_id, {})
		if rule.is_empty() or branch_row.get("ComplexRewardGroupID") != source.group or branch_row.get("ComplexRewardTypeID") != rule.role \
				or branch_row.get("MaxCount") != 1 or branch_row.get("DescID") != rule.desc: return {}
		remaining_branches.erase(branch_id)
		var branch_label: String = label(rule.desc)
		var entities: Array = branch.get("entities", [])
		if branch_label.is_empty() or entities.size() != rule.rows: return {}
		if rule.role == 14: lanes.append({"id": branch_id, "label": branch_label})
		for edge: Dictionary in entities:
			var entity: Dictionary = edge.get("row", {})
			var entity_id: Variant = whole(entity.get("ID"))
			if not entity_id is int or entity_id <= 0 or identifiers.has(entity_id) or entity.get("ComplexRewardID") != branch_id \
					or entity.get("Probability") != 0 or edge.get("excluded",false): return {}
			identifiers[entity_id] = true
			var reward_id: Variant = whole(entity.get("RewardID"))
			var child: Dictionary = graph.get("rewards", {}).get(str(reward_id), {})
			var reward: Dictionary = child.get("row", {})
			var item: Dictionary = child.get("item_class", {})
			var item_id: Variant = whole(item.get("ID"))
			if reward.get("ID") != reward_id or child.get("reward_type", {}).get("Name") != "Item" or reward.get("RewardTypeID") != 2 \
					or not item_id is int or item_id <= 0 or reward.get("RewardClassID") != item_id or outputs.has(item_id) \
					or reward.get("CharacterClassID") != 0 or reward.get("ItemBlessCodeID") != 1 \
					or reward.get("RewardIconID") != 0 or not SOURCE.declared_exclusion("ItemClass",item).is_empty() \
					or not SOURCE.related("ItemEquipSlot","ItemClassID",item_id).is_empty(): return {}
			outputs[item_id] = true
			var amount: int = int(rule.get("amount", 1))
			if reward.get("Amount") != amount: return {}
			var choice: Dictionary = {"source_entity_id": entity_id, "reward_id": reward_id, "item_class_id": item_id,
				"amount": amount, "bless_raw": 1, "class_ids": [], "enchant": 0, "source_choice_group": branch_id}
			var test_wrapper: bool = item.get("TestItem") == true
			if rule.has("grade"):
				var card: Dictionary = _choice_card_identity(child,item_id,1)
				if card.is_empty() or SOURCE.row("BuffCard",card.card_id).get("GradeID") != rule.grade: return {}
				choice["source_choice_label"] = card.source_choice_label
				# Non-test entries are normal physical card items. Test-only
				# wrappers use the existing exact collection-card outcome.
				if test_wrapper: choice["exact_choice_card"] = card
			elif item.get("TestItem") != false or (rule.role == 4 and item_id != rule.item) \
					or (rule.role == 14 and item_id not in rule.children): return {}
			selectable_rule(child, active, reasons, 1, test_wrapper)
			if rule.role == 4:
				fixed.append(choice)
			else:
				choices.append(choice)
				var detail: Dictionary = entity.duplicate(true)
				detail["reward"] = reward.duplicate(true)
				linked.append(detail)
	if not remaining_branches.is_empty() or lanes.is_empty(): return {}
	spec.merge({"kind": "source_selectable_reward", "source_snapshot": "patch523", "source_item_class_id": raw.ID,
		"reward_id": root.ID, "original_reward": root_node.duplicate(true), "original_select_reward": group.row.duplicate(true),
		"select_reward_id": group.row.ID, "source_complex_reward": true, "source_complex_card_reward": true,
		"source_choice_title": title, "selection_groups": lanes, "select_max_count": lanes.size(), "source_entities": linked,
		"rewards": choices, "fixed_rewards": fixed, "source_class_domain": domain, "selection_model": "one_per_complex_reward_lane",
		"source_item_bonus_ids": [], "item_requirements": {"targetting_type_id": raw.TargettingTypeID,
			"service_region_code": raw.ServiceRegionCode, "can_use_when_invisible": raw.CanUseWhenInvisible},
		"activation_status": "unrestricted" if reasons.is_empty() else "blocked"})
	for row: Dictionary in rows: spec.source_item_bonus_ids.append(row.ID)
	return spec

## The existing persistent item lifetime owner can enforce these two
## exact selection boxes. Do not admit an unknown Life unit or duplicate row.
const EXACT_SELECT_LIFE := {189834:86400,353592:259200}
static func exact_selection_life(definition: Dictionary) -> int:
	var id: Variant=whole(definition.get("original_item",{}).get("ID"))
	var expected: int=int(EXACT_SELECT_LIFE.get(id,0))
	if expected<=0 or definition.get("category",{}).get("Name")!="SelectReward":return 0
	var count: int=0
	for item: Dictionary in definition.get("item_bonus",[]):
		if item.get("bonus_type",{}).get("Name")!="Life":continue
		if not direct(item) or item.get("unit",{}).get("Name")!="Seconds" or whole(item.get("bonus",{}).get("Value"))!=expected:return 0
		count+=1
	return expected if count==1 else 0

## Some original card selectors use a TestItem as a display-only wrapper.
## Resolve only complete, verified choice groups. The wrapper is never granted.
## Several dated boxes share exactly the same independently checked Reward.ID.
const EXACT_CARD_BOX_ROOTS := {
	227421:200101, 230602:200101, 235143:200101, 235411:200101, 235568:200101,
	251492:200101, 271638:200101,
	245991:214431,
	246001:214441,
	277372:279802,
	277382:279812,
	172943:142443, 182913:142443, 187552:142443, 222653:142443, 246583:142443,
	254073:142443, 259724:142443, 277481:142443,
	197931:164781, 202503:164781,
	202603:168673, 225923:168673, 227431:168673,
	246613:214573, 254043:214573, 258331:214573, 263882:214573, 267243:214573,
	271718:214573, 311771:214573, 315723:214573, 332911:214573, 349901:214573,
	365573:214573,
	277501:280271,
}
## Root reward -> [SelectReward.ID, [entity, reward, wrapper, card, deck] rows].
const EXACT_CARD_GROUPS := {
	200101:[4681,[
		[22821, 200111, 1017, 85, 1],
		[22831, 200121, 1018, 86, 1],
		[22841, 200131, 983, 42, 2],
		[22851, 200141, 984, 43, 2],
	]],
	214431:[5841,[
		[31111, 214231, 127484, 11954, 1],
	]],
	214441:[5851,[
		[31121, 214241, 127474, 11964, 1],
	]],
	279802:[8442,[
		[41362, 279682, 936, 122, 1],
		[41372, 279692, 961, 10541, 1],
		[41382, 279702, 1039, 10551, 1],
		[41392, 279712, 1077, 10561, 1],
	]],
	279812:[8452,[
		[41402, 279722, 938, 48, 2],
		[41412, 279732, 988, 422, 2],
		[41422, 279742, 29511, 432, 2],
		[41432, 279752, 990, 11864, 2],
	]],
	142443:[873,[
		[5963, 142353, 127444, 11984, 1],
		[5973, 142363, 127454, 11994, 1],
		[6033, 142423, 127464, 11974, 1],
	]],
	164781:[3251,[
		[17011, 164761, 1017, 85, 1],
		[17021, 164771, 1018, 86, 1],
	]],
	168673:[3773,[
		[19063, 168653, 983, 42, 2],
		[19073, 168663, 984, 43, 2],
	]],
	214573:[5913,[
		[31323, 214533, 1198, 160, 1],
		[31333, 214543, 6571, 301, 1],
		[31343, 214553, 6591, 281, 1],
		[31353, 214563, 6581, 291, 1],
	]],
	280271:[8441,[
		[41531, 279861, 1019, 10422, 1],
		[41541, 279871, 1020, 10432, 1],
		[41551, 279881, 34031, 10501, 1],
		[41561, 279891, 34041, 10511, 1],
		[41571, 279901, 34051, 10521, 1],
		[41581, 279911, 34061, 10531, 1],
		[41591, 279921, 65401, 10601, 1],
		[41601, 279931, 65411, 10611, 1],
		[41611, 279941, 65421, 10621, 1],
		[41621, 279951, 65431, 10631, 1],
		[41631, 279961, 65441, 10641, 1],
		[41641, 279971, 65451, 10651, 1],
		[41651, 279981, 65461, 10661, 1],
	]],
}

static func exact_choice_rows(box_id: int) -> Array:
	var root_id: int=int(EXACT_CARD_BOX_ROOTS.get(box_id,0))
	return EXACT_CARD_GROUPS[root_id][1] if EXACT_CARD_GROUPS.has(root_id) else []

static func exact_selection_card(id: int, root: Dictionary, selection: Dictionary, entity: Dictionary, child: Dictionary) -> Dictionary:
	var root_id: int=int(EXACT_CARD_BOX_ROOTS.get(id,0))
	var lane: Array=EXACT_CARD_GROUPS.get(root_id,[])
	if lane.is_empty() or root.get("ID")!=root_id or root.get("RewardClassID")!=lane[0] or selection.get("ID")!=lane[0] or selection.get("SelectMaxCount")!=1:return {}
	var item: Dictionary=child.get("item_class",{})
	var reward: Dictionary=child.get("row",{})
	for expect: Array in lane[1]:
		if entity.get("ID")!=expect[0]:continue
		if entity.get("SelectRewardID")!=lane[0] or entity.get("RewardID")!=expect[1] or reward.get("ID")!=expect[1] or reward.get("RewardTypeID")!=2 or reward.get("RewardClassID")!=expect[2] or reward.get("Amount")!=1 or reward.get("CharacterClassID")!=0 or reward.get("ItemBlessCodeID")!=1:return {}
		if item.get("TestItem") != true: return {}
		return _choice_card_identity(child, expect[2], expect[4], expect[3])
	return {}

## Resolve the exact ItemClass -> BuffCardID -> deck link for both authored
## selectors. An excluded item is accepted only as a display-only TestItem.
static func _choice_card_identity(child: Dictionary, item_id: int, deck_id: int, expected_card: int = 0) -> Dictionary:
	var item: Dictionary = child.get("item_class", {})
	if item.get("ID") != item_id or not item.get("TestItem") is bool or item.get("TargettingTypeID") != 1 \
			or item.get("ServiceRegionCode") != "" or item.get("LevelLimitMin") != 0 or item.get("LevelLimitMax") != 0: return {}
	if item.TestItem and child.get("exclusion_reason") != "source_test_item": return {}
	if not child.get("declared_exclusion", {}).is_empty() or not SOURCE.declared_exclusion("ItemClass",item).is_empty() \
			or SOURCE.row("ItemCategory",whole(item.get("CategoryID"))).get("Name") != "BuffCardDrawer": return {}
	var links: Array[Dictionary] = SOURCE.related("ItemBonus","ItemClassID",item_id)
	if links.size() != 1 or links[0].get("IsPossession") != false: return {}
	var bonus: Dictionary = SOURCE.row("Bonus",whole(links[0].get("BonusID")))
	var card_id: Variant = whole(bonus.get("Value"))
	if not card_id is int or card_id <= 0 or (expected_card > 0 and card_id != expected_card) \
			or bonus.get("BonusApplicationTypeID") != 0 or bonus.get("BonusApplicationTargetID") != 0 \
			or SOURCE.row("BonusType",whole(bonus.get("BonusTypeID"))).get("Name") != "BuffCardID": return {}
	var card: Dictionary = SOURCE.row("BuffCard",card_id)
	var deck: Dictionary = SOURCE.row("BuffCardDeck",deck_id)
	var title: String = label(item.get("DescID"))
	if title.is_empty() or card.get("ID") != card_id or card.get("BuffCardDeckID") != deck_id \
			or deck.get("Name") != CARD_DECKS[deck_id][0] or deck.get("CharacterBased") != false: return {}
	if card.get("ServerLimitSetID") != 0 or card.get("StartDateTimeID") != 0 or card.get("EndDateTimeID") != 0 \
			or not SOURCE.declared_exclusion("BuffCard",card).is_empty(): return {}
	return {"card_id": card_id, "card_kind": CARD_DECKS[deck_id][1], "source_choice_label": title}

static func selectable_reward(definition: Dictionary) -> Dictionary:
	var rows: Array=definition.get("item_bonus",[]);var refs: Array=[]
	for row: Dictionary in rows:
		if row.get("bonus_type",{}).get("Name")=="SelectRewardClassID":refs.append(row)
	if refs.size()!=1 or not integer(refs[0].get("bonus",{}).get("Value")):return {}
	var id: int=int(refs[0].bonus.Value);var graphs: Array=[]
	for reference: Dictionary in definition.get("source_typed_references",[]):
		if reference.get("item_bonus_id")==refs[0].ID and reference.get("id")==id and reference.get("reward") is Dictionary:graphs.append(reference.reward)
	if graphs.size()!=1:return {}
	var graph: Dictionary=graphs[0]
	if graph.get("identity")!=SOURCE.identity() or graph.get("join_complete")!=true:return {}
	var root_node: Dictionary=graph.get("rewards",{}).get(str(id),{});var root: Dictionary=root_node.get("row",{})
	if root.get("ID")!=id:return {}
	# UIShowFilter is a 0/1 display flag of the box (as in APPROX_BAG_IGNORED
	# and patch523_item_use.PRESENTATION_FLAGS); it is no use condition.
	var spec: Dictionary=consume_metadata(rows,definition.original_item,definition.category,{"SelectRewardClassID":"RewardID","UIShowFilter":"Value"},false)
	if spec.get("consume_delay_ms")==null:spec.erase("consume_delay_ms")
	var lifetime: int=exact_selection_life(definition)
	if lifetime>0:
		spec.blocked_reasons.erase("unsupported_item_bonus:Life")
		spec["source_owned_lifetime_seconds"]=lifetime
	var reasons: Array=spec.blocked_reasons;var active: Dictionary={};var domain: Array=[]
	active = _active_classes()
	for row: Dictionary in definition.get("class_rows",[]):
		if integer(row.get("ClassID")) and int(row.ClassID) not in domain:domain.append(int(row.ClassID))
	if domain.is_empty():domain=active.keys()
	domain.sort()
	if domain.is_empty():reasons.append("unsupported_select_reward_root_class")
	for class_id: int in domain:
		if not active.has(class_id):reasons.append("unsupported_select_reward_root_class")
	var exact_card_box: bool=EXACT_CARD_BOX_ROOTS.has(whole(definition.original_item.ID))
	var exact_option_ids: Dictionary={}
	if exact_card_box:
		if definition.category.get("Name")!="SelectReward" or definition.original_item.get("TestItem")!=false or root.get("CharacterClassID")!=0 or root.get("Amount")!=0:return {}
		for expect: Array in exact_choice_rows(whole(definition.original_item.ID)):exact_option_ids[expect[0]]=true
	var documented_timing_desc: int=coin_selection_timing_at_use(definition,graph,root)
	var timing: int=2 if documented_timing_desc>0 else 1
	var child_timing: int=COIN_SELECTION_TIMING[int(definition.original_item.ID)].get("child_timing",2) if documented_timing_desc>0 else 1
	selectable_rule(root_node,active,reasons,timing)
	var selection: Dictionary={};var linked: Array=[];var rewards: Array=[];var initial_rule: bool=false;var dropped: Array=[]
	if root_node.get("reward_type",{}).get("ID")!=111 or root_node.get("reward_type",{}).get("Name")!="SelectReward":reasons.append("unsupported_select_reward_root_type")
	else:
		var selected_node: Dictionary=graph.get("selections",{}).get(str(int(root.get("RewardClassID",0))),{})
		selection=selected_node.get("row",{})
		if selected_node.get("excluded",false) or not SOURCE.declared_exclusion("SelectReward",selection).is_empty():reasons.append("source_excluded_select_reward_group")
		if not integer(selection.get("SelectMaxCount")) or int(selection.SelectMaxCount)!=1:reasons.append("unsupported_select_reward_max_count")
		if selected_node.get("entities",[]).is_empty():reasons.append("empty_select_reward")
		for edge: Dictionary in selected_node.get("entities",[]):
			var entity: Dictionary=edge.get("row",{});var child: Dictionary=graph.get("rewards",{}).get(str(int(entity.get("RewardID",0))),{});var row: Dictionary=child.get("row",{})
			# 2026-11-21: a choice the original declares excluded or whose item is a
			# test/excluded row is left out of the window; the other choices stay.
			var reward_item: Dictionary=child.get("item_class",{})
			var exact_card: Dictionary={}
			if exact_card_box:
				exact_card=exact_selection_card(whole(definition.original_item.ID),root,selection,entity,child)
				if exact_card.is_empty() or not exact_option_ids.erase(whole(entity.get("ID"))):
					reasons.append("unresolved_exact_card_selection")
					continue
			if edge.get("excluded",false) or not SOURCE.declared_exclusion("SelectRewardEntity",entity).is_empty() or (exact_card.is_empty() and child.get("excluded",false)) or not SOURCE.declared_exclusion("Reward",row).is_empty() or (exact_card.is_empty() and child.get("reward_type",{}).get("ID")==2 and (reward_item.get("TestItem")!=false or not SOURCE.declared_exclusion("ItemClass",reward_item).is_empty())):
				dropped.append(entity.get("ID"));continue
			selectable_rule(child,active,reasons,child_timing,not exact_card.is_empty())
			var original: Dictionary=entity.duplicate(true);var detail: Dictionary=row.duplicate(true);detail["reward_type"]=child.get("reward_type",{});detail["character_class"]=child.get("character_class",{});detail["attributes"]=child.get("attributes",[]);original["reward"]=detail;linked.append(original)
			if child.get("reward_type",{}).get("ID")!=2 or child.get("reward_type",{}).get("Name")!="Item":reasons.append("unsupported_select_reward_output_type");continue
			var item: Dictionary=child.get("item_class",{});var class_ids: Array=[]
			if integer(row.get("CharacterClassID")) and int(row.CharacterClassID)!=0:class_ids.append(int(row.CharacterClassID))
			var eligible: bool=false
			for class_id: int in domain:
				if (class_ids.is_empty() or class_id in class_ids) and (root.get("CharacterClassID")==0 or root.get("CharacterClassID")==class_id):eligible=true
			if exact_card.is_empty() and eligible and (item.get("TestItem")!=false or child.get("excluded",false) or not SOURCE.declared_exclusion("ItemClass",item).is_empty()):reasons.append("source_test_or_excluded_reward_item")
			if not integer(row.get("Amount")) or int(row.Amount)<1 or whole(row.get("ItemBlessCodeID")) not in [1,2,3]:reasons.append("unsupported_select_reward_amount_or_variant")
			var needs: bool=not SOURCE.related("ItemEquipSlot","ItemClassID",int(item.get("ID",0))).is_empty();initial_rule=initial_rule or needs
			var choice: Dictionary={"source_entity_id":entity.get("ID"),"reward_id":row.get("ID"),"item_class_id":item.get("ID"),"amount":row.get("Amount"),"bless_raw":row.get("ItemBlessCodeID"),"class_ids":class_ids,"enchant":null,"enchant_origin":"source_reward_has_no_initial_enchant_field","requires_local_initial_enchant_rule":needs}
			if not exact_card.is_empty():choice["exact_choice_card"]=exact_card
			rewards.append(choice)
	if exact_card_box and (not exact_option_ids.is_empty() or not dropped.is_empty()):reasons.append("incomplete_exact_card_selection")
	if rewards.is_empty() and not selection.is_empty():reasons.append("empty_select_reward")
	var counts: Dictionary={}
	for class_id: int in domain:
		var count: int=0
		if whole(root.get("CharacterClassID")) in [0,class_id]:
			for reward: Dictionary in rewards:
				if reward.class_ids.is_empty() or class_id in reward.class_ids:count+=1
		counts[str(class_id)]=count
		if count==0:reasons.append("no_eligible_select_reward_for_source_class")
	var unique: Array=[]
	for reason: String in reasons:
		if reason not in unique:unique.append(reason)
	spec["kind"]="source_selectable_reward";spec["source_snapshot"]="patch523";spec["source_item_class_id"]=definition.original_item.ID;spec["reward_id"]=id;spec["original_reward"]=root_node.duplicate(true);spec["select_reward_id"]=selection.get("ID");spec["original_select_reward"]=selection;spec["select_max_count"]=selection.get("SelectMaxCount");spec["source_entities"]=linked;spec["rewards"]=rewards;spec["source_class_domain"]=domain;spec["class_eligible_option_counts"]=counts;spec["selection_model"]="explicit_source_entity_choice";spec["source_item_bonus_ids"]=[]
	if documented_timing_desc>0:
		spec["source_reward_timing_desc_id"]=documented_timing_desc
		if not dropped.is_empty():unique.append("documented_coin_select_option_excluded")
	if not dropped.is_empty():spec["dropped_source_entity_ids"]=dropped
	for row: Dictionary in rows:spec.source_item_bonus_ids.append(row.ID)
	spec["item_requirements"]={"targetting_type_id":definition.original_item.get("TargettingTypeID"),"service_region_code":definition.original_item.get("ServiceRegionCode",""),"can_use_when_invisible":definition.original_item.get("CanUseWhenInvisible",false)}
	if initial_rule:spec["local_rule_required"]="select_reward_initial_enchant";spec["source_initial_enchant"]=null;spec["initial_enchant_configuration_key"]="patch523_select_reward_initial_enchant"
	spec["activation_status"]="unrestricted" if unique.is_empty() else "blocked";spec["blocked_reasons"]=unique
	return spec


## Card items (ItemCategory BuffCardDrawer) whose single BuffCardID is a
## Polymorph, MagicDoll or HolyStuff (relic) collection card: using one grants
## exactly that original card to the existing card owner. The card itself is
## bound by the use owner (source ID, deck, grade, merge/swap flags) at use.
const CARD_DECKS={1:["PolymorphCardDeck","변신"],2:["MagicDollCardDeck","마법인형"],98:["HolyStuffCardDeck","성물"]}
static func source_fixed_card(definition: Dictionary) -> Dictionary:
	var rows: Array=definition.get("item_bonus",[]);var refs: Array=[]
	for row: Dictionary in rows:
		if row.get("bonus_type",{}).get("Name")=="BuffCardID":refs.append(row)
	if refs.size()!=1 or not integer(refs[0].get("bonus",{}).get("Value")):return {}
	var id: int=int(refs[0].bonus.Value);var joins: Array=[]
	for ref: Dictionary in definition.get("source_typed_references",[]):
		if ref.get("item_bonus_id")==refs[0].ID and ref.get("unit")=="BuffCardID" and ref.get("id")==id:joins.append(ref)
	if joins.size()!=1:return {}
	var card: Dictionary=joins[0].get("card",{});var deck: Dictionary=joins[0].get("deck",{})
	var deck_id: Variant=whole(deck.get("ID"))
	if card.get("ID")!=id or not CARD_DECKS.has(deck_id) or deck.get("Name")!=CARD_DECKS[deck_id][0] or whole(card.get("BuffCardDeckID"))!=deck_id:return {}
	var spec: Dictionary=consume_metadata(rows,definition.original_item,definition.category,{"BuffCardID":"BuffCardID","ItemConsumeEffectSpriteID":"SpriteID","BuffCardCannotSwap":"TrueFalse"},false)
	if spec.get("consume_delay_ms")==null:spec.erase("consume_delay_ms")
	var reasons: Array=spec.blocked_reasons
	if definition.category.get("Name")!="BuffCardDrawer" or deck.get("CharacterBased")!=false:reasons.append("unsupported_card_item_category_or_deck")
	if not SOURCE.declared_exclusion("BuffCard",card).is_empty() or not SOURCE.declared_exclusion("BuffCardDeck",deck).is_empty():reasons.append("source_excluded_card")
	# Server eligibility is checked again by the use owner. The offline rule
	# resolves only its exact item/card pair when no original server rows exist.
	var server: Variant=card.get("ServerLimitSetID",0)
	if not integer(server):reasons.append("invalid_card_server_limit")
	elif int(server)!=0 and not SERVER.has_offline_fixed_card_rule(int(definition.original_item.ID),id,int(server)) and SOURCE.related("ServerLimit","ServerLimitSetID",int(server)).is_empty():reasons.append("server_definition_missing")
	if card.get("StartDateTimeID",0)!=0 or card.get("EndDateTimeID",0)!=0:reasons.append("source_card_date_context_required")
	var swap: Array=[]
	for row: Dictionary in rows:
		if row.get("bonus_type",{}).get("Name")=="BuffCardCannotSwap":swap.append(whole(row.get("bonus",{}).get("Value")))
	if swap.size()>1:reasons.append("ambiguous_card_flag:BuffCardCannotSwap")
	for value: Variant in swap:
		if value not in [0,1]:reasons.append("invalid_card_flag:BuffCardCannotSwap")
	var unique: Array=[]
	for reason: String in reasons:
		if reason not in unique:unique.append(reason)
	spec.merge({"kind":"fixed_card","source_snapshot":"patch523","source_item_class_id":definition.original_item.ID,"card_kind":CARD_DECKS[deck_id][1],"card_id":id,"deck_id":deck_id,"original_card":card.duplicate(true),"original_deck":deck.duplicate(true),"buff_card_cannot_swap":swap==[1],"server_limit_set_id":server,"source_item_bonus_ids":[],"item_requirements":{"targetting_type_id":definition.original_item.get("TargettingTypeID"),"service_region_code":definition.original_item.get("ServiceRegionCode",""),"can_use_when_invisible":definition.original_item.get("CanUseWhenInvisible",false)},"activation_status":"unrestricted" if unique.is_empty() else "blocked","blocked_reasons":unique})
	for row: Dictionary in rows:spec.source_item_bonus_ids.append(row.ID)
	return spec


## Weapon mastery point items (ItemCategory MasteryPointRecharger): one
## MasteryWeaponPointAmount row whose BonusApplicationType is WeaponType (22)
## gives Value points to its BonusApplicationTargetID weapon type, normalized
## by the existing mastery owner through the original MasteryWeaponType rows.
static func source_mastery_points(definition: Dictionary) -> Dictionary:
	var raw: Dictionary=definition.get("original_item",{});var category: Dictionary=definition.get("category",{})
	if category.get("Name")!="MasteryPointRecharger" or raw.is_empty():return {}
	var reasons: Array=[];var grants: Array=[];var ids: Array=[]
	if category.get("IsConsumable")!=true:reasons.append("source_category_not_consumable")
	if whole(raw.get("TargettingTypeID"))!=1:reasons.append("unsupported_targetting_type")
	if not str(raw.get("ServiceRegionCode","")).is_empty():reasons.append("source_service_region_context_required")
	var application: Dictionary=SOURCE.row("BonusApplicationType",22)
	for row: Dictionary in definition.get("item_bonus",[]):
		ids.append(row.get("ID"))
		var name_value: String=str(row.get("bonus_type",{}).get("Name",""));var bonus: Dictionary=row.get("bonus",{})
		if name_value=="DeleteTime":
			if delete_time_stamp(row)<=0:reasons.append("source_item_lifetime_unresolved")
			continue
		if name_value=="CannotExtendDeleteTime" and direct(row) and row.get("unit",{}).get("Name")=="TrueFalse" and whole(bonus.get("Value")) in [0,1]:continue
		if name_value=="MasteryWeaponPointAmount":
			if row.get("IsPossession")!=false or whole(bonus.get("BonusApplicationTypeID"))!=22 or (not application.is_empty() and application.get("Name")!="WeaponType") or row.get("unit",{}).get("Name")!="Value" or not integer(bonus.get("Value")) or int(bonus.Value)<=0 or not integer(bonus.get("BonusApplicationTargetID")) or int(bonus.BonusApplicationTargetID)<=0:reasons.append("unsupported_mastery_point_row")
			else:grants.append({"points":int(bonus.Value),"weapon_type":int(bonus.BonusApplicationTargetID)})
			continue
		reasons.append("unsupported_item_bonus:"+name_value)
	if grants.size()!=1:reasons.append("missing_or_ambiguous_mastery_points")
	var unique: Array=[]
	for reason: String in reasons:
		if reason not in unique:unique.append(reason)
	var grant: Dictionary=grants[0] if grants.size()==1 else {}
	return {"kind":"weapon_mastery_points","source_snapshot":"patch523","source_item_class_id":raw.get("ID"),"points":grant.get("points",0),"weapon_type":grant.get("weapon_type",0),"source_item_bonus_ids":ids,"item_requirements":{"targetting_type_id":raw.get("TargettingTypeID"),"service_region_code":raw.get("ServiceRegionCode",""),"can_use_when_invisible":raw.get("CanUseWhenInvisible",false)},"activation_status":"unrestricted" if unique.is_empty() else "blocked","blocked_reasons":unique}

## 축복 포인트 충전 (ItemCategory IntangibleItemRecharger): IntangibleItemClassID
## naming IntangibleItemClass "BlessPoint" and IntangibleItemAmount N. Using one
## adds N to the existing symbol (문양) blessing points. The item's own original
## description must state the same "축복 포인트 N"; other intangible classes
## (Gem etc.) and any other row stay unsupported.
## `intangible(id)` reads IntangibleItemClass (synthetic rows in tests).
static func source_bless_points(definition: Dictionary,description: String,intangible_row: Callable=Callable()) -> Dictionary:
	var raw: Dictionary=definition.get("original_item",{});var category: Dictionary=definition.get("category",{})
	if category.get("Name")!="IntangibleItemRecharger" or raw.is_empty():return {}
	var reasons: Array=[];var ids: Array=[];var classes: Array=[];var amounts: Array=[]
	if category.get("IsConsumable")!=true:reasons.append("source_category_not_consumable")
	if whole(raw.get("TargettingTypeID"))!=1:reasons.append("unsupported_targetting_type")
	if not str(raw.get("ServiceRegionCode","")).is_empty():reasons.append("source_service_region_context_required")
	for row: Dictionary in definition.get("item_bonus",[]):
		ids.append(row.get("ID"))
		var name_value: String=str(row.get("bonus_type",{}).get("Name",""));var bonus: Dictionary=row.get("bonus",{})
		if name_value=="DeleteTime":
			if delete_time_stamp(row)<=0:reasons.append("source_item_lifetime_unresolved")
			continue
		if name_value=="CannotExtendDeleteTime" and direct(row) and row.get("unit",{}).get("Name")=="TrueFalse" and whole(bonus.get("Value")) in [0,1]:continue
		if name_value=="IntangibleItemClassID" and direct(row) and row.get("unit",{}).get("Name")=="IntangibleItemClassID" and integer(bonus.get("Value")):classes.append(int(bonus.Value));continue
		if name_value=="IntangibleItemAmount" and direct(row) and row.get("unit",{}).get("Name")=="Value" and integer(bonus.get("Value")) and int(bonus.Value)>0:amounts.append(int(bonus.Value));continue
		reasons.append("unsupported_item_bonus:"+name_value)
	var intangible: Dictionary={}
	if classes.size()==1:intangible=intangible_row.call(int(classes[0])) if intangible_row.is_valid() else SOURCE.row("IntangibleItemClass",int(classes[0]))
	if classes.size()!=1 or amounts.size()!=1:reasons.append("missing_or_ambiguous_intangible_item_rows")
	elif intangible.get("Name")!="BlessPoint":reasons.append("unsupported_intangible_item_class:"+str(classes[0]))
	var amount: int=int(amounts[0]) if amounts.size()==1 else 0
	if amount>0 and amount not in described_bless_points(description):reasons.append("description_bless_point_amount_mismatch")
	var unique: Array=[]
	for reason: String in reasons:
		if reason not in unique:unique.append(reason)
	return {"kind":"source_bless_points","source_snapshot":"patch523","source_item_class_id":raw.get("ID"),"points":amount,"intangible_item_class":intangible.duplicate(true),"source_item_bonus_ids":ids,"item_requirements":{"targetting_type_id":raw.get("TargettingTypeID"),"service_region_code":raw.get("ServiceRegionCode",""),"can_use_when_invisible":raw.get("CanUseWhenInvisible",false)},"activation_status":"unrestricted" if unique.is_empty() else "blocked","blocked_reasons":unique}

## 혈맹 뿔피리 (ItemCategory Horn, ClanRewardOnItemUseID) — TWILIGHT 근사 (2026-11-17,
## docs/clan523_missing_rules.md 3-11). The original buff goes to "every clan member";
## the local clan has one member, so the user gets it. ClanRewardOnItemUse → Reward
## (RewardType Buff, Amount = seconds) → BuffClass. ExperienceAdditionPercent → xp %;
## PVPDamageReductionPercent → PvP-only reduction (original meaning, user
## decisions 2026-12-07 and 2026-12-10): the bake holds pvp_damage_reduction_pct
## and world._pvp_stat reads it against AI users only. PVPPierceDamageReductionPercent
## (ignores the target's reduction) is listed, not applied.
const HORN_PERCENT_FIELDS := {"ExperienceAdditionPercent":"xp","PVPDamageReductionPercent":"pvp_damage_reduction_pct"}
## The typed effects of a source_timed_buff spec as used and shown. Every field is
## baked under its final key, so this is the spec's own dictionary.
static func runtime_typed_effects(spec: Dictionary) -> Dictionary:
	return spec.get("typed_effects",{})
const HORN_LISTED := ["PVPPierceDamageReductionPercent"]
static func source_clan_horn(definition: Dictionary) -> Dictionary:
	var raw: Dictionary=definition.get("original_item",{});var category: Dictionary=definition.get("category",{})
	if category.get("Name")!="Horn" or raw.is_empty():return {}
	var reasons: Array=[];var ids: Array=[];var links: Array=[];var sprite: int=0
	if category.get("IsConsumable")!=true:reasons.append("source_category_not_consumable")
	if whole(raw.get("TargettingTypeID"))!=1:reasons.append("unsupported_targetting_type")
	if not str(raw.get("ServiceRegionCode","")).is_empty():reasons.append("source_service_region_context_required")
	for row: Dictionary in definition.get("item_bonus",[]):
		ids.append(row.get("ID"))
		var name_value: String=str(row.get("bonus_type",{}).get("Name",""));var bonus: Dictionary=row.get("bonus",{})
		if name_value=="Life" and preload("res://scripts/loot/item_life523.gd").ENABLED:continue
		if name_value=="ClanRewardOnItemUseID" and direct(row) and integer(bonus.get("Value")) and int(bonus.Value)>0:links.append(int(bonus.Value));continue
		if name_value=="ItemConsumeEffectSpriteID" and direct(row) and integer(bonus.get("Value")):sprite=int(bonus.Value);continue
		reasons.append("unsupported_item_bonus:"+name_value)
	var buff: Dictionary={};var group: Dictionary={};var duration: int=0;var typed: Dictionary={};var listed: Array=[];var linked: Array=[]
	if links.size()!=1:reasons.append("missing_or_ambiguous_clan_reward_on_item_use")
	else:
		var use: Dictionary=SOURCE.row("ClanRewardOnItemUse",int(links[0]))
		var reward: Dictionary=SOURCE.row("Reward",int(use.get("RewardID",0)))
		if str(SOURCE.row("RewardType",int(reward.get("RewardTypeID",0))).get("Name",""))!="Buff" or not integer(reward.get("Amount")) or int(reward.Amount)<=0:reasons.append("clan_horn_reward_not_a_timed_buff")
		else:
			duration=int(reward.Amount)
			buff=SOURCE.row("BuffClass",int(reward.get("RewardClassID",0)))
			group=SOURCE.row("BuffGroup",int(buff.get("BuffGroupID",0)))
			if buff.is_empty() or group.is_empty():reasons.append("clan_horn_buff_missing")
			for link: Dictionary in SOURCE.related("BuffBonus","BuffClassID",int(buff.get("ID",0))):
				var effect: Dictionary=SOURCE.row("Bonus",int(link.get("BonusID",0)));var kind: Dictionary=SOURCE.row("BonusType",int(effect.get("BonusTypeID",0)))
				var name_value: String=str(kind.get("Name",""));linked.append({"bonus":effect,"bonus_type":kind})
				var conditional: bool=int(effect.get("BonusApplicationTypeID",0))!=0 or int(effect.get("BonusApplicationTargetID",0))!=0 or int(link.get("CharacterLevel",0))!=0 or int(link.get("CharacterClass",0))!=0
				if name_value in HORN_LISTED:listed.append({"type":name_value,"value":effect.get("Value")});continue
				if conditional or not HORN_PERCENT_FIELDS.has(name_value) or not integer(effect.get("Value")) or int(effect.Value)%10000!=0:reasons.append("unsupported_buff_effect:"+name_value);continue
				typed[HORN_PERCENT_FIELDS[name_value]]=int(typed.get(HORN_PERCENT_FIELDS[name_value],0))+int(effect.Value)/10000
	if typed.is_empty():reasons.append("no_supported_buff_effects")
	var unique: Array=[]
	for reason: String in reasons:
		if reason not in unique:unique.append(reason)
	return {"kind":"source_timed_buff","source_snapshot":"patch523","source_item_class_id":raw.get("ID"),"buff_class_id":int(buff.get("ID",0)),"duration_seconds":duration,"typed_effects":typed,"source_buff_class":buff.duplicate(true),"source_buff_group":group.duplicate(true),"source_buff_bonus":linked,"consume_delay_ms":0,"consume_effect_sprite_id":sprite,"approximation":"TWILIGHT 근사: 혈맹원 전원 → 1인 혈맹의 본인","approx_listed_effects":listed,"source_item_bonus_ids":ids,"item_requirements":{"targetting_type_id":raw.get("TargettingTypeID"),"service_region_code":raw.get("ServiceRegionCode",""),"can_use_when_invisible":raw.get("CanUseWhenInvisible",false)},"activation_status":"unrestricted" if unique.is_empty() else "blocked","blocked_reasons":unique}

## 시간 충전석 (ItemCategory LandTimeRecharger) — TWILIGHT 근사(근거 약함) (2026-11-17, docs/items523_remaining_missing_rules.md 12.2): one
## RechargeLandTimeLimitGroupID (an original ServiceType 13 LandTimeLimitGroup row) and one
## RechargeTime in Seconds. Use adds that time to the group (current523_native_stack
## .use_time_recharge), capped at TimeLimit + MaxRechargeTime. DeleteTime and
## CannotExtendDeleteTime keep their existing meaning; any other row stays unsupported.
static func source_time_recharge(definition: Dictionary) -> Dictionary:
	var raw: Dictionary=definition.get("original_item",{});var category: Dictionary=definition.get("category",{})
	if category.get("Name")!="LandTimeRecharger" or raw.is_empty():return {}
	var reasons: Array=[];var ids: Array=[];var groups: Array=[];var seconds: Array=[]
	if category.get("IsConsumable")!=true:reasons.append("source_category_not_consumable")
	if whole(raw.get("TargettingTypeID"))!=1:reasons.append("unsupported_targetting_type")
	if not str(raw.get("ServiceRegionCode","")).is_empty():reasons.append("source_service_region_context_required")
	for row: Dictionary in definition.get("item_bonus",[]):
		ids.append(row.get("ID"))
		var name_value: String=str(row.get("bonus_type",{}).get("Name",""));var bonus: Dictionary=row.get("bonus",{})
		if name_value=="DeleteTime":
			if delete_time_stamp(row)<=0:reasons.append("source_item_lifetime_unresolved")
			continue
		if name_value=="CannotExtendDeleteTime" and direct(row) and row.get("unit",{}).get("Name")=="TrueFalse" and whole(bonus.get("Value")) in [0,1]:continue
		if name_value=="RechargeLandTimeLimitGroupID" and direct(row) and row.get("unit",{}).get("Name")=="LandTimeLimitGroupID" and integer(bonus.get("Value")) and int(bonus.Value)>0:groups.append(int(bonus.Value));continue
		if name_value=="RechargeTime" and direct(row) and row.get("unit",{}).get("Name")=="Seconds" and integer(bonus.get("Value")) and int(bonus.Value)>0:seconds.append(int(bonus.Value));continue
		reasons.append("unsupported_item_bonus:"+name_value)
	var group: Dictionary={}
	if groups.size()!=1 or seconds.size()!=1:reasons.append("missing_or_ambiguous_time_recharge_rows")
	else:
		group=SOURCE.row("LandTimeLimitGroup",int(groups[0]))
		if group.is_empty() or whole(group.get("ServiceTypeID"))!=13 or not integer(group.get("TimeLimit")) or int(group.TimeLimit)<=0:reasons.append("time_recharge_group_unsupported:"+str(groups[0]))
	var unique: Array=[]
	for reason: String in reasons:
		if reason not in unique:unique.append(reason)
	var typed_group: Dictionary={}
	for key: Variant in group:typed_group[key]=int(group[key]) if integer(group[key]) else group[key]
	return {"kind":"source_time_recharge","source_snapshot":"patch523","source_item_class_id":raw.get("ID"),"group_id":int(groups[0]) if groups.size()==1 else 0,"group":typed_group,"seconds":int(seconds[0]) if seconds.size()==1 else 0,"approximation":"TWILIGHT 근사: 충전 시간은 TimeLimit 위로 쌓이고 상한은 TimeLimit + MaxRechargeTime","source_item_bonus_ids":ids,"item_requirements":{"targetting_type_id":raw.get("TargettingTypeID"),"service_region_code":raw.get("ServiceRegionCode",""),"can_use_when_invisible":raw.get("CanUseWhenInvisible",false)},"activation_status":"unrestricted" if unique.is_empty() else "blocked","blocked_reasons":unique}

## Every "축복 포인트 N" amount an original description states ("1,000" -> 1000).
static func described_bless_points(text: String) -> Array:
	var found: Array=[]
	for match_value: RegExMatch in RegEx.create_from_string("축복\\s*포인트\\s*([0-9][0-9,]*)").search_all(text):
		var value: int=int(match_value.get_string(1).replace(",",""))
		if value not in found:found.append(value)
	return found

## Equipment bless scrolls (ItemCategory ScrollBless, item target). The
## blessing itself is the existing equipment blessing owner; its success rate
## is the target's original BlessSuccessRate row, and GuaranteeBlessProb makes
## it certain. Lifetime rows follow the item lifetime rule.
static func source_bless_scroll(definition: Dictionary) -> Dictionary:
	var raw: Dictionary=definition.get("original_item",{});var category: Dictionary=definition.get("category",{})
	if category.get("Name")!="ScrollBless" or raw.is_empty():return {}
	var reasons: Array=[];var guarantee: Array=[];var ids: Array=[]
	if category.get("IsConsumable")!=true:reasons.append("source_category_not_consumable")
	if whole(raw.get("TargettingTypeID"))!=8:reasons.append("unsupported_targetting_type")
	if not str(raw.get("ServiceRegionCode","")).is_empty():reasons.append("source_service_region_context_required")
	for row: Dictionary in definition.get("item_bonus",[]):
		ids.append(row.get("ID"))
		var name_value: String=str(row.get("bonus_type",{}).get("Name",""))
		if name_value=="DeleteTime":
			if delete_time_stamp(row)<=0:reasons.append("source_item_lifetime_unresolved")
			continue
		if name_value in ["CannotExtendDeleteTime","GuaranteeBlessProb"] and direct(row) and row.get("unit",{}).get("Name")=="TrueFalse" and whole(row.get("bonus",{}).get("Value")) in [0,1]:
			if name_value=="GuaranteeBlessProb":guarantee.append(whole(row.bonus.Value))
			continue
		reasons.append("unsupported_item_bonus:"+name_value)
	if guarantee.size()>1:reasons.append("ambiguous_bless_guarantee")
	var unique: Array=[]
	for reason: String in reasons:
		if reason not in unique:unique.append(reason)
	return {"kind":"equipment_bless","source_snapshot":"patch523","source_item_class_id":raw.get("ID"),"guaranteed":guarantee==[1],"rate_table":"BlessSuccessRate","source_item_bonus_ids":ids,"item_requirements":{"targetting_type_id":raw.get("TargettingTypeID"),"service_region_code":raw.get("ServiceRegionCode",""),"can_use_when_invisible":raw.get("CanUseWhenInvisible",false)},"activation_status":"unrestricted" if unique.is_empty() else "blocked","blocked_reasons":unique}


## Only the active registration owns the parsed document. Public calls outside it
## retain the original parse/scan behavior and no persistent binding cache.
static func _skill_row_digest(text: String, spell_id: int) -> String:
	_scope_mutex.lock()
	var scope: RegistrationScope = _registration_scopes.get(OS.get_thread_caller_id())
	_scope_mutex.unlock()
	if scope == null:
		# Outside registration every skill-book item in the bag parsed the
		# whole public binding document again (Twm diag 2026-11-29, 300-item
		# bag: 86 calls, ~2 ms each on PC, on every bag refresh). The answer
		# is a pure function of the exact text: keep the digest per spell for
		# the last text seen.
		_digest_mutex.lock()
		if text != _digest_text:
			_digest_text = text
			_digest_by_spell = {}
		if not _digest_by_spell.has(spell_id): _digest_by_spell[spell_id] = _skill_row_digest_of(JSON.parse_string(text), spell_id)
		var digest: String = str(_digest_by_spell[spell_id])
		_digest_mutex.unlock()
		return digest
	return _skill_row_digest_of(scope.skill_binding_document(text), spell_id)

static var _digest_text: String = ""
static var _digest_by_spell: Dictionary = {}
static var _digest_mutex: Mutex = Mutex.new()

static func _skill_row_digest_of(document: Variant, spell_id: int) -> String:
	var digests: Array = []
	if document is Dictionary and document.get("skills") is Dictionary:
		for bound: Variant in document.skills.values():
			if bound is Dictionary and bound.get("spell_id") == spell_id and bound.get("row_sha256") is String and bound.row_sha256 not in digests: digests.append(bound.row_sha256)
	return str(digests[0]) if digests.size() == 1 else ""

# Public _source_skill_book_spec semantics using the existing typed ItemData
# card/deck/spell graph. No new source reader or spell runtime is introduced.
static func source_skill_book(definition: Dictionary) -> Dictionary:
	var rows: Array=definition.get("item_bonus",[]);var refs: Array=[]
	for row: Dictionary in rows:
		if row.get("bonus_type",{}).get("Name")=="BuffCardID":refs.append(row)
	if refs.size()!=1 or not integer(refs[0].get("bonus",{}).get("Value")):return {}
	var id: int=int(refs[0].bonus.Value);var joins: Array=[]
	for ref: Dictionary in definition.get("source_typed_references",[]):
		if ref.get("item_bonus_id")==refs[0].ID and ref.get("unit")=="BuffCardID" and ref.get("id")==id:joins.append(ref)
	if joins.size()!=1:return {}
	var card: Dictionary=joins[0].get("card",{});var deck: Dictionary=joins[0].get("deck",{})
	if card.get("ID")!=id or deck.get("ID")!=41 or deck.get("Name")!="Spell":return {}
	var spec: Dictionary=consume_metadata(rows,definition.original_item,definition.category,{"BuffCardID":"BuffCardID","ItemConsumeEffectSpriteID":"SpriteID","BuffCardCannotSwap":"TrueFalse","CannotStackCard":"TrueFalse"},false)
	if spec.get("consume_delay_ms")==null:spec.erase("consume_delay_ms")
	var reasons: Array=spec.blocked_reasons
	if definition.category.get("Name")!="BuffCardDrawer" or deck.get("CharacterBased")!=true:reasons.append("unsupported_source_skill_card_category_or_deck")
	if card.get("BuffClassID")!=0:reasons.append("source_skill_card_has_additional_buff")
	var graph: Dictionary=joins[0].get("spell",{});var spell: Dictionary=graph.get("spell_class",{})
	var spell_id: Variant=card.get("SpellClassID")
	if not integer(spell_id) or int(spell_id)<=0 or spell.get("ID")!=spell_id or graph.get("source")!=SOURCE.identity() or spell!=SOURCE.row("SpellClass",int(spell_id)):reasons.append("invalid_source_skill_card_spell_id")
	if spell.get("TestSpell")!=false or not SOURCE.declared_exclusion("SpellClass",spell).is_empty():reasons.append("source_test_or_excluded_spell")
	if not SOURCE.declared_exclusion("BuffCard",card).is_empty() or not SOURCE.declared_exclusion("BuffCardDeck",deck).is_empty():reasons.append("source_excluded_skill_card")
	var flags: Dictionary={}
	for kind: String in ["BuffCardCannotSwap","CannotStackCard"]:
		var values: Array=[]
		for row: Dictionary in rows:
			if row.get("bonus_type",{}).get("Name")==kind:values.append(whole(row.get("bonus",{}).get("Value")))
		if values.size()>1:reasons.append("ambiguous_skill_card_flag:"+kind)
		for value: Variant in values:
			if not integer(value) or value not in [0,1]:reasons.append("invalid_skill_card_flag:"+kind)
		flags["buff_card_cannot_swap" if kind=="BuffCardCannotSwap" else "cannot_stack_card"]=values==[1]
	var server: Variant=card.get("ServerLimitSetID",0);var server_rows: Array=[]
	if not integer(server):reasons.append("invalid_skill_card_server_limit")
	elif int(server)!=0:
		server_rows=SOURCE.related("ServerLimit","ServerLimitSetID",int(server))
		if server_rows.is_empty():reasons.append("server_definition_missing") # A defined set is checked at learning.
	if card.get("StartDateTimeID",0)!=0 or card.get("EndDateTimeID",0)!=0:reasons.append("source_skill_card_date_context_required")
	var limits: Array=[];var tutorials: Array=[]
	for edge: Dictionary in graph.get("learn_limits",[]):
		var row: Dictionary=edge.get("link",{}).duplicate(true)
		row["class"]=edge.get("class",{}).duplicate(true)
		if edge.get("limit_buff_card",{})!={}:row["limit_buff_card"]=edge.limit_buff_card.duplicate(true)
		if row.get("IsTutorialSpell")==true:tutorials.append(row);continue
		limits.append(row)
		if row.get("IsTutorialSpell")!=false:reasons.append("unsupported_skill_tutorial_rule")
		if not integer(row.get("CharacterMinLevel")) or int(row.CharacterMinLevel)<0:reasons.append("unsupported_skill_min_level")
		if not integer(row.get("ClassID")) or int(row.ClassID)<=0 or row.get("class",{}).get("CanCreateClient")!=true:reasons.append("unsupported_skill_learn_class")
		if row.get("CharacterPolymorphGradeID")!=0:reasons.append("source_skill_polymorph_grade_requirement_unresolved")
		# TWILIGHT 근사: the card condition is checked at learning (card_requirement523, patch523_skill_book).
		if row.get("LimitBuffCardID")!=0 and not preload("res://scripts/cards/card_requirement523.gd").ENABLED:reasons.append("source_skill_limit_card_requirement_unresolved")
		if not SOURCE.declared_exclusion("SpellLearnLimit",edge.get("link",{})).is_empty():reasons.append("source_excluded_skill_learn_limit")
	if limits.is_empty():reasons.append("missing_non_tutorial_source_skill_learn_limit")
	# Reuse the exact existing source-profile serializer. Its SHA is confirmed
	# against the actually loaded owner/binding again at learning, not assumed.
	var binding_text: String=FileAccess.get_file_as_string("res://data/skills/player_skills523_bindings.json")
	var expected_row_sha: String=_skill_row_digest(binding_text,int(spell_id))
	var row_json: String=preload("res://scripts/skills/player_skills523.gd")._source_row_json(spell,expected_row_sha)
	if row_json.is_empty():reasons.append("source_spell_row_serialization_unavailable")
	var unique: Array=[]
	for reason: String in reasons:
		if reason not in unique:unique.append(reason)
	spec.merge(flags)
	spec.merge({"kind":"source_skill_book","source_snapshot":"patch523","source_item_class_id":definition.original_item.ID,"card_id":id,"deck_id":deck.ID,"original_card":card.duplicate(true),"original_deck":deck.duplicate(true),"spell_class_id":spell_id,"source_spell_class":spell.duplicate(true),"source_spell_row_json":row_json,"source_spell_row_sha256":row_json.sha256_text(),"source_spell_group_mastery_required":spell.get("IsRequireSpellGroupMastery"),"source_learn_limits":limits,"source_tutorial_learn_limits":tutorials,"server_limit_set_id":server,"server_limits":server_rows,"start_datetime_id":card.get("StartDateTimeID",0),"end_datetime_id":card.get("EndDateTimeID",0),"runtime_dependency":"source523_skill_catalog","host_binding_policy":"exact_SpellClassID_and_canonical_source_row_SHA256","runtime_binding_required":true,"source_item_bonus_ids":[],"item_requirements":{"targetting_type_id":definition.original_item.get("TargettingTypeID"),"service_region_code":definition.original_item.get("ServiceRegionCode",""),"can_use_when_invisible":definition.original_item.get("CanUseWhenInvisible",false)},"activation_status":"unrestricted" if unique.is_empty() else "blocked","blocked_reasons":unique})
	for row: Dictionary in rows:spec.source_item_bonus_ids.append(row.ID)
	return spec
