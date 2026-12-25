extends RefCounted
## Stat points a level-up gives: the original 523 Experience.StatBonus of the
## reached level (1 at 10, 20, 30, 40, 50 and at every level from 51). The rows
## are read once and kept; prewarm() reads them under a loading screen so no
## level-up opens the table. Points a save already holds are never recounted.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
static var _bonus: Dictionary = {}
static var _generation: int = -1

static func prewarm() -> void:
	_rows()

static func points(new_level: int) -> int:
	var rows: Dictionary = _rows()
	# Without the original pack: one point per level, as before.
	if rows.is_empty(): return 1 if new_level >= 2 else 0
	return int(rows.get(new_level, 0))

static func _rows() -> Dictionary:
	if _generation == SOURCE.cache_generation() and not _bonus.is_empty(): return _bonus
	_bonus = {}
	if SOURCE.not_installed(): return _bonus
	for row: Dictionary in SOURCE.rows("Experience"): _bonus[int(row.Level)] = int(row.StatBonus)
	_generation = SOURCE.cache_generation()
	return _bonus
