extends RefCounted
## The original 523 shop window: Shop_All (frame, 상점/보관함 tabs, mileage,
## close) with its Shop_Tab_List page. Every listed product of the original
## market is one original Shop_List_Slot card (title, original product
## picture, price) laid out two per column in the page's horizontal ListView,
## as the client's Shop_List_SlotSet does.
## Tabs: the original BM shop categories (MarketDisplayCategoryType rows with
## DisplayOnBmShopCategory, in DisplayOrder, named by their DescID) in the
## page's Tab_1 bar; each tab is a copy of the page's own original tab button
## (Tab_2 Panel_Recommend: Btn_Normal / Btn_Pressed with its Label) and lists
## the products MarketDisplay files under that category (DisplayIndex order).
## A category with no sold product has no tab.
## Tapping a card quotes the offer (world.source_shop), opens the original
## quantity keypad (Common_Calculator), asks once more with the total
## (_purchase_review) and buys with game currency only (다이아
## etc.; no real payment): the goods go into the bag in the same save, or stay
## in the 보관함 when the bag cannot take them (TWILIGHT 근사: the offline game
## receives the order box at once). Dragging a card scrolls the list (the
## button router forwards the finger to the list).
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const Calculator=preload("res://scripts/ui/original_ui/source_main_calculator.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const CashMarket=preload("res://scripts/shop/source523_cash_market.gd")
const GenderChange=preload("res://scripts/characters/gender_change523.gd")
const Runtime=preload("res://scripts/shop/source523_shop_runtime.gd")
const Tickets=preload("res://scripts/shop/source523_inventory_tickets.gd")
const Router=preload("res://scripts/ui/original_ui/source_button_router.gd")
const Store=preload("res://scripts/ui/original_ui/source_main_store_window.gd")
const ROOT="UI/Shop/Shop_All.csb"
## The shop's pages, the largest first: two that are not decoded yet are read
## beside the first reading of the offers.
const ROOT_PAGES: Array[String]=["UI/UI_Resource/Atlas_Hud.png","UI/UI_Resource/Atlas_Common.png","UI/UI_Resource/Atlas_Texture.png","UI/UI_Resource/Atlas_Shop.png"]
const TAB_LIST="UI/Shop/Shop_Tab_List.csb"
const CARD="UI/Shop/Shop_List_Slot.csb"
const SET="UI/Shop/Shop_List_SlotSet.csb"
const CLOSE=324
const TAB_PROJECT=9504
const ROOT_SCOPE: Array[int]=[22568,22140,21740,21404,21068,20728,20348,19968,14432,9812,8324,TAB_PROJECT,CLOSE]
const MILEAGE_TEXT=8380
const SHOP_TAB_NORMAL=16604
const SHOP_TAB_PRESSED=14484
const STORAGE_TAB_NORMAL=12376
const STORAGE_TAB_PRESSED=10248
const STORAGE_NEW=9868
## The vertical order list uses Shop_List_Storage when its exact record is
## available. Older selections retain the two-card layout as a fallback.
const Row=preload("res://scripts/ui/original_ui/source_market_storage_row.gd")
var _storage_reads: Dictionary={}
var _storage_selection: String=""
var _vertical: bool=false
const STORAGE_PROJECT=9256
const STORAGE="UI/Shop/Shop_Tab_Storage.csb"
const STORAGE_SCOPE: Array[int]=[13888,13564,10876,6620,532]
const STORAGE_ITEMS=13564
const STORAGE_LIST=144
const STORAGE_LIST_WIDTH: float=1167.0
const STORAGE_COUNT=12184
const STORAGE_ALL=10932
const STORAGE_ALL_LABEL=10980
const STORAGE_TAB_ON=8480
const STORAGE_TAB_OFF=7016
const STORAGE_TAB_NEW=6684
const STORAGE_EMPTY=532
## Img_Line_1, Bg, ListView. The page's left column (Img_Line_2 over the
## Tab_2 / Shop_Tab_Recommend side list, 276 wide) is not mounted: this game
## has no side list, so the column was an empty space (user list 2026-11-21
## #14 "상점 탭 왼쪽 빈 공간 삭제"). The tab bar, line, frame and card list move
## left by its width and the tab bar / card list use that width; the line and
## the dark background grow by it, so every card column lies on them.
const PAGE_SCOPE: Array[int]=[41516,32588,32156]
const LEFT_COLUMN: float=276.0
const SHIFTED: Array[int]=[41516,32588,32156,30896]
## Img_Line_1 and Bg (scale-9), authored size + LEFT_COLUMN.
const WIDENED: Dictionary={41516:Vector2(920.0+LEFT_COLUMN,19.0),32588:Vector2(904.0+LEFT_COLUMN,474.0)}
const LIST=32156
const LIST_SIZE:=Vector2(900.0+LEFT_COLUMN,470)
## The category tab bar (empty ListView) and the page's own tab button.
const TAB_BAR=30896
const TAB_BAR_WIDTH: float=910.0+LEFT_COLUMN
const TAB_SAMPLE_LIST=32900
const TAB_SAMPLE=36504
const TAB_NORMAL=38396
const TAB_PRESSED=36556
const TAB_NORMAL_LABEL=38836
const TAB_PRESSED_LABEL=36956
const TAB_ICONS: Array[int]=[38448,36612]
## Panel_Recommend's centre (Cocos) in its 65-high bar and its width.
const TAB_CENTRE:=Vector2(69.0,40.0)
const TAB_PITCH: float=138.0
const MARKET="MarketPurchase_Korean"
## Card nodes (Shop_List_Slot.csb).
const CARD_SCOPE: Array[int]=[11556,10324,4020]
const BUY=11556
const PRICE=11632
## Btn_Buy/Icon beside the price: the picture of the currency the offer is paid
## with (payment_asset). The card's own gold coin is only its editor sample.
const PAYMENT_ICON=11964
const PICTURE=10376
const TITLE=4072
const HIDDEN_TEXTS: Array[int]=[13448,13072,12296]
## The card's own unavailable state, Nd_Slot_Off (dark cover, lock picture and
## Text_Center), authored hidden. It is mounted for a product this character
## can not buy again, with the client's label UITextData_Korean 54752.
const SLOT_OFF=1168
const SLOT_OFF_COUNT=1636
const SLOT_OFF_TEXT=1232
const PURCHASED_DESC: int=54752
## What a shop card tells before the tap (market_card523.gd): Nd_Number the
## purchase count, Nd_Mileage the 마일리지 it adds, Nd_Time the end of the sale,
## Nd_Slot_Off a missing level or a used-up count, Btn_Tooltip the detail popup.
## 미확인: that the client uses Nd_Slot_Off for a missing level.
const CardInfo=preload("res://scripts/shop/market_card523.gd")
const NUMBER=9708
const NUMBER_TEXT=9760
const MILEAGE=8172
const CARD_MILEAGE_TEXT=8224
const TIME=240
const TIME_TEXT=296
const TOOLTIP=2900
const TITLE_WIDTH: float=270.0
const LEVEL_REASON: String="구매 레벨이 부족합니다"
const LIMIT_REASON: String="계정 구매 한도를 초과합니다"
## Loaded on the first tap, so the shop itself does not wait for it.
const DETAIL_SCRIPT: String="res://scripts/ui/original_ui/source_main_shop_detail_popup.gd"
const REFRESH_SECONDS: float=60.0
## "구매 하겠습니까?"
const ASK_TEXT: int=102
## Shop_List_SlotSet: column width and the two card centres (Cocos y up).
const COLUMN_WIDTH: float=294.0
const CARD_X: float=147.0
const CARD_Y: Array[float]=[346.0,121.0]
## Space kept between a list cut back to the screen and the screen edge.
const LIST_EDGE_MARGIN: float=8.0
## The runtime's refusal for an unaffordable price, and the client's line.
const SHORT_REASON: String="구매 재화가 부족합니다"
const DIAMOND: String="다이아"
const DIAMOND_SHORT_DESC: int=268491
## Card columns built beyond each edge of the list's view (the list is
## virtual: every product keeps its column, only those near the view exist);
## columns past KEEP_COLUMNS are freed.
const BUILD_COLUMNS: int=2
const KEEP_COLUMNS: int=4
signal closed
var _pack: RefCounted
var _hud: WeakRef
var _panel: WeakRef
var _parent: WeakRef
var _scene: Node2D
var _content: Node2D
var _scroll: float=0.0
var _scroll_min: float=0.0
var _drag: bool=false
var _moved: float=0.0
## [{id, order, name, products: [purchase id]}] of this opening.
var tabs: Array=[]
var tab: int=0
var _tab_content: Node2D
## Tab index -> its built button, for a tab change in the open window.
var _tab_buttons: Dictionary={}
var _first_opening: bool=true
var _tab_scroll: float=0.0
var _tab_scroll_min: float=0.0
var _tab_moved: float=0.0
var calculator: RefCounted=Calculator.new()
## The 상품 상세 popup (source_main_shop_detail_popup.gd), null until used.
var detail: RefCounted
## Product index -> what its built card shows of the rules (_card_facts).
var _shown_facts: Dictionary={}
var _clock: Timer
## The current tab's products (every one; no cap) and the built cards
## (product index -> scene).
var products: Array[Dictionary]=[]
var _cards: Dictionary={}
var card_builds: int=0
## A tab change builds the columns in view; those beyond follow card by card.
var _filling: bool=false
## The card's record while cards are built, read once for all of them.
var _card_tree: Dictionary={}
var last_purchase: Dictionary={}
var _receipt_cache: Dictionary={}
## AssetView.AssetId -> resolved currency picture of this opening.
var _payment_pictures: Dictionary={}
var _receipt: Control
## Only the newest question may pay, once.
var _purchase_ticket: int=0
## True while the 보관함 tab (Shop_Tab_Storage) is shown; its pending orders.
var storage: bool=false
var orders: Array=[]
var last_claim: Dictionary={}
var last_result: Dictionary={}

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in [ROOT,TAB_LIST,CARD]:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_shop_window_member_missing","member":member}
	_pack=pack
	_hud=weakref(hud)
	calculator.configure(pack)
	return {"ok":true,"configured":true,"set_member":SET}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

## --- 상점 이벤트 panels -----------------------------------------------------------
## 데일리 상품 (Shop_Tab_List_Daily), 랭킹 이벤트 (Panel_Rank / Shop_Tab_Rank),
## 판도라 빙고 (Btn_Bingo) and 누적 구매 보상 (Node_Box) are event panels the
## client shows only while their event runs. The pack has no reward or
## schedule table for the first three (SiegeBingo is the siege bingo);
## CumulativePurchase / CumulativePurchaseStep name six Reward steps per season
## but no purchase amount per step, and every season has ended (EndTimeID in
## DateTimes_Korean). The panels stay unmounted, as in the client between
## events. Opening the shop posts no line about them: Shop_All has none, and
## a TWILIGHT status message lay over the cards' price row (2026-12-22).
const PROJECTION=preload("res://scripts/loot/current523_native_item_projection.gd")

## The cumulative-purchase seasons: [{id, name, start, end}] (yyyymmddhhmm).
static func cumulative_seasons() -> Array:
	var seasons: Array=[]
	for row: Dictionary in DEF.rows("CumulativePurchase"):
		seasons.append({"id":int(row.get("ID",0)),"name":str(row.get("Name","")),
			"start":PROJECTION.date_value(DEF.row("DateTimes_Korean",int(row.get("StartTimeID",0)))),
			"end":PROJECTION.date_value(DEF.row("DateTimes_Korean",int(row.get("EndTimeID",0)))),
			"steps":DEF.rows_matching("CumulativePurchaseStep","CumulativePurchaseID",{int(row.get("ID",0)):true}).size()})
	return seasons

static func now_stamp() -> int:
	var t: Dictionary=Time.get_datetime_dict_from_system()
	return int("%04d%02d%02d%02d%02d" % [int(t.year),int(t.month),int(t.day),int(t.hour),int(t.minute)])

## Runs `build` (the panel's list), the first time beside the pages' decoding.
func prepare(build: Callable) -> void:
	if _first_opening and _pack!=null and _pack.has_method("with_required_pages"):_pack.with_required_pages(ROOT_PAGES,build)
	else:build.call()
	_first_opening=false

func open(parent: Node, panel: Control) -> Dictionary:
	if not is_instance_valid(parent) or not is_instance_valid(panel):return _fail("source_shop_window_host_unavailable")
	_parent=weakref(parent)
	_panel=weakref(panel)
	_scroll=0.0
	_tab_scroll=0.0
	# The panel keeps its listed offers while nothing they depend on changes;
	# their tabs are kept with them.
	var listing: Variant=panel.get("market_listing")
	if not listing is Dictionary or listing.is_empty():tabs=tabs_of(served_entries(panel.get("entries")))
	else:
		if not listing.has("tabs"):listing["tabs"]=tabs_of(served_entries(panel.get("entries")))
		tabs=listing.tabs
	tab=0
	storage=false
	# Opened again while open: over whatever was opened since.
	if is_open() and _scene.get_parent()==parent:parent.move_child(_scene,-1)
	return _stage(true)

func refresh() -> Dictionary:
	return _stage() if is_open() else {"ok":true,"handled":false}

func close() -> void:
	if is_instance_valid(_receipt) and not _receipt.is_queued_for_deletion():_receipt.dismiss()
	_receipt=null
	_receipt_cache.clear()
	_payment_pictures.clear()
	_storage_reads.clear()
	_storage_selection=""
	calculator.close()
	if detail!=null:detail.close()
	_shown_facts.clear()
	var previous: Node2D=_scene
	_scene=null
	_content=null
	_tab_content=null
	_tab_buttons.clear()
	_stop_filling()
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

## The listed market entries of the current tab, in MarketDisplay order.
func _products() -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	var panel: Object=_panel.get_ref() if _panel!=null else null
	if panel==null:return result
	if tabs.is_empty():
		# No category rows (definitions unavailable): every listed product.
		for entry: Dictionary in panel.get("entries"):
			if str(entry.get("source_table",""))!=MARKET:continue
			result.append(entry)
		return result
	if tab<0 or tab>=tabs.size():return result
	var by_id: Dictionary={}
	for entry: Dictionary in panel.get("entries"):
		if str(entry.get("source_table",""))==MARKET:by_id[int(entry.id)]=entry
	for id: int in tabs[tab].products:
		if by_id.has(id):result.append(by_id[id])
	return result

## The market entries this game's server sells (world.source_shop.served_here):
## an offer of another server group (e.g. new-server event rows) is not listed.
func served_entries(entries: Array) -> Array:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var runtime: Object=hud.get_parent().get("source_shop") if hud!=null and hud.get_parent()!=null else null
	if runtime==null or not runtime.has_method("served_here"):return entries
	return entries.filter(func(entry: Variant) -> bool: return not entry is Dictionary or str(entry.get("source_table",""))!=MARKET or runtime.served_here(int(entry.id)))

## Original BM shop categories holding at least one of `entries` (the market
## rows the shop panel lists), each with its products in DisplayIndex order.
static func tabs_of(entries: Array) -> Array:
	var listed: Dictionary={}
	for entry: Variant in entries:
		if entry is Dictionary and str(entry.get("source_table",""))==MARKET:listed[int(entry.id)]=true
	var by_category: Dictionary={}
	for row: Dictionary in DEF.rows("MarketDisplay"):
		var id: int=int(row.get("PurchaseID",0))
		if not listed.has(id):continue
		var category: int=int(row.get("DisplayCategoryTypeID",0))
		if not by_category.has(category):by_category[category]=[]
		by_category[category].append([int(row.get("DisplayIndex",0)),int(row.get("ID",0)),id])
	var result: Array=[]
	for row: Dictionary in DEF.rows("MarketDisplayCategoryType"):
		var category: int=int(row.get("ID",0))
		if row.get("DisplayOnBmShopCategory")!=true or not by_category.has(category):continue
		var shown: Array=by_category[category]
		shown.sort()
		var listed_ids: Array[int]=[]
		for item: Array in shown:
			if not listed_ids.has(int(item[2])):listed_ids.append(int(item[2]))
		result.append({"id":category,"order":int(row.get("DisplayOrder",0)),"name":_label(int(row.get("DescID",0)),str(row.get("Name",""))),"products":listed_ids})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order<b.order or (a.order==b.order and a.id<b.id))
	return result

static func _label(desc_id: int, fallback: String) -> String:
	var text: String=str(DEF.row("DescData_Korean",desc_id).get("Description","")) if desc_id>0 else ""
	return text.strip_edges() if not text.strip_edges().is_empty() else fallback

## Touches go by tree order, the last window first (source_main_hud
## _collect_native_buttons): a shop staged again stays below what was opened
## over it (draw screen, keypad, detail) instead of taking its touches.
static func _keep_place(parent: Node, next: Node2D, previous: Node2D) -> void:
	if is_instance_valid(previous) and previous.get_parent()==parent:parent.move_child(next,previous.get_index())

## `opening`: the columns in view stand at once, those beyond follow card by
## card (as after a tab change); a window staged again stands whole.
func _stage(opening: bool=false) -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var panel: Object=_panel.get_ref() if _panel!=null else null
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if parent==null or panel==null or hud==null:return _fail("source_shop_window_host_unavailable")
	var world: Object=hud.get_parent()
	if storage:return _stage_storage(parent,panel,world)
	var bindings: Dictionary={CLOSE:{"role":"button","activate":Callable(self,"_close_requested")},SHOP_TAB_NORMAL:{"role":"button","visible":false,"activate":Callable(self,"_shop_requested")},SHOP_TAB_PRESSED:{"role":"button","visible":true,"activate":Callable(self,"_shop_requested")},STORAGE_TAB_NORMAL:{"role":"button","visible":true,"activate":Callable(self,"_storage_requested")},STORAGE_TAB_PRESSED:{"role":"button","visible":false,"activate":Callable(self,"_storage_requested")},STORAGE_NEW:{"visible":_pending_orders(world).size()>0}}
	bindings[MILEAGE_TEXT]={"role":"source_text","text":str(int(world.get("inventory").get("마일리지",0))) if world!=null else "0"}
	var page_bindings: Dictionary={LIST:{"role":"source_list","row_offsets":[],"input":Callable(self,"_list_input")}}
	var page_roots: Array[int]=PAGE_SCOPE.duplicate()
	if not tabs.is_empty():
		page_roots.append(TAB_BAR)
		page_bindings[TAB_BAR]={"role":"source_list","row_offsets":[]}
	var page_tree: Dictionary=_pack.scene(TAB_LIST).get("nodeTree",{})
	var page_scope: Array[int]=_subtree(page_tree,page_roots)
	_consume_touch(page_tree,PAGE_SCOPE,page_bindings)
	for offset: int in WIDENED:
		page_bindings[offset]=page_bindings.get(offset,{})
		page_bindings[offset]["size"]=WIDENED[offset]
	bindings[TAB_PROJECT]={"role":"project","visible":true,"source_node_offsets":page_scope,"bindings":page_bindings}
	var root_tree: Dictionary=_pack.scene(ROOT).get("nodeTree",{})
	_consume_touch(root_tree,ROOT_SCOPE,bindings)
	var root_scope: Array[int]=_subtree(root_tree,ROOT_SCOPE)
	var next:=Scene.new()
	var result: Dictionary=next.configure_nodes(_pack,ROOT,root_scope,bindings)
	if not result.get("ok",false):next.free();return result
	var page: Dictionary=next.project_player([TAB_PROJECT])
	if not page.get("ok",false):next.free();return page
	for offset: int in SHIFTED:
		var moved: Variant=page.player.get("source_nodes").get(offset)
		if moved is Node2D:(moved as Node2D).position.x-=LEFT_COLUMN
		elif moved is Control:(moved as Control).position.x-=LEFT_COLUMN
	var list_node: Variant=page.player.get("source_nodes").get(LIST)
	var content: Variant=(list_node.get_meta("source_list_content") if list_node.has_meta("source_list_content") else null) if is_instance_valid(list_node) else null
	if not content is Node2D:next.free();return _fail("source_shop_window_list_content_missing")
	var tab_node: Variant=page.player.get("source_nodes").get(TAB_BAR)
	var tab_content: Variant=(tab_node.get_meta("source_list_content") if tab_node.has_meta("source_list_content") else null) if is_instance_valid(tab_node) else null
	var tab_buttons: Dictionary={}
	if tab_content is Node2D:
		for index: int in range(tabs.size()):
			var button: Dictionary=_tab_button(index,page_tree)
			if not button.get("ok",false):continue
			tab_content.add_child(button.scene)
			tab_buttons[index]=button.scene
	products=_products()
	var previous: Node2D=_scene
	next.position=Vector2(600.0,-337.5)
	parent.add_child(next)
	_keep_place(parent,next,previous)
	next.z_index=150
	_scene=next
	_content=content
	_tab_content=tab_content if tab_content is Node2D else null
	_tab_buttons=tab_buttons
	_stop_filling()
	orders=[]
	if _tab_content!=null:
		_tab_scroll_min=minf(0.0,fit_list(_tab_content,TAB_BAR_WIDTH)-TAB_PITCH*float(tabs.size()))
		_tab_scroll=clampf(_tab_scroll,_tab_scroll_min,0.0)
		_tab_content.position.x=_tab_scroll
	_fit_cards()
	_cards.clear()
	_shown_facts.clear()
	_sync_cards(0 if opening else BUILD_COLUMNS)
	if opening:_fill_later()
	_start_clock()
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	return _report()

func _report() -> Dictionary:
	last_result={"ok":true,"handled":true,"member":ROOT,"cards":products.size(),"built_cards":_cards.size(),"tabs":tabs.size(),"tabs_built":_tab_buttons.size(),"tab":tab,"tab_name":str(tabs[tab].name) if tab<tabs.size() else ""}
	return last_result

func _fit_cards() -> void:
	var content: Node2D=_content
	var columns: int=ceili(float(products.size())/2.0)
	_scroll_min=minf(0.0,fit_list(content,LIST_SIZE.x)-COLUMN_WIDTH*float(columns))
	_scroll=clampf(_scroll,_scroll_min,0.0)
	content.position.x=_scroll

## Another tab in the open window: the frame and the tab bar stay, only the two
## tab marks and the cards change. False when the open window cannot do it.
func _switch_tab(before: int) -> bool:
	if storage or not is_instance_valid(_content) or not is_instance_valid(_tab_buttons.get(before)) or not is_instance_valid(_tab_buttons.get(tab)):return false
	var world: Object=_hud.get_ref().get_parent()
	for index: int in [before,tab]:
		var on: bool=index==tab
		_tab_buttons[index].set_bound_visible(TAB_NORMAL,not on)
		_tab_buttons[index].set_bound_visible(TAB_PRESSED,on)
	_scene.set_bound_text(MILEAGE_TEXT,str(int(world.get("inventory").get("마일리지",0))))
	_scene.set_bound_visible(STORAGE_NEW,_pending_orders(world).size()>0)
	products=_products()
	for card: Variant in _cards.values():
		if is_instance_valid(card):
			card.hide()
			card.queue_free()
	_cards.clear()
	_shown_facts.clear()
	_fit_cards()
	_sync_cards(0)
	_fill_later()
	return true

func _fill_later() -> void:
	_stop_filling()
	_filling=true
	Engine.get_main_loop().process_frame.connect(_fill)

## One card a frame until the columns beyond the view stand too.
func _fill() -> void:
	if not is_open() or storage or _sync_cards(BUILD_COLUMNS,1)==0:_stop_filling()

func _stop_filling() -> void:
	if _filling:Engine.get_main_loop().process_frame.disconnect(_fill)
	_filling=false
	_card_tree={}

## A clipped original list (Tab_1 tab bar, the card ListView) ends at the
## screen's edge when the 16:9 layout is wider than what the screen shows
## (Shop_All is authored wider than 1280): its clip is cut back to the shown
## width, so the list ends at a ListView edge as in the client and its last
## tab / column can be scrolled fully into view. Returns the width used.
static func fit_list(content: Node2D, nominal: float) -> float:
	var origin: Node=content.get_parent()
	var clip: Variant=origin.get_parent() if origin!=null else null
	if not clip is Control or not (clip as Control).is_inside_tree():return nominal
	var control: Control=clip
	var at: Transform2D=control.get_global_transform_with_canvas()
	var scale: float=absf(at.get_scale().x)
	if scale<=0.0:return nominal
	var shown: float=clampf((control.get_viewport_rect().end.x-at.origin.x)/scale-LIST_EDGE_MARGIN,TAB_PITCH,nominal)
	control.size.x=shown
	return shown

## Card columns [first, last] within `margin` columns of the list's view.
func card_columns(margin: int) -> Vector2i:
	var columns: int=ceili(float(products.size())/2.0)
	if columns==0:return Vector2i(0,-1)
	var first: int=floori(-_scroll/COLUMN_WIDTH)-margin
	var last: int=ceili((-_scroll+LIST_SIZE.x)/COLUMN_WIDTH)-1+margin
	return Vector2i(maxi(0,first),mini(columns-1,last))

## Builds the cards of columns within `margin` of the view, at most `limit`;
## frees far ones. Returns how many were built.
func _sync_cards(margin: int=BUILD_COLUMNS, limit: int=1000) -> int:
	if not is_instance_valid(_content) or storage:return 0
	var panel: Object=_panel.get_ref() if _panel!=null else null
	if panel==null:return 0
	var keep: Vector2i=card_columns(KEEP_COLUMNS)
	for index: Variant in _cards.keys():
		var column: int=int(index)/2
		if column>=keep.x and column<=keep.y:continue
		var old: Variant=_cards[index]
		_cards.erase(index)
		_shown_facts.erase(index)
		if is_instance_valid(old):
			old.hide()
			old.queue_free()
	var wanted: Vector2i=card_columns(margin)
	var built: int=0
	for column: int in range(wanted.x,wanted.y+1):
		for row: int in 2:
			var index: int=column*2+row
			if index>=products.size() or _cards.has(index):continue
			if built>=limit:return built
			if _card_tree.is_empty() and _pack!=null:_card_tree=_pack.scene(CARD).get("nodeTree",{})
			if _place_card(index,panel):built+=1
	if not _filling:_card_tree={}
	return built

func _place_card(index: int, panel: Object) -> bool:
	var card: Dictionary=_card(products[index],panel)
	if not card.get("ok",false):return false
	# Cards are centred on (147 + column*294, 346|121) in the SlotSet's
	# 294x466 panel; the panel's lower-left is the list's lower-left.
	@warning_ignore("integer_division")
	card.scene.position=Vector2(CARD_X+COLUMN_WIDTH*float(index/2),-CARD_Y[index%2])
	_content.add_child(card.scene)
	_cards[index]=card.scene
	_shown_facts[index]=card.get("facts",{})
	card_builds+=1
	return true

func _runtime() -> Object:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	return hud.get_parent().get("source_shop") if hud!=null and hud.get_parent()!=null else null

## The texts of offer `id` that depend on the rules, the character and the
## clock: {off, number, time, mileage}. `off` covers the card (Nd_Slot_Off).
func _card_facts(id: int) -> Dictionary:
	var runtime: Object=_runtime()
	var off: String=purchased_label() if _purchased(id) else ""
	if runtime==null:return {"off":off,"number":"","time":"","mileage":""}
	var state: Dictionary=CardInfo.state(runtime,id)
	if off.is_empty():
		if state.blocked_level:off=CardInfo.level_text(state)
		elif CardInfo.used_up(state):off=CardInfo.again_text(state) if int(state.again)>=0 else purchased_label()
	return {"off":off,"number":CardInfo.count_text(state),"time":CardInfo.end_text(state) if off.is_empty() else "",
		"mileage":"마일리지 "+Store.price_text(int(state.mileage)) if int(state.mileage)>0 else ""}

## Once a minute, and as soon as the finger is up again after a missed one.
func _start_clock() -> void:
	_clock=Timer.new()
	_clock.name="ShopCardClock"
	_clock.wait_time=REFRESH_SECONDS
	_clock.autostart=true
	_clock.timeout.connect(refresh_times)
	_scene.add_child(_clock)

## Cards whose level, count or time text changed are built again; a product
## whose sale ended leaves the list. The purchase still asks the rules itself.
func refresh_times() -> void:
	if not is_open() or storage:return
	if _drag or calculator.is_open():
		_clock.start(1.0)
		return
	if _clock.wait_time!=REFRESH_SECONDS:_clock.start(REFRESH_SECONDS)
	var panel: Object=_panel.get_ref() if _panel!=null else null
	if panel==null:return
	var runtime: Object=_runtime()
	if runtime!=null and products.any(func(entry: Dictionary) -> bool:return not runtime.served_here(int(entry.id))):
		_reopen_tabs(panel)
		return
	for index: int in _cards.keys():
		if _shown_facts.get(index)==_card_facts(int(products[index].id)):continue
		var old: Variant=_cards[index]
		if not _place_card(index,panel):continue
		if is_instance_valid(old):
			old.hide()
			old.queue_free()

func _reopen_tabs(panel: Object) -> void:
	var current: int=int(tabs[tab].id) if tab<tabs.size() else 0
	tabs=tabs_of(served_entries(panel.get("entries")))
	tab=0
	for index: int in tabs.size():
		if int(tabs[index].id)==current:tab=index
	_stage()

## The magnifier: what the offer gives and its limits, also on a covered card.
func open_detail(id: int) -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	if absf(_moved)>12.0:return {"ok":true,"ignored_after_drag":true}
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var runtime: Object=_runtime()
	if hud==null or parent==null or runtime==null:return _fail("source_shop_window_host_unavailable")
	if detail==null:
		var made: RefCounted=(load(DETAIL_SCRIPT) as Script).new()
		var ready: Dictionary=made.configure(_pack,hud)
		if not ready.get("ok",false):
			hud.call("_report_original_window_unavailable","상품 상세",ready)
			return ready
		detail=made
	return detail.open(parent,runtime,id)

## One category tab: a copy of the page's original tab button (Panel_Recommend
## of Tab_2) placed in slot `index` of the Tab_1 bar.
func _tab_button(index: int, tree: Dictionary) -> Dictionary:
	var on: bool=index==tab
	var name: String=str(tabs[index].name)
	var scope: Array[int]=_subtree(tree,[TAB_SAMPLE])
	var bindings: Dictionary={TAB_SAMPLE_LIST:{"role":"source_list","row_offsets":[TAB_SAMPLE]},
		TAB_NORMAL:{"role":"button","visible":not on,"activate":Callable(self,"select_tab").bind(index)},
		TAB_PRESSED:{"role":"button","visible":on,"activate":Callable(self,"select_tab").bind(index)},
		TAB_NORMAL_LABEL:{"role":"source_text","text":name},TAB_PRESSED_LABEL:{"role":"source_text","text":name}}
	for offset: int in TAB_ICONS:bindings[offset]={"visible":false}
	_consume_touch(tree,[TAB_SAMPLE],bindings)
	var scene:=Scene.new()
	var result: Dictionary=scene.configure_nodes(_pack,TAB_LIST,scope,bindings)
	if not result.get("ok",false):scene.free();return result
	var sample: Variant=scene.source_nodes.get(TAB_SAMPLE)
	if not sample is Node2D:scene.free();return _fail("source_shop_window_tab_sample_missing")
	# The sample's place inside its own scene (Node > Nd_List > Tab_2 list).
	# A clipping list's SourceClipRect is a Control (top-left origin, one list
	# height up): its offset belongs to the chain too.
	var at: Transform2D=Transform2D.IDENTITY
	var node: Node=sample
	while node!=null and node!=scene:
		if node is Node2D:at=(node as Node2D).transform*at
		elif node is Control:at=Transform2D(0.0,(node as Control).position)*at
		node=node.get_parent()
	scene.position=Vector2(TAB_CENTRE.x+TAB_PITCH*float(index),-TAB_CENTRE.y)-at.origin
	for offset: int in [TAB_NORMAL,TAB_PRESSED]:_forward_drag(scene,offset,Callable(self,"_tab_input"))
	return {"ok":true,"scene":scene}

func select_tab(index: int) -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	if absf(_tab_moved)>12.0:return {"ok":true,"ignored_after_drag":true}
	if index<0 or index>=tabs.size():return {"ok":true,"empty":true}
	if index==tab:return {"ok":true,"tab":tab}
	var before: int=tab
	tab=index
	_scroll=0.0
	return _report() if _switch_tab(before) else _stage()

func _tab_input(event: InputEvent) -> void:
	if not is_instance_valid(_tab_content):return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		if event.pressed:_tab_moved=0.0
		return
	var delta: float=0.0
	if event is InputEventScreenDrag:delta=event.relative.x
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT)!=0:delta=event.relative.x
	if delta==0.0:return
	var scale_x: float=absf(_tab_content.get_global_transform_with_canvas().get_scale().x)
	if scale_x>0.0:delta/=scale_x
	_tab_moved+=absf(delta)
	_tab_scroll=clampf(_tab_scroll+delta,_tab_scroll_min,0.0)
	_tab_content.position.x=_tab_scroll

## The button's finger drag goes to `input` (router meta; mouse GUI path).
static func _forward_drag(scene: Node2D, offset: int, input: Callable) -> void:
	var node: Variant=scene.source_nodes.get(offset)
	var button: Variant=node.get_meta("source_button") if is_instance_valid(node) and node.has_meta("source_button") else null
	if not is_instance_valid(button):return
	button.set_meta(Router.DRAG_META,input)
	var area: Variant=button.get("_input_area")
	if area is Control:Router.connect_list_input(area,input)

func _card(entry: Dictionary, panel: Object) -> Dictionary:
	return _card_for(entry,panel)

## `order` (보관함): the card shows that pending order and receives it.
func _card_for(entry: Dictionary, panel: Object, order: Dictionary={}) -> Dictionary:
	var id: int=int(entry.get("id",0))
	var row: Dictionary=entry.get("source_row",{})
	var title: String=str(panel.get("catalog").label(int(row.get("DescID",0)))) if panel.get("catalog")!=null and not row.is_empty() else str(entry.get("title",""))
	if title.is_empty():title=str(entry.get("title",""))
	var price: String=""
	var payment: Dictionary={}
	var catalog: Object=panel.get("catalog")
	if catalog!=null and order.is_empty():
		var quote: Dictionary=catalog.payment_quote(id,1)
		if quote.get("ok",false) and int(quote.get("total",0))>0:
			payment=_payment_picture(payment_asset(int(quote.unit_id),int(quote.class_id)))
			# The original Text_KRW is a number; the picture names the currency.
			price=preload("res://scripts/ui/korean_amount.gd").full(int(quote.total))
			if not payment.get("texture") is Texture2D or not PAYMENT_ICON in _pack.manifest.get("externally_bound_texture_nodes",{}).get(CARD,[]):
				price="%s %s"%[str(panel.call("_value_name",int(quote.unit_id),int(quote.class_id))),price]
	var action: Callable=Callable(self,"_buy").bind(id)
	if not order.is_empty():
		if title.is_empty():title=str(order.get("display_name",""))
		price="받기 · %d개" % maxi(1,int(order.get("quantity",1)))
		action=Callable(self,"claim").bind(str(order.get("id","")))
	var bindings: Dictionary={BUY:{"role":"button","activate":action},PRICE:{"role":"source_text","text":price,"visible":not price.is_empty()},TITLE:{"role":"source_text","text":title}}
	for offset: int in HIDDEN_TEXTS:bindings[offset]={"role":"static_source_text","visible":false}
	# The authored card declares a runtime-owned picture slot. Keep it
	# pending when the product has no verified image so the rest of the card
	# and its original purchase button can still be constructed.
	var picture_slot: bool = PICTURE in _pack.manifest.get("externally_bound_texture_nodes", {}).get(CARD, [])
	var picture: Dictionary = panel.call("_entry_image", entry) if picture_slot and not entry.is_empty() else {}
	bindings[PICTURE] = {"role":"source_asset_slot","visible":false} if picture_slot else {"visible":false}
	# Hidden until the currency's own picture is assigned: never another coin.
	if PAYMENT_ICON in _pack.manifest.get("externally_bound_texture_nodes",{}).get(CARD,[]):bindings[PAYMENT_ICON]={"role":"source_asset_slot","visible":false}
	else:bindings[PAYMENT_ICON]={"visible":false}
	var tree: Dictionary=_card_tree if not _card_tree.is_empty() else _pack.scene(CARD).get("nodeTree",{})
	var roots: Array[int]=CARD_SCOPE.duplicate()
	var facts: Dictionary=_card_facts(id) if order.is_empty() else {}
	if not facts.is_empty():
		roots.append(TOOLTIP)
		bindings[TOOLTIP]={"role":"button","activate":Callable(self,"open_detail").bind(id)}
		for part: Array in [[facts.number,NUMBER,NUMBER_TEXT],[facts.mileage,MILEAGE,CARD_MILEAGE_TEXT],[facts.time,TIME,TIME_TEXT]]:
			if str(part[0]).is_empty():continue
			roots.append(part[1])
			bindings[part[2]]={"role":"source_text","text":part[0]}
	if not str(facts.get("off","")).is_empty():
		roots.append(SLOT_OFF)
		bindings[SLOT_OFF]={"visible":true}
		bindings[SLOT_OFF_COUNT]={"role":"static_source_text","visible":false}
		bindings[SLOT_OFF_TEXT]={"role":"source_text","text":facts.off}
	var scope: Array[int]=_subtree(tree,roots)
	_consume_touch(tree,scope,bindings)
	var scene:=Scene.new()
	var result: Dictionary=scene.configure_nodes(_pack,CARD,scope,bindings)
	if not result.get("ok",false):scene.free();return result
	if payment.get("texture") is Texture2D and scene.set_bound_source_visual_result(PAYMENT_ICON,payment).get("ok",false):
		scene.set_bound_visible(PAYMENT_ICON,true)
	if picture.get("texture") is Texture2D:
		var owner: Dictionary=picture.duplicate()
		owner["ok"]=true
		var uploaded: Dictionary=scene.set_bound_source_visual_result(PICTURE,owner)
		if uploaded.get("ok",false):scene.set_bound_visible(PICTURE,true)
	for offset: int in [BUY,TOOLTIP]:_forward_drag(scene,offset,Callable(self,"_list_input"))
	_fit_title(scene,title)
	return {"ok":true,"scene":scene,"facts":facts}

## A name longer than the original title box (270) is drawn smaller.
static func _fit_title(scene: Node2D, title: String) -> void:
	var node: Variant=scene.source_nodes.get(TITLE)
	if not node is Node2D or not node.has_meta("source_text"):return
	var label: Object=node.get_meta("source_text")
	var width: float=(label.original_font as Font).get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,int(label.original_options.fontSize)).x
	if width>TITLE_WIDTH:(node as Node2D).scale*=TITLE_WIDTH/width

## The AssetView id of the picture the original gives payment (unit, class):
## Currency.AssetID (다이아 22192 Payment_Icn_Gem, 아데나 22162 Payment_Icn_Adena,
## 마일리지 47871 Payment_Icn_Mileage ...). An ItemClass (Unit 4) or
## IntangibleItemClass (Unit 34) payment is the Currency its CurrencyUnitClass
## row names; 0 unless exactly one does.
static func payment_asset(unit: int, class_id: int) -> int:
	var currency: int=class_id if unit==201 else 0
	if unit in [4,34]:
		var named: Dictionary={}
		for row: Dictionary in DEF.rows("CurrencyUnitClass"):
			if int(row.get("UnitID",0))==unit and int(row.get("ClassID",0))==class_id:named[int(row.get("CurrencyID",0))]=true
		if named.size()==1:currency=int(named.keys()[0])
	return int(DEF.row("Currency",currency).get("AssetID",0)) if currency>0 else 0

func _payment_picture(asset: int) -> Dictionary:
	if asset<=0:return {}
	if not _payment_pictures.has(asset):
		var picture: Dictionary=Images.resolve_asset_value(asset).duplicate()
		picture["ok"]=picture.get("texture") is Texture2D
		_payment_pictures[asset]=picture
	return _payment_pictures[asset]

func _purchased(id: int) -> bool:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var runtime: Object=hud.get_parent().get("source_shop") if hud!=null and hud.get_parent()!=null else null
	var state: Variant=runtime.get("state") if runtime!=null else null
	return state is Dictionary and CashMarket.purchase_completed(id,state)

static func purchased_label() -> String:
	var text: String=str(DEF.row("UITextData_Korean",PURCHASED_DESC).get("Description","")).strip_edges()
	return text if not text.is_empty() else "구매 완료"

## The most of offer `id` one purchase may hold, up to what the wallet pays:
## MAX entered the wallet's amount, which a 구매 한도 then refused ("계정 구매
## 한도를 초과합니다"). The shop's own quote decides; it accepts every amount
## below the limit, so the end is found by halving.
static func purchasable(runtime: Object, id: int, affordable: int) -> int:
	if affordable<=1 or bool(runtime.call("quote",id,affordable).get("ok",false)):return affordable
	var low: int=1
	var high: int=affordable
	while high-low>1:
		@warning_ignore("integer_division")
		var middle: int=(low+high)/2
		if bool(runtime.call("quote",id,middle).get("ok",false)):low=middle
		else:high=middle
	return low

func _buy(id: int) -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	if absf(_moved)>12.0:return {"ok":true,"ignored_after_drag":true}
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var parent: Object=_parent.get_ref() if _parent!=null else null
	if hud==null or parent==null:return _fail("source_shop_window_host_unavailable")
	var runtime: Object=hud.get_parent().get("source_shop")
	if runtime==null:return _fail("source_shop_window_runtime_missing")
	if _purchased(id):
		hud.call("show_message",CashMarket.PURCHASED_REASON)
		return {"ok":true,"refused":CashMarket.PURCHASED_REASON}
	# 클래스 성별 변경 is bought in its own window, also shown to a short wallet.
	if id==GenderChange.PURCHASE:return {"ok":true,"gender_change":hud.call("open_gender_change")}
	var quote: Dictionary=runtime.call("quote",id,1)
	if not quote.get("ok",false):
		var reason: String=str(quote.get("reason","구매할 수 없는 상품입니다"))
		if reason==SHORT_REASON:reason=shortage_text(id)
		elif reason in [LEVEL_REASON,LIMIT_REASON]:reason=_limit_text(runtime,id,reason)
		hud.call("show_message",reason)
		return {"ok":true,"refused":reason}
	var limit: int=purchasable(runtime,id,Store.affordable(quote,hud.get_parent()))
	if CashMarket.once_per_character(id):limit=mini(limit,1)
	limit=mini(limit,draw_limit(quote))
	if limit<1:
		var short: String=shortage_text(id)
		hud.call("show_message",short)
		return {"ok":true,"refused":short}
	var opened: Dictionary=calculator.open(parent,limit,Callable(self,"_purchase_review").bind(id))
	if opened.get("handled",false):return {"ok":true,"requested":id,"calculator":true,"maximum":limit}
	hud.call("_report_original_window_unavailable","구매 수량 입력",opened)
	return opened

## The rules' refusal with the level or the time it waits for.
static func _limit_text(runtime: Object, id: int, reason: String) -> String:
	var state: Dictionary=CardInfo.state(runtime,id)
	var known: String=CardInfo.level_text(state) if reason==LEVEL_REASON and state.blocked_level else CardInfo.again_text(state) if reason==LIMIT_REASON else ""
	return known if not known.is_empty() else reason

## How many of a draw offer one purchase may hold (`quote` is of one): MAX on
## the keypad entered what the wallet pays, which the draw owner then refused
## ("한 번에 110회까지 뽑을 수 있습니다"). Other offers are not limited here.
static func draw_limit(quote: Dictionary) -> int:
	var plan: Variant=quote.get("draw",{})
	var draws: int=0
	if plan is Dictionary:
		for grant: Variant in plan.get("grants",[]):draws+=int(grant.get("count",0))
	if draws<=0:return 1000000000
	@warning_ignore("integer_division")
	return maxi(1,Tickets.MAX_MARKET_DRAWS/draws)

## The refusal of an offer the wallet cannot pay: the client's own line for
## 다이아 (DescData 268491); other game currencies use the same sentence with
## their name (TWILIGHT 근사: the client text names only 다이아).
func shortage_text(id: int) -> String:
	var panel: Object=_panel.get_ref() if _panel!=null else null
	var catalog: Object=panel.get("catalog") if panel!=null else null
	var name: String=""
	if catalog!=null:
		var price: Dictionary=catalog.payment_quote(id,1)
		if price.get("ok",false):name=str(panel.call("_value_name",int(price.unit_id),int(price.class_id)))
	var original: String=str(DEF.row("DescData_Korean",DIAMOND_SHORT_DESC).get("Description","")).strip_edges()
	if original.is_empty():original="보유한 다이아가 부족하여 아이템을 구매할 수 없습니다."
	if name.is_empty() or name==DIAMOND:return original
	return original.replace(DIAMOND+"가",name+("이" if _has_final(name) else "가"))

static func _has_final(word: String) -> bool:
	var code: int=word.unicode_at(word.length()-1) if not word.is_empty() else 0
	return code>=0xAC00 and code<=0xD7A3 and (code-0xAC00)%28!=0

## One more question between the keypad and the payment (user decision
## 2026-12-24, a TWILIGHT choice: 523 has the line, not proof that its shop asks
## here): product, count, total price and, for a single item, what is given, in
## the original Common_MessageBox with UITextData_Korean 102.
func _purchase_review(amount: int, id: int) -> void:
	_purchase_ticket+=1
	if not is_open():return
	var hud: Object=_hud.get_ref()
	var panel: Object=_panel.get_ref()
	if hud==null or panel==null:return
	var quote: Dictionary=hud.get_parent().get("source_shop").call("quote",id,amount)
	if not quote.get("ok",false):
		var reason: String=str(quote.get("reason","구매할 수 없는 상품입니다"))
		hud.call("show_message",shortage_text(id) if reason==SHORT_REASON else reason)
		return
	hud.call("confirm_source_action","구매 확인",purchase_text(quote,panel),"구매",Callable(self,"_purchase_confirmed").bind(amount,id,_terms(quote),_purchase_ticket),true)

static func purchase_text(quote: Dictionary, panel: Object) -> String:
	var catalog: Object=panel.get("catalog")
	var title: String=str(catalog.label(int(catalog.record(MARKET,int(quote.offer_id)).get("DescID",0))))
	if title.is_empty():title=str(quote.name)
	var lines: PackedStringArray=["%s ×%s"%[title,Store.price_text(int(quote.quantity))]]
	var goods: Array=quote.goods
	if goods.size()==1 and int(goods[0].unit_id)==4:
		lines.append("지급: %s ×%s"%[panel.call("_item_name",int(goods[0].class_id)),Store.price_text(int(goods[0].amount))])
	lines.append("총 %s %s"%[Store.price_text(int(quote.payment.amount)),panel.call("_value_name",int(quote.payment.unit_id),int(quote.payment.class_id))])
	var ask: String=str(DEF.row("UITextData_Korean",ASK_TEXT).get("Description","")).strip_edges()
	lines.append(ask if not ask.is_empty() else "구매 하겠습니까?")
	return "\n".join(lines)

## What the buyer agreed to: another price or other goods need a new question.
static func _terms(quote: Dictionary) -> Array:
	return [quote.get("payment"),quote.get("goods")]

func _purchase_confirmed(_count: int, amount: int, id: int, terms: Array, ticket: int) -> void:
	if not is_open() or ticket!=_purchase_ticket:return
	_purchase_ticket+=1
	var hud: Object=_hud.get_ref()
	if hud==null:return
	var quote: Dictionary=hud.get_parent().get("source_shop").call("quote",id,amount)
	if quote.get("ok",false) and _terms(quote)!=terms:
		hud.call("show_message","구매 조건이 변경되었습니다. 다시 선택하세요")
		return
	purchase(amount,id)

## Pays `amount` of offer `id` with game currency; the goods go to the bag
## (the 보관함 keeps them when the bag cannot take them).
func purchase(amount: int, id: int) -> Dictionary:
	if is_instance_valid(_receipt) and _receipt.is_visible_in_tree():return {"ok":false,"reason":"purchase_result_open"}
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null:return _fail("source_shop_window_host_unavailable")
	var world: Object=hud.get_parent()
	var result: Dictionary=world.get("source_shop").call("buy",id,amount,Runtime.Delivery.BAG_OR_BOX)
	last_purchase=result
	if result.get("ok",false):
		world.publish_bag_change_hud("source_main_shop_window.purchase")
		hud.call("refresh_inventory",world.get("inventory"))
	refresh()
	if not _show_receipt(hud,world.get("source_shop"),result):
		hud.call("show_message",str(result.get("reason","거래를 완료했습니다")))
	return result

func _show_receipt(hud: Node, runtime: Object, result: Dictionary) -> bool:
	if not result.get("ok",false) or not result.get("delivered",false) or result.has("draw_results") or not is_open():return false
	var host:=hud.get_node_or_null("Root")
	if host==null or host.has_node("TwilightConfirmation"):return false
	var order: Dictionary=runtime.state.orders.get(str(result.get("order_id","")),{})
	var popup:=preload("res://scripts/ui/original_ui/source_market_purchase_result.gd").new()
	if not popup.configure(hud,_pack,order,_receipt_cache):
		popup.free()
		return false
	_receipt=popup
	host.add_child(popup)
	return true

## 보관함 tab: the original Shop_Tab_Storage page over the pending orders.
func _storage_requested() -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	if storage:return {"ok":true,"storage":true}
	storage=true
	_scroll=0.0
	var shown: Dictionary=_stage()
	if not shown.get("ok",false):
		storage=false
		_stage()
	return shown

## 상점 tab: back to the market cards.
func _shop_requested() -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	if not storage:return {"ok":true,"storage":false}
	storage=false
	_scroll=0.0
	return _stage()

static func _pending_orders(world: Object) -> Array:
	var runtime: Object=world.get("source_shop") if world!=null else null
	return runtime.call("orders") if runtime!=null and runtime.has_method("orders") else []

func _stage_storage(parent: Object, panel: Object, world: Object) -> Dictionary:
	orders=_pending_orders(world)
	var bindings: Dictionary={CLOSE:{"role":"button","activate":Callable(self,"_close_requested")},
		SHOP_TAB_NORMAL:{"role":"button","visible":true,"activate":Callable(self,"_shop_requested")},SHOP_TAB_PRESSED:{"role":"button","visible":false,"activate":Callable(self,"_shop_requested")},
		STORAGE_TAB_NORMAL:{"role":"button","visible":false,"activate":Callable(self,"_storage_requested")},STORAGE_TAB_PRESSED:{"role":"button","visible":true,"activate":Callable(self,"_storage_requested")},STORAGE_NEW:{"visible":false}}
	bindings[MILEAGE_TEXT]={"role":"source_text","text":str(int(world.get("inventory").get("마일리지",0))) if world!=null else "0"}
	var page_tree: Dictionary=_pack.scene(STORAGE).get("nodeTree",{})
	var page_bindings: Dictionary={
		STORAGE_ITEMS:{"role":"project","source_node_offsets":[STORAGE_LIST],"bindings":{STORAGE_LIST:{"role":"source_list","row_offsets":[],"input":Callable(self,"_list_input")}}},
		STORAGE_COUNT:{"role":"source_text","text":"총 %d건" % orders.size()},
		STORAGE_ALL:{"role":"button","activate":Callable(self,"claim_all"),"displaystate":not orders.is_empty()},
		STORAGE_TAB_ON:{"role":"button","activate":Callable(self,"_storage_requested")},
		STORAGE_TAB_OFF:{"role":"button","visible":false,"activate":Callable(self,"_storage_requested")},STORAGE_TAB_NEW:{"visible":false},
		STORAGE_EMPTY:{"role":"static_source_text","visible":orders.is_empty()}}
	_consume_touch(page_tree,STORAGE_SCOPE,page_bindings)
	bindings[STORAGE_PROJECT]={"role":"project","visible":true,"source_node_offsets":_subtree(page_tree,STORAGE_SCOPE),"bindings":page_bindings}
	var scope: Array[int]=ROOT_SCOPE.duplicate()
	scope.erase(TAB_PROJECT)
	scope.append(STORAGE_PROJECT)
	var root_tree: Dictionary=_pack.scene(ROOT).get("nodeTree",{})
	_consume_touch(root_tree,scope,bindings)
	var next:=Scene.new()
	var result: Dictionary=next.configure_nodes(_pack,ROOT,_subtree(root_tree,scope),bindings)
	if not result.get("ok",false):next.free();return result
	var list: Dictionary=next.project_player([STORAGE_PROJECT,STORAGE_ITEMS])
	if not list.get("ok",false):next.free();return list
	var list_node: Variant=list.player.get("source_nodes").get(STORAGE_LIST)
	var content: Variant=(list_node.get_meta("source_list_content") if list_node.has_meta("source_list_content") else null) if is_instance_valid(list_node) else null
	if not content is Node2D:next.free();return _fail("source_shop_window_storage_list_missing")
	var previous: Node2D=_scene
	next.position=Vector2(600.0,-337.5)
	parent.add_child(next)
	_keep_place(parent,next,previous)
	next.z_index=150
	_scene=next
	_content=content
	_tab_content=null
	_cards.clear()
	products=[]
	_moved=0.0
	_vertical=_mount_storage_rows(world.hud)
	if _vertical:
		_scroll_min=minf(0.0,Row.VIEW-Row.HEIGHT*orders.size())
	else:
		_mount_storage_cards(panel)
		_scroll_min=minf(0.0,fit_list(content,STORAGE_LIST_WIDTH)-COLUMN_WIDTH*float(ceili(float(orders.size())/2.0)))
	_scroll=clampf(_scroll,_scroll_min,0.0)
	if _vertical:content.position.y=_scroll
	else:content.position.x=_scroll
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	last_result={"ok":true,"handled":true,"member":ROOT,"storage":true,"orders":orders.size(),"built_cards":_cards.size(),"row_member":Row.MEMBER if _vertical else CARD}
	return last_result

func _mount_storage_cards(panel: Object) -> void:
	var by_id: Dictionary={}
	for entry: Dictionary in panel.get("entries"):
		if str(entry.get("source_table",""))==MARKET:by_id[int(entry.id)]=entry
	for index: int in range(orders.size()):
		var order: Dictionary=orders[index]
		var entry: Dictionary=by_id.get(int(order.get("offer_id",0)),{}) if str(order.get("kind",""))=="market" else {}
		var card: Dictionary=_card_for(entry,panel,order)
		if not card.get("ok",false):continue
		card.scene.position=Vector2(CARD_X+COLUMN_WIDTH*float(index/2),-CARD_Y[index%2])
		_content.add_child(card.scene)
		_cards[index]=card.scene

func _mount_storage_rows(hud: Node) -> bool:
	if orders.is_empty():return true
	var selection:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if selection.is_empty():return false
	if selection!=_storage_selection or _storage_reads.is_empty():
		var data:=Row.record(selection.get_base_dir().path_join("complete_pack/original_ui.json"))
		if data.is_empty():return false
		_storage_selection=selection
		_storage_reads={}
		_storage_reads["scene|"+str(_pack.get_instance_id())+"|"+Row.MEMBER]=data
	for index: int in orders.size():
		var order: Dictionary=orders[index]
		var drag:=Callable(self,"_list_input")
		var row:=Row.build(_pack,hud,_storage_reads,order,Callable(self,"claim").bind(str(order.id)),drag)
		if row==null:
			# Do not hide an unsupported order or mix two scroll directions.
			for mounted: Node2D in _cards.values():mounted.free()
			_cards.clear()
			return false
		_forward_drag(row,Row.TAKE,drag)
		row.position=Vector2(STORAGE_LIST_WIDTH*0.5,-Row.VIEW+Row.HEIGHT*(0.5+index))
		_content.add_child(row)
		_cards[index]=row
	return true

## 받기: receives one pending order into the bag (the runtime's claim).
func claim(order_id: String) -> Dictionary:
	if absf(_moved)>12.0:return {"ok":true,"ignored_after_drag":true}
	var result: Dictionary=_claim(order_id)
	if result.get("ok",false):_publish_claims()
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud!=null:hud.call("show_message",str(result.get("reason","수령했습니다")) if not result.get("ok",false) else "보관함 상품을 받았습니다")
	refresh()
	return result

## 모두 받기: every pending order in turn; stops at the first refusal.
func claim_all() -> Dictionary:
	var done: int=0
	var last: Dictionary={}
	for order: Dictionary in orders.duplicate():
		last=_claim(str(order.get("id","")))
		if not last.get("ok",false):break
		done+=1
	if done>0:_publish_claims()
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var text: String="보관함 상품 %d건을 받았습니다" % done if done>0 else str(last.get("reason","받을 상품이 없습니다"))
	if done>0 and not last.get("ok",true):text+=" · "+str(last.get("reason",""))
	if hud!=null:hud.call("show_message",text)
	refresh()
	return {"ok":done>0,"claimed":done,"last":last}

func _claim(order_id: String) -> Dictionary:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var world: Object=hud.get_parent() if hud!=null else null
	var runtime: Object=world.get("source_shop") if world!=null else null
	if runtime==null or not runtime.has_method("claim"):return _fail("source_shop_window_runtime_missing")
	var result: Dictionary=runtime.call("claim",order_id)
	last_claim=result
	return result

## Each claim still commits independently. Publish the final committed prefix
## once, including when a later order cannot be received.
func _publish_claims() -> void:
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud==null:return
	var world: Object=hud.get_parent()
	world.publish_bag_change_hud("source_main_shop_window._publish_claims")
	hud.call("refresh_inventory",world.get("inventory"))

func _ignore() -> Dictionary:
	return {"ok":true}

func _close_requested() -> Dictionary:
	if calculator.is_open():return {"ok":true,"ignored_under_keypad":true}
	close()
	closed.emit()
	return {"ok":true,"closed":true}

func _list_input(event: InputEvent) -> void:
	if not is_instance_valid(_content):return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
		_drag=event.pressed
		if event.pressed:_moved=0.0
		return
	var delta: float=0.0
	var vertical: bool=storage and _vertical
	if event is InputEventScreenDrag or (event is InputEventMouseMotion and _drag):
		delta=event.relative.y if vertical else event.relative.x
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		delta=(Row.HEIGHT if vertical else COLUMN_WIDTH)*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
	if delta==0.0:return
	var scale_x: float=absf(_content.get_global_transform_with_canvas().get_scale().x)
	if scale_x>0.0 and not event is InputEventMouseButton:delta/=scale_x
	_moved+=absf(delta)
	_scroll=clampf(_scroll+delta,_scroll_min,0.0)
	if vertical:
		_content.position.y=_scroll
	else:
		_content.position.x=_scroll
		_sync_cards()

## Touch-enabled original nodes in the mounted subtrees with no action of
## their own swallow their touch (as the client's modal window does).
static func _consume_touch(tree: Dictionary, scope: Array[int], bindings: Dictionary) -> void:
	for offset: int in scope:_consume_subtree(Scene._node_at_offset(tree,offset),bindings)

static func _consume_subtree(node: Dictionary, bindings: Dictionary) -> void:
	if node.is_empty():return
	var options: Dictionary=node.get("options",{})
	var widget: Dictionary=options.get("widgetOptions",options.get("nodeOptions",options))
	var offset: int=int(node.get("_offset",-1))
	if bool(widget.get("touchEnabled",false)) and node.get("classname")!="ProjectNode":
		var binding: Dictionary=bindings.get(offset,{})
		if not binding.has("role") and not binding.has("input"):
			binding["role"]="consume"
			bindings[offset]=binding
	# Labels the window does not drive keep the client's authored text.
	if node.get("classname") in ["Text","TextBMFont"] and not bindings.get(offset,{}).has("role"):
		var label: Dictionary=bindings.get(offset,{})
		label["role"]="static_source_text"
		bindings[offset]=label
	if node.get("classname")=="ProjectNode":return
	for child: Dictionary in node.get("children",[]):_consume_subtree(child,bindings)

## A node scope keeps only the listed nodes and their ancestors: list every
## descendant of each mounted node (a nested ProjectNode keeps its own scope).
static func _subtree(tree: Dictionary, roots: Array[int]) -> Array[int]:
	var result: Array[int]=[]
	for offset: int in roots:_collect(Scene._node_at_offset(tree,offset),result)
	return result

static func _collect(node: Dictionary, result: Array[int]) -> void:
	if node.is_empty():return
	var offset: int=int(node.get("_offset",-1))
	if offset not in result:result.append(offset)
	if node.get("classname")=="ProjectNode":return
	for child: Dictionary in node.get("children",[]):_collect(child,result)

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
