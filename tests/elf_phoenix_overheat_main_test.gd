extends "res://tests/original_proc_main_base.gd"
## 요정 피닉스 (bow and blade forms) and 오버 히트 with the 선 버스트 stages, on
## actual Main with the pack. Every expected number is read from the original
## tables. Before: both weapons struck three targets around the target once for
## 102; 오버 히트 left magic damage +5 % and a burn at 35 %; 선 버스트 never changed.
const POSITIONS = preload("res://tests/active_source_test_positions.gd")
const CLOCK = preload("res://tests/combat_test_clock.gd")
const PLAYER_SKILLS = preload("res://scripts/skills/player_skills523.gd")
const PHOENIX := "피닉스"
const OVERHEAT := "오버 히트"
const SUN := "선 버스트"
const HEAT_KEY := "lmref_5b10c791265516b1:0"
const COINS := "명예 코인"
var held: String = "한손검"
var who: String = "요정"
var said: String = ""
var place: Vector2
var fire

func job() -> String: return who
func marker() -> String: return "ELF_PHOENIX_OVERHEAT"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held, "small_damage":20, "large_damage":30}

func cases() -> void:
	place = POSITIONS.combat(world, [Vector2(40, 0), Vector2(200, 0), Vector2(300, 0)], 25)
	if check(place.is_finite(), "a place outside the towns"): world.player.global_position = place
	world.ai_users.set_enabled(false)
	world.max_hp = 6000
	world.max_mp = 3000
	original_domains()
	if OS.get_environment("SKIP_MEASURE").is_empty(): measure()
	fire = skills.get("elf_fire")
	if not check(fire != null, "피닉스 and 오버 히트 run on their rows"): return
	for part: Callable in [rows, heat, stages, wizard, bow_form, blade_form, blade_ends, refusals, automatic, detour, ai_users, saving, costs]: part.call()

# --- helpers ---------------------------------------------------------------

func arrange(names: Array, weapon_type: String = "한손검", school: String = "fire") -> void:
	held = weapon_type
	world.player.global_position = place
	catalog.schools["요정"] = school
	prepare(names)
	skills.event_counts.clear()
	world.skill_global_cooldown = 0.0
	world.player.clear_status_effects()
	world.hp = world._effective_max_hp()
	world.mp = world._effective_max_mp()
	for item: String in ["정령옥", COINS]: world.inventory[item] = 1000000

func sweep() -> void:
	var nodes: Array = world.player.original_source_preview._overlay_nodes
	for node: Variant in nodes:
		if is_instance_valid(node): node.free()
	nodes.clear()
	skills._hit_effect_key = ""
	skills._explosion_key = ""

func cast(name: String, target: TwilightMonster, manual: bool = true) -> bool:
	sweep()
	world.selected_monster = target
	world.skill_global_cooldown = 0.0
	world.skill_cooldowns.erase(name)
	world.hud.message_label.text = ""
	var done: bool = world._cast_job_skill(str(catalog.record_for(name).id), manual)
	said = world.hud.message_label.text
	return done

## Casts, lets it land; a dash and its strokes run for `seconds`.
func play(name: String, target: TwilightMonster, seconds: float = 0.0) -> bool:
	if not cast(name, target): return false
	CLOCK.settle(world)
	pass_time(seconds)
	return true

func pass_time(seconds: float) -> void:
	for step: int in roundi(seconds / 0.05): skills.tick(0.05)

func sprite(spell: int, field: String = "EffectSpriteID") -> int: return int(SOURCE.row("SpellClass", spell).get(field, 0))

func pictures(act: Callable) -> Array:
	var preview: Node = world.player.original_source_preview
	var before: Array = preview._overlay_nodes.duplicate()
	act.call()
	var result: Array = []
	for node: Variant in preview._overlay_nodes:
		if is_instance_valid(node) and not before.has(node): result.append(int(node._record.get("source_sprite_id", 0)))
	return result

func near(seen: float, count: int, chance: float, label: String) -> void:
	evidence[label] = [seen, count]
	check(absf(seen - count * chance) <= 5.0 * sqrt(count * chance * maxf(0.02, 1.0 - chance)), "%s: %d of %d, expected %.1f%%" % [label, seen, count, chance * 100.0])

## 100 casts with one seed, also run on the code before this change.
func measure() -> void:
	for setup: Array in [["blade", PHOENIX, "한손검", 6.0], ["bow", PHOENIX, "활", 0.0], ["sun burst", SUN, "한손검", 0.0]]:
		arrange([PHOENIX, OVERHEAT, SUN], setup[2])
		var target: TwilightMonster = spawn(Vector2(40, 0))
		world.rng.seed = 523
		var total: int = 0
		var casts: int = 0
		for i: int in 100:
			world.mp = 3000
			total += lost([target], func() -> void: casts += 0 if not play(setup[1], target, setup[3]) else 1)[0]
			if world.monsters_root.get_child_count() > 0: sweep()
		evidence["100 casts " + setup[0]] = {"damage":total, "reuse":world.skill_cooldowns.get(setup[1], 0.0)}
	arrange([OVERHEAT])
	var struck: TwilightMonster = spawn(Vector2(40, 0))
	world.rng.seed = 523
	for i: int in 100: attack(struck)
	evidence["100 attacks"] = {"magic taken":skills.status.modifier(struck, "magic_taken"), "bleeding":struck.bleed_remaining > 0.0}

# --- the tables --------------------------------------------------------------

func rows() -> void:
	var elf: Dictionary = load("res://scripts/skills/elf_original523.gd").data()
	original_rows(str(catalog.record_for(OVERHEAT).id))
	check(int(SOURCE.row("InvokeOption", 24132).Param1) == 119842 and int(SOURCE.row("InvokeOption", 24132).AttackTypeID) == 1, "a melee attack's option runs 119842")
	var rule: Dictionary = elf[str(catalog.record_for(OVERHEAT).id)].heat
	check(read_value(119842, "BuffClassID") == 94392 and read_value(120002, "BuffClassID") == 94512 and [read_value(119842, "SpellDebuffMaxDuration"), read_value(120002, "SpellDebuffMinDuration")] == [int(rule.seconds), int(rule.seconds)], "5 s of 94392 / 94512")
	for buff: int in [94392, 94512]: check(SOURCE.row("BuffClass", buff).IsDecreaseStackOnTimeEnd == true, "%d loses one stack at a time" % buff)
	check(SOURCE.related("BuffStack", "BuffClassID", 94392).size() == int(rule.limit) and SOURCE.related("BuffStack", "BuffClassID", 94512).size() == int(rule.phoenix_limit), "11 and 16 stacks")
	for setup: Array in [[272, rule.stages, rule.limit], [322, rule.phoenix_stages, rule.phoenix_limit]]:
		var icons: Array = SOURCE.related("UIBuffOverheadStackIcon", "UIBuffOverheadID", setup[0])
		check(icons.size() == setup[1].size() and int(icons[-1].MaxStackCount) == int(setup[2]), "a head mark for each stage")
		for index: int in icons.size():
			var stage: Dictionary = setup[1][index]
			check(int(icons[index].MinStackCount) == int(stage.from) and read_value(int(stage.spell), "SpellDamageBase") == int(stage.base) and read_value(int(stage.spell), "SpellDamageDiceNumber") == 1 and read_value(int(stage.spell), "SpellDamageDiceSpotCount") == 1 \
				and read_value(int(stage.spell), "SpellWeaponBasedDamage") == 1 and read_value(int(stage.spell), "SpellAttackType") == 1, "stage from %d is %d" % [stage.from, stage.spell])
			if setup[0] == 322: check(read_value(int(stage.spell), "SpellPhysicalDamageAdditionHit") == int(rule.phoenix_hit) and read_value(int(stage.spell), "IgnoreDodgeProb") == 1000000, "%d hits 200 better past every dodge" % stage.spell)
	var top: Dictionary = rule.phoenix_stages[3]
	check([read_value(120122, "SpellDamagePercentByHP"), read_value(120122, "SpellDamageMinByHP"), read_value(120122, "SpellDamageMaxByHPDamage")] == [int(top.hp_share * 1000000), int(top.hp_min), int(top.hp_max_share * 1000000)], "12.5 %, at least 500, at most 650 %")
	check(read_value(120122, "NextSpellClassID") == int(top.after.spell) and read_value(120122, "NextSpellDelay") == roundi(top.after.seconds * 1000), "121362 after 1.2 s")
	var phoenix: Dictionary = elf[str(catalog.record_for(PHOENIX).id)]
	var waltz: Dictionary = phoenix.waltz
	check([read_value(120822, "BladeWaltzCount"), read_value(120822, "BladeWaltzDelay"), read_value(120822, "BladeWaltzSpellClassID"), read_value(120822, "BuffClassID")] == [int(waltz.count), roundi(waltz.delay * 1000), int(waltz.hit), int(waltz.buff)], "eight strokes of 120842, 350 ms apart, under 94842")
	check([read_value(120842, "SpellDamageBase"), read_value(120842, "SpellDamageDiceNumber"), read_value(120842, "SpellDamageDiceSpotCount"), read_value(120842, "SpellWeaponBasedDamage")] == [int(phoenix.set.power), int(phoenix.set.source_damage_dice.number), int(phoenix.set.source_damage_dice.sides), 1], "weapon + 275 + 5d20")
	check(read_value(121492, "BuffStackUp") == int(waltz.heat) and read_value(121492, "RequiredSpellClassID") == 64043 and read_value(121412, "SpellHitProbabilityBase") == int(waltz.cancel.chance * 1000000), "2 stacks a stroke with 오버 히트, 15 % cancel")
	var group: Array = PLAYER_SKILLS.weapon_group_types(read_value(120842, "WeaponGroup"))
	check(group.size() == waltz.weapons.size() and waltz.weapons.all(func(type: float) -> bool: return group.has(int(type))), "its weapons: %s" % [group])
	var bow: Dictionary = phoenix.set.weapon_forms523["3"]
	check([read_value(119732, "WeaponType"), read_value(119732, "SpellDamageBase"), read_value(119732, "SpellHitProbabilityBase"), read_value(119732, "LifeDuration"), read_value(119732, "PathBasedCastRange")] == [3, int(bow.power), int(bow.source_hit_chance * 1000000), int(phoenix.arrow.seconds), int(phoenix.arrow.path_cells)], "the arrow: 200 + 1d1, 65 %, 4 s, 20 cells")
	for form: Array in [[119742, phoenix.set], [119732, bow]]:
		var row: Dictionary = SOURCE.row("SpellClass", form[0])
		check(int(row.CastRange) * 32 == int(form[1].range) and is_equal_approx(int(row.CastDelay) / 1000.0, form[1].cooldown), "%d range and reuse" % form[0])

# --- 오버 히트 ------------------------------------------------------------------

func heat() -> void:
	arrange([OVERHEAT])
	var target: TwilightMonster = spawn(Vector2(40, 0))
	rate(HEAT_KEY, target, float(bonus_of(378142).Value) / 1000000.0)
	check(skills.status.modifier(target, "magic_taken") == 0.0 and target.bleed_remaining <= 0.0, "no made-up debuff any more")
	fire.clear()
	check(until(HEAT_KEY, target) and fire.heat_of(target) == 1, "one stack")
	for i: int in 30: fire.add_heat(target, 1)
	check(fire.heat_of(target) == 11, "at most 11: %d" % fire.heat_of(target))
	fire.tick(4.9)
	check(fire.heat_of(target) == 11, "all of them for 5 s")
	fire.tick(0.2)
	check(fire.heat_of(target) == 10, "then one less")
	for i: int in 10: fire.tick(5.0)
	check(fire.heat_of(target) == 0 and fire.heats.is_empty(), "until none is left")
	arrange([OVERHEAT, PHOENIX])
	target = spawn(Vector2(40, 0))
	for i: int in 30: fire.add_heat(target, 1)
	check(fire.heat_of(target) == 16, "16 with 피닉스")
	target.take_damage(target.hp)
	fire.tick(0.1)
	check(fire.heats.is_empty(), "a death ends it")
	for setup: Array in [["활", "ranged", "fire"], ["지팡이", "melee", "fire"], ["한손검", "ranged", "fire"], ["한손검", "melee", "water"]]:
		arrange([OVERHEAT], setup[0], setup[2])
		target = spawn(Vector2(40, 0))
		for i: int in 400: attack(target, setup[1])
		check(fire.heat_of(target) == 0 and fired(HEAT_KEY) == 0, "never: %s" % [setup])

# --- 선 버스트 ------------------------------------------------------------------

## What 선 버스트 takes from a target with `count` stacks, and what the rows say
## for the very same dice.
func burst(target: TwilightMonster, count: int, seed_value: int) -> Array:
	world.rng.seed = seed_value
	var skill: Dictionary = catalog.resolve(catalog.record_for(SUN))
	var phoenix: bool = catalog.learned.has(str(catalog.record_for(PHOENIX).id))
	var spell: int = 0
	for icon: Dictionary in SOURCE.related("UIBuffOverheadStackIcon", "UIBuffOverheadID", 322 if phoenix else 272):
		if count >= int(icon.MinStackCount): spell = ([120092, 120102, 120112, 120122] if phoenix else [120062, 120072, 120082])[int(icon.MinStackCount) / 5]
	var hit: Dictionary = {"attack_type":"melee", "source_addition_hit":read_value(spell, "SpellPhysicalDamageAdditionHit"), "source_ignore_dodge":read_value(spell, "IgnoreDodgeProb") / 1000000.0}
	var lands: bool = world.rng.randf() < skills.hit_chance(hit, target)
	var roll: Dictionary = world._normal_hit_damage_roll(target, "melee", {}, -1)
	var expected: int = int(roll.damage) + read_value(spell, "SpellDamageBase") + 1
	if spell == 120122:
		expected += maxi(read_value(spell, "SpellDamageMinByHP"), mini(int(target.max_hp * (read_value(spell, "SpellDamagePercentByHP") / 1000000.0)), int(int(roll.damage) * (read_value(spell, "SpellDamageMaxByHPDamage") / 1000000.0))))
	fire.clear()
	if count > 0: fire.add_heat(target, count)
	world.rng.seed = seed_value
	sweep()
	var shown: Array = []
	var dealt: int = lost([target], func() -> void: shown.assign(pictures(func() -> void: skills.impact(skill, target))))[0]
	return [dealt, expected if lands else 0, spell, shown]

func stages() -> void:
	var top_heat: Array = []
	for phoenix: bool in [false, true]:
		arrange([OVERHEAT, SUN] + ([PHOENIX] if phoenix else []))
		var target: TwilightMonster = spawn(Vector2(40, 0))
		for count: int in ([1, 5, 6, 10, 11, 15, 16] if phoenix else [1, 5, 6, 10, 11]):
			for turn: int in 12:
				var seen: Array = burst(target, count, 1000 + turn)
				if not check(seen[0] == seen[1] and fire.heat_of(target) == 0, "%d stacks, 피닉스 %s: %s" % [count, phoenix, seen]): break
				if seen[0] <= 0: continue
				if turn == 0: evidence["%d stacks%s" % [count, " with 피닉스" if phoenix else ""]] = seen
				var explosion: int = sprite(seen[2], "EffectExplosionSpriteID")
				if turn == 0: check(seen[3].has(sprite(seen[2])) and (explosion == 0 or seen[3].has(explosion)), "pictures of %d: %s" % [seen[2], seen[3]])
		# The magic spell itself without heat.
		var skill: Dictionary = catalog.resolve(catalog.record_for(SUN))
		check(is_same(fire.sunburst(skill, target), skill), "no heat, no change")
	var weak: TwilightMonster = spawn(Vector2(40, 0))
	weak.max_hp = 800
	weak.hp = 800
	check(fire.hp_share(fire.ELF.data()[fire.OVERHEAT].heat.phoenix_stages[3], weak, 100) == read_value(120122, "SpellDamageMinByHP"), "at least 500")
	# A boss of two billion HP: the share stops at 650 % of the weapon attack.
	var boss: TwilightMonster = spawn(Vector2(40, 0))
	boss.is_boss = true
	for turn: int in 20:
		var hit: Array = burst(boss, 16, 300 + turn)
		check(hit[0] == hit[1], "a boss: %s" % [hit])
		top_heat.append(hit[0])
	evidence["fourth stage on a 2,000,000,000 HP boss"] = [top_heat.min(), top_heat.max()]
	# The picture 1.2 s later.
	sweep()
	fire.add_heat(boss, 16)
	for i: int in 20:
		if fire._pictures.is_empty(): fire.add_heat(boss, 16); skills.impact(catalog.resolve(catalog.record_for(SUN)), boss)
	var late: Array = pictures(func() -> void: fire.tick(1.1))
	check(late.is_empty(), "not yet: %s" % [late])
	late = pictures(func() -> void: fire.tick(0.2))
	check(late.has(sprite(121362)) and late.has(sprite(121362, "EffectExplosionSpriteID")), "121362 after 1.2 s: %s" % [late])
	# A cast through the ordinary path pays 20 MP and uses the heat.
	fire.add_heat(boss, 6)
	world.mp = 1000
	check(play(SUN, boss) and fire.heat_of(boss) == 0 and world.mp < 1000, "a pressed cast")
	# With the bow in hand it is the ordinary spell; the heat stays its time.
	fire.add_heat(boss, 6)
	world.equipped_items.weapon = {"name":"검증 활", "slot":"weapon", "type":"활", "small_damage":20, "large_damage":30}
	world._invalidate_equipment_static()
	var plain: Dictionary = catalog.resolve(catalog.record_for(SUN))
	check(is_same(fire.sunburst(plain, boss), plain), "a bow in hand: the ordinary spell")

func wizard() -> void:
	arrange([OVERHEAT, SUN])
	var elf: Dictionary = catalog.resolve(catalog.record_for(SUN))
	who = "마법사"
	arrange([SUN], "지팡이")
	var target: TwilightMonster = spawn(Vector2(40, 0))
	fire.add_heat(target, 11)
	var skill: Dictionary = catalog.resolve(catalog.record_for(SUN))
	check(is_same(fire.sunburst(skill, target), skill) and skill.attack_type == "magic", "마법사 casts it as ever")
	check([int(skill.power), int(skill.source_damage_dice.number), int(skill.source_damage_dice.sides)] == [read_value(61, "SpellDamageBase"), read_value(61, "SpellDamageDiceNumber"), read_value(61, "SpellDamageDiceSpotCount")] and elf.power == skill.power, "40 + 23d4 for both")
	who = "요정"

# --- 피닉스 --------------------------------------------------------------------

func bow_form() -> void:
	arrange([PHOENIX, OVERHEAT], "활")
	var target: TwilightMonster = spawn(Vector2(300, 0))
	var beside: TwilightMonster = spawn(Vector2(300, 20))
	var landed: int = 0
	var amounts: Array = []
	for i: int in 300:
		world.mp = 3000
		var took: Array = lost([target, beside], func() -> void: check(play(PHOENIX, target), "the bow casts: " + said))
		if took[0] > 0:
			landed += 1
			amounts.append(took[0])
		if took[1] != 0: check(false, "one target only"); break
	near(landed, 300, read_value(119732, "SpellHitProbabilityBase") / 1000000.0, "the arrow lands")
	evidence["arrow damage"] = [amounts.min(), amounts.max()]
	check(amounts.min() >= read_value(119732, "SpellDamageBase") + 1, "200 + 1d1, no weapon: %s" % [evidence["arrow damage"]])
	check(is_equal_approx(float(world.skill_cooldowns[PHOENIX]), 15.0 * world._skill_cooldown_factor()) and world.player.global_position == place, "15 s, no dash")
	check(fire.heat_of(target) == 0 and not fire.dancing(), "no heat, no strokes")
	var shown: Array = pictures(func() -> void: while not fire.reaches(target) and fire._arrow.is_empty(): play(PHOENIX, target))
	fire.clear()
	for i: int in 40:
		shown = pictures(func() -> void: play(PHOENIX, target))
		if not fire._arrow.is_empty(): break
	check(shown.has(sprite(119732)) and shown.has(sprite(119732, "CasterEffectSpriteID")), "its two pictures: %s" % [shown])

func blade_form() -> void:
	arrange([PHOENIX, OVERHEAT, SUN])
	var target: TwilightMonster = spawn(Vector2(200, 0))
	var beside: TwilightMonster = spawn(Vector2(200, 20))
	var coins: int = world.inventory[COINS]
	var mp: int = world.mp
	world.hp = 500
	var shown: Array = pictures(func() -> void: check(cast(PHOENIX, target), "the blade casts: " + said))
	check(shown.has(sprite(119732, "CasterEffectSpriteID")), "fire where it starts: %s" % [shown])
	check(coins - int(world.inventory[COINS]) == int(SOURCE.row("SpellClass", 119742).SpellMaterialItemAmount) and world.mp < mp, "12 명예 코인 and MP")
	check(is_equal_approx(float(world.skill_cooldowns[PHOENIX]), 12.0 * world._skill_cooldown_factor()), "12 s: %s" % world.skill_cooldowns[PHOENIX])
	world.rng.seed = 7
	var before: int = target.hp
	shown = pictures(func() -> void:
		for i: int in 100:
			if fire.dancing(): break
			skills.tick(0.02))
	check(fire.dancing() and absf(world.player.global_position.distance_to(target.global_position) - 32.0) <= 1.0, "it dashed to one cell from the target: %.0f, %s" % [world.player.global_position.distance_to(target.global_position), [skills.spell_move.active, skills.spell_move.last_event, skills._spell_move_effect]])
	check(shown.has(sprite(119732)), "and where it ends: %s" % [shown])
	# No damage and no poison while it lasts.
	var foe: TwilightMonster = spawn(Vector2(30, 30))
	foe.attack_power = 500
	foe.melee_accuracy = 100000
	for i: int in 40: world._on_player_hit(foe, 400, "melee")
	for i: int in 5: world._on_player_poison_tick(50)
	check(world.hp == 500, "untouched: %d" % world.hp)
	var strokes: Array = []
	var last: int = target.hp
	for i: int in 80:
		skills.tick(0.05)
		if target.hp != last: strokes.append([i, last - target.hp])
		last = target.hp
		if not fire.dancing(): break
	evidence["strokes"] = strokes
	var least: int = read_value(120842, "SpellDamageBase") + read_value(120842, "SpellDamageDiceNumber")
	check(strokes.size() >= 5 and strokes.size() <= 8 and strokes.all(func(stroke: Array) -> bool: return stroke[1] >= least), "strokes of weapon + 275 + 5d20: %s" % [strokes])
	check(before - target.hp > 0 and beside.hp == beside.max_hp, "one target only")
	check(fire.heat_of(target) == mini(16, strokes.size() * 2), "two stacks each that landed: %d after %d" % [fire.heat_of(target), strokes.size()])
	check(world.hp == 500, "no HP back: its amount is in no table")
	check(not fire.dancing() and not world.patch523_npc_spells.player_buffs.has(94842), "over with the last stroke")
	for i: int in 40:
		if world.hp == 500: world._on_player_hit(foe, 100, "melee")
	check(world.hp > 0 and world.hp < 500, "and hurt again")
	# All eight land: 16 stacks, the fourth stage. Each one is a roll of its own.
	world.hp = world._effective_max_hp()
	var full: int = 0
	var struck: int = 0
	for turn: int in 40:
		world.mp = 3000
		fire.clear()
		play(PHOENIX, target, 5.0)
		struck += fire.heat_of(target)
		full += int(fire.heat_of(target) == 16)
	evidence["heat after a blade"] = [struck / 40.0, full, 40]
	check(full > 0, "sixteen stacks after a full dance: %s" % [evidence["heat after a blade"]])
	arrange([PHOENIX])
	target = spawn(Vector2(40, 0))
	before = target.hp
	play(PHOENIX, target, 5.0)
	check(target.hp < before and fire.heat_of(target) == 0, "without 오버 히트 no heat")

func dance(target: TwilightMonster) -> bool:
	world.mp = 3000
	return check(play(PHOENIX, target, 0.5) and fire.dancing(), "it dances: " + said)

func blade_ends() -> void:
	arrange([PHOENIX, OVERHEAT])
	var target: TwilightMonster = spawn(Vector2(40, 0))
	if dance(target):
		target.take_damage(target.hp)
		pass_time(0.1)
		check(not fire.dancing() and not world.patch523_npc_spells.blocks("Invulnerable"), "the target dies")
	target = spawn(Vector2(40, 0))
	if dance(target):
		target.global_position += Vector2(300, 0)
		pass_time(0.1)
		check(not fire.dancing(), "the target is more than 8 cells off")
	target = spawn(Vector2(40, 0))
	if dance(target):
		world.equipped_items.weapon = {"name":"검증 활", "slot":"weapon", "type":"활", "small_damage":20, "large_damage":30}
		world._invalidate_equipment_static()
		pass_time(0.1)
		check(not fire.dancing(), "the blade is put away")
	arrange([PHOENIX, OVERHEAT])
	# Into a village: no stroke from there and none into it.
	var random := RandomNumberGenerator.new()
	random.seed = 523
	var village := Vector2.INF
	for i: int in 20000:
		var point: Vector2 = world.field_map.random_landing(random, place, 0.0, 20000.0)
		if point.is_finite() and world.field_map.is_safe(point):
			village = point
			break
	if check(village.is_finite(), "a village on this map"):
		target = spawn(Vector2(40, 0))
		if dance(target):
			world.player.global_position = village
			target.global_position = village + Vector2(20, 0)
			var kept: int = target.hp
			pass_time(0.5)
			check(target.hp == kept and not fire.dancing() and not world.patch523_npc_spells.blocks("Invulnerable"), "no stroke in a village")
		target.take_damage(target.hp)
	arrange([PHOENIX, OVERHEAT])
	target = spawn(Vector2(40, 0))
	if dance(target):
		world.hp = 0
		pass_time(0.1)
		check(not fire.dancing(), "the player dies")
	arrange([PHOENIX, OVERHEAT])
	target = spawn(Vector2(40, 0))
	if dance(target):
		fire.add_heat(target, 3)
		world._clear_combat_actions() # what a change of map calls
		check(not fire.dancing() and fire.heats.is_empty() and not world.patch523_npc_spells.blocks("Invulnerable"), "a change of map")
		var hp: int = target.hp
		pass_time(3.0)
		check(target.hp == hp, "nothing is left of it")

func refusals() -> void:
	arrange([PHOENIX], "지팡이")
	var target: TwilightMonster = spawn(Vector2(40, 0))
	var mp: int = world.mp
	check(not cast(PHOENIX, target) and not said.is_empty() and world.mp == mp, "a staff: " + said)
	for type: String in ["한손검", "활"]:
		arrange([PHOENIX], type)
		target = spawn(Vector2(330 if type == "활" else 270, 0))
		mp = world.mp
		check(not cast(PHOENIX, target) and not said.is_empty() and world.mp == mp, "%s, out of range: %s" % [type, said])
		target.global_position = place + Vector2(40, 0)
		world.inventory[COINS] = 11
		check(not cast(PHOENIX, target) and not said.is_empty() and world.mp == mp, "%s, 11 coins: %s" % [type, said])
		world.inventory[COINS] = 100
		world.mp = 1
		check(not cast(PHOENIX, target) and not said.is_empty() and int(world.inventory[COINS]) == 100, "%s, no MP: %s" % [type, said])
		world.mp = 1000
		check(play(PHOENIX, target), "%s casts" % type)
		world.skill_global_cooldown = 0.0
		world.hud.message_label.text = ""
		pass_time(0.1)
		check(not skills.ready(catalog.record_for(PHOENIX), true) and not world.hud.message_label.text.is_empty(), "%s waits: %s" % [type, world.hud.message_label.text])
	arrange([PHOENIX])
	target = spawn(Vector2(150, 0))
	world.player.hold_remaining = 5.0
	mp = world.mp
	check(not cast(PHOENIX, target) and not said.is_empty() and world.mp == mp, "held: " + said)
	for type: String in ["한손검", "활"]:
		arrange([PHOENIX], type)
		var text: String = str(catalog.resolve(catalog.record_for(PHOENIX)).runtime_desc)
		check(text.contains("8칸") and text.contains("10칸") and text.contains("15초") and text.contains("12초"), "its text: " + text)

func automatic() -> void:
	for type: String in ["한손검", "활"]:
		arrange([PHOENIX, OVERHEAT], type)
		var target: TwilightMonster = spawn(Vector2(30, 0))
		world.selected_monster = target
		var id: String = str(catalog.record_for(PHOENIX).id)
		world.quickslots = [{"kind":"skill", "id":id, "skill_id":id, "auto":true}]
		check(skills.auto_wants(catalog.record_for(PHOENIX), target), type + ": AUTO wants it")
		check(cast(PHOENIX, target, false), type + ": AUTO casts it")
		CLOCK.settle(world)
		pass_time(0.5)
		check(fire.dancing() == (type == "한손검"), type + ": its own form")

# --- 장애물 -------------------------------------------------------------------

func detour() -> void:
	arrange([PHOENIX], "활")
	var field = world.field_map
	var random := RandomNumberGenerator.new()
	random.seed = 523
	var from := Vector2.INF
	var to := Vector2.INF
	for i: int in 4000:
		var a: Vector2 = field.random_landing(random, place, 100.0, 4000.0)
		if not a.is_finite() or field.is_safe(a): continue
		var b: Vector2 = field.random_landing(random, a, 60.0, 180.0)
		if not b.is_finite() or field.is_safe(b) or world._has_line_of_sight_world(a, b): continue
		var length: float = 0.0
		var last: Vector2 = a
		for point: Vector2 in world.find_world_path(a, b):
			length += last.distance_to(point)
			last = point
		if last != a and length < 420.0:
			from = a
			to = b
			break
	if not check(from.is_finite(), "two points with an obstacle between"): return
	world.player.global_position = from
	# The frames are stopped: the view goes along, as only a drawn target is shot.
	world.player.camera.reset_smoothing()
	world.player.camera.force_update_scroll()
	var target: TwilightMonster = spawn(to - from)
	world.selected_monster = target
	check(world._skill_target(320.0) == null and not world._sees_target(target), "out of sight")
	fire.landed(catalog.resolve(catalog.record_for(PHOENIX)), target)
	check(world._skill_target(320.0) == target and world._sees_target(target), "피닉스 애로우 reaches round it")
	var other: TwilightMonster = spawn(to - from)
	check(not world._sees_target(other), "only the one it hit")
	world.auto_attack_timer = 0.0
	world.pending_attack.clear()
	var shots: int = world.player_attacks_landed
	world.inventory["화살"] = 1000
	world._attack()
	CLOCK.settle(world)
	evidence["shot round an obstacle"] = [world.player_attacks_landed - shots, world.hud.message_label.text]
	check(world.player_attacks_landed > shots, "a bow attack lands round it: %s" % world.hud.message_label.text)
	pass_time(3.9)
	check(world._sees_target(target), "for 4 s")
	pass_time(0.2)
	check(not world._sees_target(target), "and no longer")
	# 피닉스 블레이드 finds its own way (16 cells).
	arrange([PHOENIX])
	world.player.global_position = from
	target = spawn(to - from)
	if from.distance_to(to) <= 256.0:
		check(cast(PHOENIX, target), "the dash goes round it: " + said)
		for i: int in 80: # at its original share of the walk
			if not fire.dancing(): pass_time(0.05)
		check(fire.dancing(), "and arrives")
	fire.clear()

# --- AI 유저, 저장, 비용 ---------------------------------------------------------

func ai_users() -> void:
	arrange([PHOENIX, OVERHEAT, SUN])
	world.ai_users.set_enabled(true)
	world.ai_users.state.reset()
	world.ai_users.on_map_changed()
	if check(not world.ai_users.actors.is_empty(), "an AI user"):
		var user: Node = world.ai_users.actors.values()[0]
		user.set_process(false)
		user.set_physics_process(false)
		user.global_position = place + Vector2(40, 0)
		var own: int = user.max_hp
		user.max_hp = maxi(own, 60000)
		user.hp = user.max_hp
		var before: int = user.hp
		check(cast(PHOENIX, user), "the blade on an AI user: " + said)
		pass_time(5.0)
		check(user.hp < before and fire.heat_of(user) > 0, "hurt and heated: %d, %d" % [before - user.hp, fire.heat_of(user)])
		user.max_hp = own
		var dealt: Array = []
		for turn: int in 30:
			user.hp = own
			fire.add_heat(user, 16)
			before = user.hp
			world.rng.seed = 600 + turn
			skills.impact(catalog.resolve(catalog.record_for(SUN)), user)
			if user.dead: break
			dealt.append(before - user.hp)
		evidence["fourth stage on an AI user"] = {"max hp":own, "damage":[dealt.min(), dealt.max()] if not dealt.is_empty() else "killed", "share row":int(own * 0.125)}
	world.ai_users.set_enabled(false)
	world.ai_users.clear_actors()

func saving() -> void:
	arrange([PHOENIX, OVERHEAT])
	var target: TwilightMonster = spawn(Vector2(40, 0))
	if not dance(target): return
	world._save_game(true)
	world._load_game(false)
	check(not world.patch523_npc_spells.blocks("Invulnerable") and not fire.dancing() and world.active_skill_buffs.is_empty(), "a reload keeps no strokes and no invulnerability")
	check(world.skill_cooldowns.has(PHOENIX) and int(catalog.learned.get(str(catalog.record_for(PHOENIX).id), 0)) == 1, "but the reuse time and the skill")
	# A save made under the former rules: nothing of theirs is read.
	world.active_skill_buffs[OVERHEAT] = {"remaining":5.0, "skill_id":str(catalog.record_for(OVERHEAT).id), "skill_stats":{}, "stealth":false, "break_on_damage":false, "break_on_attack":false, "drain_mp_percent":0.0, "speed":1.0}
	world._save_game(true)
	world._load_game(false)
	pass_time(0.5)
	world.active_skill_buffs.clear()

func costs() -> void:
	arrange([PHOENIX, OVERHEAT, SUN], "활")
	var target: TwilightMonster = spawn(Vector2(40, 0))
	var timed := func(act: Callable) -> float:
		var started: int = Time.get_ticks_usec()
		for i: int in 20000: act.call()
		return (Time.get_ticks_usec() - started) / 20000.0
	var idle: float = timed.call(func() -> void: pass)
	var result: Dictionary = {"idle tick":timed.call(func() -> void: fire.tick(0.0)) - idle, "reaches, no arrow":timed.call(func() -> void: fire.reaches(target)) - idle}
	var skill: Dictionary = catalog.resolve(catalog.record_for(SUN))
	result["sunburst, no heat"] = timed.call(func() -> void: fire.sunburst(skill, target)) - idle
	fire.landed(catalog.resolve(catalog.record_for(PHOENIX)), target)
	result["reaches, followed"] = timed.call(func() -> void: fire.reaches(target)) - idle
	for i: int in 20: fire.add_heat(spawn(Vector2(40, i)), 5)
	result["tick, 20 heated"] = timed.call(func() -> void: fire.tick(0.0)) - idle
	evidence["microseconds"] = result
	check(result["idle tick"] < 20.0, "idle costs nothing worth a frame: %s" % [result])
