extends RefCounted
## 총사 skills on their original 523 rows. The numbers are read from the rows.
const JOB := "총사"
const HELP = preload("res://tests/skill_effects523/engine_b.gd")
const FIRST := 44292 # 데스 샷 #1타
const SECOND := 44302 # 데스 샷 #2타
var t
var rows # engine_b: row values and level rows

func run(test) -> void:
	t = test
	rows = HELP.new()
	rows.t = test
	death_shot_rows()
	death_shot_lands()

## 44262 #메인 names its shots by MultipleSpellGroup 11 only.
func death_shot_rows() -> void:
	rows.as_class(JOB, ["데스샷"], "라이플")
	var skill: Dictionary = t.resolved("데스샷")
	for name: String in ["SpellDamageBase", "SpellDamageDiceNumber", "SpellDamageDiceSpotCount", "SpellPhysicalDamageAdditionHit", "SpellWeaponBasedDamage", "SpellAttackType"]:
		t.check(rows.spell(FIRST, name) > 0 and rows.spell(FIRST, name) == rows.spell(SECOND, name), "both shots have the same " + name)
	var dice: Dictionary = skill.get("source_damage_dice", {})
	t.check([int(skill.power), int(dice.get("number", 0)), int(dice.get("sides", 0))] == ["SpellDamageBase", "SpellDamageDiceNumber", "SpellDamageDiceSpotCount"].map(func(name: String) -> int: return int(rows.spell(FIRST, name))), "each shot does its row's damage: %s %s" % [skill.power, dice])
	t.check(int(dice.get("damage_spell_id", 0)) == FIRST and bool(skill.get("source523_weapon_based", false)) and int(skill.hits) == 2 and str(skill.attack_type) == "ranged", "two ranged weapon shots of 44292")
	rows.near(float(skill.status_chance), rows.spell(SECOND, "SpellHitProbabilityBase") / 1000000.0, "stun base chance")
	t.check(skill.get("duration_bounds", []) == [rows.spell(SECOND, "SpellDebuffMinDuration"), rows.spell(SECOND, "SpellDebuffMaxDuration")], "stun time %s" % [skill.get("duration_bounds", [])])
	t.check(int(skill.get("source_debuff", {}).get("buff_id", 0)) == int(rows.spell(SECOND, "BuffClassID")), "its own BuffClass")
	t.check(t.catalog.source523.detail_text(skill, false).contains("기절 지속: %.1f~%.1f초" % skill.duration_bounds), "the detail names the stun: " + t.catalog.source523.detail_text(skill, false).strip_edges())
	var target: TwilightMonster = rows.monster()
	for difference: int in [-30, -5, 0, 3, 30]: rows.near(rows.chance_at(skill, target, 80, 80 - difference), rows.by_level(SECOND, difference), "데스 샷 at %+d levels" % difference)
	target.stun_resistance = 50
	rows.near(rows.chance_at(skill, target, 80, 80), rows.by_level(SECOND, 0) * 0.5, "the stun resistance takes its share")
	target.stun_resistance = 0
	target.is_boss = true
	rows.near(rows.chance_at(skill, target, 80, 80), rows.by_level(SECOND, 0) * float(t.skills.status.rules.boss_chance_factor), "the boss factor stays")
	target.status_immunities.append("stun")
	t.check(not t.skills.status.can_affect(skill, target), "an immune boss stays immune")
	# Its cost, reuse and range were the original's already.
	var main: Dictionary = t.SOURCE.row("SpellClass", 44262)
	t.check(int(skill.mp) == int(main.MPCost) and int(skill["items"]["명예 코인"]) == int(main.SpellMaterialItemAmount) and float(skill.cooldown) == float(main.CastDelay) / 1000.0 and float(skill.range) == float(main.CastRange) * 32.0, "cost, reuse and range of 44262")

func death_shot_lands() -> void:
	rows.as_class(JOB, ["데스샷"], "라이플")
	t.world.level = 80
	var target: TwilightMonster = rows.monster()
	target.monster_level = 80
	# AC and evasion that stop an ordinary shot.
	target.armor_class = -200
	t.check(t.skills.physical_hit_chance(t.world._ranged_accuracy_stat(), target, "ranged") < 0.5, "an ordinary shot mostly misses this target")
	rows.near(t.skills.hit_chance(t.resolved("데스샷"), target), 0.95, "its +4000 accuracy passes the AC and the evasion")
	# Each shot has its own hit roll (0.95 at best), only the second one stuns.
	var low: int = int(rows.spell(FIRST, "SpellDamageBase") + rows.spell(FIRST, "SpellDamageDiceNumber"))
	var total: int = 0
	var none: int = 0
	var stunned: int = 0
	var longest: float = 0.0
	target.monster_level = 110
	for i: int in 400:
		t.skills.status.clear()
		target.stun_remaining = 0.0
		var lost: int = t.lost([target], func() -> void: rows.cast_full("데스샷", target))[0]
		total += lost
		if lost == 0: none += 1
		elif not t.check(lost >= low, "a shot does at least its row's damage: %d" % lost): break
		if target.stun_remaining > 0.0: stunned += 1
		longest = maxf(longest, target.stun_remaining)
	var average: float = low + rows.spell(FIRST, "SpellDamageDiceNumber") * (rows.spell(FIRST, "SpellDamageDiceSpotCount") - 1.0) / 2.0
	t.check(none < 10 and total / 400.0 > 2.0 * average * 0.9, "both shots land: %.1f a cast, %d without any" % [total / 400.0, none])
	var chance: float = rows.by_level(SECOND, -30) * 0.95
	t.check(absf(stunned - 400 * chance) <= 4.0 * sqrt(400 * chance * (1.0 - chance)), "one stun roll a cast: %d of 400 at %.2f" % [stunned, chance])
	t.check(longest > 5.0 and longest <= rows.spell(SECOND, "SpellDebuffMaxDuration") + 0.001, "up to 7 s: %.2f" % longest)
	target.monster_level = 80
	t.check(rows.cast_until("데스샷", target, func() -> bool: return target.is_stunned()), "it stuns")
	rows.live(target, 7.2)
	t.check(rows.free_of_status(target), "and it ends by itself")
