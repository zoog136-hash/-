extends "res://tests/audited_held_item_uses_main_test.gd"

const SCROLL := 3002
const OFFER := 2532
const MERCHANT := 52
const PRICE := 5000
const HP_ARMOR := 271278 # 실렌의 마력, HP +1000
const HP_NECKLACE := 643 # 대장군의 목걸이, HP +100
const BUFF_KEY := "카운터 매직"
const MANUAL = preload("res://scripts/loot/native_manual_scrolls523.gd")
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
var placement := ""
var observations: Dictionary = {}
var completed := false
var play_map: Variant

class Arena extends PlayableField:
	func is_safe(_point: Vector2) -> bool: return false
	func line_clear(_from: Vector2, _to: Vector2) -> bool: return true

func run() -> void:
	check(STACK.profile({"source_item_class_id": SCROLL}).is_empty(), "an item ID without original identity provides no shield")
	if "--runtime" in OS.get_cmdline_user_args():
		root.size = Vector2i(2048, 919)
		if check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/") and not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH), "disposable original-pack save") \
				and check(SOURCE.identity().get("source_sha256") == SOURCE.SOURCE_SHA, "pinned original definitions"):
			await exercise_scroll()
			check(completed, "the original-pack scenario reached its final check")
	if is_instance_valid(world):
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("COUNTER_MAGIC_SCROLL523_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "merchant_placement":placement, "observations":observations}, "--runtime" in OS.get_cmdline_user_args(), "counter magic scroll on actual Main", "-- --runtime")))
	quit(0 if failures.is_empty() else 1)

func exercise_scroll() -> void:
	if not await start_main(): return
	world._clear_drops()
	world._clear_monsters()
	world.gold = 1000000
	var definition: Dictionary = world.source_item_definition(SCROLL)
	var native: Dictionary = definition.native_record
	var reference: String = str(native.name)
	var spec: Dictionary = STACK.profile(native).get("spec", {})
	if not check(spec.get("source_buff_class", {}).get("OnIconID") == 422 and spec.get("consume_effect_sprite_id") == 10701 \
			and spec.get("duration_seconds") == 16 and spec.get("consume_delay_ms") == 500, "exact original duration, cooldown and source artwork identifiers"):
		return
	for held_id: int in [100501, 227818, 329388]:
		var variant: Dictionary = world.source_item_definition(held_id).get("native_record", {})
		check(MANUAL.profile(variant, DROPS.item_definition(variant)).is_empty(), "the limited or infinite scroll #%d stays out of this rule" % held_id)
	if not await merchant_purchase(3): return
	reload_save()
	reference = ref_for(SCROLL)
	if not check(quantity(str(native.name)) == 3 and quantity(reference) == 3, "the bought stack and its receipt reload"): return
	var before: String = refuse_writes()
	var initial_rng: int = world.rng.state
	# The former forbidden cell of this scroll (ConsumeTerritoryClass 10301) is
	# covered by buff_forbidden_area_removed_main_test, on a loaded Land.
	if not await bag_use(reference): return
	check(quantity(reference) == 2 and ward().get("remaining") == 16, "the bag use arms the shield")
	var icon_ok: bool = _icon(reference, SCROLL)
	check(icon_ok, "Inventory_All displays the verified IconID 3122 and original texture bytes")
	observations["bag_use"] = {"count": quantity(reference), "duration": ward().get("remaining"), "icon_verified": icon_ok}
	if not refused_play_save(reference, before, 2): return
	check(quantity(reference) == 2 and ward().get("remaining") == 16 and world.rng.state == initial_rng, "one debit arms one original 16-second shield")
	before = FileAccess.get_sha256(world.save_path())
	if not await bag_use(reference): return
	check(quantity(reference) == 2 and world.item_use_cooldowns.get("m523:item:3002") == 0.5 \
			and FileAccess.get_sha256(world.save_path()) == before, "immediate repeat does not debit the next scroll")
	reload_save()
	check(quantity(reference) == 2 and ward().get("remaining") == 16, "inventory and unspent shield survive reloading")
	if not exercise_incoming(make_attacker()): return
	await flush_hit_save()
	reload_save()
	check(quantity(reference) == 2 and ward().is_empty(), "the saved block cannot be used again on reload")

	world._tick_item_buffs(0.5, false)
	hud._close_workspace()
	hud.quickslot_assignment_requested.emit(hud.quickslot_index(5), "item", reference)
	var quick: Control = hud.original_quickslot_control(5)
	if not check(is_instance_valid(quick), "an actual original quickslot is bound"): return
	touch(center(quick), true)
	touch(center(quick), false)
	await process_frame
	check(quantity(reference) == 1 and ward().get("remaining") == 16, "a visible quickslot tap uses another scroll")
	var target := make_attacker()
	var hp_at_block: int = world.hp
	seed_attack(target, "magic", true)
	target._resolve_attack(target.motion.sequence, "magic", target.life_id)
	var blocked_damage: int = hp_at_block - world.hp
	check(blocked_damage == 0 and ward().is_empty(), "default NPC projectile resolution spends the shield without the reference combat flag")
	seed_attack(target, "magic", true)
	target._resolve_attack(target.motion.sequence, "magic", target.life_id)
	check(world.hp < hp_at_block, "the next ordinary magic impact deals damage")
	observations["damage"] = {"blocked_hit": blocked_damage, "following_hit": hp_at_block - world.hp}
	var visuals: Dictionary = world.option_awakening.combat.visual_results
	observations["original_effect_status"] = {"cast": visuals.get("10701"), "shield": visuals.get("10702"), "pierce": visuals.get("18926")}
	await flush_hit_save()
	world._tick_item_buffs(0.5, false)
	if not await bag_use(reference): return
	check(quantity(reference) == 0 and ward().get("remaining") == 16, "last merchant unit can be used")
	world._tick_item_buffs(16.0, false)
	check(ward().is_empty(), "an untouched shield expires after sixteen seconds")
	completed = await exercise_physical()
	exercise_auto()

## A scroll and the learned skill of its BuffClass are one buff: while either is
## on, AUTO starts neither.
func exercise_auto() -> void:
	leave_arena()
	var skills = world.original_skills
	var slot: int = world.hud.quickslot_index(5)
	world.job_class = "마법사"
	world.level = 80
	world.inventory["마력의 돌"] = 10
	for pair: Array in [[SCROLL, "lmref_5c50edd01eb6541f"], [2952, "lm_ea8ce04ed942acae"], [2992, "lm_1ec7e7edbce9ac29"], [3022, "lmref_531b89e46aafd18c"]]:
		world.active_item_buffs.clear()
		world.active_skill_buffs.clear()
		if not check(INV.commit(world, [{"item_class_id": pair[0], "amount": 1, "bless_raw": 1, "enchant": 0}], {"kind":"qa_counter_magic_physical_supplier"}), "a scroll for AUTO"): return
		var reference: String = ref_for(pair[0])
		var held: int = quantity(reference)
		world.hud.quickslot_assignment_requested.emit(slot, "item", reference)
		world._on_quickslot_edit_requested("auto_on", slot, -1)
		skills.catalog.learned[pair[1]] = 1
		skills.catalog.revision += 1
		var record: Dictionary = skills.catalog.record_for(pair[1])
		var name: String = record.name
		world.mp = 1000
		check(skills.auto_wants(record), "AUTO casts %s when neither is on" % name)
		skills.apply_buff(skills.catalog.resolve(record))
		auto_items()
		check(world.active_skill_buffs.has(name) and quantity(reference) == held and world.active_item_buffs.is_empty(), "AUTO reads no scroll while %s is on" % name)
		skills.dispel_active_buff(name)
		auto_items()
		check(quantity(reference) == held - 1 and world.active_item_buffs.size() == 1, "AUTO reads the scroll of %s when neither is on" % name)
		check(not skills.auto_wants(record), "AUTO does not cast %s over its scroll" % name)
		# By hand the later one takes the place of the other, and nothing counts twice.
		if int(pair[0]) == SCROLL: continue
		var single: Array = stats()
		skills.apply_buff(skills.catalog.resolve(record))
		check(world.active_item_buffs.is_empty() and world.active_skill_buffs.has(name) and stats() == single, "%s cast over its scroll counts once: %s, %s" % [name, stats(), single])
		if not check(INV.commit(world, [{"item_class_id": pair[0], "amount": 1, "bless_raw": 1, "enchant": 0}], {"kind":"qa_counter_magic_physical_supplier"}), "one more scroll"): return
		world.item_use_cooldowns.clear()
		reference = ref_for(pair[0])
		held = quantity(reference)
		world._on_inventory_item_activated(reference)
		check(quantity(reference) == held - 1 and world.active_item_buffs.size() == 1 and not world.active_skill_buffs.has(name) and stats() == single, "the scroll read under %s counts once: %s, %s" % [name, stats(), single])
	check(world.hud.log_history.has("인챈트 스테이터스 효과가 끝났습니다 · 마법 주문서 (인챈트 스테이터스)(각인) 적용"), "the ended buff is told: %s" % [world.hud.log_history.slice(-4)])
	refused_write()
	old_save_with_both()
	old_save_times()

## A use whose write fails leaves the skill's buff and the potion.
func refused_write() -> void:
	var skills = world.original_skills
	var enchant: Dictionary = skills.catalog.resolve(skills.catalog.record_for("lmref_531b89e46aafd18c"))
	skills.apply_buff(enchant)
	var record: Dictionary = world.source_item_definition(3022).get("native_record", {})
	var spec: Dictionary = STACK.profile(record).get("spec", {})
	var bag: Dictionary = world.inventory.duplicate()
	bag[str(record.name)] = int(bag.get(str(record.name), 0)) + 1
	world.inventory = bag
	flush_play_save()
	check(DirAccess.make_dir_absolute(world.save_path() + ".tmp") == OK, "the disk refuses writes")
	USE._flat_buff(world, record, spec)
	check(DirAccess.remove_absolute(world.save_path() + ".tmp") == OK, "and takes them again")
	check(world.active_skill_buffs.has(enchant.name) and world.active_item_buffs.is_empty(), "a refused write leaves %s on: %s %s" % [enchant.name, world.active_skill_buffs.keys(), world.active_item_buffs.keys()])

## A save of an older version has both on, full HP and MP, and most of the
## maximum comes from worn things that load after the buffs.
func old_save_with_both() -> void:
	var skills = world.original_skills
	var enchant: Dictionary = skills.catalog.resolve(skills.catalog.record_for("lmref_531b89e46aafd18c"))
	world.active_item_buffs.clear()
	world.active_skill_buffs.clear()
	if not check(INV.commit(world, [{"item_class_id": 3022, "amount": 1, "bless_raw": 1, "enchant": 0}], {"kind":"qa_counter_magic_physical_supplier"}), "a scroll for the old save"): return
	for id: int in [HP_ARMOR, HP_NECKLACE]:
		if not check(INV.commit(world, [{"item_class_id": id, "amount": 1, "bless_raw": 1, "enchant": 0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}), "#%d for the old save" % id): return
		for uid: String in world.item_instances:
			if int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0)) == id: world._equip_or_acquire_item(world.item_instances[uid].record, false, uid); break
	world._invalidate_equipment_static()
	var bare: int = world._effective_max_hp()
	world.item_use_cooldowns.clear()
	world._on_inventory_item_activated(ref_for(3022))
	var both: Dictionary = world.active_item_buffs.duplicate(true)
	skills.apply_buff(enchant)
	for key: String in both: world.active_item_buffs[key] = both[key]
	world.hp = world._effective_max_hp()
	world.mp = world._effective_max_mp()
	var full: Array = [world.hp, world.mp]
	check(world.active_skill_buffs.has(enchant.name) and world.active_item_buffs.size() == 1, "both are on, as an older version left them")
	observations["old_save"] = {"worn":world.equipped_items.keys(), "max_hp":bare, "full":full}
	for again: int in 2:
		reload_save()
		check(world.active_item_buffs.keys() == both.keys() and not world.active_skill_buffs.has(enchant.name), "after load %d one is left: %s %s" % [again, world.active_item_buffs.keys(), world.active_skill_buffs.keys()])
		check([world.hp, world.mp] == full and full == [world._effective_max_hp(), world._effective_max_mp()], "and HP and MP are full: %s of %s" % [[world.hp, world.mp], full])

## Both on in an older save, of one priority: the one with more time left stays.
func old_save_times() -> void:
	var skills = world.original_skills
	var scroll: Dictionary = {}
	for pair: Array in [[3022, "lmref_531b89e46aafd18c"], [SCROLL, "lmref_5c50edd01eb6541f"]]:
		var record: Dictionary = skills.catalog.record_for(pair[1])
		if not check(INV.commit(world, [{"item_class_id": pair[0], "amount": 1, "bless_raw": 1, "enchant": 0}], {"kind":"qa_counter_magic_physical_supplier"}), "a scroll for the times"): return
		world.active_skill_buffs.clear()
		world.active_item_buffs.clear()
		world.item_use_cooldowns.clear()
		world._on_inventory_item_activated(ref_for(pair[0]))
		scroll = world.active_item_buffs.duplicate(true)
		check(scroll.size() == 1, "%s: its scroll is on" % record.name)
		for longer: String in ["skill", "scroll"]:
			world.active_item_buffs = scroll.duplicate(true)
			for key: String in scroll: world.active_item_buffs[key]["remaining"] = 5.0 if longer == "skill" else 12.0
			# As a version before the shared rule wrote it: no buff row named.
			world.active_skill_buffs = {record.name:{"skill_id":pair[1], "remaining":12.0 if longer == "skill" else 5.0, "skill_stats":{}}}
			world._request_play_save()
			reload_save()
			check(world.active_skill_buffs.has(record.name) == (longer == "skill") and world.active_item_buffs.is_empty() == (longer == "skill"), "%s: the %s with more time left stays: %s %s" % [record.name, longer, world.active_skill_buffs.keys(), world.active_item_buffs.keys()])

func stats() -> Array:
	return [world._effective_ac(), world._effective_attribute("STR"), world._effective_attribute("DEX"), world._effective_attribute("INT"), world._carrying_capacity()]

func auto_items() -> void:
	world.item_use_cooldowns.clear()
	world.auto_item_clock = 0.0
	world._run_auto_item_quickslots(0.3)

func exercise_incoming(target: TwilightMonster) -> bool:
	var catalog: RefCounted = world.patch523_npc_spells.catalog
	# The NPC registry adds SpellClass rows only when a verified actor is
	# admitted. The Linux fixture does not load the private field population.
	if not check(catalog._admit_original_actor(SOURCE.row("NpcClass", 1341)) \
			and catalog._admit_original_actor(SOURCE.row("NpcClass", 39294)), "admit the two original NPC spell graphs"):
		return false
	var regular: Dictionary = catalog.row("SpellClass", 100)
	var piercing: Dictionary = catalog.row("SpellClass", 18234)
	if not check(regular.get("IsPierceCounterMagic") == false and piercing.get("IsPierceCounterMagic") == true, "exact source spells cover both piercing flags: %s / %s" % [regular.get("ID"), piercing.get("ID")]):
		return false
	var hp_before: int = world.hp
	seed_attack(target, "magic", false)
	target._resolve_attack(target.motion.sequence, "magic", target.life_id)
	check(world.hp == hp_before and not ward().is_empty(), "an ordinary magic miss leaves the shield armed")
	seed_attack(target, "magic", true)
	world.resolve_patch523_npc_hit(target, 5, piercing)
	check(world.hp < hp_before and not ward().is_empty(), "an original piercing spell deals damage and leaves the charge")
	hp_before = world.hp
	seed_attack(target, "melee", true)
	target._resolve_attack(target.motion.sequence, "melee", target.life_id)
	check(world.hp < hp_before and not ward().is_empty(), "an ordinary melee hit leaves the spell shield armed")
	var armed: Dictionary = ward().duplicate(true)
	for person: bool in [false, true]:
		hp_before = world.hp
		if person: target.set_meta("is_player_combatant", true)
		seed_attack(target, "magic", true)
		world._on_player_hit(target, 5, "magic")
		check(world.hp == hp_before and ward().is_empty(), "magic without an original row is blocked too, a person's: %s" % person)
		world.active_item_buffs[BUFF_KEY] = armed.duplicate(true)
	target.remove_meta("is_player_combatant")
	hp_before = world.hp
	seed_attack(target, "magic", true)
	var landed: bool = world.resolve_patch523_npc_hit(target, 5, regular)
	check(not landed and world.hp == hp_before and ward().is_empty(), "one exact non-piercing magic impact is blocked")
	check(hud.log_history.has("카운터 매직: 마법 1회 무효화"), "block is reported when it happens")
	return true

func make_attacker() -> TwilightMonster:
	if not world.field_map is Arena: play_map = world.field_map
	world.field_map = Arena.new()
	var target: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"카운터 매직 검증", "hp":10000, "lv":1}, world.player, world, null)
	target.attack_power = 5
	target.global_position = world.player.global_position + Vector2(26, 0)
	target.set_physics_process(false)
	target.player_hit.connect(world._on_player_hit)
	return target

func exercise_physical() -> bool:
	leave_arena()
	if not check(INV.commit(world, [{"item_class_id": SCROLL, "amount": 2, "bless_raw": 1, "enchant": 0}], {"kind":"qa_counter_magic_physical_supplier"}), "existing original supplier issues a receipt"):
		return false
	var reference := ref_for(SCROLL)
	var uid: String = reference.get_slice("@@@", 1)
	var before: String = refuse_writes()
	if not await bag_use(reference): return false
	if not refused_play_save(reference, before, 1): return false
	check(quantity(reference) == 1 and STACK.proof(world, uid).get("used") == 1 and ward().get("remaining") == 16, "one receipt unit debits and arms the same shield")
	reload_save()
	# Loading rewrites a used stack as a plain stack of what is left (native_stack_compact).
	check(quantity(reference) == 1 and STACK.proof(world, uid).get("used") == 0 and STACK.proof(world, uid).get("remaining") == 1 and ward().get("remaining") == 16, "receipt usage and shield survive reload")
	USE.clear_on_death(world)
	check(ward().is_empty(), "the original buff is removed by the existing death owner")
	return true

## A used scroll is committed in memory and written by the next play save (user
## decision 2026-11-21). A failed play save leaves the file alone and loses
## nothing: the use stays, nothing is blocked, and the next save writes it.
func refuse_writes() -> String:
	flush_play_save()
	# The writer cannot create its temporary file, as on a full phone.
	check(DirAccess.make_dir_absolute(world.save_path() + ".tmp") == OK, "the disk refuses writes")
	return FileAccess.get_sha256(world.save_path())

func refused_play_save(reference: String, before: String, left: int) -> bool:
	check(quantity(reference) == left, "the use is in the bag at once: %d" % quantity(reference))
	flush_play_save()
	check(DirAccess.remove_absolute(world.save_path() + ".tmp") == OK, "the disk refused every write of the use")
	check(FileAccess.get_sha256(world.save_path()) == before, "the refused play save left the file alone")
	check(quantity(reference) == left and world.patch523_owner_state_problem.is_empty(), "nothing is lost or blocked by it")
	world._request_play_save()
	flush_play_save()
	return check(FileAccess.get_sha256(world.save_path()) != before, "the next play save writes the use")

func flush_play_save() -> void:
	world._tick_automatic_save(world.DEFERRED_SAVE_SECONDS + 1.0)
	if world.general_save_pending: world._commit_general_save()
	world._finish_background_save(true)

func reload_save() -> void:
	leave_arena()
	flush_play_save()
	world._load_game(true)
	world.field_population.set_process(false)
	world.player.set_physics_process(false)

## The flat attack arena is a fixture; the game's own frames, a save and a
## reload need the real map.
func leave_arena() -> void:
	if world.field_map is Arena: world.field_map = play_map

func flush_hit_save() -> void:
	leave_arena()
	await process_frame
	world._finish_background_save(true)

func ward() -> Dictionary:
	return world.active_item_buffs.get(BUFF_KEY, {})

func seed_attack(target: TwilightMonster, kind: String, should_hit: bool) -> void:
	var chance: float = world._monster_hit_chance(target, kind)
	var probe := RandomNumberGenerator.new()
	for seed_value: int in range(256):
		probe.seed = seed_value
		if (probe.randf() < chance) == should_hit:
			world.rng.seed = seed_value
			return
	check(false, "controlled hit chance has no seed for the requested outcome")

func merchant_purchase(amount: int) -> bool:
	var shop = world.source_shop
	var quote: Dictionary = shop.quote_merchant(OFFER, 1)
	if not check(quote.get("ok", false) and quote.get("npc_merchant_id") == MERCHANT \
			and quote.get("payment", {}).get("amount") == PRICE, "original merchant's funded offer #%d: %s" % [OFFER, quote.get("reason", "")]):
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
	return check(bought.get("ok", false) and world.gold == before - PRICE * amount and quantity(name) == amount and quantity(ref_for(SCROLL)) == amount,
		"NPC sells exact units into the bag in one purchase: " + str(observations.purchase))
