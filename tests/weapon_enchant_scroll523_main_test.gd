extends "res://tests/audited_held_item_uses_main_test.gd"

const SCROLL := 355153
const EVENT_SCROLL := 356291
const OFFER := 52313
const MERCHANT := 52
const BUFF := 94003
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const QUICK = preload("res://scripts/ui/original_ui/source_main_quickslot_bindings.gd")
var placement := ""
var observations: Dictionary = {}
var completed := false

func run() -> void:
	check(STACK.profile({"source_item_class_id": SCROLL}).is_empty(), "an ID alone cannot activate the source scroll")
	verify_unarmed_stats()
	if not OS.get_environment("TWILIGHT_PATCH523_CONTENT").is_empty() and "--runtime" in OS.get_cmdline_user_args():
		root.size = Vector2i(2048, 919)
		if check(not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "disposable save") \
			and check(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA, "pinned definitions"):
			await exercise_scroll()
			check(completed, "the original-pack scenario reached its final check")
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("WEAPON_ENCHANT_SCROLL523_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures, "merchant_placement": placement, "observations": observations}, not OS.get_environment("TWILIGHT_PATCH523_CONTENT").is_empty() and "--runtime" in OS.get_cmdline_user_args(), "weapon enchant scroll on actual Main", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)

func verify_unarmed_stats() -> void:
	var host := TwilightWorld.new()
	var buffs: Dictionary = {
		"ordinary": {"melee_damage": 3},
		"weapon": {"melee_damage": 2, "source_buff_weapon_types": {"1": true}},
	}
	check(host._timed_item_buff_total("melee_damage", buffs) == 3, "unarmed stats retain only the ordinary buff")
	check(host._timed_item_buff_total("melee_damage", buffs, true) == 0, "weapon-only readings have no unarmed bonus")
	host.free()

func merchant_purchase(amount: int) -> bool:
	var shop = world.source_shop
	var quote: Dictionary = shop.quote_merchant(OFFER, 1)
	if not check(quote.get("ok", false) and quote.get("npc_merchant_id") == MERCHANT 			and quote.get("payment", {}).get("amount") == 10000, "original merchant's funded offer #%d: %s" % [OFFER, quote.get("reason", "")]):
		return false
	var rule: Dictionary = shop.npc_definitions.rule_for(MERCHANT)
	var spawn_id: int = int(rule.spawn_id)
	var class_id: int = int(rule.earth_object_id)
	var npc_id: String = "m523npc:%d" % spawn_id
	var npc: Dictionary = TOWN.record(world, npc_id)
	placement = "live_source_placement"
	if npc.is_empty():
		var spawn: Dictionary = SOURCE.row("EarthObjectSpawn", spawn_id)
		var source: Dictionary = SOURCE.row("EarthObjectClass", class_id)
		if not check(int(spawn.EarthObjectClassID) == class_id and TOWN.actions_for_class(class_id).has("shop"), "original merchant identity and SellList action"):
			return false
		var p: Vector2 = world.player.global_position
		if world.field_map == null:
			world.field_map = PlayableField.new()
			world.field_map.data = {"npc_spawn": []}
		npc = {"id": npc_id, "name": TOWN.display_name(TOWN._first("DescData_Korean", int(source.DescID)).get("Description", "")).display,
			"source523_earth_object_class_id": class_id, "source523_actions": TOWN.actions_for_class(class_id), "position": [p.x, p.y]}
		var spawns: Array = world.field_map.data.get("npc_spawn", [])
		spawns.append(npc)
		world.field_map.data["npc_spawn"] = spawns
		placement = "original_merchant_in_local_map_fixture"
	else:
		world.player.global_position = Vector2(npc.position[0], npc.position[1])
	var before: int = world.gold
	world._open_town_npc_function(npc)
	if not check(is_instance_valid(hud.original_main_ui_controller), "original Main HUD bound"): return false
	var store = hud.original_main_ui_controller._store_window
	if not check(store != null and store.is_open(), "authored Store_All opens from NPC interaction: " + str(hud.original_main_ui_status.get("store_window", ""))):
		return false
	var index: int = store.goods().find_custom(func(row: Dictionary) -> bool: return int(row.id) == OFFER)
	if not check(index >= 0 and store._buy_requested(index).get("calculator", false), "the scroll opens the original purchase keypad"):
		return false
	store.calculator.press_digit(amount)
	store.calculator.select()
	await preload("res://tests/shop_purchase523_test.gd").confirm_cart(self,store)
	var bought: Dictionary = store.last_purchase
	store.close()
	await process_frame
	var name: String = str(quote.name)
	observations["purchase"] = {"count": quantity(name), "spent_gold": before - world.gold}
	return check(bought.get("ok", false) and world.gold == before - 10000 * amount and quantity(name) == amount and ref_for(SCROLL).is_empty(),
		"NPC sells exact units into the bag in one purchase: " + str(observations.purchase))

func exercise_scroll() -> void:
	if not await start_main(): return
	world._clear_drops()
	world._clear_monsters()
	world.gold = 1000000
	world.level = 60
	world.quickslots = []
	world._normalize_quickslots()
	world.self_mode_enabled = false
	var old_weapon: Dictionary = world.equipped_items.get("weapon", {})
	if old_weapon.is_empty():
		# This disposable character has the ordinary original orc dagger.
		var sword: Dictionary = world.source_item_definition(326).get("native_record", {})
		world._equip_or_acquire_item(sword)
		old_weapon = world.equipped_items.get("weapon", {})
	if not check(not old_weapon.is_empty(), "worn weapon for the scroll test"): return
	var scroll_name: String = str(world.source_item_definition(SCROLL).native_record.name)
	if not await merchant_purchase(4): return
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	check(quantity(scroll_name) == 4 and ref_for(SCROLL).is_empty(), "original shop stock reloads in the same format as a pre-fix save")
	await check_live_result(scroll_name, old_weapon)

func check_live_result(reference: String, weapon: Dictionary) -> void:
	var native: Dictionary = world.source_item_definition(SCROLL).native_record
	var spec: Dictionary = STACK.profile(native).get("spec", {})
	const EFFECTS = {"melee_damage": 2, "melee_accuracy": 2, "ranged_damage": 2, "ranged_accuracy": 2, "magic_damage": 2, "magic_accuracy": 2}
	check(spec.get("typed_effects", {}) == EFFECTS and spec.get("duration_seconds") == 360 \
		and spec.get("consume_effect_sprite_id") == 747 and spec.get("consume_delay_ms") == 500 \
		and spec.get("source_buff_class", {}).get("OnIconID") == 106673, "original six effects, timer, sprite, and buff icon")
	var members: Dictionary = {}
	for row: Dictionary in SOURCE.related("WeaponTypeForWeaponGroup", "WeaponGroupID", 81):
		members[str(int(row.WeaponTypeID))] = true
	check(members.size() == 17 and spec.get("source_buff_weapon_types") == members, "both source group edges resolve every weapon type and exclude unarmed")
	var unique: Dictionary = world.source_item_definition(EVENT_SCROLL).get("native_record", {})
	check(not unique.is_empty() and STACK.profile(unique).is_empty(), "unique infinite event variant retains its separate eligibility")

	world.equipped_items["weapon"] = {}
	world._invalidate_equipment_static()
	var before: String = FileAccess.get_sha256(world.save_path())
	if not await bag_use(reference): return
	check(_icon(reference, SCROLL), "visible bag binds original ItemClass icon 106643")
	check(hud.message_label.text.contains("무기를 장착") and active_buff().is_empty() and quantity(reference) == 4 \
		and FileAccess.get_sha256(world.save_path()) == before, "unarmed bag use preserves scrolls and save")
	world.equipped_items["weapon"] = weapon
	world._invalidate_equipment_static()
	var base_stats: Array[int] = combat_stats()
	var target: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"주문서 검증", "hp":10000, "lv":1, "mr":0, "ac":0, "critical_resistance":100}, world.player, world, null)
	target.global_position = world.player.global_position + Vector2(30, 0)
	target.set_physics_process(false)
	world.selected_monster = target
	var skill: Dictionary = world.original_skills.catalog.record_for("에너지 볼트")
	var base_hit: int = spell_damage(skill, target)
	check(base_hit > 0, "an actual spell-service hit provides a deterministic combat control")
	var rng: int = world.rng.state
	staged_write.clear()
	world.equipment_collections.test_save_writer = reject_write
	if not await bag_use(reference):
		world.equipment_collections.test_save_writer = Callable()
		return
	world.equipment_collections.test_save_writer = Callable()
	check(not staged_write.get("active_item_buffs", {}).is_empty() and active_buff().is_empty() \
		and quantity(reference) == 4 and ref_for(SCROLL).is_empty() and FileAccess.get_sha256(world.save_path()) == before \
		and world.rng.state == rng, "write failure preserves the purchased stock, timer, file and RNG")
	if not await bag_use(reference): return
	var applied: Dictionary = active_buff()
	var after: Array[int] = combat_stats()
	var deltas: Array[int] = []
	for i: int in after.size(): deltas.append(after[i] - base_stats[i])
	observations["first_use"] = {"count": quantity(reference), "buff": applied.get("source_buff_class", {}).get("ID", 0),
		"duration": applied.get("remaining"), "deltas": deltas, "message": hud.message_label.text}
	check(quantity(reference) == 3 and ref_for(SCROLL).is_empty() and world.rng.state == rng \
		and applied.get("remaining") == 360 and applied.get("source_buff_weapon_types") == members, "one debit and exactly six minutes on success")
	check(deltas == [2, 2, 2, 2, 2, 2] and spell_damage(skill, target) - base_hit == 2, "all six live stats and the spell damage path rise by exactly two")
	before = FileAccess.get_sha256(world.save_path())
	if not await bag_use(reference): return
	check(quantity(reference) == 3 and world.item_use_cooldowns.get("m523:item:355153") == 0.5 \
		and FileAccess.get_sha256(world.save_path()) == before, "immediate repeat cannot charge another scroll during the original consume delay")

	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	await process_frame
	check(quantity(reference) == 3 and active_buff().get("remaining") == 360 \
		and active_buff().get("source_buff_weapon_types") == members and combat_stats() == after, "remaining stock, scope and live stats survive re-open of the save")
	world._tick_item_buffs(1.0, false)
	var slot: int = hud.quickslot_index(5)
	hud._close_workspace()
	hud.quickslot_assignment_requested.emit(slot, "item", reference)
	var control: Control = hud.original_quickslot_control(5)
	if not check(is_instance_valid(control), "an authored quickslot holds the exact scroll"): return
	touch(center(control), true)
	touch(center(control), false)
	await process_frame
	check(quantity(reference) == 2 and active_buff().get("remaining") == 360 and combat_stats() == after, "real quickslot tap spends one and refreshes a single effect")
	await pull_down(5)
	var quick_view: RefCounted = hud.original_main_ui_controller._quickslot_view
	var row: Dictionary = quick_view._hits.get(5, {})
	var slot_scene: Node = row.get("native_slot_scene")
	var icon: Node = slot_scene.source_nodes.get(QUICK.ICON) if is_instance_valid(slot_scene) else null
	check(is_instance_valid(icon) and icon.get_meta("source523_original_asset", {}).get("provenance", {}).get("icon_id") == 106643, "quickslot displays the same original icon")
	check(world.quickslots[slot].get("auto", false), "real down gesture enables normal timed-buff auto use")
	world._tick_item_buffs(1.0, false)
	poll()
	check(quantity(reference) == 2 and active_buff().get("remaining") == 359, "automatic use waits while the same buff is running")

	world.equipped_items["weapon"] = {}
	world._invalidate_equipment_static()
	var unarmed_stats: Array[int] = combat_stats()
	world._tick_item_buffs(360.0, false)
	check(active_buff().is_empty() and combat_stats() == unarmed_stats, "unequipping suspends the six bonuses before the timer expires")
	before = FileAccess.get_sha256(world.save_path())
	poll()
	check(quantity(reference) == 2 and active_buff().is_empty() and FileAccess.get_sha256(world.save_path()) == before, "automatic use cannot charge an unarmed character")
	world.equipped_items["weapon"] = weapon
	world._invalidate_equipment_static()
	poll()
	check(quantity(reference) == 1 and active_buff().get("remaining") == 360 and combat_stats() == after, "when a weapon is equipped again AUTO consumes exactly one after expiry")
	world._load_game(true)
	check(quantity(reference) == 1 and active_buff().get("remaining") == 360 and combat_stats() == after, "quickslot consumption and refreshed effect survive another reload")
	completed = await check_physical_scroll(reference)

func check_physical_scroll(item_name: String) -> bool:
	# Other exact suppliers already issue physical stock. Verify the same rule
	# and debit there after spending the last of the merchant's plain stock.
	world._tick_item_buffs(360, false)
	if not await bag_use(item_name): return false
	if not check(quantity(item_name) == 0, "the final purchased unit is spent normally"): return false
	world._tick_item_buffs(360, false)
	if not check(INV.commit(world, [{"item_class_id": SCROLL, "amount": 2, "bless_raw": 1, "enchant": 0}], {"kind": "qa_weapon_scroll_exact_supplier"}), "original supplier grants two exact physical units"):
		return false
	hud._close_workspace()
	await process_frame
	var reference := ref_for(SCROLL)
	if not check(quantity(reference) == 2, "unmixed exact-ID receipts"): return false
	var uid: String = reference.get_slice("@@@", 1)
	var before: String = FileAccess.get_sha256(world.save_path())
	staged_write.clear()
	world.equipment_collections.test_save_writer = reject_write
	var tapped: bool = await bag_use(reference)
	world.equipment_collections.test_save_writer = Callable()
	if not tapped: return false
	check(quantity(reference) == 2 and active_buff().is_empty() and not staged_write.get("active_item_buffs", {}).is_empty() \
		and FileAccess.get_sha256(world.save_path()) == before, "physical save failure keeps both units and no new buff")
	if not await bag_use(reference): return false
	check(not world.patch523_owner_state_problem.is_empty() and quantity(reference) == 2 \
		and FileAccess.get_sha256(world.save_path()) == before, "the existing uncertain-write guard prevents retry before reload")
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	await process_frame
	check(world.patch523_owner_state_problem.is_empty() and quantity(reference) == 2 and active_buff().is_empty(), "reopening the original save resolves the guard without loss")
	if not await bag_use(reference): return false
	var used: int = int(STACK.proof(world, uid).get("used", 0))
	check(quantity(reference) == 1 and used == 1 and active_buff().get("remaining") == 360, "physical owner writes exactly one debit with the same buff")
	world._load_game(true)
	observations["physical_after_reload"] = {"count": quantity(reference), "used": used, "duration": active_buff().get("remaining")}
	return check(quantity(reference) == 1 and active_buff().get("remaining") == 360, "physical debit and buff reload")

func combat_stats() -> Array[int]:
	return [world._melee_damage_stat(), world._melee_accuracy_stat(), world._ranged_damage_stat(), world._ranged_accuracy_stat(), world._magic_damage_stat(), world._magic_accuracy_stat()]

func spell_damage(skill: Dictionary, target: TwilightMonster) -> int:
	if skill.is_empty(): return 0
	var rng: int = world.rng.state
	world.rng.seed = 313
	var before: int = target.hp
	world.original_skills.deal_damage(skill, target)
	var damage: int = before - target.hp
	world.rng.state = rng
	return damage

func active_buff() -> Dictionary:
	for value: Dictionary in world.active_item_buffs.values():
		if value.get("source_buff_class", {}).get("ID") == BUFF: return value
	return {}
