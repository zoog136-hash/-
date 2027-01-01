extends "res://tests/original_proc_main_base.gd"
## 요정 패시브 "엘리멘탈 웨폰" on its original rows (SpellClass 77821 -> 120632
## with a bow, 120642 with a WeaponGroup 321 weapon; base spell level).
## The element enchanted on a weapon only adds its own damage.
## Before: 20% / 2 s / 20 extra damage, DG -5 and hit +5, all self-made.
const ID = "lmref_46c10825f5f82a80"
const NAME = "엘리멘탈 웨폰"
const BOW_BUFF: int = 73251
const MELEE_BUFF: int = 94722
const SCHOOLS = {"fire":3, "earth":4, "water":5, "wind":6}
const AMMO = preload("res://scripts/shop/source523_ammo.gd")
const FLIGHT = preload("res://scripts/animation/current523_ammo_flight.gd")
const CLOCK = preload("res://tests/combat_test_clock.gd")
const POSITIONS = preload("res://tests/active_source_test_positions.gd")
const TEXT = preload("res://scripts/skills/current_official_skills.gd")
var held: Dictionary = {}
var crit: float = 0.0
var ignore: Dictionary = {}
var arrow: Dictionary = {}

func job() -> String: return "요정"
func marker() -> String: return "ELEMENTAL_WEAPON"
func weapon() -> Dictionary: return held

func fixture(type: String) -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":type}

func arrange(type: String, learned: bool = true, school: String = "water", level: int = 80) -> TwilightMonster:
	held = fixture(type)
	catalog.schools["요정"] = school
	prepare([NAME] if learned else [], level)
	for name: String in world.inventory.keys():
		if world._is_ammo_record(world._find_catalog_item_record(name)): world.inventory.erase(name)
	world.inventory.erase("화살")
	world.equipped_ammo = ""
	world.ammo_unequipped = false
	world.auto_attack_timer = 0.0
	world.str_stat = 150
	world.dex_stat = 150
	return spawn(Vector2(40, 0))

func cases() -> void:
	var place: Vector2 = POSITIONS.combat(world, [Vector2(40, 0)], 25)
	if check(place.is_finite(), "a place outside the towns"): world.player.global_position = place
	original_values()
	element_damage()
	once_per_attack()
	# The rest is measured without the added element damage.
	element_flat(0)
	elements()
	enchanted_weapon()
	combination_element()
	elemental_critical()
	reduction_ignore()
	element_flat(15)
	nothing_without()
	arrows()
	swings()
	arrow_skills()
	full_bag()
	window_rows()
	own_arrow_bow()
	no_old_effect()
	save_and_reload()

func buff_values(buff: int) -> Dictionary:
	var result: Dictionary = {}
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff):
		if int(link.get("MinSpellLevel", 0)) != 0: continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		result[str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)] = int(bonus.Value)
	return result

func original_values() -> void:
	var spells: Array = ROWS._bonus_rows(77821).filter(func(row: Dictionary) -> bool: return row.type == "SpellClassID").map(func(row: Dictionary) -> int: return int(row.bonus.Value))
	check(spells.has(120632) and spells.has(120642) and read_value(120632, "BuffClassID") == BOW_BUFF and read_value(120642, "BuffClassID") == MELEE_BUFF, "77821 gives the bow and the melee spell")
	var bow: Dictionary = buff_values(BOW_BUFF)
	var melee: Dictionary = buff_values(MELEE_BUFF)
	crit = float(bow.ElementalCriticalProbability) / 10000.0
	ignore = {"ranged":float(bow.IgnoreRangeDamageReductionPercent) / 10000.0, "melee":float(melee.IgnoreMeleeDamageReductionPercent) / 10000.0}
	check(bow.ElementalCriticalProbability == melee.ElementalCriticalProbability, "one critical chance")
	arrow = {"item_class_id":int(bow.ShotWithoutArrowByBuff)}
	for link: Dictionary in SOURCE.related("ItemBonus", "ItemClassID", int(arrow.item_class_id)):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		arrow[str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)] = int(bonus.Value)
	var record: Dictionary = catalog.record_for(ID)
	if not check(record.get("weapon_effects") is Array and record.weapon_effects.size() == 2, "the record holds the original parts"): return
	var parts: Array = record.weapon_effects
	var types: Array = SOURCE.related("WeaponTypeForWeaponGroup", "WeaponGroupID", int(melee.WeaponGroup)).map(func(row: Dictionary) -> int: return int(row.WeaponTypeID))
	types.sort()
	check(parts[0].weapon_types.map(func(id: float) -> int: return int(id)) == [int(bow.WeaponType)] and parts[1].weapon_types.map(func(id: float) -> int: return int(id)) == types, "weapon types %s" % [types])
	check([parts[0].element_crit_pct, parts[1].element_crit_pct, parts[0].ranged_reduction_ignore_pct, parts[1].melee_reduction_ignore_pct].map(func(value: float) -> float: return float(value)) == [crit, crit, ignore.ranged, ignore.melee], "percentages")
	check([int(parts[0].arrow.item_class_id), int(parts[0].arrow.small_damage), int(parts[0].arrow.large_damage)] == [int(arrow.item_class_id), int(arrow.WeaponSmallDamage), int(arrow.WeaponLargeDamage)], "무형 화살 %s" % [arrow])
	var text: String = str(record.desc)
	for part: String in ["%d%%" % int(crit), "%d%%" % int(ignore.ranged), "선택한 속성", "무형 화살", "속성 대미지 15", "더해진 속성 대미지에만"]: check(text.contains(part), "the description names " + part)
	check(not text.contains("속성의 공격이 됩니다"), "and no longer says that the whole attack is of the school")
	check(TEXT.runtime_text(record).contains("원본 523 수치 · 일부 추정") and not TEXT.runtime_text(record).contains("원작 수치 아님"), "and not self-made numbers")
	evidence["original"] = {"crit":crit, "ignore":ignore, "arrow":arrow, "types":types}

## HP lost to `count` landed normal attacks with fixed rolls.
func hits(target: TwilightMonster, kind: String, resistance: Dictionary = {}, count: int = 60) -> Array:
	target.element_resistance = resistance
	var result: Array = []
	for index: int in count:
		world.rng.seed = 4000 + index
		world.skill_cooldowns.clear()
		var before: int = target.hp
		world._resolve_normal_attack(target, kind, -2, {}, 0)
		result.append(before - target.hp)
	return result

func element_flat(value: int) -> void:
	catalog.by_id[ID]["element_flat"] = value
	skills.local_runtime._elemental_weapon_key = []

## "선택한 속성 대미지 증가": 15 (InvokeOption type 34), through the
## equipment's own element path: resisted by that element, at least 1, and the
## elemental critical doubles it. Arrows and the weapon do not change it.
func element_damage() -> void:
	check(int(catalog.record_for(ID).get("element_flat", 0)) == 15, "the record holds 15")
	var schools: Array = ["", "fire", "water", "wind", "earth"]
	for option: int in [12971, 12981, 12991, 13001, 24312, 24322, 24332, 24342]:
		var row: Dictionary = SOURCE.row("InvokeOption", option)
		var school: String = schools[int(row.Param1)]
		check(int(row.InvokeOptionTypeID) == 34 and int(row.Param2) == 15 and row.BySpellAttack == false, "InvokeOption %d: 15, normal attacks only" % option)
		if int(row.Param3) > 0: check(int(catalog.record_for(ID).weapon_effects[0].arrow.element_sprites[school]) == int(row.Param3), "InvokeOption %d: arrow of %s" % [option, school])
		else: check(str(SOURCE.row("SpriteGroup", int(row.AttackerEffectSpriteGroupID)).Name) == "Elf_ElementalWeapon_" + school.capitalize(), "InvokeOption %d is this skill's %s" % [option, school])
	for setup: Array in [["활", "ranged", false], ["활", "ranged", true], ["한손검", "melee", false]]:
		for school: String in SCHOOLS:
			var target: TwilightMonster = arrange(setup[0], true, school)
			if setup[2]:
				world.inventory["화살"] = 100
				world.equipped_ammo = "화살"
			var worst: Dictionary = {}
			for other: String in SCHOOLS: worst[other] = 0 if other == school else 85
			for given: Array in [[0, 15], [50, 8], [85, 2], [100, 2], [500, 2], [-50, 23], [-500, 27]]:
				worst[school] = given[0]
				target.element_resistance = worst
				var seen: Dictionary = {}
				for index: int in 60:
					target.hp = target.max_hp
					world.skill_cooldowns.clear()
					world._deal_successful_player_hit(target, 1, false, setup[1], true, false, {}, true)
					seen[target.max_hp - target.hp - 1] = true
				var values: Array = seen.keys()
				values.sort()
				check(values == [given[1], given[1] * 2], "%s %s, resistance %d: %s" % [setup, school, given[0], values])
	# A new character is 물 until another school is chosen; no state is without one.
	arrange("활")
	catalog.schools.erase("요정")
	skills.local_runtime._elemental_weapon_key = []
	check(world._elemental_weapon().element == "water", "nothing stored counts as 물")
	catalog.schools["요정"] = "water"

## The 15 is an option of normal attacks: not on a skill's hit, the extra strike
## or a proc, and once for a repeat that stands for a normal attack.
func once_per_attack() -> void:
	var target: TwilightMonster = arrange("활")
	crit_off(true)
	var strike := func(by_spell: bool, ordinary: bool) -> int:
		return lost([target], func() -> void: world._deal_successful_player_hit(target, 1, false, "ranged", true, by_spell, {}, ordinary))[0]
	check([strike.call(false, true), strike.call(true, false), strike.call(false, false)] == [16, 1, 1], "a normal attack 15 more, a skill hit and an extra strike none")
	skills.proc_depth += 1
	check(strike.call(true, false) == 1, "a proc none")
	skills.proc_depth -= 1
	for landed: int in 4:
		# The first flights miss, the others land.
		var state: Dictionary = {"fired":false, "kind":"ranged", "scales":{}}
		var dealt: Array = []
		for flight: int in 3:
			if flight < landed: continue
			skills._repeat_attack = state
			dealt.append(strike.call(true, false))
			skills._repeat_landed({"attack_type":"ranged"}, target)
			skills._repeat_attack = {}
		check(dealt == [16, 1, 1].slice(0, 3 - landed), "a repeat with %d hits adds it once: %s" % [3 - landed, dealt])
	crit_off(false)

func crit_off(off: bool) -> void:
	for part: Dictionary in catalog.by_id[ID].weapon_effects: part["element_crit_pct"] = 0 if off else 20
	skills.local_runtime._elemental_weapon_key = []

## 속성 강화 of the worn weapon ("속성 대미지 +1" a stage): the target's resistance
## meets those points only. Before, one stage turned the whole hit into that
## element: 트리플 애로우 did 15% on a monster with FireResistance 100%.
func enchanted_weapon() -> void:
	var rules: Script = preload("res://scripts/elemental_rules.gd")
	for setup: Array in [["활", "ranged"], ["한손검", "melee"]]:
		var target: TwilightMonster = arrange(setup[0], false)
		var skill: Dictionary = {"id":"검증", "name":"검증", "items":{}, "attack_type":setup[1], "source523_weapon_attack":true, "proc523":true}
		var shots: Callable = func(resistance: Dictionary) -> Array:
			target.element_resistance = resistance
			world.rng.seed = 77
			return range(40).map(func(_index: int) -> int: return int(skills._roll_skill_damage(skill, target).amount))
		var plain: Array = hits(target, setup[1])
		var bare: Array = shots.call({})
		held["instance_id"] = "검증 속성"
		for school: String in SCHOOLS:
			for stage: int in [1, 3, 5]:
				world.item_instances["검증 속성"] = {"name":held.name, "level":0, "element":school, "element_level":stage}
				for percent: int in [0, 50, 100, -50]:
					var added: int = rules.damage_after_resistance(stage, percent)
					var label: String = "%s %s %d, resistance %d%%: +%d and no more" % [setup[0], school, stage, percent, added]
					var seen: Array = hits(target, setup[1], {school:percent}, 12)
					# A missed shot stays a miss.
					var wanted: Array = plain.slice(0, 12).map(func(value: int) -> int: return value + added if value > 0 else 0)
					check(seen == wanted, "normal attack, %s: %s / %s" % [label, seen, wanted])
					check(shots.call({school:percent}) == bare.map(func(value: int) -> int: return value + added), "weapon skill, " + label)
		world.item_instances["검증 속성"] = {"name":held.name, "level":0, "element":"fire", "element_level":3}
		# 속성 관통 and an element's percent still reach the added points.
		held["equipment523_element_pierce_fire"] = 50.0
		held["element_bonus_fire"] = 100.0
		world._invalidate_equipment_static()
		check(shots.call({"fire":50}) == bare.map(func(value: int) -> int: return value + 6), setup[0] + ": pierce and percent work on the three points")
		world.item_instances.erase("검증 속성")

## The weapon's damage is no element, whatever the chosen school or the weapon's
## own word says: the resistance meets the added 15 alone. Before, the whole
## normal attack was of the school and a resistance of 50% halved it.
func elements() -> void:
	var rules: Script = preload("res://scripts/elemental_rules.gd")
	crit_off(true)
	for setup: Array in [["활", "ranged"], ["한손검", "melee"]]:
		var target: TwilightMonster = arrange(setup[0], false)
		var plain: Array = hits(target, setup[1])
		check(plain.max() > 0 and hits(target, setup[1], {"fire":60, "water":60, "wind":60, "earth":60}) == plain, "%s: no element unlearned" % setup[0])
		for school: String in SCHOOLS:
			for flat: int in [0, 15]:
				element_flat(flat)
				target = arrange(setup[0], true, school)
				check(world.spell_group_conversion.current_group() == SCHOOLS[school], "chosen school " + school)
				for percent: int in [0, 50, 100, -50]:
					var added: int = rules.damage_after_resistance(flat, percent) if flat > 0 else 0
					var wanted: Array = plain.map(func(value: int) -> int: return value + added if value > 0 else 0)
					check(hits(target, setup[1], {school:percent}) == wanted, "%s %s: %d%% resistance of its own element: +%d and no more" % [setup[0], school, percent, added])
				var whole: Array = plain.map(func(value: int) -> int: return value + flat if value > 0 else 0)
				var others: Dictionary = {}
				for other: String in SCHOOLS:
					if other != school: others[other] = 70
				check(hits(target, setup[1], others) == whole, "%s %s: the other three do not matter" % [setup[0], school])
				# An old record's own element word changes nothing either.
				world.equipped_items.weapon["element"] = "fire" if school != "fire" else "wind"
				check(hits(target, setup[1], others) == whole, "%s %s: nor the weapon's own word" % [setup[0], school])
		element_flat(15)
		# The school changes on the worn weapon, within one frame.
		target = arrange(setup[0], true, "water")
		var water: Array = hits(target, setup[1], {"water":50})
		var free: Array = hits(target, setup[1])
		catalog.schools["요정"] = "wind"
		check(water != free and hits(target, setup[1], {"water":50}) == free and hits(target, setup[1], {"wind":50}) == water, setup[0] + ": changed to wind")
		element_flat(0)
	crit_off(false)
	# Another strike of the same hit is not resisted at all.
	var again: TwilightMonster = arrange("한손검", true, "water")
	again.element_resistance = {"water":50}
	world.equipped_items.weapon["element"] = "water"
	world.active_skill_buffs["검증"] = {"double_chance":1.0, "double_multiplier":1.0}
	world.skills_db.append({"name":"검증"})
	for learned: bool in [true, false]:
		if not learned: catalog.learned.erase(ID)
		var extra: int = lost([again], world._try_extra_weapon_hit.bind(again, 100, "melee"))[0]
		check(extra == 100, "the extra strike of a hit is not resisted: %d" % extra)
	world.skills_db.pop_back()
	world.active_skill_buffs.clear()

## 조합 583 / 593 / 603 / 613 (ElementalDamage 1 of 불 / 물 / 바람 / 땅): each hit
## gets it once whatever its own element, and resists it by that element. Before,
## only a hit of the same element had it.
func combination_element() -> void:
	var rules: Script = preload("res://scripts/elemental_rules.gd")
	var runtime: Object = world.combinations
	var held_state: Array = [runtime._active, runtime._record, runtime._dirty]
	var target: TwilightMonster = arrange("활", false)
	held["instance_id"] = "검증 조합"
	var spell: Dictionary = {"id":"검증", "name":"검증", "items":{}, "attack_type":"magic", "mode":"attack", "power":40, "element":"fire"}
	var shot: Dictionary = {"id":"검증", "name":"검증", "items":{}, "attack_type":"ranged", "source523_weapon_attack":true, "proc523":true}
	var cast: Callable = func(skill: Dictionary) -> Array:
		return range(12).map(func(index: int) -> int:
			world.rng.seed = 900 + index
			world.skill_cooldowns.clear()
			return lost([target], func() -> void: skills.deal_damage(skill.duplicate(true), target))[0])
	var combos: Dictionary = {"fire":583, "water":593, "wind":603, "earth":613}
	for school: String in combos:
		var effect: Dictionary = {}
		for row: Dictionary in runtime.rows[combos[school]].effects:
			if row.type == "ElementalDamage": effect = row
		check(int(effect.get("value", 0)) == 1 and preload("res://scripts/combinations/effects.gd").ELEMENTS[int(effect.target)] == school, "combination %d: 1 of %s" % [combos[school], school])
		for stage: int in [0, 3]:
			world.item_instances["검증 조합"] = {"name":held.name, "level":0, "element":school, "element_level":stage}
			for given: Array in [[1, 0], [20, 0], [20, 50], [20, 100], [20, -50]]:
				var seen: Array = []
				for on: bool in [false, true]:
					var more: Dictionary = effect.duplicate()
					more["value"] = given[0]
					runtime._active = {"id":combos[school], "effects":[more]} if on else {}
					runtime._record = {"_combination_bonus":true} if on else {}
					runtime._dirty = false
					var resistance: Dictionary = {school:given[1]}
					seen.append([hits(target, "ranged", resistance, 12), cast.call(shot), cast.call(spell)])
				var added: int = rules.damage_after_resistance(given[0], given[1])
				for kind: int in 3:
					var wanted: Array = seen[0][kind].map(func(value: int) -> int: return value + added if value > 0 else 0)
					check(seen[0][kind].max() > 0 and seen[1][kind] == wanted, "combination %s %d, enchant %d, resistance %d: %s has +%d once: %s / %s" % [school, given[0], stage, given[1], ["a normal attack", "a weapon skill", "a fire spell"][kind], added, seen[1][kind], wanted])
	world.item_instances.erase("검증 조합")
	runtime._active = held_state[0]
	runtime._record = held_state[1]
	runtime._dirty = held_state[2]

func elemental_critical() -> void:
	const FLAT: int = 100000
	for setup: Array in [["활", "ranged", 0.0], ["한손검", "melee", 0.0], ["활", "ranged", 10.0], ["한손검", "melee", 10.0], ["활", "ranged", -1.0]]:
		var learned: bool = setup[2] >= 0.0
		var target: TwilightMonster = arrange(setup[0], learned)
		world.equipped_items.weapon["equipment523_element_flat_fire"] = FLAT
		if setup[2] > 0.0: world.equipped_items.weapon["equipment523_element_crit_pct"] = setup[2]
		world._invalidate_equipment_static()
		const COUNT: int = 3000
		var doubled: int = 0
		for index: int in COUNT:
			target.hp = target.max_hp
			world.skill_cooldowns.clear()
			world._deal_successful_player_hit(target, 1, false, setup[1], true, false, {}, true)
			var dealt: int = target.max_hp - target.hp
			doubled += int(dealt >= FLAT * 2)
		var chance: float = (crit + maxf(0.0, setup[2])) / 100.0 if learned else 0.0
		evidence["crit %s %s" % [setup[0], setup[2]]] = doubled
		check(absf(doubled - COUNT * chance) <= 5.0 * sqrt(COUNT * chance), "%s: elemental critical %.0f%%, worn %s: %d of %d" % [setup[0], chance * 100, setup[2], doubled, COUNT])

func reduction_ignore() -> void:
	for setup: Array in [["활", "ranged", "melee"], ["한손검", "melee", "ranged"]]:
		var kind: String = setup[1]
		var target: TwilightMonster = arrange(setup[0], false)
		var seen: Dictionary = {}
		for learned: bool in [false, true]:
			if learned: catalog.learned[ID] = 1
			for percent: int in [40, 4]:
				skills.status.set_modifiers(target, "fixture", 600, {"source_%s_reduction_pct" % kind:percent, "source_%s_reduction_pct" % setup[2]:percent})
				seen[[learned, percent]] = [skills.target_damage(1000, target, kind), skills.target_damage(1000, target, setup[2]), hits(target, kind).reduce(func(sum: int, value: int) -> int: return sum + value, 0)]
				skills.status.remove_modifiers(target, "fixture")
		check(seen[[false, 40]][0] == 600 and seen[[true, 40]][0] == 600 + int(ignore[kind] * 10), "%s: %s" % [setup[0], seen])
		check(seen[[true, 40]][1] == 600, setup[0] + ": not the other attack kind")
		check(seen[[true, 4]][0] == 1000, setup[0] + ": never below no reduction")
		check(absf(float(seen[[true, 40]][2]) / float(seen[[false, 40]][2]) - (60.0 + ignore[kind]) / 60.0) < 0.01, setup[0] + ": in real attacks")

func nothing_without() -> void:
	var off: Array = [["활", "ranged", false, 90], ["활", "ranged", true, 79], ["한손검", "melee", true, 79]]
	for type: String in ["지팡이", "양손검", "이도류", "크로우"]: off.append([type, "melee", true, 90])
	for setup: Array in off:
		var target: TwilightMonster = arrange(setup[0], setup[2], "water", setup[3])
		var with_it: Array = hits(target, setup[1], {"water":80})
		catalog.learned.erase(ID)
		check(hits(target, setup[1], {"water":80}) == with_it and hits(target, setup[1]) == with_it, "%s: no element" % [setup])
		if setup[2]: catalog.learned[ID] = 1
		check(world._elemental_weapon().is_empty() and world._damage_reduction_ignore_percent(setup[1]) == 0.0 and not world._shoots_invisible_arrow(), "%s: nothing" % [setup])
	for type: String in ["한손검", "단검", "도끼", "창", "활"]:
		arrange(type)
		check(not world._elemental_weapon().is_empty(), type + " has it")
	arrange("활")
	world.job_class = "총사"
	check(world._elemental_weapon().is_empty(), "another class")
	world.job_class = "요정"

## One real normal attack: ammunition, motion, flight and hit.
func shoot(target: TwilightMonster) -> int:
	world._clear_combat_actions()
	world.auto_attack_timer = 0.0
	world.selected_monster = target
	var before: int = target.hp
	for index: int in 20:
		world.auto_attack_timer = 0.0
		world._attack()
		CLOCK.settle(world)
		if target.hp < before: break
	return before - target.hp

func arrows() -> void:
	var target: TwilightMonster = arrange("활", false)
	check(shoot(target) == 0 and world._current_ammo_name() == "화살", "no arrows, not learned: no shot")
	target = arrange("활")
	check(shoot(target) > 0 and world._current_ammo_name() == "" and world.equipped_ammo.is_empty(), "no arrows: 무형 화살")
	check(world._auto_offense_ready(target), "and AUTO attacks")
	for size: String in ["small", "large"]:
		target.set_meta("size_class", size)
		var seen: Dictionary = {}
		for index: int in 600: seen[world._roll_source_ammo_damage(target)] = true
		var limit: int = int(arrow.WeaponSmallDamage if size == "small" else arrow.WeaponLargeDamage)
		check(seen.size() == limit and seen.keys().min() == 1 and seen.keys().max() == limit, "%s target: 1 to %d" % [size, limit])
	# Real arrows go first while they are worn; the last one is not paid twice.
	var name: String = str(AMMO._items()["337"].name)
	target = arrange("활")
	world.inventory[name] = 2
	check(world._current_ammo_name() == "", "carried but not worn arrows are not shot")
	world.equipped_ammo = name
	var bonus: int = 0
	for left: int in [1, 0]:
		var bag: int = int(world.inventory[name])
		check(world._current_ammo_name() == name, "the worn arrow is chosen")
		var fired_ammo: Dictionary = AMMO.selected(world, world._weapon_ammo_family())
		check(world._consume_weapon_ammo() and int(world.inventory[name]) == bag - 1, "%d left" % left)
		bonus = world._roll_source_ammo_damage(target, not fired_ammo.is_empty())
		check(bonus == 0 and not fired_ammo.is_empty(), "the real arrow's damage only")
	check(world._current_ammo_name() == "" and AMMO.selected(world, world._weapon_ammo_family()).is_empty() and shoot(target) > 0 and int(world.inventory[name]) == 0, "then 무형 화살")
	world.inventory["화살"] = 5
	world.equipped_ammo = ""
	check(world._current_ammo_name() == "" and shoot(target) > 0 and world.equipped_ammo.is_empty() and int(world.inventory["화살"]) == 5, "carried 화살 is not put on by itself")
	catalog.learned.erase(ID)
	check(world._current_ammo_name() == "화살" and shoot(target) > 0 and world.equipped_ammo == "화살" and int(world.inventory["화살"]) < 5, "not learned: it still is")
	catalog.learned[ID] = 1
	world.inventory["화살"] = 5
	check(world._current_ammo_name() == "화살" and shoot(target) > 0 and int(world.inventory["화살"]) < 5, "and worn arrows go first")
	# Its own picture.
	target = arrange("활")
	var record: Dictionary = native_bow(false)
	if not check(not record.is_empty(), "an original bow"): return
	world.equipped_items.weapon = record
	world._invalidate_equipment_static()
	var options: Dictionary = FLIGHT.options(world, world.player.combat_projectile_origin(), target)
	var flight: Dictionary = FLIGHT.last_status.get("flight", {})
	evidence["flight"] = flight
	var own: Dictionary = catalog.record_for(ID).weapon_effects[0].arrow.element_sprites
	var bank: Dictionary = preload("res://scripts/resources/current523_source_bank.gd").options().options
	original_domains()
	for school: String in SCHOOLS:
		catalog.schools["요정"] = school
		options = FLIGHT.options(world, world.player.combat_projectile_origin(), target)
		flight = FLIGHT.last_status.get("flight", {}).duplicate()
		evidence["flight " + school] = [flight.get("sprite_id"), flight.get("reason", "")]
		var installed: bool = FLIGHT.SELECT._action(bank, int(own[school]), 0).get("ok", false)
		check(int(flight.get("sprite_id", 0)) == int(own[school] if installed else arrow.AmmoEffectSpriteID) and flight.get("ok", false) and not options.is_empty(), "%s flies as %s (installed %s)" % [school, flight.get("sprite_id"), installed])
	catalog.schools["요정"] = "water"
	skills.local_runtime._elemental_weapon_key = []
	world._elemental_weapon()["element"] = ""
	FLIGHT.options(world, world.player.combat_projectile_origin(), target)
	check(int(FLIGHT.last_status.flight.get("sprite_id", 0)) == int(arrow.AmmoEffectSpriteID), "no picture for the school: sprite %d" % arrow.AmmoEffectSpriteID)
	catalog.learned.erase(ID)
	FLIGHT.options(world, world.player.combat_projectile_origin(), target)
	check(int(FLIGHT.last_status.flight.get("sprite_id", 0)) != int(arrow.AmmoEffectSpriteID), "only while learned")

func native_bow(own_arrow: bool) -> Dictionary:
	for row: Dictionary in world.catalog_db["아이템"]:
		if row.get("source_m_native_item") != true or int(row.get("source_weapon_type_id", 0)) != 3 or not world._weapon_allowed_for_job(row, "요정"): continue
		var category: int = preload("res://scripts/loot/patch523_ammo.gd").weapon_category(row)
		if (category == 0) == own_arrow: return row.duplicate(true)
	return {}

## The cut of the chosen school at the player for each landed normal melee
## attack: the two mirrored pictures of its original group in turn.
func swings() -> void:
	var pictures: Script = preload("res://scripts/animation/event_pictures523.gd")
	var preview: Node2D = world.player.original_source_preview
	for school: String in SCHOOLS:
		var target: TwilightMonster = arrange("한손검", true, school)
		var group: Dictionary = SOURCE.rows("SpriteGroup").filter(func(row: Dictionary) -> bool: return row.Name == "Elf_ElementalWeapon_" + school.capitalize())[0]
		var own: Array = SOURCE.related("SpriteGroupData", "SpriteGroupID", int(group.ID)).map(func(row: Dictionary) -> int: return int(row.SpriteID))
		check(own.size() == 2 and pictures.swing_rows(school).map(func(row: Dictionary) -> int: return int(row.SpriteID)) == own, "%s: the pictures of its group %s" % [school, own])
		skills.local_runtime._swings = 0
		var shown: Array = []
		var facings: Dictionary = {}
		for index: int in 4:
			target.global_position = world.player.global_position + [Vector2(40, 0), Vector2(-40, 0)][int(index / 2.0)]
			var before: Array = preview._overlay_nodes.duplicate()
			world._resolve_normal_attack(target, "melee", -2, {}, 0)
			for node: Variant in preview._overlay_nodes:
				if is_instance_valid(node) and not before.has(node) and own.has(int(node._record.get("source_sprite_id", 0))):
					shown.append(int(node._record.source_sprite_id))
					facings[int(node._overlay_facing)] = true
					check(node.global_position == world.player.global_position, "at the attacker")
		var landed: int = skills.local_runtime._swings
		evidence["swings " + school] = [shown, facings.keys()]
		check(landed >= 2 and shown == range(landed).map(func(index: int) -> int: return own[index % 2]), "%s: one cut per landed attack, in turn: %s" % [school, shown])
		# Looked up once for each picture; an empty answer is not kept.
		check(is_same(pictures.swing_rows(school), pictures.swing_rows(school)) and is_same(pictures.swing_picture(world, school, 0), pictures.swing_picture(world, school, 2)) and not is_same(pictures.swing_picture(world, school, 0), pictures.swing_picture(world, school, 1)), school + ": rows and pictures are kept")
	check(pictures.swing_rows("none").is_empty() and not pictures._swing_rows.has("none"), "no rows, nothing kept")
	# Neither a bow, an unlearned skill, a skill's hit nor a miss.
	var target: TwilightMonster = arrange("활")
	skills.local_runtime._swings = 0
	for index: int in 10: world._resolve_normal_attack(target, "ranged", -2, {}, 0)
	target = arrange("한손검", false)
	for index: int in 10: world._resolve_normal_attack(target, "melee", -2, {}, 0)
	target = arrange("한손검")
	for index: int in 10: world._deal_successful_player_hit(target, 1, false, "melee", true, true)
	check(skills.local_runtime._swings == 0, "no cut for a bow, an unlearned skill or a skill's hit")
	var misses: int = 0
	var start: int = Time.get_ticks_usec()
	for index: int in 300:
		var health: int = target.hp
		var cuts: int = skills.local_runtime._swings
		world._resolve_normal_attack(target, "melee", -2, {}, 0)
		if target.hp == health:
			misses += 1
			check(skills.local_runtime._swings == cuts, "a miss shows none")
	evidence["melee attack us, misses"] = [(Time.get_ticks_usec() - start) / 300, misses]
	start = Time.get_ticks_usec()
	for index: int in 300: skills.local_runtime.elemental_swing(target, "melee")
	evidence["cut us"] = (Time.get_ticks_usec() - start) / 300

func arrow_skills() -> void:
	arrange("활")
	var cost: Dictionary = {"id":"검증", "items":{"화살":3}}
	check(str(skills.material_plan(cost).reason).is_empty() and skills.material_plan(cost).spent.is_empty(), "arrow skills need no arrow either")
	world.inventory["화살"] = 2
	world.equipped_ammo = "화살"
	check(str(skills.material_plan(cost).reason).is_empty() and skills.material_plan(cost).spent.is_empty(), "too few arrows: the cast is 무형 화살 and they are kept")
	world.inventory["화살"] = 3
	check(skills.material_plan(cost).spent == {"화살":3} and not skills.material_plan(cost).has("invisible_arrow"), "enough arrows are used")
	few_arrows()
	arrange("활", false)
	check(not str(skills.material_plan(cost).reason).is_empty(), "not learned: arrows needed")
	var target: TwilightMonster = arrange("활", true, "wind")
	var shot: Dictionary = {"id":"검증", "name":"검증", "items":{}, "attack_type":"ranged", "source523_weapon_attack":true, "proc523":true}
	var dealt: Array = []
	for percent: int in [0, 85]:
		target.element_resistance = {"wind":percent}
		world.rng.seed = 5
		dealt.append(range(40).map(func(_index: int) -> int: return int(skills._roll_skill_damage(shot, target).amount)))
	check(dealt[0] == dealt[1], "skills made of weapon hits have no element of the school")

## One or two arrows left: 트리플 애로우 shoots 무형 화살 only, with its damage,
## and leaves them; normal attacks still use them.
func few_arrows() -> void:
	var name: String = str(AMMO._items()["337"].name)
	for item: String in [name, "화살"]:
		var target: TwilightMonster = arrange("활")
		world.inventory[item] = 2
		world.equipped_ammo = item
		var skill: Dictionary = {"id":"검증", "name":"검증", "items":{item:3}, "attack_type":"ranged", "source523_weapon_attack":true, "proc523":true}
		check(world._shoots_invisible_arrow(3) and not world._shoots_invisible_arrow(2), item + ": two are too few for three")
		check(skills.spend(skill) and bool(skill.get("invisible_arrow", false)) and int(world.inventory[item]) == 2, item + ": cast, both kept")
		world.rng.seed = 11
		var shot: Array = range(40).map(func(_index: int) -> int: return int(skills._roll_skill_damage(skill, target).amount))
		var bare: Dictionary = skill.duplicate(true)
		bare.erase("invisible_arrow")
		world.inventory.erase(item)
		world.equipped_ammo = ""
		world.rng.seed = 11
		check(range(40).map(func(_index: int) -> int: return int(skills._roll_skill_damage(bare, target).amount)) == shot, item + ": the same damage as without any arrow")
		world.inventory[item] = 2
		world.equipped_ammo = item
		check(shoot(target) > 0 and int(world.inventory[item]) < 2, item + ": a normal attack uses them")
	last_arrows()
	catalog.learned.erase(ID)
	world.inventory["화살"] = 2
	world.equipped_ammo = "화살"
	check(not str(skills.material_plan({"id":"검증", "items":{"화살":3}}).reason).is_empty(), "not learned: two are too few")

## Shooting 무형 화살 looks nothing up in the bag, however full it is.
func full_bag() -> void:
	arrange("활")
	var held_items: Dictionary = world.item_instances
	for worn: String in ["", "화살"]: # "화살" stays worn after the last one
		world.equipped_ammo = worn
		world.inventory.erase("화살")
		var best: Array[int] = []
		for size: int in [0, 4000]:
			world.item_instances = held_items.duplicate()
			for index: int in size: world.item_instances["검증%d" % index] = {"name":"검증 %d" % index, "record":{}}
			var least: int = 1 << 40
			for _round: int in 7:
				var start: int = Time.get_ticks_usec()
				for _index: int in 50:
					world._current_ammo_name()
					AMMO.selected(world, world._weapon_ammo_family())
					world._shoots_invisible_arrow()
					world._consume_weapon_ammo()
				least = mini(least, Time.get_ticks_usec() - start)
			best.append(least)
		evidence["full bag '%s'" % worn] = best
		check(world._shoots_invisible_arrow() and best[1] < best[0] * 5, "worn '%s': a full bag costs no more: %s us" % [worn, best])
	world.item_instances = held_items

## The last arrows hit, and fly, as themselves.
func last_arrows() -> void:
	for id: String in ["337", "389"]:
		var name: String = str(AMMO._items()[id].name)
		var target: TwilightMonster = arrange("활")
		var most: Dictionary = {}
		for left: int in [100, 3]:
			world.inventory[name] = left
			world.equipped_ammo = name
			var skill: Dictionary = {"id":"검증", "name":"검증", "items":{name:3}, "attack_type":"ranged", "source523_weapon_attack":true, "proc523":true}
			check(skills.spend(skill) and int(world.inventory[name]) == left - 3 and not skill.has("invisible_arrow"), "%s: %d - 3" % [name, left])
			world.rng.seed = 12
			most[left] = range(200).map(func(_index: int) -> int: return int(skills._roll_skill_damage(skill, target).amount))
		check(most[3] == most[100], "%s: the last three hit as before" % name)
		world.equipped_items.weapon = native_bow(false)
		world._invalidate_equipment_static()
		FLIGHT.options(world, world.player.combat_projectile_origin(), target, name)
		var last: int = int(FLIGHT.last_status.flight.get("sprite_id", 0))
		FLIGHT.options(world, world.player.combat_projectile_origin(), target, "")
		var invisible: Array = [int(arrow.AmmoEffectSpriteID), int(catalog.record_for(ID).weapon_effects[0].arrow.element_sprites.water)]
		check(not invisible.has(last) and invisible.has(int(FLIGHT.last_status.flight.sprite_id)), "%s: its own picture, then 무형 화살" % name)
		# An installed picture stands in for the school's, which this pack may lack.
		var sprites: Dictionary = catalog.by_id[ID].weapon_effects[0].arrow.element_sprites
		var original: Variant = sprites.water
		sprites["water"] = last
		skills.local_runtime._elemental_weapon_key = []
		var flown: Dictionary = FLIGHT.options(world, world.player.combat_projectile_origin(), target, "")
		check(not flown.is_empty() and int(FLIGHT.last_status.flight.get("sprite_id", 0)) == last, "an installed picture of the school is the one shot: %s, %s, %s" % [last, FLIGHT.last_status.flight.get("sprite_id"), world._elemental_weapon()])
		sprites["water"] = original
		skills.local_runtime._elemental_weapon_key = []
	world.inventory.erase(str(AMMO._items()["337"].name))

## The skill window says whether it works now, and what it lacks.
func window_rows() -> void:
	var rows: Callable = func() -> String: return " ".join(skills.local_runtime.elemental_weapon_rows().map(func(row: Array) -> String: return "%s %s" % row))
	arrange("활")
	check(rows.call() == "상태 적용 중 화살 무형 화살", "bow: " + rows.call())
	world.inventory["화살"] = 5
	check(rows.call() == "상태 적용 중 화살 무형 화살", "carried arrows: " + rows.call())
	world.equipped_ammo = "화살"
	check(rows.call().begins_with("상태 적용 중 화살 착용한 화살 먼저 사용") and rows.call().contains("해제하면"), "with arrows: " + rows.call())
	arrange("한손검")
	check(rows.call() == "상태 적용 중", "sword: " + rows.call())
	arrange("양손검")
	check(rows.call().contains("적용 안 됨") and rows.call().contains("활, 한손검, 단검, 도끼, 창"), "another weapon: " + rows.call())
	arrange("활", true, "water", 79)
	check(rows.call() == "상태 적용 안 됨 조건 Lv.80 필요", "level 79: " + rows.call())
	check(catalog.learn(ID) != true and not world._shoots_invisible_arrow(), "and it is not learned below 80")
	arrange("활", false)
	check(rows.call() == "", "not learned: nothing")

## 사이하의 활 needs no arrow by itself (item 2712); the skill's arrow 240901
## replaces that one.
func own_arrow_bow() -> void:
	var target: TwilightMonster = arrange("활")
	var record: Dictionary = native_bow(true)
	evidence["own_arrow_bow"] = record.get("name", "")
	if record.is_empty(): return
	world.equipped_items.weapon = record
	world._invalidate_equipment_static()
	target.set_meta("size_class", "small")
	var most: int = range(400).map(func(_index: int) -> int: return world._roll_source_ammo_damage(target)).max()
	check(most == int(arrow.WeaponSmallDamage) and world._shoots_invisible_arrow() and world._current_ammo_name() == "" and world._elemental_weapon().element == "water", "a bow with its own arrow shoots 무형 화살: %d" % most)
	world.inventory["화살"] = 5
	world.equipped_ammo = "화살"
	check(shoot(target) > 0 and int(world.inventory["화살"]) == 5, "and never a worn arrow")
	# Without the skill it rolls its own arrow, item 2712.
	catalog.learned.erase(ID)
	world._invalidate_equipment_static()
	var own: Dictionary = item_values(int(item_values(int(record.source_item_class_id)).get("ShotWithoutArrow", 0)))
	check([own.get("WeaponSmallDamage"), own.get("WeaponLargeDamage")] == [12, 10], "its arrow: %s" % own)
	for size: Array in [["small", "WeaponSmallDamage"], ["large", "WeaponLargeDamage"]]:
		target.set_meta("size_class", size[0])
		var rolls: Array = range(600).map(func(_index: int) -> int: return world._roll_source_ammo_damage(target))
		check(rolls.min() == 1 and rolls.max() == int(own[size[1]]), "%s target: 1 to %d, got %d to %d" % [size[0], own[size[1]], rolls.min(), rolls.max()])
	check(world._roll_source_ammo_damage(target, true) == 0, "no second arrow on a paid shot")
	check(shoot(target) > 0 and int(world.inventory["화살"]) == 5, "still never a worn arrow")
	var arrows: Script = preload("res://scripts/loot/weapon_own_arrow523.gd")
	var worn: Dictionary = world._equipped_weapon_record()
	check(is_same(arrows.profile(worn), arrows.profile(worn)) and arrows._arrows.has(int(record.source_item_class_id)), "read once per bow")
	world.equipped_items.weapon = native_bow(false)
	world._invalidate_equipment_static()
	world.inventory.erase("화살")
	world.equipped_ammo = ""
	check(world._roll_source_ammo_damage(target) == 0, "another bow without arrows: none")

func item_values(item: int) -> Dictionary:
	var result: Dictionary = {}
	for link: Dictionary in SOURCE.related("ItemBonus", "ItemClassID", item):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		result[str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)] = int(bonus.Value)
	return result

func no_old_effect() -> void:
	for setup: Array in [["활", "ranged"], ["한손검", "melee"]]:
		var target: TwilightMonster = arrange(setup[0])
		world.mp = 100
		var stats: Array = [skills.stat("rangedHit"), skills.stat("meleeHit")]
		for index: int in 200:
			skills.local_runtime.cooldowns.clear()
			attack(target, setup[1])
		check(int(world.mp) == 100 and skills.status.modifier(target, "dg") == 0.0 and not skills.local_runtime.proc_events.has(ID) and not skills.event_counts.has(ID), setup[0] + ": no extra strike, MP or DG")
		catalog.learned.erase(ID)
		check([skills.stat("rangedHit"), skills.stat("meleeHit")] == stats, setup[0] + ": no made-up hit")

func save_and_reload() -> void:
	var target: TwilightMonster = arrange("활", true, "earth")
	var before: Array = hits(target, "ranged", {"earth":50})
	# A save of the former version may hold the old proc's waiting time.
	skills.local_runtime.cooldowns[ID] = 1.5
	check(world._save_game(true) == OK, "saved")
	var bytes: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(bytes is Dictionary and JSON.stringify(bytes).contains(ID), "the learned ID is kept in the save")
	catalog.learned.clear()
	catalog.schools["요정"] = "water"
	world._load_game(true)
	world.set_process(false)
	world.player.set_physics_process(false)
	check(int(catalog.learned.get(ID, 0)) == 1 and catalog.schools["요정"] == "earth" and not skills.local_runtime.cooldowns.has(ID), "loaded, without the old waiting time")
	world._clear_monsters()
	world.level = 80
	world.hp = 1000
	world.equipped_items = {"weapon":fixture("활")}
	world._invalidate_equipment_static()
	check(world._elemental_weapon().get("element") == "earth" and world._shoots_invisible_arrow(), "and works again")
	target = spawn(Vector2(40, 0))
	var after: Array = hits(target, "ranged", {"earth":50})
	check(after == before, "the same damage as before")
