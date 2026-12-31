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

## Also a defence invoke (flat reduction) and a fixed counter on every item.
func runtime_row() -> Dictionary:
	var result: Dictionary = super.runtime_row()
	for bless: String in result.invokes:
		for level: String in result.invokes[bless]:
			var option: Dictionary = result.invokes[bless][level][0].option.duplicate(true)
			var chance: int = 20000 * int(level)
			result.invokes[bless][level].append({"row_id":2000 + int(level), "kind":"defence_flat_reduction", "probability":chance, "option":option.merged({"ID":78, "InvokeOptionTypeID":5, "Param1":7}, true)})
			result.invokes[bless][level].append({"row_id":3000 + int(level), "kind":"defence_fixed_counter", "probability":chance,
				"option":option.merged({"ID":79, "InvokeOptionTypeID":61, "Param1":500000, "Param2":100000, "Param3":40, "Param4":true}, true)})
	return result

const KINDS := ["attack_source_spell", "defence_fixed_counter", "attack_fixed_damage", "defence_flat_reduction", "attack_weapon_scale"]

## Every value a monster's hit reads from the kept rows, as the owner answers
## without them.
func kept_values() -> Array:
	var result: Array = []
	world._stat_memo_begin()
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Dictionary = world.equipped_items.get(slot, {})
		if not worn.is_empty(): result.append(world._native_enchantment_for_stats(slot, worn).duplicate(true))
	for kind: String in KINDS: result.append(world.PATCH523_EQUIPMENT_COMBAT.active(world, kind))
	world._stat_memo_end()
	return result

func forget_rows() -> void:
	world._worn_stat_rows.clear()
	world._worn_checked_rows.clear()
	world._locked_enhancement_rows.clear()

func incoming(seed_value: int, kind: String, warm: bool, change: Callable) -> Array:
	restore(seed_value)
	forget_rows()
	if warm: kept_values()
	world.max_hp = 9000000; world.hp = 9000000
	change.call()
	world.hud.log_history.clear()
	for i: int in 3: world._on_player_hit(target, 400, kind)
	return [world.rng.state, world.hp, world.mp, target.hp, world.hud.log_history.duplicate()]

func monster_hits() -> void:
	target.armor_class = 10
	var changes: Dictionary = {
		"plain":func() -> void: pass,
		"enhanced":func() -> void: for uid: String in world.item_instances: world.item_instances[uid].level = 15,
		"edited in place":func() -> void:
			for slot: String in world.EQUIPMENT_SLOT_ORDER:
				world.equipped_items[slot]["stat_dex"] = 50
				world.equipped_items[slot]["bless_state"] = "cursed",
		"receipt replaced":func() -> void:
			for uid: String in world.item_instances:
				var record: Dictionary = world.item_instances[uid].record.duplicate(true)
				record.erase("patch523_invoke_options")
				world.item_instances[uid].record = record
			TRIM.lock_records(world.item_instances),
		"taken off":func() -> void:
			for slot: String in ["body", "helmet", "ring1"]: world.equipped_items.erase(slot),
	}
	var logs: Dictionary = {}
	for name: String in changes:
		for kind: String in ["melee", "ranged", "magic"]:
			for seed_value: int in range(1, 7):
				var cold: Array = incoming(seed_value, kind, false, changes[name])
				var warm: Array = incoming(seed_value, kind, true, changes[name])
				ck(var_to_bytes(warm) == var_to_bytes(cold), "monster hit, %s, %s, seed %d: same rolls and result\n%s\n%s" % [name, kind, seed_value, warm, cold])
				logs[name] = str(logs.get(name, "")) + str(cold)
		restore(1)
		kept_values()
		changes[name].call()
		var kept: Array = kept_values()
		forget_rows()
		ck(kept == kept_values(), name + ": kept values equal new ones")
	# Counters need original definitions to fire; their lists are compared above.
	ck(logs["enhanced"].contains("시험 장비 body · 받는 피해 -7") and not logs["taken off"].contains("시험 장비 body"), "defence invokes fire, and end when the item is taken off")
	ck(logs["enhanced"] != logs["plain"], "an enhancement between hits is real")
	restore(1)
	world._stat_memo_begin()
	ck(world.PATCH523_EQUIPMENT_COMBAT.active(world, "defence_fixed_counter").size() > 0, "fixed counters are listed")
	world._stat_memo_end()
	restore(1)
	kept_values()
	var worn: Dictionary = world.equipped_items.body
	ck(world._worn_checked_rows.has("body") and world._worn_stat_rows.body.native.has(world._equipment_enhancement_level("body"))
		and world._locked_enhancement_rows[worn.instance_id].has("invokes"), "an unchanged item is kept")
	var row: Dictionary = world._worn_checked_rows.body[1]
	kept_values()
	ck(is_same(world._worn_checked_rows.body[1], row), "the next hit reads the same row")
	worn["bless_state"] = "cursed"
	kept_values()
	ck(not is_same(world._worn_checked_rows.body[1], row) and is_same(world._worn_checked_rows.body[1], world._worn_stat_rows.body), "an edit in place starts a new row")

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
	monster_hits()
	rows_across_publish()
	target.queue_free()

## A full publish keeps the resolved row of a worn item whose worn and physical
## entries are, compared in full, those it was made from. Every other row is
## made again, and the whole published sheet is the one without kept rows.
func rows_across_publish() -> void:
	var sheet := func() -> Dictionary:
		var out: Dictionary = {}
		for key: Variant in world.hud.character_state: out[key] = var_to_bytes(world.hud.character_state[key])
		return out
	var compare := func(label: String) -> void:
		world._update_hud()
		var with_kept: Dictionary = sheet.call()
		world.worn_rows_across_publish = false
		world._update_hud()
		var made_again: Dictionary = sheet.call()
		world.worn_rows_across_publish = true
		var different: Array = made_again.keys().filter(func(key: Variant) -> bool: return with_kept.get(key) != made_again[key])
		ck(different.is_empty() and with_kept.size() == made_again.size(), "%s: the same sheet as with every row made again: %s" % [label, different])
		world._update_hud()
	restore(1)
	compare.call("start")
	var before: Dictionary = world._worn_stat_rows.duplicate()
	world._update_hud()
	var again: Array = before.keys().filter(func(slot: String) -> bool: return not is_same(before[slot], world._worn_stat_rows.get(slot)))
	ck(before.size() >= 20 and again.is_empty(), "an unchanged publish resolves no worn item again: %d rows, %s" % [before.size(), again])
	var body: Dictionary = world.equipped_items.body
	var physical: Dictionary = world.item_instances[body.instance_id]
	var edits: Dictionary = {
		"a field":func() -> void: body["def"] = 31,
		"a nested field":func() -> void: body.source_mapped_bonuses[1].value = 55,
		"the rank":func() -> void: physical["level"] = int(physical.level) + 1,
		"a physical value":func() -> void: physical["element"] = {"fire":[1]},
		"a nested physical value":func() -> void: physical.element.fire[0] = 2,
		"the physical record":func() -> void:
			var record: Dictionary = physical.record.duplicate(true)
			record["atk"] = 17
			physical["record"] = record}
	for label: String in edits:
		before = world._worn_stat_rows.duplicate()
		edits[label].call()
		world._update_hud()
		again = before.keys().filter(func(slot: String) -> bool: return not is_same(before[slot], world._worn_stat_rows.get(slot)))
		ck(again == ["body"], "%s edited in place resolves that item alone again: %s" % [label, again])
		compare.call(label)
	physical.erase("element")
	before = world._worn_stat_rows.duplicate()
	world._invalidate_equipment_static()
	ck(world._worn_stat_rows.is_empty(), "an announced equipment change still drops every row")
	compare.call("announced change")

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
	else: await behavior()
	world.queue_free()
	await process_frame
	print("PLAYER_HIT_WORN_HOLD_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
