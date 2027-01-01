extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
const Texts=preload("res://scripts/ui/use_refusal_text.gd")
const NO_RESULT=["UITextData_Korean",13561,"현재 판매 중인 아이템이 없습니다.\n\n검색 조건이 올바르게 설정되어 있는지 확인해주세요."]
## Trade_Tab_Search Text_Message as stored.
const CHOOSE_TEXT="아이템 종류를 선택하거나 검색할 아이템 이름을 입력하세요."
## The original 523 거래소 window (Trade_All, 서버 거래소) over the offline
## trade runtime (scripts/exchange/trade523_market.gd: original category
## tree, frozen real-server rows, TWILIGHT 근사 rows, 판매 / 정산 rules).
## - 검 색: ListView_Button lists the original top categories
##   (Trade_List_Button) and, under the open one, its sub categories
##   (Trade_List_Button_List). Tab_Search_Category lists the items
##   (Trade_List_Search_Category: lowest unit price, listing count);
##   판매 목록 opens Tab_Search_Result (Trade_List_Search_Result rows: bundle
##   price, unit price); the item icon and name show details. The purchase
##   area opens Trade_Popup_Buy and its confirmation buys.
##   Btn_Search opens Trade_Popup_Keypad (its TextField) for a name search;
##   전체 초기화 clears the category and the query.
## - 기존 매물 회수: the authored Trade_Tab_Sell list only shows previous
##   cancellable/expired escrow; inventory and registration controls are excluded.
## - 정 산 / 정산 내역: Trade_Tab_Calculate (sold rows, 정 산) and
##   Trade_Tab_CalculateList (the last 30 days).
## - 검색 조건 (Nd_Button_Filter -> Trade_Popup_Filter): 축복 (일반 / 축복 /
##   저주) and 등급 (일반 ~ 유일) conditions over the listed items (several
##   per group; 전체 clears the group), 조건 초기화 / 적용 / 취소; the applied
##   conditions are listed under the button (Nd_Details). 강화 (+0 ~ +13이상)
##   and 속성 강화 (화령 / 수령 / 풍령 / 지령, 1단 ~ 5단; the steps stay
##   locked until an element is chosen) are range pairs of the original
##   Sliders (source_slider.gd); every offline offer is +0 without an element,
##   so a narrower range lists none.
## - 직업 (Tab_Search_Category Btn_Sort -> Common_ButtonSet_Class): lists only
##   the items the chosen class can use (original ItemClassLimit rows,
##   source_class_filter.gd); 전체 lists every item.
## - 판매 목록 (Tab_Search_Result): 판매 금액 / 개당 판매 금액 sort headers
##   (Off -> 오름차순 -> 내림차순), 컬렉션 이동 (the item's original collection,
##   source_main_item_book_window) and 제작 이동 (the item's craft recipes, the
##   acquisition popup) when the item has one.
## Local estimates are marked "TWILIGHT 근사". The server-only world market,
## 일괄 구매 / 일괄 수정 / 재등록 / check boxes, favorites, 신규 판매 등록
## (the offline market takes no new listings: trade523_market.register),
## Trade_Popup_Purchase_Batch (its Atlas_Hud frame is absent from the 523
## client) and the loading popup.
const Market=preload("res://scripts/exchange/trade523_market.gd")
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const METRICS=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")
const ClassFilter=preload("res://scripts/ui/original_ui/source_class_filter.gd")
const Acquisition=preload("res://scripts/acquisition523/item_acquisition523.gd")
const NativeIcons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const ItemInfo=preload("res://scripts/ui/original_ui/source_reward_item_info.gd")
const SourceButton=preload("res://scripts/ui/original_ui/source_button.gd")
const UI_ICONS=preload("res://scripts/ui/source523_original_ui_icons.gd")
const GRADE=preload("res://scripts/loot/current523_item_grade.gd")
const IDENTITY=preload("res://scripts/ui/source523_item_identity.gd")
const ROOT="UI/Trade/Trade_All.csb"
const TOP_ROW="UI/Trade/Trade_List_Button.csb"
const SUB_ROW="UI/Trade/Trade_List_Button_List.csb"
const ITEM_ROW="UI/Trade/Trade_List_Search_Category.csb"
const RESULT_ROW="UI/Trade/Trade_List_Search_Result.csb"
const SELL_ROW="UI/Trade/Trade_List_Sell.csb"
const CALC_ROW="UI/Trade/Trade_List_Calculate.csb"
const BUY_POPUP="UI/Trade/Trade_Popup_Buy.csb"
const REQUIRED_MEMBERS: Array[String]=[ROOT,TOP_ROW,SUB_ROW,ITEM_ROW,RESULT_ROW,SELL_ROW,CALC_ROW,BUY_POPUP]
const APPROX="TWILIGHT 근사"
const S="Nd_Server/"
const SEARCH="Nd_Server/Trade_Tab_Search/"
const SELL="Nd_Server/Trade_Tab_Sell/"
const TABS={"search":"Btn_Search","sell":"Btn_Sell","calculate":"Btn_Calculate","history":"Btn_CalculateList"}
const TAB_NODES={"search":"Trade_Tab_Search","sell":"Trade_Tab_Sell","calculate":"Trade_Tab_Calculate","history":"Trade_Tab_CalculateList"}
const SLOT_HIDDEN: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail"]
var market: RefCounted
## 검색 조건 / 직업 / 판매 목록 sort state of this opening.
## Trade_Popup_Filter button stems -> 등급 (market grade) / 축복 (bless code).
const FILTER_GRADES: Dictionary={"Btn_Normal":1,"Btn_Rare":2,"Btn_Unique":3,"Btn_Legend":4,"Btn_Epic":5,"Btn_Myth":32,"Btn_Sole":52}
const FILTER_BLESS: Dictionary={"Btn_Normal":1,"Btn_Bless":2,"Btn_Curse":3}
const GRADE_NAMES: Dictionary={1:"일반",2:"고급",3:"희귀",4:"영웅",5:"전설",32:"신화",52:"유일"}
const BLESS_NAMES: Dictionary={1:"일반",2:"축복",3:"저주"}
const FILTER="Nd_Server/Trade_Tab_Search/Popup_Filter/"
var class_filter: int=0
var choosing_class: bool=false
## Trade_Popup_Filter 속성 강화 button stems -> listing element.
const FILTER_ELEMENTS: Dictionary={"Btn_Fire":"fire","Btn_Water":"water","Btn_Wind":"wind","Btn_Ground":"earth"}
const ELEMENT_NAMES: Dictionary={"fire":"화령","water":"수령","wind":"풍령","earth":"지령"}
## The 강화 slider's stops (+0 .. +13이상) and the 속성 강화 steps (1단 .. 5단).
const ENCHANT_TOP: int=13
const STEP_LOW: int=1
const STEP_TOP: int=5
## Applied conditions ([] / full range / "" = 전체) and the popup's draft.
var conditions: Dictionary=default_conditions()
var _draft: Dictionary={}
## 판매 목록 sort: 0 none, 1 판매 금액 (bundle), 2 개당 판매 금액 (unit).
var sort_key: int=0
var sort_up: bool=true
var tab: String="search"
var open_top: int=0
var category: int=0
var query: String=""
var result_item: int=0
## The bless state of the open offer list (2: 축복받은 주문서 offers).
var result_bless: int=1
var popup: String=""
var popup_key: String=""
var _buy_serial: int=0
var _displayed_offer: Array=[]
var _editor: LineEdit
var _field: Variant
var _view: Dictionary={}
var _detail_reference: String=""

func required_members() -> Array[String]:
	return REQUIRED_MEMBERS.duplicate()

func _root_member() -> String:
	return ROOT

func open(parent: Node, first_tab: String="search", focus_item_class_id: int=0) -> Dictionary:
	var owner: Object=world()
	if owner==null or owner.get("source_shop")==null:return _fail("source_trade_window_runtime_unavailable")
	if not is_open():_remember_icon_caches()
	if market==null:
		market=Market.new()
		var configured: Dictionary=market.configure(owner)
		if not configured.get("ok",false):
			market=null
			return {"ok":false,"handled":false,"code":"source_trade_window_tables_unavailable","problem":str(configured.get("problem",""))}
	tab=first_tab if TABS.has(first_tab) else "search"
	choosing_class=false
	_craft_memo.clear()
	popup=""
	popup_key=""
	# A collection shortcut opens the same exact-ID offer list as a manual
	# selection. Opening the page neither quotes nor commits a purchase.
	result_item=focus_item_class_id if tab=="search" and focus_item_class_id>0 else 0
	result_bless=1
	if result_item>0:
		query=""
		category=0
		open_top=0
	return open_window(parent)

func close() -> void:
	popup=""
	_end_purchase()
	_release_editor()
	_close_item_details()
	super.close()
	_release_open_state()

## What one opening built is released with its window (523.1380: the phone
## ran out of memory in the exchange; nothing was released on close): this
## opening's lists and the original item icon frames the browsing added to the
## shared icon texture cache (back to its size at open; icons still shown
## elsewhere stay valid and are re-admitted on a later lookup). The market
## stays: it now keeps only small per-item verdicts (~2.4 MB for every
## category), and rebuilding them took as long as the first browse.
## Search conditions, the class filter and the sort stay as before.
func _release_open_state() -> void:
	_view={}
	_page_specs.clear()
	_craft_memo.clear()
	_trim_icon_caches(0)
	_icon_cache_floors=null

## Browsing every category filled the shared icon texture cache to its whole
## budget with animated icon frames (~2,000 frames, ~50 MB in Main) that
## the rows scrolled away no longer show. While the window is open each stage
## keeps at most this much above the size at open; the shown rows hold their
## own frames.
const ICON_CACHE_SLACK_BYTES: int=8*1024*1024

## Icon pack instance id -> texture cache bytes before this opening (null
## while closed). A pack selected during the opening started empty.
var _icon_cache_floors: Variant=null
func _remember_icon_caches() -> void:
	var floors: Dictionary={}
	for pack: Variant in UI_ICONS.packs_by_manifest.values():
		if pack is Object and pack.has_method("texture_cache_resident_bytes"):
			floors[pack.get_instance_id()]=int(pack.texture_cache_resident_bytes())
	_icon_cache_floors=floors

func _trim_icon_caches(slack: int) -> void:
	var floors: Variant=_icon_cache_floors
	if not floors is Dictionary:return
	for pack: Variant in UI_ICONS.packs_by_manifest.values():
		if pack is Object and pack.has_method("trim_texture_cache"):
			pack.trim_texture_cache(int(floors.get(pack.get_instance_id(),0))+slack)

## One read of an original record serves the binder and the renderer (nothing
## here writes into it). It is not kept: the records of all pages are ~10 MB.
func _share_stage_records() -> bool:
	return true

func _stage() -> Dictionary:
	_popup_scene=null
	_page_specs.clear()
	_links_mounted=result_item>0 and tab=="search"
	var result: Dictionary=super._stage()
	_trim_icon_caches(ICON_CACHE_SLACK_BYTES)
	return result

## --- In-place updates ----------------------------------------------------------
## A press changes only what it affects: the bound texts and states that
## differ, the pages that come or go and the named lists. Another tab builds
## the window.
var _shown_spec: Dictionary={}
var _popup_scene: Node2D

## The original pages (each its own scene file) of the search tab and the
## keypad. One is read when it is first shown; afterwards it is hidden and
## shown again with what differs. The class buttons are a page of the item page.
const PAGE_ITEMS=SEARCH+"Tab_Search_Category"
const PAGE_CLASS=PAGE_ITEMS+"/Common_ButtonSet_Class_Layout"
const PAGE_RESULT=SEARCH+"Tab_Search_Result"
const PAGE_FILTER=SEARCH+"Popup_Filter"
const PAGE_KEYPAD="Trade_Popup_Keypad"
const PAGES: Array[String]=[PAGE_ITEMS,PAGE_CLASS,PAGE_RESULT,PAGE_FILTER,PAGE_KEYPAD]
const PAGE_HIDDEN: Dictionary={"visible":false,"defer_until_shown":true,"lazy_bind":true}
const LISTS: Dictionary={"tree":["ListView_Button","category_rows"],"items":["Tab_Search_Category/ListView","items"],"results":["Tab_Search_Result/ListView","listings"]}
## The lists stay for 뒤로; a closed popup leaves the window.
const POPUP_PAGES: Array[String]=[PAGE_CLASS,PAGE_FILTER,PAGE_KEYPAD]
## Page -> the rules it was last shown with, while it is hidden.
var _page_specs: Dictionary={}

## The rules of `spec` inside `page`; `frame` receives the ones in no page.
static func _by_page(spec: Dictionary, frame: Dictionary) -> Dictionary:
	var pages: Dictionary={}
	for page: String in PAGES:pages[page]={}
	for path: String in spec:
		if path in PAGES:continue
		var owner: String=""
		for page: String in PAGES:
			if path.begins_with(page+"/") and page.length()>owner.length():owner=page
		if not owner.is_empty():pages[owner][path]=spec[path]
		else:frame[path]=spec[path]
	return pages

static func _page_shown(spec: Dictionary, page: String) -> bool:
	return bool(spec.get(page,{}).get("visible",false))

## `keep`: the same list again (새로 고침, a purchase) stays where it was.
func _update(lists: Array, keep: bool=false) -> Dictionary:
	if not is_open():return _stage()
	var trees: Variant=_stage_trees
	_stage_trees={}
	var timing := UI_TRACE.window(self,true)
	var updated: bool=_update_mounted(lists,keep)
	UI_TRACE.finish(timing)
	_stage_trees=trees
	if not updated:return _stage()
	_trim_icon_caches(ICON_CACHE_SLACK_BYTES)
	return last_result

func _update_mounted(lists: Array, keep: bool) -> bool:
	var before: Dictionary=_shown_spec
	var after: Dictionary=_spec()
	if before.is_empty() or not last_result.get("filled") is Dictionary:return false
	var frame_before: Dictionary={}
	var frame_after: Dictionary={}
	var pages_before: Dictionary=_by_page(before,frame_before)
	var pages_after: Dictionary=_by_page(after,frame_after)
	if result_item>0 and not _links_mounted:
		if not _mount_links(frame_after):return false
		for path: String in frame_after:
			if path.begins_with(SEARCH+LINKS[0]) or path.begins_with(SEARCH+LINKS[1]):frame_before[path]=frame_after[path]
	if not _same_unbound(frame_before,frame_after):return false
	var came: Array[String]=[]
	for page: String in PAGES:
		if before.has(page)!=after.has(page):
			# The class buttons go and come with the item page around them.
			if page!=PAGE_CLASS:return false
		var was: bool=_page_shown(before,page)
		var shows: bool=_page_shown(after,page)
		if was and not shows:
			if page in POPUP_PAGES and drop_lazy_project(_scene,_out,page):continue
			_page_specs[page]=pages_before[page]
			if not _set_page(page,false):return false
		elif shows:
			var known: Variant=pages_before[page] if was else _page_specs.get(page)
			if known==null:
				if not bind_lazy_project(_scene,_out,page,after):return false
			elif not _same_unbound(known,pages_after[page]) or not _apply_changed_bindings(_scene,_out,known,pages_after[page]):return false
			if not was:
				_page_specs.erase(page)
				if not _set_page(page,true):return false
				came.append(page)
	if not _apply_changed_bindings(_scene,_out,frame_before,frame_after):return false
	_shown_spec=after
	if tab=="search":
		_place_conditions(_scene,_out)
		_part_item_links(_scene,_out)
	if PAGE_FILTER in came:_fit_first_step(_scene,_out)
	_raise_popups(_scene,_out)
	if PAGE_KEYPAD in came:call_deferred("_attach_editor")
	last_result.filled["popup"]=popup
	return tab!="search" or _update_lists(lists,keep,came)

const LINKS: Array[String]=["Btn_Collection","Btn_Production"]
const TAB_MEMBER="UI/Trade/Trade_Tab_Search.csb"
var _links_mounted: bool=false

## Adds LINKS at their own place of the mounted search tab, above it as they
## are authored. Their nodes join the tab's, so every path finds them.
func _mount_links(spec: Dictionary) -> bool:
	var project: Dictionary=_out.get("/"+SEARCH.trim_suffix("/"),{})
	var tab_scene: Dictionary=_scene.project_player([project.offset]) if not project.is_empty() else {}
	if not tab_scene.get("ok",false):return false
	var rules: Dictionary={}
	for pattern: String in spec:
		(rules.get_or_add(pattern.substr(pattern.rfind("/")+1),[]) as Array).append(["/"+pattern,spec[pattern]])
	var scope: Array[int]=[]
	var bindings: Dictionary={}
	var external: Array=_pack.manifest.get("externally_bound_texture_nodes",{}).get(TAB_MEMBER,[])
	for node: Dictionary in _read_stage_tree(TAB_MEMBER).get("children",[]):
		var options: Dictionary=node.get("options",{})
		if options.get("widgetOptions",options.get("nodeOptions",options)).get("name","") in LINKS:
			_walk(node,TAB_MEMBER,"/"+SEARCH.trim_suffix("/"),[project.offset],rules,scope,bindings,external,_out,"")
	var buttons:=Scene.new()
	if scope.is_empty() or not buttons.configure_project(_pack,ROOT,int(project.offset),bindings,scope).get("ok",false):
		buttons.free()
		return false
	# The tab is authored hidden; its own copy of the place is shown.
	(buttons.get_child(0) as Node2D).show()
	tab_scene.player.add_sibling(buttons)
	tab_scene.player.source_nodes.merge(buttons.source_nodes)
	tab_scene.player._bindings.merge(buttons._bindings)
	_links_mounted=true
	return true

func _set_page(page: String, shows: bool) -> bool:
	var located: Dictionary=_locate(_scene,_out,page)
	return located.get("ok",false) and located.player.set_bound_visible(located.offset,shows).get("ok",false)

## The named lists, and the shown page's list when it holds other rows.
func _update_lists(lists: Array, keep: bool, came: Array[String]) -> bool:
	var shown: String="results" if result_item>0 else "items"
	var gone: String="items" if result_item>0 else "results"
	for name: String in ["tree",shown]:
		var list: Dictionary=_list(_scene,_out,SEARCH+str(LISTS[name][0]))
		if not list.get("ok",false):return false
		var state: Dictionary=_scrolls.get(list.key,{})
		var arrived: bool=name!="tree" and (PAGE_RESULT if name=="results" else PAGE_ITEMS) in came
		var at: float=float(state.get("value",0.0)) if name=="tree" or ((keep or name not in lists) and not arrived) else 0.0
		if name=="tree":
			if name not in lists:continue
		elif state.has("market_rows") and state.market_rows==_view.get("listings" if name=="results" else "items",[]):
			if name in lists or arrived:_scroll_to(list.key,at)
			last_result.filled[LISTS[name][1]]=(state.market_rows as Array).size()
			continue
		_clear_list(list)
		var filled: Dictionary=_fill_tree(_scene,_out) if name=="tree" else (_fill_items(_scene,_out) if name=="items" else _fill_results(_scene,_out))
		if not filled.get("ok",false):return false
		_scroll_to(list.key,at)
		last_result.filled[LISTS[name][1]]=filled.rows
	last_result.filled.erase(LISTS[gone][1])
	# The item list waits behind the offers for 뒤로; the offers are left.
	if gone=="results":
		var left: Dictionary=_list(_scene,_out,SEARCH+str(LISTS[gone][0]))
		if left.get("ok",false):_clear_list(left)
	return true

func _clear_list(list: Dictionary) -> void:
	for row: Node in (list.content as Node).get_children():
		if row.get_meta(ROW_LIST_META,"")!=list.key:continue
		(row as Node2D).hide()
		row.queue_free()
	_scrolls.erase(list.key)

func _write_changes(before: Dictionary, after: Dictionary) -> bool:
	if not _same_unbound(before,after) or not _apply_changed_bindings(_scene,_out,before,after):return false
	_shown_spec=after
	return true

## 검색 조건 popup: only its own buttons, sliders and step captions.
func _update_filter() -> Dictionary:
	if not is_open() or popup!="filter":return _stage()
	var spec: Dictionary=_filter_spec()
	var before: Dictionary={}
	for path: String in spec:
		before[path]=_shown_spec.get(path,{})
		# The step sliders wake up with an element (no bound state of the scene).
		if spec[path].get("role")!="source_slider" or before[path].get("displaystate",true)==spec[path].get("displaystate",true):continue
		var slider: Dictionary=_locate(_scene,_out,path)
		if not slider.get("ok",false):return _stage()
		slider.player.source_nodes[slider.offset].get_meta("source_slider").set_enabled(spec[path].displaystate)
		before[path]=before[path].merged({"displaystate":spec[path].displaystate},true)
	var whole: Dictionary=_shown_spec
	if not _write_changes(before,spec):return _stage()
	_shown_spec=whole.merged(spec,true)
	return last_result

func _drop_popup() -> void:
	if is_instance_valid(_popup_scene):
		_popup_scene.hide()
		_popup_scene.queue_free()
	_popup_scene=null
	if last_result.get("filled") is Dictionary:last_result.filled.erase("popup_member")

## --- View model ----------------------------------------------------------------

func _collect() -> void:
	_view={"reclaimable":market.has_reclaimable()}
	if tab=="sell" and not _view.reclaimable:tab="search"
	if market.has_method("state_problem"):_view["save_problem"]=market.state_problem()
	match tab:
		"search":
			if result_item>0 and result_bless>1:
				_view["listings"]=_current_listings()
				_view["price_reference"]={"basis":Market.BLESSED_BASIS}
			elif result_item>0:
				_view["listings"]=market.listings(result_item)
				if market.has_method("price_reference"):_view["price_reference"]=market.price_reference(result_item)
			elif category!=0 or not query.is_empty():_view["items"]=filtered(market.search(category,query))
			else:_view["items"]=[]
			if _view.has("listings"):
				var offers: Array=_view.listings
				if offer_conditions_active(conditions):offers=offers.filter(func(r: Dictionary)->bool:return offer_matches(r,conditions))
				_view["listings"]=sorted_listings(offers,sort_key,sort_up)
		"sell":
			_view["mine"]=market.my_listings()
		"calculate":
			var sold: Array=[]
			for row: Dictionary in market.my_listings():
				if str(row.status)=="sold":sold.append(row)
			_view["sold"]=sold
		"history":_view["history"]=market.history()

## The listed items that meet the 직업 and 검색 조건 choices.
func filtered(items: Array) -> Array:
	var grades: Array=conditions.get("grades",[])
	var bless: Array=conditions.get("bless",[])
	var offers: bool=offer_conditions_active(conditions)
	if class_filter<=0 and grades.is_empty() and bless.is_empty() and not offers:return items
	var kept: Array=[]
	for row: Dictionary in items:
		if not grades.is_empty() and not grades.has(int(row.get("grade",0))):continue
		if not bless.is_empty() and not bless.has(int(row.get("bless_raw",1))):continue
		# An item row stands for its offers (every offline offer is +0
		# without an element: the row's own fields default to that).
		if offers and not offer_matches(row,conditions):continue
		if not ClassFilter.allows(int(row.get("item_class_id",0)),class_filter):continue
		kept.append(row)
	return kept

static func default_conditions() -> Dictionary:
	return {"grades":[],"bless":[],"enchant":[0,ENCHANT_TOP],"element":"","steps":[STEP_LOW,STEP_TOP]}

## Whether 강화 / 속성 강화 narrow the offers.
static func offer_conditions_active(applied: Dictionary) -> bool:
	return applied.get("enchant",[0,ENCHANT_TOP])!=[0,ENCHANT_TOP] or not str(applied.get("element","")).is_empty()

## 강화 (+min .. +max; +13 = 13 이상) and 속성 강화 (element at step min .. max).
static func offer_matches(row: Dictionary, applied: Dictionary) -> bool:
	var enchant: int=int(row.get("enchant",0))
	var span: Array=applied.get("enchant",[0,ENCHANT_TOP])
	if enchant<int(span[0]) or (int(span[1])<ENCHANT_TOP and enchant>int(span[1])):return false
	var element: String=str(applied.get("element",""))
	if element.is_empty():return true
	var steps: Array=applied.get("steps",[STEP_LOW,STEP_TOP])
	var level: int=int(row.get("element_level",0))
	return str(row.get("element",""))==element and level>=int(steps[0]) and level<=int(steps[1])

## Offers by 판매 금액 (key 1) or 개당 판매 금액 (key 2); key 0 keeps the order.
static func sorted_listings(rows: Array, key: int, ascending: bool) -> Array:
	if key<=0:return rows
	var field: String="bundle_price" if key==1 else "unit_price"
	var result: Array=rows.duplicate()
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x: float=float(a.get(field,0))
		var y: float=float(b.get(field,0))
		if x==y:return str(a.get("key",""))<str(b.get("key",""))
		return x<y if ascending else x>y)
	return result

static func _price_basis(basis: String) -> String:
	match basis:
		"observed_estimate":return "동일 아이템 자료 기반 추정가"
		"category_grade":return "동일 분류·등급 추정가"
		"grade":return "동일 등급 추정가"
		"hero_multiplier":return "영웅 등급 기준 추정가"
		"local_default":return "기본 추정가"
		"fixed_blessed":return "고정가 · 개당 %d 다이아" % Market.BLESSED_UNIT_PRICE
	return "가격 자료 없음"

static func _money(value: int) -> String:
	if value<10000:return str(value)
	return preload("res://scripts/ui/korean_amount.gd").full(value)

static func _unit(value: float) -> String:
	if value>=100.0 or is_equal_approx(value,roundf(value)):return _money(int(roundf(value)))
	return "%.2f" % value

static func _remaining(seconds: int) -> String:
	var minutes: int=seconds/60
	if minutes>=1440:return "%d일 %d시간" % [minutes/1440,(minutes%1440)/60]
	if minutes>=60:return "%d시간 %d분" % [minutes/60,minutes%60]
	return "%d분 %d초" % [minutes,seconds%60]

static func _date(timestamp: int) -> String:
	var d: Dictionary=Time.get_datetime_dict_from_unix_time(timestamp+32400)
	var hour: int=int(d.hour)
	return "%d년 %02d월 %02d일 %s %02d:%02d" % [int(d.year),int(d.month),int(d.day),"오전" if hour<12 else "오후",hour%12 if hour%12!=0 else 12,int(d.minute)]

## --- Spec ------------------------------------------------------------------------

func _spec() -> Dictionary:
	_collect()
	var spec: Dictionary={}
	for absent: String in ["Nd_World","Nd_TopMenu/Btn_World_On","Nd_TopMenu/Btn_World_Off","Trade_Popup_Purchase_Batch","Trade_Popup_Loading","Nd_Bg/Fx_Img_BG_Particle","Nd_Bg/Fx_Particle",S+"Trade_Popup_Input"]:
		spec[absent]={"exclude":true}
	spec["Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec["Nd_TopMenu/Btn_Server_On"]={"visible":true}
	spec["Nd_TopMenu/Btn_Server_Off"]={"visible":false}
	for name: String in TABS:
		var on: bool=name==tab
		var button: String=S+"Nd_TabMenu/"+TABS[name]
		if name=="sell" and not _view.reclaimable:
			spec[button+"_On"]={"exclude":true}
			spec[button+"_Off"]={"exclude":true}
		else:
			spec[button+"_On"]={"visible":on}
			spec[button+"_Off"]={"visible":not on,"activate":Callable(self,"_set_tab").bind(name)}
			if name=="sell":
				spec[button+"_On/Label"]={"role":"source_text","text":"기존 매물 회수"}
				spec[button+"_Off/Label"]=spec[button+"_On/Label"]
		spec[S+TAB_NODES[name]]={"visible":true} if on else {"exclude":true}
	if popup=="keypad":spec["Trade_Popup_Keypad"]={"visible":true}
	else:spec["Trade_Popup_Keypad"]=PAGE_HIDDEN
	match tab:
		"search":spec.merge(_search_spec(),true)
		"sell":spec.merge(_sell_spec(),true)
		"calculate":spec.merge(_calculate_spec(),true)
		"history":spec.merge(_history_spec(),true)
	if popup=="keypad":spec.merge(_keypad_spec(),true)
	_pending_spec=spec
	return spec

var _pending_spec: Dictionary={}

func _build_stage() -> Dictionary:
	var built: Dictionary=super._build_stage()
	_shown_spec=_pending_spec if built.get("ok",false) else {}
	return built

## The authored caption of the name search without a name.
var _hint: String=""
func _search_hint() -> String:
	if not _hint.is_empty() or _pack==null:return _hint
	var node: Dictionary=_read_stage_tree(TAB_MEMBER)
	for part: String in ["Nd_SearchBar","Btn_Search","Text"]:
		var inner: Dictionary={}
		for child: Dictionary in node.get("children",[]):
			var options: Dictionary=child.get("options",{})
			if options.get("widgetOptions",options.get("nodeOptions",options)).get("name","")==part:inner=child
		node=inner
	_hint=str(node.get("options",{}).get("text",""))
	return _hint

func _search_spec() -> Dictionary:
	var spec: Dictionary={}
	for absent: String in ["Trade_Tab_Search_Attr","Nd_Button_List"]:
		spec[SEARCH+absent]={"exclude":true}
	spec.merge(_filter_spec(),true)
	spec[SEARCH+"Nd_SearchBar/Btn_Reset_All"]={"activate":Callable(self,"_reset_search")}
	spec[SEARCH+"Nd_SearchBar/Btn_Search"]={"activate":Callable(self,"_open_keypad")}
	spec[SEARCH+"Nd_SearchBar/Btn_Search/Text"]={"role":"source_text","text":query if not query.is_empty() else _search_hint()}
	var showing_result: bool=result_item>0
	var items: Array=_view.get("items",[])
	var save_issue: String=str(_view.get("save_problem",""))
	var no_listings: bool=showing_result and _view.get("listings",[]).is_empty()
	spec[SEARCH+"Text_Message"]={"role":"source_text","text":CHOOSE_TEXT,"visible":not save_issue.is_empty() or no_listings or (not showing_result and items.is_empty())}
	if not save_issue.is_empty():
		spec[SEARCH+"Text_Message"].merge({"role":"source_text","text":"거래소 저장을 확인해 주세요. 기존 내역은 보존됩니다."},true)
	elif no_listings:
		var unavailable: String="비교할 가격 자료가 없습니다." if _view.get("price_reference",{}).is_empty() else "오늘 구매할 수 있는 매물이 없습니다."
		spec[SEARCH+"Text_Message"].merge({"role":"source_text","text":unavailable},true)
	elif not showing_result and items.is_empty() and (category!=0 or not query.is_empty()):
		spec[SEARCH+"Text_Message"].merge({"role":"source_text","text":Texts.original(NO_RESULT).replace("\\n","\n").replace("\r","")},true)
	# The two buttons of an item's offers join the window with the first offers
	# (their pictures are on a page nothing else here needs).
	if not showing_result and not _links_mounted:
		for button: String in LINKS:spec[SEARCH+button]={"exclude":true}
		return _items_spec(spec)
	var collection: bool=showing_result and _has_collection(result_item)
	spec[SEARCH+"Btn_Collection"]={"visible":showing_result,"activate":Callable(self,"_collection_pressed"),"displaystate":collection}
	spec[SEARCH+"Btn_Collection/Normal"]={"visible":collection}
	spec[SEARCH+"Btn_Collection/Disabled"]={"visible":not collection}
	spec[SEARCH+"Btn_Production"]={"visible":showing_result and not _craft_links(result_item).is_empty(),"activate":Callable(self,"_production_pressed")}
	spec[SEARCH+"Btn_Production/Normal"]={"visible":true}
	spec[SEARCH+"Btn_Production/Disabled"]={"visible":false}
	if showing_result:
		spec[SEARCH+"Tab_Search_Category"]=PAGE_HIDDEN
		var r: String=SEARCH+"Tab_Search_Result/"
		spec[SEARCH+"Tab_Search_Result"]={"visible":true}
		for absent: String in ["ToolTip_Result","Nd_TitleBar/Btn_CheckBox_All","Btn_Buy_Batch"]:spec[r+absent]={"exclude":true}
		for sort: String in ["Btn_Sort_Up_1","Btn_Sort_Down_1","Btn_Sort_Up_2","Btn_Sort_Down_2"]:spec[r+"Nd_TitleBar/"+sort]={"visible":false}
		spec[r+"Nd_TitleBar/Label_Time"]={"role":"source_text","text":"수 량"}
		spec[r+"Btn_Reset"]={"activate":Callable(self,"_refresh_pressed")}
		spec[r+"Btn_Back"]={"activate":Callable(self,"_back_to_items")}
		for index: int in [1,2]:
			var on: bool=sort_key==index
			spec[r+"Nd_TitleBar/Btn_Sort_Off_%d" % index]={"visible":not on,"activate":Callable(self,"_sort_pressed").bind(index)}
			spec[r+"Nd_TitleBar/Btn_Sort_Up_%d" % index]={"visible":on and sort_up,"activate":Callable(self,"_sort_pressed").bind(index)}
			spec[r+"Nd_TitleBar/Btn_Sort_Down_%d" % index]={"visible":on and not sort_up,"activate":Callable(self,"_sort_pressed").bind(index)}
	else:_items_spec(spec)
	return spec

## The item page is shown, the offers are not.
func _items_spec(spec: Dictionary) -> Dictionary:
	spec[SEARCH+"Tab_Search_Result"]=PAGE_HIDDEN
	var c: String=SEARCH+"Tab_Search_Category/"
	spec[SEARCH+"Tab_Search_Category"]={"visible":true}
	spec[c+"ToolTip_CommonType"]={"exclude":true}
	spec.merge(_class_spec(c),true)
	spec[c+"Btn_Reset"]={"activate":Callable(self,"_refresh_pressed")}
	var title: String=market.category_name(category) if category!=0 else ("검색: "+query if not query.is_empty() else "")
	spec[c+"Nd_TitleBar/Label_Num"]={"role":"source_text","text":title}
	return spec

func _sell_spec() -> Dictionary:
	var spec: Dictionary={}
	for absent: String in ["Trade_Popup_Modify_Batch_Layout","Nd_TitleBar/Btn_CheckBox_All","Btn_Re_Registration","Btn_Modify_Batch","Trade_Inventory","Nd_TaxRate"]:
		spec[SELL+absent]={"exclude":true}
	var mine: Array=_view.get("mine",[])
	var active: int=0
	var expired: int=0
	var selling: int=0
	var total: int=0
	for row: Dictionary in mine:
		if str(row.status)!="sold":active+=1
		if str(row.status)=="expired":expired+=1
		if str(row.status)=="selling":
			selling+=1
			total+=int(row.price)
	spec[SELL+"Nd_Count/Text_Normal"]={"role":"source_text","text":"회수할 매물 %d건" % active}
	spec[SELL+"Nd_Count/Text_Full"]={"visible":false}
	spec[SELL+"Nd_Count/Text_Disabled"]={"visible":false}
	spec[SELL+"Nd_TotalAmount/Text_Volume"]={"role":"source_text","text":_money(total)}
	spec[SELL+"Nd_TotalAmount/Btn_Return_All"]={"activate":Callable(self,"_take_back_all").bind("expired"),"displaystate":expired>0}
	spec[SELL+"Nd_TotalAmount/Btn_Return_All/Normal"]={"visible":expired>0}
	spec[SELL+"Nd_TotalAmount/Btn_Return_All/Disabled"]={"visible":expired==0}
	spec[SELL+"Nd_TotalAmount/Btn_Return_All/Normal/Label"]={"role":"source_text","text":"회 수 (%d)" % expired}
	spec[SELL+"Btn_Cancel"]={"activate":Callable(self,"_take_back_all").bind("selling"),"displaystate":selling>0}
	spec[SELL+"Btn_Cancel/Normal"]={"visible":selling>0}
	spec[SELL+"Btn_Cancel/Disabled"]={"visible":selling==0}
	spec[SELL+"Btn_Cancel/Normal/Label"]={"role":"source_text","text":"일괄 취소 (%d)" % selling}
	spec[SELL+"Text_Message"]={"visible":active==0}
	return spec

func _calculate_spec() -> Dictionary:
	var spec: Dictionary={}
	var p: String=S+"Trade_Tab_Calculate/"
	var sold: Array=_view.get("sold",[])
	var total: int=0
	for row: Dictionary in sold:total+=int(row.net)
	spec[p+"Nd_Count/Text_Normal"]={"role":"source_text","text":"판매 완료 %d건" % sold.size()}
	spec[p+"Nd_Count/Text_Disabled"]={"visible":false}
	spec[p+"Nd_Calculate/Text_Title_Disabled"]={"visible":false}
	spec[p+"Nd_Calculate/Text_Volume"]={"role":"source_text","text":_money(total)}
	spec[p+"Nd_Calculate/Btn_Calculate_All"]={"activate":Callable(self,"_settle"),"displaystate":not sold.is_empty()}
	spec[p+"Nd_Calculate/Btn_Calculate_All/Normal"]={"visible":not sold.is_empty()}
	spec[p+"Nd_Calculate/Btn_Calculate_All/Disabled"]={"visible":sold.is_empty()}
	spec[p+"Nd_Calculate/Btn_Calculate_All/Normal/Label"]={"role":"source_text","text":"정 산 (%d)" % sold.size()}
	spec[p+"Text_Message"]={"visible":sold.is_empty()}
	return spec

func _history_spec() -> Dictionary:
	var spec: Dictionary={}
	var p: String=S+"Trade_Tab_CalculateList/"
	var rows: Array=_view.get("history",[])
	var total: int=0
	for row: Dictionary in rows:total+=int(row.net)
	spec[p+"Nd_Count/Text_Disabled"]={"role":"source_text","text":"정산 내역 %d건" % rows.size()}
	spec[p+"Nd_Calculate/Text_Volume"]={"role":"source_text","text":_money(total)}
	spec[p+"Text_Message"]={"visible":rows.is_empty()}
	return spec

func _keypad_spec() -> Dictionary:
	var spec: Dictionary={}
	var k: String="Trade_Popup_Keypad/"
	spec[k+"Nd_Input_Bar/Nd_TextField/TextField"]={"role":"source_text_field","editor":_search_editor()}
	spec[k+"Nd_Input_Bar/Btn_Search"]={"activate":Callable(self,"_apply_query")}
	spec[k+"Nd_Input_Bar/Btn_Close"]={"activate":Callable(self,"_close_popup")}
	spec[k+"Nd_Input_Bar/Nd_TextField/Btn_Cancel"]={"activate":Callable(self,"_clear_query")}
	return spec

## 검색 조건: the button, the applied conditions under it and the popup.
func _filter_spec() -> Dictionary:
	var spec: Dictionary={}
	var b: String=SEARCH+"Nd_Button_Filter/"
	var active: bool=not (conditions.grades as Array).is_empty() or not (conditions.bless as Array).is_empty() or offer_conditions_active(conditions)
	var open: bool=popup=="filter"
	spec[b+"Btn_Normal"]={"visible":not (active or open),"activate":Callable(self,"_open_filter")}
	spec[b+"Btn_Pressed"]={"visible":active or open,"activate":Callable(self,"_open_filter")}
	var d: String=SEARCH+"Nd_Details/ListView/"
	# Unused condition lines stay hidden; the shown ones stand side by side.
	var span: Array=conditions.enchant
	if span==[0,ENCHANT_TOP]:spec[d+"Label_Enchant"]={"role":"source_text","text":"","visible":false}
	else:spec[d+"Label_Enchant"]={"role":"source_text","text":"강화: %s ~ %s" % [_enchant_name(int(span[0])),_enchant_name(int(span[1]))],"visible":true}
	if str(conditions.element).is_empty():spec[d+"Label_Elemental"]={"role":"source_text","text":"","visible":false}
	else:spec[d+"Label_Elemental"]={"role":"source_text","text":"속성 강화: %s %d단 ~ %d단" % [ELEMENT_NAMES.get(conditions.element,""),int(conditions.steps[0]),int(conditions.steps[1])],"visible":true}
	if (conditions.bless as Array).is_empty():spec[d+"Label_Bless"]={"role":"source_text","text":"","visible":false}
	else:spec[d+"Label_Bless"]={"role":"source_text","text":"축복: "+_names(conditions.bless,BLESS_NAMES),"visible":true}
	if (conditions.grades as Array).is_empty():spec[d+"Label_Grade"]={"role":"source_text","text":"","visible":false}
	else:spec[d+"Label_Grade"]={"role":"source_text","text":"등급: "+_names(conditions.grades,GRADE_NAMES),"visible":true}
	if not open:
		spec[SEARCH+"Popup_Filter"]=PAGE_HIDDEN
		return spec
	spec[SEARCH+"Popup_Filter"]={"visible":true}
	spec[FILTER+"Bg_World"]={"exclude":true}
	spec.merge(_range_spec(),true)
	spec[FILTER+"Btn_Reset"]={"activate":Callable(self,"_filter_reset")}
	spec[FILTER+"Btn_Yes"]={"activate":Callable(self,"_filter_apply")}
	spec[FILTER+"Btn_Cancel"]={"activate":Callable(self,"_close_popup")}
	for group: Array in [["Panel_Bless","bless",FILTER_BLESS],["Panel_Grade","grades",FILTER_GRADES]]:
		var chosen: Array=_draft.get(group[1],[])
		var p: String=FILTER+"ListView_Filter/"+str(group[0])+"/"
		spec[p+"Btn_All_On"]={"visible":chosen.is_empty(),"activate":Callable(self,"_filter_toggle").bind(str(group[1]),0)}
		spec[p+"Btn_All_Off"]={"visible":not chosen.is_empty(),"activate":Callable(self,"_filter_toggle").bind(str(group[1]),0)}
		for stem: String in group[2]:
			var code: int=int(group[2][stem])
			var on: bool=chosen.has(code)
			spec[p+stem+"_On"]={"visible":on,"activate":Callable(self,"_filter_toggle").bind(str(group[1]),code)}
			spec[p+stem+"_Off"]={"visible":not on,"activate":Callable(self,"_filter_toggle").bind(str(group[1]),code)}
	return spec

## 강화 / 속성 강화 panels: the two range sliders, their stop captions and the
## element buttons (the steps stay locked under Img_Lock until one is chosen).
func _range_spec() -> Dictionary:
	var spec: Dictionary={}
	var e: String=FILTER+"ListView_Filter/Panel_Enchant/Nd_Step/"
	var span: Array=_draft.get("enchant",[0,ENCHANT_TOP])
	spec[e+"Slider_Left"]={"role":"source_slider","percent":100.0*int(span[0])/ENCHANT_TOP,"activate":Callable(self,"_filter_slider").bind("enchant",0)}
	spec[e+"Slider_Right"]={"role":"source_slider","percent":100.0*int(span[1])/ENCHANT_TOP,"activate":Callable(self,"_filter_slider").bind("enchant",1)}
	for n: int in range(ENCHANT_TOP+1):
		var on: bool=n>=int(span[0]) and n<=int(span[1])
		spec[e+"Label_+%d_On" % n]={"visible":on}
		spec[e+"Label_+%d_Off" % n]={"visible":not on}
	var a: String=FILTER+"ListView_Filter/Panel_Attribute/"
	var element: String=str(_draft.get("element",""))
	spec[a+"Btn_All_On"]={"visible":element.is_empty(),"activate":Callable(self,"_filter_element").bind("")}
	spec[a+"Btn_All_Off"]={"visible":not element.is_empty(),"activate":Callable(self,"_filter_element").bind("")}
	for stem: String in FILTER_ELEMENTS:
		var on: bool=element==FILTER_ELEMENTS[stem]
		spec[a+stem+"_On"]={"visible":on,"activate":Callable(self,"_filter_element").bind(str(FILTER_ELEMENTS[stem]))}
		spec[a+stem+"_Off"]={"visible":not on,"activate":Callable(self,"_filter_element").bind(str(FILTER_ELEMENTS[stem]))}
	var steps: Array=_draft.get("steps",[STEP_LOW,STEP_TOP])
	var locked: bool=element.is_empty()
	for side: Array in [["Slider_Left",0],["Slider_Right",1]]:
		spec[a+"Nd_Step/"+str(side[0])]={"role":"source_slider","displaystate":not locked,"percent":100.0*(int(steps[side[1]])-STEP_LOW)/(STEP_TOP-STEP_LOW),"activate":Callable(self,"_filter_slider").bind("steps",int(side[1]))}
	for n: int in range(STEP_LOW,STEP_TOP+1):
		var on: bool=not locked and n>=int(steps[0]) and n<=int(steps[1])
		spec[a+"Nd_Step/Label_Step_%d_On" % n]={"visible":on}
		spec[a+"Nd_Step/Label_Step_%d_Off" % n]={"visible":not on}
	spec[a+"Nd_Step/Img_Lock"]={"visible":locked}
	return spec

static func _enchant_name(level: int) -> String:
	return "+%d이상" % level if level>=ENCHANT_TOP else "+%d" % level

## The stop a slider percent lands on: 강화 0..13, 속성 강화 1..5.
static func slider_stop(group: String, percent: float) -> int:
	if group=="enchant":return clampi(roundi(percent/100.0*ENCHANT_TOP),0,ENCHANT_TOP)
	return clampi(STEP_LOW+roundi(percent/100.0*(STEP_TOP-STEP_LOW)),STEP_LOW,STEP_TOP)

## A released range slider (end 0 = 최소, 1 = 최대); the ends never cross.
func _filter_slider(percent: float, group: String, end: int) -> Dictionary:
	if popup!="filter":return {"ok":false}
	var span: Array=(_draft.get(group,[0,ENCHANT_TOP] if group=="enchant" else [STEP_LOW,STEP_TOP]) as Array).duplicate()
	var stop: int=slider_stop(group,percent)
	if end==0:span[0]=mini(stop,int(span[1]))
	else:span[1]=maxi(stop,int(span[0]))
	_draft[group]=span
	_update_filter()
	# The drag moved the ball itself: it rests on the stop that is applied, also
	# when that is the one it came from or the other end's.
	var path: String=FILTER+"ListView_Filter/"+str({"enchant":"Panel_Enchant","steps":"Panel_Attribute"}[group])+"/Nd_Step/"+["Slider_Left","Slider_Right"][end]
	var ball: Dictionary=_locate(_scene,_out,path)
	if ball.get("ok",false):ball.player.set_bound_percent(ball.offset,float(_range_spec()[path].percent))
	return {"ok":true,"range":span}

func _filter_element(element: String) -> Dictionary:
	_draft["element"]=element
	return _update_filter()

static func _names(codes: Array, names: Dictionary) -> String:
	var parts: PackedStringArray=[]
	for code: Variant in codes:parts.append(str(names.get(int(code),str(code))))
	return ", ".join(parts)

## 직업: the list sort button (전체 / class name) and the class buttons.
func _class_spec(c: String) -> Dictionary:
	var spec: Dictionary={}
	var caption: String=ClassFilter.label(class_filter)
	spec[c+"Btn_Sort"]={"visible":true,"activate":Callable(self,"_toggle_class")}
	spec[c+"Btn_Sort/Normal"]={"visible":not choosing_class}
	spec[c+"Btn_Sort/Enable"]={"visible":choosing_class}
	spec[c+"Btn_Sort/Normal/Text_Class"]={"role":"source_text","text":caption}
	spec[c+"Btn_Sort/Enable/Text_Class"]={"role":"source_text","text":caption}
	spec[c+"Btn_Close"]={"visible":choosing_class,"activate":Callable(self,"_toggle_class")}
	spec[c+"Common_ButtonSet_Class_Layout"]={"visible":true} if choosing_class else PAGE_HIDDEN
	if not choosing_class:return spec
	var k: String=c+"Common_ButtonSet_Class_Layout/Nd_ButtonSet/"
	spec[k+"Btn_All_On"]={"visible":class_filter==0,"activate":Callable(self,"_choose_class").bind(0)}
	spec[k+"Btn_All_Off"]={"visible":class_filter!=0,"activate":Callable(self,"_choose_class").bind(0)}
	for stem: String in ClassFilter.BUTTON_CLASS:
		var id: int=int(ClassFilter.BUTTON_CLASS[stem])
		spec[k+"Btn_%s_On" % stem]={"visible":class_filter==id,"activate":Callable(self,"_choose_class").bind(id)}
		spec[k+"Btn_%s_Off" % stem]={"visible":class_filter!=id,"activate":Callable(self,"_choose_class").bind(id)}
	return spec

## --- Fill ------------------------------------------------------------------------

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	if _view.reclaimable:_fit_reclaim_label(root,out)
	if tab=="search":
		_place_conditions(root,out)
		_part_item_links(root,out)
	if popup=="filter":_fit_first_step(root,out)
	_raise_popups(root,out)
	var filled: Dictionary={"tab":tab,"popup":popup}
	match tab:
		"search":
			var tree: Dictionary=_fill_tree(root,out)
			if not tree.get("ok",false):return tree
			filled["category_rows"]=tree.rows
			if result_item>0:
				var listed: Dictionary=_fill_results(root,out)
				if not listed.get("ok",false):return listed
				filled["listings"]=listed.rows
			else:
				var items: Dictionary=_fill_items(root,out)
				if not items.get("ok",false):return items
				filled["items"]=items.rows
		"sell":
			var mine: Dictionary=_fill_mine(root,out)
			if not mine.get("ok",false):return mine
			filled["mine"]=mine.rows
		"calculate","history":
			var calc: Dictionary=_fill_calc(root,out)
			if not calc.get("ok",false):return calc
			filled["rows"]=calc.rows
	if popup=="buy":
		var shown: Dictionary=_mount_popup(root)
		if not shown.get("ok",false):return shown
		filled["popup_member"]=shown.member
	if popup=="keypad":call_deferred("_attach_editor")
	return filled.merged({"ok":true})

## The popups lie over the window. Its rows hold nodes with an authored zOrder
## (an order among siblings only, here a z_index of the whole window), which
## showed through them.
const POPUP_Z: int=8

func _raise_popups(root: Node2D, out: Dictionary) -> void:
	for page: String in [PAGE_FILTER,PAGE_KEYPAD]:
		var front: Dictionary=_locate(root,out,page)
		if front.get("ok",false):(front.player.source_nodes[front.offset] as Node2D).z_index=POPUP_Z

func _label_of(root: Node2D, out: Dictionary, suffix: String) -> Node2D:
	var located: Dictionary=_locate(root,out,suffix)
	var owner: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	return owner.get_meta("source_text") if is_instance_valid(owner) and owner.has_meta("source_text") else null

## Label_Step_1_On is stored with fontSize 100; the other nine steps have 18.
func _fit_first_step(root: Node2D, out: Dictionary) -> void:
	var step: String=FILTER+"ListView_Filter/Panel_Attribute/Nd_Step/Label_Step_1_"
	var lit: Node2D=_label_of(root,out,step+"On")
	var off: Node2D=_label_of(root,out,step+"Off")
	if lit==null or off==null:return
	var options: Dictionary=lit.original_options.duplicate(true)
	options.fontSize=off.original_options.fontSize
	lit.configure(lit.original_font,options,lit.original_size)

## The applied conditions side by side: each is as wide as its text (the
## authored cells hold 94), narrowed together when the 378 wide list is short.
const CONDITION_LABELS: Array[String]=["Label_Enchant","Label_Elemental","Label_Bless","Label_Grade"]
const CONDITION_GAP: float=14.0
const CONDITION_WIDTH: float=378.0
func _place_conditions(root: Node2D, out: Dictionary) -> void:
	var labels: Array[Node2D]=[]
	var total: float=-CONDITION_GAP
	for name: String in CONDITION_LABELS:
		var path: String=SEARCH+"Nd_Details/ListView/"+name
		var label: Node2D=_label_of(root,out,path)
		if label==null or not bool(_pending_spec.get(path,{}).get("visible",false)):continue
		labels.append(label)
		total+=label.source_block().size.x+CONDITION_GAP
	var fit: float=minf(1.0,CONDITION_WIDTH/maxf(1.0,total))
	var left: float=0.0
	for label: Node2D in labels:
		var block: Rect2=label.source_block()
		var origin: Node2D=label.get_parent()
		label.scale=Vector2(fit,fit)
		label.position=Vector2(left-origin.position.x-(origin.get_parent() as Node2D).position.x-block.position.x*fit,block.get_center().y*(1.0-fit))
		left+=(block.size.x+CONDITION_GAP)*fit

## Btn_Collection and Btn_Production are authored on one spot (187 wide). An
## item with both keeps them side by side (TWILIGHT 근사).
const ITEM_LINK_STEP: float=195.0
func _part_item_links(root: Node2D, out: Dictionary) -> void:
	if result_item<=0:return
	var located: Dictionary=_locate(root,out,SEARCH+"Btn_Collection")
	if not located.get("ok",false):return
	var button: Node2D=located.player.source_nodes[located.offset]
	if not button.has_meta("authored_x"):button.set_meta("authored_x",button.position.x)
	button.position.x=float(button.get_meta("authored_x"))-(0.0 if _craft_links(result_item).is_empty() else ITEM_LINK_STEP)

func _fit_reclaim_label(root: Node2D, out: Dictionary) -> void:
	var suffix: String="Btn_Sell_On" if tab=="sell" else "Btn_Sell_Off"
	var located: Dictionary=_locate(root,out,S+"Nd_TabMenu/"+suffix+"/Label")
	if not located.get("ok",false):return
	var owner: Node=located.player.source_nodes.get(located.offset)
	var label: Node2D=owner.get_meta("source_text") if is_instance_valid(owner) and owner.has_meta("source_text") else null
	if not is_instance_valid(label):return
	# Authored button width 165, left-aligned text at x≈66, and a small
	# right inset. The replacement caption is longer than the original.
	var width: float=METRICS.width(label.original_font,str(label.original_options.text),int(label.original_options.fontSize))
	if width>94.0:label.scale.x=94.0/width

func _fill_tree(root: Node2D, out: Dictionary) -> Dictionary:
	var rows: Array=[]
	var subs: Dictionary={}
	# A category tap restages the tree. Only its currently shown authored
	# face needs a texture, label and hit target in this stage.
	for top: Dictionary in market.categories():
		var on: bool=int(top.id)==open_top
		var label: String=str(top.name)
		rows.append({"member":TOP_ROW,"spec":{"Panel/Btn_Normal":{"visible":not on,"exclude":on,"activate":Callable(self,"_top_pressed").bind(int(top.id))},
			"Panel/Btn_Pressed":{"visible":on,"exclude":not on,"activate":Callable(self,"_top_pressed").bind(int(top.id))},
			"Panel/Btn_Normal/Label":{"role":"source_text","text":label},"Panel/Btn_Pressed/Label":{"role":"source_text","text":label},
			"Panel/Btn_Pressed/Img_World":{"visible":false},"Panel/Nd_Star":{"visible":false}}})
		if on:
			for child: Dictionary in top.children:
				subs[int(child.id)]=rows.size()
				rows.append(_sub_row(child))
	var listed: Dictionary=_fill_list(root,out,SEARCH+"ListView_Button",rows)
	if not listed.get("ok",false):return listed
	_sub_scenes.clear()
	for id: int in subs:_sub_scenes[id]=listed.scenes[subs[id]]
	return {"ok":true,"rows":rows.size()}

func _sub_row(child: Dictionary) -> Dictionary:
	var picked: bool=int(child.id)==category
	var name: String=str(child.name)
	return {"member":SUB_ROW,"spec":{"Panel/Btn_Normal":{"visible":not picked,"exclude":picked,"activate":Callable(self,"_category_pressed").bind(int(child.id))},
		"Panel/Btn_Pressed":{"visible":picked,"exclude":not picked,"activate":Callable(self,"_category_pressed").bind(int(child.id))},
		"Panel/Btn_Normal/Label":{"role":"source_text","text":name},"Panel/Btn_Pressed/Label":{"role":"source_text","text":name}}}

## Mounted sub category rows by id. Another sub category of the open list
## remakes only the row left and the row pressed, in their places.
var _sub_scenes: Dictionary={}
func _repick_subs(ids: Array[int]) -> bool:
	for top: Dictionary in market.categories():
		for child: Dictionary in top.children:
			var old: Variant=_sub_scenes.get(int(child.id))
			if int(child.id) not in ids or not is_instance_valid(old):continue
			var row: Dictionary=_sub_row(child)
			var key: String=str((old as Node).get_meta(ROW_LIST_META,""))
			var built: Dictionary=_scene_of(row.member,row.spec,{},key)
			if not built.get("ok",false):return false
			built.scene.position=(old as Node2D).position
			(old as Node).get_parent().add_child(built.scene)
			built.scene.set_meta(ROW_LIST_META,key)
			_forward_row_drags(built.scene,key)
			(old as Node2D).hide()
			(old as Node).queue_free()
			_sub_scenes[int(child.id)]=built.scene
	return true

func _slot_spec(prefix: String) -> Dictionary:
	var spec: Dictionary={}
	for hidden: String in SLOT_HIDDEN:spec[prefix+hidden]={"exclude":true}
	spec[prefix+"Sp_Select"]={"visible":false}
	spec[prefix+"Text_Amount"]={"visible":false}
	return spec

func _fill_items(root: Node2D, out: Dictionary) -> Dictionary:
	return _fill_market_list(root,out,SEARCH+"Tab_Search_Category/ListView",_view.get("items",[]),ITEM_ROW,_item_spec)

## An item name in its original grade colour (Grade.ColorID -> ColorTable,
## the row's GradeID or else its ItemClass.GradeID), the same rule as the bag
## name and the item tooltip title (user 2026-12-11 "거래소 아이템명 등급에
## 맞도록"). Without the grade or the colour the authored text colour stays.
static func name_spec(row: Dictionary) -> Dictionary:
	var spec: Dictionary={"role":"source_text","text":str(row.get("name",""))}
	var grade_id: int=int(row.get("grade",0)) if (row.get("grade") is int or row.get("grade") is float) else 0
	if grade_id<=0:
		var source: Dictionary=IDENTITY.row(int(row.get("item_class_id",0)))
		grade_id=int(source.get("GradeID",0)) if (source.get("GradeID") is int or source.get("GradeID") is float) else 0
	var color: Dictionary=GRADE.color_info({"source_grade_id":grade_id}) if grade_id>0 else {}
	if color.get("ok",false):
		var tint: Color=color.color
		spec["color"]=[int(round(tint.r*255.0)),int(round(tint.g*255.0)),int(round(tint.b*255.0))]
	return spec

func _item_spec(row: Dictionary) -> Dictionary:
	var spec: Dictionary=_slot_spec("Common_Slim_ItemSlot/")
	spec["Common_Slim_ItemSlot/Btn"]={"activate":Callable(self,"_item_details").bind(int(row.item_class_id))}
	spec["Panel/Btn_SellList"]={"activate":Callable(self,"_item_pressed").bind(int(row.item_class_id),int(row.get("bless_raw",1)))}
	var count: int=int(row.count)
	var label: String="TWILIGHT 매물 %d건 · %s" % [count,_price_basis(str(row.get("price_basis","")))]
	if count==0:label="가격 자료 없음" if str(row.get("price_basis","" )).is_empty() else "오늘 구매 가능 매물 없음"
	spec["Panel/Text_Volume"]={"role":"source_text","text":_unit(float(row.get("unit_price",row.min_price))) if count>0 else "-"}
	spec["Panel/Text_Class"]={"visible":false}
	spec["Panel/Text_Info"]={"role":"source_text","text":label}
	spec["Panel/Text__ItemName"]=name_spec(row)
	return spec

func _fill_results(root: Node2D, out: Dictionary) -> Dictionary:
	return _fill_market_list(root,out,SEARCH+"Tab_Search_Result/ListView",_view.get("listings",[]),RESULT_ROW,_result_spec)

func _result_spec(row: Dictionary) -> Dictionary:
	var spec: Dictionary=_slot_spec("Common_Slim_ItemSlot/")
	spec["Common_Slim_ItemSlot/Btn"]={"activate":Callable(self,"_item_details").bind(int(row.item_class_id))}
	spec["Panel/Btn_Normal"]={"activate":Callable(self,"_listing_pressed").bind(str(row.key))}
	spec["Panel/Btn_Pressed"]={"visible":false}
	spec["Panel/Btn_CheckBox"]={"visible":false}
	spec["Panel/Text_Volume_1"]={"role":"source_text","text":_money(int(row.bundle_price))}
	spec["Panel/Text_Volume_2"]={"role":"source_text","text":_unit(float(row.unit_price))}
	spec["Panel/Text_Time"]={"role":"source_text","text":"%s개" % _money(int(row.bundle_size))}
	spec["Panel/Text_Class"]={"visible":false}
	spec["Panel/Nd_TextSet/Text_Info"]={"role":"source_text","text":"TWILIGHT · "+_price_basis(str(row.get("price_basis","")))}
	spec["Panel/Nd_TextSet/Text_Info_Skill"]={"visible":false}
	spec["Panel/Nd_TextSet/Nd_Set"]={"visible":false}
	spec["Panel/Text_Info"]={"visible":false}
	spec["Panel/Text__ItemName"]=name_spec(row)
	return spec

## Search summaries and individual listings are the large market lists.
## Keep their full data and original spacing, but prepare and paint just the
## rows in and near the original clip. Other tabs use their existing lists.
func _fill_market_list(root: Node2D, out: Dictionary, suffix: String, items: Array, member: String, spec: Callable) -> Dictionary:
	var list: Dictionary=_list(root,out,suffix)
	if not list.get("ok",false):return list
	var size: Vector2=list.size
	var geometry: Dictionary=_row_geometry(member)
	var gap: float=float(_node_options(out,suffix).get("itemMargin",0))
	var pitch: float=float(geometry.size.y)+gap
	if size.y<=0.0 or pitch<=0.0:return _fail("source_trade_window_market_list_geometry_invalid")
	var key: String=list.key
	var state: Dictionary={
		"content":list.content,"min":minf(0.0,size.y-items.size()*pitch+gap),"value":0.0,
		"market_rows":items,"member":member,"spec":spec,"size":size,"geometry":geometry,
		"pitch":pitch,"mounted":{},"span":Vector2i(-1,-1),
	}
	var mounted: Dictionary=_mount_market_rows(key,state,0.0)
	if not mounted.get("ok",false):return mounted
	_scrolls[key]=state
	return {"ok":true,"rows":items.size(),"pictures":mounted.pictures}

static func _market_span(count: int, scroll: float, height: float, pitch: float) -> Vector2i:
	var top: float=-scroll
	return Vector2i(maxi(0,floori(top/pitch)-1),mini(count,ceili((top+height)/pitch)+1))

func _mount_market_rows(key: String, state: Dictionary, scroll: float) -> Dictionary:
	var items: Array=state.market_rows
	var size: Vector2=state.size
	var span: Vector2i=_market_span(items.size(),scroll,size.y,state.pitch)
	if span==state.span:return {"ok":true,"pictures":0}
	var mounted: Dictionary=state.mounted
	var prepared: Dictionary={}
	var pictures: int=0
	var spec: Callable=state.spec
	for index: int in range(span.x,span.y):
		if mounted.has(index):continue
		var row: Dictionary=items[index]
		var row_out: Dictionary={}
		var built: Dictionary=_scene_of(state.member,spec.call(row),row_out,key)
		if not built.get("ok",false):
			for pending: Node2D in prepared.values():pending.free()
			return built
		var scene: Node2D=built.scene
		if _class_picture(scene,row_out,"Common_Slim_ItemSlot/Sp_IconSample",int(row.item_class_id)):pictures+=1
		_bind_item_details(scene,row_out,int(row.item_class_id))
		prepared[index]=scene
	# Keep the committed rows and hit targets on a failed scroll build.
	for index: int in mounted.keys():
		if index>=span.x and index<span.y:continue
		var previous: Node2D=mounted[index]
		mounted.erase(index)
		previous.hide()
		previous.queue_free()
	var extent: Vector2=state.geometry.size
	for index: int in prepared:
		var scene: Node2D=prepared[index]
		_place(state.content,scene,state.geometry,Vector2((size.x-extent.x)*0.5,size.y-extent.y-state.pitch*float(index)))
		scene.set_meta(ROW_LIST_META,key)
		_forward_row_drags(scene,key)
		mounted[index]=scene
	state.span=span
	return {"ok":true,"pictures":pictures}

func _bind_item_details(scene: Node2D, out: Dictionary, item_class_id: int) -> void:
	var icon: Dictionary=_locate(scene,out,"Common_Slim_ItemSlot/Btn")
	if icon.get("ok",false):
		var slot: Node=icon.player.source_nodes[icon.offset]
		while is_instance_valid(slot) and slot!=scene:
			if slot.get_meta("original_ui_source",{}).get("scene")=="UI/CommonUi/Common_Slot.csb":
				slot.set_meta("source_slot_routed",true)
			slot=slot.get_parent()
	# The name is an authored Text node. Reuse its hit rectangle and the
	# native gesture router, with no additional visual state or pixels.
	var title: Dictionary=_locate(scene,out,"Panel/Text__ItemName")
	if not title.get("ok",false):return
	var node: Node2D=title.player.source_nodes[title.offset]
	var extent: Array=node.get_meta("source_size",[])
	if extent.size()!=2:return
	var target: SourceButton=SourceButton.new()
	node.get_node("SourceContentOrigin").add_child(target)
	node.set_meta("source_button",target)
	target.bind_activation(Callable(self,"_item_details").bind(item_class_id),Vector2(extent[0],extent[1]),true)

## [param from_popup]: the purchase popup's own item slot (other popups block it).
func _item_details(item_class_id: int, from_popup: bool=false) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if not popup.is_empty() and not from_popup:return {"ok":false}
	var result: Dictionary=ItemInfo.toggle(hud(),item_class_id)
	if result.get("ok",false):_detail_reference="" if result.get("closed",false) else str(result.get("reference",""))
	return result

func _close_item_details() -> void:
	if _detail_reference.is_empty():return
	var host: Object=hud()
	if host!=null:
		var controller: Object=host.get("original_main_ui_controller")
		if is_instance_valid(controller) and controller.item_tooltip_is_open() and controller.item_tooltip().reference==_detail_reference:
			controller.close_item_tooltip()
	_detail_reference=""

func _scroll_to(key: String, value: float) -> void:
	var state: Dictionary=_scrolls.get(key,{})
	if state.has("market_rows") and is_instance_valid(state.content):
		var mounted: Dictionary=_mount_market_rows(key,state,clampf(value,float(state.min),0.0))
		if not mounted.get("ok",false):return
	super._scroll_to(key,value)

func _fill_mine(root: Node2D, out: Dictionary) -> Dictionary:
	var mine: Array=[]
	for row: Dictionary in _view.get("mine",[]):
		if str(row.status)!="sold":mine.append(row)
	var rows: Array=[]
	for row: Dictionary in mine:
		var status: String=str(row.status)
		var spec: Dictionary=_slot_spec("Common_Slim_ItemSlot/")
		spec["Panel/Btn_CheckBox"]={"visible":false}
		spec["Panel/Text__ItemName"]=name_spec(row)
		spec["Panel/Text_Volume_1"]={"role":"source_text","text":_money(int(row.price))}
		spec["Panel/Text_Volume_2"]={"role":"source_text","text":_unit(float(row.price)/float(maxi(1,int(row.quantity))))}
		spec["Panel/Text_Class"]={"visible":false}
		spec["Panel/Nd_TextSet/Text_Info"]={"role":"source_text","text":"수량 %s" % _money(int(row.quantity))}
		spec["Panel/Nd_TextSet/Text_Info_Skill"]={"visible":false}
		spec["Panel/Nd_TextSet/Nd_Set"]={"visible":false}
		spec["Panel/Img_Disabled"]={"visible":status=="expired"}
		spec["Panel/Text_Mode_Set/Text_Fail"]={"visible":status=="expired"}
		spec["Panel/Text_Mode_Set/Text_Time"]={"role":"source_text","text":_remaining(int(row.remaining_seconds)),"visible":status=="selling"}
		spec["Panel/Text_Mode_Set/Text_Ready"]={"visible":false}
		spec["Panel/Button_Set/Btn_Cancel"]={"visible":status=="selling","activate":Callable(self,"_take_back").bind(str(row.id))}
		spec["Panel/Button_Set/Btn_Return"]={"visible":status=="expired","activate":Callable(self,"_take_back").bind(str(row.id))}
		spec["Panel/Button_Set/Btn_Server"]={"visible":false}
		rows.append({"member":SELL_ROW,"spec":spec})
	var listed: Dictionary=_fill_list(root,out,SELL+"Nd_Trade_Registration/ListView",rows)
	if not listed.get("ok",false):return listed
	for index: int in range((listed.scenes as Array).size()):
		_class_picture(listed.scenes[index],listed.outs[index],"Common_Slim_ItemSlot/Sp_IconSample",int(mine[index].item_class_id))
	return {"ok":true,"rows":rows.size()}

func _fill_calc(root: Node2D, out: Dictionary) -> Dictionary:
	var history: bool=tab=="history"
	var source: Array=_view.get("history" if history else "sold",[])
	var rows: Array=[]
	for row: Dictionary in source:
		var spec: Dictionary=_slot_spec("Common_Slim_ItemSlot/")
		spec["Panel/Text__ItemName"]=name_spec(row)
		spec["Panel/Text_Class"]={"visible":false}
		spec["Panel/Nd_TextSet/Text_Info"]={"role":"source_text","text":"수량 %s · 세금 %d%% (%s)" % [_money(int(row.quantity)),Market.TAX_PERCENT,APPROX]}
		spec["Panel/Nd_TextSet/Text_Info_Skill"]={"visible":false}
		spec["Panel/Nd_TextSet/Nd_Set"]={"visible":false}
		spec["Panel/Text_Volume_1"]={"role":"source_text","text":_money(int(row.gross))}
		spec["Panel/Text_Volume_2"]={"role":"source_text","text":_money(int(row.net))}
		spec["Panel/Text_Time"]={"role":"source_text","text":_date(int(row.get("sold_at",row.get("sell_at",0))))}
		spec["Panel/Img_Disabled"]={"visible":history}
		spec["Panel/Text_Notice"]={"visible":false}
		rows.append({"member":CALC_ROW,"spec":spec})
	var list_key: String=S+("Trade_Tab_CalculateList" if history else "Trade_Tab_Calculate")+"/Nd_List/ListView"
	var listed: Dictionary=_fill_list(root,out,list_key,rows)
	if not listed.get("ok",false):return listed
	for index: int in range((listed.scenes as Array).size()):
		_class_picture(listed.scenes[index],listed.outs[index],"Common_Slim_ItemSlot/Sp_IconSample",int(source[index].item_class_id))
	return {"ok":true,"rows":rows.size()}

## The original ItemClass row's own icon; none -> the slot stays empty.
func _class_picture(scene: Node2D, out: Dictionary, suffix: String, item_class_id: int) -> bool:
	var located: Dictionary=_locate(scene,out,suffix)
	if not located.get("ok",false) or not Images.selected():return false
	var row: Dictionary=SOURCE.row("ItemClass",item_class_id)
	if row.is_empty():return false
	return _show_trade_picture(located,Images.describe_item_class_row(row),item_class_id)

func _show_trade_picture(located: Dictionary, info: Dictionary, item_id: int) -> bool:
	if info.get("texture") is Texture2D:
		return _show_picture(located.player,located.offset,{"ok":true,"texture":info.texture,"status":str(info.get("status","")),"provenance":info.get("provenance",{}),"role":"trade_item"})
	var host: Object=hud()
	if not host is Node or info.get("reason")!="unsupported_csb":return false
	var slot: Dictionary=Scene.external_scene_slot_contract(_pack,located.member,located.offset)
	var binding: Dictionary=NativeIcons.request(host,info,{"source_slot_contract":slot,"member":located.member,"node_offset":located.offset,"reference":"m523:item:"+str(item_id)})
	return _show_picture(located.player,located.offset,binding)

## --- Purchase popup -----------------------------------------------------------

func _mount_popup(root: Node2D) -> Dictionary:
	var spec: Dictionary=_slot_spec("Common_Slim_ItemSlot/")
	spec["Fx_Popup_LeftUp"]={"exclude":true}
	spec["Fx_Popup_RightBottom"]={"exclude":true}
	spec["Btn_Cancel"]={"activate":Callable(self,"_close_popup")}
	spec["Nd_Item/Nd_TextSet/Text_Info_Skill"]={"visible":false}
	spec["Nd_Item/Nd_TextSet/Nd_Set"]={"visible":false}
	var quoted: Dictionary=market.quote_buy(popup_key)
	# Dictionary.get evaluates its default eagerly. A successful quote
	# already owns this row and must not enumerate listings again.
	var row: Dictionary=quoted.row if quoted.has("row") else market.listing(popup_key)
	_displayed_offer=_offer_terms(row) if quoted.get("ok",false) else []
	_buy_serial+=1
	var item_class_id: int=int(row.get("item_class_id",0))
	spec["Nd_Item/Common_Slim_ItemSlot/Btn"]={"activate":Callable(self,"_item_details").bind(item_class_id,true)}
	spec["Nd_Item/Text__ItemName"]=name_spec(row)
	spec["Nd_Item/Nd_TextSet/Text_Info"]={"role":"source_text","text":"%s개" % _money(int(row.get("bundle_size",0)))+(" · "+APPROX if bool(row.get("approx",false)) else "")}
	spec["Nd_Buy_All/Text_Volume"]={"role":"source_text","text":_money(int(row.get("bundle_price",0)))}
	spec["Nd_Buy/Text_Volume"]={"role":"source_text","text":_unit(float(row.get("unit_price",0.0)))}
	spec["Nd_Diamond/Text_Volume"]={"role":"source_text","text":_money(market.diamonds())}
	var reference: float=float(row.get("unit_price",0.0)) if int(row.get("bless_raw",1))>1 else market.reference_unit_price(item_class_id)
	spec["Nd_Notice"]={"visible":float(row.get("unit_price",0.0))>reference*1.2}
	spec["Text_Message"]={"role":"source_text","text":"구매 하시겠습니까?" if quoted.get("ok",false) else str(quoted.get("reason",""))}
	spec["Btn_Yes"]={"activate":Callable(self,"_buy_confirmed").bind(_buy_serial),"displaystate":quoted.get("ok",false)}
	var out: Dictionary={}
	var built: Dictionary=_scene_of(BUY_POPUP,spec,out)
	if not built.get("ok",false):return built
	root.add_child(built.scene)
	built.scene.z_index=POPUP_Z
	_popup_scene=built.scene
	if item_class_id>0:_class_picture(built.scene,out,"Nd_Item/Common_Slim_ItemSlot/Sp_IconSample",item_class_id)
	return {"ok":true,"member":BUY_POPUP}

func _search_editor() -> LineEdit:
	if not is_instance_valid(_editor):
		_editor=preload("res://scripts/ui/native_touch_line_edit.gd").new()
		_editor.name="TradeWindowSearch"
		_editor.max_length=20
		_editor.visible=false
		var parent: Object=_parent.get_ref() if _parent!=null else null
		if parent is Node:(parent as Node).add_child(_editor)
		_editor.text_submitted.connect(func(_text: String) -> void:_apply_query())
	_editor.text=query
	return _editor

func _attach_editor() -> void:
	if not is_open() or popup!="keypad":return
	var located: Dictionary=_locate(_scene,_out,"Trade_Popup_Keypad/Nd_Input_Bar/Nd_TextField/TextField")
	if not located.get("ok",false):return
	var node: Variant=located.player.source_nodes.get(located.offset)
	var field: Variant=node.get_meta("source_text_field",null) if is_instance_valid(node) and node.has_meta("source_text_field") else null
	if field==null or not field.has_method("attach_editor"):return
	if not field.attach_editor().get("ok",false):return
	_field=field
	if is_instance_valid(_editor):
		_editor.grab_focus()
		if _editor.has_method("edit"):_editor.call("edit")

func _release_editor() -> void:
	# The field hands the editor back before its scene is freed.
	if _field!=null and is_instance_valid(_field) and _field.has_method("release_editor"):_field.release_editor()
	_field=null
	if is_instance_valid(_editor):
		_editor.visible=false
		_editor.release_focus()

## --- Actions -------------------------------------------------------------------

## The popups lie over the window: what is behind them takes no press (they
## have no full-screen touch panel of their own; the original's input rule is
## not confirmed). The tabs above 검색 조건 and the name search stay usable.
func _behind_popup() -> bool:
	return not popup.is_empty()

func _set_tab(name: String) -> Dictionary:
	if popup=="buy":return _ignore()
	tab=name
	popup=""
	result_item=0
	return _stage()

func _top_pressed(id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _behind_popup():return _ignore()
	open_top=0 if open_top==id else id
	category=id
	result_item=0
	return _update(["tree","items"])

func _category_pressed(id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _behind_popup():return _ignore()
	var left: int=category
	category=id
	result_item=0
	if is_open() and _sub_scenes.has(id) and _repick_subs([left,id]):return _update(["items"])
	return _update(["tree","items"])

func _item_pressed(id: int, bless: int=1) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if _behind_popup():return _ignore()
	result_item=id
	result_bless=bless
	return _update(["results"])

func _back_to_items() -> Dictionary:
	if _behind_popup():return _ignore()
	result_item=0
	return _update(["items"])

func _refresh_pressed() -> Dictionary:
	if _behind_popup():return _ignore()
	return _update(["results" if result_item>0 else "items"],true)

func _reset_search() -> Dictionary:
	if _behind_popup():return _ignore()
	category=0
	open_top=0
	query=""
	result_item=0
	if is_instance_valid(_editor):_editor.text=""
	return _update(["tree","items"],true)

func _open_keypad() -> Dictionary:
	if _behind_popup():return _ignore()
	popup="keypad"
	return _update([])

func _apply_query() -> Dictionary:
	if is_instance_valid(_editor) and _editor.has_method("apply_ime"):_editor.call("apply_ime")
	var text: String=_editor.text.strip_edges() if is_instance_valid(_editor) else query
	_release_editor()
	popup=""
	query=text
	category=0 if not text.is_empty() else category
	open_top=0 if not text.is_empty() else open_top
	result_item=0
	return _update(["tree","items"],true)

func _clear_query() -> Dictionary:
	if is_instance_valid(_editor):_editor.text=""
	return {"ok":true}

func _close_popup() -> Dictionary:
	var bought: bool=popup=="buy" and is_instance_valid(_popup_scene)
	_end_purchase()
	_release_editor()
	popup=""
	if not bought:return _update([])
	_drop_popup()
	return last_result

## A quick second tap on 확 인 falls on the offer that lay behind the popup.
const AFTER_PURCHASE_MSEC: int=400
var _bought_at: int=-AFTER_PURCHASE_MSEC

func _listing_pressed(key: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	if Time.get_ticks_msec()-_bought_at<AFTER_PURCHASE_MSEC:return _ignore()
	if _behind_popup():return _ignore()
	_close_item_details()
	popup="buy"
	popup_key=key
	if not is_open() or not last_result.get("filled") is Dictionary:return _stage()
	var shown: Dictionary=_mount_popup(_scene)
	if not shown.get("ok",false):return _stage()
	last_result.filled["popup_member"]=shown.member
	return last_result

static func _offer_terms(row: Dictionary) -> Array:
	return [str(row.get("key","")),int(row.get("item_class_id",0)),int(row.get("bless_raw",1)),
		int(row.get("enchant",0)),int(row.get("bundle_size",0)),int(row.get("bundle_price",0))]

func _end_purchase() -> void:
	_buy_serial+=1
	_displayed_offer=[]
	popup_key=""

func _buy_confirmed(serial: int=-1) -> Dictionary:
	if not is_open() or popup!="buy" or popup_key.is_empty() or (serial>=0 and serial!=_buy_serial):
		return {"ok":false,"reason":"구매창이 닫혔습니다"}
	var phase: int=FRAME_HITCH.now()
	var selected: String=popup_key
	var expected: Array=_displayed_offer
	_end_purchase()
	popup=""
	# The market still checks ownership, supply, stock day, balance and
	# save state. Do not turn a disabled or stale quote into a new order.
	var result: Dictionary
	if expected.is_empty() or _offer_terms(market.listing(selected))!=expected:
		result={"ok":false,"reason":"매물 정보를 다시 확인하세요"}
	else:
		result=market.buy(selected)
	phase=FRAME_HITCH.detail_next("trade.buy",phase)
	_message(str(result.get("message",result.get("reason",""))))
	if result.get("ok",false) and _current_listings().is_empty():result_item=0
	phase=FRAME_HITCH.detail_next("trade.listings",phase)
	_drop_popup()
	_update(["results"] if result_item>0 else [],true)
	if result.get("ok",false):_bought_at=Time.get_ticks_msec()
	FRAME_HITCH.detail("trade.window_stage",phase)
	return result

func _open_filter() -> Dictionary:
	if _behind_popup():return _ignore()
	_close_item_details()
	_release_editor()
	_draft=conditions.duplicate(true)
	popup="filter"
	return _update([])

func _filter_toggle(group: String, code: int) -> Dictionary:
	var chosen: Array=_draft.get(group,[]).duplicate()
	if code==0:chosen.clear()
	elif chosen.has(code):chosen.erase(code)
	else:chosen.append(code)
	chosen.sort()
	_draft[group]=chosen
	return _update_filter()

func _filter_reset() -> Dictionary:
	_draft=default_conditions()
	return _update_filter()

func _filter_apply() -> Dictionary:
	conditions=default_conditions()
	conditions.merge(_draft.duplicate(true),true)
	popup=""
	result_item=0
	return _update(["items"],true)

func _toggle_class() -> Dictionary:
	if _behind_popup():return _ignore()
	choosing_class=not choosing_class
	return _update([])

func _choose_class(class_id: int) -> Dictionary:
	if _behind_popup():return _ignore()
	class_filter=class_id
	choosing_class=false
	return _update(["items"],true)

func _sort_pressed(index: int) -> Dictionary:
	if _behind_popup():return _ignore()
	if sort_key==index:sort_up=not sort_up
	else:
		sort_key=index
		sort_up=true
	return _update(["results"])

func _has_collection(item_class_id: int) -> bool:
	var owner: Object=world()
	var book: Object=owner.get("item_book523") if owner!=null else null
	return item_class_id>0 and book!=null and book.has_method("has_collection_item") and bool(book.call("has_collection_item",item_class_id))

## The item's connected craft recipes (one table read per item and opening).
var _craft_memo: Dictionary={}
func _craft_links(item_class_id: int) -> Array[Dictionary]:
	if _craft_memo.has(item_class_id):return _craft_memo[item_class_id]
	var owner: Object=world()
	var crafting: Object=owner.get("crafting") if owner!=null else null
	var links: Array[Dictionary]=[]
	if item_class_id>0 and crafting!=null:links=Acquisition.connected_crafts(item_class_id,crafting.get("recipes"),true)
	_craft_memo[item_class_id]=links
	return links

## 컬렉션 이동: the item's original collection over the trade window.
func _collection_pressed() -> Dictionary:
	if _behind_popup():return _ignore()
	var id: int=result_item
	if not _has_collection(id):
		_message("이 아이템이 포함된 컬렉션이 없습니다.")
		return {"ok":false,"handled":true,"code":"source_trade_collection_unavailable"}
	var owner: Object=hud()
	var controller: Variant=owner.get("original_main_ui_controller") if owner!=null else null
	if not is_instance_valid(controller) or not controller.has_method("try_open_overlay_window"):return _fail("source_trade_collection_controller_unavailable")
	var opened: Dictionary=controller.try_open_overlay_window("item_book",[id,"",false])
	if opened.get("ok",false):controller.close_feature_windows("item_book")
	else:_message("이 아이템의 원본 컬렉션을 열 수 없습니다.")
	return opened

## 제작 이동: the item's craft recipes (the original acquisition popup).
func _production_pressed() -> Dictionary:
	if _behind_popup():return _ignore()
	var links: Array[Dictionary]=_craft_links(result_item)
	var owner: Object=hud()
	if links.is_empty() or owner==null or not owner.has_method("open_item_acquisition523"):
		_message("현재 열 수 있는 제작식이 없습니다.")
		return {"ok":false,"handled":true}
	var opened: Dictionary=owner.call("open_item_acquisition523",result_item,str(market.item(result_item).get("name","")),"",links)
	if not opened.get("handled",false):_message("제작식 목록을 열 수 없습니다.")
	return opened

## The offers of the open list: ordinary, or a scroll's blessed offers.
func _current_listings() -> Array:
	if result_bless>1:return market.blessed_listings(result_item,result_bless) if market.has_method("blessed_listings") else []
	return market.listings(result_item)

func _take_back(id: String) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	var result: Dictionary=market.take_back(id)
	_message(str(result.get("message",result.get("reason",""))))
	_stage()
	return result

func _take_back_all(status: String) -> Dictionary:
	var done: int=0
	var last: Dictionary={}
	for row: Dictionary in market.my_listings():
		if str(row.status)!=status:continue
		last=market.take_back(str(row.id))
		if not last.get("ok",false):break
		done+=1
	_message(("%d건 처리 완료" % done) if last.get("ok",false) or done>0 else str(last.get("reason","처리할 아이템이 없습니다")))
	_stage()
	return {"ok":done>0,"done":done}

func _settle() -> Dictionary:
	var result: Dictionary=market.settle_all()
	_message(str(result.get("message",result.get("reason",""))))
	_stage()
	return result
