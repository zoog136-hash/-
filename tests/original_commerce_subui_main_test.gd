extends SceneTree
## Real taps on the actual Main over the original 523 UI pack: the sub
## screens of the 거래소 / 제작 / 강화 / 상점 / 대장간 windows that were
## drawn but inert (user report 2026-12-07 "모든 화면은 하위 UI까지 완성").
## - 거래소: 검색 조건 popup (축복 / 등급, 조건 초기화 / 적 용 / 취 소), the
##   applied conditions line, the 직업 sort over ItemClassLimit, the 판매 목록
##   price sort headers and 컬렉션 이동.
## Without the pack (CI) the window's pure rules are checked.
const QA=preload("res://tests/qa_class_selection.gd")
const TRADE=preload("res://scripts/ui/original_ui/source_main_trade_window.gd")
const CLASS_FILTER=preload("res://scripts/ui/original_ui/source_class_filter.gd")
var checks: int=0
var failures: Array[String]=[]
var w: Node
var h: Node
var c: Node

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
		w.queue_free()
		await frames()
	print("ORIGINAL_COMMERCE_SUBUI_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"pack_checked":pack_mode}))
	quit(0 if failures.is_empty() else 1)

## Pure rules (no original files).
func _rules() -> void:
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
	h._close_workspace()
	await frames()
