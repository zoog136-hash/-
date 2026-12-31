extends "res://tests/impact_stat_keep_main_test.gd"
## A kill that moves a stat (a level, an alignment stage, a card or clan level)
## shows it with one full publish at the start of the next frame, however many
## monsters die (world.gd _queue_kill_publish). What is played with changes at
## once: with the same seed the rolls, damage, rewards, stats and log are those
## of publishing inside each kill, for the monsters hit after it too, and the
## frame after shows the same state. --bench=1 prints desktop timings.

const PLAYED := ["max_weight", "carrying_capacity", "carried_points", "inventory_weight", "current_weight", "attack_over_weight", "melee_damage", "max_hp", "max_mp"]

func causes() -> Dictionary:
	return {
		"nothing":func() -> void: pass,
		"a level":func() -> void: world.exp_need = 1,
		"an alignment stage":func() -> void: world.ai_users.state.set_alignment(world.AI_USER_STATE.PLAYER, 499),
		"both":func() -> void:
			world.exp_need = 1
			world.ai_users.state.set_alignment(world.AI_USER_STATE.PLAYER, 499),
	}

## The dead leave the field, so every hit meets a new crowd.
func gather() -> void:
	world._clear_monsters()
	crowd.clear()
	for index: int in MONSTERS:
		crowd.append(spawn("시험 무리 %d" % index, world.player.global_position))
		crowd[index].died.connect(world._on_monster_died)

static func _texts(state: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in state: out[str(key)] = JSON.stringify(state[key], "", true, true)
	return out

static func _different(a: Dictionary, b: Dictionary) -> Array:
	return (a.keys() + b.keys()).filter(func(key: String) -> bool: return a.get(key) != b.get(key)).map(func(key: String) -> Array: return [key, str(a.get(key)).left(60), str(b.get(key)).left(60)])

## One area hit; the first `dying` monsters die of it.
func kills(seed_value: int, later: bool, dying: int, cause: Callable, after: Callable) -> Array:
	world.kill_publish_next_frame = later
	gather()
	begin(seed_value, -1)
	for index: int in dying: crowd[index].hp = 1
	world.exp_need = 1 << 60
	cause.call()
	world._update_hud()
	var before: int = world.hud_publish_counts.full
	world.hud.log_history.clear()
	service.impact(storm(), crowd[0], crowd[0].life_id)
	var inside: int = world.hud_publish_counts.full - before
	var played: Array = [world.rng.state, crowd.map(func(monster: TwilightMonster) -> Array: return [monster.hp, monster.mp, monster.last_damage_amount, monster.dead]),
		world.hp, world.mp, world.level, world.experience, world.exp_need, world.gold, world.stat_points, world.ai_users.state.alignment(world.AI_USER_STATE.PLAYER),
		world._effective_attribute("INT"), world._magic_damage_stat(), world._effective_max_hp(), world._effective_ac(), world._normal_attack_interval(), world.player.speed_multiplier if "speed_multiplier" in world.player else 0, world._carrying_capacity(), world.over_attack_weight(),
		# What the next hit, AUTO and 리포스트 read of the shown sheet.
		PLAYED.map(func(key: String) -> String: return str(world.hud.character_state.get(key)))]
	after.call()
	await process_frame
	await process_frame
	var publishes: int = world.hud_publish_counts.full - before
	world._stat_memo_begin()
	var live: Dictionary = world._character_stats_snapshot().duplicate(true)
	world._stat_memo_end()
	var stale: Array = live.keys().filter(func(key: String) -> bool: return str(world.hud.character_state.get(key)) != str(live[key]))
	world.kill_publish_next_frame = true
	return [played, _texts(world.hud.character_state), world.hud.log_history.duplicate(), inside, publishes, stale, int(world.hud.character_state.hp) == int(world.hp)]

func compare() -> void:
	install_definitions()
	service = world.original_skills
	base_items = world.item_instances.duplicate(true)
	base_worn = world.equipped_items.duplicate(true)
	world.field_population.set_process(false)
	world._clear_monsters()
	ground()
	var changes: Dictionary = {
		"":func() -> void: pass,
		", then the player dies":func() -> void: world.hp = 0,
		", then a buff starts":func() -> void:
			world.active_item_buffs["시험 버프 2"] = {"remaining":60.0, "melee_damage":30, "hp_flat":500}
			world._publish_timed_buff_hud(),
		", then another full publish":func() -> void: world._update_hud(),
	}
	# The first hit on the original map settles the character (its worn weapon's
	# type is read then), whichever way it publishes.
	await kills(1, false, 1, func() -> void: pass, func() -> void: pass)
	var moved: int = 0
	var reasons: Dictionary = causes()
	for cause: String in reasons:
		for change: String in changes:
			for dying: int in [1, 3, 6]:
				for seed_value: int in [1, 2]:
					var label: String = "%s, %d die%s, seed %d" % [cause, dying, change, seed_value]
					var now: Array = await kills(seed_value, false, dying, reasons[cause], changes[change])
					var later: Array = await kills(seed_value, true, dying, reasons[cause], changes[change])
					ck(var_to_bytes(later[0]) == var_to_bytes(now[0]), "%s: the same rolls, rewards and stats\n%s\n%s" % [label, "" if var_to_bytes(later[0]) == var_to_bytes(now[0]) else str(later[0]), "" if var_to_bytes(later[0]) == var_to_bytes(now[0]) else str(now[0])])
					ck(later[2] == now[2], label + ": the same log" + ("" if later[2] == now[2] else "\n%s\n%s" % [later[2], now[2]]))
					# The HP of the dead shows with the next publish: with the kill's now.
					if change == ", then the player dies":
						ck(later[6] or later[4] == 0, label + ": the death's HP is shown")
						for shown_state: Dictionary in [later[1], now[1]]: shown_state.erase("hp")
					ck(later[1] == now[1], "%s: the same state is shown after it %s" % [label, _different(later[1], now[1])])
					ck((later[5] as Array).is_empty(), "%s: nothing old is shown %s" % [label, later[5]])
					# A full publish shows the kill's too, a buff's only the stats.
					var shown: int = int(now[3] > 0)
					if change == ", then another full publish": shown = 1
					elif change == ", then a buff starts": shown += 1
					ck(later[3] == 0 and later[4] == shown, "%s: %d publishes inside, %d in all (before: %d inside)" % [label, later[3], later[4], now[3]])
					moved += int(now[3] > 0)
	ck(moved >= 30, "the causes publish: %d" % moved)

## A revival, a return or a new map right after the kill, in its own frame:
## nothing queued is lost and nothing old is shown. Played by the new character
## as it is (a death is saved, and the made-up gear of the hits is not savable).
func right_after() -> void:
	var moves: Dictionary = {
		"dies and revives":func() -> void:
			world.hp = 1
			world._on_player_poison_tick(2)
			ck(world.hp == 0 and world.death_recovery.blocked(), "the player is dead")
			var revived: Dictionary = world.death_recovery.resurrect()
			ck(bool(revived.ok) and world.hp > 0, "and revived in the same frame: " + str(revived)),
		"returns to the start":func() -> void: world._return_to_spawn(),
	}
	if world.field_map != null:
		moves["enters the map anew"] = func() -> void: world._set_map(world.CURRENT523_HOST.MAP_ID, false)
	for move: String in moves:
		if world.field_map != null: await QA.wait_for_aden_source(self, world)
		world._clear_monsters()
		world._update_hud()
		var level: int = world.level
		var before: int = world.hud_publish_counts.full
		var prey: Node = load("res://scenes/Monster.tscn").instantiate()
		world.monsters_root.add_child(prey)
		prey.setup({"name":"시험 먹이", "hp":1000, "lv":50, "atk":0, "def":0, "exp":world.exp_need}, world.player, world, null)
		prey.set_physics_process(false)
		prey.dead = true
		world._on_monster_died(prey)
		prey.queue_free()
		ck(world.level > level and world._kill_publish_queued and world.hud_publish_counts.full == before, move + ": the kill's publish waits")
		moves[move].call()
		await process_frame
		await process_frame
		ck(not world._kill_publish_queued and world.hud_publish_counts.full > before, move + ": it was published")
		world._stat_memo_begin()
		var live: Dictionary = world._character_stats_snapshot().duplicate(true)
		live.merge({"level":world.level, "hp":world.hp, "mp":world.mp, "max_hp":world._effective_max_hp(), "max_mp":world._effective_max_mp()})
		world._stat_memo_end()
		var old: Array = live.keys().filter(func(key: String) -> bool: return str(world.hud.character_state.get(key)) != str(live[key]))
		ck(old.is_empty(), "%s: nothing old is shown %s" % [move, old.map(func(key: String) -> Array: return [key, world.hud.character_state.get(key), live[key]])])

func measure() -> void:
	install_definitions()
	service = world.original_skills
	base_items = world.item_instances.duplicate(true)
	base_worn = world.equipped_items.duplicate(true)
	world._clear_monsters()
	ground()
	var times: Array = [[], []]
	for turn: int in 120:
		world.kill_publish_next_frame = turn % 2 == 1
		gather()
		begin(turn, -1)
		for index: int in 3: crowd[index].hp = 1
		world.exp_need = 1
		await process_frame
		var started: int = Time.get_ticks_usec()
		service.impact(storm(), crowd[0], crowd[0].life_id)
		times[turn % 2].append((Time.get_ticks_usec() - started) / 1000.0)
		await process_frame
	world.kill_publish_next_frame = true
	print("KILL_PUBLISH_BENCH ", JSON.stringify({"inside":stat(times[0]), "next_frame":stat(times[1])}))

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -1e9
	ck(QA.enter_game(world), "actual Main started")
	world.player.set_physics_process(false)
	for i: int in 4: await process_frame
	# Frames pass between the hits: with the original map installed its entry
	# (loading, the character's own items) must be over.
	if not world.CURRENT523_DEFINITION_ROWS.verified_key().is_empty():
		await QA.wait_for_aden_source(self, world)
		for i: int in 60: await process_frame
	var bench: bool = arg("bench", "0") == "1"
	if not bench: await right_after()
	equip()
	if bench: await measure()
	else: await compare()
	world.queue_free()
	await process_frame
	print("KILL_PUBLISH_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
