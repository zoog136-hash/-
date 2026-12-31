extends "res://tests/original_proc_main_base.gd"
## Four learned skills that did nothing (user report 2026-12-23): 체인 라이트닝
## and its 미스틱, 컨트롤 오라, 임페리얼 디펜스 had no original binding, 데스
## 스나이핑 waited for a spell of another name. Expected numbers are read from
## the original rows here.
const CHAIN = "lm_ec6fd92ac55c73e9"
const CONTROL = "lmref_2218e90d69d94dc0"
const DEFENCE = "lmref_e7dbf500076220de"
const SNIPE = "lmref_9bcc0b35d575ed10"
const RAPID = "lm_795059827558bc19"
const GLOWING = ["m523:spell:377", "m523:spell:378", "m523:spell:30941"]
const PRIME = "lmref_8e796eb7f32cab1b"
const CLOCK = preload("res://tests/combat_test_clock.gd")
const BOOKS = preload("res://scripts/shop/source523_skill_books.gd")
var who: String = "뇌신"
var held: String = "창"

func job() -> String: return who
func marker() -> String: return "BLOCKED_ORIGINAL_SKILLS"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held, "small_damage":10, "large_damage":10, "str":50}
func skill_ids() -> Array: return [CHAIN, SNIPE].filter(func(id: String) -> bool: return PROCS.data().has(id))

func cases() -> void:
	for id: String in [CHAIN, CONTROL, DEFENCE, SNIPE]:
		var record: Dictionary = catalog.record_for(id)
		check(not record.get("runtime_blocked", false) and catalog.original_spell_bound(record), "%s runs: %s" % [record.name, record.get("blocked_reason", "")])
	find_open_ground()
	for part: Callable in [chain_off, chain_on, chain_toggle, control_aura, imperial_defence, death_sniping, learned_from_books, other_classes, damage_and_cost, old_save]:
		await part.call()
		await settle()

## The effects of the last strikes end (each holds its pictures for a while).
func settle() -> void: await create_timer(2.5).timeout

## A place with 11 clear cells to the right: jumps need a line of sight.
func find_open_ground() -> void:
	var start: Vector2 = world.player.global_position
	for i: int in 3000:
		var spot: Vector2 = world._random_walkable_position(start, 96, 3000) if i > 0 else start
		if not spot.is_finite(): continue
		world.player.global_position = spot
		if not world._skill_zone_blocked() and world._has_line_of_sight_world(spot, spot + Vector2(560, 0)) and world._has_line_of_sight_world(spot + Vector2(0, 60), spot + Vector2(300, 60)): return
	check(false, "open ground")

func learn(ids: Array) -> void:
	prepare([])
	skills.event_counts.clear()
	for id: String in ids: catalog.learned[id] = 1

func spell_range(spell: int) -> Array:
	var base: int = read_value(spell, "SpellDamageBase")
	var dice: int = read_value(spell, "SpellDamageDiceNumber")
	return [base + dice, base + dice * read_value(spell, "SpellDamageDiceSpotCount")]

func mystic_id() -> String: return str(catalog.record_for("체인 라이트닝(미스틱)").id)

## The spell's own part of its damage: with and without its rows, the same rolls.
func adds(key: String, target: TwilightMonster, expected: Array, label: String) -> void:
	var option: Dictionary = {}
	for row: Dictionary in procs.options(): if row.key == key: option = row
	if not check(not option.is_empty(), label + " option"): return
	var bare: Dictionary = option.duplicate(true)
	for wave: Dictionary in bare.waves: wave.merge({"base":0, "dice":0}, true)
	bare.record = option.record
	var totals: Array = [0.0, 0.0]
	for index: int in 2:
		world.rng.seed = 7
		for i: int in 250: totals[index] += float(lost([target], procs._run.bind([option, bare][index], target))[0])
	var mean: float = (totals[0] - totals[1]) / 250.0
	evidence[label + " mean"] = [snappedf(mean, 0.1), expected]
	var middle: float = (expected[0] + expected[1]) / 2.0
	check(absf(mean - middle) < maxf(4.0, middle * 0.06), "%s adds %.1f, rows %s" % [label, mean, expected])

func chain_off() -> void:
	var base_chance: float = float(bonus_of(213471).Value) / 1000000.0
	var more: float = float(bonus_of(314603).Value) / 1000000.0
	check([int(SOURCE.row("InvokeOption", 19133).Param1), int(SOURCE.row("InvokeOption", 19143).Param1)] == [10801, 10761], "미스틱 reinforces both options")
	for mystic: bool in [false, true]:
		await settle()
		learn([CHAIN] + ([mystic_id()] if mystic else []))
		var target: TwilightMonster = spawn(Vector2(60, 0))
		var other: TwilightMonster = spawn(Vector2(110, 0))
		var hp: int = other.hp
		rate(CHAIN + ":0", target, base_chance + (more if mystic else 0.0), 2000)
		check(other.hp == hp, "OFF strikes one target")
		check(fired(CHAIN + ":2") == 0, "and not the chain")
		var strikes: int = fired(CHAIN + ":0")
		var losses: int = 0
		for i: int in 400:
			world.skill_cooldowns.clear()
			if float(lost([target], func() -> void: world._try_trigger_passives("on_hit", target, "melee", true, false))[0]) > 0.0: losses += 1
		check(losses == fired(CHAIN + ":0") - strikes, "one strike each: %d losses, %d fired" % [losses, fired(CHAIN + ":0") - strikes])
		adds("proc523:" + CHAIN + ":0", target, spell_range(69961 if mystic else 69931), "OFF mystic" if mystic else "OFF")
		check(not until(CHAIN + ":0", target, 200, "melee", false), "not on a miss")
		var before: int = fired(CHAIN + ":0")
		for i: int in 200:
			world.skill_cooldowns.clear()
			world._try_trigger_passives("on_hit", target, "melee", false, false)
		check(fired(CHAIN + ":0") == before, "the main target only")
	# Another player: only with 기가 드라이브 (107883, 107893 have the same numbers).
	for giga: bool in [false, true]:
		learn([CHAIN] + ([str(catalog.record_for("기가 드라이브").id)] if giga else []))
		var player: TwilightMonster = spawn(Vector2(60, 0))
		player.set_meta("is_player_combatant", true)
		check(until(CHAIN + ":1", player, 300) == giga, "a player is struck with 기가 드라이브 only: %s" % giga)

func chain_on() -> void:
	var jumps: int = read_value(107513, "ChainReactionCount")
	var reach: int = read_value(107513, "ChainReactionRange")
	check([read_value(107523, "ChainReactionCount"), read_value(107523, "ChainReactionRange"), int(bonus_of(677753, "SpellBonus").Value), int(bonus_of(677783, "SpellBonus").Value), int(bonus_of(211921).Value), int(bonus_of(314613).Value)] == [jumps, reach, 70000, 70000, 150000, 150000] and jumps == 2 and reach == 4, "chain rows")
	for spell: int in [107513, 107523]: check([int(SOURCE.row("SpellClass", spell).SpellMaterialItemAmount), int(SOURCE.row("SpellClass", spell).SpellMaterialTypeID)] == [3, 171], "번개석 3")
	for mystic: bool in [false, true]:
		await settle()
		learn([CHAIN] + ([mystic_id()] if mystic else []))
		skills.toggles[CHAIN] = true
		world.inventory["번개석"] = 1000000
		var line: Array = [60, 200, 340, 480].map(func(x: int) -> TwilightMonster: return spawn(Vector2(x, 0)))
		var stock: int = world.inventory["번개석"]
		var key: String = CHAIN + ":2"
		var before: int = fired(key)
		rate(key, line[0], 0.3 if mystic else 0.15, 1500)
		check(stock - int(world.inventory["번개석"]) == 3 * (fired(key) - before), "three 번개석 each: %d" % (stock - int(world.inventory["번개석"])))
		check(fired(CHAIN + ":0") == 0, "not the single strike too")
		var option: Dictionary = {}
		for row: Dictionary in procs.options(): if row.key == "proc523:" + key: option = row
		var counts: Dictionary = {}
		for i: int in 3000:
			var struck: Array = procs._chain({"option":option, "wave":option.waves[0]}, line[0])
			counts[struck.size()] = int(counts.get(struck.size(), 0)) + 1
			if struck.slice(0, 2) != line.slice(0, 2) or not struck.has(line[2]):
				check(false, "nearest first")
				break
		# Only 200 px, not 340 px, is within 4 cells of the first: no branch here.
		check(counts == {jumps + 1:3000}, "the first and %d jumps: %s" % [jumps, counts])
		var beside: Array = [spawn(Vector2(60, 60)), spawn(Vector2(110, 60))]
		counts.clear()
		for i: int in 6000:
			var struck: Array = procs._chain({"option":option, "wave":option.waves[0]}, line[0])
			counts[struck.size()] = int(counts.get(struck.size(), 0)) + 1
		evidence["branch"] = counts
		check(counts.keys().size() == 2 and absf(int(counts.get(4, 0)) - 420.0) < 5.0 * sqrt(420.0), "one more target at 7%%: %s" % [counts])
		for actor: TwilightMonster in beside: actor.free()
		line[1].global_position = line[0].global_position + Vector2(reach * 48 + 4, 0)
		line[2].global_position = line[1].global_position + Vector2(100, 0)
		check(procs._chain({"option":option, "wave":option.waves[0]}, line[0]).size() == 1, "no jump past %d cells" % reach)
		line[1].set_meta("is_player_combatant", true)
		line[1].global_position = line[0].global_position + Vector2(60, 0)
		check(procs._chain({"option":option, "wave":option.waves[0]}, line[0]).size() == 1, "no jump to a player")
		var single: TwilightMonster = line[0]
		for index: int in [1, 2, 3]: line[index].free()
		adds("proc523:" + key, single, spell_range(107523 if mystic else 107513), "ON mystic" if mystic else "ON")
		world.inventory["번개석"] = 2
		world.hud.message_label.text = ""
		check(not until(key, single, 300) and int(world.inventory["번개석"]) == 2 and fired(CHAIN + ":0") == 0, "too few 번개석: nothing")
		world.inventory.erase("번개석")
	learn([CHAIN])
	skills.toggles[CHAIN] = true
	pays_from_a_stack(CHAIN + ":2", spawn(Vector2(60, 0)), "번개석", 3)

## The real switch: free, ON then OFF.
func chain_toggle() -> void:
	learn([CHAIN])
	world.mp = 77
	var record: Dictionary = catalog.record_for(CHAIN)
	world.inventory.erase("번개석")
	check(not skills.auto_wants(record), "AUTO never switches it")
	check(str(record.activation) == "active" and skills.cast(record) and bool(skills.toggles.get(CHAIN, false)), "ON: %s" % world.hud.message_label.text)
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0.0
	check(not skills.auto_wants(record), "nor back")
	check(skills.cast(record) and not bool(skills.toggles.get(CHAIN, false)) and world.mp == 77 and world.hp == 1000, "OFF, free: %s" % world.hud.message_label.text)
	check(is_equal_approx(float(record.proc_chance), 0.15) and int(record.proc_items.get("번개석", 0)) == 3 and int(record.power) == 49 and str(record.desc).contains("번개석 3개"), "shown values")

func buff_values(spell: int) -> Dictionary:
	var result: Dictionary = {}
	var buff: int = read_value(spell, "BuffClassID")
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff):
		if int(link.MinSpellLevel) != 0: continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		result[str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)] = int(bonus.Value)
	return result

func control_aura() -> void:
	who = "군주"
	held = "한손검"
	var steps: Array = [{}] + [37741, 37751, 43322, 65843].map(buff_values)
	check(steps.slice(1).map(func(row: Dictionary) -> Array: return [row.MeleeDamage, row.DamageReduction, row.PVPDamageReduction]) == [[2, 2, 2], [3, 3, 3], [4, 4, 4], [5, 5, 5]], "original steps: %s" % [steps])
	var seen: Dictionary = {}
	for mask: int in 16:
		var others: Array = []
		for bit: int in 3: if mask & (1 << bit): others.append(GLOWING[bit])
		if mask & 8: others.append(PRIME)
		learn(others)
		var keys: Array = ["meleeDamage", "damageReduction", "pvpDamageReduction", "rangedDamage"]
		var before: Array = keys.map(skills.stat)
		var melee: int = world._melee_damage_stat()
		catalog.learned[CONTROL] = 1
		var gained: Array = range(4).map(func(i: int) -> int: return int(skills.stat(keys[i]) - before[i]))
		# A glowing stage without the ones below it does not count.
		var stage: int = 3 if mask & 7 == 7 else (2 if mask & 3 == 3 else (1 if mask & 1 else 0))
		var step: Dictionary = steps[stage + (1 if mask & 8 else 0)]
		var expected: Array = [step.get("MeleeDamage", 0), step.get("DamageReduction", 0), step.get("PVPDamageReduction", 0), 0]
		seen[mask] = gained
		check(gained == expected, "auras %s: %s, rows %s" % [others, gained, expected])
		check(world._melee_damage_stat() - melee == expected[0], "in the character's melee damage")
	evidence["control aura"] = seen
	var shown: Dictionary = catalog.passive_detail_values(CONTROL).get("skill_stats", {})
	check(int(shown.get("meleeDamage", 0)) == 5, "the detail window shows the step: %s" % [shown])
	check(catalog.minimum_level_for(catalog.record_for(CONTROL)) == int(SOURCE.related("SpellLearnLimit", "SpellClassID", 37691)[0].CharacterMinLevel), "learned at level 60")

func imperial_defence() -> void:
	var rows: Dictionary = buff_values(55673)
	learn([])
	var keys: Array = ["pveDamageReduction", "def", "damageReduction", "receivedReductionPct", "pvpDamageReduction"]
	var before: Array = keys.map(skills.stat)
	var attacker: TwilightMonster = spawn(Vector2(60, 0))
	var player: TwilightMonster = spawn(Vector2(60, 40))
	player.set_meta("is_player_combatant", true)
	var plain: Array = [skills.incoming_damage(attacker, "melee", 1000), skills.incoming_damage(player, "melee", 1000)]
	var guarded: int = world._effective_defense()
	catalog.learned[DEFENCE] = 1
	var gained: Array = range(5).map(func(i: int) -> int: return int(skills.stat(keys[i]) - before[i]))
	evidence["imperial defence"] = gained
	check(gained == [rows.PVEDamageReduction, rows.ArmorClassBonus, rows.DamageReduction, rows.DamageReductionPercent / 10000, 0] and gained == [12, 6, 6, 5, 0], "rows %s: %s" % [rows, gained])
	check(world._effective_defense() - guarded == 6, "AC")
	var now: Array = [skills.incoming_damage(attacker, "melee", 1000), skills.incoming_damage(player, "melee", 1000)]
	evidence["1000 damage taken from a monster, a player"] = [plain, now]
	check(now == [950 - 18, 950 - 6] and plain == [1000, 1000], "5%% and 18 less from a monster, 6 from a player: %s -> %s" % [plain, now])
	check(catalog.minimum_level_for(catalog.record_for(DEFENCE)) == int(SOURCE.related("SpellLearnLimit", "SpellClassID", 55673)[0].CharacterMinLevel), "learned at level 80")

func death_sniping() -> void:
	who = "총사"
	var deus: String = str(catalog.record_for("데우스 엑스 마키나").id)
	for gun: Array in [["라이플", 10], ["핸드캐넌", 9]]:
		held = gun[0]
		for with_deus: bool in [false, true]:
			await settle()
			learn([RAPID, SNIPE] + ([deus] if with_deus else []))
			var every: int = 5 if with_deus else 10
			var target: TwilightMonster = spawn(Vector2(100, 0))
			var rapid: Dictionary = catalog.resolve(catalog.record_for(RAPID))
			var at: Array = []
			var before: int = fired(SNIPE + ":snipe")
			for shot: int in range(1, 31):
				skills.impact(rapid, target, target.life_id)
				if fired(SNIPE + ":snipe") > before:
					before = fired(SNIPE + ":snipe")
					at.append(shot)
			check(at == range(every, 31, every), "%s, 데우스 %s: at shots %s" % [held, with_deus, at])
			var buff: Dictionary = world.active_skill_buffs.get("데스 스나이핑", {})
			check(float(buff.get("remaining", 0)) == float(read_value(53962, "SpellBuffDuration")) and skills.stat("magicHit") == float(bonus_of(122142).Value), "magic hit +%s for %s s" % [skills.stat("magicHit"), buff.get("remaining", 0)])
			world.active_skill_buffs.clear()
			adds("proc523:" + SNIPE + ":snipe", target, spell_range(67551 if with_deus else 47702), "snipe")
			# The last cast out of reach keeps the count for the next one in reach.
			skills.reference_hit_counts.clear()
			for shot: int in every - 1: skills.impact(rapid, target, target.life_id)
			target.global_position = world.player.global_position + Vector2((int(gun[1]) + 1) * 48, 0)
			before = fired(SNIPE + ":snipe")
			skills.impact(rapid, target, target.life_id)
			check(fired(SNIPE + ":snipe") == before, "not past %d cells" % gun[1])
			target.global_position = world.player.global_position + Vector2(int(gun[1]) * 48 - 2, 0)
			skills.impact(rapid, target, target.life_id)
			check(fired(SNIPE + ":snipe") == before + 1, "%d cells" % gun[1])
	check(int(SOURCE.row("SpellClass", 47702).CastRange) == 9 and SOURCE.related("WeaponTypeForWeaponGroup", "WeaponGroupID", 44).map(func(row: Dictionary) -> int: return int(row.WeaponTypeID)) == [34, 54, 74], "range and guns")
	skills.reference_hit_counts.clear()
	var shooter: TwilightMonster = spawn(Vector2(60, 0))
	for i: int in 50: attack(shooter, "ranged")
	check(int(skills.reference_hit_counts.get("proc523:" + SNIPE + ":snipe", 0)) == 0, "normal attacks do not count")
	real_casts([])
	# 트루퍼 and 피스메이커 fire more bullets a cast: still one cast each.
	real_casts([str(catalog.record_for("래피드 샷(트루퍼)").id), str(catalog.record_for("피스메이커").id)])
	held = "한손검"
	learn([RAPID, SNIPE])
	catalog.stat("hp")
	check(procs.options().is_empty(), "guns only")
	held = "라이플"
	learn([RAPID])
	catalog.stat("hp")
	check(procs.options().is_empty(), "not learned: nothing")

## Whole casts, each with its cost, motion and two bullets in flight: the
## bullets are one cast.
func real_casts(upgrades: Array) -> void:
	held = "라이플"
	learn([RAPID, SNIPE] + upgrades)
	var target: TwilightMonster = spawn(Vector2(150, 0))
	world.selected_monster = target
	world.max_mp = 3000
	world.mp = 3000
	world.inventory["정제석"] = 1000
	world.inventory["총알"] = 1000
	world.ammo_unequipped = false
	world.equipped_ammo = "총알"
	var at: Array = []
	var before: int = fired(SNIPE + ":snipe")
	var landed: int = 0
	for shot: int in range(1, 21):
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
		var hp: int = target.hp
		if not check(skills.cast(catalog.record_for(RAPID)), "래피드 샷 %d: %s" % [shot, world.hud.message_label.text]): break
		CLOCK.settle(world)
		landed += int(target.hp < hp) # 95 % each: a miss is a real cast too
		if fired(SNIPE + ":snipe") > before:
			before = fired(SNIPE + ":snipe")
			at.append(shot)
	check(landed >= 14, "래피드 샷 lands %d of 20" % landed)
	check(at == [10, 20], "on the tenth real cast, %s: %s" % [upgrades, at])
	for item: String in ["정제석", "총알"]: world.inventory.erase(item)
	world.equipped_ammo = ""

## The original book each skill is learned from, through the ordinary bag use.
func learned_from_books() -> void:
	for sale: Array in [["뇌신", CHAIN, 222121, 1, 50000], ["군주", CONTROL, 177852, 60, 10000000]]:
		who = sale[0]
		held = "한손검"
		var spec: Dictionary = BOOKS.contract(sale[2])
		if not check(spec.get("skill_id") == sale[1], "%d teaches it: %s" % [sale[2], spec.get("skill_id", "")]): continue
		check(int(SOURCE.row("ItemClass", sale[2]).Cost) == sale[4] and SOURCE.related("MerchantGoods", "ItemClassID", sale[2]).any(func(row: Dictionary) -> bool: return int(row.MerchantsID) == BOOKS.SKILL_MERCHANT_ID), "the skill merchant sells it")
		prepare([], sale[3])
		world.inventory[spec.name] = 1
		check(BOOKS.try_use(world, spec.name) and int(catalog.learned.get(sale[1], 0)) == 1 and int(world.inventory.get(spec.name, 0)) == 0, "%s is read: %s" % [spec.name, world.hud.message_label.text])
		if sale[3] > 1:
			prepare([], sale[3] - 1)
			world.inventory[spec.name] = 1
			check(BOOKS.try_use(world, spec.name) and not catalog.learned.has(sale[1]) and int(world.inventory[spec.name]) == 1, "not below its level")
			world.inventory.erase(spec.name)
	# The dropped books: the native book rows resolve to the same records.
	for drop: Array in [["군주", DEFENCE, 169533, 80], ["총사", SNIPE, 98234, 55], ["뇌신", mystic_id(), 222351, 70]]:
		who = drop[0]
		var record: Dictionary = CASH.native_record(world, drop[2])
		var spec: Dictionary = STACK.profile(record).get("spec", {})
		var BOOK: Script = preload("res://scripts/loot/patch523_skill_book.gd")
		check(BOOK.resolve(catalog.source523, spec).get("local_skill_id") == drop[1], "%d teaches %s" % [drop[2], catalog.record_for(drop[1]).name])
		check(not SOURCE.related("NpcItemDropView", "ItemClassID", drop[2]).is_empty(), "%d is dropped" % drop[2])
		prepare([], drop[3])
		check(BOOK.source_limit_problem(world, spec).is_empty(), "level %d: %s" % [drop[3], catalog.reason(catalog.record_for(drop[1]), true)])

func other_classes() -> void:
	who = "기사"
	held = "한손검"
	learn([])
	var before: Array = ["meleeDamage", "damageReduction", "pveDamageReduction", "def"].map(skills.stat)
	learn([CHAIN, mystic_id(), CONTROL, DEFENCE, SNIPE] + GLOWING)
	var target: TwilightMonster = spawn(Vector2(60, 0))
	check(not until(CHAIN + ":0", target, 200) and ["meleeDamage", "damageReduction", "pveDamageReduction", "def"].map(skills.stat) == before, "another class gets nothing")

## Damage of the same 300 normal attacks, and the time of a hit, without the
## skill (as before) and with it.
func damage_and_cost() -> void:
	for row: Array in [["뇌신", "창", [CHAIN], false], ["뇌신", "창", [CHAIN], true], ["뇌신", "창", [CHAIN, mystic_id()], false], ["뇌신", "창", [CHAIN, mystic_id()], true], ["군주", "한손검", GLOWING + [PRIME, CONTROL], false], ["군주", "한손검", [DEFENCE], false], ["총사", "라이플", [RAPID, SNIPE], false]]:
		who = row[0]
		held = row[1]
		var totals: Array = []
		var times: Array = []
		for learned: bool in [false, true]:
			learn(row[2] if learned else row[2].filter(func(id: String) -> bool: return id not in [CHAIN, mystic_id(), CONTROL, DEFENCE, SNIPE]))
			skills.toggles[CHAIN] = row[3]
			world.inventory["번개석"] = 100000
			await settle()
			var crowd: Array = [Vector2(60, 0), Vector2(150, 0), Vector2(240, 0)].map(spawn)
			var kind: String = "ranged" if who == "총사" else "melee"
			world.rng.seed = 11
			var rapid: Dictionary = catalog.resolve(catalog.record_for(RAPID))
			var act := func() -> void:
				for i: int in 300:
					var power: int = world.rng.randi_range(10, 20) + world._melee_damage_stat()
					world.skill_cooldowns.clear()
					world._deal_successful_player_hit(crowd[0], power, false, kind, true, false, {}, true)
					world._try_trigger_passives("on_hit", crowd[0], kind, true, false)
					# A gunner's every fourth attack is 래피드 샷.
					if who == "총사" and i % 4 == 0: skills.impact(rapid, crowd[0], crowd[0].life_id)
			totals.append(lost(crowd, act).reduce(func(sum: int, part: int) -> int: return sum + part, 0))
			world.skill_cooldowns.clear()
			var best: int = 1 << 60
			for batch: int in 8:
				var t0: int = Time.get_ticks_usec()
				for i: int in 100: world._try_trigger_passives("on_hit", crowd[0], kind, true, false)
				best = mini(best, Time.get_ticks_usec() - t0)
			times.append(best / 100.0)
		evidence["300 attacks %s%s" % ["+".join(PackedStringArray(row[2].slice(-1 if who != "뇌신" else 0).map(func(id: String) -> String: return str(catalog.record_for(id).name)))), " ON" if row[3] else ""]] = {"damage":totals, "trigger us":times}
		check(totals[1] == totals[0] if row[2] == [DEFENCE] else totals[1] > totals[0], "%s: %s" % [row[2], totals])
	world.inventory.erase("번개석")

## A save of the earlier version: the skill learned, its AUTO slot taken away
## when it loaded (archived), or still there.
func old_save() -> void:
	who = "뇌신"
	held = "창"
	learn([])
	var entry: Dictionary = {"kind":"skill", "id":"체인 라이트닝", "skill_id":CHAIN, "auto":true}
	for archived: bool in [false, true]:
		var slots: Array = world.quickslots.map(func(_slot: Variant) -> Dictionary: return {})
		if not archived: slots[3] = entry.duplicate(true)
		world.quickslots = slots
		var old: Dictionary = {"schema_version":1, "learned":{CHAIN:1, SNIPE:1}, "archived":{"slot_3":entry.duplicate(true)} if archived else {}, "class_slots":{}, "schools":{"요정":"water"}}
		catalog.import_state({"original_skill_state":old})
		check(str(world.quickslots[3].get("skill_id", "")) == CHAIN and bool(world.quickslots[3].get("auto", false)), "its slot works, archived %s: %s" % [archived, world.quickslots[3]])
		check(not catalog.archived.has("slot_3") and catalog.learned.has(SNIPE), "and nothing is lost")
		check(until(CHAIN + ":0", spawn(Vector2(60, 0)), 200), "and it strikes")
		world._sanitize_quickslots_for_current_job()
		check(str(world.quickslots[3].get("skill_id", "")) == CHAIN, "and stays")
	# A slot used since is left alone.
	world.quickslots[3] = {"kind":"item", "id":"빨간 물약"}
	catalog.import_state({"original_skill_state":{"learned":{CHAIN:1}, "archived":{"slot_3":entry}}})
	check(world.quickslots[3].get("id") == "빨간 물약", "a slot used since keeps its entry")
	# Both ways: the saved state has the earlier shape, so the earlier version
	# reads it; the ON switch is a key of the same toggles.
	skills.toggles[CHAIN] = true
	var saved: Dictionary = JSON.parse_string(JSON.stringify({"state":catalog.export_state(), "runtime":skills.export_state()}))
	check(saved.state.keys().all(func(key: String) -> bool: return key in ["schema_version", "learned", "archived", "class_slots", "schools", "source_quest_knowledge"]) and saved.runtime.toggles == {CHAIN:true}, "save shape: %s" % [saved.state.keys()])
	skills.toggles.clear()
	skills.import_state(saved.runtime)
	check(bool(skills.toggles.get(CHAIN, false)), "ON is kept")
	# A real file: written with the slot archived, as the earlier version leaves
	# it, then loaded.
	world.save_timer = -100000
	catalog.learned = {CHAIN:1, SNIPE:1}
	catalog.archived = {"slot_3":entry.duplicate(true)}
	world.quickslots[3] = {}
	skills.toggles.clear()
	if not check(world._save_game(true) == OK, "saved: %s" % world.hud.message_label.text): return
	catalog.learned = {}
	catalog.archived = {}
	await world._load_game(true)
	world.save_timer = -100000
	check(world.job_class == who and int(catalog.learned.get(CHAIN, 0)) == 1 and str(world.quickslots[3].get("skill_id", "")) == CHAIN and bool(world.quickslots[3].get("auto", false)), "loaded: %s %s" % [catalog.learned.keys(), world.quickslots[3]])
	world.equipped_items = {"weapon":weapon()}
	world._invalidate_equipment_static()
	for child: Node in world.monsters_root.get_children(): child.free()
	check(until(CHAIN + ":0", spawn(Vector2(60, 0)), 300), "and it strikes right after loading")
