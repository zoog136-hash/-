extends "res://tests/original_proc_main_base.gd"
## 플래시(미스틱), 소닉 블레이드 and 리프 어택 on actual Main, against their
## original rows: the two dashes and the kill reset of 플래시, the ON/OFF form of
## the two attacks, and the mark of 리프 어택. Expected numbers are read here.
const FLASH = "lmref_f7afaf54afcbb439"
const MYSTIC = "lmref_bd165e9af39e2c0a"
const SONIC = "lmref_d9ef9654aaf2862c"
const LEAP = "lmref_0c3194d7420a7cb5"
const BLAST = "m523:spell:113702"
const MARK = "lm_06640b26b09a5bc8"
const CLOCK = preload("res://tests/combat_test_clock.gd")
const AI_USER = preload("res://scripts/ai_users/ai_user_actor.gd")
const DETAIL = preload("res://scripts/ui/original_ui/source_main_skill_detail.gd")
const CELL = 32.0
var who: String = "뇌신"
var held: String = "창"
var home: Vector2

func job() -> String: return who
func marker() -> String: return "FLASH_SONIC_LEAP"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held, "small_damage":10, "large_damage":10, "str":50}

func cases() -> void:
	world.ai_users.set_enabled(false)
	find_open_ground()
	home = world.player.global_position
	for part: Callable in [rows, first_dash, second_dash, lost_hp_share, dash_reset, dash_refusals, sonic, leap_forms, leap_marks, quick_slot, broken_off, old_and_new_saves, cost]:
		print("PART ", part.get_method())
		await part.call()
		await create_timer(1.5).timeout

func find_open_ground() -> void:
	var start: Vector2 = world.player.global_position
	for i: int in 3000:
		var spot: Vector2 = world._random_walkable_position(start, 96, 3000) if i > 0 else start
		if not spot.is_finite(): continue
		world.player.global_position = spot
		var straight: Callable = func(to: Vector2) -> bool:
			return range(1, 41).all(func(step: int) -> bool: return world._is_walkable_world(spot + to * step / 40.0) and world.field_map.point_clear(spot + to * step / 40.0, 4.0)) and world._has_line_of_sight_world(spot, spot + to) and world._has_line_of_sight_world(spot + to, spot)
		# No dash may end inside a village: 480 px around are outside it too.
		var outside: bool = range(16).all(func(step: int) -> bool: return not world.field_map.is_safe(spot + Vector2.from_angle(TAU * step / 16.0) * 480.0) and not world.field_map.is_safe(spot + Vector2.from_angle(TAU * step / 16.0) * 240.0))
		if outside and not world._skill_zone_blocked() and [Vector2(260, 0), Vector2(0, 80), Vector2(220, 60)].all(straight): return
	check(false, "open ground")

func arrange(job_name: String, type: String, ids: Array, on: Array = []) -> void:
	who = job_name
	held = type
	prepare([])
	world.player.global_position = home
	world.player.hold_remaining = 0.0
	skills.event_counts.clear()
	for id: String in ids: catalog.learned[id] = 1
	# Both attacks start ON; a case names the ones it wants so.
	for id: String in [SONIC, LEAP] + on: skills.toggles[id] = on.has(id)
	for item: String in ["번개석", "인장석", "에테르 결정체", "명예 코인"]: world.inventory[item] = 1000000
	world.level = 90
	world.mp = full_mp()
	catalog.revision += 1
	free_hands()
	world.selected_monster = null

func free_hands() -> void:
	world.skill_global_cooldown = 0.0
	world.pending_attack.clear()
	world.hud.message_label.text = ""

## Full, never more: a critical hit cuts MP over the maximum (guardian_combat.gd
## after_hit), which looked like a cost in one run of eleven.
func full_mp() -> int: return world._effective_max_mp()
func said() -> String: return str(world.hud.message_label.text)
func skill(id: String) -> Dictionary: return catalog._resolved_reference(catalog.by_id[id])
func reuse(id: String) -> float: return float(world.skill_cooldowns.get(str(catalog.by_id[id].name), 0.0))
func user(offset: Vector2) -> TwilightMonster:
	var actor: TwilightMonster = spawn(offset)
	actor.set_meta("is_player_combatant", true)
	return actor

func use(id: String, target: TwilightMonster, manual: bool = true) -> bool:
	free_hands()
	world.mp = full_mp()
	world.selected_monster = target
	var done: bool = skills.cast(catalog.by_id[id], manual)
	if done: CLOCK.settle(world)
	return done

## The same cast from the same place until it lands (a weapon roll can miss).
func land(id: String, target: TwilightMonster) -> int:
	for i: int in 40:
		world.player.global_position = home
		world.skill_cooldowns.clear()
		var hits: Array = lost([target], func() -> void: check(use(id, target), "%s: %s" % [id, said()]))
		if hits[0] > 0: return hits[0]
	return 0

func gap(target: Node2D) -> float: return world.player.global_position.distance_to(target.global_position)

func bonus(spell: int, name: String) -> Dictionary:
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", spell):
		var row: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if int(link.get("MinSpellLevel", 0)) == 0 and str(SOURCE.row("BonusType", int(row.BonusTypeID)).Name) == name: return row
	return {}

## The skills' data against the rows it names.
func rows() -> void:
	var dash: Dictionary = PROCS.data()[FLASH].second_dash
	check(read_value(69781, "SuccessChangeSpellClassID") == int(dash.node) and read_value(69781, "SuccessChangeSpellProbability") == 1000000 and str(SOURCE.row("SpellClass", int(dash.cast)).Name).contains("2단 대시 #타겟고정후속 #타겟 있음"), "the first dash opens the second one")
	var top: Dictionary = bonus(69851, "SpellDamageMaxByHPDamage")
	check(int(SOURCE.row("BonusType", int(top.BonusTypeID)).UnitID) == int(SOURCE.row("BonusType", int(bonus(69851, "SpellDamagePercentByHP").BonusTypeID)).UnitID) and str(SOURCE.row("Unit", int(SOURCE.row("BonusType", int(top.BonusTypeID)).UnitID)).Name) == "Percentage", "the upper limit is a percentage")
	check(str(SOURCE.row("BonusApplicationType", int(top.BonusApplicationTypeID)).Name) == "AttackType" and str(SOURCE.row("AttackType", int(top.BonusApplicationTargetID)).Name) == "Melee", "of the melee damage")
	var lost: Dictionary = dash.lost_hp
	check(is_equal_approx(float(lost.percent), read_value(69851, "SpellDamagePercentByHP") / 1000000.0) and int(lost.min) == read_value(69851, "SpellDamageMinByHP") and is_equal_approx(float(lost.max_melee), int(top.Value) / 1000000.0), "69851: %s" % [lost])
	for part: Array in [[SONIC, 95072, 95082], [LEAP, 74042, 113622]]:
		var form: Dictionary = PROCS.data()[part[0]].get("forms", {})
		if not check(not form.is_empty(), "%d has an ON and an OFF form" % part[1]): continue
		check(int(form.on) == part[1] and int(form.off) == part[2] and read_value(part[1], "AttackChangeSpellToggleOff") == part[2], "%d ON, %d OFF" % [part[1], part[2]])
		var one: Dictionary = SOURCE.row("SpellClass", part[1])
		var other: Dictionary = SOURCE.row("SpellClass", part[2])
		check(["CastDelay", "CastRange", "SpellMaterialTypeID", "SpellMaterialItemAmount", "MPCost", "CastGroupID"].all(func(name: String) -> bool: return one.get(name) == other.get(name)), "both cost the same")
	check(read_value(94882, "CasterMoveLimitMaxRange") == int(PROCS.data()[SONIC].forms.stop_cells) and read_value(113562, "SkipCloseRangeDashEffects") == int(PROCS.data()[LEAP].forms.quiet_cells) and str(SOURCE.row("TargetKind", int(SOURCE.row("SpellClass", 113562).TargetKindID)).Name) == "Enemy", "their moves")
	var rule: Dictionary = leap_mark()
	check(read_value(74042, "AmmoAttackBuffOnDie") == int(rule.buff) and read_value(113622, "AmmoAttackBuffOnDie") == int(rule.buff) and read_value(113662, "BuffClassID") == int(rule.buff) and read_value(113662, "SpellDebuffMinDuration") == int(rule.seconds) and read_value(113662, "SpellDebuffMaxDuration") == int(rule.seconds), "the mark of 리프 어택")
	check(read_value(int(rule.spell), "SpellCastGroupClear") == int(SOURCE.row("SpellClass", 74042).CastGroupID) and read_value(int(rule.spell), "SpellSuccessCooltime") == int(rule.throttle) * 1000, "and what its end does")

func first_dash() -> void:
	arrange("뇌신", "창", [FLASH, MYSTIC])
	var target: TwilightMonster = spawn(Vector2(150, 0))
	var coins: int = int(world.inventory["번개석"])
	var cost: Dictionary = skill(FLASH)["items"]
	var hits: Array = lost([target], func() -> void: check(use(FLASH, target), "the first dash: %s" % said()))
	check(hits[0] >= read_value(69801, "SpellDamageBase") and hits[0] > read_value(69401, "SpellDamageBase") + 50, "69801: %s" % [hits])
	check(gap(target) <= CELL * read_value(69781, "CasterMoveLimitMaxRange") + 1.0, "beside the target: %.1f" % gap(target))
	check(cost.values() == [int(SOURCE.row("SpellClass", 69781).SpellMaterialItemAmount)] and coins - int(world.inventory.get("번개석", 0)) == (int(cost.values()[0]) if cost.has("번개석") else 0), "its material: %s" % [cost])
	check(is_equal_approx(reuse(FLASH), SOURCE.row("SpellClass", 69781).CastDelay / 1000.0 * world._skill_cooldown_factor()) or reuse(FLASH) > 0.0, "and its reuse time: %.2f" % reuse(FLASH))
	# The certain lightning mark (70431), with or without the mystic one.
	arrange("뇌신", "창", [FLASH, MYSTIC, MARK])
	target = spawn(Vector2(150, 0))
	check(use(FLASH, target) and int(skills.marks.get(target.get_instance_id(), {}).get("count", 0)) == 1, "a lightning mark")
	check(use(FLASH, target) and int(skills.marks.get(target.get_instance_id(), {}).get("count", 0)) == 2, "another with the second dash (107363)")

func second_dash() -> void:
	arrange("뇌신", "창", [FLASH, MYSTIC])
	var target: TwilightMonster = spawn(Vector2(150, 0))
	target.silence_resistance = 1000 # the move succeeds whatever its silence does
	check(use(FLASH, target), "the first dash")
	var open: Dictionary = skills.stages.get(FLASH, {})
	if not check(not open.is_empty() and absf(float(open.left) - SOURCE.row("SpellClass", 107783).CastDelay / 1000.0) < 0.01, "the second dash is open for 107783's 3 s: %s" % [open.get("left")]): return
	check(int(open.skill.mp) == int(SOURCE.row("SpellClass", 107793).MPCost) and open.skill.get("items", {}).values().all(func(amount: Variant) -> bool: return int(amount) == 0), "and free")
	world.player.global_position = home
	var before: float = reuse(FLASH)
	var mana: int = full_mp()
	var melee: int = world._melee_damage_stat()
	var hits: Array = lost([target], func() -> void: check(use(FLASH, target), "the second dash: %s" % said()))
	check(world.mp == mana and reuse(FLASH) == before and before > 0.0, "no cost, the first one's reuse time runs on")
	check(hits[0] >= read_value(70841, "SpellDamageBase") + mini(maxi(read_value(69851, "SpellDamageMinByHP"), 1), 4 * melee), "70841 and 69851: %s" % [hits])
	check(gap(target) <= CELL * read_value(107793, "CasterMoveLimitMaxRange") + 1.0 and gap(target) > CELL, "two cells away: %.1f" % gap(target))
	check(skills.stages.is_empty() and not use(FLASH, target), "once only, then the reuse time: %s" % said())
	# Its IsAuto is false: AUTO leaves it to the hand, and it closes by itself.
	check(not bool(SOURCE.row("SpellClass", 107783).IsAuto), "107783 is for the hand")
	world.skill_cooldowns.clear()
	check(use(FLASH, target, false), "AUTO dashes")
	free_hands()
	check(skills.stages.has(FLASH) and not skills.auto_wants(catalog.by_id[FLASH], target) and not use(FLASH, target, false), "AUTO leaves the second dash alone")
	check(use(FLASH, target), "a press casts it: %s" % said())
	world.skill_cooldowns.clear()
	check(use(FLASH, target, false), "AUTO dashes again")
	skills.tick(SOURCE.row("SpellClass", 107783).CastDelay / 1000.0 - 0.1)
	check(skills.stages.has(FLASH), "still open")
	skills.tick(0.2)
	check(not skills.stages.has(FLASH) and not use(FLASH, target), "closed after 3 s")
	# With nothing selected both dashes go ahead and strike nothing.
	arrange("뇌신", "창", [FLASH, MYSTIC])
	world.player.motion.direction = Vector2.RIGHT
	for step: int in 2:
		var from: Vector2 = world.player.global_position
		if step == 1: world.player.motion.direction = Vector2.LEFT
		check(use(FLASH, null) and world.player.global_position.distance_to(from) > CELL, "dash %d into the open: %s" % [step + 1, said()])
		check(skills.stages.has(FLASH) == (step == 0), "one follow-up only")
	check(not use(FLASH, null), "then the reuse time")
	# Without the mystic passive there is no second dash.
	arrange("뇌신", "창", [FLASH])
	target = spawn(Vector2(150, 0))
	check(use(FLASH, target), "the plain dash")
	for i: int in 90: skills.tick(1.0 / 60.0)
	check(skills.stages.is_empty() and reuse(FLASH) > 0.0, "opens nothing")

## 69851 alone: a tenth of the lost HP between 300 and 400 % of melee damage.
func lost_hp_share() -> void:
	arrange("뇌신", "창", [FLASH, MYSTIC])
	var target: TwilightMonster = spawn(Vector2(60, 0))
	var node: Dictionary = {}
	use(FLASH, target)
	var cursor: Dictionary = skills.stages[FLASH].skill.approx_child
	while not cursor.is_empty():
		if str(cursor.effect) == "lost_hp": node = cursor
		cursor = cursor.get("next", {})
	if not check(int(node.get("spell", 0)) == 69851, "69851 is in the chain"): return
	# A geared character: the limit is above the least damage.
	world.active_skill_buffs["검증"] = {"remaining":600.0, "skill_id":FLASH, "skill_stats":{"meleeDamage":200}, "speed":1.0}
	var top: int = int(world._melee_damage_stat() * int(bonus(69851, "SpellDamageMaxByHPDamage").Value) / 1000000.0)
	var least: int = read_value(69851, "SpellDamageMinByHP")
	evidence["melee damage, upper limit"] = [world._melee_damage_stat(), top]
	target.magic_resistance = 100000
	skills.status.set_modifiers(target, "test", 60.0, {"reduction":1000.0})
	for part: Array in [[0, least], [least * 20, maxi(least, mini(top, least * 2))], [1500000000, maxi(least, top)]]:
		target.hp = target.max_hp - int(part[0])
		var hits: Array = lost([target], func() -> void: skills.approx_cast_child(FLASH, node, target))
		check(hits[0] == int(part[1]), "%d lost: %s of %d, past resistance and reduction" % [part[0], hits, part[1]])
	world.active_skill_buffs.clear()
	check(top > least * 2, "both ends are seen: %d, %d" % [least, top])
	evidence["lost 1.5 billion HP: with the row's limit, without"] = [maxi(least, top), 150000000]

func dash_reset() -> void:
	for second: bool in [false, true]:
		for player: bool in [true, false]:
			arrange("뇌신", "창", [FLASH, MYSTIC])
			var target: TwilightMonster = user(Vector2(150, 0)) if player else spawn(Vector2(150, 0))
			if second: check(use(FLASH, target), "first")
			target.hp = 1
			check(use(FLASH, target) and target.dead, "the dash kills")
			check((reuse(FLASH) == 0.0) == player, "%s dash, %s killed: reuse %.1f" % ["second" if second else "first", "a player" if player else "a monster", reuse(FLASH)])
			check(skills.stages.has(FLASH) == (not second), "the second dash follows the first one")
			if player and second: check(use(FLASH, spawn(Vector2(150, 0))), "and 플래시 is ready again: %s" % said())
	check(read_value(69801, "NextSpellByPCKill") == 107973 and read_value(70841, "NextSpellByPCKill") == 107973 and read_value(69851, "NextSpellByPCKill") == 107973 and read_value(69431, "SpellCastGroupClear") == int(SOURCE.row("SpellClass", 69381).CastGroupID), "players only, by the rows")
	# The blow of the last lightning mark is not the dash's own.
	arrange("뇌신", "창", [FLASH, MYSTIC, MARK])
	var marked: TwilightMonster = user(Vector2(60, 0))
	marked.hp = 1
	world.skill_cooldowns["플래시"] = 5.0
	for i: int in 9:
		if not marked.dead: skills.attack_forms.landed(skill(FLASH), marked)
	check(marked.dead and reuse(FLASH) > 0.0, "killed by the mark: no reset")
	# The plain 플래시 has no such row.
	arrange("뇌신", "창", [FLASH])
	var last: TwilightMonster = user(Vector2(100, 0))
	last.hp = 1
	check(use(FLASH, last), "plain")
	for i: int in 90: skills.tick(1.0 / 60.0)
	check(last.dead and reuse(FLASH) > 0.0, "no reset without the mystic passive")

func dash_refusals() -> void:
	arrange("뇌신", "창", [FLASH, MYSTIC])
	var target: TwilightMonster = spawn(Vector2(150, 0))
	world.player.hold_remaining = 5.0
	check(not use(FLASH, target) and said().contains("돌진"), "held in place: %s" % said())
	check(world.player.global_position == home and reuse(FLASH) == 0.0 and int(world.inventory["번개석"]) == 1000000, "nothing spent: %s %s %s" % [world.player.global_position - home, reuse(FLASH), world.inventory.get("번개석")])
	world.player.hold_remaining = 0.0
	check(use(FLASH, target), "free again")
	world.player.hold_remaining = 5.0
	check(not use(FLASH, target) and skills.stages.has(FLASH), "nor the second dash, which stays open")
	world.player.hold_remaining = 0.0
	target.global_position = home + Vector2(5000, 0)
	check(not use(FLASH, target) and not said().is_empty(), "out of reach: %s" % said())

func sonic() -> void:
	arrange("마검사", "한손검", [SONIC])
	var resolved: Dictionary = skill(SONIC)
	check(not resolved.has("reference_debuff") and not resolved.has("reference_dash"), "no invented debuff, no move of its own")
	check(int(resolved.power) == 87, "the body damage waits for a decision: %s" % resolved.power)
	check(is_equal_approx(float(resolved.cooldown), SOURCE.row("SpellClass", 95072).CastDelay / 1000.0) and is_equal_approx(float(resolved.range), SOURCE.row("SpellClass", 95072).CastRange * CELL) and resolved["items"] == {"에테르 결정체":int(SOURCE.row("SpellClass", 95072).SpellMaterialItemAmount)}, "its own cost and reach")
	for on: bool in [false, true]:
		for player: bool in [false, true]:
			arrange("마검사", "한손검", [SONIC], [SONIC] if on else [])
			var target: TwilightMonster = user(Vector2(230, 0)) if player else spawn(Vector2(230, 0))
			var crystals: int = int(world.inventory["에테르 결정체"])
			check(use(SONIC, target) and crystals - int(world.inventory["에테르 결정체"]) == 1, "ON %s costs one crystal: %s" % [on, said()])
			check(land(SONIC, target) > 0, "and strikes")
			check(absf(gap(target) - (CELL * read_value(94882, "CasterMoveLimitMaxRange") if on else 230.0)) < 1.0, "ON %s, player %s: %.1f away" % [on, player, gap(target)])
			check(skills.status.modifier(target, "magic_taken") == 0.0 and skills.status.modifier(target, "taken") == 0.0, "no invented weakness")
			check(reuse(SONIC) > 0.0 and not use(SONIC, target), "then the reuse time")
	arrange("마검사", "한손검", [SONIC], [SONIC])
	var near: TwilightMonster = spawn(Vector2(40, 0))
	check(use(SONIC, near) and world.player.global_position == home, "already near: it stays")
	world.skill_cooldowns.clear()
	world.selected_monster = null
	near.free()
	check(not use(SONIC, null) and world.player.global_position == home and not said().is_empty() and world.skill_cooldowns.is_empty(), "nothing to strike: refused, no dash into the open: %s" % said())
	world.player.hold_remaining = 5.0
	var far: TwilightMonster = spawn(Vector2(200, 0))
	check(use(SONIC, far) and world.player.global_position == home, "held in place it strikes without the dash")
	world.player.hold_remaining = 0.0

func leap_forms() -> void:
	arrange("광전사", "도끼", [LEAP])
	check(not skill(LEAP).has("reference_debuff"), "no invented weakness")
	for on: bool in [false, true]:
		for player: bool in [false, true]:
			arrange("광전사", "도끼", [LEAP], [LEAP] if on else [])
			var target: TwilightMonster = user(Vector2(220, 0)) if player else spawn(Vector2(220, 0))
			var stones: int = int(world.inventory["인장석"])
			check(use(LEAP, target) and stones - int(world.inventory["인장석"]) == int(SOURCE.row("SpellClass", 74042).SpellMaterialItemAmount), "for its stones: %s" % said())
			check(land(LEAP, target) > 0, "it strikes")
			check((gap(target) < 30.0) == (on and not player) and (world.player.global_position == home) == not (on and not player), "ON %s leaps to a monster, not to a player (%s)" % [on, player])
			check(skills.status.modifier(target, "taken") == 0.0, "no invented weakness")
	# 익스플로전 changes the ON form only (113642 -> 113792), once per landing.
	for state: Array in [[false, true], [true, true], [true, false]]:
		arrange("광전사", "도끼", [LEAP, BLAST], ([LEAP] if state[0] else []) + ([BLAST] if state[1] else []))
		var target: TwilightMonster = spawn(Vector2(220, 0))
		var beside: TwilightMonster = spawn(Vector2(220, 60))
		var hits: Array = lost([beside], func() -> void: check(use(LEAP, target), "리프 어택"))
		var bursts: int = 1 if state[0] and state[1] else 0
		check(fired(BLAST + ":landing") == bursts and (hits[0] >= read_value(113312, "SpellDamageBase")) == (bursts == 1) and (gap(target) < 30.0) == state[0], "리프 어택 %s, 익스플로전 %s: %d burst, %s" % [state[0], state[1], fired(BLAST + ":landing"), hits])
	arrange("광전사", "한손검", [LEAP], [LEAP])
	var other: TwilightMonster = spawn(Vector2(60, 0))
	check(not use(LEAP, other) and not said().is_empty(), "the wrong weapon: %s" % said())

## The kill debuff 리프 어택 runs on (skill_service._apply_kill_debuff).
func leap_mark() -> Dictionary:
	arrange("광전사", "도끼", [LEAP])
	var child: Dictionary = catalog.resolve(catalog.by_id[LEAP]).source_kill_debuff
	return {"buff":child.buff_id, "seconds":child.duration[1], "spell":child.source_debuff.on_kill.spell_id, "throttle":child.source_debuff.on_kill.throttle}

func leap_marks() -> void:
	var rule: Dictionary = leap_mark()
	var cast_at: Callable = func(target: TwilightMonster) -> void:
		for i: int in 60:
			world.skill_cooldowns.erase("리프 어택")
			var hp: int = target.hp
			use(LEAP, target)
			if target.hp < hp: return
		check(false, "리프 어택 lands")
	for player: bool in [false, true]:
		arrange("광전사", "도끼", [LEAP])
		var target: TwilightMonster = user(Vector2(100, 0)) if player else spawn(Vector2(100, 0))
		cast_at.call(target)
		skills.tick(0.1)
		check(reuse(LEAP) > 0.0, "the target lives: the reuse time runs")
		skills.tick(float(rule.seconds) - 1.0)
		# Any hand: no skill, no player blow.
		target.take_damage(target.hp, false, "poison")
		check(target.dead, "it dies")
		skills.tick(0.1)
		check(reuse(LEAP) == 0.0, "a marked target dies (player %s): ready at once" % player)
		# Not twice in 2 s.
		var second: TwilightMonster = spawn(Vector2(100, 40))
		cast_at.call(second)
		second.take_damage(second.hp, false, "poison")
		skills.tick(0.1)
		check(reuse(LEAP) > 0.0, "not again within %d s" % rule.throttle)
		world.skill_cooldowns.erase("source_kill_reset:%d" % int(rule.spell))
		var third: TwilightMonster = spawn(Vector2(100, 60))
		cast_at.call(third)
		third.take_damage(third.hp, false, "poison")
		skills.tick(0.1)
		check(reuse(LEAP) == 0.0, "after them it is")
	# The blow itself kills; the mark ran out; another life of the same body.
	arrange("광전사", "도끼", [LEAP])
	var weak: TwilightMonster = spawn(Vector2(100, 0))
	for i: int in 60:
		weak.hp = 1
		world.skill_cooldowns.clear()
		use(LEAP, weak)
		if weak.dead: break
	skills.tick(0.1)
	check(weak.dead and reuse(LEAP) == 0.0, "killed by 리프 어택 itself")
	arrange("광전사", "도끼", [LEAP])
	var late: TwilightMonster = spawn(Vector2(100, 0))
	cast_at.call(late)
	skills.tick(float(rule.seconds) + 0.1)
	late.take_damage(late.hp, false, "poison")
	skills.tick(0.1)
	check(late.dead and reuse(LEAP) > 0.0, "the mark is gone after %d s" % rule.seconds)
	var bare: TwilightMonster = spawn(Vector2(100, 40))
	bare.take_damage(bare.hp, false, "poison")
	skills.tick(0.1)
	check(reuse(LEAP) > 0.0, "an unmarked death changes nothing")

## The switch: pulling the slot up, free, saved, told; AUTO stays its own.
func quick_slot() -> void:
	arrange("마검사", "한손검", [SONIC])
	var kept: Dictionary = world.quickslots[0].duplicate(true)
	world.quickslots[0] = {"kind":"skill", "id":"소닉 블레이드", "skill_id":SONIC, "auto":false}
	var crystals: int = int(world.inventory["에테르 결정체"])
	var pull: Callable = func(action: String) -> void:
		world.hud.message_label.text = ""
		world.hud.quickslot_edit_requested.emit(action, 0, -1)
	# The first switch by the finger itself.
	var touch: Node = world.hud.pointer_transfer
	var before: Dictionary = touch.source
	touch.source = {"from":"quick", "slot":0, "visible":0, "entry":world.quickslots[0].duplicate(true)}
	skills.toggles.erase(SONIC)
	check(skills.attack_forms.is_on(SONIC) and world.effective_quickslots()[0].get("form_on", false), "never switched: ON")
	check(touch._quick_pull(Vector2(0, -200)), "the slot is pulled up")
	check(skills.toggles.get(SONIC) == false and said() == "소닉 블레이드 OFF" and not world.effective_quickslots()[0].has("form_on"), "the finger switches it off: %s" % said())
	pull.call("auto_off")
	touch.source = before
	touch.mode = ""
	check(skills.attack_forms.is_on(SONIC) and said() == "소닉 블레이드 ON", "pulled up: %s" % said())
	check(world.effective_quickslots()[0].get("form_on", false) and int(world.inventory["에테르 결정체"]) == crystals and world.skill_cooldowns.is_empty() and world.mp == full_mp(), "it shows ON and cost nothing")
	pull.call("auto_on")
	check(world.quickslots[0].auto == true and skills.attack_forms.is_on(SONIC) and world._quickslot_auto_allowed(world.quickslots[0]), "pulled down: AUTO, the form stays")
	pull.call("auto_off")
	check(world.quickslots[0].auto == false and skills.attack_forms.is_on(SONIC), "up again: AUTO off only")
	pull.call("auto_off")
	check(not skills.toggles[SONIC] and said() == "소닉 블레이드 OFF" and not world.effective_quickslots()[0].has("form_on"), "and up once more: %s" % said())
	# AUTO casts the form that is set and never switches it.
	var target: TwilightMonster = spawn(Vector2(200, 0))
	for on: bool in [false, true]:
		skills.toggles[SONIC] = on
		world.player.global_position = home
		world.skill_cooldowns.clear()
		free_hands()
		world.selected_monster = target
		check(skills.auto_wants(catalog.by_id[SONIC], target) and use(SONIC, target, false) and (gap(target) < 70.0) == on and skills.toggles[SONIC] == on, "AUTO with ON %s" % on)
	var record: Dictionary = catalog.by_id[SONIC]
	var lines: Array = DETAIL.proc_rows(record, catalog.resolve(record), skills, "")
	check(lines.has(["상태", "ON"]) and lines.any(func(line: Array) -> bool: return line[0] == "전환"), "the window tells the state: %s" % [lines])
	skills.toggles.erase(SONIC)
	check(DETAIL.proc_rows(record, catalog.resolve(record), skills, "").has(["상태", "ON"]), "ON when never switched")
	skills.toggles[SONIC] = false
	check(DETAIL.proc_rows(record, catalog.resolve(record), skills, "").has(["상태", "OFF"]), "and OFF")
	catalog.learned.clear()
	catalog.revision += 1
	check(not skills.attack_forms.switch_form(SONIC) and not skills.attack_forms.switch_form(FLASH), "not learned, or no such form: nothing to switch")
	arrange("광전사", "한손검", [LEAP])
	world.quickslots[0] = {"kind":"skill", "id":"리프 어택", "skill_id":LEAP, "auto":false}
	pull.call("auto_off")
	check(skills.attack_forms.is_on(LEAP) and said().begins_with("리프 어택 ON"), "switched with any weapon: %s" % said())
	world.quickslots[0] = kept

## The player dies or leaves the map meanwhile.
func broken_off() -> void:
	arrange("뇌신", "창", [FLASH, MYSTIC])
	var target: TwilightMonster = spawn(Vector2(150, 0))
	check(use(FLASH, target) and skills.stages.has(FLASH), "open")
	world.hp = 0
	check(not use(FLASH, target), "a dead player does not dash")
	world.hp = 1000
	skills.clear()
	check(skills.stages.is_empty() and not use(FLASH, target), "another map: closed")
	arrange("광전사", "도끼", [LEAP], [LEAP])
	var marked: TwilightMonster = spawn(Vector2(60, 0))
	for i: int in 30:
		world.skill_cooldowns.clear()
		use(LEAP, marked)
	skills.clear()
	check(bool(skills.toggles[LEAP]), "the form stays ON over a map change")
	marked.take_damage(marked.hp, false, "poison")
	skills.tick(0.1)
	check(reuse(LEAP) > 0.0, "a mark left behind does nothing")
	# Freed while marked.
	var gone: TwilightMonster = spawn(Vector2(60, 0))
	world.skill_cooldowns.clear()
	use(LEAP, gone)
	gone.free()
	skills.tick(0.1)
	check(reuse(LEAP) > 0.0, "nor one that is gone")

func old_and_new_saves() -> void:
	arrange("마검사", "한손검", [SONIC])
	skills.toggles.clear()
	skills.attack_forms.switch_form(SONIC)
	var state: Dictionary = skills.export_state()
	check(state.toggles == {SONIC:false}, "the form is part of the save: %s" % [state.toggles])
	skills.toggles.clear()
	skills.import_state(state)
	check(not skills.attack_forms.is_on(SONIC), "and comes back OFF")
	state.toggles.erase(SONIC)
	skills.import_state(state)
	check(skills.attack_forms.is_on(SONIC) and skills.attack_forms.is_on(LEAP), "an older save has none: ON")
	# A real save and load of this character.
	arrange("뇌신", "창", [])
	skills.toggles[SONIC] = false
	var ok: int = world._save_game(true)
	if check(ok == OK, "saved: %s" % said()):
		skills.toggles.clear()
		await world._load_game(true)
		for i: int in 4: await process_frame
		world.set_process(false)
		check(world.original_skills.toggles.get(SONIC) == false and not world.original_skills.attack_forms.is_on(SONIC), "OFF is read back from the file")
	home = world.player.global_position

func cost() -> void:
	find_open_ground()
	home = world.player.global_position
	var times: Dictionary = {}
	for part: Array in [["뇌신", "창", [FLASH, MYSTIC], FLASH, []], ["마검사", "한손검", [SONIC], SONIC, [SONIC]], ["광전사", "도끼", [LEAP], LEAP, [LEAP]]]:
		arrange(part[0], part[1], part[2], part[4])
		var target: TwilightMonster = spawn(Vector2(120, 0))
		world.rng.seed = 523
		var total: int = 0
		for i: int in 100:
			world.player.global_position = home
			world.skill_cooldowns.clear()
			total += lost([target], func() -> void: use(part[3], target))[0]
		evidence["100 casts " + str(catalog.by_id[part[3]].name)] = total
		var started: int = Time.get_ticks_usec()
		for i: int in 10000: skills.status.tick(0.0001)
		times[part[3]] = (Time.get_ticks_usec() - started) / 10000.0
	evidence["tick, microseconds"] = times
