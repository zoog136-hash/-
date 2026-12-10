extends RefCounted
## Original per-class bonus caps (MaxBonusByCharacterClass, named through
## BonusType), read at runtime from the installed original 523 definitions. No
## value of the table is written in the repository. Without the installed
## definitions no cap is known, so no TWILIGHT number stands in for one.

const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")

static var _caps: Dictionary = {}   # class id -> {"<BonusType name>|<application>|<target>": value}
static var _loaded: bool = false

static func installed() -> bool:
	return not SOURCE.not_installed()

static func reset_cache() -> void:
	_caps = {}
	_loaded = false

## Test-only: replace the loaded rows with synthetic fixture caps
## ({class id: {"<type>|<app>|<target>": value}}). reset_cache() returns to the
## installed definitions.
static func use_fixture(caps: Dictionary) -> void:
	_caps = caps.duplicate(true)
	_loaded = true

static func _load() -> void:
	if _loaded: return
	_loaded = true
	if not installed(): return
	var names: Dictionary = {}
	for row: Dictionary in SOURCE.rows("MaxBonusByCharacterClass"):
		var type_id: int = int(row.get("BonusTypeID", 0))
		if not names.has(type_id): names[type_id] = str(SOURCE.row("BonusType", type_id).get("Name", ""))
		var name: String = str(names[type_id])
		if name.is_empty(): continue
		var class_id: int = int(row.get("CharacterClassID", 0))
		if not _caps.has(class_id): _caps[class_id] = {}
		_caps[class_id]["%s|%d|%d" % [name, int(row.get("BonusApplicationTypeID", 0)), int(row.get("BonusApplicationTargetID", 0))]] = float(row.get("Value", 0.0))

## Cap of a BonusType for the class (Character application by default), or -1
## when the class has no row for it or the definitions are not installed.
static func cap(class_id: int, bonus_type: String, application_type: int = 0, target: int = 0) -> float:
	_load()
	return float(_caps.get(class_id, {}).get("%s|%d|%d" % [bonus_type, application_type, target], -1.0))

## Whether the class has any MaxBonusByCharacterClass row (뇌신 and 마검사 have none).
static func has_caps(class_id: int) -> bool:
	_load()
	return _caps.has(class_id)
