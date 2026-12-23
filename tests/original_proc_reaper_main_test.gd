extends "res://tests/original_proc_main_base.gd"
## 사신 passives on their original rows (user decision 2026-12-22). Before: 데스
## 리퍼 74 HP per kill, 데스 블로우 a separate hit of 78 every ten, 데스 사이드 31%
## for 6 s.
const REAPER = "lmref_4ffea6318ee8863c"
const BLOW = "lmref_d588079d2ad908b9"
const SCYTHE = "lmref_9b4207a9d26dedf6"
const FIELDS = {"ArmorClassBonus":["ac", -1.0], "MeleeEvasion":["dg", 1.0], "DamageReduction":["reduction", 1.0], "MeleeDamage":["source_melee_damage", 1.0],
	"RangeDamage":["source_ranged_damage", 1.0], "MagicDamage":["source_magic_damage", 1.0], "DamageReductionPercent":["source_melee_reduction_pct", 0.0001], "SpecialResistance":["status_resistance_6", 0.0001]}
var held: String = "사이드"

func job() -> String: return "사신"
func marker() -> String: return "ORIGINAL_PROC_REAPER"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held}
func skill_ids() -> Array: return [BLOW]

func cases() -> void:
	death_reaper()
	death_blow()
	death_scythe()

func death_reaper() -> void:
	prepare(["데스 리퍼"])
	var victim: TwilightMonster = spawn(Vector2(40, 0))
	world.hp = 100
	for i: int in 3: skills.trigger("on_kill", victim)
	check(int(world.hp) == 106, "2 HP per monster: %d" % world.hp)
	victim.monster_level = world.level + 3
	var full: int = 0
	for i: int in 400:
		world.hp = 1
		procs.on_player_kill(victim)
		if int(world.hp) == world._effective_max_hp(): full += 1
		elif int(world.hp) != 1: check(false, "all or nothing")
	check(absi(full - 200) < 50, "half of the AI users restore all HP: %d of 400" % full)
	victim.monster_level = world.level + 4
	world.hp = 1
	for i: int in 50: procs.on_player_kill(victim)
	check(int(world.hp) == 1, "within three levels only")
	for link: Array in [[174514, 2], [174524, 100], [174534, 500000], [174544, 3]]: check(int(bonus_of(link[0]).get("Value", 0)) == link[1], "row %d" % link[0])

func death_blow() -> void:
	prepare(["데스 블로우"])
	var target: TwilightMonster = spawn(Vector2(40, 0))
	var seen: Array = []
	for i: int in 20:
		seen.append(lost([target], func() -> void: world._deal_successful_player_hit(target, 100, false, "melee", true, false, {}, true))[0])
		# Skill hits in between do not count.
		world._deal_successful_player_hit(target, 100, false, "melee", true, true)
	check(range(20).all(func(index: int) -> bool: return seen[index] == (300 if index % 10 == 9 else 100)), "every tenth attack deals three times its damage: %s" % [seen])
	var before: int = target.hp
	for i: int in 10: world._try_trigger_passives("on_hit", target, "melee", true, false)
	check(target.hp == before, "and there is no separate hit")
	held = "한손검"
	prepare(["데스 블로우"])
	attack(target if is_instance_valid(target) else spawn(Vector2(40, 0)))
	check(procs.options().is_empty(), "a scythe only")
	held = "사이드"
	check(int(bonus_of(175054).get("Value", 0)) == 10, "DeathBlowCount")

func death_scythe() -> void:
	for tier: Array in [[["데스 사이드"], 0.12, 77863, 175194], [["데스 사이드", "데스 사이드(레퀴엠)"], 0.12, 77873, 175264], [["데스 사이드", "데스 사이드(레퀴엠)", "데스 사이드 (이클립스)"], 0.15, 77883, 175274]]:
		prepare(tier[0])
		var target: TwilightMonster = spawn(Vector2(40, 0))
		check(is_equal_approx(float(bonus_of(tier[3]).Value) / 1000000.0, tier[1]), "chance row %d" % tier[3])
		var expected: Dictionary = {}
		for stack: Dictionary in SOURCE.related("BuffStack", "BuffClassID", tier[2]):
			var values: Dictionary = {}
			for link: Dictionary in SOURCE.related("BuffStackBonus", "BuffStackID", int(stack.ID)):
				var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
				var field: Array = FIELDS.get(str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name), [])
				if not field.is_empty(): values[field[0]] = float(bonus.Value) * field[1]
			expected[int(stack.StackCount)] = values
		var procs_seen: int = 0
		var stacks: int = 0
		var last: float = 0.0
		var attacks: int = 0
		while stacks < 3 and attacks < 600:
			attack(target)
			attacks += 1
			if skills.status.modifier(target, "ac") != last:
				last = skills.status.modifier(target, "ac")
				stacks += 1
				for field: String in expected[stacks]: check(is_equal_approx(skills.status.modifier(target, field), expected[stacks][field]), "%s stack %d %s: %s" % [tier[0][-1], stacks, field, skills.status.modifier(target, field)])
		check(stacks == 3, "three stacks")
		skills.status.tick(11.9)
		check(skills.status.modifier(target, "ac") == last, "12 seconds")
		skills.status.tick(0.2)
		check(skills.status.modifier(target, "ac") == 0.0, "all stacks end together")
		for i: int in 3000:
			attack(target)
			if skills.status.modifier(target, "ac") != 0.0:
				procs_seen += 1
				skills.status.remove_modifiers(target, "reference:" + SCYTHE)
		evidence[tier[0][-1]] = procs_seen
		check(absf(procs_seen - 3000 * tier[1]) < 5.0 * sqrt(3000 * tier[1]), "fires at %d%%: %d of 3000" % [tier[1] * 100, procs_seen])
	held = "한손검"
	prepare(["데스 사이드"])
	var other: TwilightMonster = spawn(Vector2(40, 0))
	for i: int in 300: attack(other)
	check(skills.status.modifier(other, "ac") == 0.0, "a scythe only")
	held = "사이드"
