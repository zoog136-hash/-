extends "res://tests/original_proc_main_base.gd"
## 광전사 크래쉬, 샤우팅 on their original rows (user decision 2026-12-22).
## Before: 10% for a separate hit of 20 with any weapon; 6 melee damage and 10%
## attack speed for 8 s, every 7 s.
const CRASH = "lm_a0a768c51a6b7838"
const SHOUT = "lmref_651c26de0f8e3f68"
var held: String = "도끼"

func job() -> String: return "광전사"
func marker() -> String: return "ORIGINAL_PROC_BERSERKER"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held}
func skill_ids() -> Array: return [CRASH]

func cases() -> void:
	for kind: String in ["도끼", "창", "한손검"]:
		held = kind
		prepare(["크래쉬"])
		var target: TwilightMonster = spawn(Vector2(40, 0))
		skills.status.set_modifiers(target, "fixture", 600, {"reduction":40})
		var amounts: Dictionary = {}
		for i: int in 3000:
			var before: int = target.hp
			world._deal_successful_player_hit(target, 100, false, "melee", true, false, {}, true)
			amounts[before - target.hp] = int(amounts.get(before - target.hp, 0)) + 1
		evidence["crash " + kind] = amounts
		if kind == "한손검": check(amounts.keys() == [60], "axes and spears only: %s" % amounts)
		else: check(amounts.size() == 2 and absi(int(amounts.get(180, 0)) - 300) < 85, "10%% deal three times the reduced hit: %s" % amounts)
		var before: int = target.hp
		for i: int in 200: world._deal_successful_player_hit(target, 100, false, "melee", true, true)
		check(before - target.hp == 200 * 60, "not on skill hits")
		check(skills.after_reduction_multiplier(skills.attack_context("ranged", false, true)) == 1.0, "nor ranged ones")
	held = "도끼"
	prepare(["샤우팅"])
	var victim: TwilightMonster = spawn(Vector2(40, 0))
	for by_player: bool in [false, true]:
		world.active_skill_buffs.clear()
		world.skill_cooldowns.clear()
		if by_player: procs.on_player_kill(victim)
		else: skills.trigger("on_kill", victim)
		check([skills.stat("attackSpeed"), skills.stat("castSpeed"), skills.stat("meleeDamage")] == [10.0, 10.0, 0.0], "10%% attack and cast speed: %s" % [[skills.stat("attackSpeed"), skills.stat("castSpeed"), skills.stat("meleeDamage")]])
		var buff: Dictionary = world.active_skill_buffs.get("샤우팅", {})
		check(float(buff.get("remaining", 0)) == 6.0 and is_equal_approx(float(buff.get("skill_stats", {}).get("speed", 0)), 1.1), "6 seconds, move speed 10%%: %s" % buff.get("remaining"))
		check(float(world.skill_cooldowns.get(SHOUT, 0)) == 15.0, "every 15 seconds")
	for link: int in [223032, 223042, 227012]: check(int(bonus_of(link).get("Value", 0)) == 100000, "speed row %d" % link)
	check(read_value(74352, "SpellBuffDuration") == 6 and int(SOURCE.row("SpellClass", 74432).CastDelay) == 15000, "6 s and 15 s in the rows")
