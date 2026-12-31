extends RefCounted
const JOB := "요정"
const HELP = preload("res://tests/skill_effects523/engine_d.gd")

func run(t) -> void:
	burning_weapon(t)

## 버닝 웨폰 ON 88 -> 120252: up to 2 cells from a monster; OFF 120202 and a player
## from where it stands.
func burning_weapon(t) -> void:
	const NAME := "버닝 웨폰"
	var conversion = t.world.spell_group_conversion
	var chosen: Dictionary = conversion.state.duplicate(true)
	var schools: Dictionary = t.catalog.schools.duplicate()
	t.arrange([NAME], "한손검")
	var help = HELP.new()
	help.t = t
	help.school(NAME)
	t.arrange([NAME], "한손검")
	var id: String = str(t.record(NAME).id)
	var stop: float = float(t.read_value(120252, "CasterMoveLimitMaxRange")) * 32.0
	for case: Array in [[true, false], [false, false], [true, true]]:
		t.world.player.global_position = t.ground
		if case[0]: t.skills.toggles.erase(id)
		else: t.skills.toggles[id] = false
		var enemy = t.spawn(Vector2(200, 0))
		enemy.set_meta("is_player_combatant", case[1])
		var used: bool = t.cast(NAME, enemy)
		var gap: float = t.world.player.global_position.distance_to(enemy.global_position)
		t.check(used and is_equal_approx(gap, stop if case[0] and not case[1] else 200.0), "ON %s, a player %s: %.0f px away" % [case[0], case[1], gap])
		enemy.free()
	t.skills.toggles.erase(id)
	t.world.player.global_position = t.ground
	conversion.state = chosen
	t.catalog.schools = schools
	t.catalog.revision += 1
