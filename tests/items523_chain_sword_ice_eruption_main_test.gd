extends "res://tests/source_inventory_controls_main_test.gd"
## With the pinned 523 definitions and UI mounted before boot, drive the
## original bag and attack pad on a disposable Main character.
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const PROFILES = preload("res://scripts/crafting/current523_equipment_spell_profiles.gd")
const PAD = preload("res://scripts/ui/original_ui/source_main_combat_bindings.gd")
const ROSTER = preload("res://scripts/monsters/base508_source_roster.gd")
const FIELD = preload("res://scripts/maps/current523_source_field.gd")
const SPELL := 31342
const WEAPONS: Array[int] = [114032, 114292]

func result_marker() -> String: return "ICE_ERUPTION523_RESULT"

func fallback() -> void:
	ck(SOURCE.not_installed() and PROFILES.profile(SPELL).is_empty(), "missing definitions do not admit the proc")

func exact(_archive: String) -> void:
	if not ck(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA, "pinned original definitions loaded before Main"): return
	if not ck(QA.enter_game(w, "투사"), "Main enters as the source chain-sword class"): return
	w.player.set_physics_process(false)
	w.player.set_auto_enabled(false)
	w.original_population.set_process(false)
	w._clear_monsters()
	w.level = 90
	w.equipped_items.clear()
	w._invalidate_equipment_static()
	for id: int in WEAPONS:
		if not ck(w.patch523_equipment.item_entry(str(id)).get("item_class", {}).get("ID") == id, "the boot equipment rules contain original item #%d" % id): return
	var profile: Dictionary = PROFILES.profile(SPELL)
	ck(profile.get("values", {}).get("SpellDrainHP") == 100000 and profile.get("source_spell", {}).get("ElementalTypeID") == 2, "the proc compiles its original 10 percent heal and water damage")
	ck(PROFILES.profile(77042).is_empty(), "the unrelated Demonic Touch area drain stays outside the verified consumer")
	print("ICE_ERUPTION523_RULES ", JSON.stringify({"from_bake":w.patch523_equipment.loaded_from_bake, "profile":profile.get("values", {})}))

	for id: int in WEAPONS:
		if not ck(grant(id, 1, "original chain sword proc"), "physical grant for #%d" % id): return
	if not ck(is_instance_valid(h.original_main_ui_controller), "exact Main HUD is active"): return
	controller = h.original_main_ui_controller

	var first := reference_for(WEAPONS[0])
	var engraved := reference_for(WEAPONS[1])
	if not ck(not first.is_empty() and not engraved.is_empty() and first != engraved, "each sword has an independent physical instance"): return
	if not await equip_in_bag(first): return
	var field = FIELD.new()
	if not ck(field.configure_catalog(OS.get_environment("TWILIGHT_ICE_TEST_MAPS"), OS.get_environment("TWILIGHT_ICE_TEST_MAP_SHA"), 4), "verified original Aden S32 combat field: " + field.problem): return
	var entry: Dictionary = field.choose_source_landing([33350, 32790, 33380, 32815], "OWN_FIRST_CLEAR_IN_DECLARED_REGION_V1")
	if not ck(entry.get("ok", false), "a confirmed walkable source cell"): return
	var starting_field = w.field_map
	var starting_position: Vector2 = w.player.global_position
	w.field_map = field
	w.player.global_position = entry.world_position
	var enemy: Dictionary = ROSTER.for_spawn("lineagem_base508:npc:257:spawn:803:territory:563", w.active_map_id)
	if not ck(not enemy.is_empty(), "the source spawn factory admits the original orc"): return
	var actor := make_target(enemy)
	if actor == null: return
	if not ck(w._has_line_of_sight_world(w.player.global_position, actor.global_position) and w._target_in_current_weapon_range(actor), "the ordinary attack can reach the original PvE target"): return
	var active: Array[Dictionary] = COMBAT.active(w, "attack_source_spell")
	ck(active.size() == 1 and int(active[0].option.ID) == 71 and int(active[0].probability) == 10000, "worn +0 sword owns exactly one 1 percent original invoke")

	# Freeze time and use reproducible rolls. Drive the actual attack entry and
	# motion marker so the ordinary attack, not a diagnostic call, owns the proc.
	var seed_with_proc := -1
	var normal_strikes := 0
	for seed: int in range(400):
		reset_strike(actor, seed)
		w._attack()
		finish_strike()
		if actor.damage_hit_count > 0: normal_strikes += 1
		if not COMBAT.spell_fired.is_empty() and COMBAT.spell_fired[0].result.get("hit", false):
			seed_with_proc = seed
			break
	print("ICE_ERUPTION523_ATTACKS ", JSON.stringify({"first_live_proc_seed":seed_with_proc, "active_invokes":active.size(), "landed":normal_strikes}))
	ck(normal_strikes > 0, "ordinary Main attacks reach their impact")
	if not ck(seed_with_proc >= 0, "normal Main weapon attacks reach the original proc"): return
	reset_strike(actor, seed_with_proc)
	var before_inventory: Dictionary = w.inventory.duplicate()
	var before_instances: Dictionary = w.item_instances.duplicate(true)
	var before_hp: int = w.hp
	var before_mp: int = w.mp
	var combat_scene: Node2D = controller._combat_scene
	if not ck(is_instance_valid(combat_scene) and combat_scene.source_member == PAD.PAD, "original attack pad is displayed"): return
	if not await tap(area(combat_scene.source_nodes.get(int(PAD.ROOTS[PAD.PAD].attack))), "original authored attack button"): return
	if not ck(not w.pending_attack.is_empty(), "attack touch registers one Main action"): return
	finish_strike()
	if not ck(COMBAT.spell_fired.size() == 1 and actor.damage_hit_count == 2, "one ordinary hit, one additional hit and no recursive proc"): return
	var proc: Dictionary = COMBAT.spell_fired[0].result
	var healed: int = w.hp - before_hp
	var base_damage: int = actor.max_hp - actor.hp - int(proc.damage)
	ck(int(proc.spell_class_id) == SPELL and bool(proc.hit) and healed > 0 and healed == int(int(proc.damage) / 10.0), "one success heals 10 percent of actual proc damage, rounded down")
	ck(w.mp == before_mp and w.inventory == before_inventory and w.item_instances == before_instances, "the passive consumes no MP, materials or equipment instance")
	var effect: String = str(w.option_awakening.combat.visual_results.get("10895", ""))
	ck(not effect.is_empty(), "the landed proc requests the original Ice Eruption sprite")
	print("ICE_ERUPTION523_HIT ", JSON.stringify({"seed":seed_with_proc, "npc_loss":actor.max_hp-actor.hp, "proc":proc.damage, "heal":healed, "damage_events":actor.damage_hit_count, "sprite_request":effect}))
	var repeated_hp: int = actor.hp
	w.player.motion.advance(1.0, Vector2.ZERO)
	ck(repeated_hp == actor.hp and w.hp == before_hp + healed, "the same action cannot dispatch a second impact")

	var saw_miss: bool = false
	for seed: int in range(80):
		reset_strike(actor, seed)
		var missed_hp: int = w.hp
		w._attack()
		finish_strike()
		if actor.damage_hit_count == 0:
			saw_miss = w.hp == missed_hp and COMBAT.spell_fired.is_empty()
			break
	ck(saw_miss, "a missed ordinary attack cannot heal or proc")

	reset_strike(actor, seed_with_proc)
	w.hp = w._effective_max_hp() - 1
	w._attack()
	finish_strike()
	ck(actor.damage_hit_count == 2 and w.hp == w._effective_max_hp(), "proc recovery respects the existing maximum HP")

	reset_strike(actor, seed_with_proc)
	var before_blocked: int = w.hp
	var disk: String = hash_file()
	w.source_save_blocked = true
	w._attack()
	finish_strike()
	ck(COMBAT.spell_fired.is_empty() and actor.damage_hit_count == 1 and w.hp == before_blocked and hash_file() == disk, "blocked persistence allows base damage only and preserves the prior save and weapon")
	w.source_save_blocked = false

	reset_strike(actor, seed_with_proc)
	actor.set_meta("is_player_combatant", true)
	w._attack()
	finish_strike()
	ck(COMBAT.spell_fired.is_empty() and actor.damage_hit_count == 1 and w.hp == before_blocked, "no new effect for a player-marked target")
	actor.remove_meta("is_player_combatant")

	reset_strike(actor, seed_with_proc)
	w._attack()
	actor.life_id += 1
	finish_strike()
	ck(actor.damage_hit_count == 0 and w.hp == before_blocked, "an attack queued against a recycled actor never lands")
	reset_strike(actor, seed_with_proc)
	actor.hp = base_damage + 9
	var low_hp: int = w.hp
	w._attack()
	finish_strike()
	ck(actor.dead and actor.damage_hit_count == 2 and w.hp == low_hp, "a lethal proc only drains remaining enemy HP, so nine damage rounds below one recovered HP")
	actor.queue_free()
	await frames()
	actor = make_target(enemy)
	if actor == null: return

	if not await equip_in_bag(engraved): return
	var engraved_active: Array[Dictionary] = COMBAT.active(w, "attack_source_spell")
	if not ck(engraved_active.size() == 1 and engraved_active[0].instance_id == engraved.get_slice("@@@", 1), "switching variants keeps only the new physical owner"): return
	reset_strike(actor, seed_with_proc)
	var wanted_hp: int = w.hp
	w._attack()
	finish_strike()
	if not ck(COMBAT.spell_fired.size() == 1 and w.hp > wanted_hp, "engraved variant reaches the same original effect"): return
	var saved_hp: int = w.hp
	# Return from the isolated S32 collision fixture to the boot map before
	# saving. A direct fixture does not own the standard source-map cursor.
	w.field_map = starting_field
	w.player.global_position = starting_position
	field.close()
	if not ck(w._save_game(true) == OK, "normal save after a proc"): return
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	ck(int(saved.get("hp", -1)) == saved_hp, "the actual healed HP is written to the unchanged save format")
	w.equipped_items.clear()
	w._invalidate_equipment_static()
	w.hp = wanted_hp
	w._load_game(true)
	await frames()
	var after_reload: Array[Dictionary] = COMBAT.active(w, "attack_source_spell")
	var loaded_inventory: Dictionary = {}
	for name_value: String in w.inventory: loaded_inventory[name_value] = int(w.inventory[name_value])
	print("ICE_ERUPTION523_RELOAD ", JSON.stringify({"expected_hp":saved_hp, "loaded_hp":w.hp,
		"source_save_blocked":w.source_save_blocked, "equipped":w._is_instance_equipped(engraved.get_slice("@@@", 1)),
		"proc_owners":after_reload.size(), "inventory_quantities_equal":loaded_inventory == before_inventory,
		"physical_before":before_instances.size(), "physical_after":w.item_instances.size()}))
	ck(w.hp == saved_hp and after_reload.size() == 1 and after_reload[0].instance_id == engraved.get_slice("@@@", 1), "reload retains the physical selection and vitality without replay")
	ck(reference_for(WEAPONS[0]) == first and reference_for(WEAPONS[1]) == engraved and loaded_inventory == before_inventory and w.item_instances.size() == before_instances.size(), "save and reload preserve both owned weapons and other quantities")

func make_target(record: Dictionary) -> TwilightMonster:
	var actor: TwilightMonster = w.MONSTER_SCENE.instantiate()
	w.monsters_root.add_child(actor)
	if not ck(actor.setup(record, w.player, w, null) and actor.source_m_npc_id == 257, "real Main monster setup"):
		actor.queue_free()
		return null
	actor.set_process(false)
	actor.set_physics_process(false)
	actor.global_position = w.player.global_position + Vector2(4, 0)
	actor.max_hp = 100000
	actor.magic_resistance = 0
	w.selected_monster = actor
	return actor

func reference_for(id: int) -> String:
	for uid: String in w.item_instances:
		var record: Dictionary = w.item_instances[uid]
		if record.get("record", {}).get("source_item_class_id") == id:
			return "%s@@@%s" % [record.name, uid]
	return ""

func equip_in_bag(reference: String) -> bool:
	if not h.original_inventory_is_open(): h.toggle_inventory()
	await frames()
	if not ck(h.original_inventory_is_open(), "the original bag is open"): return false
	view = controller._inventory_view
	if not await select_reference(reference): return false
	if not await tap(view._hits.get(reference, {}).get("control"), "equip touched weapon slot"): return false
	if not ck(w._is_instance_equipped(reference.get_slice("@@@", 1)), "the bag equipped the exact sword instance"): return false
	h.toggle_inventory()
	await frames()
	return true

func reset_strike(actor: TwilightMonster, seed: int) -> void:
	w.player.cancel_attack()
	w.auto_attack_timer = 0.0
	w.rng.seed = seed
	w.hp = w._effective_max_hp() - 100
	actor.hp = actor.max_hp
	actor.damage_hit_count = 0
	COMBAT.spell_fired.clear()

func finish_strike() -> void:
	w.player.motion.advance(w.player.motion.attack_duration, Vector2.ZERO)
