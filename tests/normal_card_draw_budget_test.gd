extends SceneTree
## Owned original draw tickets (a single ticket and an 11-card pack) used from
## the real bag of actual Main go through the production owned-ticket path:
## world -> source_shop.try_use_inventory_ticket -> inventory_tickets.use_ticket.
## The real save writer and live bag run; the reveal spy observes what they
## have published when the game enters the existing animation.
##
## 2026-12-10 (#1558): the six local TWILIGHT tickets (card_pack_items.gd) this
## test used to drive were removed as non-original. Public CI has no original
## pack, so the shop input, the ticket model and the 성물 deck are synthetic
## fixtures in the exact shapes the production readers validate (the ticket
## model goes through the same _accept_input validation as the real one). Only
## data is substituted; every code path under test is the production one.
const HUD = preload("res://scripts/ui/renewal_hud.gd")
const Cards = preload("res://scripts/cards/card_fusion523.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const ShopCatalog = preload("res://scripts/shop/source523_shop_catalog.gd")
const Tickets = preload("res://scripts/shop/source523_inventory_tickets.gd")
const SINGLE_ID := 342064
const PACK_ID := 342074
const SINGLE := "테스트 원본 성물 뽑기권"
const PACK := "테스트 원본 성물 뽑기팩 11회"
const POOL_ID := 700
const DECK := "성물"

class RevealHUD extends HUD:
	var on_reveal: Callable
	var track: bool = false
	var events: Array[String] = []
	func set_card_draw_fusion_result(category: String, result_text: String) -> void:
		if track: events.append("result")
		super.set_card_draw_fusion_result(category,result_text)
	func show_message(value: String) -> void:
		if track: events.append("message")
		super.show_message(value)
	func append_log(value: String) -> void:
		if track: events.append("log")
		super.append_log(value)
	func present_card_reveal(category: String, awarded: Dictionary, is_fusion: bool) -> void:
		if track:
			events.append("reveal")
			on_reveal.call(category,awarded,is_fusion)
		super.present_card_reveal(category,awarded,is_fusion)

var checks: int = 0
var failures: Array[String] = []
var timings: Array = []

func check(ok: bool, key: String) -> void:
	checks += 1
	if not ok:
		failures.append(key)
		printerr("NORMAL_CARD_DRAW_FAIL ",key)

func _initialize() -> void: run.call_deferred()

## A synthetic shop input in the validated production shape: two original
## draw-ticket ItemClass rows, their market purchases and the GotCha pool
## products (UnitID 35), plus BuffCard rows for the pool's cards.
func shop_catalog(cards: Array[Dictionary]) -> RefCounted:
	var tables: Dictionary = {}
	for table: String in ShopCatalog.REQUIRED_TABLES: tables[table] = []
	tables.ItemClass = [
		{"ID":SINGLE_ID,"Name":"fixture single ticket","DescID":1,"Cost":0,"TestItem":false,"MaxStackAmount":1000,"IsDroppable":false,"IsStorable":true},
		{"ID":PACK_ID,"Name":"fixture pack ticket","DescID":2,"Cost":0,"TestItem":false,"MaxStackAmount":1000,"IsDroppable":false,"IsStorable":true}]
	tables.DescData_Korean = [{"ID":1,"Description":SINGLE},{"ID":2,"Description":PACK}]
	tables.DateTimes_Korean = [{"ID":1,"Year":2016,"Month":1,"Day":1,"Hour":0,"Minute":0},{"ID":2,"Year":2099,"Month":12,"Day":31,"Hour":23,"Minute":59}]
	tables.MarketPayment_Korean = [{"ID":1,"UnitID":4,"ClassID":26,"Amount":100,"MarketPaymentTypeID":4,"ClassChangeDiscount":false}]
	tables.MarketPurchase_Korean = [
		{"ID":9001,"MarketPaymentID":1,"DescID":1,"DescriptionDescID":1,"EffectiveFromId":1,"EffectiveToId":2,"OnSale":true},
		{"ID":9002,"MarketPaymentID":1,"DescID":2,"DescriptionDescID":2,"EffectiveFromId":1,"EffectiveToId":2,"OnSale":true}]
	tables.MarketProduct = [{"ID":801,"UnitID":35,"ClassID":POOL_ID,"Amount":1},{"ID":802,"UnitID":35,"ClassID":POOL_ID,"Amount":11}]
	tables.MarketPurchaseProduct = [{"MarketPurchaseID":9001,"MarketProductID":801},{"MarketPurchaseID":9002,"MarketProductID":802}]
	for card: Dictionary in cards:
		tables.BuffCard.append({"ID":int(card.source_card_id),"GradeID":int(card.source_grade_id),"BuffCardDeckID":98,"IsNoMergeOut":false,"IsNoSwapOut":false,"ServerLimitSetID":0,"StartDateTimeID":0,"EndDateTimeID":0})
	var provenance: Dictionary = {}
	for table: String in tables: provenance[table] = {"packed_rows":tables[table].size()}
	var pack: Dictionary = {"schema":ShopCatalog.SCHEMA,"patch":523,"source_zip_sha256":ShopCatalog.SOURCE_SHA256,"tables":tables,"provenance":provenance}
	var path: String = "user://normal-card-draw-shop-fixture.json"
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(pack));file.close()
	var result: RefCounted = ShopCatalog.new()
	check(result.load_pack(path,FileAccess.get_sha256(path)),"synthetic original shop input validates")
	return result

func ticket_model(cards: Array[Dictionary]) -> Dictionary:
	# Weights total exactly 1,000,000 (the production check refuses otherwise).
	var entries: Array = []
	var left: int = 1000000
	for index: int in range(cards.size()):
		var weight: int = left if index == cards.size()-1 else 1000000 / cards.size()
		left -= weight
		entries.append({"card_id":int(cards[index].source_card_id),"weight":weight,"grade_id":int(cards[index].source_grade_id)})
	return {"schema":Tickets.SCHEMAS[1],"source_sha256":ShopCatalog.SOURCE_SHA256,
		"owned_use_policy":"twilight_one_owned_ticket_for_linked_products","redeem_owned_when_market_not_on_sale":false,
		"tickets":{
			str(SINGLE_ID):{"item_id":SINGLE_ID,"name":SINGLE,"grade":"희귀","market_id":9001,"grants":[{"product_id":801,"pool_id":POOL_ID,"count":1}]},
			str(PACK_ID):{"item_id":PACK_ID,"name":PACK,"grade":"희귀","market_id":9002,"grants":[{"product_id":802,"pool_id":POOL_ID,"count":11}]}},
		"pools":{str(POOL_ID):entries}}

func run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	world.get_node("HUD").set_script(RevealHUD)
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world),"real Main class and HUD ready")
	# Match the Android save dispatch even in the headless runner.
	world.background_save_enabled = true
	world.background_transactions_enabled = true
	var hud: RevealHUD = world.hud
	var cards: RefCounted = world.card_draw_fusion
	var shop: RefCounted = world.source_shop
	var tickets: RefCounted = shop.inventory_tickets
	# The original 성물 deck shape the owned-ticket candidates bind to.
	var rows: Array[Dictionary] = []
	var grade_ids: Dictionary = {"일반":1,"고급":2,"희귀":3,"영웅":4,"전설":5,"신화":6}
	for grade: String in Cards.DRAW_ORDER:
		for index: int in range(2):
			var identity: int = 910000 + rows.size()
			rows.append({"sourceId":"m523:98:%d" % identity,"source":"lineagem_patch523","source_card_id":identity,"source_deck_id":98,
				"source_grade_id":int(grade_ids.get(grade,1)),"source_merge_out_disabled":false,"source_swap_out_disabled":false,
				"name":"%s %s %d" % [DECK,grade,index],"type":DECK,"grade":grade})
	world.catalog_db[DECK] = rows
	cards.configure(world.catalog_db)
	shop.bind_source(shop_catalog(rows))
	var accepted: bool = tickets._accept_input(ticket_model(rows),"0".repeat(64),{"kind":"qa.normal_card_draw_budget.synthetic"})
	check(accepted,"synthetic ticket model passes the production validation: " + str(tickets.problem))
	shop._bindings.merge(tickets.install())
	check(not world._find_catalog_item_record(SINGLE).is_empty() and not world._find_catalog_item_record(PACK).is_empty(),"both original tickets are installed as owned-ticket records")
	world.inventory[SINGLE] = 2
	world.inventory[PACK] = 1
	check(world._save_game(true) == OK,"write original ticket balances")
	hud.refresh_inventory(world.inventory)
	hud.show_companion_bag()
	await process_frame
	var bag: Control = hud.lineage_inventory_ui
	bag._select_item(SINGLE)
	# [item, deck, results, balance after]: two single tickets, then the 11-card pack.
	var by_draw:Array = [[SINGLE,DECK,1,1],[SINGLE,DECK,1,0],[PACK,DECK,11,0]]
	var reveals: Array = [0]
	for index: int in range(by_draw.size()):
		var data: Array = by_draw[index]
		var item: String = data[0]
		var deck: String = data[1]
		var item_before: int = world.inventory[item]
		var before: Dictionary = cards.export_state()
		var ticket_state_before: Dictionary = shop.export_state()
		var stream_before: int = tickets.random.state
		var old_sha: String = FileAccess.get_sha256(world.save_path())
		# Reference: the same original pool and stream, drawn into a scratch deck.
		var prepared: Dictionary = tickets.quote(item,{},true)
		check(prepared.get("ok",false) and int(prepared.get("draw_count",0)) == data[2],"the original ticket quote names its pool and draw count")
		var reference := RandomNumberGenerator.new()
		var previous: Dictionary = shop.state.get("ticket_redemption",{})
		reference.state = int(previous.rng_state) if not previous.is_empty() else stream_before
		var model := Cards.new()
		model.configure(world.catalog_db)
		model.import_state(before)
		var expected: Dictionary = tickets.draw(prepared,reference,model) if prepared.get("ok",false) else {"ok":false}
		check(expected.ok and expected.results.size() == data[2],"the reference draw succeeds")
		if index == 0:
			var before_receipts: Array = cards.source_card_receipts
			var before_other_deck: Dictionary = cards.owned["변신"]
			world.source_save_blocked = true
			hud.track = true
			hud.on_reveal = func(_deck: String,_outcome: Dictionary,_fusion: bool) -> void: check(false,"failed save never reveals")
			hud.inventory_item_activated.emit(item)
			hud.track = false
			world.source_save_blocked = false
			check(FileAccess.get_sha256(world.save_path()) == old_sha and world.inventory[item] == item_before
				and cards.export_state() == before and tickets.random.state == stream_before,"rejected save keeps disk, ticket, cards and RNG")
			check(is_same(before_receipts,cards.source_card_receipts) and is_same(before_other_deck,cards.owned["변신"]),"rollback does not rebuild unrelated decks or receipt history")
			check(hud.events == ["message"] and not hud.is_card_reveal_busy(),"only failure feedback, no card result or reveal")
			# A refused commit leaves the shop save-protected until a normal
			# reload (its own message); this fixture stands in for that reload.
			shop.save_blocked = false
			shop.state = ticket_state_before
			var path: String = world.save_path()
			check(DirAccess.make_dir_absolute(path + ".tmp") == OK,"make the real temporary write fail")
			hud.events.clear()
			hud.track = true
			hud.inventory_item_activated.emit(item)
			hud.track = false
			check(not world.background_save_pending() and hud.events.has("message") and not hud.events.has("result") and not hud.is_card_reveal_busy()
				and FileAccess.get_sha256(path) == old_sha and world.inventory[item] == item_before
				and cards.export_state() == before and tickets.random.state == stream_before,"real write failure cannot reveal or consume")
			check(DirAccess.remove_absolute(path + ".tmp") == OK,"remove write-failure fixture")
			shop.save_blocked = false
			shop.state = ticket_state_before
		hud.events.clear()
		hud.track = true
		# A draw of owned cards only publishes the bag (world.publish_drawn_cards_hud):
		# still exactly one world publication, of one kind or the other.
		var publications := func() -> int: return int(world.hud_publish_counts.full) + int(world.hud_publish_counts.bag_changes)
		var published_before: int = publications.call()
		var bag_before: int = int(bag.inventory_list_rebuilds)
		hud.on_reveal = func(category: String, outcome: Dictionary, fusion: bool) -> void:
			reveals[0] += 1
			check(not world.background_save_pending(),"a result cannot reveal while its save is queued")
			var persisted: Variant = JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
			check(persisted is Dictionary and FileAccess.get_sha256(world.save_path()) != old_sha
				and int(persisted.inventory.get(item,0)) == data[3],"ticket debit is already durable at reveal entry")
			var loaded := Cards.new()
			loaded.configure(world.catalog_db)
			loaded.import_state(persisted.get("card_draw_fusion",{}))
			check(loaded.export_state() == model.export_state() and cards.export_state() == model.export_state()
				and tickets.random.state == reference.state,"durable and live cards match the original draw and RNG")
			check(category == deck and outcome.results == expected.results and not fusion,"same reveal order, IDs, grades and new/duplicate flags")
			check(bag.inventory == world.inventory and int(bag.inventory_list_rebuilds) == bag_before + 1
				and publications.call() == published_before + 1,"one live bag rebuild and world publication before reveal")
			# The owned-ticket path sets the result line, then reveals; the use
			# message follows the reveal (try_use_inventory_ticket).
			check(hud.events == ["result","reveal"],"result precedes reveal in the existing owned-ticket order")
		var start: int = Time.get_ticks_usec()
		hud.inventory_item_activated.emit(item)
		timings.append((Time.get_ticks_usec()-start)/1000.0)
		check(hud.events == ["result","reveal","message"],"the use message follows the reveal")
		check(hud.is_card_reveal_busy(),"normal ticket mounts the existing reveal overlay")
		var after_rng: int = tickets.random.state
		var after_cards: Dictionary = cards.export_state()
		hud.inventory_item_activated.emit(PACK)
		check(tickets.random.state == after_rng and cards.export_state() == after_cards and int(reveals[0]) == index + 1,"re-entry while reveal is active cannot draw again")
		hud.track = false
		var stage: Control = hud.card_reveal_stage
		if is_instance_valid(stage) and stage.has_signal("finished"): stage.finished.emit()
		elif is_instance_valid(stage) and stage.has_meta("original_gacha_reveal"):
			# With the original UI pack the reveal is the original card_gacha_result
			# window (renewal_hud._present_original_gacha, 64c4cc00f); its guard
			# has no "finished" signal and is released when that window closes.
			var gacha: Variant = hud.original_main_ui_controller.feature_window("card_gacha_result")
			check(gacha != null and gacha.is_open(),"the original card draw result window is open during the reveal")
			if gacha != null: gacha.close()
		await process_frame
		check(not hud.is_card_reveal_busy(),"closing the reveal releases the draw")
	check(int(reveals[0]) == 3,"two single tickets plus one 11-card pack reveal exactly three times")
	world.queue_free()
	await process_frame
	print("NORMAL_CARD_DRAW_BUDGET_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"pc_full_handler_ms":timings}))
	quit(0 if failures.is_empty() else 1)
