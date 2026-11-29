extends RefCounted
## The common elf passive is separate from the later Spirit skill. Its one
## self buff is fully represented by the existing carrying-capacity stat.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const SKILL := "m523:spell:37881"
const SPELL := 37881
const BUFF := 55591
const CARD := 16301
const BOOK := 177842


static func record(profile: Dictionary) -> Dictionary:
	var spell: Dictionary = profile.get("row", {})
	if spell.get("ID") != SPELL or spell.get("TestSpell") != false or spell.get("SpellTypeID") != 3 \
			or spell.get("TargettingTypeID") != 1 or spell.get("TargetKindID") != 2 or spell.get("TargetAreaRadius") != 0 \
			or spell.get("IsRequireSpellGroupMastery") != false or spell.get("SpellCompositionNode") != 0 \
			or spell.get("MPCost") != 0 or spell.get("HPCost") != 0 or spell.get("VPCost") != 0 \
			or spell.get("SpellMaterialItemAmount") != 0 or not profile.get("costs", []).is_empty(): return {}
	if profile.bonuses.size() != 1 or profile.buffs.size() != 1 or profile.learn_limits.size() != 1: return {}
	var grant: Dictionary = profile.bonuses[0]
	if grant.type.get("Name") != "BuffClassID" or grant.unit.get("Name") != "BuffClassID" or grant.link.get("MinSpellLevel") != 0 \
			or grant.bonus.get("Value") != BUFF or grant.bonus.get("BonusApplicationTypeID") != 0 \
			or grant.bonus.get("BonusApplicationTargetID") != 0: return {}
	var buff: Dictionary = profile.buffs[0]
	var group: Array[Dictionary] = SOURCE.related("BuffClass", "BuffGroupID", 1053)
	# An exclusive group with only this buff has no alternative to displace.
	if buff.row.get("ID") != BUFF or buff.row.get("BuffGroupID") != 1053 or group.size() != 1 or group[0] != buff.row \
			or buff.bonuses.size() != 1: return {}
	var bonus: Dictionary = buff.bonuses[0]
	if bonus.type.get("Name") != "CarryPlus" or bonus.unit.get("Name") != "Weight" or bonus.link.get("MinSpellLevel") != 0 \
			or bonus.link.get("CharacterClass") != 0 or bonus.link.get("CharacterLevel") != 0 \
			or bonus.bonus.get("BonusApplicationTypeID") != 0 or bonus.bonus.get("BonusApplicationTargetID") != 0: return {}
	var units: Array[Dictionary] = SOURCE.related("UIUnit", "UnitID", int(bonus.unit.ID))
	if units.size() != 1 or units[0].get("Denominator") != 100 or bonus.bonus.get("Value") != 48000: return {}
	var limit: Dictionary = profile.learn_limits[0]
	var card: Dictionary = SOURCE.row("BuffCard", CARD)
	if limit.get("ClassID") != 2 or limit.get("CharacterMinLevel") != 30 or limit.get("IsTutorialSpell") != false \
			or limit.get("LimitBuffCardID") != 0 or limit.get("CharacterPolymorphGradeID") != 0 \
			or card.get("SpellClassID") != SPELL or card.get("GradeID") != 1: return {}
	var name: String = str(SOURCE.row("DescData_Korean", int(spell.DescID)).get("Description", ""))
	if name.is_empty(): return {}
	var carry: int = int(bonus.bonus.Value) / int(units[0].Denominator)
	return {"id":SKILL, "name":name, "grade":"일반", "class":"요정", "classes":["요정"],
		"minimum_level":int(limit.CharacterMinLevel), "activation":"passive", "mode":"stats", "stats":{"weight":carry},
		"origin":"LINEAGEM_CURRENT_LOCAL_20261029", "mp":0, "hp":0, "cooldown":0, "duration":0, "book_name":"", "book_cost":null,
		"source_bag_book":true, "source_spell_class_id":SPELL, "desc":"최대 소지 무게 +%d" % carry}
