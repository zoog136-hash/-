extends "res://tests/boss_spawn_admission_reuse_main_test.gd"
## A boss outlives leaving the game: the HP it has at the moment of a save (a
## direct or a background one, in the middle of a fight) is in the file, and it
## comes back once with that HP on a new Main. A refused write leaves the file
## as it was. A boss killed right before the save stays dead with its reward
## given once, and the wait for the next one goes on. A save without a boss HP
## (an older one) gives a whole boss. Actual Main with the original 523 pack.
var evidence: Dictionary = {}
var denied: int = 0

func deny(_path: String, _data: Dictionary) -> Error:
	denied += 1
	return ERR_CANT_CREATE

## The boss record in the save file.
func on_disk(key: String) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	return data.get("original_monster_world", {}).get("bosses", {}).get(key, {})

func hit(monster: TwilightMonster, damage: int) -> void:
	world._deal_successful_player_hit(monster, damage, false, "melee")

## Microseconds of collecting the boss lives for one save.
func collect_usec() -> float:
	var started: int = Time.get_ticks_usec()
	for i: int in 200: world._original_monsters_state()
	return float(Time.get_ticks_usec() - started) / 200.0

func run() -> void:
	if PRESENCE.absent(self, "BOSS_LIFE_RELOAD_RESULT", "original bosses on actual Main"): return
	await life()
	print("BOSS_LIFE_RELOAD_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func enter() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world), "actual Main map entry")
	await QA.wait_for_aden_source(self, world)
	world.save_timer = -100000.0
	population = world.field_population
	population.set_process(false)

## A new process: nothing of the running game is kept but the save file.
func restart() -> void:
	root.remove_child(world)
	world.free()
	await process_frame
	await enter()

func slot_of(key: String) -> Dictionary:
	for row: Dictionary in population.slots:
		if str(row.region.get("mode", "normal")) == "boss" and population.boss_director.key(str(population.field.data.map_id), row.region) == key: return row
	return {}

func living(key: String) -> int:
	return population.slots.filter(func(row: Dictionary) -> bool: return str(row.region.get("mode", "normal")) == "boss" and is_instance_valid(row.get("monster")) and not row.monster.dead and population.boss_director.key(str(population.field.data.map_id), row.region) == key).size()

func life() -> void:
	await enter()
	var slot: Dictionary = {}
	for row: Dictionary in population.slots:
		if str(row.region.get("mode", "normal")) != "boss" or not await go_near(row.region): continue
		clear_life(row)
		if not (await spawn(row)).is_empty():
			slot = row
			break
	if not check(not slot.is_empty(), "a boss of this map spawns"): return
	var map: String = str(population.field.data.map_id)
	var key: String = population.boss_director.key(map, slot.region)
	var name: String = slot.monster.monster_name
	evidence["boss_slots"] = population._boss_slots().size()
	evidence["collect_usec_with_boss"] = collect_usec()
	# An older save knows the boss lives, not its HP.
	population.boss_director.import_state({"version":2, "bosses":{key:{"phase":"alive"}}})
	slot.monster.free()
	slot.monster = null
	evidence["collect_usec_without_boss"] = collect_usec()
	if not check(not (await spawn(slot)).is_empty() and slot.monster.hp == slot.monster.max_hp, "a save without the HP gives a whole boss"): return
	hit(slot.monster, slot.monster.max_hp / 4)
	check(slot.monster.hp < slot.monster.max_hp and world._save_game_durable(true) == OK and int(on_disk(key).get("hp", -1)) == slot.monster.hp, "a direct save during the fight has the boss's HP: %d of %d" % [slot.monster.hp, slot.monster.max_hp])
	hit(slot.monster, slot.monster.max_hp / 8)
	world.background_save_enabled = true
	check(world._save_game(true, {}, {}, false, true) == OK and world.background_save_pending(), "a background save starts")
	var then: int = slot.monster.hp
	hit(slot.monster, slot.monster.max_hp / 16)
	world._finish_background_save(true)
	world.background_save_enabled = false
	check(int(on_disk(key).get("hp", -1)) == then and slot.monster.hp < then, "a background save has the HP of the moment it began")
	var file: String = FileAccess.get_sha256(world.save_path())
	world.equipment_collections.test_save_writer = deny
	check(world._save_game_durable(true) != OK and denied == 1 and FileAccess.get_sha256(world.save_path()) == file, "a refused write leaves the file as it was")
	world.equipment_collections.test_save_writer = Callable()
	var hurt: int = slot.monster.hp
	check(world._save_game_durable(true) == OK and int(on_disk(key).get("hp", -1)) == hurt, "and the next save has the HP of now")
	await restart()
	slot = slot_of(key)
	if not check(not slot.is_empty() and str(population.boss_director.states.get(key, {}).get("phase", "")) == "alive", "the save remembers the living boss"): return
	if not is_instance_valid(slot.get("monster")):
		await go_near(slot.region)
		slot.erase("patch523_spawn_hold")
		await spawn(slot)
	if not check(is_instance_valid(slot.get("monster")), "the boss is there again"): return
	check(slot.monster.monster_name == name and slot.monster.hp == hurt, "the same boss with the HP it had: %s %d / %d" % [slot.monster.monster_name, slot.monster.hp, hurt])
	check(living(key) == 1, "and only once")
	# Killed: the next one waits, over a restart too.
	var gold: int = world.gold
	hit(slot.monster, slot.monster.hp + 1000000)
	var paid: int = world.gold - gold
	var state: Dictionary = population.boss_director.states.get(key, {})
	var ready_at: float = float(state.get("ready_at", 0.0))
	check(str(state.get("phase", "")) == "cooldown" and ready_at > Time.get_unix_time_from_system(), "a killed boss waits for its respawn time: %s" % str(state))
	check(world._save_game_durable(true) == OK, "the game is saved in the very moment of the kill")
	await restart()
	slot = slot_of(key)
	check(paid > 0 and world.gold == gold + paid, "the reward is there once: %d" % paid)
	check(is_equal_approx(float(population.boss_director.states.get(key, {}).get("ready_at", 0.0)), ready_at), "the wait goes on after a restart")
	await go_near(slot.region)
	slot.erase("patch523_spawn_hold")
	slot.remaining = 0.0
	population._spawn_slot(slot)
	check(not is_instance_valid(slot.get("monster")) and living(key) == 0, "it does not come back early")
	world.queue_free()
	await process_frame
