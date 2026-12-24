extends SceneTree
## 거래소 축복받은 주문서 offers (scripts/exchange/trade523_market.gd).
## The original bless-listed trade scrolls (UITradeMarketAttrItemsByBless:
## 무기/갑옷 마법 주문서) are also sold blessed (bless 2) at exactly
## 100 다이아 per scroll, in 1/10/100 lots from a 10000-unit daily stock.
## Without the original definitions only the key/state rules are checked and
## the Main path is skipped. With the private pack
## (-- --source523-pack=<dir>) the real Main HUD opens Trade_All, the
## keypad search finds the blessed scrolls, the sell-list row opens their
## offers, and touches on a row and Btn_Yes buy one blessed scroll; the
## purchase, its diamond charge and the daily stock survive a disk reload.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_trade_window.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const MARKET=preload("res://scripts/exchange/trade523_market.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const D=preload("res://scripts/loot/patch523_monster_drops.gd")
const EXPECTED: Dictionary={137:"축복받은 무기 마법 주문서",138:"축복받은 갑옷 마법 주문서"}
var checks: int=0
var failures: Array[String]=[]
var skipped: String=""

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_rules()
	if SOURCE.rows("UITradeMarketCategory").is_empty() or SOURCE.rows(MARKET.BLESS_TABLE).is_empty():
		skipped="original 523 definitions not installed (run with -- --source523-pack=<dir>)"
	else:
		await _main()
	for failure: String in failures:printerr("TRADE523_BLESSED_SCROLLS_FAIL ",failure)
	print("TRADE523_BLESSED_SCROLLS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"main_checked":skipped.is_empty(),"skipped":skipped}, skipped.is_empty(), "Trade_All blessed scroll purchase on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _rules() -> void:
	check(MARKET.BLESSED_UNIT_PRICE==100 and MARKET.BLESSED_CODE==2,"blessed scrolls cost 100 다이아 each and are bless 2")
	check(MARKET._blessed_parts("bless:137:2:10")==PackedInt64Array([137,2,10]),"blessed listing key parses")
	for bad: String in ["bless:137:2","bless:137:2:010","bless:-1:2:1","bless:137:2:1:1","local:137","bless:a:2:1"]:
		check(MARKET._blessed_parts(bad).is_empty(),"malformed blessed key is refused: "+bad)
	check(MARKET._listing_parts("bless:137:2:1").is_empty(),"blessed keys never parse as ordinary local offers")
	var state: Dictionary=MARKET.fresh_state()
	state.approx_used={"bless:137:2":11,"local:366":1}
	check(MARKET.validate_state(state).is_empty(),"a blessed stock count is a valid saved trade state")
	check(MARKET._blessed_remaining(state.approx_used,137,2)==MARKET.BLESSED_DAILY_UNITS-11 and MARKET._blessed_remaining({},138,2)==MARKET.BLESSED_DAILY_UNITS,"daily blessed stock counts units per scroll")
	var market=MARKET.new()
	var lots: Array=market._blessed_rows(137,{"bless:137:2":MARKET.BLESSED_DAILY_UNITS-10},{"name":"축복받은 무기 마법 주문서","grade":1,"max_stack":10000})
	check(lots.map(func(r: Dictionary)->int:return int(r.bundle_size))==[1,10] and lots.all(func(r: Dictionary)->bool:return int(r.bundle_price)==int(r.bundle_size)*100 and float(r.unit_price)==100.0 and int(r.bless_raw)==2),
		"lots never exceed the remaining stock and every lot is 100 다이아 per scroll")

static func _list_key(window: RefCounted, member: String) -> String:
	for key: String in window._scrolls:
		if window._scrolls[key].get("member")==member:return key
	return ""

func _market_row_area(window: RefCounted, member: String, index: int, suffix: String) -> Control:
	var rows: Dictionary=window._scrolls.get(_list_key(window,member),{}).get("mounted",{})
	var scene: Node2D=rows.get(index)
	if not is_instance_valid(scene):return null
	for node: Node in scene.find_children("*","Node2D",true,false):
		if node.name!=suffix or not node.has_meta("source_button"):continue
		return node.get_meta("source_button")._input_area
	return null

func _touch(control: Control) -> void:
	var position: Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=7;event.pressed=pressed;event.position=position
		root.push_input(event,true)
		await process_frame

func _yes_button(window: RefCounted) -> Control:
	for button: Node in window._scene.find_children("Btn_Yes","Node2D",true,false):
		if button.has_meta("source_button") and button.is_visible_in_tree():return button.get_meta("source_button")._input_area
	return null

func _tap_menu_trade(hud: Node) -> void:
	hud.toggle_menu()
	for frame: int in range(3):await process_frame
	var tile: Control=hud.workspace.find_child("MenuTile_exchange",true,false)
	check(is_instance_valid(tile) and tile.is_visible_in_tree(),"actual Main menu has the exchange touch target")
	if is_instance_valid(tile):
		hud.menu_scroll_view.ensure_control_visible(tile)
		await process_frame
		await _touch(tile)

func _main() -> void:
	root.size=Vector2i(2048,919)
	var w: Node=(load("res://Main.tscn") as PackedScene).instantiate()
	root.add_child(w);current_scene=w;w.set_process(false);w.save_timer=-100000
	check(load("res://tests/qa_class_selection.gd").enter_game(w),"Main enters with the original definitions")
	w.player.set_physics_process(false);w.field_population.set_process(false)
	await process_frame
	await _tap_menu_trade(w.hud)
	var controller: Node=w.hud.original_main_ui_controller
	var window: RefCounted=controller.feature_window("trade")
	if not is_instance_valid(window) or not window.is_open():
		check(false,"actual HUD opens the original market");w.queue_free();await process_frame;return
	var market: RefCounted=window.market
	check(market.blessed_item_ids()==EXPECTED.keys(),"the original bless-listed trade scrolls are offered blessed: "+str(market.blessed_item_ids()))
	var names: Dictionary={}
	for id: int in EXPECTED:
		var info: Dictionary=market.blessed_item(id)
		names[id]=str(info.get("record",{}).get("name",""))
		check(str(info.get("name",""))==EXPECTED[id] and int(info.get("record",{}).get("source_bless_raw",0))==2 and int(info.get("record",{}).get("source_item_class_id",0))==id,"#%d is the exact blessed ItemClass stack: %s" % [id,str(info.get("name",""))])
		var offers: Array=market.blessed_listings(id)
		check(offers.map(func(r: Dictionary)->int:return int(r.bundle_size))==[1,10,100] and offers.all(func(r: Dictionary)->bool:return int(r.bundle_price)==int(r.bundle_size)*100 and not bool(r.approx)),"#%d sells 1/10/100 scrolls at 100 다이아 each" % id)
		check(market.listings(id).size()==1 and int(market.listings(id)[0].bundle_size)==100 and int(market.listings(id)[0].get("bless_raw",1))==1,"#%d ordinary lot is unchanged" % id)
		check(market.top_of(market.category_of(id))==41 and market.category_name(market.category_of(id))=="주문서","#%d stays in the original 소모품/주문서 category" % id)
		var in_category: Array=market.search(market.category_of(id)).filter(func(r: Dictionary)->bool:return int(r.item_class_id)==id)
		check(in_category.size()==2 and in_category.any(func(r: Dictionary)->bool:return int(r.get("bless_raw",1))==2 and str(r.name)==EXPECTED[id] and int(r.count)==3),"#%d category browse lists ordinary and blessed rows" % id)
	print("TRADE523_BLESSED_SCROLLS_ITEMS ",JSON.stringify(names))
	w.inventory["다이아"]=100000
	check(w._save_game(true)==OK,"test wallet saved")
	var before: Dictionary={}
	for id: int in EXPECTED:before[id]=int(w.inventory.get(names[id],0))
	# Real keypad search -> sell-list touch -> listing touch -> Btn_Yes touch.
	window._open_keypad();await process_frame
	window._editor.text="축복받은"
	var searched: Dictionary=window._apply_query()
	var items: Array=window._view.get("items",[])
	check(searched.get("handled",false) and items.size()==2 and items.all(func(r: Dictionary)->bool:return int(r.get("bless_raw",1))==2),"name search 축복받은 lists the two blessed scrolls: "+str(items.map(func(r: Dictionary)->String:return str(r.name))))
	var index: int=items.find_custom(func(r: Dictionary)->bool:return int(r.item_class_id)==137)
	var sell_list: Control=_market_row_area(window,WINDOW.ITEM_ROW,index,"Btn_SellList")
	if is_instance_valid(sell_list):await _touch(sell_list)
	check(window.result_item==137 and window.result_bless==2 and window._view.get("listings",[]).size()==3,"actual sell-list touch opens the blessed offers")
	var one: Control=_market_row_area(window,WINDOW.RESULT_ROW,0,"Btn_Normal")
	if is_instance_valid(one):await _touch(one)
	check(window.popup=="buy" and window.popup_key=="bless:137:2:1","actual offer touch opens the purchase popup for one blessed scroll")
	var yes: Control=_yes_button(window)
	check(is_instance_valid(yes),"purchase confirmation is visible")
	# The quote is affordable. Change only the live bag after it is shown.
	# Use a separate physical receipt for the new scroll, never a fake save.
	var bag: Object=w.hud.lineage_inventory_ui
	var snapshot: String=FileAccess.get_sha256(w.save_path())
	var receipts: Dictionary=w.item_instances.duplicate(true)
	var free: int=bag._slot_capacity()-bag._project_entries(w.inventory,w.item_instances,w.ui_preferences.get("item_locks",{}),{},{}).size()
	check(free>0,"room for a new scroll before filling the bag")
	# Probe an exact-limit lot on a detached grant before the UI attempts.
	var free_units: int=w._carrying_capacity()*w.carried_weight.scale-w.carried_weight.total(w.inventory,w.item_weight_index)
	var added: int=w.carried_weight.unit(names[137],w.item_weight_index)
	var grant: Array=[{"item_class_id":137,"amount":1,"bless_raw":2,"enchant":0}]
	var supplier: Dictionary={"kind":"trade523_local","listing_key":"bless:137:2:1","bundle_size":1,"bundle_price":100,"bless_raw":2}
	var exact_points: int=w.carried_weight.points(free_units-added)
	if free_units>=added and exact_points*w.carried_weight.scale==free_units-added:
		w.item_weight_index["QA unit"]=1
		w.inventory["QA unit"]=exact_points
		check(w.stage_source_item_grants(grant,supplier,true).get("ok",false),"exact weight limit accepted")
		w.inventory["QA unit"]+=1
		check(not w.stage_source_item_grants(grant,supplier,true).get("ok",false),"one extra point refused")
		w.inventory.erase("QA unit")
		w.item_weight_index.erase("QA unit")
	for problem: String in ["slots","weight"]:
		if problem=="slots":
			for i: int in free:w.inventory["[원본 보상] QA"+str(i)]=1
		else:w.inventory["QA overweight"]=w._carrying_capacity()+1
		if is_instance_valid(yes):await _touch(yes)
		check(window.popup=="" and market.diamonds()==100000 and int(w.inventory.get(names[137],0))==int(before[137]) and w.item_instances==receipts,problem+" changed after quote: confirm closes without granting or charging")
		check(market.blessed_listings(137)[0].remaining==MARKET.BLESSED_DAILY_UNITS and FileAccess.get_sha256(w.save_path())==snapshot,problem+" refusal preserves stock and save")
		if problem=="slots":
			for i: int in free:w.inventory.erase("[원본 보상] QA"+str(i))
		else:w.inventory.erase("QA overweight")
		one=_market_row_area(window,WINDOW.RESULT_ROW,0,"Btn_Normal")
		if is_instance_valid(one):await _touch(one)
		yes=_yes_button(window)
		check(is_instance_valid(yes) and window.popup_key=="bless:137:2:1","same offer can be opened again after "+problem+" refusal")
	if is_instance_valid(yes):await _touch(yes)
	check(int(w.inventory.get(names[137],0))==int(before[137])+1 and market.diamonds()==100000-100,"one blessed weapon scroll for exactly 100 다이아")
	var record: Dictionary=w._find_catalog_item_record(names[137])
	check(int(record.get("source_bless_raw",0))==2 and int(record.get("source_item_class_id",0))==137,"the bag holds the blessed stack, not the ordinary scroll")
	# A 10-scroll lot of the armour scroll through the same popup.
	window._reset_search();window._item_pressed(138,2)
	window._bought_at-=window.AFTER_PURCHASE_MSEC # a moment after the last purchase
	window._listing_pressed("bless:138:2:10")
	var bought: Dictionary=window._buy_confirmed()
	check(bought.get("ok",false) and int(w.inventory.get(names[138],0))==int(before[138])+10 and market.diamonds()==100000-100-1000,"ten blessed armour scrolls for 1000 다이아: "+str(bought))
	check(market.blessed_listings(137)[0].remaining==MARKET.BLESSED_DAILY_UNITS-1 and market.blessed_listings(138)[0].remaining==MARKET.BLESSED_DAILY_UNITS-10 and market.listings(137).size()==1,"blessed stock counts units and leaves the ordinary lot")
	var wallet: int=market.diamonds()
	w.inventory["다이아"]=50
	check(not market.quote_buy("bless:137:2:1").get("ok",false) and not market.buy("bless:137:2:1").get("ok",false) and int(w.inventory.get(names[137],0))==int(before[137])+1,"too few diamonds buys nothing")
	check(not market.buy("bless:137:3:1").get("ok",false) and not market.buy("bless:137:2:5").get("ok",false) and not market.buy("bless:366:2:1").get("ok",false),"other bless states, lot sizes and items cannot be bought")
	w._load_game(true)
	check(market.diamonds()==wallet and int(w.inventory.get(names[137],0))==int(before[137])+1 and int(w.inventory.get(names[138],0))==int(before[138])+10,"blessed scrolls and the charge survive a disk reload")
	check(int(w._find_catalog_item_record(names[138]).get("source_bless_raw",0))==2,"reloaded armour stack is still blessed")
	check(market.blessed_listings(138)[0].remaining==MARKET.BLESSED_DAILY_UNITS-10,"daily blessed stock survives reload")
	window._close_requested()
	w.queue_free();await process_frame
