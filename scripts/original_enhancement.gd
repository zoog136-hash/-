extends RefCounted
class_name TwilightOriginalEnhancement
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")

# Base equipment stats are stored on the item record. These are ENCHANTMENT
# INCREMENTS relative to the unequipped +0 item's original base options.
# Original items take them only from their own ItemEnchantBonus rows (original
# 523 only). The plaync 룸티스 guidebook table, the Inven 도펠겡어 table
# (removed 2026-12-10) and the Inven-catalog approximations (removed with
# catalog_v19) are gone; an accessory with no original row has no enchant
# bonus.
#
# Weapons and armour too: the plaync rank formula (damage = rank, doubled past
# +9; accuracy = rank; AC = rank) had no original basis and was removed (user
# decision 2026-12-10). An item without any original ItemEnchantBonus row gets
# no stat increase from enchanting.

static func stats(kind: String, level: int, record: Dictionary = {}) -> Dictionary:
	var rank: int = maxi(0, level)
	var custom_value: Variant = record.get("enhancement_options", {})
	if custom_value is Dictionary and not (custom_value as Dictionary).is_empty():
		var custom: Dictionary = custom_value as Dictionary
		var entry_value: Variant = custom.get(str(clampi(rank, 0, 21)), {})
		if entry_value is Dictionary:
			var table: Dictionary = (entry_value as Dictionary).duplicate(true)
			# The rules table is built from patch523_enchantment_projection
			# FIELDS/EXTRA, which have no Constitution/Wisdom/Charisma: an
			# original item's ItemEnchantBonus rows the table lacks come from
			# the original definitions, never overriding a key the table (or
			# the rank extras, as <stat>Flat) already has.
			if record.get("source_m_native_item",false):
				var extras: Dictionary = record.get("enhancement_extra_options",{}).get(str(clampi(rank, 0, 21)),{})
				var native: Dictionary = preload("res://scripts/loot/patch523_monster_drops.gd").native_enchant_stats(record,rank)
				for key: String in native:
					if table.has(key) or extras.has(key + "Flat"): continue
					table[key] = native[key]
			return table
	# Original items: their own ItemEnchantBonus rows only (none -> nothing).
	# Anything else (non-original records) gets no enchant bonus.
	if record.get("source_m_native_item",false):
		return preload("res://scripts/loot/patch523_monster_drops.gd").native_enchant_stats(record,rank)
	return {}

## Stat values at `level` with the item's per-level extra options (the
## numbers summary() writes as text).
static func stat_values(kind: String, level: int, record: Dictionary = {}) -> Dictionary:
	var bonus: Dictionary = stats(kind, level, record)
	var extras: Dictionary=record.get("enhancement_extra_options",{}).get(str(clampi(level,0,21)),{})
	for key: String in extras:
		bonus[key]=extras[key]
	return bonus

## Display name of one stat key (as summary() labels it).
static func stat_label(key: String) -> String:
	return str(_labels().get(key,key))

static func _labels() -> Dictionary:
	var labels: Dictionary = {"damage":"추가 대미지", "accuracy":"명중", "defense":"AC -",
		"hp":"Max HP", "mp":"Max MP", "capacity":"무게 보너스", "sp":"SP",
		"mr":"MR", "reduction":"대미지 리덕션", "melee_damage":"근거리 대미지",
		"ranged_damage":"원거리 대미지", "melee_accuracy":"근거리 명중",
		"ranged_accuracy":"원거리 명중", "magic_accuracy":"마법 명중",
		"potion_heal_flat":"물약 회복량", "potion_heal_pct":"물약 회복률",
		"mp_recovery":"MP 회복 옵션", "xp_pct":"경험치 획득량", "ain_saving_pct":"아인하사드 축복 소모량 감소",
		"potion_cooldown_pct":"물약 재사용 대기 감소", "stun_resistance":"스턴 내성",
		"str":"STR", "dex":"DEX", "con":"CON", "int":"INT", "wis":"WIS", "cha":"CHA"}
	# The pvp_* and *_evasion_ignore names are UIBonusTypeView 301, 311, 341,
	# 351, 4052 and 3752.
	labels.merge({"strFlat":"STR","dexFlat":"DEX","intFlat":"INT","er":"ER","dg":"DG",
		"strPercent":"STR(%)","dexPercent":"DEX(%)","intPercent":"INT(%)","conPercent":"CON(%)","wisPercent":"WIS(%)","chaPercent":"CHA(%)",
		"source_elemental_flat_fire":"불 속성 추가 피해","source_elemental_flat_water":"물 속성 추가 피해","source_elemental_flat_wind":"바람 속성 추가 피해","source_elemental_flat_earth":"땅 속성 추가 피해",
		"source_stun_magic_damage":"스턴 조건 마법 피해","source_final_blow_stun_chance_pct":"스턴 조건 결정타(%)","source_final_blow_chance_pct":"결정타(%)","source_final_blow_amp_pct":"결정타 증폭(%)",
		"source_attack_drain_hp":"공격 HP 흡수 강화량","source_attack_drain_mp":"공격 MP 흡수 강화량","source_undead_damage_max":"언데드 추가 피해 최댓값",
		"stun_accuracy":"스턴 적중(%)","fear_accuracy":"공포 적중(%)","hold_accuracy":"홀드 적중(%)","poison_accuracy":"독 적중(%)","silence_accuracy":"침묵 적중(%)",
		"hold_resistance":"홀드 내성(%)","fear_resistance":"공포 내성(%)","poison_resistance":"독 내성(%)","silence_resistance":"침묵 내성(%)",
		"healing_magic_pct":"회복 마법량(%)","castSpeed":"시전 속도(%)","dot_damage_reduction_pct":"지속 대미지 감소(%)",
		"melee_critical_resistance":"근거리 치명타 저항(%)","ranged_critical_resistance":"원거리 치명타 저항(%)","equipment523_element_crit_resist_pct":"속성 치명타 저항(%)",
		"melee_damage_reduction_pct":"근거리 대미지 감소(%)","ranged_damage_reduction_pct":"원거리 대미지 감소(%)","magic_damage_reduction_pct":"마법 대미지 감소(%)",
		"damage_amp_pct":"대미지 증가(%)","adena_drop_pct":"아데나 드롭량(%)",
		"reduction_ignore_pct":"대미지 감소 무시(%)","melee_reduction_ignore_pct":"근거리 대미지 감소 무시(%)","ranged_reduction_ignore_pct":"원거리 대미지 감소 무시(%)","magic_reduction_ignore_pct":"마법 대미지 감소 무시(%)","pve_damage_amp_pct":"PVE 대미지 증가(%)",
		"mpRecoveryTick":"MP 회복","magicDamage":"마법 대미지","attackSpeed":"공격 속도(%)",
		"speedBonusPct":"이동 속도(%)","pvp_damage_reduction":"PVP 대미지 리덕션","pvp_melee_damage":"PVP 근거리 추가 대미지","pvp_ranged_damage":"PVP 원거리 추가 대미지","pvp_magic_damage":"PVP 마법 추가 대미지",
		"melee_evasion_ignore":"근거리 회피력 무시","ranged_evasion_ignore":"원거리 회피력 무시","pve_damage_reduction":"PVE 리덕션","pve_damage_reduction_pct":"PVE 리덕션(%)",
		"source_pvp_flat_reduction_ignore":"PVP 리덕션 무시(PvP 전용 · 대상의 대미지 감소에서 차감(0 미만 없음))","source_pvp_status_success_level":"PVP 스킬 성공 레벨(가상 레벨 해석)","source_fear_flat_reduction_ignore":"공포8 조건 리덕션 무시(공포 조건 · 대상의 대미지 감소에서 차감(0 미만 없음))",
		"source_melee_flat_reduction_ignore":"근거리 대미지 감소 무시","source_ranged_flat_reduction_ignore":"원거리 대미지 감소 무시","source_magic_flat_reduction_ignore":"마법 대미지 감소 무시",
		"damage_reduction_ignore":"대미지 감소 무시","pve_melee_damage":"PVE 근거리 대미지","pve_ranged_damage":"PVE 원거리 대미지",
		"pve_magic_damage":"PVE 마법 대미지","melee_crit":"근거리 치명타(%)","ranged_crit":"원거리 치명타(%)","magic_crit":"마법 치명타(%)"})
	return labels

static func summary(kind: String, level: int, record: Dictionary = {}) -> String:
	var bonus: Dictionary = stats(kind, level, record)
	var labels: Dictionary = _labels()
	var extras: Dictionary=record.get("enhancement_extra_options",{}).get(str(clampi(level,0,21)),{})
	for key: String in extras:
		bonus[key]=extras[key]
	var result: PackedStringArray = []
	for key: Variant in bonus.keys():
		if is_zero_approx(float(bonus[key])):
			continue
		var label: String = str(labels.get(key, str(key)))
		if key == "defense":
			result.append("AC -%d" % int(bonus[key]))
		elif key in ["potion_heal_pct", "xp_pct", "ain_saving_pct", "potion_cooldown_pct", "stun_resistance"]:
			result.append("%s +%.2f%%" % [label, float(bonus[key])])
		else:
			result.append("%s %+.2f" % [label, float(bonus[key])])
	var text: String=" · ".join(result) if not result.is_empty() else "추가 강화 옵션 없음"
	for key: String in ["healing_magic_pct","castSpeed","dot_damage_reduction_pct","strPercent","dexPercent","intPercent","source_attack_drain_hp","source_attack_drain_mp","source_undead_damage_max","source_elemental_flat_fire","source_elemental_flat_water","source_elemental_flat_wind","source_elemental_flat_earth","source_final_blow_chance_pct","source_final_blow_stun_chance_pct","source_final_blow_amp_pct","source_stun_magic_damage"]:
		if extras.has(key):text+=" · 회복·시전·흡수·추가 피해·능력치% 처리: TWILIGHT 설정";break
	if level==21 and record.get("patch523_effect_basis",{}).get("local_level21_extrapolation",false): text+=" · +21 효과: TWILIGHT 추정 설정"
	var invoke_text: String=preload("res://scripts/crafting/patch523_equipment_combat.gd").summary(record,level)
	if not invoke_text.is_empty():text+="\n"+invoke_text
	return text
