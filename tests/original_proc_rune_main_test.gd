extends "res://tests/original_proc_main_base.gd"
## 마검사 팔랑크스, 에테르 웨폰 on their original rows (user decision 2026-12-22).
## Before: every hit added a stack for 12 s, up to 5.
const PHALANX = "lm_9e207b108d2877cd"
const ETHER = "lm_21741c93e22e101f"

func job() -> String: return "마검사"
func marker() -> String: return "ORIGINAL_PROC_RUNE"
func weapon() -> Dictionary: return {"name":"검증 마검", "slot":"weapon", "type":"마검"}
func skill_ids() -> Array: return [PHALANX, ETHER]

func cases() -> void:
	limits()
	phalanx()
	ether_weapon()

func limits() -> void:
	for given: Array in [[PHALANX, 79052, 79802], [ETHER, 79662, 80512]]:
		var stack: Dictionary = PROCS.data()[given[0]].options[0].stack
		var expected: Dictionary = {"1":5}
		for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", given[1]):
			var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
			if str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name) == "IncreaseMaxBuffStackCount": expected[str(int(link.CharacterLevel))] = 5 + int(bonus.Value)
		check(stack.limits.size() == 4 and expected.keys().all(func(level: String) -> bool: return int(stack.limits.get(level, 0)) == expected[level]), "stack limits by level: %s" % expected)
		for row: Dictionary in SOURCE.related("BuffStack", "BuffClassID", given[2]):
			for link: Dictionary in SOURCE.related("BuffStackBonus", "BuffStackID", int(row.ID)):
				var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
				var percent: bool = str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name).ends_with("Percent")
				check(int(bonus.Value) == int(row.StackCount) * (10000 if percent else 1), "stack %d is worth %d" % [row.StackCount, bonus.Value])

func count(id: String) -> int: return int(skills.stacks.get(id, {}).get("count", 0))

func phalanx() -> void:
	for level: Array in [[59, 5], [60, 6], [70, 8], [80, 10]]:
		prepare(["팔랑크스"], level[0])
		var attacker: TwilightMonster = spawn(Vector2(40, 0))
		for i: int in 200:
			world.skill_cooldowns.clear()
			if i % 2 == 0: skills.trigger("on_damaged", attacker)
			else: skills.on_evaded(attacker)
		check(count(PHALANX) == level[1], "level %d: %d stacks" % [level[0], count(PHALANX)])
		check(skills.stat("damageReduction") == float(level[1]) and skills.received_reduction_percent("magic", false) == float(level[1]) and skills.received_reduction_percent("melee", true) == float(level[1]), "1 and 1%% per stack: %s, %s" % [skills.stat("damageReduction"), skills.received_reduction_percent("magic", false)])
	skills.tick(4.9)
	check(count(PHALANX) == 10, "5 seconds")
	for left: int in [9, 8]:
		skills.tick(0.2 if left == 9 else 5.0)
		check(count(PHALANX) == left, "then one stack at a time: %d" % count(PHALANX))
	for i: int in 8: skills.tick(5.0)
	check(count(PHALANX) == 0 and skills.stat("damageReduction") == 0.0, "until none is left")
	var attacker: TwilightMonster = spawn(Vector2(40, 0))
	for missed: bool in [false, true]:
		var before: int = fired(PHALANX + ":0")
		for i: int in 3000:
			world.skill_cooldowns.clear()
			if missed: skills.on_evaded(attacker)
			else: skills.trigger("on_damaged", attacker)
		var seen: int = fired(PHALANX + ":0") - before
		check(absi(seen - 900) < 130, "30%%, missed %s: %d of 3000" % [missed, seen])

func ether_weapon() -> void:
	for level: Array in [[49, 5], [50, 6], [60, 8], [70, 10]]:
		prepare(["에테르 웨폰"], level[0])
		var target: TwilightMonster = spawn(Vector2(40, 0))
		var plain: Array = [skills.stat("meleeDamage"), skills.stat("meleeHit"), skills.stat("rangedDamage")]
		for i: int in 200: attack(target, "melee", false, i % 2 == 0)
		check(count(ETHER) == level[1], "level %d: %d stacks" % [level[0], count(ETHER)])
		check([skills.stat("meleeDamage") - plain[0], skills.stat("meleeHit") - plain[1], skills.stat("rangedDamage") - plain[2]] == [float(level[1]), float(level[1]), 0.0], "melee damage and hit 1 per stack")
	var target: TwilightMonster = spawn(Vector2(40, 0))
	rate(ETHER + ":0", target, 0.3)
	var before: int = fired(ETHER + ":0")
	for i: int in 300: skills.trigger("on_hit", target, catalog.record_for("에테르 웨폰"))
	check(fired(ETHER + ":0") == before, "normal attacks only")
	check(is_equal_approx(float(PROCS.data()[ETHER].options[0].reuse), float(SOURCE.row("SpellClass", 97222).CastDelay) / 1000.0) and read_value(97222, "SpellBuffDuration") == 5, "0.1 s and 5 s in the rows")
