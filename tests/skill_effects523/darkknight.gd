extends RefCounted
## 칼립소 and the 리벤지 스턴 of 카운터 리벤지(다크로드), against their own rows.
const JOB := "암흑기사"
const CALYPSO := "칼립소"
const REVENGE := "카운터 리벤지"
const TIERS: Array = ["카운터 리벤지", "카운터 리벤지(어벤져)", "카운터 리벤지(다크로드)"]
var t

func run(suite) -> void:
	t = suite
	ground()
	strikes_roll()
	level_and_boss()
	users()
	revenge()
	revenge_swords()
	revenge_rolls()
	revenge_auto()
	undead()
	dimension()
	soul()

func value(spell: int, name: String) -> float: return float(t.read_value(spell, name))
## The slowest of the slows on the target, in percent of its speed.
func modifier(target, name: String) -> float: return t.skills.status.modifier(target, name)
func buff_value(buff: int, name: String) -> float: return float(t.catalog.source523.buff_flags(buff).get(name, 0)) * 0.0001

func at(offset: Vector2, level: int = 90):
	var enemy = t.spawn(offset)
	enemy.monster_level = level
	enemy.silence_resistance = 0 # a 100 % row then never fails by chance
	return enemy

## The hit roll has its own cases (strikes_roll, revenge_rolls): elsewhere every
## strike lands. After arrange().
func sure() -> void:
	for plate: Dictionary in t.catalog._resolved_reference(t.record(CALYPSO)).approx_child.plates: plate["source_hit_chance"] = 1.0

## 34862 is SpellTypeID 3: worn from the next tick on while it is learned.
func wear() -> void:
	t.skills._keep_always_on()
	t.check(t.world.active_skill_buffs.has(REVENGE), "카운터 리벤지 is on by itself")
	# An old save holds it as a timed buff: its seconds would stand still.
	t.world.active_skill_buffs[REVENGE].erase("passive")
	t.skills._keep_always_on()
	t.check(bool(t.world.active_skill_buffs[REVENGE].get("passive", false)), "an old save's timed one is shown as the passive it is")
func row_of(spell: int) -> Dictionary: return t.SOURCE.row("SpellClass", spell)

## An evasion opens 88902 on the slot; `lands`: its hit is certain.
func evade(enemy, lands: bool = true) -> void:
	t.skills.on_evaded(enemy, "melee")
	var id: String = str(t.record(REVENGE).id)
	if lands and t.skills.stages.has(id): t.skills.stages[id].skill.approx_child["source_hit_chance"] = 1.0

func ground() -> void:
	t.arrange([CALYPSO], "한손검")
	var row: Dictionary = t.SOURCE.row("SpellClass", 89152)
	var skill: Dictionary = t.resolved(CALYPSO)
	t.check([float(skill.cooldown), int(skill.mp), float(skill.range), skill["items"]] == [float(row.CastDelay) / 1000.0, int(row.MPCost), float(row.CastRange) * 32.0, {"명예 코인":int(row.SpellMaterialItemAmount)}], "89152: cost, material, reuse and range of its row")
	t.check(str(skill.desc).contains("3칸"), "the text names the area")
	for slowed: int in [30, 15]: t.check(str(skill.desc).contains("공격 속도 %d%% 감소" % slowed), "and the attack speed: %d%%" % slowed)
	var cells: float = float(t.SOURCE.row("SpellClass", 89312).TargetAreaRadius) * 48.0
	sure()
	var enemy = at(Vector2(64, 0))
	var near = at(Vector2(64, 0) + Vector2(cells - 4.0, 0).rotated(0.4))
	var far = at(Vector2(64, 0) + Vector2(-cells - 6.0, 0))
	var strikes: Array = []
	var before: int = enemy.hp
	t.check(t.cast(CALYPSO, enemy), "칼립소 starts")
	strikes.append(before - enemy.hp)
	var low: int = int(value(89312, "SpellDamageBase") + value(89312, "SpellDamageDiceNumber"))
	t.check(strikes[0] >= low, "89312 strikes at once: %d, row %d and the weapon" % [strikes[0], low])
	t.check(near.hp < near.max_hp and far.hp == far.max_hp, "3 cells around the target, no farther")
	t.check(is_equal_approx(modifier(enemy, "source_move_decrease_pct"), buff_value(77262, "MoveSpeedPercentDecrease")) and is_equal_approx(modifier(enemy, "source_attack_speed_pct"), buff_value(77262, "AttackSpeedBonus")), "77262: movement and attack speed, %s" % [modifier(enemy, "source_move_decrease_pct")])
	t.check(enemy.silence_remaining > 0.0 and enemy.silence_remaining <= value(89722, "SpellDebuffMaxDuration") + 0.01 and modifier(enemy, "source_cannot_teleport") > 0.0, "77262: no skill, spell or teleport for 2 s")
	# The field stays where the target stood.
	enemy.global_position += Vector2(cells * 3.0, 0)
	var late = at(Vector2(64, 0))
	var held: int = enemy.hp
	t.pass_time(value(89312, "SpellPlateInterval") / 1000.0)
	t.check(enemy.hp == held and late.hp < late.max_hp, "the field stays; who walks in is struck")
	t.pass_time(1.1)
	late.hp = late.max_hp
	t.pass_time(0.5)
	t.check(late.hp == late.max_hp, "2.5 s hold three strikes, one second apart")
	t.pass_time(0.5)
	var meteor: int = late.max_hp - late.hp
	t.check(meteor >= int(value(89322, "SpellDamageBase") + value(89322, "SpellDamageDiceNumber")), "89322 falls after its interval of 3 s: %d" % meteor)
	t.check(modifier(late, "source_move_decrease_pct") > 0.0 and t.skills.status.has_source_debuff(late, 77372), "77372 on those it struck")
	t.pass_time(value(89542, "SpellDebuffMaxDuration") + 0.2)
	t.check(t.skills.status.has_source_debuff(late, 77122) and not t.skills.status.has_source_debuff(late, 77372) and is_equal_approx(modifier(late, "source_move_decrease_pct"), buff_value(77122, "MoveSpeedDecrease")) and is_equal_approx(modifier(late, "source_attack_speed_pct"), buff_value(77122, "AttackSpeedBonus")), "ChainBuffClassID 77122 follows 77372")
	held = late.hp
	t.pass_time(float(t.catalog.source523.buff_flags(77372).ChainBuffDuration) + 0.3)
	for i: int in 30: late._physics_step(0.1) # the monster's own status clocks
	t.check(modifier(late, "source_move_decrease_pct") == 0.0 and late.silence_remaining <= 0.0 and late.hp == held, "everything ends, one meteor only")
	# An enemy the first strike kills does not end the field.
	t.arrange([CALYPSO], "한손검")
	sure()
	enemy = at(Vector2(64, 0))
	enemy.hp = 1
	near = at(Vector2(80, 0))
	t.cast(CALYPSO, enemy)
	held = near.hp
	t.pass_time(1.1)
	t.check(enemy.dead and near.hp < held, "the field outlasts the target")

## Each strike rolls its hit as 뱅가드 does (skill_service.hit_chance). 89312 and
## 89322 have no IgnoreAttackResult row: a missed strike leaves no debuff.
func strikes_roll() -> void:
	t.arrange([CALYPSO], "한손검", 80)
	var skills = t.skills
	var world = t.world
	var enemy = at(Vector2(64, 0), 80)
	var plates: Array = t.resolved(CALYPSO).approx_child.plates
	for resistance: int in [0, 100, 10000]:
		enemy.magic_resistance = resistance
		for index: int in 2:
			var node: Dictionary = plates[index]
			t.check(int(node.spell_id) == [89312, 89322][index] and value(int(node.spell_id), "IgnoreAttackResult") == 0.0, "%d has no IgnoreAttackResult" % int(node.spell_id))
			var plate: Dictionary = {"owner":str(t.record(CALYPSO).id), "node":node, "at":enemy.global_position, "aimed":weakref(enemy), "life_id":enemy.life_id}
			var hits: int = 0
			var wrong: int = 0
			for i: int in 200:
				skills.status.clear()
				enemy.silence_remaining = 0.0
				enemy.hp = enemy.max_hp
				skills.AREA_BUNDLE.strike(skills, plate)
				hits += int(enemy.hp < enemy.max_hp)
				wrong += int((enemy.hp < enemy.max_hp) != skills.status.has_source_debuff(enemy, [77262, 77372][index]))
			near_rate(hits, 200, skills.hit_chance(node, enemy), "%d strikes at MR %d" % [int(node.spell_id), resistance])
			t.check(wrong == 0, "a missed strike leaves no debuff, one that lands always (100 %%): %d wrong" % wrong)
	var struck: int = 0
	for i: int in 60:
		world.mp = world._effective_max_mp()
		enemy.hp = enemy.max_hp
		t.cast(CALYPSO, enemy)
		struck += int(enemy.hp < enemy.max_hp)
	near_rate(struck, 60, skills.hit_chance(plates[0], enemy), "the cast's first strike at MR 10000")

func level_and_boss() -> void:
	# 100 %, 5 %p for each level below: 60 against 72 leaves 40 %.
	t.arrange([CALYPSO], "한손검", 80)
	var skill: Dictionary = t.resolved(CALYPSO)
	var field: Dictionary = skill.approx_child.plates[0].follow[0]
	var step: float = value(89722, "SpellHitProbabilityMultiplier") / 100.0
	for row: Array in [[80, 80], [80, 92], [80, 60], [80, 110]]:
		var enemy = at(Vector2(64, 0), row[1])
		var wanted: float = clampf(1.0 + step * float(row[0] - row[1]), 0.0, value(89722, "SpellHitProbabilityMax") / 1000000.0)
		enemy.set("silence_resistance", 0)
		var found: float = t.skills.status.chance(field.merged({"status_chance":field.hit_chance}), enemy, t.world)
		t.check(is_equal_approx(found, wanted), "89722 at %d against %d: %.2f, row %.2f" % [row[0], row[1], found, wanted])
		enemy.free()
	# An immune monster keeps its skills; the damage is the same.
	var immune = at(Vector2(64, 0), 80)
	immune.status_immunities.append("silence")
	sure()
	t.cast(CALYPSO, immune)
	t.check(immune.hp < immune.max_hp and immune.silence_remaining <= 0.0, "a silence immunity holds")

## An AI user who is no enemy of the player.
func neutral(offset: Vector2) -> Variant:
	var users = t.world.ai_users
	var user: Variant = users.spawn_one()
	if not t.check(user != null, "an AI user"): return null
	user.set_physics_process(false)
	users.state.purple.clear()
	users.state.set_alignment(user.user_id, 0)
	users.state.state.roster[user.user_id].clan = ""
	users.state.state.roster[user.user_id].personality = "defender" # a "justice" user turns on who attacks the innocent
	users.state.clear_grudge(user.user_id, users.PLAYER)
	users.state.clear_grudge(users.PLAYER, user.user_id)
	user.foe = null
	user.foe_kind = ""
	user.max_hp = 1000000
	user.hp = user.max_hp
	user.silence_resistance = 0
	user.monster_level = 60
	user.global_position = t.world.player.global_position + offset
	t.check(users.excluded_from_nearest(user), "who is no enemy")
	return user

func leave(user: Variant) -> void:
	t.world.ai_users.actors.erase(user.user_id)
	t.world.ai_users.state.purple.clear()
	user.free()

## TargetKind 681 names enemy PCs: a user who is no enemy is left alone, unless
## the player aims at that one.
func users() -> void:
	t.arrange([CALYPSO], "한손검")
	sure()
	var world = t.world
	var user: Variant = neutral(Vector2(80, 0))
	if user == null: return
	var enemy = at(Vector2(64, 0))
	t.cast(CALYPSO, enemy)
	t.check(enemy.hp < enemy.max_hp and user.hp == user.max_hp and not user.is_silenced(), "is not struck")
	world.ai_users.on_player_hits_ai(user)
	t.pass_time(1.1)
	t.check(user.hp < user.max_hp and user.is_silenced(), "an enemy user is, and is silenced")
	leave(user)
	t.arrange([CALYPSO], "한손검")
	sure()
	user = neutral(Vector2(64, 0))
	var other: Variant = neutral(Vector2(84, 0))
	if user == null or other == null: return
	world.inventory["명예 코인"] = 1000
	t.check(t.cast(CALYPSO, user), "칼립소 on a user who is no enemy")
	t.pass_time(4.0)
	t.check(user.max_hp - user.hp >= int(value(89312, "SpellDamageBase")) * 3 + int(value(89322, "SpellDamageBase")) and not world.ai_users.excluded_from_nearest(user), "strikes him with every plate and makes him an enemy: %d" % (user.max_hp - user.hp))
	t.check(1000 - int(world.inventory["명예 코인"]) == int(t.SOURCE.row("SpellClass", 89152).SpellMaterialItemAmount), "for its material, once")
	t.check(other.hp == other.max_hp and world.ai_users.excluded_from_nearest(other), "the user beside him is left alone")
	leave(user)
	leave(other)

func revenge() -> void:
	t.arrange(TIERS, "한손검")
	var skills = t.skills
	var id: String = str(t.record(REVENGE).id)
	var rule: Dictionary = t.SOURCE.row("SpellCounterRevengeCategory", int(value(56964, "CounterRevenge")))
	var enemy = at(Vector2(64, 0))
	enemy.set("stun_resistance", 0)
	var asleep: bool = t.world.active_skill_buffs.is_empty() and not t.cast(REVENGE)
	wear()
	t.check(asleep and int(row_of(34862).SpellTypeID) == 3 and not t.cast(REVENGE) and skills.stages.is_empty(), "카운터 리벤지 is a passive: on without a press, nothing open yet")
	skills.on_evaded(enemy, "melee")
	t.check(skills.stages.has(id) and is_equal_approx(float(skills.stages[id].left), float(rule.EmitTimeout) / 1000.0) and not bool(skills.stages[id].by_hand), "an evasion opens 88902 for EmitTimeout, AUTO may use it (IsAuto)")
	var stage: Dictionary = skills.stage_skill(t.record(REVENGE), true)
	var spell: Dictionary = t.SOURCE.row("SpellClass", 88902)
	t.check(stage["items"] == {"흑마법 결정체":int(spell.SpellMaterialItemAmount)} and is_equal_approx(float(stage.range), float(spell.CastRange) * 32.0) and str(stage.mode) == "attack", "88902: material and range")
	var stun: Dictionary = stage.approx_child.next
	t.check(is_equal_approx(float(stun.hit_chance), value(39831, "SpellHitProbabilityBase") / 1000000.0) and stun.duration == [value(39831, "SpellDebuffMinDuration"), value(39831, "SpellDebuffMaxDuration")] and float(stun.resist_ignore) == 3.0 and is_equal_approx(float(stun.status_level_step), value(39831, "SpellHitProbabilityMultiplier") / 100.0), "39831: chance, level step, seconds and ignored resistance")
	var undead: Dictionary = stun.next
	t.check(is_equal_approx(float(undead.hit_chance), value(65121, "SpellHitProbabilityBase") / 1000000.0) and is_equal_approx(float(undead.pc_area.radius), float(t.SOURCE.row("SpellClass", 65121).TargetAreaRadius) * 48.0) and is_equal_approx(float(undead.modifiers.source_move_decrease_pct), buff_value(54232, "MoveSpeedDecrease")), "65121: chance, area and slow")
	# Its strikes, one for each opening.
	var stunned: int = 0
	var slowed: int = 0
	var lowest: int = 1 << 30
	var rounds: int = 400
	for i: int in rounds:
		t.world.skill_cooldowns.clear()
		skills.status.clear()
		enemy.stun_remaining = 0.0
		evade(enemy)
		enemy.hp = enemy.max_hp # the evasion's own answer strikes as well
		t.world.inventory["흑마법 결정체"] = 10
		t.world.hp = t.world._effective_max_hp()
		t.world.mp = t.world._effective_max_mp()
		t.world.skill_cooldowns[REVENGE] = 9.0
		t.world.skill_global_cooldown = 0.0
		if not t.cast(REVENGE, enemy, true): t.check(false, "the open strike is used"); return
		if i == 0: t.check(int(t.world.inventory["흑마법 결정체"]) == 10 - int(spell.SpellMaterialItemAmount) and skills.stages.is_empty() and float(t.world.skill_cooldowns[REVENGE]) == 9.0, "it pays its material once and leaves the buff's own reuse")
		lowest = mini(lowest, enemy.max_hp - enemy.hp)
		if enemy.is_stunned(): stunned += 1
		if modifier(enemy, "source_move_decrease_pct") > 0.0: slowed += 1
	t.check(lowest >= int(value(88902, "SpellDamageBase") + value(88902, "SpellDamageDiceNumber")), "88902: 200 + 10d10 and the weapon, least %d" % lowest)
	var stuns: float = skills.status.chance(stun.merged({"status_chance":stun.hit_chance}), enemy, t.world)
	near_rate(stunned, rounds, stuns, "39831")
	near_rate(slowed, rounds, stuns * clampf(float(undead.hit_chance) + float(undead.status_level_step) * float(t.world.level - enemy.monster_level), 0.0, value(65121, "SpellHitProbabilityMax") / 1000000.0), "다크 언데드 after a stun")
	t.pass_time(value(65121, "SpellDebuffMaxDuration") + 0.5)
	t.check(modifier(enemy, "source_move_decrease_pct") == 0.0, "다크 언데드 ends")
	# Not again before NextActivateCoolTime, and closed after EmitTimeout.
	t.world.skill_cooldowns.clear()
	skills.on_evaded(enemy, "melee")
	t.pass_time(float(rule.EmitTimeout) / 1000.0 + 0.1)
	t.check(skills.stages.is_empty() and is_equal_approx(float(t.world.skill_cooldowns["evade_stage:88902"]), float(rule.NextActivateCoolTime) / 1000.0), "it closes after 5 s; 9 s from one opening to the next")
	skills.on_evaded(enemy, "melee")
	t.check(skills.stages.is_empty(), "an evasion within the 9 s opens nothing")
	# It never runs out, and dispelled it is back at the next tick.
	t.pass_time(40.0)
	t.check(t.world.active_skill_buffs.has(REVENGE), "still on after 40 s")
	t.arrange(TIERS, "한손검")
	enemy = at(Vector2(64, 0))
	skills.on_evaded(enemy, "melee")
	t.check(skills.stages.is_empty(), "nor an evasion without the buff")

## The 리벤지 소드 of the lower tiers (88882, 88892), and the potion rows of the
## three buffs: one BuffGroup, so 10 and 8 % once whatever is learned.
func revenge_swords() -> void:
	var skills = t.skills
	for tier: Array in [[1, 88882, 34862, 54352], [2, 88892, 89142, 77212]]:
		t.arrange(TIERS.slice(0, tier[0]), "한손검")
		var enemy = at(Vector2(64, 0))
		wear()
		t.check([skills.stat("potionFlat"), skills.stat("potionPct")] == [value_of(tier[3], "HPPotionIncreaseStatic"), value_of(tier[3], "HPPotionIncreasePercent") / 10000.0], "%d potions: %s" % [tier[3], [skills.stat("potionFlat"), skills.stat("potionPct")]])
		evade(enemy)
		var stage: Dictionary = skills.stage_skill(t.record(REVENGE), true)
		var row: Dictionary = row_of(tier[1])
		if stage.is_empty(): t.check(false, "%d opens" % tier[1]); continue
		t.check(int(stage.stage_spell523) == int(value(tier[2], "PassiveCastSpellClassID")) and stage["items"] == {"흑마법 결정체":int(row.SpellMaterialItemAmount)} and is_equal_approx(float(stage.range), float(row.CastRange) * 32.0) and not stage.approx_child.has("next"), "%d: material and range, no stun" % tier[1])
		var plain: float = 0.0
		var dealt: float = 0.0
		var rounds: int = 200
		for i: int in rounds:
			t.world.skill_cooldowns.clear()
			t.world.skill_global_cooldown = 0.0
			evade(enemy)
			enemy.hp = enemy.max_hp
			plain += int(t.world._normal_hit_damage_roll(enemy, "melee", {}, -1).damage)
			t.world.inventory["흑마법 결정체"] = 10
			if not t.cast(REVENGE, enemy, true): t.check(false, "%d is used" % tier[1]); return
			dealt += enemy.max_hp - enemy.hp
		var base: float = value(tier[1], "SpellDamageBase") + 1.0
		t.evidence["sword %d" % tier[1]] = [snappedf(plain / rounds, 0.1), base, snappedf(dealt / rounds, 0.1)]
		t.check(absf(dealt - plain - base * rounds) < 0.1 * dealt, "%d: 99 + 1 and the weapon, %s" % [tier[1], t.evidence["sword %d" % tier[1]]])

func value_of(buff: int, name: String) -> float:
	for entry: Dictionary in t.catalog.source523.buff_data(buff).bonuses:
		if str(entry.type.Name) == name and int(entry.link.get("MinSpellLevel", 0)) == 0: return float(entry.bonus.Value)
	return 0.0

## 88902 rolls its hit once for everything after it (no IgnoreAttackResult row);
## 39831 follows its damage; 65121 only a stun that landed.
func revenge_rolls() -> void:
	t.check(value(88902, "IgnoreAttackResult") == 0.0 and value(39831, "NextSpellClassID") == 65121.0, "88902 -> 39831 -> 65121, no IgnoreAttackResult")
	var skills = t.skills
	var world = t.world
	for case: String in ["stun", "immune", "miss"]:
		t.arrange(TIERS, "한손검", 80)
		var enemy = at(Vector2(64, 0), 60)
		var beside = at(Vector2(90, 0), 60)
		enemy.stun_resistance = 0
		if case == "immune": enemy.status_immunities.append("stun")
		if case == "miss": enemy.magic_resistance = 10000
		wear()
		var seen: Dictionary = {"hit":0, "stun":0, "slow":0, "beside":0, "without a stun":0, "without a hit":0}
		var expected: float = 0.0
		for i: int in 200:
			world.skill_cooldowns.clear()
			world.skill_global_cooldown = 0.0
			skills.status.clear()
			enemy.stun_remaining = 0.0
			evade(enemy, case != "miss")
			enemy.hp = enemy.max_hp # the evasion's own answer strikes as well
			expected = skills.hit_chance(skills.stages[str(t.record(REVENGE).id)].skill.approx_child, enemy)
			world.inventory["흑마법 결정체"] = 10
			world.hp = world._effective_max_hp()
			world.mp = world._effective_max_mp()
			if not t.cast(REVENGE, enemy, true): t.check(false, "the open strike is used"); return
			var hit: bool = enemy.hp < enemy.max_hp
			var stunned: bool = enemy.is_stunned()
			var slow: bool = skills.status.has_source_debuff(enemy, 54232)
			var other: bool = skills.status.has_source_debuff(beside, 54232)
			seen.hit += int(hit); seen.stun += int(stunned); seen.slow += int(slow); seen.beside += int(other)
			seen["without a stun"] += int((slow or other) and not stunned)
			seen["without a hit"] += int((stunned or slow or other) and not hit)
		t.evidence["88902 " + case] = seen
		t.check(seen["without a stun"] == 0 and seen["without a hit"] == 0, "%s: no 다크 언데드 without a stun, nothing without a hit: %s" % [case, seen])
		near_rate(seen.hit, 200, expected, "88902 (%s)" % case)
		match case:
			"stun": t.check(seen.stun > 150 and seen.slow > 100 and seen.beside > 100, "a stun that lands spreads it: %s" % [seen])
			"immune": t.check(seen.hit == 200 and seen.stun == 0 and seen.slow == 0 and seen.beside == 0, "an immune target takes the damage alone: %s" % [seen])

func near_rate(seen: int, count: int, wanted: float, label: String) -> void:
	t.check(absf(seen - count * wanted) <= maxf(3.0, 5.0 * sqrt(count * wanted * (1.0 - wanted))), "%s: %d of %d, original %.1f%%" % [label, seen, count, wanted * 100.0])

## AUTO uses the open strike on its enemy and leaves the slot alone without one.
func revenge_auto() -> void:
	t.arrange(TIERS, "한손검")
	var world = t.world
	var enemy = at(Vector2(64, 0))
	wear()
	var slots: Array = world.quickslots.duplicate(true)
	for i: int in world.quickslots.size(): world.quickslots[i] = {}
	world.quickslots[0] = {"kind":"skill", "id":REVENGE, "skill_id":str(t.record(REVENGE).id), "auto":true}
	world.inventory["흑마법 결정체"] = 10
	world.skill_global_cooldown = 0.0
	world.selected_monster = enemy
	t.check(not world._run_auto_combat_quickslots(), "the buff's slot does nothing in a fight")
	evade(enemy)
	t.check(t.skills.strikes_now(t.record(REVENGE)) and not t.skills.auto_wants(t.record(REVENGE)), "the buff pass leaves the open strike alone")
	t.check(world._run_auto_combat_quickslots(), "AUTO uses it")
	t.settle()
	t.check(enemy.hp < enemy.max_hp and t.skills.stages.is_empty(), "once")
	t.skills.stages.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	world.inventory["흑마법 결정체"] = 0
	t.skills.on_evaded(enemy, "melee")
	t.check(not world._run_auto_combat_quickslots(), "not without its material")
	# A dispelled buff is back at the next tick, and AUTO never presses for it.
	world.active_skill_buffs.erase(REVENGE)
	t.check(not t.skills.stages.is_empty() and not t.skills.strikes_now(t.record(REVENGE)) and not t.skills.auto_wants(t.record(REVENGE)), "nothing to press while it is off")
	wear()
	t.check(t.skills.strikes_now(t.record(REVENGE)), "the strike is open again for what is left of its 5 s")
	world.selected_monster = null
	world.quickslots = slots

## 다크 언데드 34982: half of the attacks (BuffClass 77062) run node 116354 -> 88712,
## which lays BuffClass 54232; not again before 116354's CastDelay.
func undead() -> void:
	t.arrange(["다크 언데드"], "양손검")
	var enemy = at(Vector2(64, 0))
	enemy.magic_resistance = 500
	var status = t.skills.status
	var attack: Dictionary = {"attack_type":"melee", "by_spell":false, "main_target":true}
	var laid: int = 0
	var rounds: int = 2000
	var kept: Array = []
	for i: int in rounds:
		status.clear()
		t.world.skill_cooldowns.clear()
		t.skills.approx_attack_spells(enemy, attack)
		if modifier(enemy, "source_mr_decrease_pct") <= 0.0: continue
		laid += 1
		if kept.is_empty():
			kept = [modifier(enemy, "source_move_decrease_pct"), modifier(enemy, "source_stun_resistance"), status.magic_resist_change(enemy), float(t.world.skill_cooldowns.get("invoke_spell:116354", 0.0))]
			enemy.magic_resistance = 100
			kept.append(status.magic_resist_change(enemy))
			enemy.magic_resistance = 500
	t.check(kept == [buff_value(54232, "MoveSpeedDecrease"), -5.0, -500.0 * buff_value(54232, "MagicResistDecreasePercent") / 100.0, 2.0, -60.0], "54232: slow 35 %%, stun resistance, MR -20 %% (at least 60), reuse: %s" % [kept])
	near_rate(laid, rounds, 0.5 * minf(value(88712, "SpellHitProbabilityBase") / 1000000.0 + 0.03 * float(t.world.level - enemy.monster_level), 0.8), "다크 언데드")

## 다크 디멘션 57004: the mark stays SaveLocation 5 s; its second press 89262 goes
## back free after 1 s (SpellSuccessCooltime); unused, the 12 s reuse is reset.
func dimension() -> void:
	var name: String = "다크 디멘션"
	var world = t.world
	var held: float = value(57004, "SaveLocation")
	for aimed: bool in [true, false]:
		t.arrange([name], "한손검")
		var id: String = str(t.record(name).id)
		var enemy = at(Vector2(200, 0)) if aimed else null
		var from: Vector2 = world.player.global_position
		t.check(t.cast(name, enemy) and from.distance_to(world.player.global_position) > 60.0 and t.skills.stages[id].mark == from and float(t.skills.stages[id].left) == held, "a mark for 5 s where the dash began")
		var reuse: float = t.reuse(name)
		world.skill_global_cooldown = 0.0
		var mp: int = world.mp
		var stones: Dictionary = world.inventory.duplicate()
		t.check(not t.cast(name, null, true), "not within the first second")
		t.pass_time(1.1)
		t.check(not t.skills.auto_wants(t.record(name)), "AUTO leaves it to the player")
		world.selected_monster = null
		t.check(t.skills.cast(t.record(name), true) and world.player.global_position == from and world.mp == mp and world.inventory == stones and t.reuse(name) == reuse and t.skills.stages.is_empty(), "back to the mark once, free, the reuse runs on")
	t.check(str(t.resolved(name).desc).contains("적 타겟팅 해제") and str(t.resolved(name).desc).contains("%.0f초 안에 다시 누르면" % held), "the text tells both: %s" % t.resolved(name).desc)
	# Unused: the mark goes and the skill is ready again.
	t.arrange([name], "한손검")
	t.check(t.cast(name) and t.reuse(name) > held, "used again")
	t.pass_time(held + 0.2)
	t.check(t.skills.stages.is_empty() and t.reuse(name) == 0.0, "after %.0f s the mark is gone and the reuse is reset, %s left" % [held, t.reuse(name)])
	# A level or another weapon within the 5 s changes nothing about it.
	t.check(t.cast(name), "before a level")
	t.pass_time(1.1)
	t.catalog.revision += 1
	world.level += 1
	world.skill_global_cooldown = 0.0
	t.check(t.skills.cast(t.record(name), true) and t.skills.stages.is_empty(), "a level gained does not close it")
	# Too far for 89262's own range, or another map: refused, still there.
	t.check(t.cast(name), "and again")
	t.pass_time(1.1)
	world.skill_global_cooldown = 0.0
	world.player.global_position += Vector2(float(t.SOURCE.row("SpellClass", 89262).CastRange) * 32.0 + 200.0, 0)
	var there: Vector2 = world.player.global_position
	t.check(not t.skills.cast(t.record(name), true) and world.player.global_position == there and not t.skills.stages.is_empty(), "beyond 15 cells it refuses")
	world.player.global_position = t.ground
	dimension_stairs()

## The mark belongs to its floor. Walking the stairs 481 (Land 75 -> 76) lays
## another ground within 15 cells of the old coordinates: 89262 refuses there.
func dimension_stairs() -> void:
	var name: String = "다크 디멘션"
	var world = t.world
	var home: Dictionary = {"land":int(world.field_map.native_land.ID), "cell":cell()}
	var control: RefCounted = world._aden_play_controller()
	var stairs: Dictionary = t.SOURCE.row("Portal", 481)
	var foot: Vector2i = Vector2i(int(stairs.SourceX), int(stairs.SourceY))
	t.arrange([name], "한손검")
	t.check(control.enter_source_land(75, [foot.x, foot.y, foot.x, foot.y], ["*"]) and int(world.field_map.native_land.ID) == 75, "on Land 75: %s" % control.problem)
	t.check(t.cast(name) and not t.skills.stages.is_empty(), "a mark on Land 75")
	t.pass_time(1.1)
	world.skill_global_cooldown = 0.0
	control.step_source_portal()
	world.portal_cooldown = 0.0
	var there: Vector2 = world.field_map.coordinates.to_world(Vector2(foot))
	for back: int in [2, 1, 0]:
		world.player.global_position = there + Vector2(0, 32.0 * back)
		control.step_source_portal()
	var arrived: Vector2 = world.player.global_position
	t.check(int(world.field_map.native_land.ID) == 76 and control.last_walk_in_portal.get("ok", false), "walked down to Land 76: %s" % control.last_walk_in_portal)
	var stage: Dictionary = t.skills.stages.get(str(t.record(name).id), {})
	t.check(not stage.is_empty() and arrived.distance_to(stage.mark) < float(stage.skill.range), "the old coordinates are within its range")
	t.check(not t.skills.cast(t.record(name), true) and world.player.global_position == arrived, "and it does not go there")
	t.pass_time(5.0)
	t.check(t.skills.stages.is_empty() and t.reuse(name) == 0.0, "the mark ends with its 5 s and resets the reuse")
	t.check(control.enter_source_land(home.land, [home.cell.x, home.cell.y, home.cell.x, home.cell.y], ["*"]) and int(world.field_map.native_land.ID) == home.land, "back: %s" % control.problem)
	t.check(world.player.global_position.distance_to(t.ground) < 48.0, "on the same ground")
	for actor: Node in world.monsters_root.get_children(): actor.set_physics_process(false)

func cell() -> Vector2i: return t.world.field_map.world_to_cell(t.world.player.global_position) + t.world.field_map.coordinates.origin

## 88862 / 89102 SpellWeaponBasedDamage: each strike is the weapon attack plus its dice.
func soul() -> void:
	var name: String = "다크 소울"
	for row: Array in [[[name], 88862], [[name, "다크 소울(어벤져)"], 89102]]:
		t.arrange(row[0], "한손검")
		var stack: RefCounted = t.skills.stackable
		var effect: Dictionary = stack.spec_for(t.record(name)).effect
		var enemy = at(Vector2(32, 0))
		var plain: float = 0.0
		var dealt: float = 0.0
		var rounds: int = 400
		for i: int in rounds:
			enemy.hp = enemy.max_hp
			plain += int(t.world._normal_hit_damage_roll(enemy, "melee", {}, -1).damage)
			stack._plate_hit({"id":str(t.record(name).id), "skill":stack.cast_skill(t.record(name)), "effect":effect})
			dealt += enemy.max_hp - enemy.hp
		var dice: float = value(row[1], "SpellDamageBase") + value(row[1], "SpellDamageDiceNumber") * (value(row[1], "SpellDamageDiceSpotCount") + 1.0) / 2.0
		t.evidence["soul %d" % row[1]] = [snappedf(plain / rounds, 0.1), dice, snappedf(dealt / rounds, 0.1)]
		t.check(int(effect.spell_id) == row[1] and value(row[1], "SpellWeaponBasedDamage") == 1.0 and absf(dealt - plain - dice * rounds) < 0.1 * dealt, "%d: the weapon and its dice, %s" % [row[1], t.evidence["soul %d" % row[1]]])
