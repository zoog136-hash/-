extends "res://tests/original_proc_main_base.gd"
## 슈팅 스타, 디그니티, 블러디 크로우 and 아쿠아 프리즌 on their original rows
## (they ran on self-made numbers, and with the pack struck nothing at all).
## Expected numbers are read from the original rows here.
const SHOOTING = "lmref_80e2ef19f070c48f"
const DIGNITY = "lmref_fb788df51db28781"
const CLAW = "lmref_c094ab3cf2916b1c"
const PRISON = "lmref_564c36c9456904bf"
const SPIRIT = "lmref_dcfd85bd0772499d"
const LUNATIC = "lmref_ac7b29c520ec7508"
const SWITCHES = [["요정", SHOOTING, "활", "ranged", "한손검"], ["군주", DIGNITY, "한손검", "melee", "활"], ["다크엘프", CLAW, "크로우", "melee", "한손검"]]
const RULES = preload("res://scripts/skill_rules.gd")
var who: String = "요정"
var held: String = "활"

func job() -> String: return who
func marker() -> String: return "TOGGLE_SKILLS_ORIGINAL"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held, "small_damage":10, "large_damage":10, "str":50}
func skill_ids() -> Array: return [SHOOTING, DIGNITY, CLAW, PRISON].filter(func(id: String) -> bool: return PROCS.data().has(id))

func cases() -> void:
	for id: String in [SHOOTING, DIGNITY, CLAW, PRISON]:
		if not check(PROCS.data().has(id), "%s runs on its rows" % catalog.record_for(id).name): return
	find_open_ground()
	for part: Callable in [linked_rows, shooting, dignity_off, dignity_on, claw, prison, spirit, window_text, switch_stays, wrong_weapon, never_automatic, old_save, other_classes, damage_and_cost]:
		await part.call()
		await settle()

## The effects of the last strikes end (each holds its pictures for a while).
func settle() -> void: await create_timer(2.5).timeout

func find_open_ground() -> void:
	var start: Vector2 = world.player.global_position
	for i: int in 3000:
		var spot: Vector2 = world._random_walkable_position(start, 96, 3000) if i > 0 else start
		if not spot.is_finite(): continue
		world.player.global_position = spot
		var open: Callable = func(x: int, y: int) -> bool: return world._has_line_of_sight_world(spot, spot + Vector2(x, y))
		if not world._skill_zone_blocked() and open.call(600, 0) and open.call(300, 60) and open.call(-150, 0) and open.call(0, 120) and world._has_line_of_sight_world(spot + Vector2(200, 0), spot + Vector2(300, 60)): return
	check(false, "open ground")

func arrange(job_name: String, type: String, ids: Array, on: bool = false) -> void:
	who = job_name
	held = type
	prepare([])
	QA._show_class_body(world, job_name) # the job is set directly: show the body that belongs to it
	skills.event_counts.clear()
	world.hud.message_label.text = ""
	world.skill_global_cooldown = 0.0
	for id: String in ids: catalog.learned[id] = 1
	catalog.schools["요정"] = "water"
	if on: skills.toggles[ids[0]] = true
	for item: String in ["정령옥", "흑요석"]: world.inventory[item] = 1000000

func said() -> String: return world.hud.message_label.text

func option_of(key: String) -> Dictionary:
	for row: Dictionary in procs.options(): if row.key == "proc523:" + key: return row
	return {}

func spell_values(spell: int, name: String) -> Array:
	return ROWS._bonus_rows(spell).filter(func(row: Dictionary) -> bool: return row.type == name).map(func(row: Dictionary) -> int: return int(row.bonus.Value))

func buff_values(buff: int) -> Dictionary:
	var result: Dictionary = {}
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff):
		if int(link.get("MinSpellLevel", 0)) != 0: continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		var name: String = str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)
		result[name] = int(bonus.BonusApplicationTargetID) if name == "InvokeOption" else int(bonus.Value)
	return result

func group_types(group: int) -> Array:
	var types: Array = SOURCE.related("WeaponTypeForWeaponGroup", "WeaponGroupID", group).map(func(row: Dictionary) -> int: return int(row.WeaponTypeID))
	types.sort()
	return types

func option_types(id: String, index: int) -> Array:
	var types: Array = PROCS.data()[id].options[index].weapons.map(func(type: float) -> int: return int(type))
	types.sort()
	return types

## One proc with all its waves.
func strike(key: String, target: TwilightMonster) -> void:
	procs._queue.clear()
	procs._run(option_of(key), target)
	while not procs._queue.is_empty(): procs.tick(0.1)

func cost_of(spell: int) -> Array:
	var row: Dictionary = SOURCE.row("SpellClass", spell)
	return [int(row.MPCost), int(row.HPCost), int(row.SpellMaterialItemAmount), int(row.CastDelay)]

func reuse_and_range(id: String, index: int, spell: int) -> void:
	var row: Dictionary = SOURCE.row("SpellClass", spell)
	var option: Dictionary = PROCS.data()[id].options[index]
	check([int(row.CastDelay), int(row.CastRange)] == [int(roundf(float(option.get("reuse", 0)) * 1000.0)), int(option.cells)], "%s %d: reuse and range of %d" % [PROCS.data()[id].name, index, spell])

## The chain from each learned spell to the one it runs.
func linked_rows() -> void:
	for spells: Array in [[SHOOTING, 77271, 119692], [DIGNITY, 87348, 87378], [CLAW, 6183, 101841]]:
		check(int(catalog.record_for(spells[0]).get("source523", {}).get("spell_id", catalog.resolve(catalog.record_for(spells[0])).source523.spell_id)) == spells[1] and read_value(spells[1], "ToggleOnSpellClassID") == spells[2], "%d switches to %d" % [spells[1], spells[2]])
		check(cost_of(spells[1]) == [0, 0, 0, 0] and cost_of(spells[2]) == [0, 0, 0, 0], "switching %d is free" % spells[1])
		var record: Dictionary = catalog.record_for(spells[0])
		check([int(record.mp), int(record.hp), float(record.cooldown), float(record.duration)] == [0, 0, 0.0, 0.0] and record.get("items", {}).is_empty(), "%s: free, no time limit" % record.name)
		for spell: int in [spells[1], spells[2]]: check(int(SOURCE.row("SpellClass", spell).CastingWeaponType) == 0, "%d switches with any weapon" % spell)
	check(not buff_values(read_value(77271, "BuffClassID")).has("InvokeOption") and buff_values(read_value(119692, "BuffClassID")).InvokeOption == 24102, "슈팅 스타 shoots only ON")
	check(int(SOURCE.row("InvokeOption", 24102).Param1) == 119702 and read_value(119702, "NextSpellClassID") == 78021, "슈팅 스타 119702 -> 78021")
	reuse_and_range(SHOOTING, 0, 119702)
	check(option_types(SHOOTING, 0) == group_types(int(SOURCE.row("InvokeOption", 24102).WeaponGroupID)) and str(SOURCE.row("TargetKind", int(SOURCE.row("InvokeOption", 24102).TargetKind)).Name) == "ByMannerModeNEnemy", "a bow, NPC")
	var chain: Dictionary = PROCS.data()[SHOOTING].options[0].waves[0]
	check([read_value(78021, "ChainReactionCount"), read_value(78021, "ChainReactionRange")] == [int(chain.jumps), int(chain.jump_cells)], "one split within 3 cells")
	check(buff_values(read_value(87348, "BuffClassID")).InvokeOption == 15498 and buff_values(read_value(87378, "BuffClassID")).InvokeOption == 15518, "디그니티 OFF and ON")
	check([int(SOURCE.row("InvokeOption", 15498).Param1), int(SOURCE.row("InvokeOption", 15518).Param1)] == [87338, 87368] and spell_values(87368, "NextSpellClassID") == [87758], "87338, 87368 -> 87758")
	check(read_value(87338, "SpellAttackMultiple") == int(PROCS.data()[DIGNITY].options[0].waves[0].multiple), "더블 스탭: two weapon attacks")
	for index: int in 2:
		reuse_and_range(DIGNITY, index, [87338, 87368][index])
		check(option_types(DIGNITY, index) == group_types(read_value([87348, 87378][index], "WeaponGroup")) and int(SOURCE.row("InvokeOption", [15498, 15518][index]).AttackTypeID) == 1, "디그니티 weapons, melee attacks")
	check(not buff_values(read_value(6183, "BuffClassID")).has("InvokeOption") and buff_values(read_value(101841, "BuffClassID")).InvokeOption == 18591, "블러디 크로우 only ON")
	check(int(SOURCE.row("InvokeOption", 18591).Param1) == 101681 and read_value(101681, "NextSpellClassID") == 101691, "101681 -> 101691")
	reuse_and_range(CLAW, 0, 101681)
	check(option_types(CLAW, 0) == group_types(int(SOURCE.row("InvokeOption", 18591).WeaponGroupID)), "크로우, 이도류")
	var next: Dictionary = bonus_of(651011, "SpellBonus")
	check([int(next.Value), int(next.BonusApplicationTypeID)] == [104311, 5] and [read_value(104311, "SpellDrainHP"), read_value(104411, "SpellDrainHP"), read_value(104311, "FixedMagicDamage"), read_value(104311, "IgnoreDamageReductionCalculation")] == [1000000, 1000000, 1, 1], "the drain")
	var lunatic: Dictionary = bonus_of(302291)
	check([int(lunatic.Value), int(lunatic.BonusApplicationTargetID), read_value(6273, "BuffClassID")] == [104411, 104311, int(SOURCE.row("BuffBonus", 302291).BuffClassID)], "루나틱 reinforces it")
	for index: int in 2: prison_rows(PROCS.data()[PRISON].options[index], [341, 77351])

func prison_rows(option: Dictionary, spells: Array) -> void:
	for step: int in 2:
		var part: Dictionary = option if step == 0 else option["with"][SPIRIT]
		var row: Dictionary = SOURCE.row("InvokeOption", int(part.option))
		var bonus: Dictionary = bonus_of(int(part.link))
		var hold: Dictionary = part.imprison
		var spell: int = int(hold.spell)
		check(int(SOURCE.row("BuffBonus", int(part.link)).BuffClassID) == read_value(spells[step], "BuffClassID") and int(bonus.BonusApplicationTargetID) == int(part.option) and is_equal_approx(float(bonus.Value) / 1000000.0, float(part.chance)), "%s chance %s" % [part.option, part.chance])
		check(int(row.Param1) == spell and group_types(int(row.WeaponGroupID)) == option.weapons.map(func(type: float) -> int: return int(type)) and int(row.AttackTypeID) == {"melee":1, "ranged":2}[option.attack_type] and int(row.MaterialAmount) == 0 and row.Param5 == false, "%s weapons and attack" % part.option)
		check([int(SOURCE.row("SpellClass", spell).CastRange), int(SOURCE.row("SpellClass", spell).CastDelay)] == [int(option.cells), int(roundf(float(option.reuse) * 1000.0))], "%d range and reuse" % spell)
		check([read_value(spell, "SpellDebuffMinDuration"), read_value(spell, "SpellDebuffMaxDuration"), read_value(spell, "SpellHitProbabilityBase"), str(SOURCE.row("SpecialResistanceType", read_value(spell, "SpecialResistanceTypeID")).Name).to_lower()] == [int(hold.seconds[0]), int(hold.seconds[1]), int(float(hold.hit) * 1000000.0), hold.resistance], "%d time and hit" % spell)
		var cage: Dictionary = buff_values(read_value(spell, "BuffClassID"))
		check(["CannotMove", "CannotAttack", "CannotCastSpell", "CannotCastSkill", "CannotUseItem", "CannotTeleport"].all(func(name: String) -> bool: return cage.get(name, 0) == 1), "the cage forbids everything")
		check([int(cage.ChainBuffDuration), int(buff_values(int(cage.ChainBuffClassID)).MoveSpeedDecrease)] == [int(hold.slow_seconds), int(hold.slow_percent) * 10000], "아쿠아 슬로우")

func spell_range(spell: int) -> Array:
	var base: int = read_value(spell, "SpellDamageBase")
	var dice: int = read_value(spell, "SpellDamageDiceNumber")
	return [base + dice, base + dice * read_value(spell, "SpellDamageDiceSpotCount")]

## The effect sprites need the converted pack; the definition tables alone
## select a row but draw nothing.
func drawable(spell: int, stage: String) -> bool:
	var ok: bool = preload("res://scripts/resources/current523_source_effect_selection.gd").select_spell_row(SOURCE.row("SpellClass", spell), stage, "patch523", world.player.original_source_preview._reference_request_context).get("ok", false)
	evidence["%d drawn" % spell] = ok
	return ok

## [spell, stage] of the original pictures `act` starts, criticals aside.
func pictures(act: Callable) -> Array:
	var preview: Node = world.player.original_source_preview
	var live: Callable = func() -> Array: return Array(preview._overlay_nodes, TYPE_NIL, "", null).filter(func(view: Variant) -> bool: return is_instance_valid(view))
	var before: Array = live.call().map(func(view: Node) -> int: return view.get_instance_id())
	act.call()
	var result: Array = []
	for view: Node in live.call():
		if before.has(view.get_instance_id()): continue
		var reference: Dictionary = view._reference_overlay_parent.get("source_reference", {})
		if reference.has("row") and reference.has("stage"): result.append([int(reference.row.ID), str(reference.stage)])
	return result

## The rows' own part of the damage on `target`: the same rolls with and
## without them.
func adds(key: String, target: TwilightMonster, expected: Array, label: String) -> void:
	var option: Dictionary = option_of(key)
	if not check(not option.is_empty(), label + " option"): return
	var bare: Dictionary = option.duplicate(true)
	for wave: Dictionary in bare.waves: wave.merge({"base":0, "dice":0}, true)
	bare.record = option.record
	var totals: Array = [0.0, 0.0]
	procs._queue.clear()
	for index: int in 2:
		world.rng.seed = 7
		for i: int in 250:
			totals[index] += float(lost([target], func() -> void:
				procs._run([option, bare][index], target)
				procs.tick(0.1))[0])
	var mean: float = (totals[0] - totals[1]) / 250.0
	evidence[label + " mean"] = [snappedf(mean, 0.1), expected]
	var middle: float = (expected[0] + expected[1]) / 2.0
	check(absf(mean - middle) < maxf(4.0, middle * 0.06), "%s adds %.1f, rows %s" % [label, mean, expected])

func pays(key: String, item: String, amount: int, target: TwilightMonster, chance: float, count: int, kind: String) -> void:
	var stock: int = world.inventory[item]
	var before: int = fired(key)
	rate(key, target, chance, count, kind)
	check(stock - int(world.inventory[item]) == amount * (fired(key) - before), "%d %s each" % [amount, item])
	world.inventory[item] = amount - 1
	check(not until(key, target, 200, kind) and said().contains(item), "none left: nothing, and it says so: " + said())
	world.inventory[item] = 1000000

func shooting() -> void:
	arrange("요정", "활", [SHOOTING], false)
	var target: TwilightMonster = spawn(Vector2(200, 0))
	check(not until(SHOOTING + ":0", target, 200, "ranged") and target.hp == 2000000000 - 200, "OFF shoots nothing")
	skills.toggles[SHOOTING] = true
	pays(SHOOTING + ":0", "정령옥", int(SOURCE.row("InvokeOption", 24102).MaterialAmount), target, float(bonus_of(377462).Value) / 1000000.0, 3000, "ranged")
	check(not until(SHOOTING + ":0", target, 200, "ranged", false), "not on a miss")
	adds(SHOOTING + ":0", target, spell_range(78021), "슈팅 스타")
	var before: TwilightMonster = spawn(Vector2(150, 0))
	var behind: TwilightMonster = spawn(Vector2(290, 0))
	var second: TwilightMonster = spawn(Vector2(300, 40))
	var far: TwilightMonster = spawn(Vector2(420, 0))
	var losses: Array = lost([target, before, behind, second, far], strike.bind(SHOOTING + ":0", target))
	check(losses[0] > 0 and losses[1] == 0 and losses[2] > 0 and losses[3] == 0 and losses[4] == 0, "the target and the nearest one behind it: %s" % [losses])
	for actor: TwilightMonster in [behind, second]: actor.free()
	losses = lost([target, before, far], strike.bind(SHOOTING + ":0", target))
	check(losses[0] > 0 and losses[1] == 0 and losses[2] == 0, "nothing past 3 cells: %s" % [losses])
	far.global_position = target.global_position + Vector2(100, 0)
	far.set_meta("is_player_combatant", true)
	check(lost([far], strike.bind(SHOOTING + ":0", target))[0] == 0 and not until(SHOOTING + ":0", far, 200, "ranged"), "monsters only")
	target.global_position = world.player.global_position + Vector2(int(SOURCE.row("SpellClass", 119702).CastRange) * 48 + 60, 0)
	check(not until(SHOOTING + ":0", target, 200, "ranged"), "within 10 cells")
	target.global_position = world.player.global_position + Vector2(200, 0)
	check(until(SHOOTING + ":0", target, 400, "ranged"), "near again")
	check(is_equal_approx(float(world.skill_cooldowns.get("에너지 볼트", 0)), float(read_value(121941, "SpellBuffDuration"))), "the common attack spells wait 3 s: %s" % [world.skill_cooldowns])
	var count: int = fired(SHOOTING + ":0")
	for i: int in 200: attack(target, "ranged", true)
	check(fired(SHOOTING + ":0") - count == 0, "and it waits for its reuse time")
	pays_from_a_stack(SHOOTING + ":0", target, "정령옥", 1, "ranged")

func dignity_off() -> void:
	arrange("군주", "한손검", [DIGNITY], false)
	var target: TwilightMonster = spawn(Vector2(60, 0))
	var other: TwilightMonster = spawn(Vector2(80, 20))
	var hp: int = other.hp
	var mp: int = world.mp
	rate(DIGNITY + ":0", target, float(bonus_of(253688).Value) / 1000000.0, 2500)
	check(other.hp == hp and world.mp == mp and fired(DIGNITY + ":1") == 0, "OFF: one target, no MP")
	check(int(skills.event_counts.get(DIGNITY, 0)) == 2 * fired(DIGNITY + ":0"), "two strikes each: %d of %d" % [skills.event_counts.get(DIGNITY, 0), fired(DIGNITY + ":0")])
	# Each strike is a weapon attack of its own.
	var one: float = 0.0
	for i: int in 400: one += float(world._normal_hit_damage_roll(target, "melee", {}, -1).damage)
	var strikes: float = 0.0
	for i: int in 200: strikes += float(lost([target], strike.bind(DIGNITY + ":0", target))[0])
	evidence["더블 스탭 OFF"] = [snappedf(strikes / 200.0, 0.1), snappedf(one / 200.0, 0.1)]
	check(absf(strikes - one) < one * 0.05, "two weapon attacks: %.0f against %.0f" % [strikes / 200.0, one / 200.0])
	check(not until(DIGNITY + ":0", target, 200, "melee", false) and not until(DIGNITY + ":0", target, 200, "ranged"), "landed melee attacks only")
	target.set_meta("is_player_combatant", true)
	check(until(DIGNITY + ":0", target, 400), "OFF strikes any target")
	var own: Dictionary = procs._effect_row(option_of(DIGNITY + ":0").skill, 87338)
	check(int(own.get("SuccessEffectSpriteID", 0)) == int(SOURCE.row("SpellClass", 87338).SuccessEffectSpriteID) and int(own.SuccessEffectSpriteID) > 0, "its own picture")
	await settle()
	var seen: Array = pictures(strike.bind(DIGNITY + ":0", target))
	if drawable(87338, "success"): check(seen == [[87338, "success"]], "and it is drawn once: %s" % [seen])

func dignity_on() -> void:
	arrange("군주", "한손검", [DIGNITY], true)
	var reach: int = int(SOURCE.row("SpellClass", 87368).TargetAreaRadius) * 48
	var target: TwilightMonster = spawn(Vector2(60, 0))
	var near: TwilightMonster = spawn(Vector2(60 + reach - 4, 0))
	var far: TwilightMonster = spawn(Vector2(60 + reach + 8, 0))
	var player: TwilightMonster = spawn(Vector2(60, 40))
	player.set_meta("is_player_combatant", true)
	rate(DIGNITY + ":1", target, float(bonus_of(253788).Value) / 1000000.0, 2000)
	procs.tick(0.1)
	check(fired(DIGNITY + ":0") == 0 and int(skills.event_counts.get(DIGNITY, 0)) == 4 * fired(DIGNITY + ":1"), "ON: two strikes on each of two monsters: %d, %d" % [skills.event_counts.get(DIGNITY, 0), fired(DIGNITY + ":1")])
	var losses: Array = lost([target, near, far, player], strike.bind(DIGNITY + ":1", target))
	check(losses[0] > 0 and losses[1] > 0 and losses[2] == 0 and losses[3] == 0, "the target and the monsters within 2 cells: %s" % [losses])
	check(lost([player], strike.bind(DIGNITY + ":1", player))[0] > 0, "a chosen player is still the target")
	var both: Array = [0, 1].map(func(edge: int) -> int: return spell_range(87368)[edge] + spell_range(87758)[edge])
	adds(DIGNITY + ":1", target, both, "디그니티 ON")
	for i: int in 9: spawn(Vector2(50 + i * 4, 10))
	var hit: Array = procs._victims({"option":option_of(DIGNITY + ":1"), "wave":option_of(DIGNITY + ":1").waves[0], "at":target.global_position, "direction":Vector2.RIGHT}, target)
	check(hit.size() == PROCS.DEFAULT_TARGETS and hit.has(target), "eight targets at most: %d" % hit.size())
	# Switched off between the two area strikes: the second one is gone.
	procs._queue.clear()
	procs._run(option_of(DIGNITY + ":1"), target)
	skills.toggles[DIGNITY] = false
	check(lost([target], procs.tick.bind(0.1))[0] == 0 and procs._queue.is_empty(), "OFF stops the second strike")
	skills.toggles[DIGNITY] = true
	await settle()
	var seen: Array = pictures(strike.bind(DIGNITY + ":1", target))
	var row: Dictionary = procs._effect_row(option_of(DIGNITY + ":1").skill, 87368)
	check(int(row.get("EffectExplosionSpriteID", 0)) == int(SOURCE.row("SpellClass", 87368).EffectExplosionSpriteID) and int(row.EffectExplosionSpriteID) > 0, "the area's own picture")
	if drawable(87368, "impact"): check([87368, 87758].all(func(spell: int) -> bool: return seen.count([spell, "impact"]) == PROCS.DEFAULT_TARGETS) and seen.size() == 2 * PROCS.DEFAULT_TARGETS, "each of the two strikes on each target: %s" % [seen])
	var count: int = fired(DIGNITY + ":1")
	world.skill_cooldowns.clear()
	for i: int in 300: attack(target, "melee", true)
	check(fired(DIGNITY + ":1") == count + 1, "one a second")

func claw() -> void:
	arrange("다크엘프", "크로우", [CLAW], false)
	var target: TwilightMonster = spawn(Vector2(60, 0))
	check(not until(CLAW + ":0", target, 200), "OFF does nothing")
	skills.toggles[CLAW] = true
	pays(CLAW + ":0", "흑요석", int(SOURCE.row("InvokeOption", 18591).MaterialAmount), target, float(bonus_of(295321).Value) / 1000000.0, 2000, "melee")
	var beside: TwilightMonster = spawn(Vector2(100, 60))
	var edge: TwilightMonster = spawn(Vector2(60, 90))
	var back: TwilightMonster = spawn(Vector2(-60, 0))
	var far: TwilightMonster = spawn(Vector2(int(SOURCE.row("SpellClass", 101691).TargetAreaRadius) * 48 + 8, 0))
	world.hp = 100
	var losses: Array = lost([target, beside, edge, back, far], strike.bind(CLAW + ":0", target))
	check(losses[0] > 0 and losses[1] > 0 and losses[2] == 0 and losses[3] == 0 and losses[4] == 0, "the 90 degrees in front, 3 cells: %s" % [losses])
	check(world.hp == 100 + read_value(104311, "SpellDamageBase"), "and 100 HP from the target: %d" % world.hp)
	for actor: TwilightMonster in [beside, edge, back, far]: actor.free()
	adds(CLAW + ":0", target, spell_range(101691).map(func(value: int) -> int: return value + read_value(104311, "SpellDamageBase")), "블러디 크로우")
	for lunatic: bool in [false, true]:
		if lunatic: catalog.learned[LUNATIC] = 1
		catalog.stat("hp")
		var wave: Dictionary = option_of(CLAW + ":0").waves[1]
		var amount: int = read_value(104411 if lunatic else 104311, "SpellDamageBase")
		skills.status.set_modifiers(target, "검증", 10.0, {"reduction":50})
		world.hp = 100
		check(lost([target], procs._drain.bind(wave, target))[0] == amount and world.hp == 100 + amount, "%d HP past every reduction, 루나틱 %s" % [amount, lunatic])
		skills.status.remove_modifiers(target, "검증")
		world.hp = world._effective_max_hp()
		procs._drain(wave, target)
		check(world.hp == world._effective_max_hp(), "not over the maximum")
	target.hp = 30
	world.hp = 100
	procs._drain(option_of(CLAW + ":0").waves[1], target)
	check(world.hp == 130, "only what it lost: %d" % world.hp)
	target = spawn(Vector2(60, 0))
	target.set_meta("is_player_combatant", true)
	check(not until(CLAW + ":0", target, 200), "NPC only")
	arrange("다크엘프", "이도류", [CLAW], true)
	check(until(CLAW + ":0", spawn(Vector2(60, 0)), 300), "이도류 too")
	pays_from_a_stack(CLAW + ":0", spawn(Vector2(60, 0)), "흑요석", 1)

## One cage: held, then slowed when it ends.
func cage(target: TwilightMonster, option: Dictionary) -> Array:
	target.stun_remaining = 0.0
	target.slow_remaining = 0.0
	target.slow_multiplier = 1.0
	procs._queue.clear()
	procs._imprison(option, target)
	var held_for: float = target.stun_remaining
	var early: float = target.slow_remaining
	procs.tick(held_for - 0.05)
	early = maxf(early, target.slow_remaining)
	procs.tick(0.1)
	return [held_for, early, target.slow_remaining, target.slow_multiplier]

func prison() -> void:
	var cage_time: int = read_value(77361, "SpellDebuffMinDuration")
	for row: Array in [["활", "ranged", 0, 228851], ["한손검", "melee", 1, 385232]]:
		arrange("요정", row[0], [PRISON])
		var target: TwilightMonster = spawn(Vector2(60, 0))
		var mp: int = world.mp
		var key: String = "%s:%d" % [PRISON, row[2]]
		rate(key, target, float(bonus_of(row[3]).Value) / 1000000.0, 6000, row[1])
		check(world.mp == mp and fired(key + ":held") == fired(key), "every one holds, no MP")
		check(fired("%s:%d" % [PRISON, 1 - int(row[2])]) == 0 and target.is_stunned(), "%s: held" % row[0])
		check(target.hp == 2000000000 - 6000 and skills.status.modifier(target, "dg") == 0.0, "no damage and no made-up evasion loss")
		var seen: Array = cage(target, option_of(key))
		check(is_equal_approx(seen[0], cage_time) and seen[1] == 0.0 and is_equal_approx(seen[2], 2.0) and is_equal_approx(seen[3], 0.7), "%s: 2 s, then 30%% slower for 2 s: %s" % [row[0], seen])
		target.ice_resistance = 100
		target.stun_remaining = 0.0
		procs._imprison(option_of(key), target)
		check(not target.is_stunned(), "its own resistance type counts")
		target.ice_resistance = 0
		for kind: String in ["stun", "hold"]:
			target.status_immunities = [kind]
			target.stun_remaining = 0.0
			procs._queue.clear()
			procs._imprison(option_of(key), target)
			check(not target.is_stunned() and procs._queue.is_empty(), "immune to %s: no cage, no slow" % kind)
		target.status_immunities = []
		catalog.schools["요정"] = "fire"
		check(not until(key, target, 600, row[1]), "water school only")
		catalog.schools["요정"] = "water"
	check(str(catalog.record_for(PRISON).activation) == "passive", "a passive")
	arrange("요정", "활", [PRISON])
	catalog.stat("hp")
	var option: Dictionary = option_of(PRISON + ":0")
	var user: TwilightMonster = spawn(Vector2(60, 0))
	user.set_meta("is_player_combatant", true)
	check(is_equal_approx(cage(user, option)[0], cage_time), "any target, a player too")
	var boss: TwilightMonster = spawn(Vector2(60, 0))
	boss.is_boss = true
	var part: float = float(skills.status.rules.boss_duration_factor)
	var held_bosses: int = 0
	for i: int in 400:
		var seen: Array = cage(boss, option)
		if seen[0] == 0.0: continue
		held_bosses += 1
		if not is_equal_approx(seen[0], cage_time * part) or not is_equal_approx(seen[2], 2.0 * part):
			check(false, "a boss: the game's shorter time: %s" % [seen])
			break
	check(absf(held_bosses - 400.0 * float(skills.status.rules.boss_chance_factor)) < 48.0, "a boss resists more often: %d" % held_bosses)
	# The slow waits for the same life of the same target, learned or not.
	for left: String in ["unlearned", "next life", "dead"]:
		var target: TwilightMonster = spawn(Vector2(60, 0))
		procs._queue.clear()
		procs._imprison(option, target)
		match left:
			"unlearned": catalog.learned.erase(PRISON)
			"next life": target.life_id += 1
			"dead": target.dead = true
		procs.tick(cage_time + 0.1)
		check((target.slow_remaining > 0.0) == (left == "unlearned") and procs._queue.is_empty(), "%s while caged" % left)
		target.dead = false

func spirit() -> void:
	for row: Array in [["활", "ranged", 0, 385242], ["한손검", "melee", 1, 385252]]:
		arrange("요정", row[0], [PRISON, SPIRIT])
		world.max_hp = maxi(world.max_hp, 2000)
		var target: TwilightMonster = spawn(Vector2(60, 0))
		var key: String = "%s:%d" % [PRISON, row[2]]
		rate(key, target, float(bonus_of(row[3]).Value) / 1000000.0, 6000, row[1])
		var times: Array = []
		for i: int in 200:
			var seen: Array = cage(target, option_of(key))
			times.append(seen[0])
			if seen[1] != 0.0 or not is_equal_approx(seen[3], 0.4):
				check(false, "60%% slower afterwards: %s" % [seen])
				break
		check(times.min() >= 2.0 and times.max() <= 3.0 and times.max() - times.min() > 0.7, "2 to 3 s: %s" % [[times.min(), times.max()]])
		world.hp = 100
		var losses: Array = lost([target], procs._imprison.bind(option_of(key), target))
		check(losses == [30] and world.hp == 108 and skills.status.modifier(target, "dg") == -12.0, "its shark keeps the earlier numbers: %s, %d" % [losses, world.hp])
		check(not catalog.resolve(catalog.record_for(PRISON)).has("cooldown") or float(catalog.resolve(catalog.record_for(PRISON)).cooldown) == 0.0, "no reuse of its own")

## The older skill window's text: small chances and no empty weapon list.
func window_text() -> void:
	arrange("요정", "활", [PRISON])
	var text: String = preload("res://scripts/skills/current_official_skills.gd").runtime_text(catalog.resolve(catalog.record_for(PRISON)))
	check(text.contains("발동 확률: 1.25%") and not text.contains("무기: []"), "its text: " + text)

## Switching: free, by the player only, and kept by time, death and weapons.
func switch_stays() -> void:
	for row: Array in SWITCHES:
		arrange(row[0], row[2], [row[1]])
		var record: Dictionary = catalog.record_for(row[1])
		world.mp = 7
		world.inventory.erase("정령옥")
		world.inventory.erase("흑요석")
		check(skills.cast(record) and bool(skills.toggles.get(row[1], false)) and said().begins_with(str(record.name) + " ON"), "%s ON: %s" % [record.name, said()])
		check(world.mp == 7 and world.hp == 1000 and not world.active_skill_buffs.has(str(record.name)), "free, and no timed buff")
		for i: int in 60: skills.tick(120.0)
		check(bool(skills.toggles.get(row[1], false)) and procs.is_on(row[1]), "%s stays ON for two hours" % record.name)
		world.hp = 0
		skills.tick(1.0)
		skills.clear()
		world.hp = 1000
		held = row[4]
		world.equipped_items = {"weapon":weapon()}
		skills.tick(1.0)
		check(procs.is_on(row[1]), "%s stays ON through death and another weapon" % record.name)
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
		check(skills.cast(record) and not procs.is_on(row[1]) and world.mp == 7 and said() == str(record.name) + " OFF", "OFF, free: %s" % said())
		for i: int in 5: skills.tick(120.0)
		check(not procs.is_on(row[1]), "and stays OFF")

func wrong_weapon() -> void:
	for row: Array in SWITCHES:
		arrange(row[0], row[4], [row[1]])
		var record: Dictionary = catalog.record_for(row[1])
		var need: String = {SHOOTING:"활 착용 필요", DIGNITY:"근거리 무기 착용 필요", CLAW:"크로우, 이도류 착용 필요"}[row[1]]
		check(skills.cast(record) and procs.is_on(row[1]) and said() == "%s ON · %s" % [record.name, need], "%s with %s: %s" % [record.name, row[4], said()])
		var target: TwilightMonster = spawn(Vector2(60, 0))
		var hp: int = target.hp
		for i: int in 300: attack(target, "ranged" if row[4] == "활" else "melee")
		check(hp - target.hp == 300 and int(skills.event_counts.get(row[1], 0)) == 0, "and nothing fires")

func never_automatic() -> void:
	for row: Array in SWITCHES:
		arrange(row[0], row[2], [row[1]])
		var record: Dictionary = catalog.record_for(row[1])
		for on: bool in [false, true]:
			skills.toggles[row[1]] = on
			check(not skills.auto_wants(record) and not RULES.can_auto_cast(catalog.resolve(record)), "AUTO leaves %s as it is, %s" % [record.name, on])
		# The AUTO pull of its slot is the player's switch, as before.
		check(world._quickslot_auto_allowed({"kind":"skill", "id":record.name, "skill_id":row[1]}) and world._quickslot_toggle_state(record) == 1, "%s: its slot shows and switches it" % record.name)

## A save of the earlier version: the ON time beside the switch, and a buff.
func old_save() -> void:
	for on: bool in [true, false]:
		arrange("요정", "활", [SHOOTING, PRISON])
		var name: String = str(catalog.record_for(SHOOTING).name)
		var state: Dictionary = {"toggles":{SHOOTING:on}, "shields":{}, "local_design":{"windows":{SHOOTING:911.5} if on else {}, "cooldowns":{SHOOTING:1.5, PRISON:2.0}}}
		if on: world.active_skill_buffs[name] = {"remaining":911.5, "skill_id":SHOOTING, "skill_stats":{}}
		skills.import_state(JSON.parse_string(JSON.stringify(state)))
		check(procs.is_on(SHOOTING) == on and not world.active_skill_buffs.has(name), "loads %s, no buff left: %s" % ["ON" if on else "OFF", world.active_skill_buffs.keys()])
		skills.tick(1000.0)
		check(procs.is_on(SHOOTING) == on, "and stays")
		check(until(SHOOTING + ":0", spawn(Vector2(200, 0)), 400, "ranged") == on, "and shoots: %s" % on)
		check(skills.export_state().toggles == {SHOOTING:on}, "the same key is saved")
	# A real file, with the parts only the earlier version wrote put back in.
	arrange("요정", "활", [SHOOTING], true)
	world.save_timer = -100000
	world.quickslots[3] = {"kind":"skill", "id":"슈팅 스타", "skill_id":SHOOTING, "auto":true}
	if not check(world._save_game(true) == OK, "saved: " + said()): return
	var path: String = world.save_path()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	data.original_combat_state["local_design"] = {"windows":{SHOOTING:100.0}, "cooldowns":{SHOOTING:1.0}}
	data["active_skill_buffs"] = {"슈팅 스타":{"remaining":100.0, "skill_id":SHOOTING, "skill_stats":{}, "stealth":false}}
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	skills.toggles.clear()
	catalog.learned = {}
	await world._load_game(true)
	world.save_timer = -100000
	check(world.job_class == "요정" and int(catalog.learned.get(SHOOTING, 0)) == 1 and procs.is_on(SHOOTING), "the file loads ON")
	check(str(world.quickslots[3].get("skill_id", "")) == SHOOTING and bool(world.quickslots[3].get("auto", false)), "its slot and AUTO are kept: %s" % [world.quickslots[3]])
	check(not world.active_skill_buffs.has("슈팅 스타"), "no icon left behind")

func other_classes() -> void:
	arrange("기사", "한손검", [SHOOTING, DIGNITY, CLAW, PRISON, SPIRIT])
	for id: String in [SHOOTING, DIGNITY, CLAW]: skills.toggles[id] = true
	var target: TwilightMonster = spawn(Vector2(60, 0))
	for i: int in 400: attack(target)
	check(2000000000 - target.hp == 400 and not target.is_stunned(), "another class: no strike, no cage")

## Damage of the same 300 normal attacks without and with each skill, and the
## time of one proc.
func damage_and_cost() -> void:
	for row: Array in [[SWITCHES[0], true], [SWITCHES[1], false], [SWITCHES[1], true], [SWITCHES[2], true]]:
		for crowd: int in [3, 20]:
			var totals: Array = []
			var cost: int = 0
			for learned: bool in [false, true]:
				arrange(row[0][0], row[0][2], [row[0][1]] if learned else [], learned and row[1])
				await settle()
				var all: Array = range(crowd).map(func(i: int) -> TwilightMonster: return spawn(Vector2(60 + (i % 5) * 30, [0, 40, -40, 80][i / 5])))
				world.rng.seed = 11
				var act := func() -> void:
					for i: int in 300:
						for key: String in world.skill_cooldowns.keys(): world.skill_cooldowns[key] = float(world.skill_cooldowns[key]) - 0.8
						var roll: Dictionary = world._normal_hit_damage_roll(all[0], row[0][3], {}, -1)
						world._deal_successful_player_hit(all[0], int(roll.damage), bool(roll.critical), row[0][3], true, false, {}, true)
						world._try_trigger_passives("on_hit", all[0], row[0][3], true, false)
						procs.tick(0.8)
				totals.append(lost(all, act).reduce(func(sum: int, part: int) -> int: return sum + part, 0))
				if not learned: continue
				await settle()
				cost = 1 << 60
				for i: int in 12:
					var started: int = Time.get_ticks_usec()
					strike("%s:%d" % [row[0][1], 1 if row[0][1] == DIGNITY and row[1] else 0], all[0])
					cost = mini(cost, Time.get_ticks_usec() - started)
			var label: String = "%s %s, %d monsters" % [catalog.record_for(row[0][1]).name, "ON" if row[1] else "OFF", crowd]
			evidence[label] = {"300 attacks":totals, "proc us":cost}
			check(totals[1] > totals[0], "%s: %s" % [label, totals])
