extends SceneTree
## What 켄트 성 gives its holder, on actual Main: 전쟁 수입, the three original
## 전리품 rows (once a day from midnight, holder only, closed during the siege),
## the merchants' siege hours, the 내성 with its people, a save made inside it,
## 콜슨's way to the castle dungeon, and the way out when the castle is lost.
const INNER: int=22803
const ACCOUNT = preload("res://scripts/characters/account_store.gd")
const CLASSES = preload("res://scripts/characters/class_catalog.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PROFILE = preload("res://tests/pack_profile.gd")
const RULES = preload("res://scripts/siege523/castle_rules.gd")
const WAR = preload("res://scripts/siege523/castle_war.gd")
const SHOP = preload("res://scripts/siege523/castle_shop.gd")
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const RUNTIME = preload("res://scripts/shop/source523_shop_runtime.gd")
## Sunday 2026-12-27 20:00 KST.
const SUNDAY: int = 1798369200
const WEEKS: int = 2*RULES.WEEK
const COLSON: int = 2103
const DUNGEON: int = 43892
var world: Node
var war: RefCounted
var store: RefCounted
var character: String = ""
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("KENT_CASTLE_BENEFITS_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	check(not RUNTIME.new().siege_running() and SHOP.refusal(null,1) == "" and SHOP.refusal(null,69991) != "","without a world there is no siege and no castle")
	check(not SHOP.OFFERS.has(70021),"국왕의 코인 상자 stays out")
	var installed: bool = PROFILE.pack_configured()
	if installed: await play()
	else: check(not "--kent-benefits" in OS.get_cmdline_user_args(),"the original pack is required")
	ACCOUNT.session.clear()
	print("KENT_CASTLE_BENEFITS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"켄트 성 혜택 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func frames(count: int = 4) -> void:
	for _i: int in count: await process_frame

func enter() -> bool:
	if not check(store.open().get("ok",false) and store.select_character(character).get("ok",false),"character selected"): return false
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	world.set_process(false)
	world.player.set_physics_process(false)
	world.save_timer = -100000
	await QA.wait_for_aden_source(self,world)
	await frames()
	war = world.ai_users.war
	return check(world.current523_aden_source_active(),"the original map opens")

func land() -> int: return int(world._aden_play_controller().current_source_land().get("land_id",-1))

func clock(at: int) -> void:
	world.ai_users.state.now_override = at
	war._second = -1
	war.tick(0.0)
	while war.active() and not war.placed(): war._place_next()

func hold_castle() -> void:
	war.state = WAR.fresh()
	war.state.owner = WAR.PLAYER_SIDE
	war.state.seen = SUNDAY-WEEKS

func play() -> void:
	root.size = Vector2i(1280,720)
	if not check(not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH),"isolated user directory"): return
	var classes: RefCounted = CLASSES.new()
	store = ACCOUNT.new()
	if not check(classes.configure() and store.open().get("ok",false),"account opens"): return
	var made: Dictionary = store.create_character("성주기사",1,1,classes)
	if not check(made.get("ok",false),"character created"): return
	character = str(made.id)
	if not await enter(): return
	world.level = 80
	world.exp_need = world.EXP_PROGRESSION.table_requirement(80)
	world.gold = 1000000
	world.inventory["다이아"] = 100000
	check(world.clan523.create(world,"시험혈맹").ok,"a clan")
	income()
	lord()
	castle_shop()
	merchants()
	await page()
	await inner()
	world.queue_free()
	await frames()

func income() -> void:
	war.state = WAR.fresh()
	war.state.seen = SUNDAY-WEEKS
	clock(SUNDAY-1800)
	var gold: int = world.gold
	check(war.declare().ok and world.gold == gold-10000,"declared")
	clock(SUNDAY)
	check(war.running() and int(war.state.war.income) == 10000,"the declaration is the first 전쟁 수입")
	war.state.war.income += 3000
	var kept: Dictionary = war.export_state()
	war.import_state(kept)
	check(int(war.state.war.income) == 13000,"it is saved with the siege")
	kept.war.erase("income")
	war.import_state(kept)
	check(war.running() and int(war.state.war.income) == 0,"a siege saved before this has none")
	war.state.war.income = 13000
	war.state.war.holder = WAR.PLAYER_SIDE
	war.state.war.taken = true
	war.state.war.since = SUNDAY+100
	war.state.war.there = SUNDAY+1300
	clock(SUNDAY+1300)
	check(war.owned() and world.gold == gold+3000,"the winner gets it all back: %d" % (world.gold-gold))
	# Lost: gone.
	gold = world.gold
	war.state.war = {"start":SUNDAY,"ends":SUNDAY+3000,"since":SUNDAY,"there":SUNDAY,"holder":WAR.KEEPER.id,"taken":true,"crown":false,"fought":true,"income":13000,"hp":{"main":1,"west":1,"east":1,"tower":1}}
	war.state.defended = 4
	war._finish("시간 종료")
	check(not war.owned() and world.gold == gold and int(war.state.defended) == 0,"the loser gets nothing")
	# Taken and won back is no defence.
	hold_castle()
	war.state.defended = 4
	war.state.war = {"start":SUNDAY,"ends":SUNDAY+3000,"since":SUNDAY,"there":SUNDAY,"holder":WAR.PLAYER_SIDE,"taken":true,"crown":false,"fought":true,"income":0,"hp":{"main":1,"west":1,"east":1,"tower":1}}
	war._finish("시간 종료")
	check(war.owned() and int(war.state.defended) == 0,"a crown lost and won back ends the row of defences")

func pvp() -> Array: return [world._pvp_stat("pvp_damage_reduction"),world._pvp_stat("pvp_melee_damage"),world._pvp_stat("pvp_ranged_damage")]

func lord() -> void:
	war.state = WAR.fresh()
	var without: Array = pvp()
	hold_castle()
	check(pvp() == [without[0]+3.0,without[1]+3.0,without[2]],"성주의 위엄: %s -> %s" % [without,pvp()])
	war.state.owner = WAR.KEEPER.id
	check(pvp() == without,"gone with the castle")

func castle_shop() -> void:
	var shop: RefCounted = world.source_shop
	war.state = WAR.fresh()
	check(str(shop.quote(69991).get("reason","")).contains("켄트 성"),"only for the holder: %s" % shop.quote(69991).get("reason",""))
	hold_castle()
	for row: Array in [[69991,400],[70001,800],[70011,1200]]:
		var quote: Dictionary = shop.quote(row[0])
		if not check(quote.ok and int(quote.payment.amount) == int(row[1]),"%d costs %d 다이아: %s" % [row[0],row[1],quote.get("reason","")]): continue
		var before: int = int(world.inventory["다이아"])
		var bought: Dictionary = shop.buy(row[0],1,shop.Delivery.BAG_OR_BOX)
		check(bought.ok and int(world.inventory["다이아"]) == before-int(row[1]),"%s is bought: %s" % [quote.name,bought.get("reason","")])
		check(str(shop.quote(row[0]).get("reason","")).contains("한도"),"once a day")
		evidence[str(quote.name)] = shop.state.orders[bought.order_id].status if bought.has("order_id") else ""
	# Their random rows are 5.5%, 5% and 5% of the openings, not every one.
	const PK = preload("res://scripts/shop/source523_cash_packages.gd")
	var random := RandomNumberGenerator.new()
	random.seed = 523
	for row: Array in [[196001,1,0.055],[196011,2,0.05],[196021,3,0.05]]:
		var extra: int = 0
		for index: int in 20000: extra += (PK.roll_bag(PK.definition(row[0]),1,random).rewards as Array).size()-int(row[1])
		check(absf(extra/20000.0-float(row[2])) < 0.01,"%s: %.3f random rewards an opening" % [PK.label(row[0]),extra/20000.0])
	# Midnight KST, not the cash shop's 05:00.
	var midnight: int = SUNDAY+4*3600
	for purchase: Dictionary in shop.state.purchases["69991"]: purchase.at = midnight-60
	shop._transaction_time = midnight-1
	check(shop._period(61,midnight-60,SHOP.RESET_HOUR,540) == shop._period(61,midnight-1,SHOP.RESET_HOUR,540) and shop._period(61,midnight-60,SHOP.RESET_HOUR,540) != shop._period(61,midnight,SHOP.RESET_HOUR,540),"the day changes at midnight")
	for other: int in [70021,72812,87318]: check(not shop.quote(other).ok,"%d is not sold: %s" % [other,shop.quote(other).get("reason","")])
	# 기란 성 and 아덴 성 sell their spoils boxes to their own holder.
	for row: Array in [[54,87318,261688],[68,87348,261718]]:
		var castle: Object = world.ai_users.castle_war(row[0])
		if not check(castle != null,"castle %d" % row[0]): continue
		check(not shop.quote(row[1]).ok,"%d only for its holder" % row[1])
		var owner: String = castle.state.owner
		castle.state.owner = WAR.PLAYER_SIDE
		castle.state.seen = SUNDAY-WEEKS
		var offer: Dictionary = shop.quote(row[1])
		if check(offer.ok,"%d is for sale: %s" % [row[1],offer.get("reason","")]):
			var order: Dictionary = shop.buy(row[1],1,shop.Delivery.BAG_OR_BOX)
			check(order.ok and not shop.quote(row[1]).ok,"%s is bought once a day: %s" % [offer.name,order.get("reason","")])
			evidence[str(offer.name)] = int(offer.payment.amount)
		castle.state.owner = owner
	shop.state.purchases.erase("70001")
	check(shop.quote(70001).ok,"for sale again")
	war.state.war = {"start":SUNDAY}
	check(str(shop.quote(70001).get("reason","")).contains("공성 중"),"closed during the siege")
	war.state.war = {}

func merchants() -> void:
	var shop: RefCounted = world.source_shop
	var closed: String = "공성 중에는 구매할 수 없습니다"
	check(not shop.siege_running(),"no siege, no closed rows")
	war.state.war = {"start":SUNDAY}
	check(not shop.siege_running(),"nor for who hunts elsewhere")
	war.mounted = true
	check(shop.siege_running(),"the siege the player stands in counts")
	var row: int = 0
	for goods: Dictionary in DEF.rows("MerchantGoods"):
		if goods.get("AvailableSiegeTime") == false and str(shop.quote_merchant(int(goods.ID),1).get("reason","")) == closed:
			row = int(goods.ID)
			break
	check(row > 0,"a row not sold in a siege is refused")
	war.mounted = false
	war.state.war = {}
	check(row > 0 and str(shop.quote_merchant(row,1).get("reason","")) != closed,"and sold after it: %d %s" % [row,shop.quote_merchant(row,1).get("reason","")])

## The page of the castle, reached from the original siege window's castle row.
func page() -> void:
	world.hud.open_siege523()
	await frames(3)
	var window: RefCounted = world.hud.original_main_ui_controller._feature_windows.siege
	if check(window.is_open(),"the siege window opens: %s" % [world.hud.original_main_ui_status.get("siege_window")]):
		var filled: Dictionary = window.last_result.filled
		var at: Dictionary = window._locate(filled.scenes[0],filled.outs[0],"Btn_Pressed")
		var area: Control = at.player.source_nodes[at.offset].get_meta("source_button").get("_input_area")
		for pressed: bool in [true,false]:
			var event := InputEventScreenTouch.new()
			event.pressed = pressed
			event.position = area.get_global_transform_with_canvas()*(area.size*0.5)
			root.push_input(event,true)
			await process_frame
	await frames(3)
	var view: Node = world.hud.workspace.find_child("KentCastlePanel",true,false)
	if not check(view != null,"a touch on the castle opens its page"): return
	check(view.find_child("CastleInner",true,false) != null and view.find_child("CastleOffer_70001",true,false) != null and view.find_child("CastleOffer_70011",true,false) == null,"the holder's way in, and what is still for sale today")
	await shown("castle")
	world.hud._close_workspace()
	war.state.owner = WAR.KEEPER.id
	world.hud.open_kent_castle523()
	await frames(3)
	view = world.hud.workspace.find_child("KentCastlePanel",true,false)
	check(view.find_child("CastleInner",true,false) == null and view.find_child("CastleOffer_70001",true,false) == null,"others only read about it")
	world.hud._close_workspace()

func shown(_name: String) -> void: await frames(1)

func inner() -> void:
	check(not (await war.enter_inner()).ok and land() != INNER,"내성 is closed to others")
	hold_castle()
	world.portal_cooldown = 0.0
	# The crown lost in a running siege: the inner way past the walls is shut.
	war.state.war = {"start":SUNDAY,"ends":SUNDAY+3000,"since":SUNDAY,"there":SUNDAY,"holder":WAR.KEEPER.id,"taken":true,"crown":false,"fought":true,"income":0,"hp":{"main":1,"west":1,"east":1,"tower":1}}
	check(war.inner_problem().contains("성을 가진 쪽만"),"the owner who lost the crown: "+war.inner_problem())
	war.state.war = {}
	world.player.set_auto_enabled(true)
	var moved: Dictionary = await war.enter_inner()
	check(not world.player.auto_enabled,"AUTO is off after it")
	if not check(moved.ok and land() == INNER,"the holder enters 내성: %s at %d" % [moved.reason,land()]): return
	await frames(10)
	var people: Array = TOWN.INPUTS.project_regions(INNER).get(INNER,[]).map(func(npc: Dictionary) -> String: return str(npc.get("name","")))
	evidence["people"] = people
	check(people.size() >= 7,"its people: %s" % [people])
	await shown("inner")
	# A save made inside.
	check(world._save_game(true) == OK,"saved inside")
	world._finish_background_save(true)
	world.queue_free()
	await frames(6)
	if not await enter(): return
	check(land() == INNER and war.owned(),"the holder is back in 내성, not in Land %d" % land())
	check(war.lord_value("pvp_damage_reduction") == 3 and war.lord_value("pvp_melee_damage") == 3,"성주의 위엄 after a restart")
	# 콜슨: 켄트 성 던전.
	var colson: Dictionary = {}
	for npc: Dictionary in TOWN.INPUTS.project_regions(INNER).get(INNER,[]):
		if int(npc.get("source523_earth_object_class_id",-1)) == COLSON: colson = npc
	if check(not colson.is_empty(),"콜슨 is there"):
		var cell: Array = colson.source_position
		world.player.global_position = world.field_map.coordinates.to_world(Vector2(int(cell[0]),int(cell[1])+1))
		world.refresh_map_after_jump()
		await frames(3)
		var npc: Dictionary = TOWN.record(world,str(colson.id))
		world.gold = 100007
		world.level = 80
		world.portal_cooldown = 0.0
		await world._open_town_npc_function(npc)
		var asked: Node = world.hud.get_node_or_null("Root/TwilightConfirmation")
		if check(asked != null,"콜슨 asks first: %s" % world.hud.message_label.text): asked._accept()
		for _frame: int in 1800:
			if land() == DUNGEON: break
			await process_frame
		await frames(5)
		check(land() == DUNGEON and world.gold == 7,"켄트 성 던전 for 100,000: Land %d, %d left" % [land(),world.gold])
	# Losing the castle while inside.
	world.portal_cooldown = 0.0
	moved = await war.enter_inner()
	if not check(moved.ok and land() == INNER,"inside again: %s" % moved.reason): return
	war.state.owner = WAR.KEEPER.id
	clock(SUNDAY+5000)
	for _frame: int in 1800:
		if land() != INNER: break
		await process_frame
	check(land() == 4,"who lost the castle leaves it: Land %d" % land())
