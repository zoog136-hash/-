extends SceneTree
## Regression (pack mode): definition rows hold numbers as floats, and the
## Halphas definition was refused as "halphas_source_stages_changed" because
## [1.0,2.0,3.0]!=[1,2,3] in Godot. Runs without the original pack.
const Native = preload("res://scripts/cards/native_halphas_star_enchant.gd")
var checks: int = 0
var failures: Array[String] = []
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("HALPHAS_STAGE_VALUES_FAIL ", label)
func _initialize() -> void:
	check([1.0,2.0,3.0] != [1,2,3], "engine premise: float and int arrays differ")
	var rows: Array = [{"Enchant":1.0},{"Enchant":2.0},{"Enchant":3.0}]
	check(Native.stage_values(rows) == [1,2,3], "float definition rows give the integral stages [1,2,3]")
	check(Native.stage_values([{"Enchant":1},{"Enchant":2},{"Enchant":3}]) == [1,2,3], "int rows keep [1,2,3]")
	check(Native.stage_values([{"Enchant":1.0},{"Enchant":2.5}]).is_empty(), "a fractional stage is refused")
	check(Native.stage_values([{"Enchant":1.0},{}]).is_empty(), "a missing stage is refused")
	check(Native.stage_values([{"Enchant":1.0},{"Enchant":2.0}]) != [1,2,3], "a changed stage list still differs")
	print("HALPHAS_STAGE_VALUES_RESULT ", JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
