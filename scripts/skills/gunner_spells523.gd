extends RefCounted
## Eleven 총사 skills of the 523 client that had no TWILIGHT record, built from
## their own original rows as "m523:spell:<SpellClass ID>" (as clan_book_spells523
## does): every number below comes from SpellClass, SpellBonus, BuffClass,
## BuffStack, LoadedSpellBullet and SpellLearnLimit, the text from
## DescData_Korean. gunner_runtime523.gd runs them.
##
## Which effect row belongs to which skill:
##  - 104591 매지컬 샷 fires the bullet of the chosen series
##    (GameClassSpellGroupChangeSpell: 104591 -> 104641 / 104651 / 104661 /
##    104671). Those rows give cost, range and sprites; their own effect sits
##    behind a composition node whose rows 523 does not ship, so chance, time
##    and damage are read from the row 523 keeps of the same bullet (104681 /
##    104691 / 104701 / 104711, named "마법탄: ..." there).
##  - 17424 브레이크 샷 runs 67461; 17994 adds 67471, 38071 adds 67721 at the
##    chance of the kept row 105201.
##  - 17964 아이스 런처 -> 104561 (first chill) -> 104551 (field) -> 105701.
##  - 104521 앱솔루트 제로 -> 104611 (ON) -> 104771 (freeze) -> 104781 (burst).
## A bullet is reloaded for LoadedSpellBullet.ReloadDelay after a shot and the
## skill cannot be used without one, so that is its reuse time.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PREFIX := "m523:spell:"
const ICE := 17964
const MAGIC := 104591
const GRAB := 17274
const CANCEL := 47642
const HORROR := 17494
const STUN := 17504
const BREAK := 17424
const BREAK_BARRIER := 17994
const BREAK_COUNTER := 38071
const CLEAR := 17744
const ZERO := 104521
## Skill -> [kind, BuffCard of its book, cost row, sold only as its original book].
## A book the original merchants do not sell (monster drop) is sold as the
## TWILIGHT 교본 by the skill merchant (user decision 2026-12-22). 클리어 샷 is
## not: it needs a party member, which this game does not have.
const SPELLS: Dictionary = {
	ICE:["ice", 14501, ICE, true], MAGIC:["magic", 23981, 104641, true],
	GRAB:["series", 14391, 0, true], CANCEL:["series", 14421, 0, false],
	HORROR:["series", 14401, 0, false], STUN:["series", 14411, 0, false],
	BREAK:["break", 14471, BREAK, false], BREAK_BARRIER:["passive", 14451, 0, true],
	BREAK_COUNTER:["passive", 16601, 0, false], CLEAR:["clear", 14441, CLEAR, true],
	ZERO:["zero", 23961, 0, true]}
## Series skill -> [the bullet's row, the kept row with its numbers].
const BULLETS: Dictionary = {GRAB:[104641, 104681], CANCEL:[104671, 104711], HORROR:[104651, 104691], STUN:[104661, 104701]}
const REQUIRES: Dictionary = {GRAB:MAGIC, CANCEL:MAGIC, HORROR:MAGIC, STUN:MAGIC, BREAK_BARRIER:BREAK, BREAK_COUNTER:BREAK}
## Records learned under the former names of the same skills. The old id stays
## in the save; the new one is learned with it.
const FORMER: Dictionary = {
	"lmref_050018bd28f1dfd0":GRAB, "lmref_2ca9a34d309b2587":CANCEL, "lmref_ad190c228820dd8a":HORROR,
	"lmref_964e41aa9b3083bc":STUN, "lmref_5660d019a1364de0":BREAK_BARRIER, "lmref_6c44f6838ea44995":BREAK_COUNTER}
const MATERIAL := "정제석" # SpellMaterialType 54 Refined_Stone
const MATERIAL_TYPE := 54
## WeaponGroup 44: WeaponType 34, 54, 74.
const GUNS: Array[String] = ["라이플", "핸드캐넌", "바주카"]
const GUN_GROUP := 44
const GRADES: Dictionary = {1:"일반", 4:"영웅", 5:"전설"}
const CELL := 32.0

static func skill_id(spell: int) -> String:
	return PREFIX + str(spell)

static func spell_of(id: String) -> int:
	if not id.begins_with(PREFIX): return -1
	var spell: int = int(id.trim_prefix(PREFIX))
	return spell if SPELLS.has(spell) and skill_id(spell) == id else -1

static var _values: Dictionary = {}
static var _generation: int = -1

## {bonus type name: [values]} of a SpellClass / BuffClass at the base level.
## `applied` holds "name@target" entries for rows with an application target.
static func values(id: int, buff: bool = false) -> Dictionary:
	if _generation != SOURCE.cache_generation():
		_generation = SOURCE.cache_generation()
		_values.clear()
	var key: String = ("b" if buff else "s") + str(id)
	if _values.has(key): return _values[key]
	var result: Dictionary = {}
	for link: Dictionary in SOURCE.related("BuffBonus" if buff else "SpellBonus", "BuffClassID" if buff else "SpellClassID", id):
		if int(link.get("MinSpellLevel", 0)) == 0: _add(result, int(link.get("BonusID", -1)))
	_values[key] = result
	return result

static func _add(into: Dictionary, bonus_id: int) -> void:
	var bonus: Dictionary = SOURCE.row("Bonus", bonus_id)
	if bonus.is_empty(): return
	var name: String = str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).get("Name", ""))
	if int(bonus.get("BonusApplicationTargetID", 0)) != 0 and int(bonus.get("BonusApplicationTypeID", 0)) != 5: name += "@" + str(int(bonus.BonusApplicationTargetID))
	if not into.has(name): into[name] = []
	into[name].append(int(bonus.Value))

static func number(id: int, name: String, buff: bool = false) -> int:
	var found: Array = values(id, buff).get(name, [])
	return int(found[0]) if not found.is_empty() else 0

static func numbers(id: int, name: String) -> Array:
	return values(id).get(name, [])

## [{bonus type name: [values]}] of a stacked BuffClass, one per stack.
static func stacks(buff: int) -> Array:
	var key: String = "k" + str(buff)
	values(buff, true)
	if _values.has(key): return _values[key]
	var by_count: Dictionary = {}
	for stack: Dictionary in SOURCE.related("BuffStack", "BuffClassID", buff):
		var row: Dictionary = {}
		for link: Dictionary in SOURCE.related("BuffStackBonus", "BuffStackID", int(stack.ID)): _add(row, int(link.get("BonusID", -1)))
		by_count[int(stack.StackCount)] = row
	var result: Array = []
	while by_count.has(result.size() + 1): result.append(by_count[result.size() + 1])
	_values[key] = result
	return result

static func text(id: Variant) -> String:
	return str(SOURCE.row("DescData_Korean", int(id)).get("Description", "")).strip_edges()

static func _reload(spell: int) -> float:
	var bullet: Dictionary = SOURCE.row("SpellBulletMappingView", spell)
	return float(SOURCE.row("LoadedSpellBullet", int(bullet.get("BulletID", -1))).get("ReloadDelay", 0)) if not bullet.is_empty() else 0.0

## The catalog record of one skill, {} when its rows are missing or not the
## ones described above.
static func record(spell: int, profile: Dictionary, class_ids: Dictionary) -> Dictionary:
	var row: Dictionary = profile.get("row", {})
	var limits: Array = profile.get("learn_limits", [])
	var plan: Array = SPELLS[spell]
	var card: Dictionary = SOURCE.row("BuffCard", int(plan[1]))
	if int(row.get("ID", -1)) != spell or row.get("TestSpell") != false or limits.size() != 1 or int(card.get("SpellClassID", -1)) != spell: return {}
	var limit: Dictionary = limits[0]
	if int(limit.ClassID) != int(class_ids.get("총사", -1)) or limit.IsTutorialSpell != false or int(limit.LimitBuffCardID) != 0 or int(limit.CharacterPolymorphGradeID) != 0: return {}
	var name: String = text(row.DescID)
	if name.is_empty(): return {}
	var level: int = int(limit.CharacterMinLevel)
	var kind: String = str(plan[0])
	var result: Dictionary = {"id":skill_id(spell), "name":name, "grade":str(GRADES.get(int(card.GradeID), "일반")), "class":"총사", "classes":["총사"],
		"minimum_level":level, "activation":"active", "mode":"toggle_proc", "stats":{}, "items":{}, "mp":0, "hp":0, "cooldown":0, "duration":0,
		"origin":"LINEAGEM_CURRENT_LOCAL_20261029", "source_spell_class_id":spell, "gunner523":kind,
		"source_bag_book":bool(plan[3]), "book_name":"", "book_cost":null, "desc":text(row.EffectDescID)}
	if not bool(plan[3]):
		result.merge({"book_name":"스킬 교본 · %s (총사)" % name, "book_cost":1000 + 450 * level, "reference_book523":true}, true)
	if int(plan[2]) == 0:
		if kind == "passive": result.merge({"activation":"passive", "mode":"stats", "weapons":GUNS.duplicate()}, true)
		return result
	var cost: Dictionary = row if int(plan[2]) == spell else SOURCE.row("SpellClass", int(plan[2]))
	if int(cost.get("SpellMaterialTypeID", 0)) != MATERIAL_TYPE or number(int(plan[2]), "WeaponGroup") != GUN_GROUP: return {}
	var cells: float = float(cost.CastRange) + number(int(plan[2]), "SpellRangeByWeapon@34")
	result.merge({"mode":"party" if kind == "clear" else "attack", "shape":"single", "attack_type":"ranged", "element":"physical", "power":0,
		"mp":int(cost.MPCost), "items":{MATERIAL:int(cost.SpellMaterialItemAmount)}, "cooldown":maxf(float(cost.CastDelay), _reload(int(plan[2]))) / 1000.0,
		"range":cells * CELL, "weapons":GUNS.duplicate(), "source523_effect_row":cost,
		"desc":"%s\n\n재료: %s %d개" % [result.desc, MATERIAL, int(cost.SpellMaterialItemAmount)]}, true)
	# Shown values; gunner_runtime523 reads the rows of each hit itself.
	var shot: int = int(BULLETS[GRAB][1]) if spell == MAGIC else spell
	if number(shot, "SpellDamageBase") > 0:
		result.merge({"power":number(shot, "SpellDamageBase"), "source_damage_dice":{"number":number(shot, "SpellDamageDiceNumber"), "sides":number(shot, "SpellDamageDiceSpotCount")}}, true)
	if cells > float(cost.CastRange): result["other_gun_range"] = float(cost.CastRange) * CELL
	return result

## Adds the skills to a catalog being configured. Their books are matched by
## player_skills523.source_built_book, like the other source-built skills.
static func install(catalog) -> void:
	var source523 = catalog.source523
	if SOURCE.identity().get("source_sha256") != source523.SOURCE_SHA: return
	var class_ids: Variant = source523.bindings.get("class_ids", {})
	if not class_ids is Dictionary: return
	for spell: int in SPELLS:
		var profile: Dictionary = source523._source_profile(spell).get("profile", {})
		var built: Dictionary = record(spell, profile, class_ids) if not profile.is_empty() else {}
		if built.is_empty(): continue
		source523._clan_book_profiles[spell] = {"row":profile.row, "row_json":profile.row_json, "learn_limits":profile.learn_limits}
		catalog.records.append(built)
		catalog.source_built_ids[built.id] = true
		catalog.by_id[built.id] = built
		if not catalog.by_name.has(built.name): catalog.by_name[built.name] = built.id
		if REQUIRES.has(spell): catalog.relations[built.id] = {"requires_skill":[skill_id(REQUIRES[spell])]}

## A save that learned a skill under its former name knows the skill.
static func adopt(catalog) -> void:
	for former: String in FORMER:
		var id: String = skill_id(FORMER[former])
		if int(catalog.learned.get(former, 0)) > 0 and not catalog.learned.has(id) and catalog.by_id.has(id): catalog.learned[id] = 1
