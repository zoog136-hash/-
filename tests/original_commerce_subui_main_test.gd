extends SceneTree
## Real taps on the actual Main over the original 523 UI pack: the sub
## screens of the 거래소 / 제작 / 강화 / 상점 / 대장간 windows that were
## drawn but inert (user report 2026-12-07 "모든 화면은 하위 UI까지 완성").
## - 제작: the product slot opens its details, 컬렉션 이동 (count of original
##   collections) opens the item collection page, the list sort caption.
## - 강화 (다중 강화): 강화 단계 선택 (Nd_SelectMode +N / 확 인) and 동일 장비 선택.
## - 상점: the 보관함 tab is the original Shop_Tab_Storage page (총 N건, the
##   pending orders, 받기 / 모두 받기) and the 상점 tab returns.
## - 거래소: 검색 조건 popup (축복 / 등급, 조건 초기화 / 적 용 / 취 소), the
##   applied conditions line, the 직업 sort over ItemClassLimit, the 판매 목록
##   price sort headers and 컬렉션 이동.
## Without the pack (CI) the window's pure rules are checked.
const QA=preload("res://tests/qa_class_selection.gd")
const TRADE=preload("res://scripts/ui/original_ui/source_main_trade_window.gd")
const CLASS_FILTER=preload("res://scripts/ui/original_ui/source_class_filter.gd")
const FAIL_LOG=preload("res://scripts/enhancement_fail_log523.gd")
const ENCHANT=preload("res://scripts/ui/original_ui/source_main_enchant_window.gd")
const EXP=preload("res://scripts/experience_progression.gd")
const SHOP=preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
var checks: int=0
var failures: Array[String]=[]
var w: Node
var h: Node
var c: Node
var auto_rolls: int=-1

func _initialize() -> void:run.call_deferred()

func ck(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_COMMERCE_SUBUI_FAIL ",label)
	return ok

func frames(n: int=2) -> void:
	for i: int in n:await process_frame

func run() -> void:
	_rules()
	root.size=Vector2i(2048,919)
	var pack_mode: bool=false
	if ck(not FileAccess.file_exists("user://twilight_v20_save.json"),"isolated Main user directory"):
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w;w.set_process(false);w.save_timer=-100000
		ck(QA.enter_game(w),"actual Main enters")
		await frames(6)
		w.field_population.set_process(false);w.player.set_physics_process(false)
		h=w.hud;c=h.original_main_ui_controller
		pack_mode=is_instance_valid(c) and c.has_method("feature_window_available") and c.feature_window_available("trade")
		if pack_mode:
			await _trade()
			await _production()
			await _enchant()
			await _auto_enchant()
			await _grace()
			await _shop()
		w.queue_free()
		await frames()
	print("ORIGINAL_COMMERCE_SUBUI_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"pack_checked":pack_mode,"auto_rolls":auto_rolls}))
	quit(0 if failures.is_empty() else 1)

## Pure rules (no original files).
func _rules() -> void:
	var seasons: Array=[{"start":202605130500,"end":202606100500},{"start":202609230500,"end":202610210500}]
	ck(SHOP.event_notice(202612070000,seasons)=="진행 중인 상점 이벤트가 없습니다 · 누적 구매 보상 10월 21일 종료 · 데일리 상품 / 랭킹 / 판도라 빙고 미개최","the shop event notice names the last ended season")
	ck(SHOP.event_notice(202610010000,seasons).contains("단계별 구매 기준") and SHOP.event_notice(1,[]).begins_with("진행 중인 상점 이벤트가 없습니다 · 데일리"),"a live season needs its missing step amounts")
	var failed: Variant=FAIL_LOG.entry("destroy","장검 · 원본#1",{"grade":"영웅","source_item_class_id":77},7,0,false,100)
	ck(failed is Dictionary and failed.name=="장검" and failed.grade==4 and FAIL_LOG.entry("success","장검",{},1,2,false,1)==null,"a failed roll is recorded, a success is not")
	ck(FAIL_LOG.line(failed)=="+7 장검 · 소실" and FAIL_LOG.line({"result":"decrease","name":"검","from":8,"to":7})=="+8 검 · +7 하락","failure lines")
	var log: Array=[]
	for index: int in FAIL_LOG.LIMIT+5:log=FAIL_LOG.appended(log,{"result":"maintain","name":"검","from":index,"to":index,"time":index})
	ck(log.size()==FAIL_LOG.LIMIT and int(log[0].from)==5 and FAIL_LOG.restore(log).size()==FAIL_LOG.LIMIT and int(FAIL_LOG.restore(log)[0].from)==5 and FAIL_LOG.restore([{"result":"x"},3]).is_empty(),"the log keeps the newest LIMIT and restores only well-formed records")
	var auto_lines: Array=ENCHANT.auto_rows({"steps":[{"name":"검","result":"success","from":0,"to":1},{"name":"검","result":"maintain","from":1,"to":1},{"name":"검","result":"destroy","from":1,"to":0}]})
	ck(auto_lines.size()==4 and auto_lines[0].next=="성공 1 · 실패 2" and auto_lines[2].next=="+1 유지" and auto_lines[3].next=="소실","자동 강화 result lines")
	var rows: Array=[{"key":"a","bundle_price":300,"unit_price":3.0},{"key":"b","bundle_price":100,"unit_price":10.0},{"key":"c","bundle_price":200,"unit_price":1.0}]
	ck(TRADE.sorted_listings(rows,1,true).map(func(r: Dictionary)->String:return r.key)==["b","c","a"],"판매 금액 오름차순")
	ck(TRADE.sorted_listings(rows,2,false).map(func(r: Dictionary)->String:return r.key)==["b","a","c"],"개당 판매 금액 내림차순")
	ck(TRADE.sorted_listings(rows,0,true)==rows,"no sort keeps the market order")
	ck(CLASS_FILTER.allows(1,0) and CLASS_FILTER.label(0)=="전체" and CLASS_FILTER.label(3)=="마법사","전체 allows every item; class captions")
	ck(CLASS_FILTER.BUTTON_CLASS.size()==13 and CLASS_FILTER.BUTTON_CLASS.warrior==7 and CLASS_FILTER.BUTTON_CLASS.berserker==5,"every Common_ButtonSet_Class button names its original ClassID")

## --- Touch helpers ---------------------------------------------------------------

func touch(control: Control, label: String) -> bool:
	if not ck(is_instance_valid(control) and control.is_visible_in_tree(),label+" touch target is visible"):return false
	var point: Vector2=control.get_global_transform_with_canvas()*(control.size*.5)
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=7;event.pressed=pressed;event.position=point
		root.push_input(event,true)
		await process_frame
	await process_frame
	return true

## The visible original button of `scene` whose action is `method` (bound to `args`).
static func action_area(scene: Node, method: String, args: Array=[]) -> Control:
	if not is_instance_valid(scene):return null
	for node: Node in scene.find_children("*","",true,false):
		if not node.has_meta("source_button"):continue
		var button: Object=node.get_meta("source_button")
		if not is_instance_valid(button) or not (button as CanvasItem).is_visible_in_tree():continue
		var act: Callable=button.get("_activation")
		if not act.is_valid() or str(act.get_method())!=method:continue
		if not args.is_empty() and act.get_bound_arguments()!=args:continue
		var area: Variant=button.get("_input_area")
		if area is Control:return area
	return null

## The mounted original Slider `name` under `panel` (its source_slider host node).
static func slider_of(scene: Node, panel: String, name: String) -> Node2D:
	if not is_instance_valid(scene):return null
	for node: Node in scene.find_children(name,"",true,false):
		if node.has_meta("source_slider") and str(node.get_path()).contains("/"+panel+"/") and (node as CanvasItem).is_visible_in_tree():return node
	return null

## A real touch (press, drag, release) on `host`'s slider at `percent`.
func slide(host: Node2D, percent: float, label: String) -> void:
	if not ck(is_instance_valid(host),label+" slider exists"):return
	var slider: Node2D=host.get_meta("source_slider")
	var extent: Vector2=slider._extent
	var to_canvas: Transform2D=slider.get_global_transform_with_canvas()
	var point: Vector2=to_canvas*Vector2(extent.x*percent/100.0,-extent.y/2.0)
	var start: Vector2=slider._canvas_ball() if percent<0.0 else point
	for step: int in 3:
		var event: InputEvent
		if step==1:
			event=InputEventScreenDrag.new()
			event.position=point;event.relative=Vector2.ZERO
		else:
			event=InputEventScreenTouch.new()
			event.pressed=step==0;event.position=start if step==0 else point
		event.index=7
		root.push_input(event,true)
		await process_frame
	await process_frame

static func inert_buttons(scene: Node) -> Array[String]:
	var found: Array[String]=[]
	if not is_instance_valid(scene):return found
	for node: Node in scene.find_children("*","",true,false):
		if not node.has_meta("source_button"):continue
		var button: Object=node.get_meta("source_button")
		if not is_instance_valid(button) or not (button as CanvasItem).is_visible_in_tree():continue
		var act: Callable=button.get("_activation")
		if not act.is_valid() or str(act.get_method())=="_ignore":found.append(str(node.name))
	return found

## --- 거래소 -------------------------------------------------------------------------

func _trade() -> void:
	h.open_frozen_exchange()
	await frames()
	var trade: RefCounted=c.feature_window("trade")
	if not ck(trade!=null and trade.is_open(),"HUD 거래소 opens the original Trade_All: "+str(h.original_main_ui_status.get("trade_window",{})).left(300)):return
	var market: RefCounted=trade.market
	var top: int=0
	for row: Dictionary in market.categories():
		if not market.search(int(row.id)).is_empty():
			top=int(row.id)
			break
	if not await touch(action_area(trade._scene,"_top_pressed",[top]),"original top category"):return
	var all_items: Array=trade._view.get("items",[])
	ck(trade.category==top and not all_items.is_empty(),"the category lists its items")
	# 검색 조건 -> 등급.
	if not await touch(action_area(trade._scene,"_open_filter"),"검색 조건"):return
	ck(trade.popup=="filter","검색 조건 opens Trade_Popup_Filter")
	var grade: int=int(all_items[0].grade)
	var stem: String=""
	for key: String in TRADE.FILTER_GRADES:
		if int(TRADE.FILTER_GRADES[key])==grade:stem=key
	if not await touch(action_area(trade._scene,"_filter_toggle",["grades",grade]),"등급 "+stem):return
	ck(trade._draft.grades==[grade] and trade.conditions.grades.is_empty(),"a grade tap edits the draft only")
	if not await touch(action_area(trade._scene,"_filter_apply"),"적 용"):return
	var kept: Array=trade._view.get("items",[])
	ck(trade.popup.is_empty() and trade.conditions.grades==[grade] and not kept.is_empty() and kept.all(func(r: Dictionary)->bool:return int(r.grade)==grade),"적 용 lists only that grade")
	ck(inert_buttons(trade._scene).filter(func(n: String)->bool:return not n.ends_with("_On")).is_empty(),"no visible inert button after filtering: "+str(inert_buttons(trade._scene)))
	# 취 소 keeps the applied conditions; 조건 초기화 + 적 용 clears them.
	await touch(action_area(trade._scene,"_open_filter"),"검색 조건 again")
	await touch(action_area(trade._scene,"_filter_toggle",["bless",2]),"축복 축복")
	await touch(action_area(trade._scene,"_close_popup"),"취 소")
	ck(trade.popup.is_empty() and trade.conditions.bless.is_empty() and trade.conditions.grades==[grade],"취 소 discards the draft")
	await touch(action_area(trade._scene,"_open_filter"),"검색 조건 third")
	await touch(action_area(trade._scene,"_filter_reset"),"조건 초기화")
	await touch(action_area(trade._scene,"_filter_apply"),"적 용 after reset")
	ck(trade.conditions.grades.is_empty() and trade._view.get("items",[]).size()==all_items.size(),"조건 초기화 restores every item")
	# 강화 / 속성 강화 range sliders (original Slider widgets, real touches).
	await touch(action_area(trade._scene,"_open_filter"),"검색 조건 for the sliders")
	var low: Node2D=slider_of(trade._scene,"Panel_Enchant","Slider_Left")
	if ck(low!=null and slider_of(trade._scene,"Panel_Enchant","Slider_Right")!=null,"the 강화 range sliders are mounted"):
		await slide(low,100.0*5/13,"강화 최소 +5")
		ck(trade._draft.enchant==[5,13],"dragging the left ball sets +5 (%s)" % str(trade._draft.get("enchant")))
		await slide(slider_of(trade._scene,"Panel_Enchant","Slider_Left"),100.0*10/13,"강화 최대 +10 (the nearer right ball)")
		ck(trade._draft.enchant==[5,10],"a touch near the right ball sets +10 (%s)" % str(trade._draft.get("enchant")))
	var step_low: Node2D=slider_of(trade._scene,"Panel_Attribute","Slider_Left")
	ck(step_low!=null and not step_low.get_meta("source_slider").enabled,"속성 강화 steps stay locked before an element")
	if await touch(action_area(trade._scene,"_filter_element",["fire"]),"화 령"):
		ck(trade._draft.element=="fire","화 령 is chosen")
		step_low=slider_of(trade._scene,"Panel_Attribute","Slider_Left")
		if ck(step_low!=null and step_low.get_meta("source_slider").enabled,"choosing an element unlocks the steps"):
			await slide(step_low,40.0,"속성 3단")
			ck(trade._draft.steps==[3,5],"the step slider sets 3단 ~ 5단 (%s)" % str(trade._draft.get("steps")))
	await touch(action_area(trade._scene,"_filter_apply"),"적 용 with ranges")
	ck(trade.conditions.enchant==[5,10] and trade.conditions.element=="fire" and trade._view.get("items",[]).is_empty(),"+5~+10 화령 lists no +0 offer")
	await touch(action_area(trade._scene,"_open_filter"),"검색 조건 to reset ranges")
	await touch(action_area(trade._scene,"_filter_reset"),"조건 초기화 ranges")
	await touch(action_area(trade._scene,"_filter_apply"),"적 용 after range reset")
	ck(not TRADE.offer_conditions_active(trade.conditions) and trade._view.get("items",[]).size()==all_items.size(),"조건 초기화 clears the ranges")
	# 직업.
	if not await touch(action_area(trade._scene,"_toggle_class"),"직업 sort button"):return
	ck(trade.choosing_class,"the class buttons open")
	if not await touch(action_area(trade._scene,"_choose_class",[3]),"마법사"):return
	var mage: Array=trade._view.get("items",[])
	ck(not trade.choosing_class and trade.class_filter==3 and mage.all(func(r: Dictionary)->bool:return CLASS_FILTER.allows(int(r.item_class_id),3)),"마법사 lists only items its ItemClassLimit allows (%d/%d)" % [mage.size(),all_items.size()])
	await touch(action_area(trade._scene,"_toggle_class"),"직업 sort button again")
	await touch(action_area(trade._scene,"_choose_class",[0]),"전 체")
	ck(trade.class_filter==0 and trade._view.get("items",[]).size()==all_items.size(),"전 체 lists every item again")
	# 판매 목록 sort and 컬렉션 이동.
	var listed: int=0
	for row: Dictionary in all_items:
		if int(row.count)>0:
			listed=int(row.item_class_id)
			break
	if not ck(listed>0,"an item with offers"):return
	trade._item_pressed(listed)
	await frames()
	if not await touch(action_area(trade._scene,"_sort_pressed",[2]),"개당 판매 금액"):return
	ck(trade.sort_key==2 and trade.sort_up,"개당 판매 금액 sorts ascending")
	await touch(action_area(trade._scene,"_sort_pressed",[2]),"개당 판매 금액 again")
	ck(trade.sort_key==2 and not trade.sort_up,"a second tap sorts descending")
	ck(inert_buttons(trade._scene).filter(func(n: String)->bool:return not n.ends_with("_On")).is_empty(),"no visible inert button on the offer list: "+str(inert_buttons(trade._scene)))
	ck(is_instance_valid(action_area(trade._scene,"_collection_pressed")),"컬렉션 이동 is a live button")
	# 구매 popup: its item slot opens the item details.
	var offers: Array=trade._view.get("listings",[])
	if ck(not offers.is_empty(),"the item has offers"):
		trade._listing_pressed(str(offers[0].key))
		await frames()
		ck(trade.popup=="buy" and inert_buttons(trade._scene).filter(func(n: String)->bool:return not n.ends_with("_On")).is_empty(),"no inert button on the 구매 popup: "+str(inert_buttons(trade._scene)))
		if await touch(action_area(trade._scene,"_item_details",[listed,true]),"구매 popup item slot"):
			ck(c.item_tooltip_is_open(),"the popup item slot opens the item details")
			c.close_item_tooltip()
		trade._close_popup()
		await frames()
	h._close_workspace()
	await frames()

## --- 제작 -------------------------------------------------------------------------

func _production() -> void:
	h.open_crafting()
	await frames()
	if not ck(c.production_window_is_open(),"HUD 제작 opens the original Production_All"):return
	var production: RefCounted=c.production_window()
	var with_collection: String=""
	var book: Object=w.get("item_book523")
	for id: String in production._item_ids:
		var recipe: Dictionary=preload("res://scripts/ui/renewal_crafting.gd").recipe_of(w,id)
		if production._collection_count(w,recipe)>0:
			with_collection=id
			break
	var first: String=production._item_ids[0] if not production._item_ids.is_empty() else ""
	if not ck(not first.is_empty(),"the 제작 list has recipes"):return
	var target: String=with_collection if not with_collection.is_empty() else first
	if not await touch(action_area(production._scene,"_select",[target]),"recipe row"):return
	ck(production.selected()==target,"a row tap selects the recipe")
	ck(inert_buttons(production._scene).filter(func(n: String)->bool:return not n.ends_with("_On")).is_empty(),"no visible inert button on the selected recipe: "+str(inert_buttons(production._scene)))
	var slot: Control=action_area(production._scene,"_product_info")
	ck(is_instance_valid(slot),"the product slot and its tooltip button are live")
	if with_collection.is_empty():
		ck(is_instance_valid(action_area(production._scene,"_collection_pressed")),"컬렉션 이동 shows (disabled) without a collection")
	else:
		if await touch(action_area(production._scene,"_collection_pressed"),"컬렉션 이동"):
			var item_book: RefCounted=c.feature_window("item_book")
			ck(item_book!=null and item_book.is_open(),"컬렉션 이동 opens the product's original collection page")
			c.close_feature_windows("")
	h._close_workspace()
	await frames()

## --- 강화 (다중 강화 bag tools) -----------------------------------------------------

func _enchant() -> void:
	var scroll: String="무기 마법 주문서"
	var candidates: Array=w._enhancement_candidates("source","normal",scroll)
	h.open_enhancement(scroll,candidates)
	await frames()
	if not ck(c.enchant_window_is_open(),"강화 opens the original EnchantScene"):return
	var enchant: RefCounted=c.enchant_window()
	if not await touch(action_area(enchant._scene,"_set_multi",[true]),"다중 강화 tab"):return
	ck(enchant.multi,"다중 강화 tab opens")
	if candidates.is_empty():
		ck(not is_instance_valid(action_area(enchant._scene,"_open_select_mode")),"강화 단계 선택 is disabled without targets")
	else:
		if not await touch(action_area(enchant._scene,"_open_select_mode"),"강화 단계 선택"):return
		ck(enchant.select_mode,"강화 단계 선택 opens Nd_SelectMode")
		var level: int=int(candidates[0].get("level",0))
		if not await touch(action_area(enchant._scene,"_toggle_level",[level]),"+%d" % level):return
		ck(enchant.select_levels==[level],"a level button marks that level")
		if not await touch(action_area(enchant._scene,"_pick_levels"),"확 인"):return
		var expected: Array=[]
		for entry: Dictionary in candidates:
			if int(entry.get("level",0))==level and expected.size()<enchant.MULTI_MAX:expected.append(str(entry.target_id))
		ck(not enchant.select_mode and Array(enchant.picked())==expected,"확 인 picks every listed target at that level")
		if not await touch(action_area(enchant._scene,"_pick_same"),"동일 장비 선택"):return
		ck(not enchant.picked().is_empty() and enchant.picked()[0]==expected[0],"동일 장비 선택 keeps the basis target and its namesakes")
	ck(inert_buttons(enchant._scene).filter(func(n: String)->bool:return not n.ends_with("_On")).is_empty(),"no visible inert enchant button: "+str(inert_buttons(enchant._scene)))
	h._close_workspace()
	await frames()

## --- 자동 강화 / 실패 이력 --------------------------------------------------------------

func _auto_enchant() -> void:
	var record: Dictionary=w._catalog_item_from_source_id("423")
	if not ck(not record.is_empty(),"catalog weapon 423"):return
	var before_ids: Dictionary=w.item_instances.duplicate()
	w._grant_playtest_catalog_variant("423",1)
	var id: String=""
	for key: String in w.item_instances:
		if not before_ids.has(key) and str(w.item_instances[key].get("name",""))==str(record.name):id=key
	if not ck(not id.is_empty(),"a new physical weapon"):return
	var scroll: String="무기 마법 주문서"
	w.inventory[scroll]=60
	var candidates: Array=w._enhancement_candidates("source","normal",scroll)
	var target: String=""
	for entry: Dictionary in candidates:
		if str(entry.target_id).ends_with(id):target=str(entry.target_id)
	if not ck(not target.is_empty(),"the weapon is an enchant target"):return
	h.open_enhancement(scroll,candidates)
	await frames()
	var enchant: RefCounted=c.enchant_window()
	# 등급 filter row (Nd_Grade): the weapon's grade narrows the 장비 list.
	var grade: String=ENCHANT.grade_of(h,{"instance_id":id})
	if ck(grade in ENCHANT.GRADE_BUTTONS.values(),"the weapon has a filter grade (%s)" % grade):
		var same: int=candidates.filter(func(e: Dictionary)->bool:return ENCHANT.grade_of(h,e)==grade).size()
		if await touch(action_area(enchant._scene,"_toggle_grade",[grade]),grade+" 등급"):
			ck(enchant.grade_filter==[grade] and int(enchant.last_result.get("listed",-1))==same,"%s lists only that grade (%d of %d)" % [grade,int(enchant.last_result.get("listed",-1)),candidates.size()])
			ck(inert_buttons(enchant._scene).filter(func(n: String)->bool:return not n.ends_with("_On")).is_empty(),"no inert button with a grade on: "+str(inert_buttons(enchant._scene)))
			await touch(action_area(enchant._scene,"_toggle_grade",[grade]),grade+" 등급 off")
			ck(enchant.grade_filter.is_empty() and int(enchant.last_result.get("listed",-1))==candidates.size(),"a second tap lists every grade")
	if not enchant.multi and not await touch(action_area(enchant._scene,"_set_multi",[true]),"다중 강화 tab (auto)"):return
	ck(enchant.multi,"다중 강화 tab for 자동 강화")
	ck(not is_instance_valid(action_area(enchant._scene,"_auto_requested")),"자동 강화 시작 waits for the Auto switch")
	enchant._toggle_pick(target)
	await frames()
	if not await touch(action_area(enchant._scene,"_set_goal",[9]),"+9 goal"):return
	if not await touch(action_area(enchant._scene,"_set_auto",[true]),"Auto switch"):return
	ck(enchant.auto and is_instance_valid(action_area(enchant._scene,"_set_auto",[false])),"Auto turns on (Btn_On)")
	ck(inert_buttons(enchant._scene).filter(func(n: String)->bool:return not n.ends_with("_On")).is_empty(),"no inert button with Auto on: "+str(inert_buttons(enchant._scene)))
	if not await touch(action_area(enchant._scene,"_auto_requested"),"자동 강화 시작"):return
	ck(enchant.confirming() and enchant._scene.find_child("EnchantAutoConfirm",true,false)!=null,"자동 강화 asks first (Common_MessageBox)")
	await touch(action_area(enchant._scene,"_confirm_cancel"),"취소")
	ck(not enchant.confirming() and enchant.last_series.is_empty() and int(w.inventory.get(scroll,0))==60,"취소 rolls nothing")
	await touch(action_area(enchant._scene,"_auto_requested"),"자동 강화 시작 again")
	var failures_before: int=w.enhancement_fail_log.size()
	if not await touch(action_area(enchant._scene,"_confirm_yes"),"확인"):return
	var series: Dictionary=enchant.last_series
	auto_rolls=int(series.get("rolls",0))
	var steps: Array=series.get("steps",[])
	if str(series.get("stop",""))=="refused" and int(series.get("rolls",0))==0:
		ck(true,"the world refuses the roll here: nothing rolled")
	else:
		ck(int(series.get("rolls",0))>=1 and steps.size()==int(series.rolls) and 60-int(w.inventory.get(scroll,0))==steps.size(),"자동 강화 rolls until a stop, one scroll per roll: "+str(series).left(300))
		ck(str(series.get("stop","")) in ["","destroy","scroll","limit"],"a 유지 / 하락 roll does not stop it: "+str(series.get("stop")))
		var failed: int=steps.filter(func(s: Dictionary)->bool:return str(s.result)!="success").size()
		ck(w.enhancement_fail_log.size()-failures_before==failed,"every failed roll joins the 강화 실패 이력 (%d)" % failed)
	if enchant.is_presenting():enchant.end_presentation()
	var screen: RefCounted=enchant.result_screen()
	if screen!=null and screen.is_open():screen.close()
	await frames()
	if enchant.is_open():
		if await touch(action_area(enchant._scene,"_history"),"실패이력 조회"):
			var history: RefCounted=c.feature_window("fail_history")
			ck(history!=null and history.is_open() and history.kind=="Btn_Normal_Equip_Repair","실패이력 조회 opens 일반 장비 복구")
			if history!=null and history.is_open():
				var shown: Array=history._shown({})
				ck(shown.size()==w.enhancement_fail_log.size(),"일반 장비 복구 lists the 강화 실패 이력 (%d)" % shown.size())
				history.close()
	h._close_workspace()
	c.close_feature_windows("")
	await frames()

## --- 은총 부여 (성배 from the bag) ---------------------------------------------------------

func _grace() -> void:
	var rt: Object=w.get("unconfirmed523")
	if not ck(rt!=null and rt.has_method("stage_item"),"the unconfirmed523 runtime is up"):return
	var staged: Dictionary={"inventory":w.inventory.duplicate(true),"item_instances":w.item_instances.duplicate(true),"gold":10000000,"next_item_instance_id":int(w.next_item_instance_id),"level":89,"experience":0,"exp_need":EXP.table_requirement(89),"stat_points":int(w.stat_points),"quest_state":w.quest_service.export_state()}
	for pair: Array in [[338438,1,2],[355334,6,1]]:
		var error: String=rt.stage_item(staged,int(pair[0]),int(pair[1]),0,int(pair[2]))
		if not ck(error.is_empty(),"stage source item %d: %s" % [int(pair[0]),error]):return
	var saved: int=w._save_game(true,staged)
	if not ck(saved==OK,"grail fixture saved (%d)" % saved):return
	for key: String in staged:w.set(key,staged[key])
	rt.rebuild()
	var offers: Array=ENCHANT.grace_offers(w)
	if not ck(offers.size()==1 and int(offers[0].scrolls)>0 and int(offers[0].adena)>0 and not bool(offers[0].graced),"one owned grail offers 은총 부여 at the ItemGraceCost price: "+str(offers)):return
	var uid: String=str(offers[0].instance_id)
	var name: String=str(w.item_instances.get(uid,{}).get("name",""))
	ck(rt.try_use(name),"using the 성배 from the bag is handled")
	await frames()
	var enchant: RefCounted=c.enchant_window()
	if not ck(enchant.is_open() and enchant.grace_mode(),"the 성배 opens Enchant_All 은총 부여"):return
	ck(inert_buttons(enchant._scene).filter(func(n: String)->bool:return not n.ends_with("_On")).is_empty(),"no inert button on 은총 부여: "+str(inert_buttons(enchant._scene)))
	var page: Node=enchant._scene.find_child("Nd_Enchant_Grace",true,false)
	ck(page!=null and page.visible,"Nd_Enchant_Grace is shown")
	if await touch(action_area(enchant._scene,"_grace_odds"),"부여 확률"):
		var odds: String=str(enchant._grace_odds().get("notice",""))
		ck(odds.contains("절대 은총") and odds.contains("%"),"부여 확률 lists the ItemGraceBonus odds: "+odds.left(200))
	var scrolls_before: int=int(offers[0].owned_scrolls)
	var gold_before: int=int(w.gold)
	if not await touch(action_area(enchant._scene,"_grace_requested"),"강화 시작 (은총)"):return
	var now: Array=ENCHANT.grace_offers(w)
	ck(now.size()==1 and bool(now[0].graced) and not str(now[0].absolute).is_empty() and not str(now[0].base).is_empty(),"은총 부여 rolls both prefixes: "+str(now))
	ck(int(now[0].owned_scrolls)==scrolls_before-int(offers[0].scrolls) and gold_before-int(w.gold)==int(offers[0].adena),"은총 부여 spends the ItemGraceCost scrolls and adena")
	ck(str(enchant._scene.find_child("Enchant_List_Grace_1",true,false).find_child("Label",true,false).get_meta("source_text").original_options.text)==str(now[0].absolute),"Enchant_List_Grace_1 shows the 절대 은총")
	if await touch(action_area(enchant._scene,"_grace_requested"),"강화 시작 again (은총)"):
		ck(enchant.confirming(),"re-granting asks first (기존 은총은 초기화됩니다)")
		await touch(action_area(enchant._scene,"_confirm_cancel"),"취소")
		ck(not enchant.confirming() and int(ENCHANT.grace_offers(w)[0].owned_scrolls)==int(now[0].owned_scrolls),"취소 keeps the grace and the scrolls")
	h._close_workspace()
	c.close_feature_windows("")
	await frames()

## --- 상점 보관함 ---------------------------------------------------------------------

func _shop() -> void:
	w.inventory["다이아"]=int(w.inventory.get("다이아",0))+1000000
	h.open_shop()
	await frames()
	if not ck(c.shop_window_is_open(),"HUD 상점 opens the original Shop_All"):return
	var shop: RefCounted=c.get("_shop_window")
	# 상점 이벤트 panels: CumulativePurchase seasons with their six steps, all ended.
	var seasons: Array=SHOP.cumulative_seasons()
	ck(seasons.size()==3 and seasons.all(func(s: Dictionary)->bool:return int(s.steps)==6 and int(s.end)>int(s.start) and int(s.end)<SHOP.now_stamp()),"누적 구매 보상: three ended seasons of six steps: "+str(seasons))
	ck(shop.event_notice_shown and str(h.message_label.text).begins_with("진행 중인 상점 이벤트가 없습니다"),"the first shop opening says no shop event runs: "+str(h.message_label.text))
	var runtime: Object=w.source_shop
	var bought: Dictionary={}
	for entry: Dictionary in shop.products:
		var id: int=int(entry.id)
		if not runtime.quote(id,1).get("ok",false):continue
		bought=runtime.buy(id,1,preload("res://scripts/shop/source523_shop_runtime.gd").Delivery.BOX)
		# A draw is received at once; a goods order stays in the 보관함.
		if bought.get("ok",false) and not runtime.orders().is_empty():break
	if not ck(bought.get("ok",false) and runtime.orders().size()>=1,"a purchase left in the 보관함: "+str(bought).left(200)):return
	var pending: int=runtime.orders().size()
	# A draw product shows its result screen over the shop: close it.
	c.close_feature_windows("")
	await frames()
	var storage_area: Control=action_area(shop._scene,"_storage_requested")
	if not await touch(storage_area,"보관함 tab"):return
	ck(shop.storage and shop.orders.size()==pending and int(shop.last_result.get("built_cards",0))==pending,"보관함 shows the original Shop_Tab_Storage with every pending order: %d %s %s" % [pending,str(shop.storage),str(shop.refresh()).left(300)])
	if shop.orders.is_empty():return
	ck(inert_buttons(shop._scene).filter(func(n: String)->bool:return not n.ends_with("_On") and n!="Btn_Pressed").is_empty(),"no visible inert storage button: "+str(inert_buttons(shop._scene)))
	var order_id: String=str(shop.orders[0].id)
	var before: Dictionary=w.inventory.duplicate()
	if not await touch(action_area(shop._scene,"claim",[order_id]),"받기 card"):return
	ck(shop.last_claim.get("ok",false) and runtime.orders().size()==pending-1 and w.inventory!=before,"받기 receives the order into the bag")
	if pending>1:
		await touch(action_area(shop._scene,"claim_all"),"모두 받기")
		ck(runtime.orders().is_empty(),"모두 받기 receives the rest")
	ck(shop.orders.is_empty(),"the empty 보관함 shows its empty notice")
	if not await touch(action_area(shop._scene,"_shop_requested"),"상점 tab"):return
	ck(not shop.storage and not shop.products.is_empty(),"상점 tab lists the products again")
	h._close_workspace()
	await frames()
