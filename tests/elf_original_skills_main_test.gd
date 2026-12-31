extends "res://tests/original_proc_main_base.gd"
## 요정 active skills on their original rows, on actual Main with the pack.
## Every expected number is read from the original tables.
## Before: 네이쳐스 블레싱 left no 워터 라이프; 엘리멘탈 큐어 gave MP 38, 9 % for
## 16 s and never cleansed; 아쿠아 애로우 healed 80 every 4 s with any weapon;
## 오버 히트 burned with a bow; the guardian hit 35 + SP x 1.5 from 72 px and did
## nothing else; 버닝 웨폰, 엘리멘탈 큐어 and 피닉스 showed no original picture.
const POSITIONS = preload("res://tests/active_source_test_positions.gd")
const PLAYER_SKILLS = preload("res://scripts/skills/player_skills523.gd")
const ITEM_OPTIONS = preload("res://scripts/item_options.gd")
const NATURE := "네이쳐스 블레싱"
const CURE := "엘리멘탈 큐어"
const MASTER := "엘리멘탈 마스터"
const AQUA := "아쿠아 애로우"
const OVERHEAT := "오버 히트"
const GUARDIAN := "엘리멘탈 가디언"
const STUN := "엘리멘탈 스턴"
const SPIRITS := {"fire":["플레임 소드", 45132, 77971, 3], "water":["폴루트 워터", 343, 77961, 5], "earth":["어스 그랩", 337, 77951, 4], "wind":["스트라이커 게일", 91, 77941, 6]}
var held: String = "활"
var said: String = ""
var place: Vector2

func job() -> String: return "요정"
func marker() -> String: return "ELF_ORIGINAL_SKILLS"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held, "small_damage":20, "large_damage":30}

func cases() -> void:
	place = POSITIONS.combat(world, [Vector2(40, 0), Vector2(300, 0)], 25)
	if check(place.is_finite(), "a place outside the towns"): world.player.global_position = place
	world.max_hp = 6000
	world.max_mp = 3000
	original_domains()
	for part: Callable in [water_life, elemental_cure, aqua_arrow, overheat, burning_weapon, phoenix, guardian_attacks, guardian_spirit, guardian_stun, guardian_life]:
		part.call()

# --- helpers ---------------------------------------------------------------

func arrange(names: Array, weapon_type: String = "활", school: String = "water") -> void:
	held = weapon_type
	world.player.global_position = place # a reload may move the character
	catalog.schools["요정"] = school
	prepare(names)
	skills.event_counts.clear()
	skills.local_runtime.cooldowns.clear()
	world.skill_global_cooldown = 0.0
	world.player.clear_status_effects()
	world.hp = world._effective_max_hp()
	world.mp = world._effective_max_mp()
	for item: String in ["정령옥", "명예 코인"]: world.inventory[item] = 1000000

## Thousands of casts in one frame: their pictures would never leave.
func sweep() -> void:
	var nodes: Array = world.player.original_source_preview._overlay_nodes
	for node: Variant in nodes:
		if is_instance_valid(node): node.free()
	nodes.clear()
	# One picture per skill, point and frame.
	skills._hit_effect_key = ""
	skills._explosion_key = ""

func cast(name: String, manual: bool = true) -> bool:
	sweep()
	world.skill_global_cooldown = 0.0
	world.skill_cooldowns.erase(name)
	world.hud.message_label.text = ""
	var done: bool = world._cast_job_skill(str(catalog.record_for(name).id), manual)
	said = world.hud.message_label.text
	return done

func buff_value(buff: int, name: String) -> int:
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff):
		if int(link.get("MinSpellLevel", 0)) != 0 or int(link.get("CharacterLevel", 0)) != 0: continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name) == name: return int(bonus.Value)
	return 0

func sprite(spell: int, field: String = "EffectSpriteID") -> int: return int(SOURCE.row("SpellClass", spell).get(field, 0))

## Original sprites started while `act` runs.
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

# --- 네이쳐스 블레싱 --------------------------------------------------------------

func heal_of(name: String) -> int:
	world.hp = 1
	world.mp = 500
	check(cast(name), "%s casts: %s" % [name, said])
	return world.hp - 1

func water_life() -> void:
	arrange([NATURE, CURE, AQUA])
	var least: int = read_value(77891, "SpellDamageBase") + read_value(77891, "SpellDamageDiceNumber")
	var most: int = least + read_value(77891, "SpellDamageDiceNumber") * (read_value(77891, "SpellDamageDiceSpotCount") - 1)
	var scale: float = 1.0 + buff_value(64652, "HPHealIncreasePercent") / 1000000.0
	check(read_value(342, "SpellClassID") == 77891 and read_value(44942, "BuffClassID") == 64652 and SOURCE.row("BuffClass", 64652).IsEraseOnHealed == true and scale == 2.0, "342 -> 77891 and 44942 -> 64652, +100 %, erased when healed")
	var started: int = 0
	var plain: Array = []
	var doubled: Array = []
	for i: int in 200:
		var under: bool = world.active_skill_buffs.has(NATURE)
		var healed: int = heal_of(NATURE)
		(doubled if under else plain).append(healed)
		started += int(world.active_skill_buffs.has(NATURE))
	near(started, 200, read_value(44942, "SpellHitProbabilityBase") / 1000000.0, "water life")
	evidence["nature heal"] = [plain.min(), plain.max(), doubled.min(), doubled.max()]
	check(plain.min() >= least and plain.max() <= most, "%d to %d without it: %s" % [least, most, evidence["nature heal"]])
	check(doubled.min() >= least * scale and doubled.max() <= most * scale, "twice under it")
	var shown: Array = []
	give_water_life(shown)
	var buff: Dictionary = world.active_skill_buffs[NATURE]
	check(is_equal_approx(float(buff.remaining), read_value(44942, "SpellBuffDuration")), "for 64 s: %s" % buff.remaining)
	check(shown.has(sprite(44942)) and sprite(44942) > 0, "its picture %d: %s" % [sprite(44942), shown])
	# Not a healing spell: a proc's own HP, a regeneration.
	skills.heal({"id":"x", "mode":"proc"}, 10)
	check(world.active_skill_buffs.has(NATURE), "a proc's HP is no healing spell")
	# Nor one that worn equipment sets off, though its record is a healing spell.
	world.hp = 1
	skills.heal({"id":"x", "mode":"heal"}, 10)
	world._use_potion()
	check(world.active_skill_buffs.has(NATURE), "nor equipment's or a potion's")
	# Another job has no 네이쳐스 블레싱.
	var kept: Dictionary = world.active_skill_buffs.duplicate(true)
	world.job_class = "마법사"
	world._prune_active_skill_buffs_for_current_job()
	world.job_class = "요정"
	check(not world.active_skill_buffs.has(NATURE), "a change of job ends it")
	world.active_skill_buffs = kept
	# Kept over a save, a reload and a change of map; gone after its time.
	world._save_game(true)
	world.active_skill_buffs.clear()
	world._load_game(false)
	check(world.active_skill_buffs.has(NATURE) and heal_of(NATURE) >= least * scale, "a reload keeps it")
	give_water_life()
	skills.clear()
	check(world.active_skill_buffs.has(NATURE), "a change of map keeps it")
	world._tick_skill_buffs(read_value(44942, "SpellBuffDuration") + 0.1)
	check(not world.active_skill_buffs.has(NATURE), "it runs out")
	give_water_life()
	world.hp = 0
	skills.clear()
	check(not world.active_skill_buffs.has(NATURE), "death ends it (no IsImmuneToDead)")
	# Another healing spell takes it too.
	arrange([NATURE, CURE, AQUA])
	var bare: int = heal_of(CURE)
	give_water_life()
	check(heal_of(CURE) == bare * 2 and not world.active_skill_buffs.has(NATURE), "엘리멘탈 큐어 under it heals twice and ends it: %d" % bare)
	bare = int((world._ranged_normal_damage_stat() + 1) * read_value(77881, "HPRestorationByWeaponPercent") / 1000000.0)
	give_water_life()
	check(heal_of(AQUA) >= bare * 2 and not world.active_skill_buffs.has(NATURE), "아쿠아 애로우 too: %d" % bare)
	var text: String = str(catalog.resolve(catalog.record_for(NATURE)).runtime_desc)
	check(text.contains("%d~%d" % [least, most]) and text.count("%d%%" % (read_value(44942, "SpellHitProbabilityBase") / 10000)) == 1 and text.contains("%d초" % read_value(44942, "SpellBuffDuration")), "its text names both: " + text)
	# Refusals keep it and cost nothing.
	give_water_life()
	world.hp = world._effective_max_hp()
	var mp: int = world.mp
	check(not cast(NATURE) and not said.is_empty() and world.mp == mp and world.active_skill_buffs.has(NATURE), "full HP: " + said)
	world.hp = 10
	world.inventory["정령옥"] = 4
	check(not cast(NATURE) and not said.is_empty() and world.mp == mp, "four 정령옥: " + said)

func give_water_life(shown: Array = []) -> void:
	for i: int in 200:
		world.hp = 1
		world.mp = 500
		shown.assign(pictures(cast.bind(NATURE)))
		if world.active_skill_buffs.has(NATURE): return
	check(false, "워터 라이프 starts")

# --- 엘리멘탈 큐어 ----------------------------------------------------------------

## What a cast of this original cost takes from this character (INT).
func cast_mp(raw: int) -> int: return world.STAT_EFFECTS523.skill_mp(world, {"mp":raw})

func suffer() -> void:
	world.player.stun_remaining = 9.0
	world.player.fear_remaining = 9.0
	world.player.hold_remaining = 9.0
	world.player.poison_remaining = 9.0

func suffering() -> Array:
	return [world.player.stun_remaining, world.player.fear_remaining, world.player.hold_remaining].map(func(left: float) -> bool: return left > 0.0)

func elemental_cure() -> void:
	arrange([CURE])
	var clears: Array = ROWS._bonus_rows(78101).filter(func(row: Dictionary) -> bool: return row.type == "SpellBuffGroup").map(func(row: Dictionary) -> int: return int(row.bonus.Value))
	check([4, 17, 1342, 1862].all(func(group: int) -> bool: return group in clears), "78101 ends stun 4, hold 17 and 1342, fear 1862: %s" % [clears])
	var limit: Dictionary = SOURCE.row("IntervalBonus", 1031)
	check(int(SOURCE.row("Bonus", int(limit.BonusID)).Value) == 78111 and int(limit.High) == 15, "HP 15 %% or less: %s" % limit)
	var full: int = world._effective_max_hp()
	var before: float = skills.stat("stunResistance")
	world.mp = 200
	world.hp = full / 2
	suffer()
	var coins: int = world.inventory["명예 코인"]
	var shown: Array = pictures(cast.bind(CURE))
	check(world.mp == 200 - cast_mp(50) + read_value(58022, "MPRestoration"), "MP +500: %d" % world.mp)
	check(skills.stat("stunResistance") - before == buff_value(64182, "SpecialResistance") / 10000.0 and float(world.active_skill_buffs[CURE].remaining) == float(read_value(58032, "SpellBuffDuration")), "stun resistance 10 %% for 5 s: %s" % [world.active_skill_buffs.get(CURE)])
	check(coins - int(world.inventory["명예 코인"]) == int(SOURCE.row("SpellClass", 58012).SpellMaterialItemAmount), "ten 명예 코인")
	check(suffering() == [true, true, true], "at half HP nothing is cleansed")
	check(shown.has(sprite(58022)) and not shown.has(sprite(78121)), "its picture %d: %s" % [sprite(58022), shown])
	check(is_equal_approx(float(world.skill_cooldowns[CURE]), float(SOURCE.row("SpellClass", 58012).CastDelay) / 1000.0), "reuse %s s" % world.skill_cooldowns[CURE])
	for setup: Array in [[full * 15 / 100, true], [full * 15 / 100 + full / 100 + 1, false]]:
		world.player.clear_status_effects()
		world.hp = setup[0]
		suffer()
		shown = pictures(cast.bind(CURE))
		check(suffering() == ([false, false, false] if setup[1] else [true, true, true]), "HP %d of %d: %s" % [setup[0], full, suffering()])
		check(shown.has(sprite(78121)) == setup[1], "페어리 퀸 %d: %s" % [sprite(78121), shown])
		check(world.player.poison_remaining > 0.0, "poison is not in its rows")
	# 엘리멘탈 마스터: BuffClass 55531 turns 58012 into 121572.
	arrange([CURE, MASTER])
	world.hp = full - 1
	suffer()
	shown = pictures(cast.bind(CURE))
	check(suffering() == [false, false, false] and shown.has(sprite(121582)), "always the 페어리 퀸 with 엘리멘탈 마스터: %s" % [shown])
	check(is_equal_approx(float(world.skill_cooldowns[CURE]), float(SOURCE.row("SpellClass", 121572).CastDelay) / 1000.0), "reuse %s s" % world.skill_cooldowns[CURE])
	world._save_game(true)
	world._load_game(false)
	check(world.skill_cooldowns.has(CURE) and float(world.skill_cooldowns[CURE]) > 590.0, "the reuse time is saved")
	# AUTO: at 65 % or less as before; a shortage says so.
	arrange([CURE])
	world.hp = int(full * 0.9)
	check(not skills.auto_wants(catalog.record_for(CURE)), "AUTO waits at 90 %")
	world.hp = int(full * 0.1)
	check(skills.auto_wants(catalog.record_for(CURE)) and cast(CURE, false), "AUTO casts it at 10 %")
	world.inventory["명예 코인"] = 9
	check(not cast(CURE) and not said.is_empty(), "nine 명예 코인: " + said)

# --- 아쿠아 애로우 ----------------------------------------------------------------

func aqua_arrow() -> void:
	arrange([AQUA])
	var share: float = read_value(77881, "HPRestorationByWeaponPercent") / 1000000.0
	var bonus: int = world._ranged_normal_damage_stat()
	var dice: int = ITEM_OPTIONS.weapon_size_damage(world._equipped_weapon_record(), false)
	var seen: Array = []
	for i: int in 60: seen.append(heal_of(AQUA))
	evidence["aqua"] = [seen.min(), seen.max(), bonus, dice]
	check(dice > 1 and seen.min() >= int((bonus + 1) * share) and seen.max() <= int((bonus + dice) * share) and seen.max() - seen.min() >= int(dice * share * 0.5), "30 %% of the bow's attack: %s" % [evidence.aqua])
	check(500 - world.mp == int(SOURCE.row("SpellClass", 77881).MPCost) and int(world.inventory["명예 코인"]) == 1000000 - 60, "MP 5 and one 명예 코인 each")
	check(int(SOURCE.row("SpellClass", 77881).CastDelay) == 0 and float(world.skill_cooldowns.get(AQUA, 0.0)) == 0.0 and is_equal_approx(world.skill_global_cooldown, 0.3), "no reuse time of its own")
	world.str_stat += 100
	world.dex_stat += 100
	arrange([AQUA])
	check(world._ranged_normal_damage_stat() > bonus and heal_of(AQUA) >= int((world._ranged_normal_damage_stat() + 1) * share), "a stronger bow heals more")
	world.str_stat -= 100
	world.dex_stat -= 100
	world.skill_global_cooldown = 0.0
	world.hp = int(world._effective_max_hp() * 0.5)
	world.quickslots = [{"kind":"skill", "id":str(catalog.record_for(AQUA).id), "skill_id":str(catalog.record_for(AQUA).id), "auto":true}]
	var half: int = world.hp
	world._run_auto_heal_quickslots()
	check(world.hp > half, "the AUTO quick slot at half HP")
	world.skill_global_cooldown = 0.0
	world.hp = int(world._effective_max_hp() * 0.8)
	check(not skills.auto_wants(catalog.record_for(AQUA)), "not at 80 %")
	world.hp = world._effective_max_hp()
	check(not cast(AQUA) and said == "HP가 가득 차 있습니다", "full HP: " + said)
	for type: String in ["한손검", "지팡이"]:
		arrange([AQUA], type)
		world.hp = 10
		var mp: int = world.mp
		check(read_value(77881, "WeaponType") == 3 and not cast(AQUA) and not said.is_empty() and world.hp == 10 and world.mp == mp and not skills.auto_wants(catalog.record_for(AQUA)), "%s: refused with words, nothing paid: %s" % [type, said])
	arrange([AQUA])
	world.hp = 10
	world.inventory["명예 코인"] = 0
	check(not cast(AQUA) and not said.is_empty() and world.hp == 10, "no 명예 코인: " + said)

# --- 오버 히트, 버닝 웨폰, 피닉스 ----------------------------------------------------

func overheat() -> void:
	var group: Array = PLAYER_SKILLS.weapon_group_types(read_value(64043, "WeaponGroup"))
	check(int(SOURCE.row("InvokeOption", 24132).AttackTypeID) == 1, "24132 is a melee attack's")
	for setup: Array in [["한손검", "melee"], ["단검", "melee"], ["창", "melee"], ["활", "ranged"], ["지팡이", "melee"]]:
		arrange([OVERHEAT], setup[0], "fire")
		var fits: bool = catalog.source_weapon_type_id() in group
		var target: TwilightMonster = spawn(Vector2(40, 0))
		for i: int in 400: attack(target, setup[1])
		var burns: bool = fired(str(catalog.record_for(OVERHEAT).id) + ":0") > 0
		check(burns == fits, "%s (original type %d) heats: %s" % [setup[0], catalog.source_weapon_type_id(), burns])
	arrange([OVERHEAT], "한손검", "fire")
	var struck: TwilightMonster = spawn(Vector2(40, 0))
	for i: int in 400:
		world.skill_cooldowns.clear()
		skills.trigger("on_hit", struck, {}, skills.attack_context("ranged", false, true))
	check(skills.elf_fire.heat_of(struck) == 0, "a ranged hit never does")

func shoot(name: String, target: TwilightMonster) -> Array:
	world.selected_monster = target
	return pictures(func() -> void:
		var before: int = target.hp
		for i: int in 40: # until one lands
			if target.hp < before or not check(cast(name), "%s casts: %s" % [name, said]): return
			preload("res://tests/combat_test_clock.gd").settle(world)
			# 피닉스 with a blade dashes first; its strokes come after.
			for step: int in 40: if skills.spell_move.busy() or skills.elf_fire.dancing(): skills.tick(0.05))

func burning_weapon() -> void:
	arrange(["버닝 웨폰"], "한손검", "fire")
	var ammo: Dictionary = {}
	for link: Dictionary in SOURCE.related("ItemBonus", "ItemClassID", read_value(120202, "AmmoClassID")):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		ammo[str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)] = int(bonus.Value)
	var row: Dictionary = skills._current_source_effect_row(catalog.record_for("버닝 웨폰"))
	check(int(row.get("EffectSpriteID", 0)) == int(ammo.AmmoEffectSpriteID) and int(row.get("EffectExplosionSpriteID", 0)) == int(ammo.AmmoExplosionSpriteID), "the thrown weapon of ammo 357172: %s" % ammo)
	check(skills.source_projectile_row({}, row) == row, "it flies, then bursts")
	var target: TwilightMonster = spawn(Vector2(200, 0))
	var before: int = target.hp
	var shown: Array = shoot("버닝 웨폰", target)
	evidence["burning weapon"] = [before - target.hp, shown]
	check(target.hp < before and shown.has(int(ammo.AmmoExplosionSpriteID)), "the burst on the target: %s" % [shown])

func phoenix() -> void:
	var effects: Dictionary = {}
	for part: String in ["BeginID", "EndID"]: effects[part] = int(SOURCE.row("SpellMoveEffect", int(SOURCE.row("SpellMoveEffectSet", 872)[part])).EffectSpriteID)
	check([effects.BeginID, effects.EndID] == [sprite(119732, "CasterEffectSpriteID"), sprite(119732)], "both forms name the same two pictures: %s" % effects)
	for type: String in ["활", "한손검"]:
		arrange(["피닉스"], type, "fire")
		var shown: Array = shoot("피닉스", spawn(Vector2(60, 0)))
		check(shown.has(int(effects.BeginID)) and shown.has(int(effects.EndID)), "%s: caster and target pictures %s" % [type, shown])

# --- 엘리멘탈 가디언 ---------------------------------------------------------------

func summon(names: Array = [], weapon_type: String = "활", school: String = "water") -> void:
	arrange([GUARDIAN] + names, weapon_type, school)
	world.mp = 3000
	check(cast(GUARDIAN) and skills.summons.active(), "the guardian comes: " + said)
	skills.summons.actor.age = 1.0

## One attack of the guardian on `target`; {kind, seconds waited}.
func guardian_turn(target: TwilightMonster) -> Dictionary:
	var summons = skills.summons
	sweep()
	summons.command("attack", target)
	var waited: float = 0.0
	while summons.pending_hit.is_empty() and waited < 5.0:
		skills.local_runtime.tick(0.05)
		summons.tick(0.05)
		waited += 0.05
	var chosen: Dictionary = summons.pending_hit.get("attack", {}).duplicate()
	while not summons.pending_hit.is_empty():
		skills.local_runtime.tick(0.05)
		summons.tick(0.05)
		waited += 0.05
	return {"kind":str(chosen.get("kind", "melee")), "waited":waited}

func npc_attacks(npc: int) -> Array: return SOURCE.related("NpcAttack", "NpcClassID", npc)

func guardian_attacks() -> void:
	var rule: Dictionary = load("res://scripts/skills/elf_original523.gd").data()[str(catalog.record_for(GUARDIAN).id)].guardian
	for form: Dictionary in rule.levels:
		var row: Dictionary = {}
		for companion: Dictionary in SOURCE.related("Companion", "NpcClassID", int(form.npc)): row = companion
		check(int(row.Level) == int(form.level) and int(row.CompanionGroupID) == read_value(44922, "SummonCompanion"), "NpcClass %d is the guardian of level %d" % [form.npc, form.level])
		var melee: Dictionary = {}
		for part: Dictionary in form.melee: melee[int(part.weight)] = int(part.base)
		for original: Dictionary in npc_attacks(int(form.npc)):
			match int(original.SpellID):
				0: check(melee.get(int(original.Prob)) == int(original.DiceBonus) and int(original.DiceCount) == 10 and int(original.DiceSpots) == 10 and int(original.Range) == int(rule.melee_cells), "its blow %s" % original)
				45442, 78041:
					var own: Dictionary = rule.ranged if int(original.SpellID) == 45442 else rule.spirit
					check([int(original.Prob), int(original.Range), int(original.FixedDelayTime)] == [int(own.weight), int(own.cells), roundi(float(own.reuse) * 1000.0)] and int(own.spell) == int(original.SpellID), "NpcAttack %d" % original.ID)
	summon()
	var own_record: Dictionary = catalog.resolve(catalog.record_for(GUARDIAN))
	check(float(own_record.radius) == sprite(45442, "TargetAreaRadius") * 48.0 and [rule.ranged.base, rule.ranged.dice, rule.ranged.sides].map(func(value: float) -> int: return int(value)) == [read_value(45442, "SpellDamageBase"), read_value(45442, "SpellDamageDiceNumber"), read_value(45442, "SpellDamageDiceSpotCount")], "45442: 23 + 10d10 in 2 cells")
	# From afar: only the area attack, every 1.8 s, whatever the SP.
	var target: TwilightMonster = spawn(Vector2(280, 0))
	var beside: TwilightMonster = spawn(Vector2(280, 70))
	var away: TwilightMonster = spawn(Vector2(280, 130))
	skills.summons.actor.global_position = world.player.global_position
	var amounts: Array = []
	var time: float = 0.0
	for i: int in 200:
		var before: Array = [target.hp, beside.hp, away.hp]
		var turn: Dictionary = guardian_turn(target)
		skills.summons.actor.global_position = world.player.global_position
		if turn.kind != "ranged": check(false, "only the area attack from afar: %s" % turn)
		time += float(turn.waited)
		amounts.append(before[0] - target.hp)
		if before[1] == beside.hp or before[2] != away.hp: check(false, "2 cells around the target")
	var shown: Array = pictures(guardian_turn.bind(target))
	evidence["guardian ranged"] = [amounts.min(), amounts.max(), amounts.reduce(func(sum: int, value: int) -> int: return sum + value) / 200.0, time / 200.0]
	check(amounts.min() >= 33 and amounts.max() <= 123 and absf(float(evidence["guardian ranged"][2]) - 78.0) < 5.0, "23 + 10d10: %s" % [evidence["guardian ranged"]])
	check(absf(time / 200.0 - 1.8) < 0.15, "every 1.8 s: %.2f" % (time / 200.0))
	check(shown.has(sprite(45442)), "its picture %d: %s" % [sprite(45442), shown.slice(0, 5)])
	# Beside the target it mostly strikes, once, by the level's row.
	for level: int in [80, 90]:
		world.level = level
		var form: Dictionary = rule.levels[0 if level == 80 else 2]
		var blows: Array = []
		var area: int = 0
		for i: int in 200:
			var before: int = target.hp
			var other: int = beside.hp
			skills.summons.actor.global_position = target.global_position + Vector2(-40, 0)
			if guardian_turn(target).kind == "ranged": area += 1
			else:
				blows.append(before - target.hp)
				if beside.hp != other: check(false, "a blow hits its target only")
		evidence["guardian melee %d" % level] = [blows.min(), blows.max(), blows.size(), area]
		check(area > 0 and area < 80 and blows.min() >= 10 + int(form.melee[0].base) and blows.max() <= 100 + int(form.melee[1].base), "level %d: %s" % [level, evidence["guardian melee %d" % level]])

func debuffed(target: TwilightMonster) -> bool:
	return target.hold_remaining > 0.0 or skills.status.debuffs.has(target.get_instance_id())

func guardian_spirit() -> void:
	for school: String in SPIRITS:
		var magic: Array = SPIRITS[school]
		check(read_value(magic[2], "RequiredOwnerSpellClassID") == magic[1] and read_value(magic[2], "RequiredOwnerMasterSpellGroupID") == magic[3], "%d needs %s of the chosen element" % [magic[2], magic[0]])
		for player: bool in [false, true]:
			summon([magic[0]], "활", school)
			var target: TwilightMonster = spawn(Vector2(200, 0))
			if player: target.set_meta("is_player_combatant", true)
			var landed: int = 0
			var held_for: Array = []
			var count: int = 100
			# The original weights are 500000 to 30 (and 100 up close): one other
			# attack now and then is the rule itself, two in 100 are not.
			var others: int = 0
			for i: int in count:
				skills.status.clear()
				target.hold_remaining = 0.0
				skills.local_runtime.cooldowns.clear()
				skills.summons.attack_clock = 0.0
				skills.summons.actor.global_position = world.player.global_position
				others += int(guardian_turn(target).kind != "spirit")
				landed += int(debuffed(target))
				if target.hold_remaining > 0.0: held_for.append(target.hold_remaining)
			check(others <= 1, "%s first while it is ready: %d other attacks of %d" % [magic[0], others, count])
			near(landed, count, read_value(78041, "SpellHitProbabilityBase") / 1000000.0, "guardian %s%s" % [magic[0], " on a player" if player else ""])
			if school == "earth": check(held_for.min() >= 1.9 and held_for.max() <= 4.0, "어스 그랩 2 to 4 s: %s to %s" % [held_for.min(), held_for.max()])
	# Every 8 s, the other attacks between.
	summon(["플레임 소드"], "활", "fire")
	var enemy: TwilightMonster = spawn(Vector2(200, 0))
	var kinds: Array = []
	var time: float = 0.0
	while time < 41.0:
		skills.summons.actor.global_position = world.player.global_position
		var turn: Dictionary = guardian_turn(enemy)
		kinds.append(turn.kind)
		time += float(turn.waited)
	check(kinds.count("spirit") in [5, 6] and kinds.count("ranged") > 14, "one magic each 8 s: %s" % [kinds])
	# Not learned, another element, or out of its 6 cells: never.
	for setup: Array in [[[], "fire", 200], [["플레임 소드"], "water", 200], [["플레임 소드"], "fire", 310]]:
		summon(setup[0], "활", setup[1])
		enemy = spawn(Vector2(setup[2], 0))
		for i: int in 5:
			skills.summons.actor.global_position = world.player.global_position
			check(guardian_turn(enemy).kind != "spirit", "no magic: %s" % [setup])

func guardian_stun() -> void:
	var base: float = read_value(119862, "SpellHitProbabilityBase") / 1000000.0
	var least: int = read_value(119862, "SpellDamageBase") + read_value(119862, "SpellDamageDiceNumber")
	var most: int = read_value(119862, "SpellDamageBase") + read_value(119862, "SpellDamageDiceNumber") * read_value(119862, "SpellDamageDiceSpotCount")
	summon([STUN])
	var target: TwilightMonster = spawn(Vector2(60, 0))
	var skill: Dictionary = catalog.resolve(catalog.record_for(STUN))
	var strike := func() -> int:
		sweep()
		target.stun_remaining = 0.0
		var before: int = target.hp
		skills.impact(skill.duplicate(true), target)
		return before - target.hp
	var stunned: int = 0
	var failed: int = 0
	var longest: Array = []
	var hurt: Array = []
	var alone: Array = []
	var struck := func() -> int: return int(skills.event_counts.get("approx_spell:" + str(catalog.record_for(GUARDIAN).id), 0))
	for i: int in 300:
		skills.local_runtime.cooldowns.clear()
		var damage: int = strike.call()
		if not skills.local_runtime.cooldowns.has("guardian:stun"): alone.append(damage)
		if skills.local_runtime.cooldowns.has("guardian:stun"):
			failed += 1
			hurt.append(damage)
			stunned += int(target.stun_remaining > 0.0)
			if target.stun_remaining > 0.0: longest.append(target.stun_remaining)
		elif target.stun_remaining <= 0.0: check(false, "a failed stun always calls the guardian")
	evidence["guardian stun"] = [failed, stunned, hurt.min(), hurt.max(), longest.min(), longest.max()]
	near(stunned, failed, base, "guardian stun lands")
	# The stun itself has the same 40 + 10d10 (45302): beside the guardian's when it fails, alone when it lands.
	var own: Array = [read_value(45302, "SpellDamageBase"), read_value(45302, "SpellDamageDiceNumber"), read_value(45302, "SpellDamageDiceSpotCount")]
	check(alone.size() > 100 and alone.min() >= own[0] + own[1] and alone.max() <= (own[0] + own[1] * own[2]) * 3, "a stun that lands hits once: %s to %s" % [alone.min(), alone.max()])
	check(hurt.min() >= least + own[0] + own[1] and hurt.max() <= (most + own[0] + own[1] * own[2]) * 3 and longest.min() >= read_value(119862, "SpellDebuffMinDuration") and longest.max() <= read_value(119862, "SpellDebuffMaxDuration"), "40 + 10d10 beside that of the stun itself, 2 to 6 s: %s" % [evidence["guardian stun"]])
	var shown: Array = []
	for i: int in 200:
		skills.local_runtime.cooldowns.clear()
		shown = pictures(strike)
		if skills.local_runtime.cooldowns.has("guardian:stun"): break
	check(shown.count(sprite(119862)) == 1 and shown.has(sprite(119862, "CasterEffectSpriteID")), "once on the target and at the guardian: %s" % [shown])
	check(is_equal_approx(float(skills.local_runtime.cooldowns["guardian:stun"]), float(SOURCE.row("SpellClass", 119862).CastDelay) / 1000.0), "every 10 s")
	var again: int = struck.call()
	for i: int in 50: strike.call()
	check(again > 0 and struck.call() == again, "not again before that")
	skills.summons.clear()
	skills.local_runtime.cooldowns.clear()
	for i: int in 50: strike.call()
	check(struck.call() == again and not skills.local_runtime.cooldowns.has("guardian:stun"), "nor without the guardian")

func guardian_life() -> void:
	arrange([GUARDIAN])
	var before: Array = [skills.stat("stunAccuracy"), skills.stat("referenceReductionIgnore")]
	summon()
	skills.summons.tick(0.01)
	var aura: Array = [skills.stat("stunAccuracy") - before[0], skills.stat("referenceReductionIgnore") - before[1]]
	check(aura == [buff_value(59582, "HitSpecialResistance") / 10000.0, float(buff_value(59582, "PierceDamageReduction"))], "the aura 59582: %s" % [aura])
	skills.summons.command("dismiss")
	check(skills.stat("stunAccuracy") == before[0] and not world.active_skill_buffs.has(GUARDIAN), "dismissed: no aura left")
	summon()
	skills.summons.tick(0.01)
	world._save_game(true)
	world._load_game(false)
	skills.summons.tick(0.01)
	check(skills.summons.active() and skills.stat("stunAccuracy") - before[0] == aura[0], "a reload brings both back")
	# A target that dies or leaves during the swing takes nothing.
	var target: TwilightMonster = spawn(Vector2(200, 0))
	skills.summons.actor.age = 1.0
	skills.summons.actor.global_position = world.player.global_position
	skills.summons.command("attack", target)
	for i: int in 60:
		if not skills.summons.pending_hit.is_empty(): break
		skills.summons.tick(0.05)
	check(not skills.summons.pending_hit.is_empty(), "a swing starts")
	var hp: int = target.hp
	target.life_id += 1
	skills.summons.tick(1.0)
	check(target.hp == hp, "another life of the target is not hit")
	# Another map: the guardian leaves with its aura and comes after the player
	# (summon_body523_main_test).
	skills.clear()
	check(not skills.summons.active() and skills.stat("stunAccuracy") == before[0], "gone from the old map")
	arrange([GUARDIAN])
	world.mp = cast_mp(600) - 1
	check(not cast(GUARDIAN) and not said.is_empty() and not skills.summons.active(), "MP 600: " + said)
	world.mp = 3000
	world.inventory["정령옥"] = 99
	check(not cast(GUARDIAN) and not said.is_empty() and world.mp == 3000, "정령옥 100: " + said)
	# The real death ends the guardian and 워터 라이프.
	summon([NATURE])
	give_water_life()
	world.hp = 0
	world._respawn_player("검증")
	check(world.death_recovery.blocked() and not skills.summons.active() and not world.active_skill_buffs.has(NATURE) and not world.active_skill_buffs.has(GUARDIAN), "dead: neither is left")
