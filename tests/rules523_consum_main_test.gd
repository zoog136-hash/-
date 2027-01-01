extends SceneTree
## Consumables, items and shops that did nothing or not what their original
## 523 rows say, used from the bag on actual Main with the original pack. The
## expected numbers are the values of those rows (ItemBonus / BuffBonus /
## SpellClass / ItemClass, IDs beside each case).
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const FINAL_BLOW = preload("res://scripts/combat/original_block_final_blow.gd")
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const MAP_TELEPORT = preload("res://scripts/maps/current523_map_teleport.gd")
const COMPETITION = preload("res://scripts/dungeons/competition_dungeon523.gd")
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_CONSUM_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world, "기사"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			world._clear_monsters()
			# The character is bare: the monsters of an area it arrives in, with
			# their original attacks, would kill it before an item is used.
			world.max_hp = 1000000
			world.level = 95
			world.hp = 500
			pack_ran = true
			await cases()
		world.queue_free()
		for i: int in 4: await process_frame
	print("RULES523_CONSUM_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "original item uses on actual Main")))
	quit(0 if failures.is_empty() else 1)

## All parts, or only those named by `--cases=a,b`.
const CASES := ["weights", "oracle", "potion_blessing", "priorities", "reveals", "cure", "detections", "insights", "forms", "card_scroll_return", "weight_scroll_overlap", "blessed_teleport", "hideout", "old_save", "land_bound", "merchant", "arrivals", "medals", "saved_file", "lawful_scroll", "chapel_amulets", "gather_scroll", "summon_items", "laboratories"]
func cases() -> void:
	var only: PackedStringArray = []
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--cases="): only = argument.trim_prefix("--cases=").split(",")
	for name: String in CASES:
		if only.is_empty() or name in only: await call(name)

# --- shared -----------------------------------------------------------------

func item_name(id: int, bless: int = 1) -> String: return str(D.variant_item(D.definition_id(str(id)).get("native_record", {}), bless).get("name", ""))

func grant(id: int, amount: int = 2, bless: int = 1) -> String:
	var staged: Dictionary = INV.stage(world, [{"item_class_id":id, "amount":amount, "bless_raw":bless, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok", false), "#%d granted: %s" % [id, staged.get("error", "")]): return ""
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	return item_name(id, bless)

func held(id: int, bless: int = 1) -> int: return int(world.inventory.get(item_name(id, bless), 0))

func reference(name: String) -> String:
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") == name: return name + "@@@" + uid
	return name

## One bag use. The message shown.
func use(name: String) -> String:
	world.hud.message_label.text = ""
	world.item_use_cooldowns = {}
	world.portal_cooldown = 0.0
	await world._activate_travel_item(reference(name))
	for i: int in 3: await process_frame
	return world.hud.message_label.text

func buff_of(id: int) -> Dictionary:
	for value: Variant in world.active_item_buffs.values():
		if value is Dictionary and int(value.get("source_item_class_id", 0)) == id: return value
	return {}

## Uses #id once and checks one unit is paid and its buff runs `seconds`.
func use_buff(id: int, seconds: float, owned: bool = false) -> Dictionary:
	if not owned: grant(id)
	var before: int = held(id)
	var text: String = await use(item_name(id))
	var buff: Dictionary = buff_of(id)
	check(held(id) == before - 1 and is_equal_approx(float(buff.get("duration", 0)), seconds), "#%d runs %ss and is paid once: %d -> %d, %s, %s" % [id, seconds, before, held(id), buff.get("duration"), text])
	return buff

## A dead character refuses every later use without a word: say so here.
func alive(place: String) -> void: check(world.hp > 0 and not world.death_recovery.blocked(), "the character is alive: " + place)

## The saved field as a save file gives it back.
func reload_item_state() -> void:
	var state: Dictionary = world.consumable_service.export_state()
	state["source_original_item_uses"] = JSON.parse_string(JSON.stringify(state.get("source_original_item_uses", {})))
	world.consumable_service.import_state(state)

func clear_buffs() -> void:
	world.active_item_buffs = {}
	world._tick_item_buffs(0.0)
	world._invalidate_equipment_static()

func spawn(name: String = "검증 대상", hp: int = 2000000000) -> TwilightMonster:
	var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":name, "lv":1, "hp":hp, "atk":0, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
	actor.set_process(false)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + Vector2(60, 0)
	actor.home_position = actor.global_position
	return actor

## The mark every PvP reader checks on an AI user.
func rival() -> TwilightMonster:
	var user: TwilightMonster = spawn("검증 유저")
	user.set_meta("is_player_combatant", true)
	return user

## HP `target` loses to one landed 100,000 hit with the same random numbers.
func hit(target: TwilightMonster, state: int = 77) -> int:
	world.rng.seed = state
	var before: int = target.hp
	world._deal_successful_player_hit(target, 100000, false, "melee", false, false, {}, true)
	return before - target.hp

# --- 44: ItemClass.Weight ----------------------------------------------------

func weights() -> void:
	for id: int in [117284, 117294, 118143, 163724, 75184, 75194, 95624, 118992]:
		var before: int = world._inventory_weight_units()
		grant(id, 1)
		var points: float = float(world._inventory_weight_units() - before) / world.carried_weight.scale
		var raw: float = float(SOURCE.row("ItemClass", id).Weight) / 100.0
		evidence["weight %d" % id] = [points, raw]
		check(is_equal_approx(points, raw), "#%d weighs %s (original %s)" % [id, points, raw])

# --- 22: BuffClass 93534 -----------------------------------------------------

func oracle() -> void:
	clear_buffs()
	var user: TwilightMonster = rival()
	var monster: TwilightMonster = spawn()
	var plain: Array = [hit(user), hit(monster), world._pvp_stat("pvp_damage_reduction_pct"), world._pve_reduction_percent("melee", false)]
	var chance: float = final_blow_rate()
	await use_buff(352344, 1800.0)
	# A state of the random numbers without a final blow.
	var state: int = 77
	while hit(monster, state) != plain[1] and state < 177: state += 1
	var blessed: Array = [hit(user, state), hit(monster, state), world._pvp_stat("pvp_damage_reduction_pct"), world._pve_reduction_percent("melee", false)]
	evidence["oracle"] = [plain, blessed]
	check(absf(float(blessed[0]) / maxf(1.0, plain[0]) - 1.02) < 0.0005 and blessed[1] == plain[1], "PVP damage +2%% against users only: %s -> %s" % [plain, blessed])
	check(is_equal_approx(blessed[2] - plain[2], 2.0) and is_equal_approx(blessed[3], plain[3]), "PVP reduction +2%, against users only")
	# With 전투의 뿔피리 (BuffClass 93312, PVP 대미지 증가 +3%) each row counts once.
	world.active_item_buffs["전투의 뿔피리"] = {"remaining":600.0, "source_buff_class":SOURCE.row("BuffClass", 93312)}
	var both: Array = [hit(user, state), hit(monster, state)]
	check(absf(float(both[0]) / maxf(1.0, plain[0]) - 1.05) < 0.0005 and both[1] == plain[1], "with 전투의 뿔피리 +5%% against users only: %s -> %s" % [plain, both])
	world.active_item_buffs.erase("전투의 뿔피리")
	var with_oracle: float = final_blow_rate()
	evidence["final blow rate"] = [chance, with_oracle]
	check(is_zero_approx(chance) and absf(with_oracle - 0.03) < 0.006, "final blow chance +3%%: %s -> %s" % [chance, with_oracle])
	check(_last_blow == FINAL_BLOW.final_blow_damage(100000, FINAL_BLOW.final_blow_extra_scale(), 0, 3.0), "final blow amplification 3%%: %d" % _last_blow)
	monster.free()
	user.free()
	clear_buffs()

var _last_blow: int = 0
func final_blow_rate(count: int = 20000) -> float:
	var hits: int = 0
	for i: int in count:
		var result: Dictionary = world._original_final_blow(100000)
		if result.triggered:
			hits += 1
			_last_blow = int(result.damage)
	return float(hits) / count

# --- 23: ItemBlessBonus 563/573/583 (전설 +2%) --------------------------------

func potion_blessing() -> void:
	var name: String = grant(1127, 1, 2)
	var uid: String = ""
	for id: String in world.item_instances:
		if world.item_instances[id].get("name") == name and int(world.item_instances[id].record.get("source_bless_raw", 1)) == 2: uid = id
	if not check(not uid.is_empty(), "a blessed belt"): return
	var before: int = int(world._source_hp_potion_parameters(1000).heal_amount)
	var worn: Dictionary = world.item_instances[uid].record.duplicate()
	worn["instance_id"] = uid
	worn["name"] = name
	world.equipped_items["belt"] = worn
	world._invalidate_equipment_static()
	var heal: int = int(world._source_hp_potion_parameters(1000).heal_amount)
	evidence["blessed belt heal"] = [before, heal, world._potion_heal(1000)]
	check(heal == before + 20 and world._potion_heal(1000) == heal, "a blessed 전설 belt heals 2%% more on both potion paths: %s" % [evidence["blessed belt heal"]])
	world.equipped_items.erase("belt")
	world.active_item_buffs = {"검증":{"potion_heal_pct":7, "remaining":5.0}}
	check(world._potion_heal(1000) == int(world._source_hp_potion_parameters(1000).heal_amount), "a potion-heal buff counts on both potion paths")
	clear_buffs()

# --- 25: BuffGroupPriority ---------------------------------------------------

func priorities() -> void:
	for pair: Array in [[235, 380], [165503, 887]]: # group 27: 2 over 1, group 33: 3 over 2
		clear_buffs()
		grant(pair[0]); grant(pair[1])
		await use(item_name(pair[0]))
		var kept: int = held(pair[1])
		var text: String = await use(item_name(pair[1]))
		check(held(pair[1]) == kept and not buff_of(pair[0]).is_empty() and buff_of(pair[1]).is_empty() and text.contains("우선순위가 높은 버프가 이미 적용 중입니다"), "#%d stays and #%d is kept: %s" % [pair[0], pair[1], text])
		clear_buffs()
		await use(item_name(pair[1]))
		await use(item_name(pair[0]))
		check(buff_of(pair[1]).is_empty() and not buff_of(pair[0]).is_empty(), "the stronger #%d still replaces #%d" % [pair[0], pair[1]])
		var again: int = held(pair[0])
		grant(pair[0], 1)
		await use(item_name(pair[0]))
		check(held(pair[0]) == again, "the same #%d can be renewed" % pair[0])
	clear_buffs()

# --- 29, 30: BuffClass 63464, 52662, 77362 -----------------------------------

func reveals() -> void:
	var hidden: TwilightMonster = spawn()
	for case: Array in [[166704, 600.0], [111242, 1800.0], [270482, 900.0]]:
		clear_buffs()
		hidden.set_meta("source_doppel_name", "가짜")
		hidden.set_meta("source_original_name", "진짜")
		var name_before: String = world.equipment523_target_name(hidden)
		var speed: float = world._active_item_buff_percent("attack_speed")
		await use_buff(case[0], case[1])
		check(name_before == "가짜" and world.equipment523_target_name(hidden) == "진짜", "#%d sees through a doppelganger" % case[0])
		var sense: bool = case[0] != 166704
		hidden.set_meta("source_invisible", true)
		check(world.equipment523_can_detect(hidden) == sense, "#%d senses invisibility: %s" % [case[0], sense])
		hidden.set_meta("source_invisible", false)
		hidden.set_meta("source_camouflaged", true)
		check(world.equipment523_can_detect(hidden) == sense, "#%d reveals camouflage: %s" % [case[0], sense])
		hidden.set_meta("source_camouflaged", false)
		if not sense: check(is_equal_approx(world._active_item_buff_percent("attack_speed") - speed, 10.0) and int(buff_of(166704).get("run_sprite_stage", 0)) == 3, "#166704 keeps its stage 3 speed +10%")
		else:
			var kept: int = held(case[0])
			await use(item_name(case[0]))
			check(held(case[0]) == kept, "#%d is kept while its own group runs (CannotUseBuffGroup)" % case[0])
	hidden.free()
	clear_buffs()

# --- 32: ItemClass 248218 -> BuffClass 27 ------------------------------------

func cure() -> void:
	world.player.clear_poison()
	grant(248218)
	await use(item_name(248218))
	check(held(248218) == 2, "#248218 is kept without poison")
	world.player.apply_poison(30.0, 1.0, 1)
	await use(item_name(248218))
	check(not world.player.is_poisoned() and held(248218) == 1, "#248218 cures poison and is paid once")
	world.player.apply_poison(30.0, 1.0, 1)
	auto_slot(248218)
	check(not world.player.is_poisoned() and held(248218) == 0, "AUTO drinks #248218 when poisoned")
	world.player.clear_poison()

## AUTO with only #id in the first slot, once.
func auto_slot(id: int) -> void:
	var slots: Array = world.quickslots.duplicate(true)
	world.item_use_cooldowns = {}
	world.quickslots[0] = {"kind":"item", "id":item_name(id), "auto":true}
	world._manual_item_use_frame = -1
	world.auto_item_clock = 0.0
	world.hp = world._effective_max_hp() # else the HP potion goes first
	world._run_auto_item_quickslots(0.1)
	world.quickslots = slots

# --- 33: SpellClass 30931 / 37384 --------------------------------------------

func detections() -> void:
	var hidden: TwilightMonster = spawn()
	for case: Array in [[2972, 1], [128923, 1], [302471, 0]]:
		grant(case[0])
		var before: int = held(case[0])
		hidden.concealed523 = true
		var text: String = await use(item_name(case[0]))
		check(not hidden.concealed523 and held(case[0]) == before - case[1], "#%d reveals a hidden monster and pays %d: %s, %s" % [case[0], case[1], held(case[0]), text])
	hidden.free()

# --- 26, 58: BuffClass 59822 / 59832 / 59842 ---------------------------------

func insights() -> void:
	var user: TwilightMonster = rival()
	var monster: TwilightMonster = spawn()
	for id: int in [146562, 146572, 146582]: grant(id)
	await use(item_name(146572))
	check(held(146572) == 2, "part 2 needs part 1 (RequiredBuffClassID)")
	for index: int in 3:
		var id: int = [146562, 146572, 146582][index]
		await use(item_name(id))
		var levels: int = COMBAT.status_caster_level(world, 90, user) - 90
		check(held(id) == 1 and levels == index + 1 and COMBAT.status_caster_level(world, 90, monster) == 90, "part %d: PVP spell level +%d against users only: %d" % [index + 1, index + 1, levels])
		await use(item_name(id))
		check(held(id) == 1, "part %d is kept once held" % (index + 1))
	reload_item_state()
	check(COMBAT.status_caster_level(world, 90, user) == 93, "the stage is saved with the character")
	# The level reward itself (GrowthMotivation 143).
	var state: Dictionary = world.consumable_service.export_state()
	state.erase("source_original_item_uses")
	world.consumable_service.import_state(state)
	check(COMBAT.status_caster_level(world, 90, user) == 90, "no stage without the saved row")
	# A stage of an earlier save stays.
	var earlier: Dictionary = state.duplicate(true)
	earlier["source_original_item_uses"] = {"insight":3}
	world.consumable_service.import_state(earlier)
	check(COMBAT.status_caster_level(world, 90, user) == 93 and COMBAT.status_caster_level(world, 90, monster) == 90, "an earlier save's stage is kept, against users only")
	world.consumable_service.import_state(state)
	var claims: Dictionary = world.growth96.state.claims.duplicate(true)
	for reward_id: String in world.growth96.source.rewards:
		if int(world.growth96.source.rewards[reward_id].get("RewardClassID", 0)) == 146562: world.growth96.state.claims[reward_id] = claims.values()[0] if not claims.is_empty() else true
	var token: String = world.growth96.source.item_key(146562)
	world.inventory[token] = 1
	if world.growth96.proven_reward_amount(146562) > 0:
		var text: String = await use(token)
		check(not world.inventory.has(token) and COMBAT.status_caster_level(world, 90, user) == 91, "the claimed level reward works too: " + text)
	else: evidence["growth reward"] = "claim fixture refused"
	world.inventory.erase(token)
	world.growth96.state.claims = claims
	monster.free()
	user.free()

# --- 35: BuffClass 54412 and the other hero forms -----------------------------

func own_card(category: String, skip: int = 0) -> Dictionary:
	for card: Dictionary in world.catalog_db.get(category, []):
		if card.get("source_snapshot") != "patch523" or int(card.get("source_card_id", 0)) in [0, skip]: continue
		if not world.card_draw_fusion.owned.has(category): world.card_draw_fusion.owned[category] = {}
		world.card_draw_fusion.owned[category][world.CARD_DRAW_FUSION.card_id(card)] = true
		if world._patch523_card_available(category, world.BASE508.canonical(card)) and world._select_catalog_card(category, card): return world.equipped_catalog[category]
		world.card_draw_fusion.owned[category].erase(world.CARD_DRAW_FUSION.card_id(card))
	return {}

const FORM_RANGES: Dictionary = {124622:0, 138801:1, 155931:1, 189584:3, 221971:3, 221981:3, 289212:3, 289222:3}

func forms() -> void:
	clear_buffs()
	var card: Dictionary = own_card("변신", 11732)
	if not check(not card.is_empty(), "a worn 변신 card"): return
	var card_range: int = world.transform_range_limit.cap()
	var worn: Dictionary = card.duplicate(true)
	var expected: Dictionary = {
		124622:{"attack_speed":106, "cast_speed":15, "move_speed":2, "pvp_damage_reduction":2, "stun_resistance":3},
		138801:{"attack_speed":102, "cast_speed":15, "move_speed":2, "pvp_damage_reduction":1, "stun_resistance":3, "melee_damage":2},
		155931:{"attack_speed":102, "cast_speed":15, "move_speed":2, "melee_accuracy":1, "pvp_melee_damage":1, "source_item_melee_critical_pct":1},
		189584:{"attack_speed":102, "cast_speed":15, "move_speed":2, "melee_damage":3, "pvp_damage_reduction":1, "pvp_melee_damage":2},
		221971:{"attack_speed":109, "cast_speed":15, "move_speed":4, "melee_damage":3, "melee_accuracy":3, "pvp_damage_reduction":1},
		221981:{"attack_speed":9, "melee_damage":2, "melee_accuracy":2},
		289212:{"attack_speed":109, "cast_speed":15, "move_speed":4, "melee_damage":3, "melee_accuracy":3, "pvp_damage_reduction":1},
		289222:{"attack_speed":9, "melee_damage":2, "melee_accuracy":2}}
	for id: int in expected:
		var buff: Dictionary = await use_buff(id, 600.0)
		for key: String in expected[id]: check(is_equal_approx(float(buff.get(key, 0)), float(expected[id][key])), "#%d %s %s: %s" % [id, key, expected[id][key], buff.get(key)])
		check(world.active_item_buffs.size() == 1 and (world.equipped_catalog["변신"] as Dictionary).is_empty(), "#%d: one form, the worn card waits" % id)
		# BuffBonus MaxAttackRange of the scroll's own BuffClass.
		check(world.transform_range_limit.cap() == int(FORM_RANGES[id]), "#%d: weapon range limit %d cells: %d" % [id, FORM_RANGES[id], world.transform_range_limit.cap()])
	check(world.has_method("worn_transform_record") and int(world.worn_transform_record().get("source_card_id", 0)) == 22922, "the form shows the card of its PolymorphSetID")
	var bonus: int = world._catalog_critical_bonus("melee")
	clear_and_form(155931)
	await use(item_name(155931))
	check(world._catalog_critical_bonus("melee") == bonus + 1, "#155931 melee critical +1%")
	# A save made while the form runs.
	reload_item_state()
	for key: String in world.active_item_buffs: world.active_item_buffs[key]["remaining"] = 0.5
	world._tick_item_buffs(1.0)
	world._tick_item_buffs(1.0)
	check(world.active_item_buffs.is_empty() and world.equipped_catalog["변신"].get("source_card_id") == worn.source_card_id, "after the form the worn card returns")
	check(world.transform_range_limit.cap() == card_range, "with its own range limit: %d, %d" % [card_range, world.transform_range_limit.cap()])
	await use_buff(189584, 600.0)
	check(world._select_catalog_card("변신", card) and buff_of(189584).is_empty() and not (world.equipped_catalog["변신"] as Dictionary).is_empty(), "choosing a card ends the form")
	world._tick_item_buffs(1.0)
	check(world.equipped_catalog["변신"].get("source_card_id") == worn.source_card_id, "and it stays worn")

func clear_and_form(id: int) -> void:
	world.active_item_buffs = {}
	grant(id, 1)

# --- 36: a finished summon scroll returns the card worn before it -----------------

func scroll_card(category: String, id: int, skip: int) -> int:
	# The scroll's own path: pick a card in the 카드 선택 window and pay one scroll.
	var stack: String = ""
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") == item_name(id) and world.item_instances[uid].has(STACK.RECEIPT): stack = uid
	for card: Dictionary in world.catalog_db.get(category, []):
		if card.get("source_snapshot") != "patch523" or int(card.get("source_card_id", 0)) in [0, skip]: continue
		var key: String = world.CARD_DRAW_FUSION.card_id(card)
		var owned: bool = world.card_draw_fusion.owned[category].has(key)
		world.card_draw_fusion.owned[category][key] = true
		if world._confirm_primary_card_scroll(card, {"item_class_id":id, "name":item_name(id), "uid":stack, "save_path":world.save_path()}): return int(card.source_card_id)
		if not owned: world.card_draw_fusion.owned[category].erase(key)
	return 0

func worn_id(category: String) -> int: return int((world.equipped_catalog[category] as Dictionary).get("source_card_id", 0))

func card_scroll_return() -> void:
	clear_buffs()
	var SCROLL: Script = world.PRIMARY_CARD_SCROLL
	for case: Array in [["변신", 421], ["마법인형", 844], ["성물", 245768]]:
		var category: String = case[0]
		var before: Dictionary = own_card(category).duplicate(true)
		if not check(not before.is_empty() and not before.has(SCROLL.EXPIRES), "a worn %s card" % category): continue
		var id: int = before.source_card_id
		world.inventory.erase(item_name(case[1]))
		grant(case[1], 4)
		var other: int = scroll_card(category, case[1], id)
		if not check(other > 0 and worn_id(category) == other and held(case[1]) == 3, "%s: #%d wears another card" % [category, case[1]]): continue
		var now: int = int(Time.get_unix_time_from_system())
		world.equipped_catalog[category][SCROLL.EXPIRES] = now + 4
		world._expire_primary_card_scrolls()
		check(held(case[1]) == 3 and worn_id(category) == other and int(world.equipped_catalog[category][SCROLL.EXPIRES]) == now + 4, "%s: no scroll is read by itself before the end" % category)
		check(scroll_card(category, case[1], id) == other and held(case[1]) == 2 and int(world.equipped_catalog[category][SCROLL.EXPIRES]) >= now + 1799, "%s: a scroll read by hand before the end renews it" % category)
		world.equipped_catalog[category][SCROLL.EXPIRES] = now - 1
		var running: Dictionary = world.equipped_catalog[category].duplicate(true)
		world._expire_primary_card_scrolls()
		check(held(case[1]) == 2 and worn_id(category) == id and not world.equipped_catalog[category].has(SCROLL.EXPIRES), "%s: the end spends nothing and the card worn before returns" % category)
		check(SCROLL.expired_categories(world.equipped_catalog, now + 999999).is_empty(), "%s: it stays, without an end" % category)
		# The scroll ran out while the game was closed.
		world.equipped_catalog[category] = running.duplicate(true)
		if check(world._save_game(true) == OK, "%s: saved" % category):
			world._load_game(true)
			for i: int in 5: await process_frame
			check(worn_id(category) == id and not world.equipped_catalog[category].has(SCROLL.EXPIRES), "%s: after loading the card worn before is on: %d" % [category, worn_id(category)])
		var key: String = world.CARD_DRAW_FUSION.card_id(before)
		world.equipped_catalog[category] = running.duplicate(true)
		world.card_draw_fusion.owned[category].erase(key)
		world._expire_primary_card_scrolls()
		check(worn_id(category) == 0, "%s: a card no longer owned does not return" % category)
		world.card_draw_fusion.owned[category][key] = true
		check(scroll_card(category, case[1], id) == other, "%s: read with nothing worn" % category)
		world.equipped_catalog[category][SCROLL.EXPIRES] = now - 1
		world._expire_primary_card_scrolls()
		check(worn_id(category) == 0 and held(case[1]) == 1, "%s: nothing worn before, nothing after" % category)
	# A form over a scroll card whose time ends meanwhile.
	var first: int = int(own_card("변신").get("source_card_id", 0))
	if check(first > 0 and scroll_card("변신", 421, first) > 0, "a 변신 scroll over a worn card"):
		await use_buff(189584, 600.0)
		var state: Dictionary = world.consumable_service.original_item_uses
		check(state.has("paused_transform"), "the scroll card waits while the form runs")
		state["paused_transform"][SCROLL.EXPIRES] = int(Time.get_unix_time_from_system()) - 1
		for name: String in world.active_item_buffs: world.active_item_buffs[name]["remaining"] = 0.5
		world._tick_item_buffs(1.0)
		world._tick_item_buffs(1.0)
		check(worn_id("변신") == first, "after the form the card worn before the scroll returns")

func weight_scroll_overlap() -> void:
	clear_buffs()
	await use_buff(2992, 1800.0)
	grant(2992)
	var before: int = held(2992)
	for case: Array in [[6.0, 0], [4.0, 1]]:
		for key: String in world.active_item_buffs: world.active_item_buffs[key]["remaining"] = case[0]
		auto_slot(2992)
		check(before - held(2992) == case[1], "AUTO with %s s left reads %d #2992: %d" % [case[0], case[1], before - held(2992)])
	check(float(buff_of(2992).get("remaining", 0)) > 1700.0, "and the effect is renewed")
	clear_buffs()

# --- 74: DescData 188451 ------------------------------------------------------

func blessed_teleport() -> void:
	var travel: RefCounted = world.growth.travel
	check(not travel.enabled(), "without 에바 III")
	var remembered: Dictionary = travel.remember("검증 장소", int(travel.runtime.state.revision))
	check(remembered.get("ok", false), "a remembered place")
	var mark: Vector2 = world.player.global_position
	for id: int in [4391, 313]:
		var name: String = grant(id, 2, 2)
		world.player.global_position = world._random_walkable_position(mark, 200.0, 2000.0)
		var from: Vector2 = world.player.global_position
		await use(name)
		check(held(id, 2) == 2 and world.player.global_position == from, "blessed #%d opens the choice and spends nothing" % id)
		var source: Dictionary = {"kind":"scroll", "name":name}
		world.item_use_cooldowns = {}
		world.portal_cooldown = 0.0
		var result: Dictionary = travel.travel(0, source, str(world.active_map_id), int(travel.runtime.state.revision))
		check(result.get("ok", false) and world.player.global_position.is_equal_approx(mark) and held(id, 2) == 1, "blessed #%d lands on the remembered place and is paid: %s" % [id, result])
		grant(id, 2, 1)
		var plain: Dictionary = travel.quote(0, {"kind":"scroll", "name":item_name(id)}, str(world.active_map_id), int(travel.runtime.state.revision))
		check(not plain.get("ok", true), "the normal #%d still needs 에바 III" % id)
	world.hud.close_window() if world.hud.has_method("close_window") else null

# --- 77 -----------------------------------------------------------------------

func hideout() -> void:
	grant(762)
	var text: String = await use(item_name(762))
	check(held(762) == 2 and text.contains("아지트가 없습니다"), "#762 answers UIErrorTextData 661 and is kept: " + text)

# --- existing saves -------------------------------------------------------------

func old_save() -> void:
	var state: Dictionary = world.consumable_service.export_state()
	state.erase("source_original_item_uses")
	world.consumable_service.import_state(state)
	var next: Dictionary = world.consumable_service.export_state()
	check(not next.has("source_original_item_uses") and next.get("elixirs_used") == state.get("elixirs_used") and world._save_game(true) == OK, "an old save has no new field and is written back without one")
	world.consumable_service.import_state(state.merged({"source_original_item_uses":{"insight":99, "paused_transform":7}}))
	check(world.consumable_service.export_state().get("source_original_item_uses", {}) == {"insight":3}, "a damaged field is bounded")
	world.consumable_service.import_state(state)

# --- 28, 80: ValidLand, ActivateBuffByLand ---------------------------------------

func go(land: int, bounds: Array) -> bool:
	world.hp = world._effective_max_hp()
	world.portal_cooldown = 0.0
	var moved: Dictionary = await world.content523_enter_land_loading(land, bounds, world.MAP523_ARRIVAL_WAIVE + world.CURRENT523_ADEN_PLAY.WALK_IN_WAIVE + ["CompetitionDungeonLand", "PccheckLog"], {"gold":world.gold})
	for i: int in 5: await process_frame
	world._clear_monsters()
	world.patch523_npc_spells.clear()
	world.player.clear_status_effects()
	alive("Land %d" % land)
	return check(moved.ok and land_now() == land, "entered Land %d: %s" % [land, moved.reason])

func land_now() -> int: return int(world.orim_current_land().get("land_id", -1))

func arrival(land: int) -> Array:
	for category: int in [COMPETITION.WORLD, COMPETITION.MASTER]:
		for row: Dictionary in COMPETITION.entries(category):
			if int(row.arrival.get("land_id", -1)) == land: return row.arrival.get("bounds", [])
	for row: Dictionary in MAP_TELEPORT.destinations():
		if int(row.land_id) == land: return row.bounds
	return []

func home() -> void:
	var cell: Vector2i = preload("res://scripts/maps/current523_start_village.gd").cell()
	await go(4, [cell.x, cell.y, cell.x, cell.y])

func land_bound() -> void:
	clear_buffs()
	var stones: Dictionary = {175672:"pvp_ranged_damage", 175682:"pvp_melee_damage", 175692:"pvp_damage_reduction"}
	for id: int in [175672, 175682, 175692, 175702, 236622]:
		grant(id)
		var text: String = await use(item_name(id))
		check(held(id) == 2 and world.active_item_buffs.is_empty() and text.contains("사용할 수 없는 지역입니다"), "#%d is kept outside its Lands: %s" % [id, text])
	if await go(44544, [32650, 33008, 32660, 33020]):
		for id: int in stones:
			var before: float = world._pvp_stat(stones[id])
			await use_buff(id, 600.0, true)
			check(is_equal_approx(world._pvp_stat(stones[id]) - before, 1.0), "#%d %s +1" % [id, stones[id]])
		var experience: float = world._experience_multiplier()
		await use_buff(175702, 600.0, true)
		evidence["golem stone"] = [experience, world._experience_multiplier()]
		check(is_equal_approx(world._experience_multiplier() - experience, 0.1), "#175702 experience +10%%: %s" % [evidence["golem stone"]])
		world._tick_item_buffs(1.0)
		check(world.active_item_buffs.size() == 4, "all four run together inside")
		if await go(44624, [32778, 32762, 32782, 32766]):
			world._tick_item_buffs(1.0)
			check(world.active_item_buffs.size() == 4, "and stay in the other Lands of 잊혀진 섬")
	var basin: Array = arrival(48962)
	if check(basin.size() == 4, "알비노 분지 arrival") and await go(48962, basin):
		check(world.active_item_buffs.is_empty() or (world._tick_item_buffs(1.0) >= 0 and world.active_item_buffs.is_empty()), "the stones end on leaving 잊혀진 섬")
		# Territory 231872 is where the powder may be used.
		if await go(48962, [32700, 32860, 32760, 32920]):
			var beast: TwilightMonster = spawn("알비노 디어")
			beast.source_m_npc_id = 1
			beast.ai["aggressive"] = false
			beast._tick_ai(0.01)
			var calm: float = beast.aggro_remaining
			await use_buff(236622, 1800.0, true)
			beast._tick_ai(0.01)
			evidence["awakening powder"] = [calm, beast.aggro_remaining]
			check(is_zero_approx(calm) and beast.aggro_remaining > 0.0, "#236622 makes the monsters attack first: %s" % [evidence["awakening powder"]])
			var kept: int = held(236622)
			await use(item_name(236622))
			check(held(236622) == kept, "a second powder is kept while it runs (IgnoreUseItemDuringBuff)")
			await home()
			world._tick_item_buffs(1.0)
			var calm_again: TwilightMonster = spawn()
			calm_again.source_m_npc_id = 1
			calm_again.ai["aggressive"] = false
			calm_again._tick_ai(0.01)
			check(is_zero_approx(calm_again.aggro_remaining) and not buff_of(236622).is_empty(), "it runs on but does nothing in another Land (ActivateBuffByLand)")
			calm_again.free()
	clear_buffs()

# --- 76: EarthObjectAttribute 261 --------------------------------------------------

func merchant() -> void:
	var island: Array = arrival(51001)
	if not check(island.size() == 4, "기억의 섬 arrival") or not await go(51001, island): return
	world.inventory["명예 코인"] = 90000000
	var hidden: Dictionary = world.source_shop.catalog.record("MerchantGoods", 51991)
	check(int(hidden.get("ItemClassID", 0)) == 344221 and not world.source_shop.merchant_class_problem(hidden, {}).is_empty() and not world.source_shop.quote_merchant(51991, 1).get("ok", false), "벨크 does not list or sell 마리엘라의 축복, which does nothing here")
	check(str(world.source_shop.quote_merchant(51991, 1).get("reason", "")) == world.source_shop.RETIRED_ITEMS.REASON, "for that reason")
	# MerchantGoods -> ItemClass of the other goods that do nothing here.
	var useless: Dictionary = {3681:1128, 10563:1128, 17094:1128, 45432:1128, 3691:762, 10573:762, 17104:762, 45442:762, 19292:142772, 35832:223832, 10971:30551, 18124:133074}
	for goods: int in useless:
		var row: Dictionary = world.source_shop.catalog.record("MerchantGoods", goods)
		check(int(row.get("ItemClassID", 0)) == useless[goods] and int(row.get("DialogActionTypeID", 0)) == 1 and world.source_shop.merchant_class_problem(row, {}) == world.source_shop.RETIRED_ITEMS.REASON, "goods %d is off the shelf" % goods)
		check(str(world.source_shop.quote_merchant(goods, 1).get("reason", "")) == world.source_shop.RETIRED_ITEMS.REASON, "and is not sold: %d" % goods)
	for goods: int in [9771, 10061]:
		check(world.source_shop.merchant_class_problem(world.source_shop.catalog.record("MerchantGoods", goods), {}).is_empty(), "the merchant still buys %d back" % goods)
	for goods: int in [52001, 52061]:
		var quote: Dictionary = world.source_shop.quote_merchant(goods, 1)
		check(quote.get("ok", false), "벨크 sells %d: %s" % [goods, quote.get("reason", "")])
	clear_buffs()
	var experience: float = world._experience_multiplier()
	await use_buff(344681, 1800.0)
	check(is_equal_approx(world._experience_multiplier() - experience, 0.1), "벨크's #344681 gives experience +10%")
	clear_buffs()

# --- 34 -----------------------------------------------------------------------------

func arrivals() -> void:
	for case: Array in [[166714, 47223, 1], [328898, 49242, 0], [328598, 49242, 1]]:
		await home()
		world.level = 95
		world.hp = world._effective_max_hp()
		grant(case[0])
		var before: int = held(case[0])
		var text: String = await use(item_name(case[0]))
		check(land_now() == case[1] and before - held(case[0]) == case[2], "#%d arrives in Land %d: %d, paid %d, %s" % [case[0], case[1], land_now(), before - held(case[0]), text])

# --- 50: GrowthMotivationReward 영웅/전설/신화의 증표 ---------------------------------

func medals() -> void:
	var growth: Object = world.growth96
	var kept: Dictionary = growth.state.duplicate(true)
	world.level = 96
	for id: int in [95954, 123383, 146432, 245738, 328274]:
		var point: String = ""
		for candidate: String in growth.source.by_point:
			if growth.payable_rewards(candidate).any(func(rid: String) -> bool: return int(growth.source.rewards[rid].RewardClassID) == id): point = candidate; break
		if not check(not point.is_empty(), "#%d is a level reward" % id): continue
		growth.state = growth.fresh()
		var amount: int = 0
		for rid: String in growth.payable_rewards(point):
			if int(growth.source.rewards[rid].RewardClassID) == id: amount += int(growth.source.rewards[rid].Amount)
		var before: int = held(id)
		var result: Dictionary = growth.execute("claim", point, int(growth.state.revision))
		world.item_book523._index_bag()
		var counted: int = 0
		for entry: Dictionary in world.item_book523._bag.get(id, []): counted += int(entry.amount)
		check(result.ok and held(id) == before + amount and counted == held(id) and not world.inventory.has(growth.source.item_key(id)), "#%d is claimed as the original item the collections count: %d, %d, %s" % [id, held(id), counted, result.message])
		# An older save kept it under the growth key.
		world.inventory[growth.source.item_key(id)] = amount
		growth.deliver_held_medals() if growth.has_method("deliver_held_medals") else null
		check(held(id) == before + amount * 2 and not world.inventory.has(growth.source.item_key(id)), "#%d held under the old key becomes the original item" % id)
	growth.state = kept
	world.level = 95

## A real save file written while a form runs and with medals still under the
## old key: both survive two loads, the medals become the original item once.
func saved_file() -> void:
	clear_buffs()
	var growth: Object = world.growth96
	var kept: Dictionary = growth.state.duplicate(true)
	var key: String = growth.source.item_key(95954)
	var card: Dictionary = own_card("변신", 11732)
	if not check(not card.is_empty(), "a worn 변신 card to save"): return
	var worn: int = int(card.source_card_id)
	growth.state = growth.fresh()
	var owed: int = 0
	for rid: String in growth.source.rewards:
		var reward: Dictionary = growth.source.rewards[rid]
		if int(reward.RewardClassID) != 95954 or not growth.payable_rewards(str(reward.point_id)).has(rid): continue
		growth.state.claims[rid] = {"point_id":str(reward.point_id), "version":int(reward.version), "item_id":95954, "amount":int(reward.Amount)}
		growth.state.point_versions[str(reward.point_id)] = int(reward.version)
		owed += int(reward.Amount)
	world.inventory[key] = owed
	var before: int = held(95954)
	await use_buff(124622, 600.0)
	var speed: float = world._effective_attack_speed_bonus_percent()
	check(owed > 0 and world._save_game(true) == OK, "saved with %d old medals and a running form" % owed)
	for turn: int in 2:
		world._load_game(true)
		for i: int in 5: await process_frame
		check(held(95954) == before + owed and not world.inventory.has(key), "load %d: the old medals are the original item once: %d" % [turn, held(95954)])
		check(not buff_of(124622).is_empty() and (world.equipped_catalog["변신"] as Dictionary).is_empty() and is_equal_approx(world._effective_attack_speed_bonus_percent(), speed), "load %d: the form still runs with its speed" % turn)
		world._save_game(true)
	clear_buffs()
	check(int(world.equipped_catalog["변신"].get("source_card_id", 0)) == worn, "the waiting card returns after a load")
	world.growth96.state = kept

# --- 43: SelectReward 181012, NagvasArtifact -------------------------------------------

## get_meta() with a null default still prints an error when it is missing.
func reward_choice() -> Variant:
	return world.hud.get_meta("patch523_reward_choice") if world.hud.has_meta("patch523_reward_choice") else null

## 라우풀 회복 주문서: ChangeAlignment +20,000, never above the limit.
func lawful_scroll() -> void:
	const SCROLL := 262498
	var state: Object = world.ai_users.state
	var kept: int = state.alignment("player")
	grant(SCROLL, 4)
	state.set_alignment("player", -30000)
	world._update_hud()
	var ac: int = world._effective_ac()
	var stage: int = world.alignment_buff.stage()
	var text: String = await use(item_name(SCROLL))
	check(held(SCROLL) == 3 and state.alignment("player") == -10000, "one scroll: -30,000 -> %d: %s" % [state.alignment("player"), text])
	check(world.alignment_buff.stage() != stage and world._effective_ac() != ac, "the stage and its AC follow at once: stage %d -> %d, AC %d -> %d" % [stage, world.alignment_buff.stage(), ac, world._effective_ac()])
	state.set_alignment("player", 30000)
	text = await use(item_name(SCROLL))
	check(held(SCROLL) == 2 and state.alignment("player") == 32767, "up to the limit: %d" % state.alignment("player"))
	text = await use(item_name(SCROLL))
	check(held(SCROLL) == 2 and text.contains("최대"), "kept at the limit: " + text)
	state.set_alignment("player", 100)
	await use(item_name(SCROLL))
	check(world._save_game(true) == OK, "the bag and the alignment are saved")
	world._load_game(true)
	world.field_population.set_process(false)
	await QA.wait_for_aden_source(self, world)
	check(held(SCROLL) == 1 and world.ai_users.state.alignment("player") == 20100, "and load together: %d, %d" % [held(SCROLL), world.ai_users.state.alignment("player")])
	world.ai_users.state.set_alignment("player", kept)

## 지배의 탑 지배 주문서: Territories 170813 of Land 47223, for the reader and the AI users.
func gather_scroll() -> void:
	const SCROLL := 160223
	grant(SCROLL)
	await home()
	var text: String = await use(item_name(SCROLL))
	check(held(SCROLL) == 2 and text.contains("사용할 수 없는 지역입니다"), "the scroll is kept outside 지배의 탑 정상: " + text)
	world.level = 90
	if not await go(47223, [32621, 32853, 32650, 32880]): return
	var altar: Dictionary = SOURCE.row("Territories", 170813)
	var inside: Callable = func(at: Vector2) -> bool:
		var cell: Vector2i = world.field_map.world_to_cell(at) + world.field_map.coordinates.origin
		return cell.x >= altar.StartX and cell.x <= altar.EndX and cell.y >= altar.StartY and cell.y <= altar.EndY
	check(not inside.call(world.player.global_position), "the player starts away from the altar")
	var users: Array = []
	for id: String in world.ai_users.state.state.roster.keys().slice(0, 3):
		var actor: Variant = world.ai_users.actors[id] if is_instance_valid(world.ai_users.actors.get(id)) else world.ai_users.spawn_member(id, world.player.global_position, world.player.global_position + Vector2(80, 0))
		if is_instance_valid(actor): users.append(actor)
	check(users.size() == 3, "three AI users stand on the floor")
	world.player.hold_remaining = 3.0
	text = await use(item_name(SCROLL))
	check(held(SCROLL) == 2 and not inside.call(world.player.global_position), "held, nobody moves: " + text)
	world.player.hold_remaining = 0.0
	text = await use(item_name(SCROLL))
	check(held(SCROLL) == 1 and inside.call(world.player.global_position) and world._is_walkable_world(world.player.global_position), "one scroll moves the player to the altar: %s, %s" % [text, world._aden_play_controller().current_source_land()])
	check(users.all(func(actor: Node) -> bool: return is_instance_valid(actor) and inside.call(actor.global_position)), "and every AI user: %s" % [users.map(func(actor: Node) -> Vector2: return actor.global_position)])
	check(land_now() == 47223, "in the same Land")

func chapel_amulets() -> void:
	var service: Node = world.consumable_service
	var box: String = grant(215222)
	await home()
	await use(box)
	check(held(215222) == 2 and reward_choice() == null, "the box is kept outside its area")
	if not await go(48472, [33611, 32766, 33677, 32859]): return
	var amulets: Array[int] = [215232, 215242, 215252, 215262, 215272]
	await use(box)
	var dialog: Variant = reward_choice()
	if not check(is_instance_valid(dialog) and held(215222) == 2, "the choice opens and spends nothing"): return
	var pending: Dictionary = dialog.pending
	check(pending.choices.map(func(row: Dictionary) -> int: return int(row.item_class_id)).all(func(id: int) -> bool: return id in amulets) and pending.choices.size() == 5, "five amulets")
	var picked: Dictionary = pending.choices[0]
	dialog.free()
	world.hud.remove_meta("patch523_reward_choice")
	var result: Dictionary = service.claim_owned_original_selection(pending.original_item, pending.ownership_request, int(picked.source_entity_id))
	var id: int = int(picked.item_class_id)
	check(result.get("ok", false) and held(215222) == 1 and held(id) == 1, "the chosen amulet #%d is given for one box: %s" % [id, result.get("message", result.get("reason", ""))])
	check(not service.claim_owned_original_selection(pending.original_item, pending.ownership_request, int(picked.source_entity_id)).get("ok", true) and held(215222) == 1, "the same request cannot pay twice")
	var text: String = await use(item_name(id))
	var artifact: int = 0
	for row: Dictionary in D.definition_id(str(id)).item_bonus:
		if row.bonus_type.Name == "ActivateNagvasArtifact": artifact = int(row.bonus.BonusApplicationTargetID)
	var room: Dictionary = SOURCE.row("Territories", int(SOURCE.row("NagvasArtifact", artifact).TeleportTerritoriesID))
	var spot: Dictionary = world._aden_play_controller().current_source_land()
	var cell: Array = spot.get("cell", [0, 0])
	check(int(spot.get("land_id", -1)) == int(room.LandID) and cell[0] >= room.StartX and cell[0] <= room.EndX and cell[1] >= room.StartY and cell[1] <= room.EndY and held(id) == 1, "#%d moves to its artifact's room %s and is kept: %s, %s" % [id, room.ID, spot, text])
	check(float(world.item_use_cooldowns.get("m523:item:%d" % id, 0.0)) == 5.0, "NagvasArtifactUseCoolTime 5 s")

# --- 37: 신념의 소환 막대, 과거의 말하는 섬 소환석과 시간 충전석 ------------------------

const SUMMONED := preload("res://scripts/dungeons/summoned_boss523.gd")
const USES := preload("res://scripts/loot/original_item_uses523.gd")
func stack_of(id: int) -> String:
	for uid: String in world.item_instances:
		if world.item_instances[uid].get("name") == item_name(id): return uid
	return ""

## The boss standing in its slot, or null after a minute.
func called(npc: int) -> TwilightMonster:
	var until: int = Time.get_ticks_msec() + 60000
	var population: Node = world.field_population
	population.set_process(true)
	while Time.get_ticks_msec() < until:
		var slot: Dictionary = SUMMONED._slot(population, npc)
		if is_instance_valid(slot.get("monster")) and not slot.monster.dead: break
		if slot.has("patch523_spawn_hold"): evidence["hold %d" % npc] = slot.patch523_spawn_hold; break
		world.hp = world._effective_max_hp()
		await process_frame
	population.set_process(false)
	var found: Variant = SUMMONED._slot(population, npc).get("monster")
	return found if is_instance_valid(found) else null

func summon_items() -> void:
	var population: Node = world.field_population
	# [item, boss, Land, level, area, inside, outside]
	for case: Array in [[182531, 71674, 47914, 88, [32722, 32857, 32757, 32870]], [198114, 74754, 48274, 90, [32715, 32781, 32881, 32947]], [290082, 92632, 49362, 75, [32476, 32989, 32559, 33071]], [290092, 92652, 49362, 85, [32648, 33103, 32733, 33194]]]:
		var id: int = case[0]
		var npc: int = case[1]
		var box: Array = case[4]
		var row: Dictionary = SOURCE.row("NpcClass", npc)
		grant(id)
		await home()
		var text: String = await use(item_name(id))
		check(held(id) == 2 and text.contains("사용할 수 없는 지역입니다"), "#%d is kept outside its area: %s" % [id, text])
		if not await go(case[2], box): continue
		# A refused payment calls nobody; a save that holds the payment holds the boss.
		var uid: String = stack_of(id)
		var kept: Dictionary = {"id":id, "name":item_name(id), "uid":"no such stack", "record":world.item_instances[uid].record, "rule":USES.profile_id(id)}
		check(not USES._use_summon(world, kept).get("ok", true) and held(id) == 2 and not SUMMONED.alive(population, npc) and SUMMONED._slot(population, npc).get("remaining") == INF, "#%d: a refused payment calls no boss" % id)
		text = await use(item_name(id))
		if not check(held(id) == 1 and SUMMONED.alive(population, npc), "#%d is paid and calls its boss: %s" % [id, text]): continue
		check(world._save_game(true) == OK, "saved")
		var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
		check(JSON.stringify(file).contains("m523:boss:%d" % npc) and int(file.get("inventory", {}).get(item_name(id), 0)) == 1, "#%d: one save holds the payment and the boss" % id)
		var boss: TwilightMonster = await called(npc)
		if not check(boss != null, "%d stands: %s" % [npc, evidence.get("hold %d" % npc, "")]): continue
		var cell: Vector2i = world.field_map.world_to_cell(boss.global_position) + world.field_map.coordinates.origin
		evidence["summoned %d" % id] = [boss.monster_name, boss.monster_level, boss.max_hp, boss.exp_reward, boss.drop_items.size(), [cell.x, cell.y]]
		check(boss.source_m_npc_id == npc and boss.monster_level == case[3] and boss.source_523_base_max_hp == int(row.HP) and boss.hp == boss.max_hp and boss.shows_boss_marker() and is_instance_valid(boss.source_m_view), "#%d: its own numbers, level %d, body and boss mark: %s" % [id, case[3], evidence["summoned %d" % id]])
		check(cell.x >= box[0] and cell.x <= box[2] and cell.y >= box[1] and cell.y <= box[3], "#%d: inside the area: %s" % [id, cell])
		check(boss.loot_source_identity.get("current_source_admitted") == true and not SOURCE.related("NpcItemDropView", "NpcClassID", npc).is_empty(), "#%d: with its original drops" % id)
		text = await use(item_name(id))
		check(held(id) == 1 and text.contains("이미 소환된 보스"), "#%d: one at a time: %s" % [id, text])
		# Hurt, left behind, saved and met again; then beaten: it does not return.
		boss.hp = 1000
		await home()
		population.import_state(JSON.parse_string(JSON.stringify(population.export_state())))
		if not await go(case[2], box): continue
		boss = await called(npc)
		if not check(boss != null and boss.hp == 1000, "#%d: the same boss after leaving and a save: %s" % [id, boss.hp if boss != null else -1]): continue
		# An AI user has the last blow: the drops are the player's who paid the item.
		var earned: Array = [world.level, world.experience]
		world.ground_loot.records.clear()
		boss.set_meta("ai_user_killing_blow", "nobody")
		boss.take_damage(1000000, false, "ai_user")
		check(boss.dead and not SUMMONED.alive(population, npc), "#%d: beaten" % id)
		evidence["drops %d" % id] = world.ground_loot.records.size()
		check([world.level, world.experience] != earned and not world.ground_loot.records.is_empty() and not boss.has_meta("ai_user_killing_blow"), "#%d: the kill and its %d drops are the player's" % [id, world.ground_loot.records.size()])
		for i: int in 5: await process_frame
		check(float(SUMMONED._slot(population, npc).remaining) == INF, "#%d: and stays away" % id)
		# The second one leaves when its six hours are over.
		text = await use(item_name(id))
		var again: TwilightMonster = await called(npc)
		if not check(held(id) == 0 and again != null and again.hp == again.max_hp, "#%d: the next item brings a new one: %s" % [id, text]): continue
		var state: Dictionary = SUMMONED._state(population, npc)
		check(absf(float(state.until) - Time.get_unix_time_from_system() - 21600.0) < 120.0, "#%d: for 6 hours" % id)
		state["until"] = Time.get_unix_time_from_system() - 1.0
		population.summoned_until = state.until
		population.wake_clock = 0.0
		population._process_step(0.1)
		for i: int in 3: await process_frame
		check(not is_instance_valid(again) and population.summoned_until == 0.0 and not SUMMONED.alive(population, npc), "#%d: then it is gone" % id)
	grant(290202)
	var play: Object = world.dungeon_play
	var now: int = int(Time.get_unix_time_from_system())
	var before: int = int(play.pool(32102, now).bonus)
	var text: String = await use(item_name(290202))
	check(held(290202) == 1 and int(play.pool(32102, now).bonus) - before == 3600, "#290202 adds an hour to 과거의 말하는 섬: %d, %s" % [int(play.pool(32102, now).bonus) - before, text])
	for i: int in 8:
		grant(290202, 1)
		await use(item_name(290202))
	check(int(play.pool(32102, now).bonus) == 28800, "at most 8 hours: %d" % int(play.pool(32102, now).bonus))
	var kept: int = held(290202)
	text = await use(item_name(290202))
	check(held(290202) == kept, "a stone over the limit is kept: %s" % text)

# --- 87: 암흑룡의 실험실, 상급 실험실 ------------------------------------------------

const LAB := preload("res://scripts/dungeons/albino_lab523.gd")
## The live monsters of the room by NpcClass, once `ready` accepts them or after a
## minute.
func in_room(ready: Callable) -> Dictionary:
	var population: Node = world.field_population
	var until: int = Time.get_ticks_msec() + 60000
	var found: Dictionary = {}
	population.set_process(true)
	while Time.get_ticks_msec() < until:
		await process_frame
		world.hp = world._effective_max_hp()
		found = {}
		for slot: Dictionary in population.slots:
			if is_instance_valid(slot.monster) and not slot.monster.dead: found[slot.monster.source_m_npc_id] = slot.monster
			if slot.has("patch523_spawn_hold"): evidence["lab hold %s" % slot.region.source_m_key] = slot.patch523_spawn_hold
		if ready.call(found): break
	population.set_process(false)
	return found

func laboratories() -> void:
	world.level = 95
	for case: Array in [[236652, 48942], [236662, 48952]]:
		var land: int = case[1]
		var dragons: Array = LAB.DRAGONS[land]
		grant(case[0])
		for visit: int in 2:
			await home()
			world.hp = world._effective_max_hp()
			var text: String = await use(item_name(case[0]))
			if not check(land_now() == land and held(case[0]) == 1 - visit, "#%d leads into Land %d and is paid: %s" % [case[0], land, text]): break
			var room: Dictionary = await in_room(func(found: Dictionary) -> bool: return found.size() >= 3)
			var standing: Array = room.keys()
			standing.sort()
			if not check(standing == dragons, "Land %d, visit %d: the three 암흑룡 and nobody else: %s %s" % [land, visit + 1, standing, evidence]): break
			check(room.values().all(func(monster: TwilightMonster) -> bool: return monster.monster_level == 88 and monster.source_523_base_max_hp == int(SOURCE.row("NpcClass", monster.source_m_npc_id).HP) and monster.hp == monster.max_hp and is_instance_valid(monster.source_m_view)), "level 88, full HP, their own bodies")
			check(not world.ai_users.hunting_field(), "no AI user hunts here")
			for index: int in 2: room[dragons[index]].take_damage(1000000)
			var left: Dictionary = await in_room(func(found: Dictionary) -> bool: return found.size() == 1)
			for i: int in 60: await process_frame
			if visit == 0:
				check(world.field_population.slots.all(func(slot: Dictionary) -> bool: return (str(slot.region.mode) == "boss") == (int(slot.region.lab_stage) == LAB.FINAL)), "only the last bosses are kept as bosses")
				# Hurt and left: two dragons are beaten, the third has 10 HP.
				left[dragons[2]].hp = 10
				await home()
				world.field_population.import_state(JSON.parse_string(JSON.stringify(world.field_population.export_state())))
				grant(case[0], 1)
				await use(item_name(case[0]))
				room = await in_room(func(found: Dictionary) -> bool: return found.size() >= 3)
				check(room.size() == 3 and room.values().all(func(monster: TwilightMonster) -> bool: return monster.hp == monster.max_hp), "a fight left behind starts anew with full HP: %s" % [room.values().map(func(monster: TwilightMonster) -> int: return monster.hp)])
				for index: int in 2: room[dragons[index]].take_damage(1000000)
				left = await in_room(func(found: Dictionary) -> bool: return found.size() == 1)
			check(left.keys() == [dragons[2]], "two beaten: they stay away and no boss comes yet: %s" % [left.keys()])
			if visit == 0:
				room[dragons[2]].take_damage(1000000)
				var last: Dictionary = await in_room(func(found: Dictionary) -> bool: return found.keys().any(func(npc: int) -> bool: return npc in LAB.FINALS[land]))
				if not check(last.size() == 1 and last.keys()[0] in LAB.FINALS[land], "the third brings one of the three bosses: %s" % [last.keys()]): break
				# The last boss, hurt and left as well.
				last.values()[0].hp = 10
				await home()
				var kept: Array = world.field_population.export_state().bosses.keys().filter(func(key: String) -> bool: return LAB.FINALS[land].any(func(npc: int) -> bool: return key.ends_with(":m523:boss:%d" % npc)))
				evidence["lab left %d" % land] = kept
				grant(case[0], 1)
				await use(item_name(case[0]))
				room = await in_room(func(found: Dictionary) -> bool: return found.size() >= 3)
				for npc: int in room: room[npc].take_damage(1000000)
				last = await in_room(func(found: Dictionary) -> bool: return found.keys().any(func(npc: int) -> bool: return npc in LAB.FINALS[land]))
				if not check(last.size() == 1 and last.keys()[0] in LAB.FINALS[land], "the last boss comes alone again: %s" % [last.keys()]): break
				var boss: TwilightMonster = last.values()[0]
				if not check(boss.hp == boss.max_hp, "the last boss too comes with full HP: %d of %d" % [boss.hp, boss.max_hp]): break
				evidence["lab %d" % land] = [boss.monster_name, boss.monster_level, boss.max_hp, boss.exp_reward]
				check(boss.monster_level == 90 and boss.source_523_base_max_hp == int(SOURCE.row("NpcClass", boss.source_m_npc_id).HP) and boss.shows_boss_marker() and boss.loot_source_identity.get("current_source_admitted") == true, "level 90 with its HP, mark and drops: %s" % [evidence["lab %d" % land]])
				boss.take_damage(1000000)
				world.field_population.set_process(true)
				for i: int in 240: await process_frame
				world.field_population.set_process(false)
				check(world.field_population.slots.all(func(slot: Dictionary) -> bool: return not is_instance_valid(slot.monster) or slot.monster.dead), "then the room is empty")
	await home()
	check(land_now() == 4, "a return scroll or a teleport leads out")
