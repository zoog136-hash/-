extends "res://tests/original_proc_main_base.gd"
## Worn proc options that had no executor, on their original rows and on actual
## Main: domination stone set powers (15 sets, grades 4 and 5), equipment
## Attack_Spell / Defence rows (그랑카인의 분노, 사일런스, 어비스 웨이브, 수혈, 램페이지
## ...) and drawn mythic slots (위크니스, 데스 패럴라이즈, 데스 홀드). Before: active_set()
## was read by its window only, and the other rows never rolled.
const ATTACK = preload("res://scripts/crafting/enchant_attack_spell523.gd")
const PROC = preload("res://scripts/crafting/equipment_proc_spell523.gd")
const AURA = preload("res://scripts/crafting/enchant_aura523.gd")
const PROFILES = preload("res://scripts/crafting/current523_equipment_spell_profiles.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const POSITIONS = preload("res://tests/active_source_test_positions.gd")
const ORIGIN = {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}
## Options no owner may take: no receiver for their rows (see the PR).
const REFUSED := {1122:"이레이즈 이뮨 투 함", 15351:"셰이프 체인지", 18892:"복종의 맹세", 24151:"이지스 브레이크"}

func job() -> String: return "기사"
func marker() -> String: return "RULES523_PROCS"

func run() -> void:
	if PRESENCE.definitions():
		if await enter():
			pack_ran = true
			cases()
			await restart()
		world.queue_free()
		for i: int in 4: await process_frame
	print(marker() + "_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "original proc options on actual Main")))
	quit(0 if failures.is_empty() else 1)

func enter() -> bool:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	for i: int in 6: await process_frame
	if not check(QA.enter_game(world, job()), "character ready"): return false
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000
	world.set_process(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	world.background_transactions_enabled = false
	skills = world.original_skills
	catalog = skills.catalog
	procs = skills.original_procs
	world._clear_monsters()
	POSITIONS.leave_village(world) # nothing hits the player inside one
	return true

## Gear and stones already worn in a save (nothing of this suite is saved)
## work when it is opened.
func restart() -> void:
	if not stones(3, 5): return
	var cloak: String = grant(286641)
	world._equip_or_acquire_item(world.item_instances[cloak].record, false, cloak)
	world._invalidate_equipment_static()
	check(world._is_instance_equipped(cloak) and world._save_game(true) == OK, "saved while worn")
	var text: String = FileAccess.get_file_as_string(world.save_path())
	check(not text.contains("domination_power") and not text.contains("equipment_proc"), "no new save field")
	world.queue_free()
	for i: int in 6: await process_frame
	if not await enter(): return
	check(int(option_row(16961).get("probability", 0)) == 80000, "the worn cloak rolls after loading")
	check(world.domination_power.rows().invokes.size() == 1 and world.domination_power.rows().more == 20, "the worn stones give their power after loading")

func bonus_values(table: String, key: String, id: int) -> Dictionary:
	var out: Dictionary = {}
	for row: Dictionary in PROFILES._effects(table, key, id): out[str(row.type.Name)] = int(row.bonus.Value)
	return out

func cases() -> void:
	domination_sets()
	domination_death()
	domination_tower()
	admission()
	stacking()
	silence()
	weapon_damage()
	demonic_touch()
	petrify_and_poison()
	turn_undead()
	rampage()
	guarder()
	siren()
	isabel()
	mythic_draws()
	unworn()
	level_step()

## A debuff row by level (SpellHitProbabilityByLevel 1): its Multiplier in %p for
## each level above the target, like the player's skills; no MR and no fixed
## 0.5 %p a level. 청사의 맹독 104474: 40 %, 3 a level, at most 60 %.
func level_step() -> void:
	clean(90)
	var target: TwilightMonster = spawn(Vector2(48, 0))
	target.is_boss = false
	target.status_immunities = []
	target.poison_resistance = 0
	target.stun_resistance = 0
	target.silence_resistance = 0
	var poison: Dictionary = PROC.plan(104474)
	var steps: Dictionary = {}
	for row: Array in [[90, 0.40], [87, 0.49], [80, 0.60], [100, 0.10], [104, 0.0], [1, 0.40]]:
		target.monster_level = row[0]
		for mr: int in [0, 200]:
			target.magic_resistance = mr
			steps["%d/%d" % [row[0], mr]] = PROC.row_chance(world, poison, target)
			check(is_equal_approx(PROC.row_chance(world, poison, target), row[1]), "104474 on level %d, MR %d: %.2f, not %.3f" % [row[0], mr, row[1], PROC.row_chance(world, poison, target)])
	target.monster_level = 87
	var open: float = PROC.debuff_chance(world, poison, target)
	target.poison_resistance = 50
	var half: float = PROC.debuff_chance(world, poison, target)
	check(open <= 0.6001 and half < open, "resistance after the level, within the row's 60 %%: %.3f, %.3f" % [open, half])
	# No Multiplier: the level changes nothing (사일런스 1202, 100 %).
	for level: int in [60, 90, 110]:
		target.monster_level = level
		check(is_equal_approx(PROC.row_chance(world, PROC.plan(1202), target), 1.0), "1202 always lands on level %d" % level)
	# A row without ByLevel keeps the MR reading and no level: 나이트발드 17202.
	var vortex: Dictionary = PROC.plan(17202)
	target.magic_resistance = 150
	target.monster_level = 60
	var low: float = PROC.row_chance(world, vortex, target)
	target.monster_level = 110
	check(is_equal_approx(low, PROC.row_chance(world, vortex, target)) and is_equal_approx(low, minf(0.99, 1.35 - 150 * 36 * 0.0001)), "17202 at MR 150: %.3f" % low)
	evidence["level_step"] = steps
	target.free()

func clean(level: int = 90) -> void:
	world.job_class = job()
	world.level = level
	skills.status.debuffs.clear()
	world.skill_cooldowns.clear()
	world.active_skill_buffs.clear()
	world.equipped_items = {}
	world.inventory = {}
	world.item_instances = {}
	world.domination_stones.state.slots = ["", ""]
	AURA.reset(world)
	world._invalidate_equipment_static()
	world.hp = world._effective_max_hp()

func grant(id: int, level: int = 0) -> String:
	var known: Array = world.item_instances.keys()
	var staged: Dictionary = INVENTORY.stage(world, [{"item_class_id":id, "amount":1, "bless_raw":1, "enchant":0}], ORIGIN)
	if not check(staged.get("ok", false), "grant #%d (%s)" % [id, staged.get("error", "")]): return ""
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	for uid: String in world.item_instances:
		if uid in known: continue
		world.item_instances[uid]["level"] = level
		return uid
	return ""

func wear(id: int, level: int = 0) -> String:
	clean()
	var uid: String = grant(id, level)
	if uid.is_empty(): return ""
	world._equip_or_acquire_item(world.item_instances[uid].record, false, uid)
	if not world._is_instance_equipped(uid):
		# Class-bound gear: this suite checks the proc, not who may wear it.
		var worn: Dictionary = world.item_instances[uid].record.duplicate(true)
		worn["instance_id"] = uid
		worn["name"] = world.item_instances[uid].name
		world.equipped_items[str(worn.slot)] = worn
	world.item_instances[uid]["level"] = level
	world._invalidate_equipment_static()
	return uid if check(world._is_instance_equipped(uid), "#%d is worn" % id) else ""

func option_row(option: int, list: String = "attack") -> Dictionary:
	for entry: Dictionary in ATTACK.worn_rows(world)[list]:
		if int(entry.option.ID) == option: return entry
	return {}

## Attacks until the option fires; {} after `limit`.
func fire(option: int, target: TwilightMonster, kind: String = "melee", limit: int = 6000) -> Dictionary:
	for i: int in limit:
		world.skill_cooldowns.clear()
		target.hp = target.max_hp
		world.hp = maxi(1, world.hp)
		world._try_trigger_passives("on_hit", target, kind, true, false)
		for entry: Dictionary in ATTACK.fired:
			if int(entry.option) == option: return entry
	return {}

func modifier(target: TwilightMonster, key: String) -> float: return skills.status.modifier(target, key)

func calm(target: TwilightMonster) -> void:
	skills.status.debuffs.erase(target.get_instance_id())
	for field: String in ["stun", "hold", "silence", "poison", "slow"]: target.set(field + "_remaining", 0.0)
	target.poison_tick_damage = 0
	target.slow_multiplier = 1.0
	target.source_option_debuffs.clear()

# ------------------------------------------------------- domination stones

func stones(set_id: int, grade: int) -> bool:
	clean(92)
	var contract: Dictionary = world.domination_stones.contract()
	var id: int = 0
	for item: Dictionary in contract["items"].values():
		if int(contract.set_of_group.get(int(item.group), -1)) == set_id and int(item.grade) == grade and (id == 0 or int(item.id) < id): id = int(item.id)
	if not check(id > 0, "set %d has a grade %d stone" % [set_id, grade]): return false
	for index: int in 3:
		var uid: String = grant(id)
		if uid.is_empty(): return false
		var worn: Dictionary = world.domination_stones.equip(uid, index)
		if not check(worn.get("ok", false), "stone %d in slot %d: %s" % [id, index, worn.get("error", "")]): return false
	return true

func domination_fire(target: TwilightMonster, spell: int, wanted: Callable, limit: int = 4000) -> Dictionary:
	for i: int in limit:
		world.skill_cooldowns.clear()
		calm(target)
		target.hp = target.max_hp
		world._try_trigger_passives("on_hit", target, "melee", true, false)
		for entry: Dictionary in world.domination_power.fired:
			if int(entry.spell) == spell and wanted.call(entry): return entry
	return {}

func domination_sets() -> void:
	var seen: Dictionary = {}
	for set_id: int in world.domination_stones.contract().sets:
		for grade: int in [4, 5]:
			if not stones(set_id, grade): return
			var active: Dictionary = world.domination_stones.active_set()
			var entry: Dictionary = active.entries.filter(func(row: Dictionary) -> bool: return row.type == "InvokeOption")[0]
			var name: String = "%s %d" % [active.name, grade]
			var rows: Dictionary = world.domination_power.rows()
			check(rows.more == (10 if grade == 4 else 20) and rows.less == rows.more, name + ": 지배 몬스터 +%d%% / -%d%%" % [rows.more, rows.less])
			if int(entry.invoke_type) == 58:
				check(rows.death.size() == 1 and int(rows.death[0].probability) == 500000 and rows.invokes.is_empty(), name + ": 50% on death only")
				continue
			if not check(rows.invokes.size() == 1 and int(rows.invokes[0].probability) == (150000 if set_id == 143 else 20000), name + ": its own chance"): continue
			var spell: Dictionary = SOURCE.row("SpellClass", int(entry.spell_id))
			var values: Dictionary = bonus_values("SpellBonus", "SpellClassID", int(entry.spell_id))
			var buff: Dictionary = bonus_values("BuffBonus", "BuffClassID", int(values.get("BuffClassID", 0)))
			var target: TwilightMonster = spawn(Vector2(30, 0))
			var near: Array = range(12).map(func(index: int) -> TwilightMonster: return spawn(Vector2(30, 0)))
			world.hp = 1
			var harmful: bool = values.has("SpellDebuffMinDuration") and int(values.get("SpecialResistanceTypeID", 0)) != 84 and buff.get("DamageReduction") == null
			var fired_row: Dictionary = domination_fire(target, int(entry.spell_id), func(row: Dictionary) -> bool: return not harmful or modified(target, buff))
			if not check(not fired_row.is_empty(), name + ": fires" + (" and its debuff lands" if harmful else "")): continue
			seen[name] = [fired_row.targets, fired_row.damage, fired_row.debuffs, fired_row.healed]
			if values.has("SpellDamageBase"):
				check(target.max_hp - target.hp == int(values.SpellDamageBase), "%s: %d fixed damage, dealt %d" % [name, values.SpellDamageBase, target.max_hp - target.hp])
				check(int(fired_row.targets) == (int(spell.TargetLimitCount) if int(spell.TargetAreaRadius) > 0 else 1), "%s: %d targets of 13" % [name, fired_row.targets])
			if values.has("SpellDrainHP"): check(int(fired_row.healed) == int(int(fired_row.damage) * int(values.SpellDrainHP) / 1000000.0) and world.hp == 1 + int(fired_row.healed), "%s: drains %d of %d" % [name, fired_row.healed, fired_row.damage])
			if values.has("SpellBuffDuration"):
				check(is_equal_approx(world._active_item_buff_percent("move_speed"), buff.MoveSpeedBonus / 10000.0) and is_equal_approx(world._active_item_buff_percent("attack_speed"), buff.AttackSpeedBonus / 10000.0), "%s: speeds +%s%%" % [name, world._active_item_buff_percent("move_speed")])
				AURA.tick(world, float(values.SpellBuffDuration) - 0.1)
				check(world._active_item_buff_percent("move_speed") > 0.0, name + ": lasts its duration")
				AURA.tick(world, 0.2)
				check(world._active_item_buff_percent("move_speed") == 0.0, name + ": then ends")
			if buff.has("DamageReduction"): check(modifier(target, "reduction") == 0.0 and int(fired_row.debuffs) == 0, name + ": its class rows do not touch a monster")
			for actor: TwilightMonster in near + [target]: actor.free()
			# The reuse time is the spell's CastDelay.
			target = spawn(Vector2(30, 0))
			world.skill_cooldowns.clear()
			for i: int in 3000:
				world._try_trigger_passives("on_hit", target, "melee", true, false)
				if not world.domination_power.fired.is_empty(): break
			check(is_equal_approx(float(world.skill_cooldowns.get("domination523|%d" % int(entry.spell_id), 0)), float(spell.CastDelay) / 1000.0), "%s: reuse %ds" % [name, int(spell.CastDelay) / 1000])
			var again: int = 0
			for i: int in 400:
				world._try_trigger_passives("on_hit", target, "melee", true, false)
				again += world.domination_power.fired.size()
			check(again == 0, name + ": not during its reuse time")
			target.free()
	evidence["domination"] = seen
	# 그림 리퍼: a user at 10 % HP or less dies; a monster and a healthier user do not.
	if not stones(143, 5): return
	var user: TwilightMonster = spawn(Vector2(30, 0))
	user.set_meta("is_player_combatant", true)
	var plan: Dictionary = PROC.plan(109073)
	user.hp = int(user.max_hp * 0.5)
	world.skill_cooldowns.clear()
	PROC.run(world, plan, user, {}, "domination523|")
	check(not user.dead and user.hp == int(user.max_hp * 0.5) - 1500 and not world.skill_cooldowns.has("domination523|109093"), "그림 리퍼: half HP, 1500 only")
	var prey: TwilightMonster = spawn(Vector2(30, 0))
	prey.max_hp = 100000; prey.hp = 9000
	PROC.run(world, plan, prey, {}, "domination523|")
	check(not prey.dead and prey.hp == 7500, "그림 리퍼: no instant death on a monster")
	user.max_hp = 100000; user.hp = 9000
	PROC.run(world, plan, user, {}, "domination523|")
	check(user.hp <= 0 and is_equal_approx(float(world.skill_cooldowns.get("domination523|109093", 0)), 900.0), "그림 리퍼: instant death at 10% HP, once in 900 s")
	user.free(); prey.free()
	# One stone less: nothing.
	world.domination_stones.unequip(1)
	check(world.domination_power.rows().invokes.is_empty() and world.domination_power.rows().more == 0, "two stones: no power")

func modified(target: TwilightMonster, buff: Dictionary) -> bool:
	if buff.has("CannotSee"): return target.source_option_cannot_see()
	if buff.has("CannotMove") and buff.has("CannotAttack"): return target.is_stunned()
	if buff.has("CannotMove"): return target.is_held()
	if buff.has("CannotCastSpell"): return target.is_silenced()
	if buff.has("PoisonDamageDiceNumber"):
		if not target.is_poisoned() or target.poison_tick_damage != int(round(buff.PoisonDamageDiceNumber * (buff.PoisonDamageDiceSpotCount + 1) / 2.0)): return false
		return not buff.has("AttackSpeedPercentDecrease") or (is_equal_approx(target.slow_multiplier, 1.0 - buff.MoveSpeedPercentDecrease / 1000000.0) and is_equal_approx(modifier(target, "source_attack_speed_pct"), -buff.AttackSpeedPercentDecrease / 10000.0))
	return is_equal_approx(target.slow_multiplier, 1.0 - buff.get("MoveSpeedDecrease", 0) / 1000000.0)

func domination_death() -> void:
	if not stones(83, 5): return
	var saved: int = 0
	for i: int in 600:
		world.skill_cooldowns.clear()
		world.hp = 0
		saved += 1 if world.domination_power.prevent_death() else 0
	check(absf(saved - 300.0) < 62.0, "리치의 권능: 50%%, %d of 600" % saved)
	var kept: bool = false
	for i: int in 200:
		world.skill_cooldowns.clear()
		world.hp = 0
		if world.domination_power.prevent_death(): kept = true; break
	check(kept and world.hp == 1 and is_equal_approx(float(world.skill_cooldowns["domination523|108953"]), 900.0) and is_equal_approx(float(world.skill_cooldowns["domination523|guard"]), 4.0), "HP 1, 4 s, reuse 900 s")
	world.hp = 0
	world._respawn_player("검증")
	check(world.hp == 1 and not world.death_recovery.blocked(), "a second lethal hit in those 4 s does not kill, at the real death boundary")
	var monster: TwilightMonster = spawn(Vector2(30, 0))
	monster.melee_accuracy = 100000
	world.hp = 5
	for i: int in 50:
		world._on_player_hit(monster, 1000000, "melee")
		if world.hp == 1: break
	check(world.hp == 1 and not world.death_recovery.blocked(), "nor does a monster's lethal hit")
	monster.free()
	world._tick_skill_cooldowns(4.1)
	world.hp = 0
	check(not world.domination_power.prevent_death(), "after them the reuse time holds: death")
	world.hp = 1

func domination_tower() -> void:
	if not stones(3, 5): return
	var target: TwilightMonster = spawn(Vector2(30, 0))
	var home: Variant = world.field_map.data.get("map_id")
	var hit := func() -> int:
		world.skill_cooldowns.clear()
		world.rng.seed = 7
		target.hp = target.max_hp
		world._deal_successful_player_hit(target, 1000, false, "melee", true, false, {}, false)
		return target.max_hp - target.hp
	var plain: Array = [hit.call(), world._pve_reduction_percent("melee", false)]
	var tower: Array = []
	# The Lands a player hunts in (입구, 정상), then the former map name.
	for map_id: String in ["m523_land_47233", "m523_land_47223", "domination"]:
		world.field_map.data["map_id"] = map_id
		tower = [hit.call(), world._pve_reduction_percent("melee", false)]
		check(tower[0] - plain[0] in [199, 200, 201] and is_equal_approx(tower[1] - plain[1], 20.0), "지배의 탑 %s: +20%% dealt, -20%% taken (%s -> %s)" % [map_id, plain, tower])
	check(world._pve_reduction_percent("melee", true) == plain[1], "not against an AI user")
	world.field_map.data["map_id"] = home
	evidence["tower"] = [plain, tower]
	target.free()

# ------------------------------------------------------------ equipment

func admission() -> void:
	for option: int in REFUSED:
		var row: Dictionary = SOURCE.row("InvokeOption", option)
		check(not ATTACK.supplemental(row) and not ATTACK.defensive(row), "%d %s stays without an owner" % [option, REFUSED[option]])
	# One owner per option: nothing the baked executor or the HP/MP defence owner runs.
	var taken: Array = []
	for index: int in SOURCE.row_count("InvokeOption"):
		var row: Dictionary = SOURCE.row_at("InvokeOption", index)
		if ATTACK.supplemental(row):
			check(PROFILES.profile(int(row.Param1)).is_empty(), "%d has one owner" % int(row.ID))
			if ATTACK.spell(int(row.Param1)).is_empty(): taken.append(int(row.ID))
		if ATTACK.defensive(row) and int(row.InvokeOptionTypeID) == 2: check(ATTACK.DEFENCE.spell(int(row.Param1)).is_empty(), "%d: not a restoration row" % int(row.ID))
	evidence["plans"] = taken

func stacking() -> void:
	if wear(120692).is_empty(): return
	var entry: Dictionary = option_row(7512)
	if not check(int(entry.get("probability", 0)) == 10000, "오시리스의 양손검: 그랑카인의 분노 1%"): return
	var target: TwilightMonster = spawn(Vector2(30, 0))
	var reads: Array = []
	for count: int in 6:
		check(not fire(7512, target).is_empty(), "그랑카인 stack %d" % (count + 1))
		# This debuff alone: the sword's other procs land in the same 6000 hits and
		# are debuffs of their own, which add up.
		var own: Dictionary = skills.status.debuffs[target.get_instance_id()].sources["equipment523-buff-group|1952"].values
		reads.append([float(own.source_stun_resistance), float(own.pvp_damage_reduction)])
	check(str(reads) == str([[-2.0, -2.0], [-4.0, -4.0], [-6.0, -6.0], [-8.0, -8.0], [-10.0, -10.0], [-10.0, -10.0]]), "stun resistance and PvP reduction per stack, five at most: %s" % [reads])
	skills.status.tick(11.0)
	var sources: Dictionary = skills.status.debuffs[target.get_instance_id()].sources
	check(int(sources.get("equipment523-buff-group|1952", {}).get("native_stacks", 0)) == 5, "12 s")
	skills.status.tick(1.5)
	check(not sources.has("equipment523-buff-group|1952"), "then all stacks end")
	target.free()

func silence() -> void:
	if wear(437, 0).is_empty(): return
	check(int(option_row(491).get("probability", 0)) == 10000, "침묵의 검: 사일런스 1%")
	var target: TwilightMonster = spawn(Vector2(30, 0))
	var landed: bool = false
	for i: int in 5:
		calm(target)
		if int(fire(491, target).get("debuffs", 0)) == 1: landed = true; break
	check(landed and target.is_silenced() and target.silence_remaining >= 5.0 and target.silence_remaining <= 10.0, "사일런스 5~10 s: %s" % target.silence_remaining)
	calm(target)
	target.status_immunities = ["silence"]
	check(int(fire(491, target).get("debuffs", 0)) == 0 and not target.is_silenced(), "an immune monster is not silenced")
	target.free()

func weapon_damage() -> void:
	# 발록의 핏빛 망토: a direct ItemBonus row, 70 % drain.
	if wear(286641).is_empty(): return
	check(int(option_row(16961).get("probability", 0)) == 80000 and int(option_row(16971).get("probability", 0)) == 80000 and option_row(16981).is_empty(), "수혈 8% on melee and on ranged attacks")
	var target: TwilightMonster = spawn(Vector2(30, 0))
	world.hp = 1
	var drained: bool = false
	for i: int in 20:
		world.hp = 1
		var row: Dictionary = fire(16961, target)
		if int(row.get("damage", 0)) <= 0: continue
		var lost_hp: int = target.max_hp - target.hp
		drained = check(lost_hp >= 100 and world.hp == mini(world._effective_max_hp(), 1 + int(lost_hp * 0.7)), "수혈: %d damage, HP 1 -> %d" % [lost_hp, world.hp])
		break
	check(drained, "수혈 lands")
	check(fire(16971, target, "melee", 200).is_empty(), "the ranged row never answers a melee attack")
	# 단테스의 통찰: WeaponGroup 44 (rifles).
	if wear(113552, 9).is_empty(): return
	check(int(option_row(561).get("probability", 0)) > 0, "카오스 크래시 of 단테스의 통찰")
	check(int(fire(561, target, "ranged").get("damage", 0)) >= 0 and not ATTACK.fired.is_empty(), "카오스 크래시 fires with its rifle")
	var rifle: Dictionary = world.equipped_items.weapon
	check(world._item_buff_weapon_matches(ATTACK.spell(31662).weapons), "WeaponGroup 44 holds the rifle")
	world.equipped_items.weapon = {}
	world._invalidate_equipment_static()
	check(not world._item_buff_weapon_matches(ATTACK.spell(31662).weapons), "and no bare hand")
	world.equipped_items.weapon = rifle
	world._invalidate_equipment_static()
	# 어비스 웨이브: 100 + 1 + weapon roll, two cells around the target, 60 degrees.
	target.global_position = world.player.global_position + Vector2(48, 0)
	var beside: TwilightMonster = spawn(Vector2(96, 0))
	var behind: TwilightMonster = spawn(Vector2(-48, 0))
	if wear(357601, 0).is_empty(): return
	check(int(option_row(24801).get("probability", 0)) == 30000 and int(ATTACK.spell(119821).base) == 100 and int(ATTACK.spell(119821).angle) == 60, "어비스 웨이브 3%: base 100, 60 degrees")
	var both: bool = false
	for i: int in 20:
		beside.hp = beside.max_hp
		var row: Dictionary = fire(24801, target)
		if int(row.get("targets", 0)) == 2 and target.hp <= target.max_hp - 101 and beside.hp <= beside.max_hp - 101: both = true; break
	check(both and behind.hp == behind.max_hp, "the wave hits forward only")
	for actor: TwilightMonster in [target, beside, behind]: actor.free()

func demonic_touch() -> void:
	if wear(233812, 10).is_empty(): return
	check(int(option_row(12852).get("probability", 0)) == 50000, "영웅의 빛나는 성장 티셔츠 +10: 데모닉 터치 5%")
	var target: TwilightMonster = spawn(Vector2(30, 0))
	var near: TwilightMonster = spawn(Vector2(60, 0))
	world.hp = 1
	near.hp = near.max_hp
	var row: Dictionary = fire(12852, target)
	check(target.max_hp - target.hp == 50 and near.max_hp - near.hp == 50 and world.hp == 1 + 8, "50 to each, 8%% of 100 back: %s HP %d" % [row, world.hp])
	check(is_equal_approx(float(world.skill_cooldowns.get("equipment523|%s|77042" % str(option_row(12852).instance_id), 0)), 7.0), "reuse 7 s")
	target.free(); near.free()

func petrify_and_poison() -> void:
	if wear(298048).is_empty(): return
	check(int(option_row(17488).get("probability", 0)) == 10000, "말하는 섬의 마력: 바포메트 커스 1%")
	var target: TwilightMonster = spawn(Vector2(30, 0))
	target.max_hp = 20000
	var landed: bool = false
	for i: int in 5:
		calm(target)
		if int(fire(17488, target).get("debuffs", 0)) == 1: landed = true; break
	check(landed and target.is_stunned() and target.stun_remaining >= 2.0 and target.stun_remaining <= 3.0 and target.poison_tick_damage == 600, "바포메트 커스: 2~3 s, 3%% of max HP a second = %d" % target.poison_tick_damage)
	target.max_hp = 2000000000
	calm(target)
	PROC.run(world, PROC.plan(98808), target, {}, "x|")
	check(target.poison_tick_damage in [0, 900], "at most 900")
	if wear(312074, 8).is_empty(): return
	check(int(option_row(18874).get("probability", 0)) == 50000, "스냅퍼의 청사 반지 +8: 청사의 맹독 5%")
	calm(target)
	fire(18874, target)
	check(target.is_poisoned() and target.poison_tick_damage == 100 and is_equal_approx(target.poison_remaining, 5.0), "청사의 맹독: 100 a second, 5 s")
	target.free()

func turn_undead() -> void:
	if wear(3572).is_empty(): return
	check(int(option_row(481).get("probability", 0)) == 10000, "천사의 지팡이: 턴 언데드 1%")
	var target: TwilightMonster = spawn(Vector2(30, 0))
	check(fire(481, target, "melee", 1500).is_empty(), "nothing on a living monster")
	target.undead = true
	var killed: bool = false; var enraged: bool = false
	for i: int in 60:
		calm(target)
		PROC.run(world, PROC.plan(2142), target, {}, "x|")
		var dealt: int = target.max_hp - target.hp
		if dealt > 0: killed = check(dealt >= 10999 and dealt <= 1009999, "9999 + 1000d1000: %d" % dealt); target.hp = target.max_hp
		elif modifier(target, "source_melee_hit") == 8.0: enraged = modifier(target, "ac") == 10.0 and modifier(target, "source_melee_damage") == 2.0
		if killed and enraged: break
	check(killed and enraged, "a failure enrages it half the time (버서커스 31521)")
	check(not fire(481, target).is_empty(), "fires on an undead")
	target.is_boss = true
	calm(target); target.hp = target.max_hp
	for i: int in 30: PROC.run(world, PROC.plan(2142), target, {}, "x|")
	check(target.hp == target.max_hp, "a boss is spared, as by the skill")
	target.free()

## How many of 60 landed casts of a monster's spell leave their status.
func monster_status(caster: TwilightMonster, spell: int) -> int:
	var spells: RefCounted = world.patch523_npc_spells
	var landed: int = 0
	caster.magic_accuracy = 100000
	caster.stun_accuracy = 100000
	for i: int in 60:
		spells.player_buffs = {}
		if spells.apply_status(caster, spell) and not spells.player_buffs.is_empty(): landed += 1
	return landed

func rampage() -> void:
	if wear(338481, 0).is_empty(): return
	check(int(option_row(20431).get("probability", 0)) == 50000 and int(option_row(19831, "defence").get("probability", 0)) == 50000, "할파스의 투구: 램페이지 5% attacking and attacked")
	var target: TwilightMonster = spawn(Vector2(30, 0))
	var before: float = world._active_item_buff_percent("move_speed")
	check(bool(fire(20431, target).get("buffed", false)), "램페이지 fires")
	check(is_equal_approx(world._active_item_buff_percent("move_speed") - before, 15.0) and AURA.buff_value(world, "attack_speed") == 15 and AURA.buff_value(world, "damage_amp_pct") == 15, "speeds and damage +15%")
	world.player.apply_stun(3.0); world.player.apply_hold(3.0); world.player.apply_fear(3.0, Vector2.ZERO)
	check(not world.player.is_stunned() and not world.player.is_held() and not world.player.is_feared() and AURA.blocks_buff_group(world, 4), "no stun, hold or fear")
	# Nor by the original spells monsters cast, which keep their own timers:
	# {kind: [NpcClass, SpellClass]}. 100% 얼음 and 석화 내성 are rows of it too.
	var spells: RefCounted = world.patch523_npc_spells
	var cast: Dictionary = {"stun":[855, 366], "hold":[18371, 6531], "fear":[75431, 66511], "ice":[64862, 53322], "lapidification":[285, 272]}
	for kind: String in cast:
		check(spells.catalog._admit_original_actor(SOURCE.row("NpcClass", cast[kind][0])) and spells.status_plan(cast[kind][1]).get("kind") == kind, "class %d casts a %s" % [cast[kind][0], kind])
		check(monster_status(target, cast[kind][1]) == 0, "the %s of a monster's spell is refused" % kind)
	check(not world.player.is_stunned(), "no lock is left")
	AURA.tick(world, 5.1)
	check(world._active_item_buff_percent("move_speed") == before and not AURA.blocks_buff_group(world, 4), "5 s")
	for kind: String in cast: check(monster_status(target, cast[kind][1]) > 0, "after it the %s lands" % kind)
	spells.clear()
	world.player.clear_status_effects()
	world.player.apply_stun(3.0)
	check(world.player.is_stunned(), "then controls work again")
	world.skill_cooldowns.clear()
	for i: int in 300: ATTACK.on_damaged(world, 50, "melee")
	check(AURA.buff_value(world, "attack_speed") == 0, "not while unable to act")
	world.player.clear_status_effects()
	for i: int in 300: ATTACK.on_damaged(world, 9, "melee")
	check(AURA.buff_value(world, "attack_speed") == 0, "a hit under 10 damage does not count")
	for i: int in 300: ATTACK.on_damaged(world, 50, "melee")
	check(AURA.buff_value(world, "attack_speed") == 15 and is_equal_approx(float(world.skill_cooldowns.values().max()), 60.0), "attacked: fires, reuse 60 s")
	AURA.reset(world)
	target.free()

func guarder() -> void:
	if wear(185343, 0).is_empty(): return
	check(int(option_row(8653, "defence").get("probability", 0)) == 150000, "신념의 가더: 15%")
	var cut: int = 0
	for i: int in 2000: cut += 1 if ATTACK.incoming(world, "ranged", true, 500) == 400 else 0
	check(absf(cut - 300.0) < 80.0, "ranged spell hits -100: %d of 2000" % cut)
	var other: int = 0
	for i: int in 200: other += 1500 - ATTACK.incoming(world, "ranged", false, 500) - ATTACK.incoming(world, "magic", true, 500) - ATTACK.incoming(world, "melee", true, 500)
	check(other == 0, "no other hit")
	# The same through a monster's real spell hit.
	var caster: TwilightMonster = spawn(Vector2(30, 0))
	caster.magic_accuracy = 100000
	var taken: Dictionary = {}
	for i: int in 400:
		world.hp = 1000000
		world._on_player_hit(caster, 5000, "magic", true, "ranged")
		var lost: int = 1000000 - world.hp
		taken[lost] = int(taken.get(lost, 0)) + 1
	var amounts: Array = taken.keys()
	check(amounts.any(func(lost: int) -> bool: return lost > 100 and taken.has(lost - 100) and taken[lost] > taken[lost - 100]), "a monster's ranged spell hit loses 100 now and then: %s" % taken)
	caster.free()

## 실렌의 가호 (#271258 and three more): 5 % when hit, 4 s in which no hit goes
## below the HP it fired at, again after 12 s.
func siren() -> void:
	var plans: Array = []
	for index: int in SOURCE.row_count("InvokeOption"):
		var row: Dictionary = SOURCE.row_at("InvokeOption", index)
		if ATTACK.defensive(row) and int(row.InvokeOptionTypeID) == 2 and bool(PROC.plan(int(row.Param1)).self_buff.hold_hp): plans.append(int(row.ID))
	check(plans.has(16608) and plans.has(16618), "실렌's two options hold HP: %s" % [plans])
	evidence["hold_hp"] = plans
	for armor: int in [271278, 271298, 271318, 271258]:
		if wear(armor, 0).is_empty(): return
		for option: int in [16608, 16618]: check(int(option_row(option, "defence").get("probability", 0)) == 50000, "#%d: option %d at 5%%" % [armor, option])
	world.max_hp = 1000000
	world.hp = 500000
	var fired_at: int = -1
	for i: int in 2000:
		world.skill_cooldowns.clear()
		world.hp = 500000 - i
		ATTACK.on_damaged(world, 100, "magic" if i % 2 == 1 else "melee")
		if ATTACK.fired.any(func(entry: Dictionary) -> bool: return int(entry.spell) == 89788): fired_at = world.hp; break
	if not check(fired_at > 0 and AURA.buff_value(world, "slow_ignore_pct") == 60, "it fires when hit, with 60%% slow ignored: %d" % fired_at): return
	var cooldown: Array = world.skill_cooldowns.keys().filter(func(key: String) -> bool: return key.ends_with("|89788"))
	check(cooldown.size() == 1 and is_equal_approx(float(world.skill_cooldowns[cooldown[0]]), 12.0), "again after 12 s")
	var attacker: TwilightMonster = spawn(Vector2(30, 0))
	attacker.melee_accuracy = 100000
	attacker.magic_accuracy = 100000
	for i: int in 40: world._on_player_hit(attacker, 200000, ["melee", "ranged", "magic"][i % 3], true)
	world._on_player_poison_tick(5000000)
	world._on_player_bleed_tick(5000000)
	world.apply_patch523_secondary_damage(5000000, "시험")
	check(world.hp >= fired_at, "no hit, poison, bleeding or other damage goes below it: %d of %d" % [world.hp, fired_at])
	world.hp = fired_at + 1000
	world.apply_patch523_secondary_damage(400, "시험")
	check(world.hp == fired_at + 600, "HP healed above it is lost as usual: %d" % (world.hp - fired_at))
	world.hp = 100
	world.apply_patch523_secondary_damage(400, "시험")
	check(world.hp == 100, "HP spent below it neither falls nor rises: %d" % world.hp)
	world.hp = fired_at
	AURA.tick(world, 4.1)
	world.apply_patch523_secondary_damage(1000, "시험")
	check(world.hp == fired_at - 1000, "after 4 s damage counts again: %d" % (world.hp - fired_at))
	attacker.free()
	clean()

func isabel() -> void:
	if wear(226972, 0).is_empty(): return
	check(int(option_row(12392).get("probability", 0)) == 10000, "이자벨의 귀걸이: 이자벨의 질투 1%")
	var target: TwilightMonster = spawn(Vector2(30, 0))
	check(fire(12392, target, "melee", 1500).is_empty(), "users only")
	target.set_meta("is_player_combatant", true)
	var before: int = world._active_item_buff_total("damage_reduction")
	check(not fire(12392, target).is_empty() and modifier(target, "reduction") == -5.0 and world._active_item_buff_total("damage_reduction") - before == 5, "5 reduction taken from a user")
	AURA.tick(world, 5.1)
	check(world._active_item_buff_total("damage_reduction") == before, "for 5 s")
	if not wear(232364, 0).is_empty():
		check(not fire(12814, target).is_empty() and modifier(target, "pvp_damage_reduction") == -5.0 and AURA.buff_value(world, "pvp_damage_reduction") == 5, "이자벨의 시기: PvP reduction")
	AURA.reset(world)
	target.free()

func mythic_draws() -> void:
	var uid: String = wear(450, 0)
	if uid.is_empty(): return
	var groups: Dictionary = {}
	for row: Dictionary in SOURCE.related("ItemInvokeReplacementEntityView", "ItemInvokeReplacementID", world.item_invoke523.replacement_id(world.item_instances[uid].record)):
		for bonus: Dictionary in PROFILES._effects("ItemInvokeReplacementBonus", "ItemInvokeReplacementBonusGroupID", int(row.ItemInvokeReplacementBonusGroupID)):
			if int(bonus.bonus.BonusApplicationTargetID) in [6854, 6904, 6914]: groups[int(bonus.bonus.BonusApplicationTargetID)] = [str(int(row.SlotNumber)), int(row.ItemInvokeReplacementBonusGroupID), int(bonus.bonus.Value)]
	if not check(groups.size() == 3, "위크니스, 데스 패럴라이즈 and 데스 홀드 can be drawn"): return
	var target: TwilightMonster = spawn(Vector2(30, 0))
	for option: int in groups:
		# The draw as a save holds it.
		world.item_invoke523.import_state({"schema":1, "rolled":{uid:{groups[option][0]:groups[option][1]}}})
		check(int(option_row(option).get("probability", 0)) == groups[option][2], "%d: its own chance %d" % [option, groups[option][2]])
		var landed: bool = false
		for i: int in 8:
			calm(target)
			if int(fire(option, target).get("debuffs", 0)) == 1: landed = true; break
		check(landed, "%d lands" % option)
		match option:
			6854: check(modifier(target, "source_melee_damage") == -5.0 and modifier(target, "source_melee_hit") == -1.0, "위크니스: melee damage -5, hit -1")
			6904: check(target.is_stunned() and modifier(target, "reduction") == -10.0, "데스 패럴라이즈: petrified, reduction -10")
			6914: check(target.is_held() and not target.is_stunned() and modifier(target, "source_melee_evasion") == -10.0 and modifier(target, "source_ranged_evasion") == -10.0, "데스 홀드: held, evasion -10")
	target.free()

func unworn() -> void:
	clean()
	var target: TwilightMonster = spawn(Vector2(30, 0))
	check(ATTACK.worn_rows(world).attack.is_empty() and ATTACK.worn_rows(world).defence.is_empty(), "nothing worn: no rows")
	var builds: Variant = ATTACK.worn_rows(world)
	for i: int in 50: attack(target)
	check(is_same(builds, ATTACK.worn_rows(world)), "attacks do not rebuild the rows")
	target.free()
