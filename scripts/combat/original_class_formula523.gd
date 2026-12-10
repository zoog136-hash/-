extends RefCounted
## Original per-class formula tables (ClassLevelDenominator, MaxBonusByCharacterClass,
## ConstantData), read at runtime from the installed original 523 definitions.
## No value of these tables is written in the repository. Without the installed
## definitions every reader here reports "absent": a level term is 0 and a cap is
## not known, so no TWILIGHT number stands in for an original one.

const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")

static var _denominators: Dictionary = {}   # class id -> {type name: value}
static var _caps: Dictionary = {}           # class id -> {"<type>|<app>|<target>": value}
static var _loaded: bool = false

static func installed() -> bool:
	return not SOURCE.not_installed()

static func reset_cache() -> void:
	_denominators = {}
	_caps = {}
	_loaded = false

## Test-only: replace the loaded tables with synthetic fixture rows
## ({class id: {type name: value}} and {class id: {"<type>|<app>|<target>": value}}).
## reset_cache() returns to the installed definitions.
static func use_fixture(denominators: Dictionary, caps: Dictionary = {}) -> void:
	_denominators = denominators.duplicate(true)
	_caps = caps.duplicate(true)
	_loaded = true

static func _load() -> void:
	if _loaded: return
	_loaded = true
	if not installed(): return
	var type_names: Dictionary = {}
	for row: Dictionary in SOURCE.rows("ClassLevelDenominatorType"):
		type_names[int(row.get("ID", 0))] = str(row.get("Name", ""))
	for row: Dictionary in SOURCE.rows("ClassLevelDenominator"):
		var type_name: String = str(type_names.get(int(row.get("LevelDenominatorTypeID", 0)), ""))
		if type_name.is_empty(): continue
		var class_id: int = int(row.get("ClassID", 0))
		if not _denominators.has(class_id): _denominators[class_id] = {}
		_denominators[class_id][type_name] = float(row.get("LevelDenominatorValue", 0.0))
	var bonus_names: Dictionary = {}
	for row: Dictionary in SOURCE.rows("MaxBonusByCharacterClass"):
		var type_id: int = int(row.get("BonusTypeID", 0))
		if not bonus_names.has(type_id): bonus_names[type_id] = str(SOURCE.row("BonusType", type_id).get("Name", ""))
		var bonus_name: String = str(bonus_names[type_id])
		if bonus_name.is_empty(): continue
		var class_id: int = int(row.get("CharacterClassID", 0))
		if not _caps.has(class_id): _caps[class_id] = {}
		_caps[class_id]["%s|%d|%d" % [bonus_name, int(row.get("BonusApplicationTypeID", 0)), int(row.get("BonusApplicationTargetID", 0))]] = float(row.get("Value", 0.0))

## ClassLevelDenominator value of `type_name` for the class, or -1 when absent.
static func denominator(class_id: int, type_name: String) -> float:
	_load()
	return float(_denominators.get(class_id, {}).get(type_name, -1.0))

## The level term of a ClassLevelDenominator type: one point per `denominator`
## character levels (floor(level / denominator)). 0 when the class has no row,
## the value is 0, or the original definitions are not installed.
static func level_term(class_id: int, type_name: String, character_level: int) -> int:
	var value: float = denominator(class_id, type_name)
	if value <= 0.0 or character_level <= 0: return 0
	return int(floor(float(character_level) / value))

## A ClassLevelDenominator type that holds a flat class value rather than a
## divisor (BaseMagicResist). 0 when absent.
static func flat_value(class_id: int, type_name: String) -> int:
	return maxi(0, int(round(denominator(class_id, type_name))))

## MaxBonusByCharacterClass value for the class (Character application), or -1
## when the class has no row for it or the definitions are not installed.
static func cap(class_id: int, bonus_type: String, application_type: int = 0, target: int = 0) -> float:
	_load()
	return float(_caps.get(class_id, {}).get("%s|%d|%d" % [bonus_type, application_type, target], -1.0))

## Whether the class has any MaxBonusByCharacterClass row (뇌신 and 마검사 have none).
static func has_caps(class_id: int) -> bool:
	_load()
	return _caps.has(class_id)

## ConstantData Value as a number, or `missing` when absent.
static func constant(id: int, missing: float = NAN) -> float:
	if not installed(): return missing
	var row: Dictionary = SOURCE.row("ConstantData", id)
	if row.is_empty() or not str(row.get("Value", "")).is_valid_float(): return missing
	return float(str(row.get("Value", "")))
