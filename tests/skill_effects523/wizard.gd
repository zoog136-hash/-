extends RefCounted
## 마법사 skills on their original 523 rows. The numbers are read from the rows.
const JOB := "마법사"
const HELP = preload("res://tests/skill_effects523/engine_b.gd")
const FEAR := 67054 # 디스인티그레이트(에이션트) (공포 효과)
var t
var rows # engine_b: row values and level rows

func run(test) -> void:
	t = test
	rows = HELP.new()
	rows.t = test
	disintegrate_rows()
	disintegrate_fear()

## 37901 puts the node row 37921 in the place of 63; its fear is 67054.
func disintegrate_rows() -> void:
	rows.as_class(JOB, ["디스인트그레이트"], "지팡이")
	t.check(not t.resolved("디스인트그레이트").has("status"), "no fear without the higher tier")
	rows.as_class(JOB, ["디스인트그레이트", "디스인트그레이트(에이션트)"], "지팡이")
	var skill: Dictionary = t.resolved("디스인트그레이트")
	t.check(str(skill.status) == "fear" and int(skill.power) == 300 and not skill.has("source_damage_dice"), "the fear, with the damage it had")
	rows.near(float(skill.status_chance), rows.spell(FEAR, "SpellHitProbabilityBase") / 1000000.0, "fear base chance")
	t.check(skill.get("duration_bounds", []) == [rows.spell(FEAR, "SpellDebuffMinDuration"), rows.spell(FEAR, "SpellDebuffMaxDuration")], "fear time %s" % [skill.get("duration_bounds", [])])
	t.check(int(skill.get("source_debuff", {}).get("buff_id", 0)) == int(rows.spell(FEAR, "BuffClassID")), "its own BuffClass")
	t.check(t.catalog.source523.detail_text(skill, false).contains("공포 지속: %.1f~%.1f초" % skill.duration_bounds), "the detail names the fear: " + t.catalog.source523.detail_text(skill, false).strip_edges())
	# The values kept for a game without the pack are the same rows.
	for file: String in ["relations.json", "balance.json"]:
		var data: Dictionary = t.catalog.read_json(file)
		var patch: Dictionary = data.skills["lm_19a961b42a074ce1"].patch.value if file == "balance.json" else t.catalog.relations["lm_19a961b42a074ce1"].patch
		t.check(is_equal_approx(float(patch.status_chance), rows.spell(FEAR, "SpellHitProbabilityBase") / 1000000.0) and patch.get("duration_bounds", []) == skill.get("duration_bounds", []) and float(patch.duration) == rows.spell(FEAR, "SpellDebuffMaxDuration"), file + " states the same fear")
	var target: TwilightMonster = rows.monster()
	for difference: int in [-15, -4, 0, 4, 10, 30]: rows.near(rows.chance_at(skill, target, 80, 80 - difference), rows.by_level(FEAR, difference), "fear at %+d levels" % difference)
	target.fear_resistance = 50
	rows.near(rows.chance_at(skill, target, 80, 80), rows.by_level(FEAR, 0) * 0.5, "the fear resistance takes its share")
	target.status_immunities.append("fear")
	t.check(not t.skills.status.can_affect(skill, target), "an immune boss stays immune")

func disintegrate_fear() -> void:
	rows.as_class(JOB, ["디스인트그레이트", "디스인트그레이트(에이션트)"], "지팡이")
	t.world.level = 80
	var target: TwilightMonster = rows.monster()
	target.monster_level = 80
	var skill: Dictionary = t.resolved("디스인트그레이트")
	t.success_rate("디스인트그레이트 fear", rows.by_level(FEAR, 0), 1000, func() -> bool:
		t.skills.status.clear()
		return t.skills.status.apply(skill, target, t.world))
	t.skills.status.clear()
	target.fear_remaining = 0.0
	var plain: int = rows.hit(target, "magic", false)
	if not t.check(rows.cast_until("디스인트그레이트", target, func() -> bool: return target.is_feared(), 200), "a cast frightens the target"): return
	var buff_id: int = int(rows.spell(FEAR, "BuffClassID"))
	t.check(target.fear_remaining >= rows.spell(FEAR, "SpellDebuffMinDuration") - 0.001 and target.fear_remaining <= rows.spell(FEAR, "SpellDebuffMaxDuration") + 0.001, "for 2 to 3 s: %.2f" % target.fear_remaining)
	rows.near(target.source_523_speed_factor(), 1.0 - rows.buff(buff_id, "MoveSpeedDecrease") / 1000000.0, "it moves at half speed")
	rows.near(rows.hit(target, "magic", false), plain * (1.0 + rows.buff(buff_id, "AttackedMagicDamageScale") / 1000000.0), "and takes half more magic damage", 0.01)
	rows.live(target, 3.2)
	t.check(rows.free_of_status(target) and rows.hit(target, "magic", false) == plain, "all of it ends with the fear")
