extends TwilightWorld
## Deterministic hit/critical outcomes only; use production damage consumers.
var symbol_test_critical: bool = false
func _roll_monster_hit(_attacker: TwilightMonster, _attack_type: String = "melee", _chance: Variant = null) -> bool:
	return true
## Exact emblem arithmetic: MR (magic_resistance523.gd) is not what these check.
func _effective_mr() -> int:
	return 0
func _critical_chance(_rate: int, _resistance: int) -> float:
	return 1.0 if symbol_test_critical else 0.0
