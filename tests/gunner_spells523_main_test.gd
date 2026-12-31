extends "res://tests/original_proc_main_base.gd"
## The eleven 총사 skills of the 523 client built from their own rows
## (scripts/skills/gunner_spells523.gd, gunner_runtime523.gd) on actual Main:
## book and learning, window / quick slot / AUTO use, cost, reuse, range,
## chance, effect and end of effect, each against the original row.
const GUNNER = preload("res://scripts/skills/gunner_spells523.gd")
const BOOK = preload("res://scripts/loot/patch523_skill_book.gd")
const HOST_BOOKS = preload("res://scripts/shop/host_skill_books523.gd")
const STONE = "정제석"
const COMBINED = preload("res://tests/combination_full_contract_test.gd")
const LEVELS: Dictionary = {17964:40, 104591:60, 17274:60, 17494:65, 17504:70, 47642:75, 17424:60, 17994:80, 38071:80, 17744:70, 104521:80}
## Sold by an original merchant: [spell, MerchantGoods, ItemClass]; dropped: [spell, ItemClass].
const SOLD: Array = [[17964, 13184, 177612], [104591, 50771, 319301], [17274, 13284, 95984], [17994, 15341, 114171], [104521, 50721, 319261]]
const DROPPED: Array = [[17424, 98244], [17494, 98284], [17504, 98304], [47642, 152792], [38071, 131331], [17744, 98294]]
const HARM_BUFF := 241
const ANCIENT_HARM := 73191
const BARRIER_BUFF := 351
const COUNTER_BUFF := 341
var gunner
var full_mp: int = 0

func job() -> String: return "총사"
func marker() -> String: return "GUNNER_SPELLS523"
func weapon() -> Dictionary: return {"name":"검증 라이플", "slot":"weapon", "type":"라이플", "attackRangeCells":10}

func cases() -> void:
	gunner = skills.gunner
	# A fresh character stands in a safe village: use open combat ground.
	var ground: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(40, 0), Vector2(150, 0), Vector2(150, 140), Vector2(150, 160), Vector2(180, 0), Vector2(200, 0), Vector2(330, 0)])
	if not check(ground.is_finite() , "open ground outside the village %s" % ground): return
	world.player.global_position = ground
	check(not world._skill_zone_blocked(), "skills are allowed there")
	records()
	original_values()
	books()
	former_names()
	costs_and_ranges()
	ice_launcher()
	bullets()
	bullet_choice()
	breaks()
	stages()
	absolute_zero()
	cold_limits()
	zero_upkeep()
	zero_needs_payment()
	clear_shot()
	entry_points()
	survives_a_save()
	unlearned_costs_nothing()
	link_rows()
	sniping_with_zero()
	shield_with_zero()
	dash_bullets()
	charging()
	await charge_by_touch()
	zero_pictures()

func id(spell: int) -> String: return GUNNER.skill_id(spell)
func skill(spell: int) -> Dictionary: return catalog.resolve(catalog.by_id[id(spell)])

func know(spells: Array, level: int = 90) -> void:
	prepare([], level)
	for spell: int in spells: catalog.learned[id(spell)] = 1
	world._invalidate_equipment_static()
	world.inventory[STONE] = 100000
	world.mp = world._effective_max_mp()
	full_mp = world.mp
	world.combat_flights.clear()
	world.pending_attack.clear()
	world.skill_global_cooldown = 0.0
	world.selected_monster = null
	world.hud.message_label.text = ""

## The landed shot, as the flight hands it over.
func land(spell: int, target: TwilightMonster) -> void: skills.impact(skill(spell), target, target.life_id)

## `times` of `count` lands about as often as `chance`.
func about(times: int, count: int, chance: float, label: String) -> void:
	evidence[label] = [times, count, chance]
	check(absf(times - count * chance) < 5.0 * sqrt(maxf(1.0, count * chance * (1.0 - chance))) + 1.0, "%s: %d of %d at %.3f" % [label, times, count, chance])

func calm(target: TwilightMonster) -> void:
	for key: String in ["stun", "hold", "fear"]: target.set(key + "_remaining", 0.0)
	skills.status.clear()
	gunner.clear()

func records() -> void:
	for spell: int in GUNNER.SPELLS:
		var record: Dictionary = catalog.by_id.get(id(spell), {})
		if not check(not record.is_empty(), "%d has a record" % spell): continue
		var row: Dictionary = SOURCE.row("SpellClass", spell)
		check(catalog.original_spell_bound(record) and not bool(record.get("runtime_blocked", false)), "%d is an original skill and runs" % spell)
		check(record.name == GUNNER.text(row.DescID) and str(record.desc).begins_with(GUNNER.text(row.EffectDescID)), "%d shows the original name and text" % spell)
		check(catalog.minimum_level_for(record) == int(LEVELS[spell]) and int(SOURCE.related("SpellLearnLimit", "SpellClassID", spell)[0].CharacterMinLevel) == int(LEVELS[spell]), "%d is learned at %d" % [spell, LEVELS[spell]])
		check(row.TestSpell == false and row.IconID > 0 and preload("res://scripts/ui/source523_skill_buff_images.gd").describe_skill(record).get("status", "") != "host_skill_binding_missing", "%d is no test row and has its icon row" % spell)
	for old: String in GUNNER.FORMER:
		check(bool(catalog.by_id[old].get("runtime_blocked", false)) and not catalog.original_spell_bound(catalog.by_id[old]), "%s stays blocked under its old name" % old)
	for link: Dictionary in SOURCE.related("GameClassSpellGroupChangeSpell", "SpellClassID", GUNNER.MAGIC):
		var bullet: int = read_value(int(link.ChangedSpellClassID), "SpellLearnCheckByID")
		check(GUNNER.BULLETS.has(bullet) and GUNNER.BULLETS[bullet][0] == int(link.ChangedSpellClassID), "매지컬 샷 becomes %d with %d" % [link.ChangedSpellClassID, bullet])

## The rows as this suite expects them; a different pack fails here first.
func original_values() -> void:
	for expected: Array in [[17964, "SpellDamageBase", 150], [17964, "SpellDamageDiceNumber", 20], [17964, "SpellDamageDiceSpotCount", 10], [17964, "SpellWeaponBasedDamage", 1], [17964, "SpellAttackType", 2],
			[104561, "SpellDebuffMinDuration", 2], [104561, "SpellHitProbabilityBase", 1000000], [104561, "NextSpellDelay", 400], [104551, "SpellPlateInterval", 1000], [104551, "SpellPlateDuration", 3500],
			[104681, "SpellDebuffMinDuration", 3], [104681, "SpellDebuffMaxDuration", 5],
			[104691, "SpellDebuffMinDuration", 2], [104691, "SpellDebuffMaxDuration", 3],
			[104701, "SpellDebuffMinDuration", 2], [104701, "SpellDebuffMaxDuration", 5],
			[104771, "SpellDebuffMinDuration", 2], [104771, "SpellDebuffMaxDuration", 3],
			[104781, "SpellDamageBase", 200], [104781, "SpellDamageDiceNumber", 20], [104781, "SpellDamageDiceSpotCount", 20]]:
		check(read_value(expected[0], expected[1]) == expected[2] and GUNNER.number(expected[0], expected[1]) == expected[2], "%d %s = %d" % expected)
	node_rows()
	var steps: Array = GUNNER.stacks(83911)
	check(steps.map(func(step: Dictionary) -> int: return int(step.MoveSpeedPercentDecrease[0])) == [150000, 300000, 450000, 600000, 600000] and steps.map(func(step: Dictionary) -> int: return int(step.AttackSpeedPercentDecrease[0])) == [100000, 200000, 300000, 400000, 400000], "five 빙결 stacks")
	check(int(GUNNER.number(83921, "InvokeOption@18891", true)) == 100000 and int(GUNNER.number(83921, "SpellMaterialAmount", true)) == 100 and int(GUNNER.number(83921, "ElementalDamage@2", true)) == 10, "앱솔루트 제로 buff rows")
	for bonus: Array in [[1918101, 750000], [1918121, 1000000], [1918041, 8], [1918031, 83911]]: check(int(SOURCE.row("Bonus", bonus[0]).Value) == bonus[1], "Bonus %d = %d" % bonus)
	for reload: Array in [[17424, 5000.0], [104641, 8000.0], [104651, 8000.0], [104661, 8000.0], [104671, 8000.0]]: check(GUNNER._reload(reload[0]) == reload[1], "%d reloads in %d ms" % reload)

## The success rows no *Bonus table links (추정, gunner_spells523 NODES): each
## is of the type it is read as, linked by nothing, and has these values.
func node_rows() -> void:
	var linked: Dictionary = {}
	for table: String in ["SpellBonus", "BuffBonus", "BuffStackBonus"]:
		for link: Dictionary in SOURCE.rows(table): linked[int(link.BonusID)] = true
	for nodes: Dictionary in [GUNNER.NODES, GUNNER.READY_NODES]:
		for spell: int in nodes:
			for field: String in nodes[spell]:
				var types: Array = ["SpellBuffDuration", "SpellDebuffMinDuration"] if field == "time" else [GUNNER.NODE_TYPES[field]]
				for bonus: int in (nodes[spell][field] if nodes[spell][field] is Array else [nodes[spell][field]]):
					if bonus == 0: continue
					check(not linked.has(bonus) and types.has(SOURCE.row("BonusType", int(SOURCE.row("Bonus", bonus).BonusTypeID)).Name), "Bonus %d is an unlinked %s of %d" % [bonus, types, spell])
	for expected: Array in [[GUNNER.GRAB, false, [350000, 275000, 700000, 5, 0], [350000, 380000, 400000, 430000, 460000]], [GUNNER.HORROR, false, [400000, 0, 700000, 5, 1], [400000]],
			[GUNNER.STUN, false, [650000, 200000, 700000, 3, 1], [650000, 660000, 680000, 700000, 720000]], [GUNNER.CANCEL, false, [300000, 200000, 700000, 5, 0], [300000]],
			[GUNNER.HARM, false, [400000, 350000, 990000, 5, 0], [400000, 410000, 420000, 430000, 440000]], [GUNNER.HARM, true, [500000, 350000, 990000, 5, 0], [500000, 510000, 520000, 530000, 540000]],
			[GUNNER.BARRIER, false, [500000, 0, 990000, 1, 1], [500000]], [GUNNER.BARRIER, true, [700000, 0, 990000, 1, 1], [700000]],
			[GUNNER.COUNTER, false, [500000, 0, 990000, 3, 1], [500000, 510000, 520000, 530000, 540000]], [GUNNER.COUNTER, true, [700000, 0, 990000, 3, 1], [700000, 710000, 720000, 730000, 740000]]]:
		var got: Array = ["base", "min", "max", "mr", "by_level"].map(func(field: String) -> int: return GUNNER.success(expected[0], field, 0, expected[1]))
		check(got == expected[2] and range(expected[3].size()).map(func(at: int) -> int: return GUNNER.success(expected[0], "base", at, expected[1])) == expected[3], "%d chance rows, 레디 투 파이어 %s: %s" % [expected[0], expected[1], got])
	for spell: int in [GUNNER.HARM, GUNNER.COUNTER]:
		for ready: bool in [false, true]: check(range(5).map(func(at: int) -> int: return GUNNER.success(spell, "time", at, ready)) == [5, 6, 7, 8, 9], "%d lasts 5~9 s" % spell)
	# The success-test rows of the same bullets.
	check(read_value(105761, "SpellHitProbabilityBase") == GUNNER.success(GUNNER.GRAB, "base", 4) and read_value(105771, "SpellHitProbabilityBase") == GUNNER.success(GUNNER.CANCEL, "base") and read_value(105781, "SpellHitProbabilityBase") == GUNNER.success(GUNNER.HORROR, "base") and read_value(105791, "SpellHitProbabilityBase") == GUNNER.success(GUNNER.STUN, "base", 4), "as the rows 105761~105791")

func _book_spec(item: int) -> Dictionary:
	return STACK.profile(CASH.native_record(world, item)).get("spec", {})

func books() -> void:
	know([])
	for sold: Array in SOLD:
		know(LEVELS.keys().filter(func(spell: int) -> bool: return GUNNER.REQUIRES.get(sold[0], 0) == spell), 90)
		var goods: Dictionary = SOURCE.row("MerchantGoods", sold[1])
		check(int(goods.ItemClassID) == sold[2] and world.source_shop.book_own_skill_problem(sold[2]).is_empty(), "%d: the merchant's book %d is not hidden" % [sold[0], sold[2]])
		check(BOOK.resolve(catalog.source523, _book_spec(sold[2])).get("local_skill_id") == id(sold[0]), "%d: its book teaches it" % sold[0])
		check(catalog.by_id[id(sold[0])].source_bag_book and not HOST_BOOKS.is_book(catalog.by_id[id(sold[0])]), "%d: sold only as the original book" % sold[0])
		world.gold = 2000000000
		var quote: Dictionary = world.source_shop.quote_merchant(sold[1], 1)
		evidence["quote %d" % sold[0]] = [quote.get("ok", false), str(quote.get("reason", "")), quote.get("price", quote.get("total", null))]
		check(not str(quote.get("reason", "")).contains("스킬"), "%d: no skill reason refuses the sale: %s" % [sold[0], quote.get("reason", "")])
	for dropped: Array in DROPPED:
		var record: Dictionary = catalog.by_id[id(dropped[0])]
		check(BOOK.resolve(catalog.source523, _book_spec(dropped[1])).get("local_skill_id") == id(dropped[0]) and not SOURCE.related("NpcItemDropView", "ItemClassID", dropped[1]).is_empty(), "%d: its dropped book teaches it" % dropped[0])
		if dropped[0] == GUNNER.CLEAR:
			check(not HOST_BOOKS.is_book(record), "클리어 샷 has no target here and is not sold")
			continue
		know(LEVELS.keys().filter(func(spell: int) -> bool: return GUNNER.REQUIRES.get(dropped[0], 0) == spell), 90)
		var offer: Array = HOST_BOOKS.offers(world).filter(func(row: Dictionary) -> bool: return row.host_skill_id == id(dropped[0]))
		if not check(offer.size() == 1 and int(offer[0].price) == 1000 + 450 * int(LEVELS[dropped[0]]), "%d: the skill merchant sells its 교본" % dropped[0]): continue
		world.gold = int(offer[0].price)
		check(HOST_BOOKS.buy(world, id(dropped[0])).ok and world.gold == 0 and HOST_BOOKS.try_use(world, str(record.book_name)) and catalog.owned(record), "%d: bought, read, learned" % dropped[0])
	# Level and the skill it builds on.
	know([GUNNER.MAGIC], 64)
	check(catalog.reason(catalog.by_id[id(GUNNER.HORROR)], true) == "Lv.65 필요", "호러 needs level 65")
	know([], 90)
	check(catalog.reason(catalog.by_id[id(GUNNER.STUN)], true).contains("매지컬 샷") and catalog.reason(catalog.by_id[id(GUNNER.BREAK_BARRIER)], true).contains("브레이크 샷"), "the bullets need 매지컬 샷, the breaks 브레이크 샷")
	# The original dropped book itself, from the bag.
	know([], 90)
	var native: Dictionary = CASH.native_record(world, 98244)
	world.inventory[native.name] = 1
	check(BOOK.use(world, native, _book_spec(98244)) and catalog.owned(catalog.by_id[id(GUNNER.BREAK)]) and int(world.inventory.get(native.name, 0)) == 0, "a 브레이크 샷 book from the bag: " + world.hud.message_label.text)

func former_names() -> void:
	know([])
	var old: Dictionary = {}
	for former: String in GUNNER.FORMER: old[former] = 1
	var saved: Dictionary = catalog.export_state()
	saved.learned = old.duplicate()
	catalog.import_state({"original_skill_state":saved})
	for former: String in GUNNER.FORMER:
		check(int(catalog.learned.get(former, 0)) == 1 and catalog.owned(catalog.by_id[id(GUNNER.FORMER[former])]), "%s learned: %d known, the old id kept" % [former, GUNNER.FORMER[former]])
	check(not catalog.owned(catalog.by_id[id(GUNNER.MAGIC)]) and not catalog.owned(catalog.by_id[id(GUNNER.BREAK)]) and catalog.export_state().keys() == saved.keys(), "nothing else is learned, the same save fields")

func costs_and_ranges() -> void:
	for expected: Array in [[GUNNER.ICE, 3, 40, 8.0, 320.0, 288.0], [GUNNER.MAGIC, 20, 100, 8.0, 320.0, 320.0], [GUNNER.BREAK, 10, 40, 5.0, 320.0, 320.0]]:
		know(LEVELS.keys())
		var name: String = str(catalog.by_id[id(expected[0])].name)
		var got: Dictionary = skill(expected[0])
		check([int(got.mp), int(got["items"][STONE]), float(got.cooldown), float(got.range)] == [expected[1], expected[2], expected[3], expected[4]], "%s costs and range %s" % [name, [got.mp, got.items, got.cooldown, got.range]])
		world.equipped_items = {"weapon":{"name":"검증 핸드캐넌", "slot":"weapon", "type":"핸드캐넌", "attackRangeCells":9}}
		world._invalidate_equipment_static()
		check(float(skill(expected[0]).range) == expected[5], "%s with a 핸드캐넌: %s" % [name, skill(expected[0]).range])
		world.equipped_items = {"weapon":{"name":"검증 활", "slot":"weapon", "type":"활", "attackRangeCells":10}}
		world._invalidate_equipment_static()
		check(not skills.ready(catalog.by_id[id(expected[0])], true) and str(world.hud.message_label.text).contains("무기"), "%s not with a bow: %s" % [name, world.hud.message_label.text])
		know(LEVELS.keys())
		var target: TwilightMonster = spawn(Vector2(330, 0))
		world.selected_monster = target
		check(not skills.cast(catalog.by_id[id(expected[0])]) and world.mp == full_mp and world.inventory[STONE] == 100000, "%s: too far costs nothing" % name)
		target.global_position = world.player.global_position + Vector2(200, 0)
		world.inventory[STONE] = expected[2] - 1
		check(not skills.cast(catalog.by_id[id(expected[0])]) and world.mp == full_mp and str(world.hud.message_label.text).contains(STONE), "%s: too few 정제석: %s" % [name, world.hud.message_label.text])
		world.inventory[STONE] = expected[2]
		if not check(skills.cast(catalog.by_id[id(expected[0])]), "%s is cast: %s" % [name, world.hud.message_label.text]): continue
		check(world.mp == full_mp - world.STAT_EFFECTS523.skill_mp(world, {"mp":expected[1]}) and int(world.inventory[STONE]) == 0 and is_equal_approx(float(world.skill_cooldowns[name]), expected[3] * world._skill_cooldown_factor()), "%s pays %d MP, %d 정제석 and waits %.1f s: %s" % [name, expected[1], expected[2], expected[3], world.skill_cooldowns.get(name)])
		check(str(world.pending_attack.get("kind", "")) == "ranged" and world.pending_attack.get("original_skill", {}).get("id") == id(expected[0]), "%s is a shot at its target" % name)
		var row: Dictionary = skill(expected[0]).source523_effect_row
		check(int(row.get("EffectSpriteID", 0)) == {GUNNER.ICE:27693, GUNNER.MAGIC:16376, GUNNER.BREAK:16543}[expected[0]] and int(row.EffectExplosionSpriteID) == {GUNNER.ICE:27701, GUNNER.MAGIC:16456, GUNNER.BREAK:16456}[expected[0]], "%s flies and bursts with its original sprites: %s" % [name, row.get("ID")])

func ice_launcher() -> void:
	know([GUNNER.ICE])
	var target: TwilightMonster = spawn(Vector2(150, 0))
	var near: TwilightMonster = spawn(Vector2(150, 140))
	var far: TwilightMonster = spawn(Vector2(150, 160))
	var damage: Array = []
	for i: int in 40:
		damage.append(lost([target, near, far], land.bind(GUNNER.ICE, target)))
		if i < 39: calm(target)
	check(damage.any(func(hit: Array) -> bool: return hit[0] >= 170) and damage.any(func(hit: Array) -> bool: return hit[1] >= 170) and damage.all(func(hit: Array) -> bool: return hit[2] == 0), "damage to the target and 3 cells around it: %s" % [damage.slice(0, 4)])
	check(damage.all(func(hit: Array) -> bool: return hit[0] == 0 or hit[0] >= 170), "weapon attack + 150 + 20d10")
	check(gunner.is_chilled(target) and gunner.is_chilled(near) and not gunner.is_chilled(far), "both are chilled")
	check(is_equal_approx(target.source_523_speed_factor(), 0.8), "20%% slower: %s" % target.source_523_speed_factor())
	target.attack_cooldown = 1.0
	skills.tick(0.5)
	check(is_equal_approx(target.attack_cooldown, 1.1), "and attacks come 20%% slower: %s" % target.attack_cooldown)
	check(gunner.fields.size() == 1, "a chill field is left")
	# The field opens at 0.4 s and pulses each second for 3.5 s.
	var pulses: Array = []
	for step: int in 45:
		calm_keep_fields(near)
		near.global_position = target.global_position
		skills.tick(0.1)
		if gunner.is_chilled(near): pulses.append(step)
	evidence["field pulses (0.1 s steps)"] = pulses
	check(pulses.size() == 3 and gunner.fields.is_empty(), "it chills once a second and closes: %s" % [pulses])
	# Leaving the area ends the chill after 2 s.
	calm(target)
	check(gunner.chill(target), "chilled")
	skills.tick(1.9)
	check(gunner.is_chilled(target), "still at 1.9 s")
	skills.tick(0.2)
	check(not gunner.is_chilled(target) and is_equal_approx(target.source_523_speed_factor(), 1.0) and gunner.enemies.is_empty(), "gone after 2 s")
	# A slower enemy than the caster: by level only.
	target.monster_level = 90
	about(range(2000).filter(func(_i: int) -> bool: return gunner.chill(target)).size(), 2000, 1.0, "chill at equal level")
	target.ice_resistance = 40
	about(range(2000).filter(func(_i: int) -> bool: return gunner.chill(target)).size(), 2000, 0.6, "chill against 40 ice resistance")
	target.ice_resistance = 0
	calm(target)

func calm_keep_fields(target: TwilightMonster) -> void:
	var kept: Array = gunner.fields.duplicate()
	gunner.clear()
	gunner.fields = kept
	target.source_option_debuffs.clear()

func bullets() -> void:
	var cases: Array = [
		[GUNNER.GRAB, "hold", 0.35, 3.0, 5.0], [GUNNER.HORROR, "fear", 0.40, 2.0, 3.0], [GUNNER.STUN, "stun", 0.65, 2.0, 5.0]]
	for entry: Array in cases:
		know([GUNNER.MAGIC, entry[0]])
		var target: TwilightMonster = spawn(Vector2(150, 0))
		target.monster_level = 90
		target.magic_resistance = 0
		target.set(entry[1] + "_resistance", 0) # a bare monster resists 5 %
		var landed: int = 0
		var times: Array = []
		var damage: int = 0
		for i: int in 1500:
			calm(target)
			damage = maxi(damage, lost([target], land.bind(GUNNER.MAGIC, target))[0])
			var left: float = float(target.get(entry[1] + "_remaining"))
			if left <= 0.0: continue
			landed += 1
			times.append(left)
		about(landed, 1500, entry[2], "매지컬 샷 " + entry[1])
		check(times.min() >= entry[3] and times.max() <= entry[4] and times.max() - times.min() > 0.5, "%s for %.1f~%.1f s: %s~%s" % [entry[1], entry[3], entry[4], times.min(), times.max()])
		check(damage >= 50, "and 40 + 10d10 damage: %d" % damage)
	# 호러: slower, and ranged hits hurt 15 % more; not melee.
	know([GUNNER.MAGIC, GUNNER.HORROR])
	var feared: TwilightMonster = spawn(Vector2(150, 0))
	feared.monster_level = 90
	for i: int in 200:
		if feared.is_feared(): break
		land(GUNNER.MAGIC, feared)
	check(feared.is_feared() and is_equal_approx(feared.source_523_speed_factor(), 0.5), "feared at half speed")
	check(skills.received_damage(1000, feared, "ranged") == 1150 and skills.received_damage(1000, feared, "melee") == 1000 and skills.received_damage(1000, feared, "magic") == 1000, "+15% ranged damage only")
	skills.tick(3.1)
	check(is_equal_approx(feared.source_523_speed_factor(), 1.0) and skills.received_damage(1000, feared, "ranged") == 1000, "over with the fear")
	# MR of the target lowers 그랩, its floor is 27.5 %; levels do not.
	know([GUNNER.MAGIC, GUNNER.GRAB])
	var warded: TwilightMonster = spawn(Vector2(150, 0))
	warded.magic_resistance = 60
	check(is_equal_approx(gunner.row_chance(GUNNER.GRAB, warded), 0.32), "60 MR: %s" % gunner.row_chance(GUNNER.GRAB, warded))
	warded.magic_resistance = 500
	check(is_equal_approx(gunner.row_chance(GUNNER.GRAB, warded), 0.275), "never below its minimum")
	# By level: SpellHitProbabilityMultiplier %p (스턴 3, 호러 5) for each level.
	for case: Array in [[70, 0.70, 0.70], [88, 0.70, 0.50], [90, 0.65, 0.40], [95, 0.50, 0.15], [110, 0.20, 0.0]]:
		warded.monster_level = case[0]
		check(is_equal_approx(gunner.row_chance(GUNNER.STUN, warded), case[1]) and is_equal_approx(gunner.row_chance(GUNNER.HORROR, warded), case[2]), "스턴 and 호러 at 90 against %d: %s %s" % [case[0], gunner.row_chance(GUNNER.STUN, warded), gunner.row_chance(GUNNER.HORROR, warded)])
	# 캔슬레이션 takes good, cancellable buffs only.
	know([GUNNER.MAGIC, GUNNER.CANCEL])
	var target: TwilightMonster = spawn(Vector2(150, 0))
	target.magic_resistance = 0
	var cancellable: Dictionary = _some_buff(true, false)
	var kept: Dictionary = _some_buff(true, true)
	var bad: Dictionary = _some_buff(false, false)
	var removed: int = 0
	for i: int in 1500:
		_give(target, [cancellable, kept, bad])
		land(GUNNER.MAGIC, target)
		var left: Array = _held(target)
		if left.size() == 3: continue
		removed += 1
		if left != [int(kept.ID), int(bad.ID)]:
			check(false, "캔슬레이션 left %s" % [left])
			break
	about(removed, 1500, 0.30, "매지컬 샷 캔슬레이션")

func _some_buff(good: bool, immune: bool) -> Dictionary:
	for row: Dictionary in SOURCE.rows("BuffClass"):
		if bool(row.IsGood) == good and bool(row.IsImmuneToCancellation) == immune and int(row.BuffGroupID) == 5 or (int(row.ID) == HARM_BUFF and good and not immune and not bool(row.IsImmuneToCancellation)): return row
	for row: Dictionary in SOURCE.rows("BuffClass"):
		if bool(row.IsGood) == good and bool(row.IsImmuneToCancellation) == immune: return row
	return {}

func _give(target: TwilightMonster, rows: Array) -> void:
	world.patch523_npc_spells.extensions.actor_buffs[target.get_instance_id()] = rows.map(func(row: Dictionary) -> Dictionary: return {"actor":weakref(target), "life":target.life_id, "generation":world.combat_generation, "source":row, "id":int(row.ID), "remaining":30.0})

func _held(target: TwilightMonster) -> Array:
	return world.patch523_npc_spells.extensions.actor_buffs.get(target.get_instance_id(), []).map(func(entry: Dictionary) -> int: return int(entry.id))

func bullet_choice() -> void:
	know([GUNNER.MAGIC])
	var target: TwilightMonster = spawn(Vector2(150, 0))
	world.selected_monster = target
	check(not skills.cast(catalog.by_id[id(GUNNER.MAGIC)]) and str(world.hud.message_label.text).contains("매지컬 샷 계열") and world.mp == full_mp, "no bullet learned: " + world.hud.message_label.text)
	check(not skills.auto_wants(catalog.by_id[id(GUNNER.MAGIC)], target), "nor by AUTO")
	know([GUNNER.MAGIC, GUNNER.GRAB, GUNNER.CANCEL])
	target = spawn(Vector2(150, 0))
	check(gunner.bullet_for(target) == GUNNER.GRAB, "not chosen: a learned one is fired")
	target.status_immunities = ["hold"]
	check(gunner.bullet_for(target) == GUNNER.CANCEL, "one it is not immune to")
	target.status_immunities = []
	check(world._cast_job_skill(id(GUNNER.CANCEL), true) and gunner.bullet_for(target) == GUNNER.CANCEL and world._quickslot_toggle_state(catalog.by_id[id(GUNNER.CANCEL)]) == 1, "a press on 캔슬레이션 chooses it: " + world.hud.message_label.text)
	check(world._cast_job_skill(id(GUNNER.GRAB), true) and gunner.bullet_for(target) == GUNNER.GRAB and world._quickslot_toggle_state(catalog.by_id[id(GUNNER.CANCEL)]) == 0, "그랩 instead")
	check(world.mp == full_mp and world.inventory[STONE] == 100000 and world.skill_cooldowns.is_empty(), "choosing is free")
	check(not skills.auto_wants(catalog.by_id[id(GUNNER.GRAB)], target), "AUTO never flips the choice")
	check(world._cast_job_skill(id(GUNNER.GRAB), true) and gunner._learned_bullets().all(func(bullet: int) -> bool: return not skills.toggles.has(id(bullet))), "again: no choice")

func breaks() -> void:
	var rows: Dictionary = {}
	for buff: int in [HARM_BUFF, ANCIENT_HARM, BARRIER_BUFF, COUNTER_BUFF]: rows[buff] = SOURCE.row("BuffClass", buff)
	var all: Array = [rows[HARM_BUFF], rows[BARRIER_BUFF], rows[COUNTER_BUFF]]
	var fire: String = catalog.source523.record_for_spell(GUNNER.READY)
	check(catalog.by_id.has(fire) and str(catalog.by_id[fire].name) == "레디 투 파이어", "59924 is 레디 투 파이어")
	for entry: Array in [[[GUNNER.BREAK], [0.4, 0.0, 0.0]], [[GUNNER.BREAK, GUNNER.BREAK_BARRIER], [0.4, 0.5, 0.0]], [[GUNNER.BREAK, GUNNER.BREAK_BARRIER, GUNNER.BREAK_COUNTER], [0.4, 0.5, 0.5]],
			[[GUNNER.BREAK, GUNNER.BREAK_BARRIER, GUNNER.BREAK_COUNTER, GUNNER.READY], [0.5, 0.7, 0.7]]]:
		know(entry[0].filter(func(spell: int) -> bool: return spell != GUNNER.READY))
		if entry[0].has(GUNNER.READY): catalog.learned[fire] = 1
		var target: TwilightMonster = spawn(Vector2(150, 0))
		target.monster_level = 90
		target.magic_resistance = 0
		var gone: Array = [0, 0, 0]
		for i: int in 1000:
			gunner.clear()
			_give(target, all)
			var before: int = target.hp
			land(GUNNER.BREAK, target)
			var held: Array = _held(target)
			for index: int in 3: gone[index] += int(not held.has(int(all[index].ID)))
			if target.hp != before: check(false, "브레이크 샷 deals no damage")
		for index: int in 3:
			if entry[1][index] > 0.0: about(gone[index], 1000, entry[1][index], "브레이크 %s of %s" % [["이뮨 투 함", "앱솔루트 배리어", "카운터"][index], entry[0]])
			else: check(gone[index] == 0, "%s keeps the %s buff" % [entry[0], ["이뮨 투 함", "앱솔루트 배리어", "카운터"][index]])
	know([GUNNER.BREAK])
	var preview = world.player.original_source_preview
	for effect: int in [67461, 67681]: evidence["success sprite of %d drawn" % effect] = preview.notify_current_source_spell_event(SOURCE.row("SpellClass", effect), "success", world.player.global_position, 0)
	var target: TwilightMonster = spawn(Vector2(150, 0))
	for i: int in 200:
		_give(target, [rows[HARM_BUFF], rows[ANCIENT_HARM]])
		land(GUNNER.BREAK, target)
		if not gunner.enemies.is_empty(): break
	check(_held(target) == [ANCIENT_HARM], "이뮨 투 함(에이션트) is not broken: %s" % [_held(target)])
	check(gunner.blocks_buff(target, rows[HARM_BUFF]) and not gunner.blocks_buff(target, rows[ANCIENT_HARM]) and not gunner.blocks_buff(target, rows[COUNTER_BUFF]), "no new 이뮨 투 함")
	skills.tick(4.9)
	check(gunner.blocks_buff(target, rows[HARM_BUFF]), "for 5 s")
	skills.tick(0.2)
	check(not gunner.blocks_buff(target, rows[HARM_BUFF]), "then again")

## The enhancement stage of a skill's card picks its own row of chance and time.
func stages() -> void:
	know([GUNNER.MAGIC, GUNNER.GRAB, GUNNER.STUN, GUNNER.BREAK])
	var cards: Dictionary = world.skill_cards523.state.cards
	var before: Dictionary = cards.duplicate(true)
	var target: TwilightMonster = spawn(Vector2(150, 0))
	target.monster_level = 90
	target.magic_resistance = 0
	check([GUNNER.GRAB, GUNNER.STUN, GUNNER.BREAK].all(func(spell: int) -> bool: return gunner.stage(spell) == 0), "stage 0 without an enhanced card")
	for spell: int in [GUNNER.GRAB, GUNNER.STUN, GUNNER.BREAK]: cards[str(GUNNER.SPELLS[spell][1])] = {"level":3, "exp":0}
	check(gunner.stage(GUNNER.GRAB) == 3 and is_equal_approx(gunner.row_chance(GUNNER.GRAB, target, 3), 0.43), "그랩 at stage 3: %d" % gunner.stage(GUNNER.GRAB))
	world._cast_job_skill(id(GUNNER.STUN), true)
	# 70 % at stage 3, and 6 of the target's 40 resistance are ignored.
	target.stun_resistance = 40
	var landed: int = 0
	for i: int in 2000:
		calm(target)
		land(GUNNER.MAGIC, target)
		landed += int(target.stun_remaining > 0.0)
	about(landed, 2000, 0.70 * 0.66, "스턴 at stage 3 against 40 resistance")
	target.stun_resistance = 0
	for i: int in 200:
		gunner.clear()
		land(GUNNER.BREAK, target)
		if not gunner.enemies.is_empty(): break
	skills.tick(7.9)
	check(gunner.blocks_buff(target, SOURCE.row("BuffClass", HARM_BUFF)), "브레이크 샷 holds 8 s at stage 3")
	skills.tick(0.2)
	check(not gunner.blocks_buff(target, SOURCE.row("BuffClass", HARM_BUFF)), "and no longer")
	skills.toggles.clear()
	world.skill_cards523.state.cards = before

## Bosses, immunities and the reach of the burst.
func cold_limits() -> void:
	know([GUNNER.ZERO, GUNNER.ICE])
	var boss: TwilightMonster = spawn(Vector2(150, 0))
	boss.monster_level = 90
	boss.is_boss = true
	for i: int in 200:
		if gunner.stack_frost(boss, 1.0) and gunner.frost_stacks(boss) == 2: break
	check(gunner.frost_stacks(boss) == 2, "two stacks on a boss")
	var time: float = 8.0 * float(skills.status.rules.boss_duration_factor)
	var ends: Array = []
	for i: int in 100:
		skills.tick(0.1)
		if gunner.frost_stacks(boss) < 2 - ends.size(): ends.append((i + 1) * 0.1)
	evidence["boss stacks end at"] = ends
	check(time < 8.0 and ends.size() == 2 and absf(ends[0] - time) < 0.15 and absf(ends[1] - 2.0 * time) < 0.25 and is_equal_approx(boss.source_523_speed_factor(), 1.0), "a boss's stacks last %.1f s each: %s" % [time, ends])
	var target: TwilightMonster = spawn(Vector2(150, 0))
	target.monster_level = 90
	target.status_immunities = ["slow"]
	check(gunner.chill(target) and gunner.stack_frost(target, 1.0) and is_equal_approx(target.source_523_speed_factor(), 1.0), "a slow-immune enemy keeps its speed")
	target.attack_cooldown = 1.0
	skills.tick(0.5)
	check(is_equal_approx(target.attack_cooldown, 1.0), "and its attacks")
	calm(target)
	target.status_immunities = []
	target.stun_resistance = 100
	for i: int in 20: gunner.stack_frost(target, 1.0)
	check(gunner.frost_stacks(target) == 5 and not gunner.is_frozen(target) and not target.is_stunned(), "100 stun resistance is never frozen")
	target.stun_resistance = 0
	# 104781 CastRange 15 = 480 px.
	for reach: Array in [[470.0, true], [490.0, false]]:
		calm(target)
		target.global_position = world.player.global_position + Vector2(150, 0)
		gunner._enemy(target).frozen = 0.1
		target.global_position = world.player.global_position + Vector2(reach[0], 0)
		check((lost([target], skills.tick.bind(0.2))[0] > 0) == reach[1], "the burst at %d px: %s" % reach)

func absolute_zero() -> void:
	know([GUNNER.ZERO, GUNNER.ICE])
	var target: TwilightMonster = spawn(Vector2(150, 0))
	target.monster_level = 90
	var shot: Dictionary = skills.attack_context("ranged", false, true)
	check(skills.after_reduction_multiplier(shot) == 1.0 and gunner.element_damage("water") == 0.0 and not gunner.absolute_zero_on(), "OFF changes nothing")
	for i: int in 300: attack(target, "ranged")
	check(gunner.enemies.is_empty(), "and leaves no stack")
	check(world._cast_job_skill(id(GUNNER.ZERO), true) and gunner.absolute_zero_on() and world.inventory[STONE] == 99900 and world._quickslot_toggle_state(catalog.by_id[id(GUNNER.ZERO)]) == 1, "ON: " + world.hud.message_label.text)
	check(is_equal_approx(skills.after_reduction_multiplier(shot), 1.1) and skills.after_reduction_multiplier(skills.attack_context("melee", false, true)) == 1.0 and skills.after_reduction_multiplier(skills.attack_context("ranged", true, true)) == 1.0, "ranged normal attacks × 1.1")
	check(gunner.element_damage("water") == 10.0 and gunner.element_damage("fire") == 0.0 and world._source_elemental_flat_damage(target) == 10, "10 water damage")
	# 10 % per hit × 75 %, 100 % on a chilled target.
	for chilled: bool in [false, true]:
		var stacked: int = 0
		for i: int in 6000:
			gunner.clear()
			if chilled: gunner._enemy(target).chill = 2.0
			gunner.on_attack(target, shot, {})
			stacked += gunner.frost_stacks(target)
		about(stacked, 6000, 0.1 if chilled else 0.075, "a 빙결 stack per hit, chilled %s" % chilled)
	gunner.clear()
	var speeds: Array = []
	for i: int in 4:
		check(gunner.stack_frost(target, 1.0), "stack %d" % (i + 1))
		speeds.append(snappedf(target.source_523_speed_factor(), 0.01))
	check(str(speeds) == "[0.85, 0.7, 0.55, 0.4]", "slower with each stack: %s" % [speeds])
	target.attack_cooldown = 1.0
	skills.tick(0.5)
	check(is_equal_approx(target.attack_cooldown, 1.2), "attacks 40%% slower at four: %s" % target.attack_cooldown)
	skills.tick(7.6)
	check(gunner.frost_stacks(target) == 3, "one stack less after 8 s: %d" % gunner.frost_stacks(target))
	gunner.stack_frost(target, 1.0)
	check(gunner.stack_frost(target, 1.0) and gunner.is_frozen(target) and target.is_stunned() and gunner.frost_stacks(target) == 0, "the fifth freezes")
	check(not gunner.stack_frost(target, 1.0), "no stack on a frozen target")
	check(gunner.strengthen(target, 1000, shot) == 1100 and gunner.strengthen(target, 1000, skills.attack_context("magic", true, true)) == 1000, "a frozen target takes × 1.1 of normal shots")
	var left: float = float(gunner.enemies[target.get_instance_id()].frozen)
	check(left >= 2.0 and left <= 3.0, "for 2~3 s: %s" % left)
	check(lost([target], skills.tick.bind(left - 0.05))[0] == 0, "nothing until it ends")
	var burst: int = lost([target], skills.tick.bind(0.1))[0]
	check(burst >= 220 and not gunner.is_frozen(target), "then the burst: weapon + 200 + 20d20 = %d" % burst)
	check(gunner.stack_frost(target, 1.0) and gunner.frost_stacks(target) == 1, "and stacks start again")
	# Counters: their own chance, 50 % more on a frozen target.
	var passed: Callable = func() -> int: return range(4000).filter(func(_i: int) -> bool: return gunner.ignores_counter(target, 1891, {"channel":"ranged", "by_spell":false})).size()
	gunner.clear()
	about(passed.call(), 4000, 0.0375, "a counter passed")
	gunner._enemy(target).frozen = 2.0
	about(passed.call(), 4000, 0.5375, "a counter passed while frozen")
	check(not gunner.ignores_counter(target, 1891, {"channel":"melee", "by_spell":false}), "guns only")
	# 아이스 런처 with it ON: one stack on the aimed target only.
	gunner.clear()
	var near: TwilightMonster = spawn(Vector2(180, 0))
	near.monster_level = 90
	land(GUNNER.ICE, target)
	check(gunner.frost_stacks(target) == 1 and gunner.frost_stacks(near) == 0 and gunner.is_chilled(near), "아이스 런처 stacks on its target only")
	# A stun-immune or ice-immune enemy is never frozen, a boss rarely.
	gunner.clear()
	target.status_immunities = ["ice"]
	check(not gunner.stack_frost(target, 1.0) and not gunner.chill(target), "ice immunity")
	target.status_immunities = []
	# 래피드 샷 is a weapon attack: its hits are 빙결 탄환 too.
	var rapid: Dictionary = catalog.record_for("래피드 샷")
	gunner.clear()
	gunner.begin_hit(rapid)
	check(is_equal_approx(skills.after_reduction_multiplier({}), 1.1), "래피드 샷 × 1.1")
	gunner.end_hit()
	check(skills.after_reduction_multiplier({}) == 1.0, "other skills not")
	var tries: int = 0
	for i: int in 6000:
		gunner.clear()
		gunner.on_attack(target, {}, rapid)
		tries += gunner.frost_stacks(target)
	about(tries, 6000, 0.075, "a stack per 래피드 샷 hit")
	gunner.clear()
	for i: int in 500: gunner.on_attack(target, {}, catalog.by_id[id(GUNNER.ICE)])
	check(gunner.enemies.is_empty(), "no other skill")
	check(world._cast_job_skill(id(GUNNER.ZERO), true) and not gunner.absolute_zero_on(), "OFF again")

func zero_upkeep() -> void:
	know([GUNNER.ZERO])
	world.inventory[STONE] = 99
	check(not world._cast_job_skill(id(GUNNER.ZERO), true) and not gunner.absolute_zero_on() and world.inventory[STONE] == 99, "not with 99 정제석: " + world.hud.message_label.text)
	world.inventory[STONE] = 350
	check(world._cast_job_skill(id(GUNNER.ZERO), true) and world.inventory[STONE] == 250, "100 at once")
	var counts: Array = []
	for i: int in 30:
		skills.tick(0.101)
		if i % 10 == 9: counts.append([int(world.inventory.get(STONE, 0)), gunner.absolute_zero_on()])
	evidence["앱솔루트 제로 정제석 per second"] = counts
	check(counts[0] == [150, true] and counts[1] == [50, true] and counts[2] == [50, false], "100 each second, OFF when they run out: %s" % [counts])
	check(str(world.hud.message_label.text).contains("OFF"), "and says so: " + world.hud.message_label.text)

## 정제석 that cannot be taken never keep it ON for free.
func zero_needs_payment() -> void:
	know([GUNNER.ZERO])
	var locks: Dictionary = world.ui_preferences.get("item_locks", {}).duplicate()
	var instances: Dictionary = world.item_instances.duplicate()
	var native: Dictionary = CASH.native_record(world, 75204)
	var granted: Dictionary = STACK.stage_grant(native, 20000, instances, {"kind":"source523_existing_shop_material", "item_class_id":75204, "inventory_key":STONE})
	if not check(granted.get("ok", false), "an original 정제석 stack: %s" % granted.get("reason", "")): return
	world.inventory[STONE] = 50
	world.inventory[native.name] = 20000
	world.item_instances = granted.item_instances
	world.mark_ownership_changed()
	var held: Callable = func() -> int: return int(world.inventory.get(STONE, 0)) + int(world.inventory.get(native.name, 0))
	check(world._cast_job_skill(id(GUNNER.ZERO), true) and gunner.absolute_zero_on() and held.call() == 19950, "ON with both kinds: %d, %s" % [held.call(), world.hud.message_label.text])
	for i: int in 3: skills.tick(1.0)
	check(gunner.absolute_zero_on() and held.call() == 19650, "100 a second from the original stack: %d" % held.call())
	# The plain ones locked: the open original stack pays (user decision 2026-12-31).
	gunner.clear()
	skills.toggles.clear()
	world.inventory[STONE] = 50
	if not world.ui_preferences.has("item_locks"): world.ui_preferences["item_locks"] = {}
	world.ui_preferences.item_locks[STONE] = true
	check(world._cast_job_skill(id(GUNNER.ZERO), true) and gunner.absolute_zero_on() and held.call() == 19600 and world.inventory[STONE] == 50, "ON from the open stack only: %d, %s" % [held.call(), world.hud.message_label.text])
	gunner.clear()
	skills.toggles.clear()
	world.inventory[native.name] += 100
	for uid: String in world.item_instances:
		if str(world.item_instances[uid].get("name", "")) == native.name: world.ui_preferences.item_locks[native.name + "@@@" + uid] = true
	world.ui_preferences.item_locks[native.name] = true
	# Both locked: the payment is refused, so it is not turned ON ...
	check(not world._cast_job_skill(id(GUNNER.ZERO), true) and not gunner.absolute_zero_on() and held.call() == 19700 and str(world.hud.message_label.text).contains("잠겨"), "not ON when nothing is paid: " + world.hud.message_label.text)
	# ... and one that was ON goes OFF at the next second.
	skills.toggles[id(GUNNER.ZERO)] = true
	skills.tick(1.0)
	check(not gunner.absolute_zero_on() and held.call() == 19700 and str(world.hud.message_label.text).contains("OFF"), "OFF when nothing is paid: " + world.hud.message_label.text)
	world.ui_preferences["item_locks"] = locks
	# A save in progress is asked again at once and paid.
	skills.toggles[id(GUNNER.ZERO)] = true
	STACK.busy = true
	skills.tick(1.0)
	check(gunner.absolute_zero_on() and held.call() == 19700, "a save in progress only delays it")
	STACK.busy = false
	skills.tick(0.01)
	check(gunner.absolute_zero_on() and held.call() == 19600, "paid right after: %d" % held.call())
	skills.toggles.clear()
	world.inventory.erase(native.name)
	world.item_instances = instances
	world.mark_ownership_changed()

func clear_shot() -> void:
	know([GUNNER.CLEAR])
	check(int(SOURCE.row("SpellClass", GUNNER.CLEAR).TargetKindID) == 601 and str(SOURCE.row("TargetKind", 601).Name) == "PCPartyButMEforClearShot", "클리어 샷 is for a party member other than oneself")
	check(not world._cast_job_skill(id(GUNNER.CLEAR), true) and str(world.hud.message_label.text).contains("파티원") and world.mp == full_mp and world.inventory[STONE] == 100000 and world.skill_cooldowns.is_empty(), "refused with its reason, free: " + world.hud.message_label.text)
	check(not world._quickslot_auto_allowed({"kind":"skill", "id":id(GUNNER.CLEAR)}), "not in AUTO")

func entry_points() -> void:
	know(LEVELS.keys())
	var target: TwilightMonster = spawn(Vector2(150, 0))
	for spell: int in [GUNNER.ICE, GUNNER.MAGIC, GUNNER.BREAK, GUNNER.ZERO, GUNNER.GRAB, GUNNER.CANCEL, GUNNER.HORROR, GUNNER.STUN]:
		check(world._quickslot_registration_error("skill", id(spell)).is_empty() and world._quickslot_registration_error("skill_auto", id(spell)).is_empty(), "%d goes into a quick slot and AUTO" % spell)
	for spell: int in [GUNNER.BREAK_BARRIER, GUNNER.BREAK_COUNTER]:
		check(not world._quickslot_registration_error("skill", id(spell)).is_empty() and catalog.owned(catalog.by_id[id(spell)]), "%d is passive" % spell)
	for spell: int in [GUNNER.ICE, GUNNER.MAGIC, GUNNER.BREAK]:
		know(LEVELS.keys())
		target = spawn(Vector2(150, 0))
		world.selected_monster = target
		var name: String = str(catalog.by_id[id(spell)].name)
		world.quickslots[0] = {"kind":"skill", "id":name, "skill_id":id(spell), "auto":false}
		world._on_quickslot_pressed(0)
		check(world.pending_attack.get("original_skill", {}).get("id") == id(spell), "%s from a quick slot tap: %s" % [name, world.hud.message_label.text])
		world.pending_attack.clear()
		world.player.cancel_attack()
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
		world.quickslots[0].auto = true
		# AUTO needs what an automatic shot needs: a bullet in the gun.
		world.equipped_ammo = "총알"
		world.ammo_unequipped = false
		world.inventory[world._current_ammo_name()] = 100
		check(world._run_auto_combat_quickslots() and world.pending_attack.get("original_skill", {}).get("id") == id(spell), "%s from an AUTO slot" % name)
		# The real marker: the shot flies and its landing runs the skill.
		var before: int = target.damage_hit_count
		if not world.pending_attack.has("original_skill"): continue
		# A shot may miss (5 %): fire again until one has landed.
		for shot: int in 8:
			skills.launch_at_marker(world.pending_attack.duplicate(true), target)
			for i: int in 60: world.combat_flights._physics_process(0.05)
			if target.damage_hit_count > before or not gunner.enemies.is_empty(): break
		if spell != GUNNER.BREAK: check(target.damage_hit_count > before or not gunner.enemies.is_empty(), "%s lands" % name)
		world.pending_attack.clear()
		world.player.cancel_attack()
		world.quickslots[0] = {}
	know(LEVELS.keys())
	world.quickslots[0] = {"kind":"skill", "id":"앱솔루트 제로", "skill_id":id(GUNNER.ZERO), "auto":false}
	world._sync_quickslot_toggle(world.quickslots[0], true)
	check(gunner.absolute_zero_on(), "앱솔루트 제로 pulled down is ON")
	world._sync_quickslot_toggle(world.quickslots[0], false)
	check(not gunner.absolute_zero_on(), "and OFF")
	world.quickslots[0] = {}
	world.hud.open_skills_workspace(id(GUNNER.ICE))
	var view: Variant = world.hud.get("skills_view")
	check(is_instance_valid(view) and str(view.selected.get("id", "")) == id(GUNNER.ICE), "the skill window shows 아이스 런처")
	if world.hud.workspace.visible: world.hud._close_workspace()

func survives_a_save() -> void:
	know(LEVELS.keys())
	world._cast_job_skill(id(GUNNER.STUN), true)
	world._cast_job_skill(id(GUNNER.ZERO), true)
	var state: Dictionary = skills.export_state()
	var fields: Array = state.keys()
	skills.toggles.clear()
	skills.import_state(JSON.parse_string(JSON.stringify(state)))
	check(gunner.absolute_zero_on() and bool(skills.toggles.get(id(GUNNER.STUN), false)) and fields == ["local_design", "toggles", "shields", "summon", "source523_toggles", "stackable523"], "the choice and ON are kept in the existing switches: %s" % [fields])
	skills.toggles.clear()

func unlearned_costs_nothing() -> void:
	know([])
	var target: TwilightMonster = spawn(Vector2(40, 0))
	for i: int in 50: attack(target, "ranged")
	check(gunner.enemies.is_empty() and gunner.fields.is_empty() and catalog.combat_proc_records().all(func(record: Dictionary) -> bool: return not record.has("gunner523")), "no state and no proc record without the skills")
	var shot: Dictionary = skills.attack_context("ranged", false, true)
	var started: int = Time.get_ticks_usec()
	for i: int in 10000:
		gunner.strengthen(target, 100, shot)
		gunner.after_reduction(shot)
		gunner.element_damage("water")
		gunner.on_attack(target, shot, {})
		gunner.begin_hit({})
		gunner.end_hit()
	evidence["usec per hit, unlearned"] = (Time.get_ticks_usec() - started) / 10000.0
	check(float(evidence["usec per hit, unlearned"]) < 60.0, "a hit without them costs next to nothing: %s us" % evidence["usec per hit, unlearned"])

# ------------------------------------------- what 앱솔루트 제로 does for the others

const RAPID := 17324
const SNIPE := 17264
const DEUS := 67221
const PEACEMAKER := 67021
const SHIELD := 54353
const DASH := 17514
const TROOPER := 60583
const CHARGING := 18004

func bound(spell: int) -> String: return catalog.source523.record_for_spell(spell)

func know_too(spells: Array, bounds: Array) -> void:
	know(spells)
	for spell: int in bounds: catalog.learned[bound(spell)] = 1
	world._invalidate_equipment_static()
	world.mp = world._effective_max_mp()

func set_zero(on: bool) -> void: skills.toggles[id(GUNNER.ZERO)] = on

## [type, value, condition] of each base row of a spell or buff, less some types.
func row_set(owner: int, less: Array, buff: bool = false) -> Array:
	var result: Array = []
	for link: Dictionary in SOURCE.related("BuffBonus" if buff else "SpellBonus", "BuffClassID" if buff else "SpellClassID", owner):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		var name: String = str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)
		if int(link.MinSpellLevel) == 0 and not less.has(name): result.append("%s=%d@%d" % [name, bonus.Value, bonus.BonusApplicationTargetID])
	result.sort()
	return result

## The ON rows against the OFF rows this game already runs: only what is listed
## as different may differ.
func link_rows() -> void:
	var entry: Dictionary = PROCS.data()[bound(SNIPE)]
	for option: Dictionary in entry.options:
		for part: Dictionary in [option, option["with"][bound(DEUS)]]:
			for row: Variant in part.on_zero.cast_rows: check(read_value(int(row), "SpellStackCount") == int(part.every) and read_value(int(row), "SpellStackSpellClassID") == int(part.on_zero.spell), "%d: every %d casts of %d" % [part.on_zero.spell, part.every, row])
			for index: int in part.cast_rows.size(): check(row_set(int(part.cast_rows[index]), ["SpellStackSpellClassID", "AmmoEffectSpriteIDForSpell"]) == row_set(int(part.on_zero.cast_rows[index]), ["SpellStackSpellClassID", "AmmoEffectSpriteIDForSpell"]), "%d is %d with other pictures" % [part.on_zero.cast_rows[index], part.cast_rows[index]])
			check(row_set(int(part.waves[0].spell), ["DistanceAttackClassID", "NextSpellClassID"]) == row_set(int(part.on_zero.spell), ["DistanceAttackClassID", "NextSpellClassID"]) and read_value(int(part.on_zero.spell), "NextSpellClassID") == 105868, "%d has the numbers of %d and runs 105868" % [part.on_zero.spell, part.waves[0].spell])
	check(row_set(105868, []) == ["SpellClassID=105858@0", "SpellClassID=53962@0"], "105868: the 3 s of 53962 and the stack 105858")
	for pair: Array in [[104621, 104841], [104801, 104851], [104811, 104861], [104901, 104911], [104921, 104931], [104941, 104951]]: check(row_set(pair[0], ["AmmoEffectSpriteIDForSpell", "SpellStackCountToOriginal", "SpellLevelFrom"]) == row_set(pair[1], ["AmmoEffectSpriteIDForSpell", "SpellStackCountToOriginal", "SpellLevelFrom"]), "래피드 샷 %d is %d with other pictures" % pair)
	for pair: Array in [[60563, 105571], [105451, 105591], [105411, 105581]]: check(row_set(pair[0], []) == row_set(pair[1], []), "대시 %d is %d" % pair)
	for pair: Array in [[67741, 105611, 69421, 84331, 10000], [71313, 105621, 70833, 84341, 9000]]:
		check(read_value(pair[0], "SpellBuffDuration") == 5 and read_value(pair[1], "SpellBuffDuration") == 5 and int(SOURCE.row("SpellClass", pair[0]).CastDelay) == pair[4] and int(SOURCE.row("SpellClass", pair[1]).CastDelay) == pair[4], "그레시안 실드 %d keeps the time and reuse of %d" % [pair[1], pair[0]])
		check(row_set(pair[2], ["ShieldID"], true).is_empty() and row_set(pair[3], ["ShieldID"], true) == ["MagicDamageReductionPercent=100000@0", "MeleeDamageReductionPercent=100000@0", "RangeDamageReductionPercent=100000@0"], "and adds 10 % less damage of each kind")
	check([84201, 84451].map(func(buff: int) -> Array: return row_set(buff, [], true)) == [["EquipLoadedSpellBullet=21@1"], ["EquipLoadedSpellBullet=21@2"]] and float(SOURCE.row("LoadedSpellBullet", 21).ReloadDelay) == 10000.0, "one or two dash bullets, 10 s each")
	var both: Dictionary = SOURCE.row("SpellNode", 6591)
	check([int(both.ConditionValue), int(SOURCE.row("SpellNode", int(both.ParentID)).ConditionValue)].map(func(card: int) -> int: return int(SOURCE.row("BuffCard", card).SpellClassID)) == [GUNNER.ZERO, TROOPER], "the node asks for both 대시(트루퍼) and 앱솔루트 제로")
	var linked: Dictionary = {}
	for table: String in ["SpellBonus", "BuffBonus", "BuffStackBonus", "ChargeEffectBonus"]:
		for link: Dictionary in SOURCE.rows(table): linked[int(link.BonusID)] = true
	for field: String in gunner.FROST_ROWS: check(not linked.has(gunner.FROST_ROWS[field]) and SOURCE.row("BonusType", int(SOURCE.row("Bonus", gunner.FROST_ROWS[field]).BonusTypeID)).Name == GUNNER.NODE_TYPES[field], "Bonus %d is an unlinked %s" % [gunner.FROST_ROWS[field], field])
	for bullet: int in gunner.CHARGED:
		for step: int in 2:
			var rows: Array = gunner.CHARGED[bullet][step]
			for at: int in rows.size():
				var bonus: Dictionary = SOURCE.row("Bonus", rows[at])
				check(not linked.has(rows[at]) and SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name == "SpellHitProbabilityBase" and int(bonus.Value) - GUNNER.success(bullet, "base", at) == 30000 * (step + 1), "Bonus %d: step %d of %d at stage %d is 3 points a step" % [rows[at], step + 1, bullet, at])
			check(rows.size() == GUNNER.NODES[bullet].base.size(), "%d: one row per stage" % bullet)

func snipe(target: TwilightMonster) -> int:
	var rapid: Dictionary = catalog.resolve(catalog.by_id[bound(RAPID)])
	var before: int = fired(bound(SNIPE) + ":snipe")
	for shot: int in 10:
		skills.impact(rapid, target, target.life_id)
		if fired(bound(SNIPE) + ":snipe") > before: return shot + 1
	return 0

func sniping_with_zero() -> void:
	for deus: bool in [false, true]:
		know_too([GUNNER.ZERO], [RAPID, SNIPE] + ([DEUS] if deus else []))
		catalog.stat("hp")
		var target: TwilightMonster = spawn(Vector2(150, 0))
		target.monster_level = 90
		var option: Dictionary = {}
		for row: Dictionary in procs.options(): if str(row.key).ends_with(":snipe"): option = row
		if not check(not option.is_empty(), "the sniping option"): return
		var sums: Array = []
		for on: bool in [false, true]:
			set_zero(on)
			var stacked: int = 0
			var total: int = 0
			world.rng.seed = 11
			for i: int in 3000:
				gunner.clear()
				total += lost([target], procs._run.bind(option, target))[0]
				stacked += gunner.frost_stacks(target)
			sums.append(total / 3000.0)
			if on: about(stacked, 3000, 0.15, "a 빙결 stack per 데스 스나이핑, 데우스 %s" % deus)
			else: check(stacked == 0 and gunner.enemies.is_empty() and is_same(gunner.sniping(option), option), "OFF: none")
			var shown: Dictionary = gunner.sniping(option).skill.get("source523_effect_row", {})
			check(int(shown.get("ID", 0)) == ((104881 if deus else 104871) if on else 0), "ON shows its own row: %s" % shown.get("ID", 0))
		evidence["데스 스나이핑 damage OFF, ON, 데우스 %s" % deus] = sums
		check(absf(sums[0] - sums[1]) < sums[0] * 0.02, "the same damage: %s" % [sums])
		gunner.clear()
		set_zero(true)
		var got: Array = [snipe(target), snipe(target)]
		check(got == ([5, 5] if deus else [10, 10]), "every %d casts as before: %s" % [5 if deus else 10, got])
	# No lock: a boss under nothing but certain stacks moves most of the time.
	var boss: TwilightMonster = spawn(Vector2(150, 0))
	boss.monster_level = 90
	boss.is_boss = true
	gunner.clear()
	var frozen: int = 0
	for i: int in 1200:
		if i % 10 == 0: gunner.stack_frost(boss, 1.0)
		skills.tick(0.1)
		boss.stun_remaining = maxf(0.0, boss.stun_remaining - 0.1)
		frozen += int(gunner.is_frozen(boss))
	evidence["boss frozen, 0.1 s steps of 1200 with a sure stack each second"] = frozen
	check(frozen > 0 and frozen < 360, "a boss is not held: %d of 1200" % frozen)
	set_zero(false)
	for i: int in 400: skills.tick(0.1)
	check(gunner.enemies.is_empty() and is_equal_approx(boss.source_523_speed_factor(), 1.0), "and all of it ends")

func taken(attacker: TwilightMonster) -> Array:
	return ["melee", "ranged", "magic"].map(func(kind: String) -> int:
		var before: int = int(skills.shields[bound(SHIELD)].amount) if skills.shields.has(bound(SHIELD)) else 0
		var left: int = skills.incoming_damage(attacker, kind, 1000)
		return left + before - (int(skills.shields[bound(SHIELD)].amount) if skills.shields.has(bound(SHIELD)) else 0))

func raise_shield(attacker: TwilightMonster) -> bool:
	skills.shields.clear()
	for i: int in 400:
		world.skill_cooldowns.clear()
		skills.trigger("on_damaged", attacker)
		if skills.shields.has(bound(SHIELD)): return true
	return false

func shield_with_zero() -> void:
	know_too([GUNNER.ZERO], [SHIELD])
	catalog.stat("hp")
	var attacker: TwilightMonster = spawn(Vector2(40, 0))
	world.hp = 100000
	var bare: Array = taken(attacker)
	set_zero(false)
	if not check(raise_shield(attacker), "the shield comes"): return
	var before: Dictionary = skills.shields[bound(SHIELD)].duplicate()
	skills.shields[bound(SHIELD)].amount = 100000
	var off: Array = taken(attacker)
	set_zero(true)
	check(taken(attacker) == off, "turned ON later: this shield stays as it was")
	check(not skills.export_state().shields[bound(SHIELD)].has("guard"), "and is saved as before")
	skills.import_state(JSON.parse_string(JSON.stringify(skills.export_state())))
	check(skills.shields.has(bound(SHIELD)) and gunner.guard_percent("melee") == 0.0, "a load with the switch ON adds nothing to it")
	check(raise_shield(attacker) and skills.shields[bound(SHIELD)] == before.merged({"guard":true}), "the same amount and time ON: %s" % [before])
	skills.shields[bound(SHIELD)].amount = 100000
	var on: Array = taken(attacker)
	evidence["1000 damage: no shield, OFF, ON"] = [bare, off, on]
	check(off == bare and range(3).all(func(i: int) -> bool: return absi(bare[i] - on[i] - 100) <= 1), "10 %% less of each kind: %s, %s, %s" % [bare, off, on])
	set_zero(false)
	check(taken(attacker) == on, "for that shield's time")
	var state: Dictionary = JSON.parse_string(JSON.stringify(skills.export_state()))
	var old: Dictionary = state.duplicate(true)
	old.shields[bound(SHIELD)].erase("guard")
	skills.import_state(old)
	check(skills.shields.has(bound(SHIELD)) and gunner.guard_percent("melee") == 0.0, "a save without the mark opens, without it")
	skills.import_state(state)
	check(skills.shields.has(bound(SHIELD)) and gunner.guard_percent("melee") == 10.0, "and kept over a load, with the switch OFF by then")
	set_zero(true)
	skills.shields[bound(SHIELD)].remaining = 0.05
	skills.tick(0.1)
	check(taken(attacker) == bare and gunner.guard_percent("melee") == 0.0, "nothing after it: %s" % [taken(attacker)])
	# Used up by damage: the same.
	check(raise_shield(attacker), "again")
	skills.shields[bound(SHIELD)].amount = 1
	taken(attacker)
	check(taken(attacker) == bare, "nothing once it is used up")
	skills.shields.clear()
	set_zero(false)

## The MP a cast of `raw` takes: INT saves 2/3 % a point, the saved MP rounded down.
func paid_mp(raw: int) -> int:
	return raw - int(raw * int(world._effective_attribute("INT") * 2 / 3.0) / 100.0)

## Seconds a dash may be used at in 40 s, pressed all the time.
func dashes(on: bool) -> Array:
	var at: Array = []
	var record: Dictionary = catalog.by_id[bound(DASH)]
	var start: Vector2 = world.player.global_position
	set_zero(on)
	gunner._dash_missing = 0.0
	for tick: int in 400:
		world.inventory["명예 코인"] = 100
		world.mp = 60
		if skills.ready(record):
			world.player.global_position = start
			if check(skills.cast(record), "대시: " + world.hud.message_label.text) and check(world.mp == 60 - paid_mp(30) and int(world.inventory["명예 코인"]) == 88, "30 MP less what INT saves and 12 coins each: %d, %s" % [world.mp, world.inventory["명예 코인"]]): at.append(tick / 10.0)
		for key: String in world.skill_cooldowns.keys(): world.skill_cooldowns[key] = maxf(0.0, float(world.skill_cooldowns[key]) - 0.1)
		world.skill_global_cooldown = maxf(0.0, world.skill_global_cooldown - 0.1)
		set_zero(false)
		skills.tick(0.1)
		set_zero(on)
	world.player.global_position = start
	return at

func dash_bullets() -> void:
	for sets: Array in [[[], [DASH, TROOPER]], [[GUNNER.ZERO], [DASH]], [[GUNNER.ZERO], [DASH, TROOPER]]]:
		know_too(sets[0], sets[1])
		catalog.stat("hp")
		var wait: float = float(catalog.resolve(catalog.by_id[bound(DASH)]).cooldown) * world._skill_cooldown_factor()
		for on: bool in [false, true]:
			if on and sets[0].is_empty(): continue
			world.skill_cooldowns.clear()
			world.skill_global_cooldown = 0.0
			var at: Array = dashes(on)
			evidence["대시 at, learned %s %s, ON %s" % [sets[0], sets[1], on]] = at
			var both: bool = not sets[0].is_empty() and sets[1].size() == 2
			check(wait > 9.0 and at.size() == (5 if both else 4) and at[1] < (1.0 if both else 100.0) and absf(at[-1] - at[-2] - wait) <= 0.21, "%s dashes, one more each %.1f s: %s" % ["two" if both else "single", wait, at])
	# A load brings the bullets of its own character, not the last one's.
	var record: Dictionary = catalog.by_id[bound(DASH)]
	gunner._dash_missing = 2.0
	skills.import_state({})
	check(gunner._dash_missing == 0.0, "no wait saved: both bullets")
	world.skill_cooldowns[str(record.name)] = 4.0
	skills.import_state({})
	check(is_equal_approx(gunner._dash_missing, 1.0 + 4.0 / skills.cooldown_seconds(catalog.resolve(record))), "4 s left: none, one of them in 4 s: %s" % gunner._dash_missing)
	skills.tick(4.0)
	check(is_equal_approx(gunner._dash_missing, 1.0), "and it is there when the wait ends: %s" % gunner._dash_missing)
	gunner._dash_missing = 0.0
	world.inventory.erase("명예 코인")
	world.skill_cooldowns.clear()

func charging() -> void:
	know_too([GUNNER.MAGIC, GUNNER.STUN], [CHARGING])
	var target: TwilightMonster = spawn(Vector2(150, 0))
	target.monster_level = 90
	target.magic_resistance = 0
	world.selected_monster = target
	var record: Dictionary = catalog.by_id[id(GUNNER.MAGIC)]
	var refresh: Callable = func() -> void:
		world.pending_attack.clear()
		world.player.cancel_attack()
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
		world.mp = world._effective_max_mp()
		world.inventory[STONE] = 1000
	# AUTO shoots at once, as before.
	refresh.call()
	check(skills.cast(record, false) and not world.pending_attack.original_skill.has("charged523"), "AUTO does not charge")
	# Every press but a held one is a shot at once, step 0.
	refresh.call()
	check(skills.cast(record) and not world.pending_attack.original_skill.has("charged523") and gunner._charge.is_empty(), "a press shoots at once")
	for step: int in 3:
		refresh.call()
		var mp: int = world.mp
		check(gunner.hold(0.0) == 1 and world.pending_attack.is_empty() and world.mp == mp and world.inventory[STONE] == 1000 and not gunner.auto_wants(record, target) and not skills.cast(record, false), "holding starts the charge, free, and AUTO waits: " + world.hud.message_label.text)
		skills.tick([0.85, 0.95, 1.85][step])
		check(world.pending_attack.is_empty(), "still in hand")
		gunner.release()
		check(int(world.pending_attack.get("original_skill", {}).get("charged523", -1)) == step and gunner._charge.is_empty() and world.mp == mp - paid_mp(20) and int(world.inventory[STONE]) == 900, "letting go shoots it, paid once: step %s" % world.pending_attack.get("original_skill", {}).get("charged523"))
	# The last step waits FinalStepMaxStepTime, then shoots by itself.
	var wait: float = float(SOURCE.related("ChargeBonus", "ChargeID", read_value(GUNNER.BULLETS[GUNNER.STUN][0], "ChargeID")).filter(func(row: Dictionary) -> bool: return int(row.Step) == 2)[0].FinalStepMaxStepTime) / 1000.0
	refresh.call()
	gunner.hold(0.0)
	skills.tick(1.8 + wait - 0.05)
	check(wait == 3.0 and world.pending_attack.is_empty() and not gunner._charge.is_empty(), "held for %s s more" % wait)
	skills.tick(0.06)
	check(int(world.pending_attack.get("original_skill", {}).get("charged523", 0)) == 2 and gunner._charge.is_empty() and int(world.inventory[STONE]) == 900, "then it shoots by itself: " + world.hud.message_label.text)
	# A refused shot says why, costs nothing and ends the charge.
	var near: Vector2 = target.global_position
	for reason: String in ["materials", "distance"]:
		refresh.call()
		gunner.hold(0.0)
		skills.tick(1.0)
		var mp: int = world.mp
		if reason == "materials": world.inventory[STONE] = 0
		else: target.global_position = near + Vector2(3000, 0)
		world.hud.message_label.text = ""
		gunner.release()
		check(world.pending_attack.is_empty() and world.mp == mp and gunner._charge.is_empty() and int(world.inventory[STONE]) == (0 if reason == "materials" else 1000) and not str(world.hud.message_label.text).is_empty(), "%s: refused: %s" % [reason, world.hud.message_label.text])
		target.global_position = near
	# Off the slot nothing shoots, not even the full charge.
	for full: bool in [false, true]:
		refresh.call()
		gunner.hold(0.0)
		gunner.hold_outside(true)
		skills.tick(1.0)
		if full: skills.tick(5.0)
		else: gunner.release()
		check(gunner._charge.is_empty() and world.pending_attack.is_empty() and world.inventory[STONE] == 1000, "off the slot, full %s: nothing" % full)
	# An attack in progress: the charge begins after it, and the shot let go of
	# waits for it, at its step, no longer than that same time.
	for ends: bool in [true, false]:
		refresh.call()
		world.pending_attack = {"test":true}
		check(gunner.hold(0.0) == 0 and gunner._charge.is_empty(), "not yet")
		world.pending_attack.clear()
		gunner.hold(0.0)
		skills.tick(1.0)
		world.pending_attack = {"test":true}
		gunner.release()
		skills.tick(wait - 0.1)
		check(not gunner._charge.is_empty() and world.inventory[STONE] == 1000, "it waits for the attack in progress")
		if ends: world.pending_attack.clear()
		skills.tick(0.2)
		check(gunner._charge.is_empty() and int(world.pending_attack.get("original_skill", {}).get("charged523", 0)) == int(ends) and int(world.inventory[STONE]) == (900 if ends else 1000), "it ended %s: %s" % [ends, world.hud.message_label.text])
	# A stun, death or a change of map ends it.
	for by: String in ["stun", "death", "map"]:
		refresh.call()
		check(gunner.hold(0.0) == 1, "held again")
		var hp: int = world.hp
		match by:
			"stun": world.player.apply_stun(1.0)
			"death": world.hp = 0
			"map": world._clear_combat_actions()
		skills.tick(0.1)
		gunner.release()
		check(gunner._charge.is_empty() and world.pending_attack.is_empty() and world.inventory[STONE] == 1000, "%s ends it, free: %s" % [by, world.hud.message_label.text])
		world.player.stun_remaining = 0.0
		world.hp = hp
	world.selected_monster = null
	target.global_position = world.player.global_position + Vector2(3000, 0)
	refresh.call()
	check(gunner.hold(0.0) == -1 and gunner._charge.is_empty(), "no target, no charge: " + world.hud.message_label.text)
	# 데우스 엑스 마키나 charges faster.
	catalog.learned[bound(DEUS)] = 1
	target.global_position = world.player.global_position + Vector2(150, 0)
	world.selected_monster = target
	refresh.call()
	check(gunner.hold(0.0) == 1 and is_equal_approx(gunner._charge.ends[1], 1.8 / 1.15), "%s s with 데우스" % [gunner._charge.get("ends")])
	# Added to the other reductions of the same kind, not divided again.
	var combat: RefCounted = world.halphas_star.combat
	world.equipped_items["weapon"]["source_card_charge_reduction_pct"] = 25.0
	world._invalidate_equipment_static()
	check(is_equal_approx(combat.step_seconds(900.0), 0.9 / 1.25) and is_equal_approx(combat.step_seconds(900.0, 15.0), 0.9 / 1.4), "25 and 15 are 40: %s" % combat.step_seconds(900.0, 15.0))
	gunner.clear()
	refresh.call()
	check(gunner.hold(0.0) == 1 and is_equal_approx(gunner._charge.ends[1], 1.8 / 1.4), "%s s with both" % [gunner._charge.get("ends")])
	# 고대 제국의 영웅 (Combination 541, CombinationBonus 901): 10 more of the same.
	var held: Array = [world.inventory, world.item_instances, world.card_draw_fusion.owned, world.card_collections.source_server_context()]
	var combo: Dictionary = world.combinations.rows.get(541, {})
	if check(not combo.is_empty(), "the combination 541"):
		var chosen: Dictionary = world.combinations.fresh_state()
		chosen.selected_id = 541
		COMBINED.fixture(world, combo)
		world.combinations.accept_load({"combination523":chosen})
		var helper: Object = COMBINED.new()
		helper.choose_context(world.combinations, combo)
		helper.free()
		world.combinations.invalidate()
		check(world.combinations.amount("DecreaseChargeStepTime") == float(SOURCE.row("Bonus", int(SOURCE.row("CombinationBonus", 901).BonusID)).Value), "it is chosen: %s" % world.combinations.evaluate(541))
		var with_it: Array = [combat.charge_reduction(), combat.charge_reduction(15.0), combat.step_seconds(1000.0)]
		world.inventory = held[0]; world.item_instances = held[1]; world.card_draw_fusion.owned = held[2]
		check(with_it[0] == 35.0 and with_it[1] == 50.0 and is_equal_approx(with_it[2], 1.0 / 1.35), "25 of the card, 15 of 데우스 and 10: %s" % [with_it])
		# The selection stands until ownership is next read: charge with it.
		gunner.clear()
		refresh.call()
		check(gunner.hold(0.0) == 1 and is_equal_approx(gunner._charge.ends[0], 0.9 / 1.5) and is_equal_approx(gunner._charge.ends[1], 1.8 / 1.5), "%s s with all three" % [gunner._charge.get("ends")])
		skills.tick(0.9 / 1.5 + 0.01)
		check(int(gunner._charge.get("shown", 0)) == 1 and world.hud.message_label.text.ends_with("1단계"), "the step it shows comes as early: " + world.hud.message_label.text)
		gunner.clear()
		world.card_collections.set_source_server_context(held[3])
		world.combinations.accept_load({"combination523":world.combinations.fresh_state()})
		check(combat.charge_reduction() == 25.0, "and without it 25 again")
	world.equipped_items["weapon"].erase("source_card_charge_reduction_pct")
	world._invalidate_equipment_static()
	gunner.clear()
	refresh.call()
	# Each step: 3 points more, up to the row's maximum, and the knockback.
	for bullet: int in [GUNNER.HORROR, GUNNER.GRAB, GUNNER.CANCEL, GUNNER.STUN]:
		know_too([GUNNER.MAGIC, bullet], [CHARGING])
		target = spawn(Vector2(150, 0))
		target.monster_level = 90
		target.magic_resistance = 0
		var chances: Array = range(3).map(func(step: int) -> float: return gunner.row_chance(bullet, target, 0, false, step))
		var base: float = GUNNER.success(bullet, "base") / 1000000.0
		evidence["%d success by charging step" % bullet] = chances
		check(range(3).all(func(step: int) -> bool: return is_equal_approx(chances[step], minf(0.7, base + 0.03 * step))), "%d: %s" % [bullet, chances])
	var shot: Dictionary = skill(GUNNER.MAGIC)
	for step: int in 3:
		target.global_position = world.player.global_position + Vector2(40, 0)
		shot["charged523"] = step
		skills.impact(shot, target, target.life_id)
		var moved: float = target.global_position.x - world.player.global_position.x - 40.0
		evidence["knockback, step %d" % step] = moved
		check(absf(moved - [0, 4, 8][step] * 32.0) < 9.0, "step %d: %d cells back: %s px" % [step, [0, 4, 8][step], moved])
	target.global_position = world.player.global_position + Vector2(200, 0)
	skills.impact(shot, target, target.life_id)
	check(target.global_position.x - world.player.global_position.x <= 320.5, "never past the rifle's 10 cells: %s" % (target.global_position.x - world.player.global_position.x))
	calm(target)
	target.is_boss = true
	target.global_position = world.player.global_position + Vector2(40, 0)
	skills.impact(shot, target, target.life_id)
	check(is_equal_approx(target.global_position.x - world.player.global_position.x, 40.0), "a boss is not pushed")
	target.is_boss = false
	calm(target)
	# Not learned: a press shoots at once.
	know([GUNNER.MAGIC, GUNNER.STUN])
	world.selected_monster = spawn(Vector2(150, 0))
	check(skills.cast(record) and world.pending_attack.has("original_skill") and not world.pending_attack.original_skill.has("charged523"), "without 차징 샷 a press shoots")
	refresh.call()

func touch(at: Vector2, pressed: bool, finger: int = 0, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)

func drag(at: Vector2, relative: Vector2, finger: int = 0) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = at
	event.relative = relative
	root.push_input(event, true)

## Real frames for `seconds`; the skills run on their time.
func rest(seconds: float) -> void:
	var before: int = Time.get_ticks_usec()
	var end: int = before + int(seconds * 1000000.0)
	while Time.get_ticks_usec() < end:
		await process_frame
		var now: int = Time.get_ticks_usec()
		skills.tick((now - before) / 1000000.0)
		before = now

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)

## The quick slot itself, with touches put into the viewport.
func charge_by_touch() -> void:
	var hud: Node = world.hud
	var pointer: Node = hud.pointer_transfer
	know_too([GUNNER.MAGIC, GUNNER.STUN, GUNNER.ICE], [CHARGING])
	var saved: Array = world.quickslots.duplicate(true)
	var visible: int = 2
	var slot: int = hud.quickslot_index(visible)
	var other: int = hud.quickslot_index(visible + 1)
	hud.quickslot_assignment_requested.emit(slot, "skill", id(GUNNER.MAGIC))
	hud.quickslot_assignment_requested.emit(other, "skill", id(GUNNER.ICE))
	for frame: int in 6: await process_frame
	var target: TwilightMonster = spawn(Vector2(150, 0))
	target.monster_level = 90
	var control: Control = hud.original_quickslot_control(visible)
	var at: Vector2 = center(control)
	var beside: Vector2 = center(hud.original_quickslot_control(visible + 1))
	evidence["touch"] = {"original slot":control != hud.v20_quickslot_buttons[visible], "at":str(at), "beside":str(beside)}
	var presses: Array = []
	var edits: Array = []
	var pressed: Callable = func(index: int) -> void: presses.append(index)
	var edited: Callable = func(action: String, from: int, _to: int) -> void: edits.append([action, from])
	hud.quickslot_pressed.connect(pressed)
	hud.quickslot_edit_requested.connect(edited)
	var ready: Callable = func() -> void:
		world.pending_attack.clear()
		world.player.cancel_attack()
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
		world.mp = world._effective_max_mp()
		world.inventory[STONE] = 1000
		world.selected_monster = target
		presses.clear()
		edits.clear()
	var shot: Callable = func() -> int: return int(world.pending_attack.get("original_skill", {}).get("charged523", 0)) if world.pending_attack.has("original_skill") else -1
	var idle: Callable = func() -> bool: return shot.call() == -1 and gunner._charge.is_empty() and int(world.inventory[STONE]) == 1000 and world.mp == world._effective_max_mp()
	# A tap: the shot leaves with the finger, as without 차징 샷.
	ready.call()
	touch(at, true)
	await rest(0.05)
	check(idle.call(), "nothing while the finger is down for a tap")
	touch(at, false)
	check(shot.call() == 0 and presses == [slot] and int(world.inventory[STONE]) == 900 and gunner._charge.is_empty() and pointer.pointer == -2, "a tap shoots at once, step 0: " + world.hud.message_label.text)
	# Held: the step at which it is let go.
	for held: Array in [[0.6, 0], [1.2, 1], [2.3, 2]]:
		ready.call()
		touch(at, true)
		await rest(held[0])
		check(shot.call() == -1 and not gunner._charge.is_empty() and int(world.inventory[STONE]) == 1000 and not pointer.preview.visible, "held %s s: charging, not picked up" % held[0])
		touch(at + Vector2(3, 4), false)
		check(shot.call() == held[1] and int(world.inventory[STONE]) == 900 and presses.is_empty() and gunner._charge.is_empty(), "let go after %s s: step %s" % [held[0], shot.call()])
	# Held on: it shoots by itself 3 s after the last step, once.
	ready.call()
	touch(at, true)
	await rest(4.5)
	check(shot.call() == -1 and not gunner._charge.is_empty(), "still held at 4.5 s")
	var started: int = Time.get_ticks_usec()
	for i: int in 1000: pointer._hold_charge()
	evidence["usec per frame while held"] = (Time.get_ticks_usec() - started) / 1000.0
	await rest(0.6)
	check(shot.call() == 2 and int(world.inventory[STONE]) == 900, "by itself after 4.8 s: step %s" % shot.call())
	world.pending_attack.clear()
	await rest(0.4)
	touch(at, false)
	check(shot.call() == -1 and int(world.inventory[STONE]) == 900 and presses.is_empty(), "the finger still down starts and shoots nothing more")
	# The pull that switches AUTO.
	ready.call()
	touch(at, true)
	await process_frame
	for step: int in range(1, 5):
		drag(at + Vector2(0, 5 * step), Vector2(0, 5))
		await process_frame
	touch(at + Vector2(0, 20), false)
	check(edits == [["auto_on", slot]] and bool(world.quickslots[slot].auto) and idle.call(), "a pull down switches AUTO, no charge: %s" % [edits])
	hud.quickslot_edit_requested.emit("auto_off", slot, -1)
	for frame: int in 6: await process_frame
	# Another finger on the stick, held before the slot or after it, with the
	# player's own physics: it walks, and the shot let go of or of itself lands.
	var player: Node2D = world.player
	var home: Vector2 = player.global_position
	var pad: Vector2 = center(hud.joystick)
	var pull: Vector2 = Vector2(0, hud.joystick.size.y * 0.3 * hud.joystick.get_global_transform_with_canvas().get_scale().y)
	var strikes: Array = []
	var struck: Callable = func(_sequence: int) -> void: strikes.append(player.global_position)
	player.attack_strike.connect(struck)
	player.set_physics_process(true)
	ready.call()
	touch(pad, true, 1)
	drag(pad + pull, pull, 1)
	await rest(0.6)
	var free: float = player.global_position.distance_to(home)
	check(free > 20.0, "the stick alone walks %s px" % free)
	evidence["walked in 0.6 s"] = {"free":free}
	# Another slot held still stops it, and a walk still cancels another skill.
	touch(beside, true, 0)
	await rest(0.1)
	var stood: Vector2 = player.global_position
	await rest(0.4)
	check(player.global_position.distance_to(stood) < 0.5, "another slot held stops the walk, as before")
	touch(beside, false, 0)
	world.pending_attack.clear()
	touch(beside, true, 0)
	await process_frame
	touch(beside, false, 0)
	check(shot.call() == 0, "a tap there while walking: " + world.hud.message_label.text)
	strikes.clear()
	await rest(0.6)
	check(shot.call() == -1 and strikes.is_empty(), "the walk cancels it, as before")
	touch(pad + pull, false, 1)
	for first: bool in [true, false]:
		for by_itself: bool in [false, true]:
			var label: String = "stick %s, %s" % ["first" if first else "second", "by itself" if by_itself else "let go"]
			var finger: int = 1 if first else 0
			ready.call()
			player.global_position = home
			target.global_position = home + Vector2(150, 0)
			await rest(0.1)
			if first:
				touch(pad, true, 0)
				drag(pad + pull, pull, 0)
			touch(at, true, finger)
			await rest(0.1)
			if not first:
				touch(pad, true, 1)
				drag(pad + pull, pull, 1)
			var from: Vector2 = player.global_position
			await rest(0.6)
			var walked: float = player.global_position.distance_to(from)
			evidence["walked in 0.6 s"][label] = walked
			check(walked > free * 0.7 and not gunner._charge.is_empty() and pointer.pointer == finger and player.has_manual_movement(), "%s: walks %s px while charging, %s without" % [label, walked, free])
			strikes.clear()
			for leg: int in (4 if by_itself else 1):
				pull = -pull
				drag(pad + pull, pull * 2.0, 1 - finger)
				await rest(0.8 if not by_itself else 0.9)
			if by_itself:
				var waited: float = 0.0
				while not gunner._charge.is_empty() and waited < 2.0:
					await rest(0.02)
					waited += 0.02
			else: touch(at, false, finger)
			var paid: int = 1000 - int(world.inventory[STONE])
			var step: int = shot.call()
			var before: Vector2 = target.global_position
			var stands: Vector2 = player.global_position
			check(paid == 100 and step == (2 if by_itself else 1), "%s: fired at step %s, %s paid" % [label, step, paid])
			while shot.call() != -1: await rest(0.02)
			check(strikes.size() == 1 and strikes[0].distance_to(stands) < 0.5, "%s: it leaves while the walk waits: %s, %s" % [label, strikes, stands])
			await rest(0.9)
			evidence["knocked back, " + label] = target.global_position.distance_to(before)
			check(target.global_position.distance_to(before) > 60.0, "%s: it lands: %s px back" % [label, target.global_position.distance_to(before)])
			check(player.global_position.distance_to(stands) > 20.0, "%s: then it walks on" % label)
			if by_itself: touch(at, false, finger)
			touch(pad + pull, false, 1 - finger)
			check(int(world.inventory[STONE]) == 900 and pointer.pointer == -2, "%s: one shot" % label)
	# Lifting the stick finger leaves the charge.
	ready.call()
	player.global_position = home
	target.global_position = home + Vector2(150, 0)
	touch(at, true)
	await rest(0.5)
	touch(pad, true, 1)
	touch(pad, false, 1)
	check(hud.joystick.value == Vector2.ZERO and not gunner._charge.is_empty(), "lifting that finger leaves the charge")
	touch(at, false, 0, true)
	player.attack_strike.disconnect(struck)
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.global_position = home
	# Pressed during the skill's own reuse time: the charge begins after it.
	var name: String = str(catalog.by_id[id(GUNNER.MAGIC)].name)
	check(gunner.REUSE_WAIT == float(SOURCE.related("ChargeBonus", "ChargeID", read_value(GUNNER.BULLETS[GUNNER.STUN][0], "ChargeID")).back().FinalStepMaxStepTime) / 1000.0 and float(skill(GUNNER.MAGIC).cooldown) > gunner.REUSE_WAIT, "3 of its %s s" % skill(GUNNER.MAGIC).cooldown)
	ready.call()
	world.skill_cooldowns[name] = 5.0
	touch(at, true)
	await rest(0.6)
	check(gunner._charge.is_empty() and not pointer.source.has("charge") and str(world.hud.message_label.text).contains("쿨 타임"), "a long rest refuses: " + world.hud.message_label.text)
	await rest(1.6)
	check(pointer.mode == "drag", "and the slot is picked up as any other")
	touch(at, false)
	check(idle.call() and presses.is_empty() and edits.is_empty(), "nothing used")
	for early: bool in [false, true]:
		ready.call()
		world.skill_cooldowns[name] = 0.6
		touch(at, true)
		await rest(2.2 if not early else 0.6)
		check(gunner._charge.is_empty() and pointer.mode == "pending" and not pointer.preview.visible, "it waits for the reuse time, not picked up")
		if early:
			touch(at, false)
			check(idle.call() and presses == [slot], "let go before its end: an ordinary press: " + world.hud.message_label.text)
			continue
		world.skill_cooldowns[name] = 0.0
		await rest(1.0)
		check(not gunner._charge.is_empty(), "then it charges: " + world.hud.message_label.text)
		touch(at, false)
		check(shot.call() == 1, "and shoots: step %s" % shot.call())
	# Let go off the slot: nothing, and no other slot is touched. Back on it: it shoots.
	for held: float in [1.2, 2.3]:
		ready.call()
		var before: Array = world.quickslots.duplicate(true)
		touch(at, true)
		await rest(held)
		drag(beside, beside - at)
		await rest(0.05)
		touch(beside, false)
		check(idle.call() and world.quickslots == before and edits.is_empty() and presses.is_empty(), "off the slot after %s s: canceled, no swap: %s" % [held, world.hud.message_label.text])
	ready.call()
	touch(at, true)
	await rest(1.2)
	drag(beside, beside - at)
	drag(at, at - beside)
	touch(at, false)
	check(shot.call() == 1, "back on the slot it shoots")
	# Broken off: a canceled touch, the app in the back, a window, death, a map change.
	for by: String in ["touch", "app", "window", "death", "map"]:
		ready.call()
		touch(at, true)
		await rest(1.0)
		check(not gunner._charge.is_empty(), "charging before " + by)
		match by:
			"touch": touch(at, false, 0, true)
			"app": pointer.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
			"window": hud.toggle_menu()
			"death": world.hp = 0
			"map": world._clear_combat_actions()
		await rest(0.1)
		var ended: bool = gunner._charge.is_empty()
		if by == "window": hud._close_workspace()
		world.hp = 1000
		touch(at, false)
		check(ended and idle.call() and pointer.pointer == -2, "%s: canceled, free: %s" % [by, world.hud.message_label.text])
	# No target: refused with its reason, and the slot can be picked up as before.
	ready.call()
	world.selected_monster = null
	target.global_position = world.player.global_position + Vector2(3000, 0)
	touch(at, true)
	await rest(1.0)
	check(idle.call() and not str(world.hud.message_label.text).is_empty(), "no target: " + world.hud.message_label.text)
	await rest(1.2)
	check(pointer.mode == "drag" and pointer.preview.visible, "it is picked up after 2 s")
	touch(beside, false)
	check(edits == [["swap", slot]] and presses.is_empty() and str(world.quickslots[other].get("skill_id", "")) == id(GUNNER.MAGIC), "and changes places: %s" % [edits])
	hud.quickslot_edit_requested.emit("swap", other, slot)
	target.global_position = world.player.global_position + Vector2(150, 0)
	for frame: int in 6: await process_frame
	# Another skill's slot, and 매지컬 샷 without 차징 샷: held, nothing; a tap uses it.
	for without: bool in [false, true]:
		if without:
			catalog.learned.erase(bound(CHARGING))
			world._invalidate_equipment_static()
		var where: Vector2 = at if without else beside
		var held_slot: int = slot if without else other
		ready.call()
		touch(where, true)
		await rest(1.0)
		check(gunner._charge.is_empty() and pointer.mode == "pending" and not pointer.source.has("charge"), "no charge on it, without %s" % without)
		touch(where, false)
		check(idle.call() and presses.is_empty() and edits.is_empty(), "a hold below 2 s still does nothing there")
		touch(where, true)
		await rest(2.2)
		check(pointer.mode == "drag" and pointer.preview.visible, "2 s picks it up")
		touch(where, false)
		check(idle.call() and presses.is_empty() and edits.is_empty(), "and putting it back changes nothing")
		touch(where, true)
		await process_frame
		touch(where, false)
		check(presses == [held_slot] and shot.call() == 0 and not world.pending_attack.original_skill.has("charged523"), "a tap uses it: " + world.hud.message_label.text)
	hud.quickslot_pressed.disconnect(pressed)
	hud.quickslot_edit_requested.disconnect(edited)
	world.quickslots = saved
	world._publish_player_quickslot_hud()
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.skill_cooldowns.clear()
	gunner.clear()

## The rows and the actual sprites, with the pack's own action index.
func zero_pictures() -> void:
	original_domains()
	for row: Array in [[gunner.ON_PICTURE, "CasterEffectSpriteID", 27644], [gunner.SHOT_PICTURE, "AmmoExplosionSpriteIDByCasterBuff", 27648], [gunner.FROZEN_SHOT_PICTURE, "AmmoExplosionSpriteIDByTargetBuff", 27652]]:
		var bonus: Dictionary = SOURCE.row("Bonus", row[0])
		check(int(bonus.Value) == row[2] and SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name == row[1] and SOURCE.related("BuffBonus", "BonusID", row[0])[0].BuffClassID == 83921, "Bonus %d is %s %d of 83921" % row)
	var status: Callable = func() -> Dictionary: return world.player.original_source_preview.source_effect_status
	var drawn: Callable = func() -> int: return int(status.call().get("sprite_id", 0)) if status.call().get("ok", false) else 0
	know_too([GUNNER.ZERO], [RAPID, PEACEMAKER])
	world._update_hud()
	world._cast_job_skill(id(GUNNER.ZERO), true)
	check(drawn.call() == 27644, "27644 when it is turned ON: %s" % status.call())
	var target: TwilightMonster = spawn(Vector2(150, 0))
	target.monster_level = 90
	check(gunner.shot_explosion(target, target.global_position) and drawn.call() == 27648, "27648 where a shot lands: %s" % status.call())
	gunner._enemy(target).frozen = 2.0
	check(gunner.shot_explosion(target, target.global_position) and drawn.call() == 27652, "27652 on a frozen target: %s" % status.call())
	gunner.clear()
	# Every branch of 래피드 샷's nodes with the card of 피스메이커 asks for its
	# buff 83961 on the caster, then its debuff 84001 on the target.
	var asked: Array = [0, 0]
	var open: Array = [691]
	while not open.is_empty():
		var node: Dictionary = SOURCE.row("SpellNode", open.pop_back())
		for next: String in ["TrueNodeID", "FalseNodeID"]: if int(node[next]) > 0: open.append(int(node[next]))
		if int(node.ConditionTypeID) == 11 or int(SOURCE.row("BuffCard", int(node.ConditionValue)).get("SpellClassID", 0)) != PEACEMAKER: continue
		var caster: Dictionary = SOURCE.row("SpellNode", int(node.TrueNodeID))
		var wanted: Dictionary = SOURCE.row("SpellNode", int(caster.TrueNodeID))
		asked[0] += 1
		asked[1] += int([int(caster.ConditionTypeID), int(caster.ConditionValue), int(wanted.ConditionTypeID), int(wanted.ConditionValue)] == [11, 83961, 11, 84001])
	check(asked[0] > 0 and asked[0] == asked[1], "피스메이커's row needs its debuff on the target: %s" % [asked])
	var rapid: Dictionary = catalog.resolve(catalog.by_id[bound(RAPID)])
	var proc: Dictionary = catalog.resolve(catalog.by_id[bound(PEACEMAKER)])
	for on: bool in [true, false]:
		set_zero(on)
		var bare: Dictionary = rapid.duplicate()
		gunner.dress(bare, target)
		check(bare == rapid and gunner.bullet_sprite(bare) == 0, "no debuff, ON %s: 래피드 샷 as before" % on)
		skills.public_combat.contact(skills, proc, target, 0)
		world.pending_attack.clear()
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
		world.mp = world._effective_max_mp()
		world.inventory["총알"] = 100
		world.selected_monster = target
		check(skills.cast(catalog.by_id[bound(RAPID)]) and int(world.pending_attack.original_skill.get("source523_effect_row", {}).get("ID", 0)) == (104861 if on else 104811), "a cast at a target with it, ON %s: %s" % [on, world.hud.message_label.text])
		world.pending_attack.clear()
		world.player.cancel_attack()
		var shown: Dictionary = rapid.duplicate()
		gunner.dress(shown, target)
		skills.status.tick(float(proc.duration) + 0.1)
		gunner.dress(bare, target)
		check(bare == rapid, "the debuff is over: as before")
		check([gunner.bullet_sprite(shown), int(shown.source523_effect_row.EffectExplosionSpriteID)] == ([27666, 27668] if on else [23131, 23058]) and shown.power == rapid.power and shown.hits == rapid.hits and shown.mp == rapid.mp, "피스메이커's bullet, ON %s: %s" % [on, gunner.bullet_sprite(shown)])
		world.combat_flights.clear()
		world.selected_monster = target
		skills.launch_at_marker({"original_skill":shown, "kind":"ranged", "target":weakref(target), "generation":world.combat_generation}, target)
		check(world.combat_flights.flights.size() == 2 and world.combat_flights.flights.all(func(flight: Dictionary) -> bool: return flight.has("visual_step") and not flight.has("source_spell_ammo_id")), "two flights with it")
		world.combat_flights.clear()
	check(not gunner.shot_explosion(target, target.global_position), "OFF: the bullet's own explosion")
	set_zero(true)
	world.equipped_items = {"weapon":{"name":"검증 활", "slot":"weapon", "type":"활", "attackRangeCells":10}}
	world._invalidate_equipment_static()
	check(not gunner.shot_explosion(target, target.global_position), "guns only")
	# 그레시안 실드 raised while ON: 105611 on the player alone. OFF: 67741.
	know_too([GUNNER.ZERO], [SHIELD])
	target = spawn(Vector2(150, 0))
	world.hp = 100000
	var preview: Node = world.player.original_source_preview
	for on: bool in [true, false]:
		set_zero(on)
		for node: Variant in preview._overlay_nodes: if is_instance_valid(node): node.free()
		preview._overlay_nodes.clear()
		check(raise_shield(target), "a shield")
		var rows: Array = preview._overlay_nodes.map(func(node: Node) -> int: return int(node._reference_overlay_parent.source_reference.row.ID))
		check(rows == ([105611] if on else [67741, 67741]), "its pictures, ON %s: %s" % [on, rows])
	skills.shields.clear()
	know_too([], [RAPID])
	target = spawn(Vector2(150, 0))
	var plain: Dictionary = rapid.duplicate()
	skills.public_combat.contact(skills, proc, target, 0)
	gunner.dress(plain, target)
	check(plain == rapid, "래피드 샷 without 피스메이커 is as before")
	set_zero(true)
	check(not gunner.absolute_zero_on() and not gunner.shot_explosion(target, target.global_position), "not learned: nothing")
	skills.toggles.clear()
