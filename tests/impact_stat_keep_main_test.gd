extends "res://tests/player_hit_worn_hold_main_test.gd"
## A skill that hits several monsters reads the attacker's stats once for all of
## them (world.gd _stat_memo_begin, KEPT_STATS), not once per monster. The same
## seed must give the same rolls, damage, drains, procs, rewards and log with
## and without it, also when gear, a buff, a stack, HP or the level changes
## between two of its monsters, announced or not, or one of them dies.
## --bench=1 prints desktop timings of both ways in turn (not phone timings).
const AURA = preload("res://scripts/crafting/enchant_aura523.gd")
const POSITIONS = preload("res://tests/active_source_test_positions.gd")
const MONSTERS := 6
var crowd: Array[TwilightMonster] = []
var service: Object
var evidence: Dictionary = {}
var need: int = 1000
var blessing: Dictionary = {}

func storm(changes: Dictionary = {}) -> Dictionary:
	var skill: Dictionary = {"id":"test_storm", "name":"시험 폭풍", "class":"공용", "mode":"attack", "attack_type":"magic", "shape":"target_circle", "aimed523":true,
		"radius":400.0, "range":400.0, "mp":0, "hp":0, "items":{}, "power":400, "stats":{}, "statuses":[], "cooldown":0.0, "duration":5.0, "cast_time":0.4, "hits":1}
	skill.merge(changes, true)
	return skill

## On the installed map, clear ground from its own cells: anything in sight of
## the player is asked there. Without one nothing is in sight: open ground.
func ground() -> void:
	var ring: Array = []
	for index: int in MONSTERS: ring.append(Vector2(40, 0).rotated(index * TAU / MONSTERS))
	if world.field_map != null:
		var spot: Vector2 = POSITIONS.combat(world, ring)
		ck(spot.is_finite(), "combat ground on the installed map")
		if spot.is_finite(): world.player.global_position = spot
		return
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(-16, -16, 48, 48)
	grid.cell_size = Vector2.ONE * world.tile_size
	grid.update()
	world.astar = grid
	world.player.global_position = Vector2.ONE * float(world.tile_size) * 0.5

func begin(seed_value: int, dying: int) -> void:
	target = crowd[0]
	restore(seed_value)
	service.stacks.clear()
	AURA.reset(world)
	world.level = 60; world.experience = 0; world.exp_need = need; world.gold = 1000
	world.stat_points = 0; world.attack_power = 50; world.defense = 10
	# What a kill pays for and earns besides those.
	if blessing.is_empty(): blessing = world.ain_service.export_state().duplicate(true)
	world.ain_service.import_state(blessing.duplicate(true))
	world.ai_users.state.set_alignment(world.AI_USER_STATE.PLAYER, 100)
	world._invalidate_equipment_static()
	world.max_hp = 9000; world.max_mp = 3000; world.hp = 5000; world.mp = 1000
	for index: int in crowd.size():
		var monster: TwilightMonster = crowd[index]
		if monster.get_parent() != world.monsters_root: monster.reparent(world.monsters_root, true)
		world.monsters_root.move_child(monster, -1) # An area hits them in this order.
		monster.remove_meta("rewarded_life_id")
		monster.dead = false; monster.visible = true
		monster.max_hp = 2000000000; monster.hp = 1 if index == dying else 2000000000
		monster.mp = 1000
		# No two as far from the middle of the area: the order of a tie is open.
		monster.global_position = world.player.global_position + Vector2(36 + index, 0).rotated(index * TAU / crowd.size())
		(monster as HookedMonster).during = Callable()

func strike(seed_value: int, skill: Dictionary, keep: bool, at: int, during: Callable, dying: int = -1) -> Array:
	begin(seed_value, dying)
	if during.is_valid(): (crowd[at] as HookedMonster).during = during
	world.stat_keep_enabled = keep
	world.hud.log_history.clear()
	var hits: Array = crowd.map(func(monster: TwilightMonster) -> int: return monster.damage_hit_count)
	service.impact(skill.duplicate(true), crowd[0], crowd[0].life_id)
	world.stat_keep_enabled = true
	var lines: Array = []
	for monster: TwilightMonster in crowd: (monster as HookedMonster).during = Callable()
	lines = world.hud.log_history.duplicate()
	var struck: Array = []
	# One scope of its own: outside the impact nothing is kept.
	world._stat_memo_begin()
	var sheet: Array = [world._effective_attribute("INT"), world._magic_damage_stat(), world._effective_max_hp(), world._character_stats_snapshot().duplicate(true)]
	world._stat_memo_end()
	for index: int in crowd.size(): struck.append([crowd[index].hp, crowd[index].mp, crowd[index].damage_hit_count - int(hits[index]), crowd[index].last_damage_amount, crowd[index].dead])
	return [world.rng.state, struck, world.hp, world.mp, world.level, world.experience, world.gold, world.active_skill_buffs.duplicate(true), world.active_item_buffs.duplicate(true),
		service.stacks.duplicate(true), world.skill_cooldowns.duplicate(true), lines] + sheet

## Both results are written out only when they differ (long texts).
func equal_result(kept: Array, anew: Array, label: String) -> void:
	var equal: bool = var_to_bytes(kept) == var_to_bytes(anew)
	ck(equal, label if equal else "%s\n%s\n%s" % [label, kept, anew])

func behavior() -> void:
	install_definitions()
	service = world.original_skills
	base_items = world.item_instances.duplicate(true)
	base_worn = world.equipped_items.duplicate(true)
	world.field_population.set_process(false)
	world._clear_monsters()
	ground()
	for index: int in MONSTERS: crowd.append(spawn("시험 무리 %d" % index, world.player.global_position))
	# Every learned skill of the class walks along.
	for record: Dictionary in service.catalog.class_records(): service.catalog.learned[str(record.id)] = 1
	service.catalog.revision += 1
	var other: Dictionary = base_worn.weapon.duplicate(true)
	other.instance_id = "worn-other"
	base_items["worn-other"] = (base_items[base_worn.weapon.instance_id] as Dictionary).duplicate(true)
	base_items["worn-other"].level = 9
	var intellect := {"remaining":30.0, "skill_id":"test_buff", "skill_stats":{"int":40, "INT":40, "atk":90, "magicDamage":90, "reductionIgnore":50, "magicAccuracy":80}}
	var cases: Dictionary = {
		"plain":Callable(),
		"weapon swapped":func() -> void:
			world.equipped_items.weapon = other.duplicate(true)
			world._invalidate_equipment_static(),
		"armor broken":func() -> void:
			world.equipped_items.body = {}
			world._update_hud(),
		"weapon enhanced":func() -> void:
			world.item_instances[world.equipped_items.weapon.instance_id].level = 9
			world._update_hud(),
		"skill buff, not announced":func() -> void: world.active_skill_buffs["시험 버프"] = intellect.duplicate(true),
		"item buff ended, not announced":func() -> void: world.active_item_buffs.clear(),
		"item buff grown in place":func() -> void: world.active_item_buffs["시험 버프"]["melee_damage"] = 900,
		"a stack":func() -> void: service.stack("test_stack", {"atk":70, "int":30, "INT":30}, 5, 20.0),
		"an aura of the gear":func() -> void: AURA.grant(world, "시험", 9.0, {"intFlat":60, "strFlat":60, "mr":9}),
		"HP spent":func() -> void: world.hp = 100,
		"MP spent":func() -> void: world.mp = 1,
		"a level":func() -> void: world.level += 1,
		"a level by reward":func() -> void:
			world.experience += int(world.exp_need) * 3
			world._check_level_up(),
	}
	var skills: Dictionary = {"spell":storm(), "ranged":storm({"attack_type":"ranged"}), "melee":storm({"attack_type":"melee"}), "with a stun":storm({"status":"stun", "status_chance":0.5})}
	var struck: int = 0
	var missed: int = 0
	var seen: Dictionary = {}
	for name: String in cases:
		for kind: String in skills:
			# One seed for every place in the crowd the change can come at.
			for seed_value: int in range(1, MONSTERS):
				var at: int = seed_value % (MONSTERS - 1)
				var anew: Array = strike(seed_value, skills[kind], false, at, cases[name])
				var kept: Array = strike(seed_value, skills[kind], true, at, cases[name])
				equal_result(kept, anew, "%s, %s, seed %d: the same rolls and result" % [name, kind, seed_value])
				ck(world._worn_hold_depth == 0 and world._stat_keep_depth == 0 and world._worn_held.is_empty() and world._stat_memo.is_empty() and world._stat_memo_inputs.is_empty(), "%s: nothing is kept after the impact" % name)
				for row: Array in kept[1]:
					if int(row[2]) > 0: struck += 1
					else: missed += 1
				if seed_value == 1 and kind == "spell": seen[name] = [kept[12], kept[13], kept[14], kept[15]]
	ck(struck > 0 and missed > 0, "hits and misses are covered: %d / %d" % [struck, missed])
	var real: Array = cases.keys().filter(func(name: String) -> bool: return seen[name] != seen["plain"])
	evidence.merge({"installed_map":world.field_map != null, "hits":struck, "misses":missed, "changes_that_move_stats":real.size()})
	ck(real.size() >= 6, "the changes between two monsters move stats: %s" % [real])
	# One of them dies: its rewards come in the middle of the impact, a level too.
	for monster: TwilightMonster in crowd: monster.died.connect(world._on_monster_died)
	var rewarded: int = 0
	var leveled: int = 0
	for dying: int in range(0, MONSTERS):
		for seed_value: int in range(1, 5):
			# The next kill of the same crowd needs one experience for a level.
			need = 1 if seed_value % 2 == 0 else 1000
			var anew: Array = strike(seed_value, storm(), false, 0, Callable(), dying)
			var kept: Array = strike(seed_value, storm(), true, 0, Callable(), dying)
			equal_result(kept, anew, "monster %d dies, seed %d: the same rolls, rewards and result" % [dying, seed_value])
			rewarded += int(kept[5] > 0 or kept[4] > 60)
			leveled += int(kept[4] > 60)
	need = 1000
	evidence.merge({"kills_with_rewards":rewarded, "kills_with_a_level":leveled})
	ck(rewarded >= 12 and leveled >= 6, "kills pay rewards and levels: %d, %d" % [rewarded, leveled])
	sharing()
	print("IMPACT_STAT_KEEP_EVIDENCE ", JSON.stringify(evidence))

## The scopes of one impact really share, and what they share is dropped.
func sharing() -> void:
	begin(1, -1)
	world._worn_hold_begin(true)
	world._stat_memo_begin()
	world._effective_attribute("INT")
	var memo: Dictionary = world._stat_memo
	world._stat_memo_end()
	world._stat_memo_begin()
	ck(is_same(world._stat_memo, memo) and memo.has("attr:INT"), "the next scope goes on with the same memo")
	world._stat_memo_end()
	world.active_item_buffs["시험 버프"]["melee_damage"] = 77
	world._stat_memo_begin()
	ck(world._stat_memo.is_empty(), "a buff edited in place starts a new one")
	world.hp -= 1
	world._stat_memo_end()
	ck(not world._worn_held.has(world.KEPT_STATS), "a change inside a scope keeps nothing of it")
	world._stat_memo_begin(); world._effective_attribute("INT"); world._stat_memo_end()
	ck(world._worn_held.has(world.KEPT_STATS), "kept again")
	world._invalidate_equipment_static()
	ck(not world._worn_held.has(world.KEPT_STATS), "an equipment change drops it")
	world._worn_hold_end(true)
	world._worn_hold_begin()
	world._stat_memo_begin(); world._effective_attribute("INT"); world._stat_memo_end()
	ck(not world._worn_held.has(world.KEPT_STATS) and world._stat_memo.is_empty(), "any other hold reads each scope anew")
	world._worn_hold_end()

func bench() -> void:
	install_definitions()
	service = world.original_skills
	base_items = world.item_instances.duplicate(true)
	base_worn = world.equipped_items.duplicate(true)
	world._clear_monsters()
	ground()
	for index: int in MONSTERS: crowd.append(spawn("시험 무리 %d" % index, world.player.global_position))
	var times: Array = [[], []]
	for turn: int in 200:
		if turn % 40 == 0: begin(turn, -1)
		world.stat_keep_enabled = turn % 2 == 0
		var started: int = Time.get_ticks_usec()
		service.impact(storm(), crowd[0], crowd[0].life_id)
		times[turn % 2].append((Time.get_ticks_usec() - started) / 1000.0)
		await process_frame
	print("IMPACT_STAT_KEEP_BENCH ", JSON.stringify({"kept":stat(times[0]), "anew":stat(times[1])}))
