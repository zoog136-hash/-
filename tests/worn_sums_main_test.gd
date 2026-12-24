extends "res://tests/player_hit_worn_hold_main_test.gd"
## Sums over the worn items are kept from hit to hit while every slot ends on
## the same checked row (world.gd _kept_worn_sums). Every value and every hit
## must equal the ones added up anew, after each way the gear can change, also
## when nothing marks the change. Actual Main, synthetic gear, no original
## pack bytes.
const STATS := ["STR", "DEX", "CON", "INT", "WIS", "CHA"]

func sums() -> Array:
	var result: Array = []
	world._stat_memo_begin()
	for stat: String in STATS: result.append([stat, world._equipment_attribute_bonus(stat), world._effective_attribute(stat)])
	for kind: String in ["melee", "ranged", "magic"]:
		result.append([kind, world._equipment_accuracy_bonus(kind), world._equipment_additional_damage(kind),
			world._equipment_inven_sum("pve_%s_damage" % kind), world._enhancement_float_for_slots(world.EQUIPMENT_SLOT_ORDER, kind + "_damage")])
	for key: String in ["atk", "def", "weightBonus", "conPercent", "pve_damage_reduction_pct", "stat_dex"]: result.append([key, world._equipment_inven_sum(key), world._equipment_runtime_typed_sum(key)])
	for stat: String in ["damage", "accuracy", "defense", "capacity"]: result.append([stat, world._equipped_bless_bonus(stat), world._enhancement_stat_for_slots(world.ACCESSORY_EQUIPMENT_SLOTS, stat),
		world._source_enchantment_extra(world.ARMOR_EQUIPMENT_SLOTS, stat), world._source_enchantment_extra([], stat)])
	result.append([world._effective_ac(), world._effective_defense(), world._carrying_capacity(), world._effective_max_hp(), world._equipped_weapon_record().duplicate(true)])
	world._stat_memo_end()
	return result

func anew() -> Array:
	world.worn_sums_enabled = false
	var result: Array = sums()
	world.worn_sums_enabled = true
	return result

func gear_changes() -> Dictionary:
	return {
		"plain":func() -> void: pass,
		"one item enhanced":func() -> void: world.item_instances[world.equipped_items.ring1.instance_id].level += 1,
		"every item enhanced":func() -> void: for uid: String in world.item_instances: world.item_instances[uid].level = 15,
		"blessed":func() -> void:
			var physical: Dictionary = world.item_instances[world.equipped_items.body.instance_id]
			var record: Dictionary = physical.record.duplicate(true)
			record["bless_state"] = "blessed"
			record["source_bless_raw"] = 2
			physical["bless_state"] = "blessed"
			physical["record"] = record
			TRIM.lock_records(world.item_instances),
		"edited in place":func() -> void: for slot: String in world.EQUIPMENT_SLOT_ORDER: world.equipped_items[slot]["def"] = 50,
		"a nested list replaced":func() -> void: world.equipped_items.body["enhancement_options"] = {"1":{"defense":77}},
		"taken off":func() -> void: for slot: String in ["body", "helmet", "ring1"]: world.equipped_items.erase(slot),
		"slots exchanged":func() -> void:
			var first: Dictionary = world.equipped_items.ring1
			world.equipped_items.ring1 = world.equipped_items.ring2
			world.equipped_items.ring2 = first,
		"a buff and a mark":func() -> void:
			world.active_item_buffs["시험 힘"] = {"remaining":60.0, "strFlat":7}
			world._invalidate_equipment_static(),
	}

func behavior() -> void:
	install_definitions()
	base_items = world.item_instances.duplicate(true)
	base_worn = world.equipped_items.duplicate(true)
	target = spawn("시험 보스", world.player.global_position + Vector2(40, 0))
	var changes: Dictionary = gear_changes()
	var distinct: Dictionary = {}
	for first: String in changes:
		for second: String in changes:
			restore(3)
			world._all_equipped_records()
			ck(sums() == anew(), "%s/%s: before the changes" % [first, second])
			changes[first].call()
			var one: Array = sums()
			ck(one == anew() and one == sums(), "%s: the same sums as added up anew" % first)
			if world.equipped_items.has("body") and world.equipped_items.has("ring1"):
				changes[second].call()
				ck(sums() == anew(), "%s, then %s: the same sums as added up anew" % [first, second])
			distinct[var_to_str(one).sha256_text()] = true
	ck(distinct.size() >= 5, "the changes are real: %d" % distinct.size())
	# Whole hits, given and taken, with the same seed.
	for name: String in changes:
		for kind: String in ["melee", "ranged", "magic"]:
			for seed_value: int in range(1, 5):
				var results: Array = []
				for kept: bool in [false, true]:
					restore(seed_value)
					world.worn_sums_enabled = kept
					world.max_hp = 9000000; world.hp = 9000000
					world.hud.log_history.clear()
					target.armor_class = 10
					if kind != "magic": world._resolve_normal_attack(target, kind)
					world._on_player_hit(target, 400, kind)
					changes[name].call()
					if kind != "magic" and not world.equipped_items.get("weapon", {}).is_empty(): world._resolve_normal_attack(target, kind)
					world._on_player_hit(target, 400, kind)
					results.append([world.rng.state, target.hp, world.hp, world.mp, world.hud.log_history.duplicate()])
				world.worn_sums_enabled = true
				ck(var_to_bytes(results[0]) == var_to_bytes(results[1]), "%s, %s, seed %d: same rolls and results\n%s" % [name, kind, seed_value, results])
	# The point of it: unchanged gear is added up once.
	restore(1)
	world._all_equipped_records()
	sums()
	var made: Dictionary = world._worn_sums
	ck(not made.is_empty(), "sums are kept")
	world._on_player_hit(target, 1, "melee")
	sums()
	ck(is_same(world._worn_sums, made), "the next hit reads the same sums")
	ck(world._kept_worn_sums().is_empty() and world._worn_hold_depth == 0, "nothing is kept or read outside a scope")
	target.queue_free()
