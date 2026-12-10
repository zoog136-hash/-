extends RefCounted
## 혈맹 상인 skill books (MerchantGoods 3651, 3661, 15291, 13214; decision
## 2026-12-10 option (b)): the original 군주 글로잉 오라 1·2·3단계 (SpellClass 377,
## 378, 30941) and 총사 셋팅 업 (SpellClass 17694) are bound to no compiled
## spell-pack skill. As elven_gravity523 does, each skill is built here straight
## from its own original 523 rows (SpellClass, SpellBonus, BuffClass, BuffBonus,
## BuffGroup, SpellLearnLimit, SpellCost, UIUnit, BonusApplicationType,
## SpecialResistanceType, DescData_Korean) and registered as a source-built
## catalog row "m523:spell:<SpellClass ID>" (skill_catalog.source_built_ids), so
## the book teaches the original spell itself, never an existing TWILIGHT skill.
## Any row outside the reviewed shape below builds nothing (the book stays
## refused by the 2026-12-08 own-skill gate).
##
## What is applied (base spell level only, as every other original passive):
## - SpellLearnLimit: ClassID -> class, CharacterMinLevel -> learn level
##   (IsTutorialSpell rows, LimitBuffCardID / CharacterPolymorphGradeID rows refuse).
## - SpellBonus RequiredSpellClassID -> 선행 스킬 (the source-built row of that spell).
## - SpellBonus BuffClassID -> the BuffClass whose BuffBonus rows become stats while
##   the skill is learned. BuffGroup.IsAllowOverlap=false keeps one buff of the group
##   (skill_catalog stat index, highest BuffGroupPriority).
## - BuffBonus flat rows (STAT_RECEIVERS), SpecialResistance / HitSpecialResistance of
##   BonusApplicationType "SpecialResistanceType" -> the Stun receivers, Percentage and
##   Weight scaled by UIUnit.Denominator, CharacterLevel thresholds (highest one at or
##   below the character level replaces the lower ones, approx_level_rows).
##
## 미해석 (not implemented, kept as data on the record under "unread523"):
## - SpellClass.SpellTypeID 22: the 523 tables have no SpellType table. The spell's own
##   EffectDescID text calls it 패시브, so it is learned as a passive (no cast).
## - SpellBonus IgnoreLandIdleTime (value 1): no table defines "land idle time".
## - SpellBonus SpellBuffDuration (Seconds 5) with TargettingType PartyMemberInSameLand /
##   TargetKind Party / TargetAreaRadius 18 / BuffClass.IsNotifyToParty: the re-application
##   to party members in the same land. TWILIGHT has no party; the caster (대상: 술자) holds
##   the buff for as long as the passive is learned. The 5 s refresh period is not modelled.
## - BuffBonus rows with MinSpellLevel > 0 (BuffClass 52971 levels 1-4): the spell level is
##   not a TWILIGHT input (learned=1 means ownership); only MinSpellLevel 0 rows apply.
## - BuffGroup.IsAllowPriority=false: its exact meaning is not stated by the tables; the
##   existing non-overlap rule (higher BuffGroupPriority stays) is used.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const SPELLS: Array[int] = [377, 378, 30941, 17694]
const AURA_SPELL_TYPE := 22
const PASSIVE_SPELL_TYPE := 3
## BuffBonus type -> [catalog stat() key, Unit.Name]. Every key is read by world
## (meleeDamage/rangedDamage/... in the *_stat functions, def via _passive_skill_total,
## magicDamage in _magic_damage_stat, stunAccuracy in _stun_accuracy_stat).
const STAT_RECEIVERS: Dictionary = {
	"MeleeDamage":["meleeDamage","Value"], "MeleeHit":["meleeHit","Value"],
	"RangeDamage":["rangedDamage","Value"], "RangeHit":["rangedHit","Value"],
	"MagicDamage":["magicDamage","Value"], "MagicHit":["magicHit","Value"],
	"ArmorClassBonus":["def","Value"], "MagicResist":["mr","Value"],
	"HPPlus":["hp","Value"], "CarryPlus":["weight","Weight"]}
## SpecialResistanceType-applied types -> {SpecialResistanceType.Name: stat key}.
const STATUS_RECEIVERS: Dictionary = {
	"SpecialResistance":{"Stun":"stunResistance"},
	"HitSpecialResistance":{"Stun":"stunAccuracy"}}

static func skill_id(spell: int) -> String:
	return "m523:spell:%d" % spell

static func spell_of(id: String) -> int:
	if not id.begins_with("m523:spell:"): return -1
	var spell: int = int(id.trim_prefix("m523:spell:"))
	return spell if SPELLS.has(spell) and skill_id(spell) == id else -1

static func _integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value))

## UIUnit.Denominator of a Unit (0 = plain value).
static func _denominator(unit: Dictionary) -> float:
	var units: Array[Dictionary] = SOURCE.related("UIUnit", "UnitID", int(unit.get("ID", -1)))
	if units.size() != 1 or not _integer(units[0].get("Denominator")): return -1.0
	return float(units[0].Denominator)

## One BuffBonus evidence row -> {stat, value} or {unread: reason}.
static func _stat_row(entry: Dictionary) -> Dictionary:
	var name: String = str(entry.type.get("Name", ""))
	var unit: String = str(entry.unit.get("Name", ""))
	var bonus: Dictionary = entry.bonus
	if not _integer(bonus.get("Value")): return {"unread":"%s 값" % name}
	if int(entry.link.get("MinSpellLevel", 0)) != 0: return {"unread":"%s 스킬 레벨 %d 행" % [name, int(entry.link.MinSpellLevel)]}
	if int(entry.link.get("CharacterClass", 0)) != 0: return {"unread":"%s 직업 조건 행" % name}
	var stat: String = ""
	if STATUS_RECEIVERS.has(name):
		if str(SOURCE.row("BonusApplicationType", int(bonus.BonusApplicationTypeID)).get("Name", "")) != "SpecialResistanceType": return {"unread":"%s 적용 유형" % name}
		stat = str(STATUS_RECEIVERS[name].get(str(SOURCE.row("SpecialResistanceType", int(bonus.BonusApplicationTargetID)).get("Name", "")), ""))
		if stat.is_empty() or unit != "Percentage": return {"unread":"%s 대상 %d" % [name, int(bonus.BonusApplicationTargetID)]}
	elif STAT_RECEIVERS.has(name):
		if int(bonus.BonusApplicationTypeID) != 0 or int(bonus.BonusApplicationTargetID) != 0 or unit != str(STAT_RECEIVERS[name][1]): return {"unread":"%s 적용 조건" % name}
		stat = str(STAT_RECEIVERS[name][0])
	else:
		return {"unread":"%s 수신부 없음" % name}
	var denominator: float = _denominator(entry.unit)
	if denominator < 0.0: return {"unread":"%s UIUnit" % name}
	var value: float = float(bonus.Value) / denominator if denominator > 0.0 else float(bonus.Value)
	return {"type":name, "stat":stat, "value":value, "level":int(entry.link.get("CharacterLevel", 0)), "weapons":[]}

## The catalog record of one spell, from its profile (player_skills523._source_profile)
## and the class ids of the public bindings. {} when any row is outside the shape.
static func record(profile: Dictionary, class_ids: Dictionary) -> Dictionary:
	var spell: Dictionary = profile.get("row", {})
	var spell_id: int = int(spell.get("ID", -1))
	if not SPELLS.has(spell_id) or spell.get("TestSpell") != false or spell.get("SpellCompositionNode") != 0 \
			or spell.get("MPCost") != 0 or spell.get("HPCost") != 0 or spell.get("VPCost") != 0 or spell.get("CastDelay") != 0 \
			or spell.get("SpellMaterialItemAmount") != 0 or spell.get("IsRequireSpellGroupMastery") != false \
			or not profile.get("costs", []).is_empty(): return {}
	var targeting: String = str(profile.get("targeting_type", {}).get("Name", ""))
	var target_kind: String = str(profile.get("target_kind", {}).get("Name", ""))
	var aura: bool = int(spell.SpellTypeID) == AURA_SPELL_TYPE
	if aura:
		if targeting != "PartyMemberInSameLand" or target_kind != "Party" or str(SOURCE.row("SpellCategory", int(spell.SpellCategoryID)).get("Name", "")) != "SpellBuff": return {}
	elif int(spell.SpellTypeID) != PASSIVE_SPELL_TYPE or targeting != "Self" or float(spell.get("TargetAreaRadius", -1)) != 0.0:
		return {}
	var unread: Array[String] = []
	if aura:
		unread.append("SpellClass.SpellTypeID %d (SpellType 표 없음 · EffectDescID 설명의 '패시브'로 학습)" % AURA_SPELL_TYPE)
		unread.append("파티 대상 %s/%s 반경 %d (TWILIGHT 파티 없음 · 술자 본인만)" % [targeting, target_kind, int(spell.TargetAreaRadius)])
	var buff_ids: Array[int] = []
	var requires: Array[String] = []
	for entry: Dictionary in profile.get("bonuses", []):
		var name: String = str(entry.type.get("Name", ""))
		if int(entry.link.get("MinSpellLevel", 0)) != 0 or int(entry.bonus.get("BonusApplicationTypeID", 0)) != 0 \
				or int(entry.bonus.get("BonusApplicationTargetID", 0)) != 0 or not _integer(entry.bonus.get("Value")): return {}
		var value: int = int(entry.bonus.Value)
		match name:
			"BuffClassID": buff_ids.append(value)
			"RequiredSpellClassID":
				if not SPELLS.has(value) or str(entry.unit.get("Name", "")) != "SpellClassID": return {}
				requires.append(skill_id(value))
			"SpellBuffDuration":
				if not aura or str(entry.unit.get("Name", "")) != "Seconds": return {}
				unread.append("SpellBonus SpellBuffDuration %d초 (파티원 재적용 주기)" % value)
			"IgnoreLandIdleTime":
				if not aura: return {}
				unread.append("SpellBonus IgnoreLandIdleTime %d (지역 유휴 규칙 정의 없음)" % value)
			_: return {}
	if buff_ids.size() != 1 or profile.get("buffs", []).size() != 1: return {}
	var buff: Dictionary = profile.buffs[0]
	if int(buff.row.get("ID", -1)) != buff_ids[0]: return {}
	for key: String in buff.row:
		if not key.begins_with("IsEraseOn"): continue
		var flag: Variant = buff.row[key]
		if (flag is bool and flag) or (_integer(flag) and int(flag) != 0): return {}
	var group: Dictionary = {}
	if bool(buff.row.get("IsBuffGroup", false)):
		var group_row: Dictionary = SOURCE.row("BuffGroup", int(buff.row.get("BuffGroupID", -1)))
		if group_row.is_empty() or not group_row.get("IsAllowOverlap") is bool: return {}
		group = {"id":int(group_row.ID), "overlap":bool(group_row.IsAllowOverlap), "priority":int(buff.row.get("BuffGroupPriority", 0)), "buff_id":int(buff.row.ID)}
		if not group.overlap: unread.append("BuffGroup %d IsAllowPriority=%s (높은 BuffGroupPriority 유지로 적용)" % [int(group_row.ID), str(group_row.get("IsAllowPriority"))])
	var rows: Array = []
	var skipped: Dictionary = {}
	for entry: Dictionary in buff.get("bonuses", []):
		var row: Dictionary = _stat_row(entry)
		if row.has("unread"):
			skipped[str(row.unread)] = int(skipped.get(str(row.unread), 0)) + 1
			continue
		rows.append(row)
	if rows.is_empty(): return {}
	for reason: String in skipped: unread.append("BuffBonus %s ×%d" % [reason, int(skipped[reason])])
	var jobs: Array[String] = []
	var minimum: int = -1
	for limit: Dictionary in profile.get("learn_limits", []):
		if limit.get("IsTutorialSpell") != false or int(limit.get("LimitBuffCardID", -1)) != 0 or int(limit.get("CharacterPolymorphGradeID", -1)) != 0: return {}
		var job: String = ""
		for key: String in class_ids:
			if int(class_ids[key]) == int(limit.ClassID): job = key
		if job.is_empty() or SOURCE.row("Class", int(limit.ClassID)).is_empty(): return {}
		if not jobs.has(job): jobs.append(job)
		minimum = int(limit.CharacterMinLevel) if minimum < 0 else mini(minimum, int(limit.CharacterMinLevel))
	if jobs.size() != 1 or minimum < 0: return {}
	var name_text: String = str(SOURCE.row("DescData_Korean", int(spell.DescID)).get("Description", ""))
	if name_text.is_empty(): return {}
	var parts := PackedStringArray()
	for row: Dictionary in rows:
		parts.append(("%s %s" % [str(row.type), str(snappedf(float(row.value), 0.01))]) + ((" (Lv.%d~)" % int(row.level)) if int(row.level) > 0 else ""))
	var spec: Dictionary = {"spell_id":spell_id, "rows":rows, "invokes":[], "transforms":[], "weapons":[], "requires":requires,
		"group":group, "minimum_level":minimum, "ignored":{}, "required_card":0}
	return {"id":skill_id(spell_id), "name":name_text, "grade":"일반", "class":jobs[0], "classes":jobs.duplicate(),
		"minimum_level":minimum, "activation":"passive", "mode":"stats", "stats":{}, "items":{},
		"origin":"LINEAGEM_CURRENT_LOCAL_20261029", "mp":0, "hp":0, "cooldown":0, "duration":0, "book_name":"", "book_cost":null,
		"source_bag_book":true, "source_spell_class_id":spell_id, "local_kind":"source_built523",
		"desc":"패시브 · 원본 523 BuffClass %d · %s" % [int(buff.row.ID), " · ".join(parts)] + (" · 선행 스킬 필요" if not requires.is_empty() else ""),
		"source_approx523":spec, "unread523":unread,
		"source_direct523":{"kind":"passive_source_built", "spell_id":spell_id, "buff_id":int(buff.row.ID),
			"basis":"원본 523 SpellClass·SpellBonus·BuffClass·BuffBonus·BuffGroup·SpellLearnLimit 행 직접 (clan_book_spells523)"}}
