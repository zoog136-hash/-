extends SceneTree
## Actual Main: converted cash offers are bought with diamonds, claimed, and the
## boxes opened through the real inventory activation path.
## In CI: tools/ci_core.py; the pack run (--source523-pack) exercises it.
##   TWILIGHT_PATCH523_CONTENT=<original zip> godot --headless --path . \
##     --script res://tests/source523_cash_market_main_test.gd -- \
##     --source523-shop-pack=<shop523.json> --source523-shop-sha256=<sha>
const Catalog = preload("res://scripts/shop/source523_shop_catalog.gd")
const CashMarket = preload("res://scripts/shop/source523_cash_market.gd")
const CashPackages = preload("res://scripts/shop/source523_cash_packages.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: int = 0
var failed: Array[String] = []

func _init() -> void: call_deferred("_run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		failed.append(message)
		push_error(message)

func _box(world: Node) -> String:
	for name: String in world.inventory:
		if world._find_catalog_item_record(name).get("source") == CashPackages.TAG: return name
	return ""

## Only a plain bag may be retried through roll_bag; a card pack must open.
func check_bag(spec: Dictionary, box: String) -> bool:
	check(spec.kind != "gotcha", "card pack opens: " + box)
	return spec.kind != "gotcha"

## Closes the original 카드 뽑기 result window as the player would.
func _close_reveal(world: Node) -> void:
	var window: Variant = world.hud.original_main_ui_controller.feature_window("card_gacha_result")
	if window is Object and is_instance_valid(window) and window.is_open(): window.close()
	await process_frame
	await process_frame

## Skill books held in the bag: key -> count.
func _books(world: Node) -> Dictionary:
	var books: Dictionary = {}
	for name: String in world.inventory:
		if name.contains("기술서") or name.contains("마법서"): books[name] = int(world.inventory[name])
	return books

func _result(ran: bool) -> void:
	print("CASH_MARKET_MAIN_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failed}, ran, "converted cash offers bought and opened on actual Main")))

func _run() -> void:
	if not Catalog.session().available():
		print("CASH_MARKET_SKIP: original 523 shop pack absent; source523_cash_market_main_test not exercised")
		_result(false)
		quit(0)
		return
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world.set_process(false)
	check(QA.enter_game(world), "actual class selection confirmed")
	world.player.set_physics_process(false)
	world.inventory["다이아"] = 1000000
	check(world._save_game(true) == OK, "isolated save written")
	var shop = world.source_shop
	var bought: int = 0
	var opened: int = 0
	var weight_blocked: Array = []
	var cards_before: int = 0
	for category: String in ["변신", "마법인형", "성물"]: cards_before += world.card_draw_fusion.owned[category].size()
	CashPackages.rng.seed = 9
	for key: String in CashMarket.data().entries:
		var id: int = int(key)
		var quote: Dictionary = shop.quote(id, 1)
		check(quote.ok, "Main quote %s: %s" % [CashMarket.entry(id).name, quote.get("reason", "")])
		if not quote.ok: continue
		var before: int = int(world.inventory["다이아"])
		var result: Dictionary = shop.buy(id, 1)
		check(result.ok and int(world.inventory["다이아"]) == before - int(CashMarket.entry(id).diamonds), "Main purchase " + str(CashMarket.entry(id).name))
		for order: Dictionary in shop.orders():
			if int(order.offer_id) == id: check(shop.claim(str(order.id)).ok, "Main claim " + str(CashMarket.entry(id).name))
		bought += 1
		for guard: int in range(64):
			var box: String = _box(world)
			if box.is_empty(): break
			var count: int = int(world.inventory[box])
			var spec: Dictionary = CashPackages.definition(int(world._find_catalog_item_record(box).source_item_class_id))
			if spec.kind == "select":
				var choices: Array = CashPackages.options(spec, CashPackages.current_class(world))
				if choices.is_empty(): world.inventory.erase(box); continue
				var picked: Dictionary = CashPackages.open(world, box, [choices[0]])
				check(picked.ok, "Main select open %s: %s" % [box, picked.get("reason", "")])
			else:
				# Received stacks accumulate in this test; drop owner-less ones (a real
				# player would use/store them) so the weight rule does not stop the run.
				var physical: Dictionary = {}
				for value: Variant in world.item_instances.values(): physical[str(value.get("name", ""))] = true
				for name: String in world.inventory.keys():
					if name != "다이아" and not physical.has(name) and world._find_catalog_item_record(name).get("source") != CashPackages.TAG: world.inventory.erase(name)
				# A card pack is refused while the previous draw result is open
				# (#1659 2a570790): close it as the player does.
				if world.hud.is_card_reveal_busy(): await _close_reveal(world)
				world._on_inventory_item_activated(box)
				if int(world.inventory.get(box, 0)) == count and check_bag(spec, box):
					# The existing weight rule may refuse a large stack; the box must stay.
					var rolled: Dictionary = CashPackages.roll_bag(spec, CashPackages.current_class(world), CashPackages.rng)
					var retry: Dictionary = CashPackages.open(world, box, rolled.get("rewards", []))
					var blocked: bool = not retry.ok and str(retry.get("reason", "")).begins_with("무게 한도 초과") and int(world.inventory.get(box, 0)) == count
					check(retry.ok or blocked, "bag %s: %s" % [box, retry.get("reason", "")])
					if blocked:
						weight_blocked.append(box)
						world.inventory.erase(box)
						continue
			check(int(world.inventory.get(box, 0)) == count - 1, "one box consumed: " + box)
			if int(world.inventory.get(box, 0)) != count - 1: world.inventory.erase(box)
			opened += 1
	var cards_after: int = 0
	for category: String in ["변신", "마법인형", "성물"]: cards_after += world.card_draw_fusion.owned[category].size()
	var waiting: Array = []
	for row: Dictionary in world.catalog_db["아이템"]:
		if row.get("source") == CashPackages.ITEM_TAG and CashPackages.mastery_spec(int(row.source_item_class_id)).is_empty(): waiting.append(str(row.name))
	print("source523_cash_market_main_test: class=%s bought=%d opened=%d new_cards=%d" % [world.job_class, bought, opened, cards_after - cards_before])
	print("source523_cash_market_main_test: kept by existing weight rule (%d): %s" % [weight_blocked.size(), ", ".join(weight_blocked)])
	print("source523_cash_market_main_test: waiting items (%d): %s" % [waiting.size(), ", ".join(waiting)])
	check(bought == 29, "all 29 offers bought in Main")
	check(weight_blocked.is_empty(), "original weights let every box open: %s" % ", ".join(weight_blocked))
	# Boxes give a 523 item under its "<name> · 원본#<id>" key (#1364 7b722cb2,
	# #1429 8abedfc6, 2026-12-08); the earlier bare-name keys this list read are
	# no longer issued. The original weight stays 0 under the key that is.
	for item_id: int in [117544, 549, 216053, 129274]:
		var original: Dictionary = CashPackages.SOURCE.row("ItemClass", item_id)
		var name: String = str(CashPackages.resolve(world, item_id).get("name", ""))
		check(name.ends_with(" · 원본#%d" % item_id), "issued under its original key: %d %s" % [item_id, name])
		check(int(original.get("Weight", -1)) == 0 and int(world.item_weight_index.get(name, -1)) == 0, "original zero weight kept: " + name)
	# Original skill card draw pack (기사): the drawn Spell cards join the skill
	# card deck as cards, not as skill books in the bag (user request
	# 2026-11-30, #1089 773f10a4, scripts/cards/skill_card523.gd), and a card the character may
	# learn teaches its skill.
	var pack: Dictionary = CashPackages.resolve(world, 364304)
	var pack_spec: Dictionary = CashPackages.definition(364304)
	check(pack.kind == "box" and pack_spec.get("kind") == "gotcha", "skill card pack is an original draw pack")
	if pack.kind == "box":
		var pack_name: String = str(pack.name)
		var deck = world.skill_cards523
		var learned_before: Dictionary = world.original_skills.catalog.export_state().learned
		# Original learn limits include a character level; use a level-80 knight.
		# The level up teaches the cards the boxes above already gave (learn_pending).
		world.level = 80
		deck.learn_pending()
		world.inventory[pack_name] = 2
		var owned_before: Dictionary = deck.state.get("owned", {}).duplicate(true)
		await _close_reveal(world)
		check(not world.hud.is_card_reveal_busy(), "the earlier draw result closes")
		var books_before: Dictionary = _books(world)
		world._on_inventory_item_activated(pack_name)
		check(int(world.inventory.get(pack_name, 0)) == 1, "skill card pack consumed")
		var draws: int = 0
		for draw: Dictionary in pack_spec.draws: draws += int(draw.count)
		draws += CashPackages.gotcha_bonus_draws(pack_spec)
		var pool: Dictionary = {}
		for entry: Dictionary in pack_spec.entries: pool[int(entry.get("spell_card_id", 0))] = true
		var gained: int = 0
		var fresh: Array[int] = []
		for key: String in deck.state.get("owned", {}):
			var more: int = int(deck.state.owned[key]) - int(owned_before.get(key, 0))
			if more == 0: continue
			gained += more
			fresh.append(int(key))
			check(more > 0 and pool.has(int(key)), "drawn from the pack's original pool: %s" % deck.card_name(int(key)))
		check(draws > 0 and gained == draws, "every draw joins the skill card deck: %d of %d" % [gained, draws])
		check(_books(world) == books_before, "no skill book is put in the bag")
		var learned: Dictionary = world.original_skills.catalog.export_state().learned
		var knight: int = CashPackages.current_class(world)
		var teachable: int = 0
		for card_id: int in fresh:
			if not deck.may_learn_at(card_id, knight, int(world.level)): continue
			teachable += 1
			check(int(learned.get(deck.skill_key(card_id), 0)) > 0, "a drawn skill card teaches its skill: " + deck.card_name(card_id))
		print("source523_cash_market_main_test: skill cards %d, learnable kinds %d, learned skills %d -> %d" % [gained, teachable, learned_before.size(), learned.size()])
		check(teachable > 0 and learned.size() > learned_before.size(), "the drawn cards teach skills the knight did not know")
		# The second pack, used while this result is open, is refused and kept
		# (#1659 2a570790, 2026-12-10).
		var owned_after: Dictionary = deck.state.get("owned", {}).duplicate(true)
		check(world.hud.is_card_reveal_busy(), "the draw result is open")
		world._on_inventory_item_activated(pack_name)
		check(int(world.inventory.get(pack_name, 0)) == 1 and deck.state.get("owned", {}) == owned_after, "a pack used under an open result is kept and draws nothing")
		world.inventory.erase(pack_name)
		await _close_reveal(world)
	# Halpas stone (native relic equipment) and the mastery option change ticket.
	var stone: Dictionary = CashPackages.resolve(world, 365553)
	var ticket: Dictionary = CashPackages.resolve(world, 184652)
	print("source523_cash_market_main_test: halpas=%s ticket=%s" % [stone.kind, ticket.kind])
	check(stone.kind == "native_equipment", "Halpas stone issued as native equipment")
	# The mastery runtime only owns tickets when its exact catalog record is
	# installed; otherwise the ticket stays a plain kept item (existing rule).
	var ticket_installed: bool = world.weapon_mastery.reset_ticket.owned_ids(world).get("ok", false)
	check(ticket.kind == ("mastery_ticket" if ticket_installed else "item"), "mastery ticket follows the mastery runtime identity (installed=%s)" % str(ticket_installed))
	var carrier: Dictionary = CashPackages.box_record(world, 374534)
	world.inventory[str(carrier.name)] = 1
	var tickets_before: int = int(world.weapon_mastery.reset_ticket.owned_ids(world).get("ids", []).size())
	var opened_extra: Dictionary = CashPackages.open(world, str(carrier.name), [{"item_class_id":365553, "amount":1}, {"item_class_id":184652, "amount":2}])
	check(opened_extra.ok, "stone/ticket delivery: %s" % opened_extra.get("reason", ""))
	if ticket_installed:
		var owned_tickets: Dictionary = world.weapon_mastery.reset_ticket.owned_ids(world)
		check(owned_tickets.get("ok", false) and owned_tickets.ids.size() == tickets_before + 2, "mastery runtime counts delivered tickets: %s" % str(owned_tickets))
	else:
		print("source523_cash_market_main_test: mastery ticket catalog not installed (%s); ticket kept as item" % str(world.weapon_mastery.reset_ticket.owned_ids(world).get("reason", "")))
	var stone_instances: int = 0
	for uid: String in world.item_instances:
		if str(world.item_instances[uid].get("name", "")) == str(stone.get("name", "")): stone_instances += 1
	check(stone_instances >= 1, "Halpas stone physical instance exists")
	# Original weapon mastery book (one-hand sword) through the inventory path.
	var book: Dictionary = CashPackages.resolve(world, 171893)
	check(book.kind == "item" and book.record.get("slot") == "consumable", "mastery book registered as usable")
	if world.weapon_mastery.enabled:
		var weapon: int = int(world.weapon_mastery.core.normalize_weapon(1))
		var before_points: int = int(world.weapon_mastery.core.record(world.weapon_mastery.state, weapon).points)
		world.inventory[str(book.name)] = 2
		world._on_inventory_item_activated(str(book.name))
		var after_points: int = int(world.weapon_mastery.core.record(world.weapon_mastery.state, weapon).points)
		check(after_points == before_points + int(CashPackages.mastery_spec(171893).points), "mastery book credits original points: %d -> %d" % [before_points, after_points])
		check(int(world.inventory.get(str(book.name), 0)) == 1, "mastery book consumed once")
	else:
		print("source523_cash_market_main_test: mastery pack unavailable; book use not exercised")
	check(world._save_game(true) == OK, "final save")
	print("source523_cash_market_main_test: %d checks, %d failures" % [checks, failures])
	_result(true)
	if failures == 0: print("SOURCE523_CASH_MARKET_OK checks=%d" % checks)
	world.queue_free()
	quit(1 if failures > 0 else 0)
