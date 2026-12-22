extends "res://tests/hud_publish_worn_scope_main_test.gd"
## One player hit checks each worn item once (world.gd _worn_hold_begin). The
## same seed must give the same rolls, damage, drains, procs and log with and
## without it, also when gear is swapped, broken, enhanced or a buff ends in
## the middle of the hit. Actual Main, synthetic gear and definitions, no
## original pack bytes. --bench=1 prints desktop timings (not phone timings);
## --hold=0 the same harness with every read checked.
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const HITCH = preload("res://scripts/boot/frame_hitch_log.gd")

class HookedMonster extends TwilightMonster:
	var during: Callable
	func take_damage(amount: int, critical: bool = false, source: String = "", weapon_type: int = 0, final_blow: bool = false) -> void:
		super.take_damage(amount, critical, source, weapon_type, final_blow)
		if during.is_valid(): during.call()

var target: TwilightMonster
var base_items: Dictionary
var base_worn: Dictionary

func install_definitions() -> void:
	installed_definitions()
	DROPS.data()
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Dictionary = world.equipped_items[slot]
		var id: String = str(int(worn.source_item_class_id))
		DROPS._definition_ids[id] = true
		DROPS._definition_lru[id] = [{}, {"native_record":world.catalog_item_by_source_id[worn.sourceId].duplicate(true)}, {}]
	world._apply_loaded_patch523_equipment()

func spawn(title: String, at: Vector2) -> TwilightMonster:
	var actor: Node = load("res://scenes/Monster.tscn").instantiate()
	actor.set_script(HookedMonster)
	world.monsters_root.add_child(actor)
	actor.setup({"name":title, "hp":2000000000, "lv":80, "atk":0, "def":10}, world.player, world, null)
	actor.set_physics_process(false)
	actor.global_position = at
	return actor

## The same start for every hit: gear, vitals, buffs, target and seed.
func restore(seed_value: int) -> void:
	world.item_instances = base_items.duplicate(true)
	TRIM.lock_records(world.item_instances)
	world.equipped_items = base_worn.duplicate(true)
	world.active_skill_buffs = {}
	world.active_item_buffs = {"시험 버프":{"remaining":60.0, "melee_damage":9, "melee_accuracy":6}}
	world.skill_cooldowns = {}
	world.stat_hud_refresh_pending = false
	world._invalidate_equipment_static()
	world._update_hud()
	world.hp = 500; world.mp = 100
	target.hp = 2000000000; target.mp = 1000; target.dead = false
	world.rng.seed = seed_value
	seed(seed_value)

func outcome(seed_value: int, kind: String, hold: bool, during: Callable) -> Array:
	restore(seed_value)
	world.worn_hold_enabled = hold
	world.hud.log_history.clear()
	# Every third seed meets a target that is hard to hit.
	target.armor_class = -100000 if seed_value % 3 == 0 else 10
	var hits: int = target.damage_hit_count
	(target as HookedMonster).during = during
	world._resolve_normal_attack(target, kind)
	(target as HookedMonster).during = Callable()
	world.worn_hold_enabled = true
	return [world.rng.state, target.hp, target.mp, world.hp, world.mp, target.damage_hit_count - hits, target.last_damage_amount,
		world.active_skill_buffs.duplicate(true), world.skill_cooldowns.duplicate(true), world.equipped_items.weapon.get("name", ""),
		world._equipment_inven_sum("atk"), world._enhancement_weapon_stat("damage"), world._equipped_bless_bonus("damage"), world.hud.log_history.duplicate()]

func behavior() -> void:
	install_definitions()
	ck(world._source_catalog_record("아이템", world.equipped_items.body).get("source_m_native_item", false), "worn records resolve from the definitions")
	base_items = world.item_instances.duplicate(true)
	base_worn = world.equipped_items.duplicate(true)
	target = spawn("시험 보스", world.player.global_position + Vector2(40, 0))
	var other: Dictionary = base_worn.weapon.duplicate(true)
	other.instance_id = "worn-other"
	base_items["worn-other"] = (base_items[base_worn.weapon.instance_id] as Dictionary).duplicate(true)
	base_items["worn-other"].level = 9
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
		"enhanced without a publish":func() -> void: world.item_instances[world.equipped_items.weapon.instance_id].level = 8,
		"item buff ended":func() -> void:
			world.active_item_buffs.clear()
			world._publish_timed_buff_hud(),
	}
	var damaged: int = 0
	var missed: int = 0
	var seen: Dictionary = {}
	for name: String in cases:
		for kind: String in ["melee", "ranged"]:
			for seed_value: int in range(1, 13):
				var checked: Array = outcome(seed_value, kind, false, cases[name])
				var held: Array = outcome(seed_value, kind, true, cases[name])
				ck(var_to_bytes(held) == var_to_bytes(checked), "%s, %s, seed %d: same rolls and result\n%s\n%s" % [name, kind, seed_value, held, checked])
				ck(world._worn_hold_depth == 0 and world._worn_held.is_empty(), "%s: nothing is held after the hit" % name)
				if int(held[5]) > 0:
					damaged += 1
					seen[name] = [held[9], held[10], held[11]]
				else: missed += 1
	ck(damaged > 0 and missed > 0, "both hits and misses are covered: %d / %d" % [damaged, missed])
	ck(seen["weapon enhanced"][2] != seen["plain"][2] and seen["armor broken"][1] != seen["plain"][1], "the changes in the middle of a hit are real: " + str(seen))
	# A skill or area hit enters below the normal attack.
	for seed_value: int in range(1, 7):
		var results: Array = []
		for hold: bool in [false, true]:
			restore(seed_value)
			world.worn_hold_enabled = hold
			world._deal_successful_player_hit(target, 1000, false, "magic", true, true)
			results.append([world.rng.state, target.hp, target.mp, world.hp, world.mp])
		world.worn_hold_enabled = true
		ck(results[0] == results[1], "spell hit, seed %d: same rolls and result" % seed_value)
	# Reads inside one hold: one check per slot, none after an invalidation is kept.
	restore(1)
	world._all_equipped_records()
	world._worn_hold_begin()
	var worn: Dictionary = world.equipped_items.body
	var first: Dictionary = world._equipment_record_for_stats("body", worn)
	ck(is_same(first, world._equipment_record_for_stats("body", worn)) and world._worn_held.has("body"), "a held slot is not checked again")
	world._invalidate_equipment_static()
	ck(world._worn_held.is_empty(), "an equipment change drops what is held")
	world._worn_hold_begin()
	world._worn_hold_end()
	ck(world._worn_hold_depth == 1, "a nested hit keeps the outer hold")
	world._worn_hold_end()
	target.queue_free()

func bench() -> void:
	install_definitions()
	TRIM.lock_records(world.item_instances)
	if "worn_hold_enabled" in world: world.worn_hold_enabled = arg("hold", "1") == "1"
	target = spawn("시험 보스", world.player.global_position + Vector2(40, 0))
	for i: int in 28:
		var near: TwilightMonster = spawn("시험 몬스터 %d" % i, world.player.global_position + Vector2(0, 180).rotated(i * TAU / 28.0))
		near.set_physics_process(true)
	world.max_hp = 9000000; world.hp = 9000000
	world._update_hud()
	for i: int in 5: await process_frame
	var hit: Dictionary = timed(200, func() -> void: world._resolve_normal_attack(target, "melee"))
	world.set_process(true)
	for i: int in 60: await process_frame
	var frames: Array = []
	for i: int in 1800:
		var started: int = Time.get_ticks_usec()
		if i % 45 == 0: world._resolve_normal_attack(target, "melee")
		await process_frame
		frames.append((Time.get_ticks_usec() - started) / 1000.0)
	print("PLAYER_HIT_WORN_HOLD_BENCH ", JSON.stringify({"hit":hit, "frame":stat(frames)}))

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -1e9
	ck(QA.enter_game(world), "actual Main started")
	world.player.set_physics_process(false)
	for i: int in 4: await process_frame
	equip()
	if arg("bench", "0") == "1": await bench()
	else: behavior()
	world.queue_free()
	await process_frame
	print("PLAYER_HIT_WORN_HOLD_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
