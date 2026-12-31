extends SceneTree
## Use --runtime with the original definition/UI packs and an isolated profile.
## Optional --legacy-stock loads a fixture saved after earning collection 36041
## and partially registering 36261 through a build in which the items were active.
const ANGLING=preload("res://scripts/content523/angling_removed523.gd")
const RETIRED=preload("res://scripts/loot/retired_enhancement_items523.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEFINITIONS=preload("res://scripts/resources/current523_definition_rows.gd")
const QUEST=preload("res://scripts/quests/source_quest523.gd")
const REWARD_INFO=preload("res://scripts/ui/original_ui/source_reward_item_info.gd")
const ACQUISITION=preload("res://scripts/acquisition523/item_acquisition523.gd")
const REFINE=preload("res://scripts/refine523/bless_refine523_rules.gd")
const INVENTORY=preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const ACCOUNT=preload("res://scripts/characters/account_store.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const LOCKED_COLLECTION: String="36041"
const LOCKED_CARD: String="103221"
const LOCKED_ITEM: int=303373
const PARTIAL_COLLECTION: String="36261"
const PARTIAL_CARD: String="103801"
const ALTERNATE_COLLECTION: String="12193"
const ALTERNATE_CARD: String="14993"
const ALTERNATE_ITEM: int=129274
## Of the original six inputs of one 만능 충전석 slot: one "(이벤트)" item, a
## siege item and a dated one ("26/08/26 삭제") are retired (user decisions
## 2026-12-08/-10, docs/ITEMS523_REMOVAL.md); the other three stay live.
const RETIRED_CHARGES: Array[int]=[203712,216462,363598]
const LIVE_CHARGES: Array[int]=[161752,243651,351882]
const CRAFTS_WITH_ALTERNATIVES: Array[int]=[56551,57682,57702,57712,57722,57732,68173,174081,202093]
const CRAFTS_WITH_RETIRED_REQUIREMENT: Array[int]=[258064,258074,258084,258094,258104,258114,258124,258134]

class ShopFixture extends "res://scripts/shop/source523_shop_catalog.gd":
	var documents: Dictionary={}
	func record(table: String, id: int) -> Dictionary:
		return documents.get(table,{}).get(id,{})

var checks: int=0
var failures: Array[String]=[]
var world: TwilightWorld
var runtime_ran: bool = false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks+=1
	if not ok:
		failures.append(message)
		printerr("RETIRED_ITEM_CONSUMERS_FAIL ",message)
	return ok

func run() -> void:
	var retired:= {"ItemClassID":122734,"SlotIndex":1,"Amount":1}
	var valid:= {"ItemClassID":6431,"SlotIndex":1,"Amount":3}
	var required:= {"ItemClassID":233,"SlotIndex":2,"Amount":4}
	var inputs: Array=[retired,required,valid]
	var allowed: Dictionary=RETIRED.craft_inputs(inputs)
	check(allowed.get("ok",false) and allowed.rows==[required,valid] and inputs.size()==3,"a valid substitute keeps its original row and quantity")
	check(not RETIRED.craft_inputs([retired,required]).ok and not RETIRED.craft_inputs([retired]).ok,"a mandatory slot cannot disappear or become free")
	check(not RETIRED.craft_inputs([{"ItemClassID":122734}, {"ItemClassID":6431}]).ok,"an untyped slot cannot become an alternative")
	check(RETIRED.record({"sourceId":"cash523:122734"}) and not RETIRED.record({"sourceId":"cash523:0122734"}),"cash archive alias uses exact identity")
	check(not ACQUISITION.sources(122734).ok and ACQUISITION.connected_crafts(122734,{"patch523:1":true}).is_empty(),"a retired item has no active acquisition route")
	var reward: Dictionary={"type_name":"Item","UseImmediately":false,"ItemBlessCodeID":1,"RewardClassID":122734}
	check(not QUEST.startup_reward_item(reward) and QUEST.startup_reward_item(reward.merged({"RewardClassID":6431},true)),
		"the startup quest cache ignores retired IDs and still visits ordinary rewards")
	shop_quote_contract()
	if "--runtime" in OS.get_cmdline_user_args():
		if check(OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"),"only use a disposable profile") \
				and check(DEFINITIONS.identity().get("source_sha256")==DEFINITIONS.SOURCE_SHA,"mounted pinned original definitions"):
			runtime_ran = true
			await exercise_main()
	if is_instance_valid(world):
		world.hud._close_workspace()
		world.queue_free()
		await process_frame
	ACCOUNT.session.clear()
	print("RETIRED_ITEM_CONSUMERS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures}, runtime_ran, "actual Main retired-item consumers", "-- --runtime")))
	quit(int(not failures.is_empty()))

func shop_quote_contract() -> void:
	var catalog:=ShopFixture.new()
	catalog.documents={
		"MarketPurchase_Korean":{1:{"MarketPaymentID":10},2:{"MarketPaymentID":10},3:{"MarketPaymentID":11},4:{"MarketPaymentID":10}},
		"MarketPayment_Korean":{10:{"UnitID":201,"ClassID":100},11:{"UnitID":4,"ClassID":122734}},
		"MarketProduct":{21:{"UnitID":4,"ClassID":122734},22:{"UnitID":4,"ClassID":6431}},
		"Currency":{100:{"ID":100}},
	}
	catalog._links={
		"CurrencyUnitClass":{"100":[{"UnitID":4,"ClassID":122734,"ForGive":false},{"UnitID":34,"ClassID":2,"ForGive":true}]},
		"MarketPurchaseProduct":{"1":[{"MarketProductID":21},{"MarketProductID":22}],"4":[{"MarketProductID":22}]},
		"MarketBonusForPurchase":{"2":[{"MarketProductID":21}]},
	}
	for id: int in [1,2,3]:
		check(catalog.market_offer_retired(id),"required retired product, bonus or payment excludes the entire offer")
	check(not catalog.market_offer_retired(4),"a payment currency still works through its original valid alternative")
	check(catalog.market_offer(1).products.size()==2,"source offer keeps its original lines for saved custody")

func exercise_main() -> void:
	root.size=Vector2i(2048,919)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	await process_frame
	if not check(QA.enter_game(world),"Main login"):return
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world.player.auto_enabled=false
	await collection()
	await production()
	shop()
	refine()

func collection() -> void:
	var history: Dictionary=world.item_book523.export_state()
	var before: String=FileAccess.get_sha256(world.save_path())
	var legacy: bool="--legacy-stock" in OS.get_cmdline_user_args()
	if not check(world.hud.open_item_book(),"opens the original collection through Main HUD"):return
	var book: RefCounted=world.item_book523
	var window: RefCounted=world.hud.original_main_ui_controller.feature_window("item_book")
	var active: Array=window._rows_of("Btn_All").filter(func(row: Dictionary) -> bool: return row.owner=="item_book523")
	hidden_collections(book,active)
	check(book.export_state()==history and FileAccess.get_sha256(world.save_path())==before,"view construction leaves history and the save unchanged")
	window._card_pressed(LOCKED_COLLECTION,LOCKED_CARD,false,LOCKED_ITEM)
	var blocked: Dictionary=window._register_card(LOCKED_COLLECTION,LOCKED_CARD,LOCKED_ITEM)
	check(window._detail.is_empty() and not window._register_item_detail().get("ok",false)
		and blocked.get("reason")=="retired_material" and review()==null,"the same original registration owner cannot confirm a hidden card")
	if legacy:
		check(book.complete(LOCKED_COLLECTION) and book.effect_totals().totals.get("experience_bonus:percent")==3.0
			and count_stock(LOCKED_ITEM)==1,"pre-retirement history still grants 3% XP and one archived unit stays owned")
		check(book.source.collection(PARTIAL_COLLECTION).cards.size()==2 and book.registered_count(PARTIAL_COLLECTION)==1
			and not book.complete(PARTIAL_COLLECTION) and book.effect_totals().totals=={"experience_bonus:percent":3.0},
			"the pre-retirement partial record keeps both required card IDs, stays incomplete and adds no effect")
		var missing: int=int(book.source.collection(PARTIAL_COLLECTION).cards.filter(func(card: Dictionary) -> bool: return card.id==PARTIAL_CARD)[0].items[0].item_class_id)
		window._card_pressed(PARTIAL_COLLECTION,PARTIAL_CARD,false,missing)
		check(window._detail.is_empty() and window._register_card(PARTIAL_COLLECTION,PARTIAL_CARD,missing).get("reason")=="retired_material" and review()==null
			and not window._rows_of("Btn_All").any(func(row: Dictionary) -> bool: return row.id==PARTIAL_COLLECTION),
			"the original UI neither renders an empty option nor confirms the missing card")
	var options: Array=book.source.registration(ALTERNATE_COLLECTION).cards[0].items
	check(options.size()==1 and options[0].item_class_id==ALTERNATE_ITEM and options[0].amount==2 and options[0].bless==1
		and book.quote(ALTERNATE_COLLECTION,ALTERNATE_CARD,{"item_class_id":110493}).get("code")=="retired_material","the legal alternative still requires its original two normal units")
	if not check(INVENTORY.commit(world,[grant(ALTERNATE_ITEM,2)],{"kind":"isolated_collection_regression"}),"ordinary alternate awarded through the shared supplier"):return
	world.hud._close_workspace()
	if not check(world.hud.open_item_book(),"reopen original collection with owned material"):return
	window=world.hud.original_main_ui_controller.feature_window("item_book")
	before=FileAccess.get_sha256(world.save_path())
	world.equipment_collections.test_save_writer=func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	if check(open_registration(window),"the original card opens normal confirmation"):
		await confirm()
	check(count_stock(ALTERNATE_ITEM)==2 and book.export_state()==history and FileAccess.get_sha256(world.save_path())==before,"failed registration keeps both material units and earned progress")
	world.equipment_collections.test_save_writer=Callable()
	if check(open_registration(window),"registration can retry"):
		await confirm()
	check(count_stock(ALTERNATE_ITEM)==0 and book.complete(ALTERNATE_COLLECTION),"the original confirmation spends exactly two units")
	world.hud._close_workspace()
	if legacy:
		check(book.export_state().registered.get(LOCKED_COLLECTION)==history.registered.get(LOCKED_COLLECTION),"the earlier collection record is byte-equivalent after the new registration")
	var completed: Dictionary=book.export_state()
	world._load_game(true)
	var from_disk: Dictionary=world.item_book523.export_state()
	check(JSON.parse_string(JSON.stringify(from_disk))==JSON.parse_string(JSON.stringify(completed)) and count_stock(ALTERNATE_ITEM)==0,
		"registration, remaining stock and earlier progress survive reload (revision %d to %d, remaining %d)" % [completed.revision,from_disk.revision,count_stock(ALTERNATE_ITEM)])
	if legacy:
		var reloaded: RefCounted=world.item_book523
		check(reloaded.prepare() and reloaded.complete(LOCKED_COLLECTION) and reloaded.registered_count(PARTIAL_COLLECTION)==1
			and not reloaded.complete(PARTIAL_COLLECTION) and reloaded.effect_totals().totals.get("experience_bonus:percent")==3.0,
			"reloading keeps the earned bonus and does not complete or reward the partial collection")

## A slot tap shows the original item detail; its 등록 button asks to confirm.
func open_registration(window: RefCounted) -> bool:
	if not check(window._card_pressed(ALTERNATE_COLLECTION,ALTERNATE_CARD,false,ALTERNATE_ITEM).get("ok",false) and review()==null
			and window._detail.get("collection")==ALTERNATE_COLLECTION and window._detail.get("card")==ALTERNATE_CARD
			and window._detail.option.item_class_id==ALTERNATE_ITEM and window._detail.offer.get("ok",false),"the slot opens its registrable item detail"):return false
	return window._register_item_detail().get("existing_confirmation",false)

## A collection is hidden exactly when one of its cards has no live option
## left. 107 were hidden before the user removals of 2026-12-08/-10
## (docs/ITEMS523_REMOVAL.md); every further one needs such a removed item or is
## a period collection (user decision 2026-12-31).
func hidden_collections(book: RefCounted, active: Array) -> void:
	var before: int=0
	var expected: Array[String]=[]
	for cid: String in book.source.order:
		var earlier: bool=false
		var now: bool=false
		for card: Dictionary in book.source.collection(cid).cards:
			earlier=earlier or card.items.all(func(row: Dictionary) -> bool: return first_retired(row.item_class_id))
			now=now or card.items.all(func(row: Dictionary) -> bool: return first_retired(row.item_class_id) or removed(row.item_class_id))
		before+=int(earlier)
		if int(DEFINITIONS.row("ItemBookCollection",int(cid)).ExpireDateTimeID)!=0 or int(cid) in ANGLING.COLLECTION_IDS:now=true
		if not now:expected.append(cid)
	var shown: Array=active.map(func(row: Dictionary) -> String: return row.id)
	check(before==107 and book.source.order.size()==1099 and LOCKED_COLLECTION not in shown and PARTIAL_COLLECTION not in shown
		and ALTERNATE_COLLECTION in shown,"the original 107 unavailable definitions stay hidden")
	check(shown==expected and shown.size()==941,"every other hidden collection needs a removed item, an end date or fishing, and no available one is missing")

static func first_retired(id: int) -> bool:
	return RETIRED.previously_excluded(id) or RETIRED.DISPLAY_IDS.item(id) or RETIRED.previously_excluded(RETIRED.PERIOD.canonical(id)) or RETIRED.DISPLAY_IDS.item(RETIRED.PERIOD.canonical(id))

static func removed(id: int) -> bool:
	return RETIRED.folded_removal(id) or RETIRED.folded_removal(RETIRED.PERIOD.canonical(id))

func production() -> void:
	var recipes: Dictionary=world.patch523_equipment.recipes
	for id: int in CRAFTS_WITH_RETIRED_REQUIREMENT:
		check(not recipes.has("patch523:%d" % id),"mandatory retired slot keeps recipe #%d out of production" % id)
	check(RETIRED.DISPLAY_IDS.item(216462) and RETIRED.folded_removal(203712) and RETIRED.folded_removal(363598)
		and not LIVE_CHARGES.any(func(id: int) -> bool: return RETIRED.item(id)),"the three retired charges fall under the removal decisions")
	for id: int in CRAFTS_WITH_ALTERNATIVES:
		var recipe: Dictionary=recipes.get("patch523:%d" % id,{})
		var slots: Array=recipe.get("material_slots",[])
		var original: Array=DEFINITIONS.related("ItemCraftInput","ItemCraftID",id).filter(func(row: Dictionary) -> bool: return row.SlotIndex==1).map(func(row: Dictionary) -> int: return row.ItemClassID)
		original.sort()
		var live: Array=slots[0].candidates.map(func(row: Dictionary) -> int: return int(row.source_id)) if slots.size()==1 else []
		live.sort()
		var all_charges: Array=RETIRED_CHARGES+LIVE_CHARGES
		all_charges.sort()
		check(original==all_charges and live==Array(LIVE_CHARGES) and int(recipe.adena)==100000 and int(recipe.result.quantity)==1,
			"recipe #%d has one original slot, exactly its three live alternatives, full cost and original result amount" % id)
	var recipe_id: String="patch523:56551"
	var material: int=161752
	var output: int=134041
	if not check(INVENTORY.commit(world,[grant(material,1)],{"kind":"isolated_retired_material_regression"}),"the verified replacement enters the real inventory"):return
	world.gold=250000
	world.hud.open_crafting(recipe_id)
	var controller: Node=world.hud.original_main_ui_controller
	var window: RefCounted=controller.production_window()
	if not check(controller.production_window_is_open() and window.selected()==recipe_id,"original production opens and focuses the retained recipe"):return
	var quote: Dictionary=world._craft_quote(recipe_id,1)
	if not check(quote.get("ok",false),"the sole owned legal alternative is accepted: "+str(quote.get("reason",""))):return
	var before: String=FileAccess.get_sha256(world.save_path())
	var rng_before: int=world.rng.state
	world.equipment_collections.test_save_writer=func(_path: String, _data: Dictionary) -> Error: return ERR_CANT_CREATE
	if check(window._craft_requested().get("ok",false),"normal production opens its confirmation"):
		await confirm()
	check(count_stock(material)==1 and count_stock(output)==0 and world.gold==250000 and world.rng.state==rng_before
		and FileAccess.get_sha256(world.save_path())==before,"production write failure leaves cost, reward, RNG and save untouched")
	world.equipment_collections.test_save_writer=Callable()
	if check(window._craft_requested().get("ok",false),"normal production can retry"):
		await confirm()
	check(count_stock(material)==0 and count_stock(output)==1 and world.gold==150000,"valid alternative craft consumes one item and the original 100,000 adena")
	world.hud._close_workspace()
	world._load_game(true)
	check(count_stock(material)==0 and count_stock(output)==1 and world.gold==150000,"craft and full cost survive reload")

func shop() -> void:
	var before: String=FileAccess.get_sha256(world.save_path())
	world.hud.open_shop()
	var controller: Node=world.hud.original_main_ui_controller
	if not check(controller.shop_window_is_open(),"Main opens the original shop"):return
	var panel: Control=world.hud.shop_view.source523_panel
	var listed: int=0
	for tab: Dictionary in controller._shop_window.tabs:
		listed+=(tab.products as Array).size()
	print("RETIRED_ITEM_CONSUMERS_MODEL ",JSON.stringify({"market_tab_slots":listed,"production_recipes":world.patch523_equipment.recipes.size()}))
	var hidden: int=102732
	check(not panel.entries.any(func(row: Dictionary) -> bool:return int(row.id)==hidden) and not world.source_shop.served_here(hidden),"market bundle with a retired component cannot appear in the shop")
	check(panel.entries.any(func(row: Dictionary) -> bool:return int(row.id)==56) and world.source_shop.served_here(56),"ordinary market offer remains")
	var purchase: Dictionary=world.source_shop.buy(hidden,1)
	check(not purchase.get("ok",false) and FileAccess.get_sha256(world.save_path())==before,"requesting the hidden offer spends nothing")
	world.hud._close_workspace()
	check(not REWARD_INFO.toggle(world.hud,LOCKED_ITEM).get("ok",false),"a direct reward tooltip cannot reopen a retired item")
	if "--legacy-stock" in OS.get_cmdline_user_args():
		world.hud.open_npc_shop()
		if check(controller.store_window_is_open(),"Main opens the original NPC shop bag"):
			var shown: Array=controller.store_window().bag_rows()
			check(not shown.any(func(row: Dictionary) -> bool: return RETIRED.retired_reference(str(row.name))) and count_stock(LOCKED_ITEM)==1,
				"NPC sale selection excludes archived stock and leaves it owned")
		world.hud._close_workspace()

func refine() -> void:
	var target: Dictionary=DEFINITIONS.row("RefineItem",6762)
	var entry: Dictionary=REFINE.refine_entry(int(target.ItemClassID),int(target.Enchant))
	if not check(entry.get("ok",false),"original refine target remains valid"):return
	var specials: Array=DEFINITIONS.related("RefineInput","RefineItemGroupID",int(entry.group_id)).filter(func(row: Dictionary) -> bool:return row.get("IsSpecialInput",false))
	check(specials.size()==1 and RETIRED.item(specials[0].ItemClassID) and entry.special_inputs.is_empty()
		and not REFINE.special_registration(entry,1).ok,"only the retired optional refine material disappears")
	var original: Dictionary=DEFINITIONS.related("RefineInput","RefineItemGroupID",int(entry.group_id)).filter(func(row: Dictionary) -> bool:return not row.get("IsSpecialInput",false))[0]
	check(entry.input==original and REFINE.registration(entry,"min").get("probability")==original.MinProbability,"base refine material and odds are unchanged")

func review() -> Control:
	return world.hud.get_node_or_null("Root/TwilightConfirmation") as Control

func confirm() -> void:
	var dialog: Control=review()
	if not check(is_instance_valid(dialog),"original confirmation is present"):return
	var button: Control=dialog.get("confirm_button")
	if not check(is_instance_valid(button),"original confirm touch target is present"):return
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=14
		event.pressed=pressed
		event.position=button.get_global_transform_with_canvas()*(button.size*0.5)
		root.push_input(event,true)
	await process_frame
	check(review()==null,"touch closes the original confirmation")

func count_stock(id: int) -> int:
	var units: int=0
	for entry: Dictionary in world.item_instances.values():
		if entry.get("record",{}).get("source_item_class_id")==id:units+=int(entry.get(STACK.QUANTITY,1))
	return units

static func grant(id: int, amount: int) -> Dictionary:
	return {"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}
