extends RefCounted
## 총사 아머 피어싱 (SpellClass 17584) and 광전사 크리티컬 크래쉬 (48691) and
## 익스플로전 (113702 OFF / 113772 ON): original 523 skills that had no TWILIGHT
## record. As clan_book_spells523 does, each becomes "m523:spell:<SpellClass ID>",
## built from its own rows: name and text (DescData_Korean), level
## (SpellLearnLimit), grade (BuffCard), stats, chances and material. Their attack
## options are in data/skills/original_procs523_gunner.json / _berserker.json and
## run in original_procs523.gd. Without the rows the skills are absent.
##
## Left out, for lack of a rule or of a number in the tables:
##  - BuffBonus rows with MinSpellLevel 1~4 of 크리티컬 크래쉬 (books read again),
##    as for every other source-built skill;
##  - the leap of 리프 어택 itself (113642) belongs to its own ON state, which
##    TWILIGHT does not have; only the leap 익스플로전 puts in its place (BuffBonus
##    342652: 113792 -> 113302 -> 113312) is made.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PREFIX := "m523:spell:"
const PIERCING := 17584
const CRASH := 48691
const EXPLOSION := 113702
## Skill -> [class, BuffCard of its book]. 익스플로전 is sold by the original
## 마법 상인 (MerchantGoods 51722). The other two are monster drops, which the
## skill merchant sells as the 교본 like every skill without a merchant book.
const SPELLS: Dictionary = {PIERCING:["총사", 14461], CRASH:["광전사", 15301], EXPLOSION:["광전사", 24282]}
const GRADES: Dictionary = {1:"일반", 4:"영웅", 5:"전설"}
## BuffBonus type -> [catalog stat() key, Unit.Name].
const STATS: Dictionary = {"MeleeCritical":["meleeCrit", "ValuePercent"], "CriticalMeleeDamage":["meleeCritDamage", "Value"]}
const PERCENT := 1000000.0

static func skill_id(spell: int) -> String:
	return PREFIX + str(spell)

static func spell_of(id: String) -> int:
	if not id.begins_with(PREFIX): return -1
	var spell: int = int(id.trim_prefix(PREFIX))
	return spell if SPELLS.has(spell) and skill_id(spell) == id else -1

static func _text(id: Variant) -> String:
	return str(SOURCE.row("DescData_Korean", int(id)).get("Description", "")).replace("\r\n", "\n").strip_edges()

## [{type, bonus, unit}] of a SpellClass / BuffClass at the base spell level.
static func _bonuses(id: int, buff: bool) -> Array:
	var result: Array = []
	for link: Dictionary in SOURCE.related("BuffBonus" if buff else "SpellBonus", "BuffClassID" if buff else "SpellClassID", id):
		if int(link.get("MinSpellLevel", 0)) != 0: continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", -1)))
		var type: Dictionary = SOURCE.row("BonusType", int(bonus.get("BonusTypeID", -1))) if not bonus.is_empty() else {}
		if type.is_empty(): return []
		result.append({"type":str(type.Name), "bonus":bonus, "unit":str(SOURCE.row("Unit", int(type.get("UnitID", -1))).get("Name", ""))})
	return result

static func _value(entries: Array, type: String) -> int:
	for entry: Dictionary in entries:
		if entry.type == type: return int(entry.bonus.Value)
	return 0

## The catalog record of one skill, {} when a row is missing or not the one
## described above.
static func record(spell: int, profile: Dictionary, bindings: Dictionary) -> Dictionary:
	if not SPELLS.has(spell): return {}
	var row: Dictionary = profile.get("row", {})
	var limits: Array = profile.get("learn_limits", [])
	var job: String = SPELLS[spell][0]
	var card: Dictionary = SOURCE.row("BuffCard", int(SPELLS[spell][1]))
	if int(row.get("ID", -1)) != spell or row.get("TestSpell") != false or limits.size() != 1 or int(card.get("SpellClassID", -1)) != spell or not GRADES.has(int(card.get("GradeID", 0))): return {}
	var limit: Dictionary = limits[0]
	if int(limit.ClassID) != int(bindings.get("class_ids", {}).get(job, -1)) or limit.IsTutorialSpell != false or int(limit.LimitBuffCardID) != 0 or int(limit.CharacterPolymorphGradeID) != 0: return {}
	var spell_rows: Array = _bonuses(spell, false)
	var buff: Array = _bonuses(_value(spell_rows, "BuffClassID"), true)
	var name: String = _text(row.DescID)
	if name.is_empty() or buff.is_empty(): return {}
	var level: int = int(limit.CharacterMinLevel)
	var result: Dictionary = {"id":skill_id(spell), "name":name, "grade":GRADES[int(card.GradeID)], "class":job, "classes":[job],
		"minimum_level":level, "activation":"passive", "mode":"stats", "stats":{}, "items":{}, "mp":0, "hp":0, "cooldown":0, "duration":0,
		"origin":"LINEAGEM_CURRENT_LOCAL_20261029", "source_spell_class_id":spell, "local_kind":"source_built523", "desc":_text(row.EffectDescID)}
	if spell == EXPLOSION:
		if not _explosion(result, spell_rows, bindings): return {}
	else:
		result.merge({"source_bag_book":false, "book_name":"스킬 교본 · %s (%s)" % [name, job], "book_cost":1000 + 450 * level, "reference_book523":true})
	for entry: Dictionary in buff:
		if not STATS.has(entry.type): continue
		if entry.unit != STATS[entry.type][1]: return {}
		result.stats[STATS[entry.type][0]] = int(entry.bonus.Value)
	if spell == CRASH and result.stats.size() != STATS.size(): return {}
	if spell == PIERCING: result["mode"] = "proc" # original_procs523 runs it
	return result

## ON is SpellClass 113772; one proc costs the material of its InvokeOption.
## "reference_approx523": switched and left alone by AUTO as the other ON/OFF skills.
static func _explosion(result: Dictionary, spell_rows: Array, bindings: Dictionary) -> bool:
	var on: Array = _bonuses(_value(_bonuses(_value(spell_rows, "ToggleOnSpellClassID"), false), "BuffClassID"), true)
	for entry: Dictionary in on:
		if entry.type != "InvokeOption": continue
		var option: Dictionary = SOURCE.row("InvokeOption", int(entry.bonus.BonusApplicationTargetID))
		var material: Variant = bindings.get("material_inventory_keys", {}).get(str(int(option.get("MaterialTypeID", 0))), {})
		if not material is Dictionary or str(material.get("inventory_key", "")).is_empty() or int(option.MaterialAmount) <= 0: return false
		result.merge({"activation":"active", "mode":"toggle_proc", "reference_approx523":true, "source_bag_book":true, "book_name":"", "book_cost":null,
			"proc_items":{str(material.inventory_key):int(option.MaterialAmount)}}, true)
		return true
	return false

static var _ignored: Dictionary = {}
static var _generation: int = -1

## Counter InvokeOption ID -> chance that 크리티컬 크래쉬 passes it.
static func counter_ignore() -> Dictionary:
	if _generation != SOURCE.cache_generation():
		_generation = SOURCE.cache_generation()
		_ignored = {}
		for entry: Dictionary in _bonuses(_value(_bonuses(CRASH, false), "BuffClassID"), true):
			if entry.type == "IgnoreCounterBarrierProbability": _ignored[int(entry.bonus.BonusApplicationTargetID)] = float(entry.bonus.Value) / PERCENT
	return _ignored

## Adds the skills to a catalog being configured. Their books are matched by
## player_skills523.source_built_book, like the other source-built skills.
static func install(catalog) -> void:
	var source523 = catalog.source523
	if SOURCE.identity().get("source_sha256") != source523.SOURCE_SHA: return
	for spell: int in SPELLS:
		var profile: Dictionary = source523._source_profile(spell).get("profile", {})
		var built: Dictionary = record(spell, profile, source523.bindings) if not profile.is_empty() else {}
		if built.is_empty(): continue
		source523._clan_book_profiles[spell] = {"row":profile.row, "row_json":profile.row_json, "learn_limits":profile.learn_limits}
		catalog.records.append(built)
		catalog.source_built_ids[built.id] = true
		catalog.by_id[built.id] = built
		if not catalog.by_name.has(built.name): catalog.by_name[built.name] = built.id
