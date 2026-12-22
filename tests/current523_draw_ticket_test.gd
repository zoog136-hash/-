extends SceneTree
## Original draw tickets (ItemCategory LinMarketProduct) are owned as physical
## stacks and redeemed by the owned-ticket service from their MarketPurchase ->
## MarketProduct -> GotChaClassID pools. Without the pinned 523 tables only the
## routing rules run. With TWILIGHT_PATCH523_CONTENT and --runtime-ids=<IDs or file>,
## the whole model is built and each listed ticket is granted, drawn and saved
## in actual Main (--runtime-sample=<n> limits how many).
const TICKETS = preload("res://scripts/shop/source523_inventory_tickets.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const QA = preload("res://tests/qa_class_selection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition: failures.append(label)

func argument(prefix: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with(prefix): return value.trim_prefix(prefix)
	return ""

## The IDs of a list argument: a file with one ID per line, or "1,2,3".
func listed_ids(prefix: String) -> PackedStringArray:
	var value: String = argument(prefix)
	return FileAccess.get_file_as_string(value).split("\n", false) if FileAccess.file_exists(value) else value.split(",", false)

func _initialize() -> void: call_deferred("run")

func rules() -> void:
	var native: Dictionary = {"source_m_native_item":true,"source_snapshot":"patch523","source_category_name":"LinMarketProduct","source_item_class_id":122784}
	check(TICKETS.claims(native), "every original draw ticket item is answered by the owned-ticket service")
	check(TICKETS.claims({"source_item_class_id":166744}), "the six first-model tickets stay claimed")
	var other: Dictionary = native.duplicate(); other.source_category_name = "LuckyBag"
	check(not TICKETS.claims(other) and not TICKETS.claims({"source_item_class_id":122784}), "other categories and non-original records are not claimed")
	check(STACK.draw_ticket_profile({"source_category_name":"LinMarketProduct"}).is_empty(), "a ticket profile needs the exact current original record")
	check(TICKETS.SPELL_DECK == 41 and TICKETS.SKILL_BOOKS != "" and not TICKETS.SKILL_BOOKS in ["변신","마법인형","성물"], "skill card pools have their own reward kind")

## Card draws open the original draw window (BM_Gacha, 2026-12-08), which holds
## only a guard node on the HUD; skill card draws keep the paged reveal stage.
func close_reveal(world: Node) -> bool:
	for step: int in 20:
		if not world.hud.is_card_reveal_busy(): return true
		if world.hud.original_gacha_reveal_open(): world.hud.original_main_ui_controller.feature_window("card_gacha_result").close()
		else: world.hud.card_reveal_stage.close_reveal()
		await process_frame
	return false

func card_total(world: Node) -> int:
	var total: int = 0
	for category: String in world.card_draw_fusion.known_ids:
		for identity: String in world.card_draw_fusion.known_ids[category]: total += int(world.card_draw_fusion.total_count(category, identity))
	return total

func skill_total(world: Node) -> int:
	var total: int = 0
	for copies: Variant in world.skill_cards523.state.get(world.skill_cards523.OWNED, {}).values(): total += int(copies)
	return total

func runtime(per_list: int) -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false)
	world._clear_monsters(); world._clear_drops()
	var service = world.source_shop.inventory_tickets
	var document: Dictionary = service.document
	check(service.problem.is_empty() and document.get("tickets", {}).size() > 6, "the whole original ticket model loads")
	evidence["model"] = {"tickets":document.get("tickets", {}).size(),"pools":document.get("pools", {}).size(),"unsupported":document.get("unsupported", {}).size(),"policy_sha256":service.loaded_sha}
	for id: int in TICKETS.IDS: check(document.get("tickets", {}).has(str(id)), "first-model ticket stays redeemable " + str(id))
	var outcome: Dictionary = {"sampled":0,"drawn":0,"cards":0,"skill_cards":0,"reasons":{}}
	var count: int = 0
	for line: String in listed_ids("--runtime-ids="):
		if not line.strip_edges().is_valid_int() or count >= per_list: continue
		var id: int = int(line)
		if not document.tickets.has(str(id)): continue
		count += 1; outcome.sampled += 1
		world.inventory = {}; world.item_instances = {}; world.item_use_cooldowns = {}
		var granted: Dictionary = preload("res://scripts/loot/patch523_item_inventory.gd").stage(world, [{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
		if not granted.get("ok", false): outcome.reasons["grant: " + str(granted.get("error", ""))] = int(outcome.reasons.get("grant: " + str(granted.get("error", "")), 0)) + 1; continue
		if world._save_game(true, granted.overrides) != OK: outcome.reasons["grant save"] = int(outcome.reasons.get("grant save", 0)) + 1; continue
		world.inventory = granted.overrides.inventory; world.item_instances = granted.overrides.item_instances
		var name_value: String = str(world.source_item_record(id).name)
		var cards_before: int = card_total(world); var skills_before: int = skill_total(world)
		var result: Dictionary = world.source_shop.use_inventory_ticket(name_value)
		check(await close_reveal(world), "the draw result closes and frees the screen " + str(id))
		if result.get("ok", false):
			if result.get("category") == TICKETS.SKILL_BOOKS:
				# Drawn original skill cards join the skill card deck, not the bag
				# (skill_card523.gd, user request 2026-11-30): one copy per draw.
				var drawn: int = skill_total(world) - skills_before
				check(int(world.inventory.get(name_value, 0)) == 0 and world.item_instances.is_empty() and drawn > 0 and drawn == int(result.get("count", 0)), "skill card draw debits the ticket and registers one original skill card per draw " + str(id))
				outcome.skill_cards += drawn
			else:
				check(int(world.inventory.get(name_value, 0)) == 0 and world.item_instances.is_empty(), "drawn ticket is debited through its physical receipt " + str(id))
				check(int(result.get("count", 0)) > 0 and card_total(world) == cards_before + int(result.count), "every drawn card is registered " + str(id))
			outcome.drawn += 1; outcome.cards += int(result.get("count", 0))
		else:
			check(int(world.inventory.get(name_value, 0)) == 1, "refused ticket stays owned " + str(id))
			var reason: String = str(result.get("reason", result.get("message", "")))
			outcome.reasons[reason] = int(outcome.reasons.get(reason, 0)) + 1
		await process_frame
	evidence["runtime"] = outcome
	check(outcome.skill_cards > 0 and outcome.cards > outcome.skill_cards, "the sample draws both skill cards and collection cards")
	check(outcome.sampled > 0 and outcome.drawn == outcome.sampled, "every sampled original ticket draws, saves and grants cards")
	world.queue_free()
	await process_frame

func run() -> void:
	rules()
	var per_list: int = int(argument("--runtime-sample="))
	if per_list > 0:
		check(not SOURCE.not_installed(), "pinned 523 tables installed for the runtime sample")
		if not SOURCE.not_installed(): await runtime(per_list)
	print("CURRENT523_DRAW_TICKET_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, per_list > 0 and not SOURCE.not_installed(), "sampled original draw tickets on actual Main", "-- --runtime-ids=<ids> --runtime-sample=N")))
	quit(0 if failures.is_empty() else 1)
