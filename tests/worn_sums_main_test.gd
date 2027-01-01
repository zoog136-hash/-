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
	for kind: String in KINDS: result.append([kind, world.PATCH523_EQUIPMENT_COMBAT.active(world, kind).duplicate(true)])
	result.append(["defence spells", preload("res://scripts/crafting/defence_spell523.gd").active(world).duplicate(true)])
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
		"another source id":func() -> void: world.item_instances[world.equipped_items.ring1.instance_id]["sourceId"] = "m523:item:other",
		"another name":func() -> void: world.item_instances[world.equipped_items.body.instance_id]["name"] = "다른 장비",
		"cursed in place":func() -> void:
			for uid: String in world.item_instances: world.item_instances[uid]["bless_state"] = "cursed",
		"a rolled replacement":func() -> void: world.item_invoke523.state.rolled[world.equipped_items.weapon.instance_id] = {"1":5},
		"what is not worn, unannounced":func() -> void:
			world.active_item_buffs["시험 민첩"] = {"remaining":60.0, "dexFlat":9, "melee_damage":3}
			world.equipped_catalog["변신"] = {}
			world.level = 60,
		"a buff and a mark":func() -> void:
			world.active_item_buffs["시험 힘"] = {"remaining":60.0, "strFlat":7}
			world._invalidate_equipment_static(),
	}

func behavior() -> void:
	install_definitions()
	base_items = world.item_instances.duplicate(true)
	base_worn = world.equipped_items.duplicate(true)
	target = spawn("시험 보스", world.player.global_position + Vector2(40, 0))
	world.item_invoke523.state.rolled = {}
	var changes: Dictionary = gear_changes()
	var distinct: Dictionary = {}
	for first: String in changes:
		for second: String in changes:
			restore(3)
			world.item_invoke523.state.rolled = {}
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
				# The last one also keeps the checked rows from hit to hit
				# (_kept_worn): there, as in the game, the change is counted.
				for run: String in ["anew", "sums kept", "rows kept too"]:
					restore(seed_value)
					world.item_invoke523.state.rolled = {}
					world.worn_sums_enabled = run != "anew"
					world.worn_kept_between_hits = run == "rows kept too"
					world.max_hp = 9000000; world.hp = 9000000
					world.hud.log_history.clear()
					target.armor_class = 10
					if kind != "magic": world._resolve_normal_attack(target, kind)
					world._on_player_hit(target, 400, kind)
					changes[name].call()
					if world.worn_kept_between_hits: world.mark_ownership_changed()
					if kind != "magic" and not world.equipped_items.get("weapon", {}).is_empty(): world._resolve_normal_attack(target, kind)
					world._on_player_hit(target, 400, kind)
					results.append([world.rng.state, target.hp, world.hp, world.mp, world.hud.log_history.duplicate()])
				world.worn_sums_enabled = true
				world.worn_kept_between_hits = true
				ck(var_to_bytes(results[0]) == var_to_bytes(results[1]), "%s, %s, seed %d: same rolls and results\n%s" % [name, kind, seed_value, results])
				ck(var_to_bytes(results[0]) == var_to_bytes(results[2]), "%s, %s, seed %d: and with the rows kept between hits\n%s" % [name, kind, seed_value, results])
	# The point of it: unchanged gear is added up once.
	restore(1)
	world.item_invoke523.state.rolled = {}
	world._all_equipped_records()
	sums()
	var made: Dictionary = world._worn_sums
	ck(not made.is_empty(), "sums are kept")
	world._on_player_hit(target, 1, "melee")
	sums()
	ck(is_same(world._worn_sums, made), "the next hit reads the same sums")
	world._stat_memo_begin()
	var lists: Dictionary = world.worn_lists()
	var reflected: Array = world.PATCH523_EQUIPMENT_COMBAT.active(world, "defence_fixed_counter")
	ck(not reflected.is_empty() and is_same(reflected, world.PATCH523_EQUIPMENT_COMBAT.active(world, "defence_fixed_counter")) and reflected.is_read_only() and reflected[0].option.is_read_only(), "a kept invoke list is the same list, and nobody can write into it")
	ck(lists.has("defence_spells") or not preload("res://scripts/crafting/defence_spell523.gd").active(world).is_empty() or world.worn_lists().has("defence_spells"), "the defence spells are kept too")
	world._weapon_memo_frame = -1
	ck(is_same(world._equipped_weapon_record(), world._worn_stat_rows.weapon.value), "the weapon's record is the one its slot was checked with")
	world.item_instances[world.equipped_items.ring1.instance_id].level += 1
	ck(not is_same(world.worn_lists(), lists), "a rank changed in the middle of a hit starts new lists")
	world.item_invoke523.state.rolled[world.equipped_items.ring1.instance_id] = {"1":5}
	ck(world.worn_lists().is_empty(), "drawn replacement slots are read each time")
	world._stat_memo_end()
	world.item_invoke523.state.rolled = {}
	ck(world._kept_worn_sums().is_empty() and world.worn_lists().is_empty() and world._worn_hold_depth == 0, "nothing is kept or read outside a scope")
	kept_between_hits(changes)
	await alignment_stage()
	target.queue_free()

## Rows said to be current hold exactly what is worn and owned now.
func honest(label: String) -> void:
	var current: bool = world._kept_worn_is_current()
	var owned: Array = world._kept_worn.ids.map(func(uid: String) -> Variant: return world.item_instances.get(uid))
	ck(not current or world._kept_worn.equipped == world.equipped_items and world._kept_worn.owned == owned, label + ": the kept rows are of other gear")

func hit_both_ways() -> void:
	world.max_hp = 9000000; world.hp = 9000000
	world._resolve_normal_attack(target, "melee")
	world._on_player_hit(target, 1, "melee")

## Between two hits nothing is compared while nobody changed gear or bag; a
## changed bag alone is compared once and keeps the rows; any change of a worn
## item, or of anything a row is made from, checks the slots again.
func kept_between_hits(changes: Dictionary) -> void:
	restore(1)
	world.item_invoke523.state.rolled = {}
	hit_both_ways()
	var made: int = world.kept_worn_checks
	var held: Dictionary = world._kept_worn.held
	ck(held.size() == world.EQUIPMENT_SLOT_ORDER.size() + 1 and held.has("worn_sums"), "every worn slot and the sums are kept: %s" % str(held.keys()))
	for i: int in 5: hit_both_ways()
	ck(world.kept_worn_checks == made and is_same(world._kept_worn.held, held) and world._worn_held.is_empty(), "five more hits check nothing again")
	# The bag: an arrow shot, a potion, a pickup.
	world.inventory = world.inventory.duplicate()
	world.item_instances = world.item_instances.duplicate()
	ck(world._kept_worn.ownership != world.ownership_revision, "a bag change is counted")
	hit_both_ways()
	ck(world.kept_worn_checks == made and world._kept_worn.ownership == world.ownership_revision, "the same worn items stay kept after it")
	for name: String in ["one item enhanced", "blessed", "edited in place", "a nested list replaced", "taken off", "slots exchanged", "another name", "cursed in place"]:
		restore(1)
		hit_both_ways()
		made = world.kept_worn_checks
		changes[name].call()
		world.mark_ownership_changed()
		hit_both_ways()
		ck(world.kept_worn_checks == made + 1, "%s: the slots are checked again, once" % name)
	restore(1)
	hit_both_ways()
	made = world.kept_worn_checks
	world._invalidate_equipment_static()
	hit_both_ways()
	ck(world.kept_worn_checks == made + 1, "an announced equipment change checks the slots again")
	made = world.kept_worn_checks
	world.equipped_items = world.equipped_items.duplicate(true)
	hit_both_ways()
	ck(world.kept_worn_checks == made + 1, "another table of worn items is never taken for the kept one")
	world._worn_sums = {}
	made = world.kept_worn_checks
	hit_both_ways()
	ck(world.kept_worn_checks == made + 1, "sums begun anew elsewhere are not mixed with the kept ones")
	# An item whose record can still be edited is read in every hit.
	restore(1)
	var body: String = world.equipped_items.body.instance_id
	world.item_instances[body].record = (world.item_instances[body].record as Dictionary).duplicate(true)
	hit_both_ways()
	ck(not world._kept_worn.held.has("body") and world._kept_worn.held.has("helmet") and not world._kept_worn.held.has("worn_sums"), "an unlocked record is not kept, nor a sum with it")
	# The instance walk writes a newly prepared record: it counts as a change.
	var source: String = (world.get_script() as GDScript).source_code
	var at: int = source.find("physical[\"record\"]=prepared")
	ck(source.is_empty() or (at > 0 and source.substr(at - 60, 60).contains("mark_ownership_changed()")), "a record prepared by the instance walk is counted")
	world.worn_kept_between_hits = false
	restore(1)
	made = world.kept_worn_checks
	hit_both_ways()
	ck(world.kept_worn_checks == made, "switched off, every hit checks as before")
	world.worn_kept_between_hits = true
	restore(1)

## The alignment stage's armour (alignment_buff523) is no part of the kept sums:
## a stage crossed by a kill counts at once over unchanged gear, and gear changed
## afterwards is added up right under the same stage.
func alignment_stage() -> void:
	var state: RefCounted = world.ai_users.state
	restore(1)
	world.level = 95
	world.exp_need = 1 << 40
	state.set_alignment("player", 480)
	world._update_hud()
	sums()
	var made: Dictionary = world._worn_sums
	var neutral: int = world._effective_ac()
	var armour: int = world._effective_defense()
	ck(not made.is_empty() and int(world.hud.character_state.get("ac", 999)) == neutral, "sums are kept and the neutral AC is shown")
	var prey: Node = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(prey)
	prey.setup({"name":"시험 먹이", "hp":1000, "lv":50, "atk":0, "def":0, "exp":1000}, world.player, world, null)
	prey.set_physics_process(false)
	prey.dead = true
	world._on_monster_died(prey)
	if is_instance_valid(prey): prey.queue_free()
	ck(state.alignment("player") == 530 and world._effective_ac() == neutral - 1 and world._effective_defense() == armour + 1, "a kill into lawful 1 is one AC better at once: %d from %d" % [world._effective_ac(), neutral])
	await process_frame # The kill's publish: the start of the next frame.
	ck(int(world.hud.character_state.get("ac", 999)) == neutral - 1, "and it is shown in the next frame: %s" % str(world.hud.character_state.get("ac")))
	ck(sums() == anew(), "with the same sums as added up anew")
	# Down again between two hits taken, without a publish (which reads the gear
	# again): the kept sums stay the very same, the AC does not.
	made = world._worn_sums
	world._on_player_hit(target, 1, "melee")
	state.set_alignment("player", -30000)
	world._on_player_hit(target, 1, "melee")
	ck(world._effective_ac() == neutral + 5 and sums() == anew() and is_same(world._worn_sums, made), "chaotic 3 is five AC worse over the same kept sums: %d" % world._effective_ac())
	# The game's own take off and put on, on blessed gear. As in play every worn
	# item is counted in the bag: a publish drops an item that is neither.
	restore(1)
	world.inventory = {}
	var refs: Dictionary = {}
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Dictionary = world.equipped_items[slot]
		world.inventory[worn.name] = 1
		var record: Dictionary = world.item_instances[worn.instance_id].record
		if world.EQUIPMENT_BLESSING.is_blessed(world.item_instances[worn.instance_id], record) and world._equipment_slot_for_record(record) == slot and slot != "weapon": refs[slot] = "%s@@@%s" % [worn.name, worn.instance_id]
	ck(refs.size() >= 2, "blessed gear to change: %s" % str(refs.keys()))
	for value: int in [0, -30000]:
		state.set_alignment("player", value)
		world._update_hud()
		sums()
		var before: int = world._effective_ac()
		for slot: String in refs:
			hit_both_ways()
			world._unequip_item_reference(refs[slot])
			honest("taken off " + slot)
		var bare: int = world._effective_ac()
		ck(world.equipped_items.keys().all(func(slot: String) -> bool: return not refs.has(slot)) and bare == before + refs.size(), "at %d: %d blessed items off, AC %d from %d" % [value, refs.size(), bare, before])
		ck(sums() == anew() and int(world.hud.character_state.get("ac", 999)) == bare, "at %d: and it is shown" % value)
		state.set_alignment("player", value + 100 if value == 0 else 0)
		ck(world._effective_ac() == bare - (0 if value == 0 else 5), "at %d: the stage is still exactly its own amount" % value)
		state.set_alignment("player", value)
		for slot: String in refs:
			hit_both_ways()
			world._equip_reference_in_slot(refs[slot], slot)
			honest("put on " + slot)
		world._update_hud()
		ck(world._effective_ac() == before and int(world.hud.character_state.get("ac", 999)) == before and sums() == anew(), "at %d: put on again, AC %d as before, shown %s" % [value, world._effective_ac(), str(world.hud.character_state.get("ac"))])
