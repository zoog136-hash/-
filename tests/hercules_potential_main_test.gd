extends "res://tests/original_proc_main_base.gd"
## 헤라클레스 (광전사 113902) and 포텐셜 (뇌신 69471) on actual Main against
## their original rows: the ON/OFF wave with its weapons, material, sector and
## target limit, the passive that is always on; the weapon magic 포텐셜 replaces,
## with the weapon's own chance and one roll. Expected numbers are read here.
## The wave's chance and damage are in no table: its pace and amount are the
## former ones and are read from the skill's data.
const WAVE = "lmref_33161671bb022567"
const POTENTIAL = "lmref_8ceb1aac06721013"
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const REGEN = preload("res://scripts/loot/regen_weight523.gd")
const WEIGHT_RULE = "res://scripts/combat/weight_penalty523.gd"
const LIGHT_BAG = "res://tests/weightless_bag.gd"
const KEY = WAVE + ":0"
const THUNDER_SWORD := 436
const KURTZ_SWORD := 438
var who: String = "광전사"
var held: String = "도끼"
var home: Vector2

func job() -> String: return who
func marker() -> String: return "HERCULES_POTENTIAL"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held, "small_damage":10, "large_damage":10, "str":50}

func cases() -> void:
	world.ai_users.set_enabled(false)
	var place: Vector2 = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(90, 0), Vector2(-90, 0), Vector2(0, 90), Vector2(0, -90)])
	if not check(place.is_finite(), "a place outside the towns"): return
	world.player.global_position = place
	home = place
	for part: Callable in [rows, passive, switching, wave, wave_limits, wave_broken_off, potential, potential_area, potential_other_weapons, potential_auto, potential_broken_off, saves, cost]:
		print("PART ", part.get_method())
		await part.call()

func bonus(spell: int, name: String) -> int: return read_value(spell, name)

func buff_bonuses(buff: int, name: String) -> Array:
	var found: Array = []
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff):
		var row: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		if str(SOURCE.row("BonusType", int(row.BonusTypeID)).Name) == name: found.append(row)
	return found

func arrange(job_name: String, type: String, ids: Array) -> void:
	who = job_name
	held = type
	prepare([])
	world.player.global_position = home
	for id: String in ids: catalog.learned[id] = 1
	for item: String in ["번개석", "인장석"]: world.inventory[item] = 100000
	skills.event_counts.clear()
	world.mp = world._effective_max_mp()
	world.skill_global_cooldown = 0.0
	world.pending_attack.clear()
	world.hud.message_label.text = ""
	procs.hits_per_frame = 1000
	catalog.revision += 1

func said() -> String: return str(world.hud.message_label.text)
func press(id: String) -> bool:
	world.skill_global_cooldown = 0.0
	world.skill_cooldowns.clear()
	return skills.cast(catalog.by_id[id], true)

func user(offset: Vector2) -> TwilightMonster:
	var actor: TwilightMonster = spawn(offset)
	actor.set_meta("is_player_combatant", true)
	return actor

func option() -> Dictionary: return PROCS.data().get(WAVE, {}).get("options", [{}])[0]
func stones() -> int: return int(world.inventory.get("인장석", 0))

func rows() -> void:
	var row: Dictionary = SOURCE.row("SpellClass", 113902)
	var own: Dictionary = option()
	if not check(not own.is_empty(), "헤라클레스 is an ON/OFF skill of its rows"): return
	var arms: Array = SOURCE.related("WeaponTypeForWeaponGroup", "WeaponGroupID", bonus(113902, "WeaponGroup")).map(func(link: Dictionary) -> int: return int(link.WeaponTypeID))
	arms.sort()
	check(arms == own.weapons.map(func(type: Variant) -> int: return int(type)), "weapons: %s" % [arms])
	check(int(own["items"].values()[0]) == int(row.SpellMaterialItemAmount) and catalog.source523.bindings.material_inventory_keys[str(int(row.SpellMaterialTypeID))].inventory_key == own["items"].keys()[0], "material")
	var hit: Dictionary = own.waves[0]
	check([int(hit.cells), int(hit.targets), int(hit.angle)] == [int(row.TargetAreaRadius), int(row.TargetLimitCount), bonus(113902, "ShiftedCircularSectorAngle")], "radius, target limit, sector")
	# What the user has to decide: no table gives these.
	check(SOURCE.related("SpellBonus", "SpellClassID", 113902).all(func(link: Dictionary) -> bool: return not str(SOURCE.row("BonusType", int(SOURCE.row("Bonus", int(link.BonusID)).BonusTypeID)).Name).begins_with("SpellDamage")), "no damage row")
	var buff: Dictionary = SOURCE.row("SpellClass", 69471)
	var record: Dictionary = catalog.by_id[POTENTIAL]
	check([int(record.mp), int(record["items"].get("번개석", 0)), float(record.duration), float(record.cooldown)] == [int(buff.MPCost), int(buff.SpellMaterialItemAmount), float(bonus(69471, "SpellBuffDuration")), int(buff.CastDelay) / 1000.0], "포텐셜's cost, time and reuse")

func passive() -> void:
	# The buff of 113962 is on while the skill is learned, with any weapon.
	for type: String in ["도끼", "한손검"]:
		arrange("광전사", type, [])
		var before: Array = ["str", "weight", "meleeCrit", "hpRegenOverWeightPct", "mpRegenOverWeightPct"].map(func(key: String) -> float: return skills.stat(key))
		var crit: float = world._melee_critical_chance() if world.has_method("_melee_critical_chance") else 0.0
		arrange("광전사", type, [WAVE])
		press(WAVE)
		var after: Array = ["str", "weight", "meleeCrit", "hpRegenOverWeightPct", "mpRegenOverWeightPct"].map(func(key: String) -> float: return skills.stat(key))
		var gained: Array = range(5).map(func(i: int) -> float: return after[i] - before[i])
		var wanted: Array = [float(buff_bonuses(89372, "Strength")[0].Value), 0.0, 0.0, buff_bonuses(89372, "HPRegenOverWeightProbability")[0].Value / 10000.0, buff_bonuses(89372, "MPRegenOverWeightProbability")[0].Value / 10000.0]
		check(gained == wanted and not world.active_skill_buffs.has("헤라클레스"), "%s: %s, rows %s" % [type, gained, wanted])
		if world.has_method("_melee_critical_chance"): check(is_equal_approx(world._melee_critical_chance(), crit), "no critical chance of its own")
	# HP and MP recover above half the weight. A suite whose bag weighs nothing
	# gets the game's weights back for this case.
	var bag: Script = load(LIGHT_BAG) if FileAccess.file_exists(LIGHT_BAG) else null
	# The 82 % rule of its own change reads this skill itself.
	var limit: Script = load(WEIGHT_RULE) if FileAccess.file_exists(WEIGHT_RULE) else null
	if bag != null: bag.weigh(world)
	arrange("광전사", "도끼", [])
	world.inventory["인장석"] = 1000000
	check(REGEN.stopped(world) and REGEN.paid(world, 10, 0, false) == 0 and REGEN.paid(world, 10, 0, true) == 0, "half the weight stops the recovery")
	check(limit == null or not limit.attacks_freely(world), "and 82 % the attacks")
	catalog.learned[WAVE] = 1
	catalog.revision += 1
	world._invalidate_equipment_static()
	check(REGEN.stopped(world) and REGEN.paid(world, 10, 0, false) == 10 and REGEN.paid(world, 10, 0, true) == 10, "헤라클레스 keeps all of it, HP too: %s" % [[REGEN.paid(world, 10, 0, false), REGEN.paid(world, 10, 0, true)]])
	check(int(buff_bonuses(89372, "AttackAbleOverWeight")[0].Value) == 1 and (limit == null or limit.attacks_freely(world)), "attacks at any weight")
	evidence["82 % rule present"] = limit != null
	if bag != null: bag.apply(world)

func switching() -> void:
	arrange("광전사", "도끼", [WAVE])
	var before: int = stones()
	check(not skills.auto_wants(catalog.by_id[WAVE]), "AUTO never flips the switch")
	check(press(WAVE) and bool(skills.toggles.get(WAVE, false)) and said() == "헤라클레스 ON", "ON: %s" % said())
	check(not skills.auto_wants(catalog.by_id[WAVE]), "nor turns it off")
	check(press(WAVE) and not bool(skills.toggles.get(WAVE, false)) and said() == "헤라클레스 OFF", "OFF: %s" % said())
	check(stones() == before, "a switch costs nothing")
	arrange("광전사", "양손검", [WAVE])
	check(press(WAVE) and said().contains("도끼") and said().contains("창") and said().contains("착용 필요"), "the weapon is told: %s" % said())
	arrange("광전사", "창", [WAVE])
	world.inventory["인장석"] = int(option()["items"].values()[0]) - 1 if option().has("items") else 0
	check(press(WAVE) and said().contains("인장석"), "so is the material: %s" % said())
	# The quick slot: a tap and the AUTO pull switch it.
	arrange("광전사", "도끼", [WAVE])
	var kept: Dictionary = world.quickslots[0].duplicate(true)
	world.quickslots[0] = {"kind":"skill", "id":"헤라클레스", "skill_id":WAVE, "auto":false}
	world._on_quickslot_pressed(0)
	check(bool(skills.toggles.get(WAVE, false)), "a tap: %s" % said())
	for wanted: bool in [false, true, false]:
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0.0
		world.hud.quickslot_edit_requested.emit("auto_on" if wanted else "auto_off", 0, -1)
		check(bool(skills.toggles.get(WAVE, false)) == wanted and bool(world.quickslots[0].auto) == wanted, "pulled to %s: %s" % [wanted, said()])
	world.quickslots[0] = kept

func wave() -> void:
	arrange("광전사", "도끼", [WAVE])
	var target: TwilightMonster = spawn(Vector2(48, 0))
	var damage: int = int(option().waves[0].base)
	var hit: Array = lost([target], func() -> void: attack(target))
	check(hit == [1], "OFF: the attack alone %s" % [hit])
	press(WAVE)
	var before: int = stones()
	hit = lost([target], func() -> void: attack(target))
	check(hit == [1 + damage] and before - stones() == int(SOURCE.row("SpellClass", 113902).SpellMaterialItemAmount), "ON: %s, %d stones" % [hit, before - stones()])
	# Its reuse time runs: no second wave, no payment, until it ends.
	before = stones()
	hit = lost([target], func() -> void: for i: int in 20: attack(target, "melee", true))
	check(hit == [20] and stones() == before, "not again within %.1f s: %s" % [float(option().reuse), hit])
	world._tick_skill_cooldowns(float(option().reuse) + 0.01)
	hit = lost([target], func() -> void: attack(target, "melee", true))
	check(hit == [1 + damage], "again after it: %s" % [hit])
	# Idle: nothing without an attack.
	world.skill_cooldowns.clear()
	hit = lost([target], func() -> void: for i: int in 100: skills.tick(0.1))
	check(hit == [0], "none without an attack: %s" % [hit])
	hit = lost([target], func() -> void: attack(target, "melee", false, false))
	check(hit == [0], "none on a miss: %s" % [hit])
	for type: String in ["창", "양손검", "한손검"]:
		arrange("광전사", type, [WAVE])
		target = spawn(Vector2(48, 0))
		press(WAVE)
		before = stones()
		hit = lost([target], func() -> void: attack(target))
		check(hit == [1 + (damage if type == "창" else 0)] and (before == stones()) == (type != "창"), "%s: %s" % [type, hit])
	arrange("광전사", "도끼", [WAVE])
	target = spawn(Vector2(48, 0))
	press(WAVE)
	world.inventory["인장석"] = 4
	world.hud.message_label.text = ""
	hit = lost([target], func() -> void: attack(target))
	check(hit == [1] and stones() == 4 and said().contains("인장석"), "too few stones: %s, %s" % [hit, said()])

func wave_limits() -> void:
	var row: Dictionary = SOURCE.row("SpellClass", 113902)
	var damage: int = int(option().waves[0].base)
	arrange("광전사", "도끼", [WAVE])
	press(WAVE)
	var target: TwilightMonster = spawn(Vector2(60, 0))
	var others: Array = range(9).map(func(i: int) -> TwilightMonster: return spawn(Vector2(50 + i * 4, -20 + i * 5)))
	var hits: Array = lost([target] + others, func() -> void: attack(target))
	check(hits.filter(func(amount: int) -> bool: return amount >= damage).size() == int(row.TargetLimitCount) and hits[0] == 1 + damage, "at most %d, the struck one among them: %s" % [int(row.TargetLimitCount), hits])
	arrange("광전사", "도끼", [WAVE])
	press(WAVE)
	target = spawn(Vector2(60, 0))
	var near: TwilightMonster = spawn(Vector2(90, 0))
	var far: TwilightMonster = spawn(Vector2(int(row.TargetAreaRadius) * 48 + 6, 0))
	var behind: TwilightMonster = spawn(Vector2(-60, 0))
	var side: TwilightMonster = spawn(Vector2(0, 60))
	var person: TwilightMonster = user(Vector2(60, 10))
	hits = lost([target, near, far, behind, side, person], func() -> void: attack(target))
	check(hits == [1 + damage, damage, 0, 0, 0, 0], "2 cells of the sector, monsters only: %s" % [hits])
	# An AI user as the struck target starts none.
	var before: int = stones()
	hits = lost([person, near], func() -> void: attack(person))
	check(hits[1] == 0 and stones() == before, "NPC only: %s" % [hits])

func wave_broken_off() -> void:
	var damage: int = int(option().waves[0].base)
	for ending: String in ["dead target", "dead player", "other map", "none"]:
		arrange("광전사", "도끼", [WAVE])
		press(WAVE)
		procs.hits_per_frame = 1
		var target: TwilightMonster = spawn(Vector2(50, 0))
		var second: TwilightMonster = spawn(Vector2(60, 0))
		var third: TwilightMonster = spawn(Vector2(70, 0))
		var before: Array = [second.hp, third.hp]
		attack(target)
		match ending:
			"dead target": second.free()
			"dead player": world.hp = 0
			"other map": skills.clear()
		for i: int in 10: procs.tick(0.02)
		var gone: Array = [0 if ending == "dead target" else before[0] - second.hp, before[1] - third.hp]
		check(gone == {"dead target":[0, damage], "dead player":[0, 0], "other map":[0, 0], "none":[damage, damage]}[ending], "%s: %s" % [ending, gone])
		world.hp = 1000
	procs.hits_per_frame = 1000
	arrange("광전사", "도끼", [WAVE])
	press(WAVE)
	skills.clear()
	check(bool(skills.toggles.get(WAVE, false)), "ON stays over a map change")

## One original weapon, worn: its physical item.
func wear(id: int, level: int = 0) -> bool:
	world.equipped_items = {}
	world.item_instances = {}
	var staged: Dictionary = INVENTORY.stage(world, [{"item_class_id":id, "amount":1, "bless_raw":1, "enchant":level}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok", false), "#%d: %s" % [id, staged.get("error", "")]): return false
	world.item_instances = staged.overrides.item_instances
	world.inventory = staged.overrides.inventory
	for item: String in ["번개석", "인장석"]: world.inventory[item] = 100000
	var physical: String = world.item_instances.keys()[0]
	world._equip_or_acquire_item(world.item_instances[physical].record, false, physical)
	world._invalidate_equipment_static()
	catalog.revision += 1
	return check(world._is_instance_equipped(physical), "#%d is worn" % id)

## Any running buff makes a hit draw one more number: the runs that are
## compared have one each.
func other_buff(name: String = "검증") -> void:
	world.active_skill_buffs = {name:{"remaining":300.0, "skill_id":POTENTIAL, "skill_stats":{}, "speed":1.0}}

## Seeds whose attack fires the weapon's magic: one roll each.
func procs_of(target: TwilightMonster, count: int) -> Dictionary:
	var out: Dictionary = {"fired":0, "spells":{}, "most":0, "damage":0, "low":1 << 40, "high":0, "seeds":[]}
	for i: int in count:
		world.rng.seed = 523000 + i
		var lost_now: int = lost([target], func() -> void: attack(target))[0] - 1
		var fired_now: int = COMBAT.spell_fired.size()
		out.most = maxi(out.most, fired_now)
		if fired_now == 0:
			if lost_now != 0: out.spells["other damage"] = lost_now
			continue
		out.fired += 1
		out.seeds.append(523000 + i)
		var id: int = int(COMBAT.spell_fired[0].result.spell_class_id)
		out.spells[id] = int(out.spells.get(id, 0)) + 1
		out.damage += lost_now
		if lost_now > 0:
			out.low = mini(out.low, lost_now)
			out.high = maxi(out.high, lost_now)
	return out

func potential() -> void:
	for part: Array in [[THUNDER_SWORD, 1122], [KURTZ_SWORD, 1242]]:
		var swap: Array = buff_bonuses(69931, "SpellTransformID").filter(func(row: Dictionary) -> bool: return int(row.BonusApplicationTargetID) == part[1])
		var to: int = int(swap[0].Value)
		arrange("뇌신", "한손검", [POTENTIAL])
		var stats: Array = ["meleeDamage", "meleeHit"].map(func(key: String) -> float: return skills.hit_stat(key))
		if not wear(part[0], 9): continue
		var chance: int = int(COMBAT.active(world, "attack_source_spell").filter(func(effect: Dictionary) -> bool: return int(effect.option.Param1) == part[1])[0].probability)
		var target: TwilightMonster = spawn(Vector2(32, 0))
		other_buff()
		procs_of(target, 5)
		var plain: Dictionary = procs_of(target, 2000)
		check(plain.spells.keys() == [part[1]], "%d without the buff: %s" % [part[0], plain.spells])
		world.active_skill_buffs.clear()
		check(press(POTENTIAL) and world.active_skill_buffs.has("포텐셜"), "포텐셜: %s" % said())
		check(["meleeDamage", "meleeHit"].map(func(key: String) -> float: return skills.hit_stat(key)) == stats, "no numbers of its own")
		check(lost([target], func() -> void: for i: int in 100: skills.tick(0.1)) == [0], "and no pulse")
		var strong: Dictionary = procs_of(target, 2000)
		check(strong.spells.keys() == [to] and strong.most == 1, "%d with it: %s, never two" % [part[0], strong.spells])
		check(strong.seeds == plain.seeds and absf(strong.fired - 2000 * chance / 1000000.0) < 5.0 * sqrt(2000 * chance / 1000000.0), "the weapon's own %.1f %%: %d and %d of 2000" % [chance / 10000.0, plain.fired, strong.fired])
		var least: int = bonus(to, "SpellDamageBase") + bonus(to, "SpellDamageDiceNumber")
		var most: int = bonus(to, "SpellDamageBase") + bonus(to, "SpellDamageDiceNumber") * bonus(to, "SpellDamageDiceSpotCount")
		check(strong.low >= least and strong.high <= most, "%d..%d: %d..%d" % [least, most, strong.low, strong.high])
		evidence["%d: attacks 2000, fired, damage before / after" % part[0]] = [plain.fired, plain.damage, strong.fired, strong.damage]
		# IgnoreMagicResistance: as often through any resistance.
		target.magic_resistance = 100000
		var warded: Dictionary = procs_of(target, 2000)
		check(warded.damage == strong.damage, "%d ignores the magic resistance: %d, %d" % [to, strong.damage, warded.damage])
		other_buff()
		check(procs_of(target, 2000).damage < plain.damage or plain.damage == 0, "%d does not" % part[1])

func fire(target: TwilightMonster) -> bool:
	for i: int in 600:
		attack(target)
		if not COMBAT.spell_fired.is_empty(): return true
	return check(false, "the weapon's magic")

func potential_area() -> void:
	arrange("뇌신", "한손검", [POTENTIAL])
	if not wear(THUNDER_SWORD, 9): return
	press(POTENTIAL)
	var radius: int = int(SOURCE.row("SpellClass", 69501).TargetAreaRadius)
	var centre: Vector2i = world._world_to_cell(home) + Vector2i(1, 0)
	var at: Callable = func(cell: Vector2i) -> Vector2: return world._cell_to_world(centre + cell) - home
	var target: TwilightMonster = spawn(at.call(Vector2i.ZERO))
	var near: Array = [spawn(at.call(Vector2i(radius, 0))), spawn(at.call(Vector2i(0, radius)))]
	var far: Array = [spawn(at.call(Vector2i(radius + 1, 0))), spawn(at.call(Vector2i(0, radius + 1)))]
	var person: TwilightMonster = user(at.call(Vector2i(radius, radius)))
	var struck: Array = [0, 0, 0, 0, 0]
	for i: int in 20:
		var hits: Array = lost(near + far + [person], func() -> void: fire(target))
		for index: int in 5: struck[index] += hits[index]
	check(struck[0] > 0 and struck[1] > 0 and struck[2] == 0 and struck[3] == 0, "%d cell around the target: %s" % [radius, struck])
	check(struck[4] > 0, "another player beside it too (TargetNEnemy)")
	for i: int in 12: spawn(at.call(Vector2i.ZERO) + Vector2(i % 3, i / 3))
	fire(target)
	check(int(COMBAT.spell_fired[0].result.get("targets", 0)) == 8, "the usual 8 of a row without a limit: %s" % COMBAT.spell_fired[0].result.get("targets"))
	# The pictures of the replacing row.
	check([23320, 23317].has(int(SOURCE.row("SpellClass", 69501).EffectSpriteID)) and int(SOURCE.row("SpellClass", 69501).EffectExplosionSpriteID) == 23325, "pictures by the row")
	evidence["picture"] = world.option_awakening.combat.visual_results.get(str(int(SOURCE.row("SpellClass", 69501).EffectSpriteID)), "")
	check(not str(evidence.picture).is_empty(), "23320 is asked for")

## Weapons with other magic: the same seeds give the same damage with the buff.
func potential_other_weapons() -> void:
	arrange("뇌신", "한손검", [POTENTIAL])
	var seen: int = 0
	for id: int in [439]: # 데스나이트의 불검
		world.active_skill_buffs.clear()
		if not wear(id, 9): continue
		if COMBAT.active(world, "attack_source_spell").is_empty(): continue
		seen += 1
		for node: Node in world.monsters_root.get_children(): node.free()
		var target: TwilightMonster = spawn(Vector2(32, 0))
		other_buff()
		procs_of(target, 5)
		var plain: Dictionary = procs_of(target, 500)
		other_buff("포텐셜")
		check(procs_of(target, 500) == plain, "%s stays as it is" % SOURCE.row("ItemClass", id).Name)
		world.active_skill_buffs.clear()
		check(not skills.auto_wants(catalog.by_id[POTENTIAL]), "and AUTO casts nothing for it")
	evidence["other weapons with magic"] = seen
	check(seen > 0, "at least one such weapon")

func potential_auto() -> void:
	arrange("뇌신", "창", [POTENTIAL])
	check(not skills.auto_wants(catalog.by_id[POTENTIAL]), "AUTO spends nothing with a weapon it does nothing for")
	check(press(POTENTIAL) and world.active_skill_buffs.has("포텐셜"), "a press still casts it: %s" % said())
	for id: int in [THUNDER_SWORD, KURTZ_SWORD]:
		arrange("뇌신", "한손검", [POTENTIAL])
		if not wear(id): continue
		check(skills.auto_wants(catalog.by_id[POTENTIAL]), "AUTO casts it for #%d" % id)
		press(POTENTIAL)
		check(not skills.auto_wants(catalog.by_id[POTENTIAL]), "once")
	# A drawn mythic slot changes a weapon's invokes without a rebuild of its
	# record: the kept answer is read again.
	arrange("뇌신", "한손검", [POTENTIAL])
	var swap: Script = (COMBAT as Script).get_script_constant_map().get("WEAPON_SPELLS")
	if swap != null and wear(THUNDER_SWORD) and check(skills.auto_wants(catalog.by_id[POTENTIAL]), "AUTO wants it"):
		swap._useful["value"] = false
		check(not skills.auto_wants(catalog.by_id[POTENTIAL]), "the answer is kept")
		world.item_invoke523.revision += 1
		check(skills.auto_wants(catalog.by_id[POTENTIAL]), "and read again after a draw")
	arrange("뇌신", "한손검", [POTENTIAL])
	world.inventory["번개석"] = 74
	check(not press(POTENTIAL) and said().contains("번개석"), "too few stones: %s" % said())
	world.inventory["번개석"] = 100
	world.mp = 1
	check(not press(POTENTIAL) and world.inventory["번개석"] == 100, "too little MP: %s" % said())

func potential_broken_off() -> void:
	for ending: String in ["dead target", "dead player", "other map", "none"]:
		arrange("뇌신", "한손검", [POTENTIAL])
		if not wear(KURTZ_SWORD, 9): return
		press(POTENTIAL)
		procs.hits_per_frame = 1
		var target: TwilightMonster = spawn(Vector2(32, 0))
		var second: TwilightMonster = spawn(Vector2(33, 0))
		var total: int = 0
		for i: int in 6:
			var before: int = second.hp if is_instance_valid(second) else 0
			if not fire(target): return
			match ending:
				"dead target": target.life_id += 1
				"dead player": world.hp = 0
				"other map": skills.clear()
			for step: int in 5: procs.tick(0.02)
			total += before - second.hp
			world.hp = 1000
		check((total > 0) == (ending in ["none", "dead target"]), "%s: %d" % [ending, total])
	procs.hits_per_frame = 1000

func saves() -> void:
	# Running buffs of an older save, with their old numbers.
	arrange("광전사", "도끼", [WAVE])
	var state: Dictionary = skills.export_state()
	world.active_skill_buffs = {"헤라클레스":{"remaining":20.0, "skill_id":WAVE, "skill_stats":{"str":4, "weight":120, "meleeCrit":8}, "speed":1.0, "reference_pulse":{"interval":3, "radius":108, "damage":34}, "pulse_clock":0.1}}
	skills.import_state(state)
	check(world.active_skill_buffs.is_empty() and not bool(skills.toggles.get(WAVE, false)), "the old timed 헤라클레스 is over, OFF: %s" % [world.active_skill_buffs])
	arrange("뇌신", "한손검", [POTENTIAL])
	world.active_skill_buffs = {"포텐셜":{"remaining":200.0, "skill_id":POTENTIAL, "skill_stats":{"meleeDamage":7, "meleeHit":4}, "speed":1.0, "reference_pulse":{"interval":4, "radius":94, "damage":26}, "pulse_clock":0.1}}
	skills.import_state(skills.export_state())
	var target: TwilightMonster = spawn(Vector2(40, 0))
	check(float(world.active_skill_buffs.get("포텐셜", {}).get("remaining", 0)) == 200.0 and skills.hit_stat("meleeDamage") == 0.0 and lost([target], func() -> void: skills.tick(1.0)) == [0], "the old 포텐셜 runs on without its old numbers: %s" % [world.active_skill_buffs])
	# A real save of this character, read back.
	arrange("광전사", "도끼", [WAVE])
	press(WAVE)
	if check(world._save_game(true) == OK, "saved: %s" % said()):
		skills.toggles.clear()
		await world._load_game(true)
		for i: int in 4: await process_frame
		world.set_process(false)
		check(bool(world.original_skills.toggles.get(WAVE, false)), "ON is read back from the file")
	skills = world.original_skills
	catalog = skills.catalog
	procs = skills.original_procs

func cost() -> void:
	arrange("뇌신", "한손검", [POTENTIAL])
	if not wear(THUNDER_SWORD, 9): return
	var swap: Script = (COMBAT as Script).get_script_constant_map().get("WEAPON_SPELLS")
	if swap == null: return
	press(POTENTIAL)
	var started: int = Time.get_ticks_usec()
	for i: int in 10000: swap.replacement(world, 1122)
	evidence["replacement, microseconds"] = (Time.get_ticks_usec() - started) / 10000.0
	started = Time.get_ticks_usec()
	for i: int in 1000: swap.useful(world)
	evidence["useful, microseconds"] = (Time.get_ticks_usec() - started) / 1000.0
