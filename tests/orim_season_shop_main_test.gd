extends "res://tests/orim_result_main_test.gd"
## The original 오림의 흔적 시즌 상점 (orim_season_shop523 in
## source_main_season_shop_window) on actual Main with the original pack at
## 2000x897: the 증표 of a real kill and a real clear are picked up, claimed and
## paid by touch (page, card, keypad, question, receipt); each of the nine goods
## arrives as the usable original item; the counts of a season, its refill and
## a clock set back; a refused save, two presses, a full bag, a full stack, a
## lock; old and damaged saves; the ordinary shop; packs without the scenes.
## The expected numbers are typed from the raw rows of the original tables
## (docs/orim523_missing_rules.md "시즌 상점").
## Without the pack: the arithmetic of the seasons.
## -- --capture-dir=<dir> saves screenshots (never commit them).
const SEASON=preload("res://scripts/shop/orim_season_shop523.gd")
const VIEW=preload("res://scripts/ui/original_ui/source_main_season_shop_window.gd")
const MARKET_WINDOW=preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
const RETIRED_ITEMS=preload("res://scripts/loot/retired_runtime_items523.gd")
const DROP: String=SEASON.DROP
const TOKEN: int=226862
const SHOP_BUTTON: String=PAGE.P_ORIM+"Btn_Shop"
## [MarketPurchase, ItemClass, price in 오림의 증표, count (-1: none), title,
## bag name], in DisplayIndex order.
const GOODS: Array=[
	[109732,4141,1100,5,"퓨어 엘릭서","퓨어 엘릭서 · 원본#4141"],
	[109742,184652,1100,2,"숙련 옵션 변경 티켓","숙련 옵션 변경 티켓 · 원본#184652"],
	[109812,117544,2,10000,"상급 축복의 가루","상급 축복의 가루 · 원본#117544"],
	[109822,3631,1,-1,"명예 코인","명예 코인"],
	[109832,3242,1,-1,"변신 제작 코인","변신 제작 코인"],
	[109842,3252,1,-1,"마법인형 제작 코인","마법인형 제작 코인"],
	[109852,246058,1,-1,"성물 제작 코인","성물 제작 코인"],
	[109892,147672,1500,1,"수호석","수호석"],
	[109902,98454,1000,1,"각성서 조각","변신/마법인형/성물 각성서 조각 · 원본#98454"],
]
## The 18 '(이벤트)' offers of the same two tabs that stay out.
const WITHHELD: Array[int]=[109652,109762,109782,109712,109722,109752,109772,109802,109872,109882,109662,109692,109702,109642,109672,109682,109862,109792]
## 2026-09-09 05:00 Korea time, and 21 days.
const START: int=1788897600
const LENGTH: int=1814400
var shop: RefCounted
var now: int=START+5*LENGTH+3600

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	root.size=Vector2i(2000,897)
	seasons()
	if PRESENCE.definitions():
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.save_timer=-100000
		await frames()
		if ck(QA.enter_game(w),"actual Main enters"):
			h=w.hud;play=w.dungeon_play
			await QA.wait_for_aden_source(self,w)
			controller=h.original_main_ui_controller
			w.level=85;w.gold=5000000;w.inventory["다이아"]=100000
			if ck(w.current523_aden_source_active() and w.source_dungeons.load_configured().get("ok",false),"original field and dungeon data"):
				pack_ran=true
				w.source_shop.test_clock=func() -> int:return now
				shop=SEASON.new(w)
				rows()
				if await earned():
					await goods()
					await limits()
					await refills()
					await refused()
					await saves()
					await closing()
					await without_parts()
		play=null;h=null;controller=null;shop=null
		w.queue_free();w=null
		for i: int in 8:await process_frame
		ORIM.release()
	print("ORIM_SEASON_SHOP_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"the 오림의 흔적 시즌 상점 on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- Pack-free --------------------------------------------------------------------

func seasons() -> void:
	var plain: RefCounted=SEASON.new(null)
	ck(plain.tabs().is_empty() and plain.offer(109822).is_empty() and plain.left(109822)==0 and plain.held()==0 and not plain.quote(109822).ok and not plain.buy(109822,1).ok,"without a shop nothing is offered or sold")
	plain._start=START+9*3600;plain._length=LENGTH
	ck(Time.get_datetime_string_from_unix_time(plain._start)=="2026-09-09T05:00:00","the season starts at 05:00 Korea time")
	for row: Array in [[0,1],[START-1,1],[START,1],[START+LENGTH-1,1],[START+LENGTH,2],[START+5*LENGTH-1,5],[START+5*LENGTH,6]]:
		ck(plain.season_at(row[0])==row[1],"season at %d: %d" % [row[0],plain.season_at(row[0])])

## --- Helpers ----------------------------------------------------------------------

func window_open() -> RefCounted:return controller.dungeon_window()._season_shop

func total_tokens() -> int:return int(w.inventory.get("오림의 증표 · 원본#226862",0))+int(w.inventory.get(DROP,0))

func bag_of(id: int) -> int:
	for good: Array in GOODS:
		if good[0]==id:return int(w.inventory.get(good[5],0))
	return 0

## 증표 of the original supply, as a reward gives them.
func grant_tokens(amount: int) -> void:
	var staged: Dictionary=SEASON.Stage.stage_one(w,w.inventory.duplicate(true),w.item_instances.duplicate(false),int(w.gold),TOKEN,amount,1,{"kind":"orim523_reward"},true)
	if not ck(staged.get("ok",false) and w._save_game(true,staged.overrides)==OK,"%d 증표 more: %s" % [amount,staged.get("error","")]):return
	w.inventory=staged.overrides.inventory;w.item_instances=staged.overrides.item_instances

## Units of the bag's original stacks: each count must agree with its receipts.
func proven(id: int, name: String) -> bool:
	var units: int=0
	for uid: String in w.item_instances:
		if w.item_instances[uid].get("name")==name:units+=int(STACK.proof(w,uid).get("remaining",0))
	return units==int(w.inventory.get(name,0)) and units>0 and int(w._find_catalog_item_record(name).get("source_item_class_id",0))==id

func live() -> String:return JSON.stringify([w.inventory,w.item_instances,w.gold,w.source_shop.state])

func file_shop() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(w.save_path())).source_shop

func dialog() -> Control:return h.get_node("Root").get_node_or_null("TwilightConfirmation")

func card(id: int) -> Dictionary:
	for shown: Dictionary in window_open()._cards:
		if int(shown.offer.id)==id:return shown
	return {}

func card_node(id: int, suffix: String) -> Node2D:
	var shown: Dictionary=card(id)
	return node_in(shown.scene,shown.out,suffix)

func shop_text(suffix: String) -> String:
	var window: RefCounted=window_open()
	return words(node_in(window._scene,window._out,suffix))

func open_shop() -> bool:
	if not controller.dungeon_window_is_open():await page_open()
	if not await tap(area(page_node(SHOP_BUTTON)),"the shop button"):return false
	await frames()
	return ck(window_open() is RefCounted and window_open().is_open(),"the original 시즌 상점 opens")

## A card, `amount` on the keypad ("" keeps 1, "MAX"), 확 인: the question.
func ask(id: int, amount: String="") -> bool:
	if not await tap(area(card_node(id,"Btn_Buy")),"card %d" % id):return false
	await frames()
	var pad: RefCounted=window_open().calculator
	if not ck(pad.is_open(),"the keypad opens: "+message()):return false
	if amount=="MAX":await tap(area(node_in(pad._scene,pad._out,"Btn_Max")),"MAX")
	else:
		for digit: String in amount:await tap(area(node_in(pad._scene,pad._out,"Btn_No_"+digit)),"key "+digit)
	await tap(area(node_in(pad._scene,pad._out,"Btn_Select")),"확 인")
	await frames()
	return ck(dialog()!=null and dialog().get("confirm_button")!=null,"the purchase is asked for: "+message())

func buy_by_touch(id: int, amount: String="") -> bool:
	if not await ask(id,amount) or not await tap(dialog().confirm_button,"구매 확인"):return false
	await frames()
	return true

func dismiss_receipt() -> void:
	if not ck(is_instance_valid(window_open()._receipt),"the original receipt: "+message()):return
	await tap(area(window_open()._receipt._scene.source_nodes[7828]),"the receipt closes")
	await frames()

## --- The session ------------------------------------------------------------------

func rows() -> void:
	var group: Dictionary=DEF.row("MarketDisplayCategoryGroupType",12)
	ck([int(group.StartDateTimeID),int(group.EndDataTimeID)]==[185538,185548] and group.IsCategoryEnable,"the season's own row")
	var found: Array=[]
	var tabs: Array=shop.tabs()
	ck(shop._start==START+9*3600 and shop._length==LENGTH,"it starts and lasts as the rows say")
	ck(tabs.size()==1 and tabs[0].name=="일반" and tabs[0].id==172 and tabs[0].currency==2022,"일반 is the only tab with goods: "+str(tabs.map(func(tab: Dictionary) -> String:return tab.name)))
	for offer: Dictionary in tabs[0].offers:found.append([offer.id,offer.item,offer.price,offer.limit,offer.title])
	ck(found==GOODS.map(func(good: Array) -> Array:return good.slice(0,5)) and tabs[0].offers.all(func(offer: Dictionary) -> bool:return offer.amount==1),"the nine goods as in the raw rows: "+str(found))
	var shown: Array=DEF.rows("MarketDisplay").filter(func(row: Dictionary) -> bool:return int(row.DisplayCategoryTypeID) in [162,172]).map(func(row: Dictionary) -> int:return int(row.PurchaseID))
	ck(shown.size()==27 and WITHHELD.all(func(id: int) -> bool:return id in shown and shop.offer(id).is_empty() and w.source_shop.catalog.market_offer_retired(id)),"the 18 '(이벤트)' offers of the two tabs stay out")
	for id: int in shown:
		ck(not w.source_shop.quote(id).ok and not w.source_shop.buy(id).ok,"the ordinary shop does not sell %d" % id)
	ck([shop.season(),shop.refill().month,shop.refill().day,shop.refill().hour]==[6,1,13,5],"season 6, refilled on 1월 13일 05시")

## Two 증표 of the game's own rules: a kill's drop and the clear reward.
func earned() -> bool:
	if not await enter():return false
	clear_field()
	jump(100.0)
	var row: Dictionary=play._orim_stage_plan(2).queue[0]
	var event: String="%d:shop" % int(row.ID)
	play.spawn_actor(row,79052,event)
	var actor: TwilightMonster=play.actors[event]
	actor.set_physics_process(false)
	# A run whose own 10 % drops one here.
	var rng:=RandomNumberGenerator.new()
	for wanted: int in range(1,10000):
		rng.seed=wanted+event.hash()
		if rng.randf()*100.0<10.0:
			run_state().seed=wanted;break
	var lying: Array=w.ground_loot.views.keys()
	actor.take_hero_damage(actor.hp)
	await process_frame
	var fresh: Array=w.ground_loot.views.keys().filter(func(id: String) -> bool:return id not in lying)
	if not ck(fresh.size()==1 and int(play.state.settings.token_chance)==10,"the kill drops one 증표"):return false
	var view: Button=w.ground_loot.views[fresh[0]]
	w.player.global_position=view.global_position
	view.pressed.emit()
	view.visible_since=Time.get_ticks_msec()-1000
	w.loot_pickup.pickup_button.pressed.emit()
	for i: int in 600:
		if w.inventory.has(DROP):break
		hero().offer=[];hero().pending=0
		# A refused pickup lets go of the drop; the player taps it again.
		if i%60==59 and w.loot_pickup.mode=="idle" and is_instance_valid(view) and w.ground_loot.valid_view(view):
			view.pressed.emit()
			w.loot_pickup.pickup_button.pressed.emit()
		await process_frame
	ck(int(w.inventory.get(DROP,0))==1,"it is picked up under the dungeon's own name: "+str(w.hud.message_label.text))
	run_state().seed=drawing_seed()
	if not await kill_boss() or not await result_opens("boss"):return false
	await close_result()
	ck(total_tokens()==401 and not w.inventory.has(DROP),"clear 350, care 50 and the drop: %d" % total_tokens())
	# And one more drop beside the claimed stack.
	w.inventory[DROP]=5
	w._save_game(true)
	if not await open_shop():return false
	for i: int in 90:await process_frame
	ck(shop.quote(109732).get("reason")=="보유 수량이 부족합니다." and shop.buy(109732,1).get("reason")=="보유 수량이 부족합니다." and int(w.inventory[DROP])==5,"too few 증표: "+str(shop.quote(109732).reason))
	ck(shop_text("Nd_Coin/Text_Money")=="406" and shop_text("Nd_Title/Label_Title")=="시즌 상점" and words(node_in(window_open()._dungeon.scene,window_open()._dungeon.out,"Btn_Selected/Label")) =="오림의 흔적","it counts what he holds: "+shop_text("Nd_Coin/Text_Money"))
	ck(not seen(page_node(SHOP_BUTTON)),"the page waits hidden")
	ck(window_open().last_result.filled.pictures==19 and pictured(node_in(window_open()._scene,window_open()._out,"Nd_Coin/Sp_MileageCoin")),"every picture of the nine goods and the 증표")
	for good: Array in GOODS:
		var limited: bool=good[3]>=0
		ck(words(card_node(good[0],"Nd_Title/Text_Title"))==good[4] and words(card_node(good[0],"Btn_Buy/Text_KRW"))==VIEW._number(good[2]) and seen(card_node(good[0],"Nd_Number/Text"))==limited and seen(card_node(good[0],"Nd_Time"))==limited and not seen(card_node(good[0],"Nd_Slot_Off")),"card "+good[4])
		if limited:ck(words(card_node(good[0],"Nd_Number/Text"))=="캐릭한정0/%s" % VIEW._number(good[3]) and words(card_node(good[0],"Text_Time_No"))=="1월 13일 05시 갱신","its count and the refill: "+words(card_node(good[0],"Nd_Number/Text")))
	await capture("01_shop")
	var revision: int=int(w.source_shop.state.revision)
	evidence["ms"]=costs()
	if not await ask(109812,"200"):return false
	await capture("02_question")
	ck(int(w.source_shop.state.revision)==revision and total_tokens()==406,"nothing is paid before the answer")
	await tap(dialog().confirm_button,"구매 확인")
	await frames()
	ck(int(w.source_shop.state.revision)==revision+1 and total_tokens()==6 and not w.inventory.has(DROP) and bag_of(109812)==200,"200 상급 축복의 가루 for 400 증표 in one commit: %d, %d" % [total_tokens(),bag_of(109812)])
	var on_disk: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(w.save_path()))
	ck(int(on_disk.source_shop.revision)==revision+1 and int(on_disk.inventory[GOODS[2][5]])==200 and int(on_disk.inventory["오림의 증표 · 원본#226862"])==6 and not on_disk.inventory.has(DROP),"price and goods are in the same save")
	ck(proven(TOKEN,"오림의 증표 · 원본#226862") and proven(117544,GOODS[2][5]),"both stacks agree with their receipts")
	ck(shop_text("Nd_Coin/Text_Money")=="6" and words(card_node(109812,"Nd_Number/Text"))=="캐릭한정200/10,000","the window follows")
	await capture("03_receipt")
	await dismiss_receipt()
	return true

## Of this machine, for the record only.
func costs() -> Dictionary:
	var page: RefCounted=controller.dungeon_window()
	var found: Dictionary={}
	var offered:=func() -> void:
		var made: Variant=page._season_shop
		page._season_shop=null
		page._season_shop_offered()
		page._season_shop=made
	for row: Array in [["offered",offered],["read",func() -> void:VIEW.new().configure(controller._pack,h)],["build",window_open()._stage],["update",window_open()._update],["maximum",shop.maximum.bind(109812)],["rows",func() -> void:SEASON.new(w).tabs()]]:
		var started: int=Time.get_ticks_usec()
		row[1].call()
		found[row[0]]=snappedf((Time.get_ticks_usec()-started)/1000.0,0.1)
	return found

func goods() -> void:
	grant_tokens(20000)
	for good: Array in GOODS:
		var before: int=bag_of(good[0])
		var held: int=total_tokens()
		var bought: Dictionary=shop.buy(good[0],1)
		ck(bought.get("ok",false) and bought.get("delivered",false) and bag_of(good[0])==before+1 and held-total_tokens()==good[2],"%s: %s, paid %d" % [good[4],bought.get("reason",""),held-total_tokens()])
		var coin: bool=not good[5].contains("원본#")
		ck(coin==(not SEASON.Supply.coin_wallet(good[1]).is_empty()) and (coin or proven(good[1],good[5])),good[4]+" is the original item itself")
	# Each one is used up, with what was bought here, by its own original owner.
	var spent: Dictionary={}
	for row: Array in [[4141,"patch523:120124",10],[117544,"patch523:101574",400],[3631,"patch523:262208",15000],[3242,"patch523:123624",50000],[3252,"patch523:64844",50000],[246058,"patch523:163358",8000],[98454,"patch523:38334",1]]:
		var name: String=GOODS.filter(func(good: Array) -> bool:return good[1]==row[0])[0][5]
		var before: int=int(w.inventory[name])
		if row[2]>before:give(row[0],row[2]-before)
		var had: int=int(w.inventory[name])
		if ck(w._craft_quote(row[1],1).get("ok",false),"%s can be crafted with: %s" % [name,w._craft_quote(row[1],1).get("reason","")]):w._patch523_craft_requested(row[1],1)
		spent[name]=had-int(w.inventory.get(name,0))
		ck(spent[name]==row[2],"%s pays the original recipe: %d" % [name,spent[name]])
	h._close_workspace()
	await frames()
	ticket_use()
	stone_use()
	evidence["used"]=spent

func give(id: int, amount: int) -> void:
	var staged: Dictionary=SEASON.Supply.stage(w,[{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}],{"kind":"orim523_reward"})
	if ck(staged.get("ok",false) and w._save_game(true,staged.overrides)==OK,"%d more of #%d: %s" % [amount,id,staged.get("error","")]):
		w.inventory=staged.overrides.inventory;w.item_instances=staged.overrides.item_instances

## 숙련 옵션 변경 티켓: the bought one resets a weapon mastery with one lock.
func ticket_use() -> void:
	var mastery: RefCounted=w.weapon_mastery
	var had: int=bag_of(109742)
	if not ck(int(mastery.balance(1814))==had and had==1,"무기 숙련 counts the ticket: %d" % had):return
	var kept: Dictionary=mastery.state
	mastery.state=preload("res://scripts/mastery/mastery523.gd").fresh()
	mastery.state.weapons["1"]=preload("res://tests/mastery523_effects_repair_test.gd").owned(mastery.core,1,1)
	var grade: int=int(mastery.core.tables.MasteryGradeView[0].GradeID)
	mastery.state.weapons["1"].colors["1"]=[grade,grade,grade,grade]
	mastery.state.weapons["1"].locks["1"]=[true,false,false,false]
	var quote: Dictionary=mastery.quote("reset",1,0,0,"ticket")
	var reset: Dictionary=mastery.execute("reset",1,0,0,mastery.state.duplicate(true),"ticket") if quote.get("ok",false) else quote
	ck(reset.get("ok",false) and int(quote.charge.Cost)==1 and bag_of(109742)==0,"and spends it: "+str(reset.get("reason","")))
	mastery.state=kept

## 수호석: the bought one opens a slot of the guardian growth with others.
func stone_use() -> void:
	var growth: RefCounted=w.growth
	var id: String=""
	for node: String in growth.guardian_source.nodes:
		var row: Dictionary=growth.node(node)
		if (row.get("prerequisites",[1]) as Array).is_empty() and not growth.state.nodes.has(node) and growth.guardian_source.availability(row).is_empty() and (id.is_empty() or int(row.cost)<int(growth.node(id).cost)):id=node
	if not ck(not id.is_empty(),"an open 수호성 slot"):return
	var cost: int=int(growth.node(id).cost)
	ck(bag_of(109892)==1 and (cost==1 or not growth.quote("activate",id).ok),"one stone against %d" % cost)
	if cost>1:give(147672,cost-1)
	var opened: Dictionary=growth.execute("activate",id,1,int(growth.state.revision))
	var chosen: Dictionary=growth.execute("choose","",0,int(growth.state.revision)) if opened.get("ok",false) else opened
	ck(chosen.get("ok",false) and bag_of(109892)==0,"the 수호성 spends the 수호석: %s, %d left" % [chosen.get("reason",""),bag_of(109892)])

func refresh_shop() -> void:
	window_open()._stage()
	await frames()

func limits() -> void:
	if not await open_shop():return
	for id: int in [109892,109902]:
		ck(shop.left(id)==0 and seen(card_node(id,"Nd_Slot_Off")) and words(card_node(id,"Nd_Slot_Off/Text_Center"))=="1월 13일 05시 갱신" and not seen(card_node(id,"Nd_Time")),"%d is sold out until the refill" % id)
	var before: String=live()
	await tap(area(card_node(109892,"Btn_Buy")),"a sold out card")
	await frames()
	ck(live()==before and not window_open().calculator.is_open() and message()=="구매 가능 수량을 초과했습니다.","it is refused in the client's words: "+message())
	await capture("04_sold_out")
	# The ninth card is half below the list: a drag that starts on a card shows it.
	var from: Vector2=area(card_node(109832,"Btn_Buy")).get_global_transform_with_canvas()*Vector2(140,105)
	var top: float=card(109902).scene.get_global_transform_with_canvas().origin.y
	press_screen(from,true)
	for i: int in 10:
		var drag:=InputEventScreenDrag.new()
		drag.index=7;drag.position=from-Vector2(0,30.0*(i+1));drag.relative=Vector2(0,-30)
		root.push_input(drag,true)
		await process_frame
	press_screen(from-Vector2(0,300),false)
	await frames()
	ck(not window_open().calculator.is_open() and card(109902).scene.get_global_transform_with_canvas().origin.y<top-100.0,"a drag scrolls and buys nothing: %.0f" % (top-card(109902).scene.get_global_transform_with_canvas().origin.y))
	await capture("06_scrolled")
	before=live()
	await tap(area(card_node(109902,"Btn_Buy")),"the ninth card")
	await frames()
	ck(live()==before and not window_open().calculator.is_open(),"and its card answers a touch")
	for key: String in window_open()._scrolls:window_open()._scroll_to(key,0.0)
	await frames()
	# The keypad ends at what is left (one of two), and MAX at one order.
	if not await ask(109742,"9"):return
	await tap(dialog().confirm_button,"구매 확인")
	await frames()
	ck(shop.left(109742)==0 and bag_of(109742)==1,"9 becomes the one ticket left")
	await dismiss_receipt()
	ck(seen(card_node(109742,"Nd_Slot_Off")) and words(card_node(109742,"Nd_Number/Text"))=="캐릭한정2/2","its card closes")
	var held: int=total_tokens()
	var coins: int=bag_of(109832)
	if not await buy_by_touch(109832,"MAX"):return
	ck(bag_of(109832)==coins+1000 and total_tokens()==held-1000 and shop.left(109832)==-1,"MAX of an unlimited one: 1,000 in an order")
	await dismiss_receipt()
	ck(not shop.quote(109832,1001).ok and not shop.buy(109832,1001).ok and not shop.buy(109832,0).ok and not shop.buy(109832,-1).ok and not shop.buy(109812,10000).ok and not shop.buy(109762,1).ok,"other amounts and offers are refused")
	# Two presses on the question, and the answered question once more.
	if not await ask(109832,"3"):return
	var question: Control=dialog()
	var at: Vector2=question.confirm_button.get_global_transform_with_canvas()*(question.confirm_button.size*0.5)
	var ticket: int=window_open()._ticket
	for i: int in 2:
		press_screen(at,true,i+1);press_screen(at,false,i+1)
	await frames()
	window_open()._confirmed(1,3,109832,[],ticket)
	if is_instance_valid(question):question._accept()
	ck(bag_of(109832)==coins+1003 and total_tokens()==held-1003,"two presses buy once: %d" % (bag_of(109832)-coins))
	# The second press may already have closed the receipt.
	if is_instance_valid(window_open()._receipt) and window_open()._receipt.visible:await dismiss_receipt()

func refills() -> void:
	now=START+6*LENGTH-1
	ck(shop.season()==6 and shop.left(109892)==0,"the last second of the season")
	now+=1
	await refresh_shop()
	ck(shop.season()==7 and shop.left(109892)==1 and shop.left(109812)==10000 and words(card_node(109892,"Text_Time_No"))=="2월 3일 05시 갱신" and seen(card_node(109892,"Nd_Time")),"21 days later every count starts again: "+words(card_node(109892,"Text_Time_No")))
	ck(shop.buy(109892,1).ok and not shop.buy(109892,1).ok and int(w.source_shop.state[SEASON.SAVE_KEY])==7 and int(file_shop()[SEASON.SAVE_KEY])==7,"one 수호석 of the new season, and its number is saved")
	now=START+9*LENGTH+60
	ck(shop.season()==10 and shop.left(109892)==1,"three missed seasons are one refill")
	ck(shop.buy(109892,1).ok and shop.left(109892)==0,"bought in season 10")
	var before: String=live()
	for back: int in [START+7*LENGTH,START+9*LENGTH+59,START-LENGTH,0]:
		now=back
		ck(shop.season()==10 and shop.left(109892)==0 and not shop.buy(109892,1).ok and not shop.buy(109742,1).ok,"a clock set back to %d neither refills nor sells" % back)
	ck(live()==before,"and changes nothing")
	now=START+11*LENGTH
	ck(shop.season()==12 and shop.left(109892)==1,"a later season looked at")
	now=START+9*LENGTH+120
	ck(shop.season()==10 and shop.left(109892)==0,"but not bought in gives nothing back")
	var packed: Dictionary=w.source_shop.state.duplicate(true)
	w.source_shop.compact_history(packed,now)
	var kept: Dictionary=w.source_shop.state
	w.source_shop.state=packed
	ck(shop.left(109892)==0 and shop.left(109812)==10000,"the shop's shortened history keeps the count")
	w.source_shop.state=kept

func refused() -> void:
	await refresh_shop()
	w.inventory[DROP]=7
	w._save_game(true)
	var before: String=live()
	var saved: String=JSON.stringify(file_shop())
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary) -> Error:return ERR_CANT_CREATE
	if not await buy_by_touch(109822,"5"):return
	ck(live()==before and JSON.stringify(file_shop())==saved and not window_open().last_purchase.ok and not w.source_shop._busy and dialog()==null,"a refused save charges and delivers nothing: "+message())
	w.equipment_collections.test_save_writer=Callable()
	var held: int=total_tokens();var coins: int=bag_of(109822)
	if not await buy_by_touch(109822,"5"):return
	ck(bag_of(109822)==coins+5 and total_tokens()==held-5 and not w.inventory.has(DROP) and proven(TOKEN,"오림의 증표 · 원본#226862"),"the next try buys, the seven drops joined once")
	await dismiss_receipt()
	# A full bag: a new stack has no place, coins he already has take none.
	ck(not w.inventory.has(GOODS[0][5]),"no 퓨어 엘릭서 in the bag")
	var view: Object=h.lineage_inventory_ui
	for i: int in view._slot_capacity()-view._project_entries(w.inventory,w.item_instances,{},{},{}).size():w.inventory["시험 짐 %d" % i]=1
	before=live()
	ck(shop.maximum(109732).get("reason")=="소지품 무게를 초과하거나 공간이 없습니다." and shop.buy(109732,1).get("reason")=="소지품 무게를 초과하거나 공간이 없습니다." and live()==before,"a full bag refuses it: "+str(shop.maximum(109732)))
	var coin: Dictionary=shop.buy(109832,2)
	ck(coin.ok,"and takes more of a coin he has: "+str(coin.reason))
	for name: String in w.inventory.keys():
		if name.begins_with("시험 짐 "):w.inventory.erase(name)
	# A stack with room for 40 more.
	give(117544,9999999-40-bag_of(109812))
	ck(shop.maximum(109812).get("maximum")==40 and not shop.buy(109812,41).ok,"the stack takes 40: "+str(shop.maximum(109812)))
	ck(shop.buy(109812,40).ok and not shop.maximum(109812).ok,"and then none")
	# Locked 증표 are not spent.
	var locks: Dictionary=w.ui_preferences.get("item_locks",{}).duplicate()
	w.ui_preferences["item_locks"]={"오림의 증표 · 원본#226862":true}
	before=live()
	ck(not shop.quote(109822).ok and not shop.buy(109822,1).ok and live()==before,"locked 증표 stay: "+str(shop.quote(109822).reason))
	w.inventory[DROP]=3
	w.ui_preferences["item_locks"]={DROP:true}
	held=int(w.inventory["오림의 증표 · 원본#226862"])
	ck(shop.held()==held and shop.buy(109822,1).ok and int(w.inventory[DROP])==3 and int(w.inventory["오림의 증표 · 원본#226862"])==held-1,"locked drops are neither counted nor joined")
	w.ui_preferences["item_locks"]=locks
	ck(shop.buy(109822,1).ok and not w.inventory.has(DROP) and total_tokens()==held-1+3-1,"unlocked they join")

func saves() -> void:
	var counts:=func() -> Array:return [shop.season(),GOODS.map(func(good: Array) -> int:return shop.left(good[0])),total_tokens()]
	var before: Array=counts.call()
	ck(before[1][7]==0 and before[0]==10,"counts to keep: "+str(before))
	ck(w._save_game(true)==OK,"saved")
	w._load_game(true)
	ck(counts.call()==before and int(w.source_shop.state[SEASON.SAVE_KEY])==10,"season, counts and 증표 come back: "+str(counts.call()))
	var state: Dictionary=w.source_shop.state
	for wrong: Variant in [null,"x",-3,2.5,1000000,{}]:
		var damaged: Dictionary=state.duplicate(true)
		if wrong==null:damaged.erase(SEASON.SAVE_KEY)
		else:damaged[SEASON.SAVE_KEY]=wrong
		ck(w.source_shop.check_load({"source_shop":damaged}).is_empty(),"a save with the season %s opens" % [wrong])
		w.source_shop.accept_load({"source_shop":damaged})
		ck(counts.call()==before and not shop.buy(109892,1).ok,"and keeps the counts")
	w.source_shop.accept_load({"source_shop":state})
	ck(shop.buy(109822,1).ok and int(file_shop()[SEASON.SAVE_KEY])==10,"the next purchase saves it whole")

func closing() -> void:
	var page: RefCounted=controller.dungeon_window()
	await refresh_shop()
	await tap(area(card_node(109742,"Btn_Tooltip")),"the magnifier")
	await frames()
	ck(controller.item_tooltip_is_open(),"an item's information opens")
	await capture("05_information")
	const BACK=preload("res://scripts/ui/back_key.gd")
	BACK.step(h);await frames()
	ck(not controller.item_tooltip_is_open() and window_open().is_open(),"the back key closes it first")
	await tap(area(card_node(109822,"Btn_Buy")),"a card")
	await frames()
	ck(window_open().calculator.is_open(),"the keypad")
	BACK.step(h);await frames()
	ck(not window_open().calculator.is_open() and window_open().is_open(),"then the keypad")
	BACK.step(h);await frames()
	ck(not window_open().is_open() and page.is_open() and page.tab=="orim" and seen(page_node(PAGE.P_ORIM+"Nd_OrimInfo_All")),"then the shop: the dungeon page is back")
	if not await open_shop():return
	page.refresh()
	ck(not seen(page_node(SHOP_BUTTON)),"a refresh of the page under it stays hidden")
	await tap(area(node_in(window_open()._scene,window_open()._out,"Nd_Shop/Btn_Close")),"the X")
	await frames()
	ck(not window_open().is_open() and seen(page_node(PAGE.P_ORIM+"Nd_OrimInfo_All")) and seen(page_node(SHOP_BUTTON)),"the X goes back to it too")
	if not await open_shop():return
	h._close_workspace()
	await frames()
	ck(not window_open().is_open() and not page.is_open(),"closing everything closes both")
	# The ordinary shop lists none of the season's 27 offers.
	h.open_shop()
	for i: int in 10:await process_frame
	var market: RefCounted=controller._shop_window
	var listed: Array=[]
	for tab: Dictionary in market.tabs:listed.append_array(tab.products)
	ck(market.is_open() and listed.size()>50 and not GOODS.any(func(good: Array) -> bool:return good[0] in listed) and not WITHHELD.any(func(id: int) -> bool:return id in listed),"the ordinary shop lists none of them: %d" % listed.size())
	h._close_workspace()
	await frames()

func without_parts() -> void:
	var page: RefCounted=await page_open()
	if not await open_shop():return
	window_open().shop._by_id[109732].asset=-1
	window_open()._stage()
	ck(window_open().is_open() and window_open().last_result.filled.cards==9 and window_open().last_result.filled.pictures==18,"a missing picture leaves its card")
	window_open()._close_requested()
	var pack: RefCounted=controller._pack
	var sha: String=pack.manifest_sha256
	page._season_shop=null
	pack.manifest_sha256="another"
	page.refresh()
	ck(page.is_open() and page_node(SHOP_BUTTON)==null and not page._open_season_shop().ok,"packs without the scenes: no button, and the page stays")
	pack.manifest_sha256=sha
	page._season_shop=null
	page.refresh()
	ck(page_node(SHOP_BUTTON)!=null,"with them it is there")
	var catalog: Variant=w.source_shop.catalog
	w.source_shop.catalog=null
	ck(SEASON.new(w).tabs().is_empty(),"nothing without the original rows")
	page._open_season_shop()
	ck(page.is_open() and seen(page_node(PAGE.P_ORIM+"Nd_OrimInfo_All")) and page_node(SHOP_BUTTON)==null and message()=="이용할 수 있는 시즌 상점이 없습니다.","an install that fails on the tap says so: "+message())
	w.source_shop.catalog=catalog
	h._close_workspace()
	await frames()
