extends SceneTree
## Monster attacks as the original rows have them, on actual Main with the
## original pack (2026-12-24 user decision "몬스터 공격력 원본대로해"): one
## NpcAttack row per attack by its Prob weight, that row's dice or spell and its
## own Range, NextAttack after it, and no local multiplier on hit or damage.
## Before: three quarters of the monsters hit for a fixed 8 (doubled twice), at
## the melee distance, and no monster ever cast a spell.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const ROSTER = preload("res://scripts/monsters/base508_source_roster.gd")
const SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
const WARD = preload("res://scripts/loot/native_manual_scrolls523.gd")
const STATUS = preload("res://scripts/skills/status_service.gd")
const CELL := 58.0
const WEREWOLF := 248
const ZOMBIE := 280
const ORC_ARCHER := 258
const SKELETON_ARCHER := 282
const DARK_ELF := 334
const GHOUL := 285 # casts 272, 석화
const VENOM := 92392 # 스콜피온, casts 95452, a poison
const SANDMAN := 92302
const SHELOB := 265
## [npc, view, territory link]: the fixed bosses, five without a physical row.
const FIXED := [[47734, 277482, 136562], [47744, 277472, 136572], [63981, 262251, 131021], [64852, 268442, 134152], [71684, 351404, 155534], [89102, 505382, 192332]]
class Arena extends OriginalPlayableField:
	var safe: bool = false
	func walkable(_p: Vector2) -> bool: return true
	func point_clear(_p: Vector2, _radius: float = 18.0) -> bool: return true
	func line_clear(_a: Vector2, _b: Vector2) -> bool: return true
	func is_safe(_p: Vector2) -> bool: return safe
	func path(_from: Vector2, _to: Vector2) -> PackedVector2Array: return PackedVector2Array()
var world: Node
var land: Object
var service
var keys: Dictionary = {}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_NPCATTACK_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.absent(self, "RULES523_NPCATTACK_RESULT", "original monster attacks on actual Main"): return
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	for i: int in 6: await process_frame
	if check(QA.enter_game(world, "기사"), "character ready"):
		await QA.wait_for_aden_source(self, world)
		world.save_timer = -100000
		world.set_process(false)
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world.background_transactions_enabled = false
		world._clear_monsters()
		for i: int in 3: await process_frame
		for region: Dictionary in world.field_map.data.monster_spawn:
			var key: String = str(region.get("source_m_key", ""))
			if key.contains(":npc:"): keys[int(key.get_slice(":npc:", 1).get_slice(":", 0))] = key
		service = world.patch523_npc_spells
		land = world.field_map
		world.level = 80
		if check(service.get("attack_rows") != null and service.host_enabled and service.extensions.enabled, "monster spells are part of play"):
			await every_class()
			multipliers()
			world.field_map = Arena.new()
			choice_and_dice()
			ranges()
			live_cast()
			timed_effects()
			own_rates()
			group_cleanse()
			worn_resistances()
			poison()
			counter_magic()
			healing_and_haste()
			fixed_bosses()
			areas_and_ratio()
			field_spells()
			forced_form()
			world.field_map = land
			death_and_reload()
			await prison_counter()
			pulled_places()
	world.queue_free()
	for i: int in 4: await process_frame
	print("RULES523_NPCATTACK_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

## Hits of `times` that the monster's area stops.
func stopped_hits(target: Node, kind: String, spell: bool, packet: bool = true, times: int = 1000, spell_id: int = 0) -> int:
	var count: int = 0
	for i: int in times:
		if packet: service.extensions.begin_incoming(target, 100000, kind, spell, spell_id)
		if service.extensions.before_damage(target, 100000, kind) == 0: count += 1
	return count

## 기란 감옥 1-4층: 20% of the direct hits do nothing (LandAttribute 504 ->
## BuffClass 62333), with the two general switches off.
func prison_counter() -> void:
	# The death and the reload before this left the field to load again.
	world.set_process(true)
	await QA.wait_for_aden_source(self, world)
	world.set_process(false)
	world.field_population.set_process(false)
	land = world.field_map
	var ext: Object = service.extensions
	var state: int = world.rng.state
	var outside: TwilightMonster = spawn(WEREWOLF, str(keys.get(WEREWOLF, "")))
	if check(outside != null, "a monster of 아덴"):
		check(stopped_hits(outside, "melee", false, true, 50) == 0 and world.rng.state == state, "no roll outside the prison")
		outside.free()
	var expected: Dictionary = {53:[32722, 32719, 32818, 32853], 54:[32720, 32719, 32823, 32816], 55:[32721, 32721, 32754, 32882], 56:[32713, 32714, 32819, 32818]}
	for floor_id: int in expected:
		var given: Array = DEF.related("LandAttribute", "LandID", floor_id).filter(func(row: Dictionary) -> bool: return int(row.LandAttributeTypeID) == 504)
		var box: Dictionary = DEF.row("Territories", int(given[0].TerritoryID)) if given.size() == 1 else {}
		check(given.size() == 1 and int(given[0].Value) == 62333 and [int(box.StartX), int(box.StartY), int(box.EndX), int(box.EndY)] == expected[floor_id], "Land %d has the barrier over the whole floor" % floor_id)
	world.set_process(false)
	var waive: Array = world.ITEM523_TELEPORT_WAIVE + world.DUNGEON523_ENTRY_WAIVE + ["MinLevel", "NpcBuff"]
	var moved: Dictionary = world.content523_enter_land(53, [32732, 32786, 32732, 32786], waive)
	if not check(moved.get("ok", false), "기란 감옥 1층: %s" % [moved]): return
	for i: int in 10: await process_frame
	world.field_population.set_process(true)
	world.set_process(true)
	var target: TwilightMonster = null
	for i: int in 900:
		world.hp = world._effective_max_hp()
		await process_frame
		for slot: Dictionary in world.field_population.slots:
			var actor: Variant = slot.get("monster")
			if target == null and is_instance_valid(actor) and not actor.dead: target = actor
		if target != null and i > 30: break
	world.set_process(false)
	world.field_population.set_process(false)
	if not check(target != null, "the floor has monsters of its own"): return
	target.set_physics_process(false)
	var area: Dictionary = ext._counter_area()
	check(area.get("name", "") == "카운터 배리어" and area.options.size() == 10 and area.options.values().all(func(option: Dictionary) -> bool: return is_equal_approx(option.chance, 0.2)), "ten original options of 20%%: %s" % [area])
	var ids: Dictionary = {}
	for key: Vector2i in area.options: ids[key] = int(area.options[key].id)
	check([ids[Vector2i(1, 0)], ids[Vector2i(2, 0)], ids[Vector2i(3, 0)], ids[Vector2i(1, 1)], ids[Vector2i(2, 1)], ids[Vector2i(3, 1)]] == [6343, 6353, 6363, 6373, 6383, 6393], "one option per attack type: %s" % ids)
	world.rng.seed = 523
	world.hp = world._effective_max_hp()
	var counted: Dictionary = {}
	for kind: String in ["melee", "ranged", "magic"]:
		for spell: bool in [false, true]: counted["%s %s" % [kind, "skill" if spell else "normal"]] = stopped_hits(target, kind, spell)
	for kind: String in ["ai_user", "skill_summon", "local_skill:lmref_c4d92d7699d410cd"]: counted[kind] = stopped_hits(target, kind, false, false)
	evidence["prison_stopped_of_1000"] = counted
	for kind: String in counted: check(absi(int(counted[kind]) - 200) <= 64, "%s: %d of 1000 are stopped" % [kind, counted[kind]])
	check(world.hp == world._effective_max_hp(), "nothing is reflected to the player")
	# IgnoreCounterBarriorProb of the striking spell (SpellBonus, 100 % and 25 %).
	var passed: Array = [stopped_hits(target, "melee", true, true, 1000, 62804), stopped_hits(target, "melee", true, true, 2000, 35372)]
	evidence["prison_stopped_62804_of_1000_and_35372_of_2000"] = passed
	check(passed[0] == 0 and absi(passed[1] - 300) <= 80, "파이널 데스 always passes, 다크 스턴(어벤져) by a quarter: %s" % [passed])
	state = world.rng.state
	for kind: String in ["poison", "bleed", "magic", "skill_counter", "skill_pulse"]: check(stopped_hits(target, kind, false, false, 100) == 0, "%s without a direct hit is never stopped" % kind)
	check(world.rng.state == state, "and rolls nothing")
	# A ghost's own 62333 (spell 54003) gives no second roll.
	ext.actor_buffs[target.get_instance_id()] = [{"id":62333, "actor":weakref(target), "life":target.life_id, "generation":world.combat_generation, "remaining":60.0}]
	var ghost: int = stopped_hits(target, "melee", false)
	check(absi(ghost - 200) <= 64, "a ghost with the buff of its own: %d" % ghost)
	ext.actor_buffs.erase(target.get_instance_id())
	# A real stopped hit: no HP lost, the reason on the screen, the monster stays angry.
	target.hp = target.max_hp
	var hits: int = target.damage_hit_count
	var stopped: bool = false
	for i: int in 200:
		target.aggro_remaining = 0.0
		target.hp = target.max_hp
		hits = target.damage_hit_count
		ext.last_event = {}
		ext.begin_incoming(target, 1, "melee", false)
		target.take_damage(1, false, "melee")
		if ext.last_event.get("kind", "") == "area_counter":
			stopped = true
			break
	check(stopped and target.hp == target.max_hp and target.damage_hit_count == hits and target.aggro_remaining == 10.0, "a stopped hit takes no HP and provokes")
	check(world.combat_vfx.active.any(func(entry: Dictionary) -> bool: return str(entry.get("text", "")) == "카운터 배리어"), "the monster shows 카운터 배리어")
	# Outside the rectangle of the same floor.
	var at: Vector2 = target.global_position
	target.global_position = world.field_map.coordinates.to_world(Vector2(32700, 32700))
	check(stopped_hits(target, "melee", false, true, 200) == 0, "outside the area nothing is stopped")
	target.global_position = at
	check(not ext.environment_enabled and not ext.reaction_enabled, "both general switches stay off")
	drained_hits(target)

## One real normal hit: [HP the monster lost, HP gained, MP it lost, MP gained].
func drained(target: TwilightMonster, damage: int, critical: bool = false) -> Array:
	world.hp = world._effective_max_hp() - 500
	world.mp = 0
	target.mp = 100
	var before: Array = [target.hp, world.hp, target.mp, world.mp]
	world.rng.seed = 523
	world._deal_successful_player_hit(target, damage, critical, "melee", true, false, {}, true)
	return [before[0] - target.hp, world.hp - before[1], before[2] - target.mp, world.mp - before[3]]

## HP is drained only by a hit that took HP; the flat MP drain stays.
func drained_hits(target: TwilightMonster) -> void:
	var options: Dictionary = service.extensions._area.options
	var kept: Dictionary = options.duplicate(true)
	var effects: Dictionary = world.equipment_effects.duplicate(true)
	target.max_hp = 1000000
	target.hp = 1000000
	world._refresh_equipment_effects()
	var plain: Array = []
	var with: Array = []
	for chance: float in [0.0, 1.0]:
		for key: Vector2i in options: options[key].chance = chance
		plain.append(drained(target, 1000))
		world.equipment_effects["source_item_passives"] = {"AttackDrainHP":7, "AttackDrainMP":3}
		world.active_skill_buffs["파워 블러드"] = {"skill_id":"qa", "remaining":60.0, "skill_stats":{"referenceLifesteal":0.05}}
		with.append(drained(target, 1000))
		world.equipment_effects = effects.duplicate(true)
		world.active_skill_buffs.erase("파워 블러드")
	evidence["drain_hit_and_stopped"] = [plain, with]
	var gained: int = with[0][1] - plain[0][1]
	check(plain[0][0] > 0 and gained > 7 and with[0][0] - plain[0][0] == gained, "a landed hit takes and gives 7 + 파워 블러드: %s %s" % [plain[0], with[0]])
	check(with[1][0] == 0 and with[1][1] == 0, "a stopped hit gives no HP: %s" % [with[1]])
	check(with[0].slice(2) == [3, 3] and with[1].slice(2) == [3, 3], "the flat MP drain is as before: %s" % [with])
	# The last hit: the drain is capped by what the monster has left.
	for key: Vector2i in options: options[key].chance = 0.0
	world.equipment_effects["source_item_passives"] = {"AttackDrainHP":7}
	target.max_hp = 5
	target.hp = 5
	world.hp = 100
	var last: int = world.hp
	world._deal_successful_player_hit(target, 1000, false, "melee", true, false, {}, true)
	check(target.dead and world.hp - last == 5, "the killing hit pays the 5 that were left: %d" % (world.hp - last))
	world.equipment_effects = effects
	for key: Vector2i in options: options[key].chance = kept[key].chance

func rows(npc: int) -> Array: return DEF.related("NpcAttack", "NpcClassID", npc)

func spawn(npc: int, key: String = "") -> TwilightMonster:
	# The roster and the setup read the Land; the fight itself needs no walls.
	var arena: Object = world.field_map
	world.field_map = land
	var monster: TwilightMonster = _spawn(npc, key)
	world.field_map = arena
	return monster

func _spawn(npc: int, key: String) -> TwilightMonster:
	var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(monster)
	monster.global_position = world.player.global_position + Vector2(40, 0)
	var found: Dictionary = ROSTER.for_spawn(key, str(land.data.map_id)) if not key.is_empty() else ROSTER.for_spawn_lookup(str(keys.get(npc, "")), str(land.data.map_id), true).record
	if found.is_empty() or not monster.setup(found, world.player, world, null):
		monster.free()
		return null
	monster.apply_hunt_balance()
	monster.set_physics_process(false)
	return monster

## One attack from the choice to its result; {} when none started.
func strike(monster: TwilightMonster, attack: int = -1) -> Dictionary:
	monster.motion.active = false
	monster.motion.released = false
	monster.attack_cooldown = 0.0
	if not service.try_begin(monster, true, attack): return {}
	var used: Dictionary = service.pending[monster.get_instance_id()].duplicate()
	monster.motion.released = true
	service.release(monster, monster.motion.sequence)
	monster.motion.active = false
	return used

func every_class() -> void:
	var checked: int = 0
	var wrong: Array = []
	var stopped: Array = []
	for npc: int in keys:
		var monster: TwilightMonster = spawn(npc)
		if monster == null: continue
		checked += 1
		var plan: Dictionary = service.attack_rows.plan(service, npc)
		var hits: Array = rows(npc).filter(func(row: Dictionary) -> bool: return not bool(row.IsSpell) and (int(row.DiceCount) > 0 or int(row.DiceBonus) > 0))
		if hits.is_empty() and plan.is_empty(): stopped.append(npc)
		elif not service.owns_actor(monster): wrong.append(npc)
		for i: int in plan.get("picks", []).size():
			var kept: Dictionary = plan.picks[i]
			var source: Dictionary = DEF.row("NpcAttack", int(kept.id))
			if plan.weights[i] != int(source.Prob) or not is_equal_approx(kept.reach, maxi(1, int(source.Range)) * CELL): wrong.append(kept.id)
			var native: Dictionary = DEF.row("SpellClass", int(source.SpellID)) if bool(source.IsSpell) else {}
			var area: float = int(native.get("TargetAreaRadius", 0)) * CELL if int(native.get("TargettingTypeID", 0)) == 1 else 0.0
			if kept.change_target != int(source.ChangeTarget) or not is_equal_approx(kept.area, area) or kept.wait_msec != int(source.FixedDelayTime): wrong.append(kept.id)
			if not bool(source.IsSpell) and kept.dice != {"base":int(source.DiceBonus), "count":int(source.DiceCount), "spots":int(source.DiceSpots)}: wrong.append(kept.id)
		monster.free()
		if checked % 20 == 0: await process_frame
	evidence["classes"] = {"checked":checked, "without_original_attack":stopped, "compile_ms":service.attack_rows.compile_usec / 1000.0}
	check(checked > 150 and wrong.is_empty(), "every Aden class attacks with its own rows, weights, dice and ranges: %d, wrong %s" % [checked, wrong])
	# A class without any row that can run keeps the game's basic strike.
	for npc: int in stopped:
		var monster: TwilightMonster = spawn(npc)
		check(not service.owns_actor(monster) and monster.attack_power > 0, "#%d keeps the basic strike" % npc)
		monster.free()

func multipliers() -> void:
	var wolf: TwilightMonster = spawn(WEREWOLF)
	check(world.monster_hit_multiplier(wolf) == 1.0 and world.monster_damage_multiplier(wolf) == 1.0 and wolf.hunt_physical_roll(10) == 10 and wolf.attack_power == 8 and wolf.melee_accuracy == wolf.monster_level + 12, "no multiplier on an ordinary monster: accuracy %d" % wolf.melee_accuracy)
	check(is_equal_approx(world._monster_chance_for_accuracy(wolf, "melee", 40), world._physical_hit_chance(40, world._effective_ac(), world._avoidance_for_attack_type("melee"))), "its hit chance is the base formula")
	check(wolf.ai_user_power() == 16, "an AI user takes the same strike as before: %d" % wolf.ai_user_power())
	wolf.field_boss_presentation = true
	check(world.monster_hit_multiplier(wolf) == 1.0 and world.monster_damage_multiplier(wolf) == 1.0, "nor on a boss")
	# Hosts the game balances itself keep theirs: raid, siege guard, helpers.
	wolf.local_power = true
	check(world.monster_hit_multiplier(wolf) == 5.0 and world.monster_damage_multiplier(wolf) == 2.0 and wolf.hunt_physical_roll(10) == 20 and not service.owns_actor(wolf), "a raid boss keeps x5 and x2")
	wolf.field_boss_presentation = false
	check(world.monster_hit_multiplier(wolf) == 3.0, "a siege guard keeps x3")
	wolf.local_power = false
	wolf.set_meta("is_player_combatant", true)
	check(world.monster_hit_multiplier(wolf) == 3.0 and world.monster_damage_multiplier(wolf) == 1.0, "an AI user keeps x3 on its hit chance only")
	wolf.free()

## Rows come out in the proportion of Prob and hit with their own dice.
func choice_and_dice() -> void:
	for npc: int in [WEREWOLF, ZOMBIE, SHELOB]:
		var monster: TwilightMonster = spawn(npc)
		if not check(monster != null, "#%d stands" % npc): continue
		var plan: Dictionary = service.attack_rows.plan(service, npc)
		service.row_rng.seed = 523
		var seen: Dictionary = {}
		var tries: int = 6000
		for i: int in tries:
			var row: Dictionary = service._pick(monster, plan)
			seen[row.id] = int(seen.get(row.id, 0)) + 1
		var far: Array = []
		for i: int in plan.picks.size():
			var expected: float = float(plan.weights[i]) / float(plan.total)
			if absf(float(seen.get(plan.picks[i].id, 0)) / tries - expected) > 0.03: far.append([plan.picks[i].id, expected, seen.get(plan.picks[i].id, 0)])
		check(far.is_empty(), "#%d chooses by Prob: %s" % [npc, far])
		monster.free()
	var wolf: TwilightMonster = spawn(WEREWOLF)
	world.max_hp = 100000000
	var low: Dictionary = {}
	var high: Dictionary = {}
	for i: int in 400:
		world.hp = world.max_hp
		var used: Dictionary = strike(wolf)
		if used.is_empty(): check(false, "늑대인간 strikes"); break
		var raw: int = int(service.last_event.get("raw", -1))
		low[used.attack.ID] = mini(int(low.get(used.attack.ID, 1000000)), raw)
		high[used.attack.ID] = maxi(int(high.get(used.attack.ID, 0)), raw)
	for id: Variant in low:
		var source: Dictionary = DEF.row("NpcAttack", int(id))
		var least: int = int(source.DiceBonus) + int(source.DiceCount)
		var most: int = int(source.DiceBonus) + int(source.DiceCount) * int(source.DiceSpots)
		check(low[id] >= least and high[id] <= most and high[id] > least, "늑대인간 row %d rolls %d~%d: %d~%d" % [id, least, most, low[id], high[id]])
	check(low.size() == 2, "both of its rows are used: %s" % [low.keys()])
	wolf.free()

func ranges() -> void:
	for pair: Array in [[ORC_ARCHER, 8], [SKELETON_ARCHER, 9], [DARK_ELF, 9]]:
		var archer: TwilightMonster = spawn(pair[0])
		if not check(archer != null, "#%d stands" % pair[0]): continue
		var plan: Dictionary = service.attack_rows.plan(service, pair[0])
		var bow: Dictionary = plan.picks.filter(func(row: Dictionary) -> bool: return not bool(row.native) and is_equal_approx(row.reach, pair[1] * CELL))[0]
		archer.global_position = world.player.global_position + Vector2(pair[1] * CELL - 4.0, 0)
		service.choices[archer.get_instance_id()] = {"life":archer.life_id, "row":bow, "at":int(service._clock_msec)}
		check(is_equal_approx(service.reach(archer, 400.0), pair[1] * CELL), "#%d stands off at its bow's range %d" % pair)
		archer.attack_cooldown = 0.0
		check(archer.last_attack_row.is_empty(), "#%d has no last row before its first attack" % pair[0])
		check(service.try_begin(archer, true) and service.pending[archer.get_instance_id()].attack.ID == bow.id, "#%d shoots from there" % pair[0])
		check(int(archer.last_attack_row.get("id", 0)) == int(bow.id) and archer.last_attack_row.has("change_target"), "#%d keeps the row it began" % pair[0])
		service.clear()
		# A row that does not reach is walked up to, never used from afar.
		var close: Array = plan.picks.filter(func(row: Dictionary) -> bool: return row.reach < 4 * CELL)
		service.choices[archer.get_instance_id()] = {"life":archer.life_id, "row":close[0], "at":int(service._clock_msec)}
		archer.motion.active = false
		check(not service.try_begin(archer, true) and service.reach(archer, 400.0) < 4 * CELL, "#%d walks up for its close row" % pair[0])
		# A body that cannot walk takes a row that reaches.
		archer.apply_hold(5.0)
		check(is_equal_approx(service.reach(archer, 400.0), pair[1] * CELL), "#%d shoots when held" % pair[0])
		archer.free()
		service.clear()

## The monster's own AI step, not the test, starts and lands the spell.
func live_cast() -> void:
	var zombie: TwilightMonster = spawn(ZOMBIE)
	var plan: Dictionary = service.attack_rows.plan(service, ZOMBIE)
	var spell: Dictionary = plan.by_id[74932]
	zombie.aggro_remaining = 100.0
	service.choices[zombie.get_instance_id()] = {"life":zombie.life_id, "row":spell, "at":int(service._clock_msec)}
	world.hp = world.max_hp
	var landed: bool = false
	for i: int in 200:
		world.hp = world.max_hp
		zombie._physics_step(1.0 / 60.0)
		if service.last_event.get("phase") == "impact": landed = int(service.last_event.spell_id) == 1572; break
	check(landed, "좀비 casts its poison by itself: %s" % [service.last_event])
	zombie.free()
	service.clear()

func land_status(monster: TwilightMonster, spell: int) -> bool:
	for i: int in 200:
		if service.apply_status(monster, spell): return true
	return false

## Puts an original item on, whatever was in that slot; its slot, "" if refused.
func wear(id: int) -> String:
	var supply: Script = preload("res://scripts/loot/patch523_item_inventory.gd")
	if not check(supply.commit(world, [{"item_class_id":id, "amount":1, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), "issue #%d" % id): return ""
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) != id: continue
		world._equip_or_acquire_item(world.item_instances[uid].record, false, uid)
		world._invalidate_equipment_static()
		world.equipment_buff523.invalidate()
		for slot: String in world.equipped_items:
			if str(world.equipped_items[slot].get("instance_id", "")) == uid: return slot
	check(false, "#%d is worn" % id)
	return ""

func strip(slot: String) -> void:
	world.equipped_items.erase(slot)
	world._invalidate_equipment_static()
	world.equipment_buff523.invalidate()

## How many of 1000 casts take hold.
func taken_hold(actor: TwilightMonster, spell: int) -> int:
	var count: int = 0
	world.rng.seed = 523
	for i: int in 1000:
		if service.apply_status(actor, spell): count += 1
		service.clear()
	return count

## SpellHitProbability rows of 에스카로스's 하이드 (stun 61924) and 퍼포 (hold
## 61984), which name no SpecialResistanceType, and of the stun 852, which does.
func own_rates() -> void:
	var actor: TwilightMonster = spawn(GHOUL)
	for npc: int in [71824, 71844, 39164]: check(service.catalog._admit_original_actor(DEF.row("NpcClass", npc)), "#%d's spells are known" % npc)
	var seen: Dictionary = {}
	# Base 12 %, 5 %p a level, at most 50 %.
	for row: Array in [[-3, 0.0], [0, 0.12], [3, 0.27], [20, 0.5]]:
		actor.monster_level = world.level + int(row[0])
		var landed: float = taken_hold(actor, 61924) / 1000.0
		seen["61924 %+d" % row[0]] = landed
		check(is_equal_approx(service.row_chance(actor, service.status_plan(61924).chance, 0.0), row[1]) and absf(landed - float(row[1])) <= (0.0 if row[1] == 0.0 else 0.05), "하이드 %+d levels: %.0f %%, landed %.3f" % [row[0], row[1] * 100.0, landed])
	# No ByLevel row: the level changes nothing, the MR takes a little.
	var hold: float = service.row_chance(actor, service.status_plan(61984).chance, 0.0)
	check(is_equal_approx(hold, 0.12 - world._effective_mr() * 0.0005) and absf(taken_hold(actor, 61984) / 1000.0 - hold) <= 0.04, "퍼포: %.3f at MR %d" % [hold, world._effective_mr()])
	# 55 %, at most 99 %; the stun resistance is a share of what is left.
	actor.monster_level = world.level + 20
	var stun: Dictionary = service.status_plan(852)
	check(str(stun.kind) == "stun" and is_equal_approx(service.row_chance(actor, stun.chance, 0.0), 0.99) and is_equal_approx(service.row_chance(actor, stun.chance, 40.0), 0.594), "stun 852 at +20 levels: 99 %%, 59.4 %% with 40 %% resistance")
	var resisted: float = service.row_chance(actor, stun.chance, float(world._stun_resistance_stat()))
	seen["852"] = [taken_hold(actor, 852) / 1000.0, resisted, world._stun_resistance_stat()]
	check(absf(float(seen["852"][0]) - resisted) <= 0.05, "stun 852 lands with the player's stun resistance: %s" % [seen["852"]])
	service.clear()
	evidence["own_rates"] = seen
	actor.free()

## A cleanse names the BuffGroup: it also ends 에스카로스's 하이드 stun 61924 and
## 퍼포 hold 61984, which name no SpecialResistanceType.
func group_cleanse() -> void:
	var actor: TwilightMonster = spawn(GHOUL)
	for npc: int in [71824, 71844]: check(service.catalog._admit_original_actor(DEF.row("NpcClass", npc)), "#%d's spells are known" % npc)
	for row: Array in [[61924, 66584, "stun", "hold"], [61984, 66444, "hold", "stun"]]:
		service.clear()
		actor.monster_level = world.level + 20
		check(land_status(actor, row[0]) and service.player_buffs.has(row[1]) and world.player.source_523_movement_blocked, "%d holds the player" % row[0])
		STATUS.cleanse(world.player, [row[3]])
		check(service.player_buffs.has(row[1]), "a %s cleanse leaves %d" % [row[3], row[1]])
		check(STATUS.needs_cleanse(world.player, [row[2]]), "a %s cleanse sees %d" % [row[2], row[1]])
		STATUS.cleanse(world.player, [row[2]])
		check(service.player_buffs.is_empty() and not world.player.source_523_movement_blocked, "and ends it")
	service.clear()
	actor.free()

## 석화 / 암흑 내성 and 둔화 면역 of worn items against original monster spells.
func worn_resistances() -> void:
	var actor: TwilightMonster = spawn(GHOUL)
	var arena: Object = world.field_map # Wearing an item saves, and that puts the real field back.
	var kept: Array = [world.level, world.equipped_items.duplicate(true), world.inventory.duplicate(true), world.item_instances.duplicate(true)]
	world.level = 95
	world.equipped_items.clear()
	world._invalidate_equipment_static()
	check(service.catalog._admit_original_actor(DEF.row("NpcClass", 71884)), "로머's spells are known")
	check(int(service.status_plan(272).resist) == 2 and int(service.status_plan(62374).resist) == 5, "272 rolls against 석화, 62374 against 암흑")
	actor.monster_level = world.level
	var counted: Dictionary = {}
	for row: Array in [[515, 272, "lapidification", 30], [286661, 62374, "dark", 100]]:
		var bare: int = taken_hold(actor, row[1])
		var slot: String = wear(row[0])
		if slot.is_empty(): continue
		check(service.worn_resistance(row[2]) == float(row[3]), "#%d gives %d%% %s: %s" % [row[0], row[3], row[2], service.worn_resistance(row[2])])
		check(int(world._character_stats_snapshot()[service.WORN_RESISTANCE[row[2]]]) == row[3], "the sheet shows the same number")
		var chance: float = service.row_chance(actor, service.status_plan(row[1]).chance, service.worn_resistance(row[2]))
		counted[row[0]] = [bare, taken_hold(actor, row[1]), chance]
		strip(slot)
		var open: float = service.row_chance(actor, service.status_plan(row[1]).chance, 0.0)
		check(open > 0.2 and (is_zero_approx(chance) if row[3] >= 100 else chance < open), "#%d lowers %.3f to %.3f" % [row[0], open, chance])
		check(absf(bare / 1000.0 - open) <= 0.06 and absf(counted[row[0]][1] / 1000.0 - chance) <= (0.0 if row[3] >= 100 else 0.06), "#%d: %s of 1000" % [row[0], counted[row[0]]])
	# 린드비오르's armour: a monster's slow takes no speed. BuffClass 249: 30%.
	var speed: float = world._effective_move_speed_multiplier()
	service.apply_player_buff(249, 10.0, {"MoveSpeedDecrease":300000})
	check(is_equal_approx(world._effective_move_speed_multiplier(), maxf(0.5, speed * 0.7)), "a slow takes 30%% of the speed")
	service.clear()
	var armour: String = wear(221301)
	if not armour.is_empty():
		speed = world._effective_move_speed_multiplier()
		service.apply_player_buff(249, 10.0, {"MoveSpeedDecrease":300000})
		check(service.player_buffs.has(249) and is_equal_approx(world._effective_move_speed_multiplier(), speed) and service.modifier("MoveSpeedDecrease") == 0.0, "and nothing from the wearer of #221301")
		service.clear()
		strip(armour)
	evidence["worn_resistance_holds"] = counted
	world.level = kept[0]
	world.equipped_items = kept[1]
	world.inventory = kept[2]
	world.item_instances = kept[3]
	world._invalidate_equipment_static()
	world.equipment_buff523.invalidate()
	world.field_map = arena
	actor.free()

func timed_effects() -> void:
	var ghoul: TwilightMonster = spawn(GHOUL)
	if not check(ghoul != null, "구울 stands"): return
	# 석화: a first effect, then the locking one for its own 10 s.
	check(land_status(ghoul, 272) and service.player_buffs.has(302) and not service.blocks("CannotMove"), "석화 starts with its warning effect: %s" % [service.player_buffs.keys()])
	service.tick(float(service.player_buffs.get(302, {}).get("remaining", 0.0)) + 0.01)
	check(service.player_buffs.has(115) and is_equal_approx(float(service.player_buffs[115].remaining), 10.0) and service.blocks("CannotMove") and service.blocks("CannotUseItem") and world.player.source_523_movement_blocked, "then holds the player for its 10 s: %s" % [service.player_buffs])
	service.tick(10.01)
	check(service.player_buffs.is_empty() and not world.player.source_523_movement_blocked and not world.player.source_523_attack_blocked, "and ends by itself")
	# Ends on a cleanse, a map change, death and a load; it is never saved.
	land_status(ghoul, 272)
	check(STATUS.needs_cleanse(world.player, ["lapidification"]) and not STATUS.needs_cleanse(world.player, ["poison"]), "a cleanse sees its kind")
	STATUS.cleanse(world.player, ["lapidification"])
	check(service.player_buffs.is_empty(), "a cleanse of that kind ends it, without the lock after it")
	service.apply_player_buff(115, 10.0, service.buff_values(115))
	world.combat_generation += 1
	service.tick(0.0)
	check(service.player_buffs.is_empty() and not world.player.source_523_movement_blocked, "a map change ends it")
	service.apply_player_buff(115, 10.0, service.buff_values(115))
	world._clear_combat_actions()
	check(service.player_buffs.is_empty() and not world.player.source_523_movement_blocked, "death and loading a save end it")
	# In a safe zone nothing starts and nothing in flight lands.
	service.clear()
	ghoul.motion.active = false
	ghoul.attack_cooldown = 0.0
	check(service.try_begin(ghoul, true, 74472), "the cast begins")
	world.field_map.safe = true
	ghoul.motion.released = true
	service.release(ghoul, ghoul.motion.sequence)
	check(service.player_buffs.is_empty() and service.last_event.get("phase") == "cast", "a spell in flight does not reach a safe zone")
	ghoul.motion.active = false
	ghoul.attack_cooldown = 0.0
	check(not service.try_begin(ghoul, true), "and none starts there")
	service.apply_player_buff(115, 2.0, service.buff_values(115))
	service.tick(2.1)
	check(service.player_buffs.is_empty(), "one already there still runs out")
	world.field_map.safe = false
	# 100% resistance of that kind is an immunity (the lock carries its own).
	service.apply_player_buff(302, 5.0, service.buff_values(302))
	var again: int = 0
	for i: int in 60: again += int(service.apply_status(ghoul, 272))
	check(again == 0, "no second 석화 during the first: %d of 60" % again)
	service.clear()
	# The numbers a debuff names reach the player's own.
	var before: Array = [world._effective_mr(), world._effective_ac(), world._damage_reduction_stat(), world._melee_accuracy_stat(), world._effective_move_speed_multiplier()]
	service.apply_player_buff(115, 5.0, {"MagicResist":-20, "ArmorClassBonus":-12, "MeleeHit":-6, "MoveSpeedDecrease":300000})
	var during: Array = [world._effective_mr(), world._effective_ac(), world._damage_reduction_stat(), world._melee_accuracy_stat(), world._effective_move_speed_multiplier()]
	check(during[0] == before[0] - 20 and during[1] == before[1] + 12 and during[3] == before[3] - 6 and is_equal_approx(during[4], maxf(0.5, before[4] * 0.7)), "MR -20, AC +12, hit -6, 30%% slower: %s -> %s" % [before, during])
	check(is_equal_approx(world.player.equipment_move_speed_multiplier, during[4]), "the player walks at that speed")
	service.tick(5.1)
	check(is_equal_approx(world.player.equipment_move_speed_multiplier, before[4]), "and at the former one afterwards")
	ghoul.free()

## The real death and the real save: no debuff outlives them, none is stored.
func death_and_reload() -> void:
	service.apply_player_buff(115, 600.0, service.buff_values(115))
	check(world._save_game(true) == OK and not FileAccess.get_file_as_string(world.save_path()).contains("player_buffs"), "a debuff is not part of the save")
	world._load_game(true)
	world.field_population.set_process(false)
	check(service.player_buffs.is_empty() and not world.player.source_523_movement_blocked and not world.player.source_523_attack_blocked, "loading a save starts without it")
	# Saved and loaded while turned into a 스파토이.
	var before: Array = [world.equipped_catalog.duplicate(true), world.player.original_source_preview.source_selection_status.get("request_key")]
	service.apply_player_buff(95473, 5.0, service.buff_values(95473).merged(service.extensions.transform_spec(DEF.row("SpellClass", 5132))[95473]))
	check(world.forced_form523 == 3552 and world._save_game(true) == OK and not FileAccess.get_file_as_string(world.save_path()).contains("m523:polymorph"), "the form is not part of the save")
	world._load_game(true)
	world.field_population.set_process(false)
	check(world.forced_form523 == 0 and not service.blocks("CannotCastSkill") and [world.equipped_catalog, world.player.original_source_preview.source_selection_status.get("request_key")] == before, "a load starts with the worn look: %s" % [world.player.original_source_preview.source_selection_status.get("request_key")])
	service.apply_player_buff(115, 600.0, service.buff_values(115))
	world.hp = 0
	world._respawn_player("검증 사망")
	check(service.player_buffs.is_empty() and not world.player.source_523_movement_blocked, "death ends it")

func poison() -> void:
	var scorpion: TwilightMonster = spawn(VENOM)
	if not check(scorpion != null, "스콜피온 stands"): return
	check(land_status(scorpion, 95452), "its poison lands")
	world.hp = world.max_hp
	service.tick(1.0)
	service.tick(1.0)
	check(world.hp < world.max_hp and world.player.is_poisoned(), "poison hurts every second: %d" % (world.max_hp - world.hp))
	world.player.clear_poison()
	check(service.player_buffs.is_empty() and not world.player.is_poisoned(), "a cure ends it")
	scorpion.free()

## The scroll's 카운터 매직 and the learned skill's are one original buff.
func counter_magic() -> void:
	var ghoul: TwilightMonster = spawn(GHOUL)
	ghoul.magic_accuracy = 1000 # A level 17 caster rarely gets past the MR of level 80.
	for held: Dictionary in [world.active_item_buffs, world.active_skill_buffs]:
		var stopped: bool = false
		for i: int in 40:
			service.clear()
			held[WARD.COUNTER_MAGIC_KEY] = {"source_counter_magic":true, "source_item_class_id":WARD.COUNTER_MAGIC, "remaining":16.0}
			strike(ghoul, 74472)
			if not held.has(WARD.COUNTER_MAGIC_KEY): stopped = service.player_buffs.is_empty(); break
		check(stopped, "카운터 매직 stops a spell that deals no damage too")
		held.erase(WARD.COUNTER_MAGIC_KEY)
	ghoul.free()
	service.clear()

## A heal or a buff goes to the monster or its allies, never to the player.
func healing_and_haste() -> void:
	var healer: TwilightMonster = spawn(ZOMBIE)
	var ally: TwilightMonster = spawn(ZOMBIE)
	service.catalog._admit_original_actor(DEF.row("NpcClass", 71924))
	service.catalog._admit_original_actor(DEF.row("NpcClass", 314))
	var heal: Dictionary = service.catalog.row("SpellClass", 61894)
	for one: TwilightMonster in [healer, ally]: one.source_523_base_max_hp = 1000000; one.hp = 500000
	ally.hp = 1000
	world.hp = 1000
	check(service.extensions.handles(heal) and service.extensions.release(healer, heal, true), "a company heal runs")
	check(world.hp == 1000 and ally.hp >= 1000 + 675 + 20 and ally.hp <= 1000 + 675 + 20 * 44 and healer.hp == 500000, "it heals the most hurt ally: %d" % ally.hp)
	var haste: Dictionary = service.catalog.row("SpellClass", 205)
	check(service.extensions.release(healer, haste, true) and service.player_buffs.is_empty(), "헤이스트 is not the player's")
	check(is_equal_approx(healer.attack_speed_factor(), 1.33) and is_equal_approx(healer.source_523_speed_factor(), 1.33) and is_equal_approx(ally.attack_speed_factor(), 1.0), "the caster walks and strikes 33%% faster: %.2f" % healer.attack_speed_factor())
	service.extensions.tick_environment(service.attack_rows.duration(205).x + 0.1)
	check(is_equal_approx(healer.attack_speed_factor(), 1.0), "until it ends")
	healer.free()
	ally.free()

func fixed_bosses() -> void:
	var used: Dictionary = {}
	for boss: Array in FIXED:
		var actor: TwilightMonster = spawn(boss[0], SPAWNS.context_key(boss[0], boss[1], boss[2]))
		if not check(actor != null, "fixed boss #%d stands" % boss[0]): continue
		actor.source_host_stationary = true
		check(service.owns_actor(actor), "fixed boss #%d uses its original attacks" % boss[0])
		var spells: Dictionary = {}
		for i: int in 60:
			world.hp = world.max_hp
			service.player_buffs.clear()
			var action: Dictionary = strike(actor)
			if action.is_empty(): check(false, "fixed boss #%d attacks every time" % boss[0]); break
			spells[int(action.attack.ID)] = true
		check(spells.size() > 1, "fixed boss #%d varies its attacks: %d" % [boss[0], spells.size()])
		# Far away it only takes rows that reach there.
		actor.global_position = world.player.global_position + Vector2(9.5 * CELL, 0)
		var short: Array = []
		for i: int in 30:
			world.hp = world.max_hp
			var action: Dictionary = strike(actor)
			if not action.is_empty() and float(action.reach) < 9.5 * CELL: short.append(action.attack.ID)
		check(short.is_empty(), "fixed boss #%d never reaches past a row's range: %s" % [boss[0], short])
		used[boss[0]] = spells.size()
		actor.free()
		service.clear()
	evidence["fixed_boss_rows_used"] = used

## A spell around the caster misses a player outside its own radius, and the one
## ratio table of the fixed bosses scales a spell's damage exactly once.
func areas_and_ratio() -> void:
	var boss: Array = FIXED[0]
	var actor: TwilightMonster = spawn(boss[0], SPAWNS.context_key(boss[0], boss[1], boss[2]))
	var plan: Dictionary = service.attack_rows.plan(service, boss[0])
	var blood: Array = plan.picks.filter(func(row: Dictionary) -> bool: return bool(row.native) and row.area > 0.0 and row.area < row.reach)
	if check(not blood.is_empty(), "제브 레퀴 has a spell whose area ends before its range"):
		var row: Dictionary = blood[0]
		actor.magic_accuracy = 100000
		for inside: bool in [false, true]:
			actor.global_position = world.player.global_position + Vector2(row.area + (-4.0 if inside else 4.0), 0)
			var touched: bool = false
			for i: int in 40:
				world.hp = world.max_hp
				service.clear()
				strike(actor, int(row.id))
				touched = touched or world.hp < world.max_hp or not service.player_buffs.is_empty()
			check(touched == inside, "spell %d (range %d px, area %d px) %s" % [row.spell.ID, row.reach, row.area, "hits inside its area" if inside else "misses outside it"])
	actor.free()
	service.clear()
	boss_ratio()
	magic_resistance()

## data/monsters/boss_damage_ratio523.json is the one place for a weaker boss.
## The HP one landed hit takes at that MR; the same seed gives the same roll.
func lost_at(actor: TwilightMonster, mr: int, raw: int, spell: Dictionary, channel: String = "magic") -> int:
	service.clear()
	service.apply_player_buff(115, 60.0, {"MagicResist":mr - world._effective_mr()})
	world.hp = world.max_hp
	world.rng.seed = 523
	world.resolve_patch523_npc_hit(actor, raw, spell, channel)
	return world.max_hp - world.hp

## MR lowers a monster's magic damage: ConstantData 53461 and 52353.
func magic_resistance() -> void:
	check(int(float(DEF.row("ConstantData", 53461).Value)) == 100 and int(float(DEF.row("ConstantData", 52353).Value)) == 160, "the two original constants")
	var kept_hp: int = world.max_hp
	world.max_hp = 100000000
	var actor: TwilightMonster = spawn(FIXED[3][0], SPAWNS.context_key(FIXED[3][0], FIXED[3][1], FIXED[3][2]))
	actor.melee_accuracy = 100000; actor.ranged_accuracy = 100000; actor.magic_accuracy = 100000
	var plain: Dictionary = DEF.row("SpellClass", 52942)
	var part: Dictionary = {}
	var full: int = lost_at(actor, 0, 1000000, plain)
	check(full > 0, "a spell lands: %d" % full)
	for mr: int in [-50, 50, 100, 150, 160, 200, 400]: part[mr] = float(lost_at(actor, mr, 1000000, plain)) / maxf(1.0, full)
	evidence["magic_left_by_mr"] = part
	for row: Array in [[-50, 1.0], [50, 2.0 / 3.0], [100, 0.5], [150, 0.4], [160, 100.0 / 260.0], [200, 100.0 / 260.0], [400, 100.0 / 260.0]]:
		check(absf(part[row[0]] - row[1]) < 0.002, "MR %d leaves %.3f: %.4f" % [row[0], row[1], part[row[0]]])
	check(lost_at(actor, 400, 1, plain) >= 1, "a landed hit is never 0")
	# Not magic by the original, or named to ignore MR: unchanged.
	# A spell's rows come with the class that casts it: 53052 is 65022's.
	check(service.catalog._admit_original_actor(DEF.row("NpcClass", 65022)) and service.ignores_mr(DEF.row("SpellClass", 53052)) and not service.ignores_mr(plain), "53052 names IgnoreMagicResistance, 52942 does not")
	for row: Array in [[{}, "melee", "a blow"], [{}, "ranged", "an arrow"], [DEF.row("SpellClass", 53052), "magic", "53052 IgnoreMagicResistance"], [DEF.row("SpellClass", 52972), "magic", "52972 typed Range"]]:
		var bare: int = lost_at(actor, 0, 1000000, row[0], row[1])
		check(bare > 0 and lost_at(actor, 200, 1000000, row[0], row[1]) == bare, "%s does the same at MR 200: %d" % [row[2], bare])
	actor.set_meta("is_player_combatant", true)
	var user: int = lost_at(actor, 0, 1000000, plain)
	check(user > 0 and lost_at(actor, 200, 1000000, plain) == user, "an AI user's magic is unchanged")
	actor.remove_meta("is_player_combatant")
	# MR first, then flat reductions, then the shield takes what is left.
	world.active_skill_buffs["검증"] = {"skill_id":"qa", "remaining":60.0, "skill_stats":{"damageReduction":100000}}
	var flat: Array = [lost_at(actor, 0, 1000000, plain), lost_at(actor, 100, 1000000, plain)]
	world.active_skill_buffs.erase("검증")
	check(full - flat[0] == 100000 and absi(roundi(full * 0.5) - flat[1] - 100000) <= 1, "a flat reduction comes after MR: %d %s" % [full, flat])
	var shields: Dictionary = world.original_skills.shields
	var absorbed: Array = []
	for mr: int in [0, 100]:
		shields["qa"] = {"amount":100000000}
		check(lost_at(actor, mr, 1000000, plain) == 0, "the shield takes the hit")
		absorbed.append(100000000 - int(shields.qa.amount))
	shields.erase("qa")
	check(absorbed[0] == full and absi(absorbed[1] - roundi(full * 0.5)) <= 1, "and only what MR left: %s" % [absorbed])
	# What MR did before stays: the chance to be hit. Poison ticks do not ask it.
	service.clear()
	var ticks: Array = []
	for mr: int in [0, 200]:
		service.apply_player_buff(115, 60.0, {"MagicResist":mr - world._effective_mr()})
		world.hp = world.max_hp
		world._on_player_poison_tick(1000)
		ticks.append(world.max_hp - world.hp)
		service.clear()
	check(ticks[0] > 0 and ticks[0] == ticks[1], "poison: %s" % [ticks])
	# The table of the pull request: the mean of the original dice of a real attack.
	var table: Dictionary = {}
	for row: Array in FIXED:
		var boss: TwilightMonster = spawn(row[0], SPAWNS.context_key(row[0], row[1], row[2]))
		if boss == null: continue
		boss.magic_accuracy = 100000
		for pick: Dictionary in service.attack_rows.plan(service, row[0]).get("picks", []):
			if not bool(pick.native) or pick.dice.is_empty() or service.guard_attack_kind(pick.spell, "magic") != "magic" or service.ignores_mr(pick.spell): continue
			var mean: int = roundi(float(pick.dice.count) * (float(pick.dice.spots) + 1.0) / 2.0 + float(pick.dice.base))
			table["%s %d" % [boss.monster_name, int(pick.spell.ID)]] = [mean] + [0, 50, 100, 150, 200].map(func(mr: int) -> int: return lost_at(boss, mr, mean, pick.spell))
			break
		boss.free()
	evidence["magic_by_boss"] = table
	actor.free()
	service.clear()
	world.max_hp = kept_hp
	world.hp = world._effective_max_hp()

## 끌어당기기, 장판, 묶음 시전 and spells with a cost, from their own rows.
func field_spells() -> void:
	var fields: Object = service.fields
	var kinds: Dictionary = {"pull":[], "plate":[], "bundle":[]}
	for row: Dictionary in DEF.rows("SpellClass"):
		var kind: String = str(fields.spec(row).get("kind", ""))
		if not kind.is_empty(): kinds[kind].append(int(row.ID))
	evidence["field_spells"] = kinds
	check([6501, 34884, 34983, 37391, 44553, 53062, 53312, 88642, 36684].all(func(id: int) -> bool: return kinds.pull.has(id)), "the nine pulls: %s" % [kinds.pull])
	check(kinds.plate.has(43363) and not kinds.plate.has(107653) and not kinds.plate.has(101592), "a zone of plain damage only: %s" % [kinds.plate])
	check(kinds.bundle.has(101562) and not kinds.bundle.has(101692) and not kinds.bundle.has(62524), "a bundle of plain damage only: %s" % [kinds.bundle])
	for npc: int in [60643, 17172, 60963, 53683, 345]: check(service.catalog._admit_original_actor(DEF.row("NpcClass", npc)), "%d is known" % npc)
	var kept: Array = [world.max_hp, world.player.global_position, world.level]
	world.max_hp = 100000000
	var actor: TwilightMonster = spawn(WEREWOLF)
	actor.max_hp = 100000000
	actor.hp = 1000
	actor.magic_accuracy = 100000
	service.clear()
	service.apply_player_buff(115, 600.0, {"MagicResist":-world._effective_mr()})
	# 데몬: 5 cells, 6 s, a strike every 2 s; it stays where it was cast.
	world.hp = world.max_hp
	fields.release(actor, DEF.row("SpellClass", 43363))
	var lost: Array = []
	var centre: Vector2 = actor.global_position
	for second: int in 8:
		var before: int = world.hp
		if second == 4: world.player.global_position = centre + Vector2(5.5 * CELL, 0)
		fields.tick(1.0)
		lost.append(before - world.hp)
	evidence["plate_43363"] = lost
	check(lost[0] == 0 and lost[1] > 0 and lost[2] == 0 and lost[3] > 0 and lost.slice(4) == [0, 0, 0, 0] and fields.zones.is_empty(), "every 2 s for 6 s, only inside: %s" % [lost])
	world.player.global_position = kept[1]
	# 공포의 뱀파이어: one strike a second for 8 s within 4 cells, around the boss itself.
	var before_hp: int = actor.hp
	world.hp = world.max_hp
	fields.release(actor, DEF.row("SpellClass", 101562))
	check(fields.waits(actor, {"spell":DEF.row("SpellClass", 101562), "id":324732}), "no second one while it runs")
	lost = []
	for second: int in 9:
		var before: int = world.hp
		fields.tick(1.0)
		lost.append(before - world.hp)
	evidence["bundle_101562"] = lost
	check(lost.slice(0, 8).count(0) <= 2 and lost[8] == 0 and lost.max() < 9512 * 3 and fields.zones.is_empty(), "eight strikes: %s" % [lost])
	var drained_hp: int = lost.reduce(func(sum: int, value: int) -> int: return sum + value, 0)
	check(actor.hp - before_hp == drained_hp, "it heals by what the eight took: %d %d" % [actor.hp - before_hp, drained_hp])
	# What the boss itself does with it to a player who stays, by MR.
	var vampire: TwilightMonster = spawn(17172, SPAWNS.context_key(17172, 61932, 57712))
	if check(vampire != null, "공포의 뱀파이어 stands"):
		var table: Dictionary = {"level":vampire.monster_level, "accuracy":vampire.magic_accuracy}
		for mr: int in [110, 155, 214]:
			service.clear()
			service.apply_player_buff(115, 6000.0, {"MagicResist":mr - world._effective_mr()})
			var sum: int = 0
			world.rng.seed = 523
			for cast: int in 200:
				world.hp = world.max_hp
				fields.release(vampire, DEF.row("SpellClass", 101562))
				for second: int in 8: fields.tick(1.0)
				sum += world.max_hp - world.hp
			table["mr%d" % mr] = sum / 200
		evidence["bundle_per_cast"] = table
		var pictures: Dictionary = {}
		for key: String in service.effect_status:
			if key.get_slice(":", 0) in ["101562", "101602", "101542", "101532"]: pictures[key] = service.effect_status[key].state
		evidence["bundle_pictures"] = pictures
		vampire.free()
	service.clear()
	service.apply_player_buff(115, 600.0, {"MagicResist":-world._effective_mr()})
	# It ends with the boss, and on a map change.
	fields.release(actor, DEF.row("SpellClass", 101562))
	world.combat_generation += 1
	fields.tick(1.0)
	check(fields.zones.is_empty(), "a map change ends it")
	fields.release(actor, DEF.row("SpellClass", 43363))
	service.forget(actor)
	check(fields.zones.is_empty(), "and so does the end of the monster")
	# Costs: the material is not asked for, HP is paid and never kills.
	service.clear()
	check(service.supported(DEF.row("NpcAttack", 214603)) and service.supported(DEF.row("NpcAttack", 210473)) and service.supported(DEF.row("NpcAttack", 324732)), "their attacks run")
	for id: int in [38623, 1662, 34842]: check(service.extensions.flat_cost_supported(DEF.row("SpellClass", id)), "spell %d can be paid" % id)
	check(not service.extensions.flat_cost_supported(DEF.row("SpellClass", 6203)), "a self buff without an effect here stays out")
	# 이프리트: fire resistance -50% while the debuff lasts.
	var resist: float = world._player_element_resistance("fire")
	var values: Dictionary = service.buff_values(11101)
	service.apply_player_buff(11101, 64.0, values)
	check(values.get("ElementalResistance:fire") == -500000 and is_equal_approx(world._player_element_resistance("fire"), maxf(-80.0, resist - 50.0)) and world._player_element_resistance("water") == world._player_element_resistance("water"), "3671 takes 50 fire resistance: %s" % values)
	service.clear()
	actor.free()
	world.max_hp = kept[0]
	world.hp = world._effective_max_hp()

## Where a pull puts the player on a real map: never in a wall, always with a way
## back, or nowhere.
## A monster's spell turns the player into a 스파토이 for 5 s: another look, no
## spell and no skill, then the worn look again.
func forced_form() -> void:
	var ext: Object = service.extensions
	var spells: Array = []
	for npc: int in [17172, 18221, 49093, 53703, 60963]:
		check(service.catalog._admit_original_actor(DEF.row("NpcClass", npc)), "%d is known" % npc)
		for row: Dictionary in rows(npc):
			var id: int = int(row.SpellID)
			if bool(row.IsSpell) and not spells.has(id) and not ext.transform_spec(DEF.row("SpellClass", id)).is_empty(): spells.append(id)
	spells.sort()
	check(spells == [5132, 6461, 32472, 37411, 44493], "the five monsters' transforming spells: %s" % [spells])
	service.clear()
	var look: Callable = func() -> Array: return [world.player.transform_active, str(world.player.original_source_preview.source_selection_status.get("request_key", "")), int(world.player.original_source_preview.source_selection_status.get("sprite_id", 0))]
	var worn: Array = look.call()
	var catalog: Dictionary = world.equipped_catalog.duplicate(true)
	var kept: Array = [world._character_stats_snapshot(), world.max_hp]
	var actor: TwilightMonster = spawn(WEREWOLF)
	actor.magic_accuracy = 100000
	for npc: int in [17172, 18221, 49093, 53703, 60963]:
		var plan: Dictionary = service.attack_rows.plan(service, npc)
		var own: Array = rows(npc).filter(func(row: Dictionary) -> bool: return int(row.SpellID) in spells)
		check(not own.is_empty() and own.all(func(row: Dictionary) -> bool: return bool(plan.by_id.get(int(row.ID), {}).get("runs", false))), "%d casts it" % npc)
	for spell: int in spells:
		service.clear()
		var landed: bool = false
		for i: int in 200:
			landed = ext.release(actor, DEF.row("SpellClass", spell), true)
			if landed: break
		if not check(landed and is_equal_approx(float(service.player_buffs.get(95473, {}).get("remaining", 0)), 5.0), "%d lands for 5 s" % spell): continue
		check(look.call() == [true, "transform:m523:polymorph:3552", 27783], "the player looks like a 스파토이: %s" % [look.call()])
		check(service.blocks("CannotCastSpell") and service.blocks("CannotCastSkill") and not service.blocks("CannotAttack") and not service.blocks("CannotMove"), "no spell or skill; walking and striking go on")
		check(world.equipped_catalog == catalog and world._character_stats_snapshot() == kept[0], "the worn 변신 and its numbers stay")
		world._apply_transform_visual(world.worn_transform_record())
		check(look.call()[2] == 27783, "changing gear meanwhile keeps the form")
		service.tick(5.1)
		check(service.player_buffs.is_empty() and not service.blocks("CannotCastSkill") and look.call() == worn, "then the worn look is back: %s, was %s" % [look.call(), worn])
	var form: Dictionary = service.buff_values(95473).merged(ext.transform_spec(DEF.row("SpellClass", 5132))[95473])
	service.apply_player_buff(95473, 5.0, form)
	check(look.call()[2] == 27783, "turned once more")
	check(service.extensions.FORCED_FORM.visual_context(3552, {"source_weapon_type":74}).source_weapon_type == 0 and service.extensions.FORCED_FORM.visual_context(3552, {"source_weapon_type":2}).source_weapon_type == 2, "bare hands for a weapon the form cannot hold")
	service.clear()
	check(look.call() == worn, "a map change or death ends it")
	# Over a worn 변신 card, with AUTO on.
	var cards: Array = world.catalog_db.get("변신", []).filter(func(card: Dictionary) -> bool: return card.get("source") in ["lineagem_base508", "lineagem_patch523"])
	for card: Dictionary in cards.slice(0, 40):
		world.equipped_catalog["변신"] = card.duplicate(true)
		world._apply_transform_visual(world.worn_transform_record())
		if look.call()[0]: break
	var carded: Array = look.call()
	var auto: bool = world.player.auto_enabled
	world.player.auto_enabled = true
	check(carded[0] and carded[2] > 0 and carded[2] != 27783, "a 변신 card is worn: %s" % [carded])
	service.apply_player_buff(95473, 5.0, form)
	check(look.call()[2] == 27783, "the form covers it")
	service.tick(5.1)
	check(look.call() == carded and world.player.auto_enabled, "the card's look is back and AUTO goes on: %s" % [look.call()])
	# A phone whose picture pack lacks the body: the look stays, the block holds.
	var store: Script = service.extensions.FORCED_FORM.STORE
	var phone: bool = store.phone_required
	store.phone_required = true
	service.apply_player_buff(95473, 5.0, form)
	check(look.call() == carded and world.player.original_source_preview.installed() and service.blocks("CannotCastSkill"), "without its picture the player stays visible and cannot cast: %s" % [look.call()])
	service.tick(5.1)
	store.phone_required = phone
	check(look.call() == carded and not service.blocks("CannotCastSkill"), "and nothing is left of it")
	world.player.auto_enabled = auto
	world.equipped_catalog = catalog
	world._apply_transform_visual(world.worn_transform_record())
	check(look.call() == worn, "as before")
	actor.free()

func pulled_places() -> void:
	var fields: Object = service.fields
	var field: Object = world.field_map
	var home: Vector2 = world.player.global_position
	var origin: Vector2i = world._world_to_cell(home)
	var seeded := RandomNumberGenerator.new()
	seeded.seed = 523
	var landed: int = 0
	var refused: int = 0
	var bad: Array = []
	var slowest: int = 0
	for index: int in 4000:
		var caster: Vector2 = world._cell_to_world(origin + Vector2i(seeded.randi_range(-10, 10), seeded.randi_range(-10, 10)))
		if not field.walkable(caster) or not world._has_line_of_sight_world(caster, home): continue # It casts only at a player it sees.
		var started: int = Time.get_ticks_usec()
		var at: Vector2 = fields.landing_beside(caster, home)
		slowest = maxi(slowest, Time.get_ticks_usec() - started)
		if not at.is_finite():
			refused += 1
			continue
		landed += 1
		if not field.walkable(at) or field.path(at, home).is_empty() or field.path(home, at).is_empty() or at.distance_to(caster) > CELL * 2.5: bad.append([caster, at])
	evidence["pull_landings"] = {"landed":landed, "refused":refused, "slowest_us":slowest}
	check(landed > 50 and bad.is_empty(), "every landing is free ground with a way back: %d, refused %d, bad %s" % [landed, refused, bad.slice(0, 3)])
	# The pull itself.
	var actor: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"검증 대상", "hp":1000, "lv":50}, world.player, world, null)
	actor.set_physics_process(false)
	for index: int in 4000:
		var caster: Vector2 = world._cell_to_world(origin + Vector2i(seeded.randi_range(-8, 8), seeded.randi_range(-8, 8)))
		if caster.distance_to(home) < CELL * 3.0 or not world._has_line_of_sight_world(caster, home) or not fields.landing_beside(caster, home).is_finite(): continue
		actor.global_position = caster
		break
	world.player.movement_locked = false
	check(fields.release(actor, DEF.row("SpellClass", 6501)) and world.player.global_position.distance_to(actor.global_position) <= CELL * 2.5 and world.player.global_position != home, "6501 brings the player beside the caster")
	check(world.player.path_index >= world.player.click_path.size(), "and ends the walk")
	world.player.global_position = home
	actor.free()

func boss_ratio() -> void:
	var rows: RefCounted = service.attack_rows
	var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters/boss_damage_ratio523.json"))
	check(kept.boss == 1.0 and kept.by_npc_class.is_empty(), "every boss deals its original damage")
	var actor: TwilightMonster = spawn(FIXED[3][0], SPAWNS.context_key(FIXED[3][0], FIXED[3][1], FIXED[3][2]))
	var other: TwilightMonster = spawn(WEREWOLF)
	actor.field_boss_presentation = true # field_population.gd sets it on every boss it places
	check(actor.shows_boss_marker() and not other.shows_boss_marker(), "a boss and an ordinary monster")
	check(rows.boss_damage(actor, 1001) == 1001 and rows.boss_damage(other, 1001) == 1001, "1.0 keeps the roll")
	var native: Dictionary = service.attack_rows.plan(service, FIXED[3][0]).picks.filter(func(row: Dictionary) -> bool: return bool(row.native) and not row.dice.is_empty() and int(row.spell.SpellCategoryID) == 1)[0].spell
	for case: Array in [["melee", {}], ["ranged", {}], ["magic", native]]:
		var lost: Array = []
		for ratio: float in [1.0, 0.5]:
			rows._ratios.boss = ratio
			for monster: TwilightMonster in [actor, other]:
				monster.melee_accuracy = 100000; monster.ranged_accuracy = 100000; monster.magic_accuracy = 100000
				service.clear()
				world.hp = world.max_hp
				world.rng.seed = 523
				world.resolve_patch523_npc_hit(monster, 100000, case[1], case[0])
				lost.append(world.max_hp - world.hp)
		check(lost[0] > 0 and lost[2] < lost[0] * 0.6 and lost[2] > lost[0] * 0.4 and lost[3] == lost[1], "%s: 0.5 halves the boss once and leaves the other alone: %s" % [case[0], lost])
	rows._ratios.by_npc_class = {str(WEREWOLF):0.25, str(FIXED[3][0]):1.0}
	check(rows.boss_damage(other, 1000) == 250 and rows.boss_damage(actor, 1000) == 1000, "a named class goes before the boss value")
	rows._ratios = {}
	actor.free()
	other.free()
	service.clear()
