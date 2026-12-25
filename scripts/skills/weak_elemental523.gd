extends RefCounted
## 위크 엘리멘탈 (SpellClass 95292): "대상의 취약 속성을 간파한다." It only tells.
## SelectedSpellType 2 picks one of its SelectedSpellClassID rows by
## ElementalResistanceType (1 fire 95302, 2 water 95312, 3 wind 95332, 4 earth
## 95322); that row's sprite shows on the target. The tables do not say how the
## pick is made (추정): the element the target resists least, as its damage is
## counted (elemental_resistance_percent, running debuffs included). Two or
## three equal lowest ones are all named and the first in table order is
## pictured; four equal ones are no weakness: no picture.
const KEY: String = "reveals_weakness523"
const SPELL: int = 95292
const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
## ElementalResistanceType -> [channel, name].
const ELEMENTS: Dictionary[int, Array] = {1:["fire", "불"], 2:["water", "물"], 3:["wind", "바람"], 4:["earth", "땅"]}

static var _rows: Dictionary[int, Dictionary] = {}
static var _generation: int = -1

static func weakest(target: Node2D) -> Array[int]:
	var result: Array[int] = []
	var lowest: float = INF
	for element: int in ELEMENTS:
		var resistance: float = target.elemental_resistance_percent(ELEMENTS[element][0])
		if resistance > lowest: continue
		if resistance < lowest: result.clear()
		lowest = resistance
		result.append(element)
	return result if result.size() < ELEMENTS.size() else ([] as Array[int])

## The spell row of an element, {} without the original tables.
static func row_of(element: int) -> Dictionary:
	if SOURCE_ROWS.not_installed(): return {}
	if _generation != SOURCE_ROWS.cache_generation():
		_generation = SOURCE_ROWS.cache_generation()
		_rows.clear()
		for link: Dictionary in SOURCE_ROWS.related("SpellBonus", "SpellClassID", SPELL):
			var bonus: Dictionary = SOURCE_ROWS.row("Bonus", int(link.BonusID))
			if int(bonus.get("BonusApplicationTypeID", 0)) != 3 or str(SOURCE_ROWS.row("BonusType", int(bonus.BonusTypeID)).get("Name", "")) != "SelectedSpellClassID": continue
			_rows[int(bonus.BonusApplicationTargetID)] = SOURCE_ROWS.row("SpellClass", int(bonus.Value))
	return _rows.get(element, {})

## Before the cast is shown: its picture is made ready for this target.
static func dress(skill: Dictionary, target: Node2D) -> void:
	if not skill.has(KEY) or not is_instance_valid(target): return
	var found: Array[int] = weakest(target)
	if not found.is_empty(): skill["source523_effect_row"] = row_of(found[0])

## The cast has reached the target.
static func reveal(service: Object, skill: Dictionary, target: Node2D) -> void:
	var found: Array[int] = weakest(target)
	var names: PackedStringArray = []
	for element: int in found: names.append(str(ELEMENTS[element][1]))
	var line: String = "%s · 취약 속성: %s" % [str(target.monster_name), ", ".join(names) if not names.is_empty() else "없음"]
	service.world.hud.show_message(line)
	service.world.hud.append_log(line)
	if found.is_empty(): return
	var shown: Dictionary = skill.duplicate(false)
	shown["source523_effect_row"] = row_of(found[0])
	# A picture the installed pack lacks is left out, never another element's.
	if not service._row_has_original_effect(shown.source523_effect_row): return
	service._emit_verified_source_effect(shown, "success", target.combat_hit_position())
