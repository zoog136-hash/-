extends "res://tests/original_item_book_controls_main_test.gd"
## 사용자 보고 2026-12-30 "제작으로 만든 일부 아이템은 컬랙션 등록도 안돼": every
## crafted equipment piece was refused as "가공했거나 보상으로 받은 장비", because
## the 제작 writes the table snapshot beside the item. Actual Main by touch: a
## piece made in the original 제작 window, saved and loaded, registers from the
## bag exactly once; processed gear stays refused and is no longer marked as
## registrable; a coin craft pays its wallet; period collections are gone.
const CALM=preload("res://tests/support/touch_calm.gd")
const REFINE=preload("res://scripts/refine523/bless_refine523_service.gd")
const NECKLACE: int=923
const NECKLACE_RECIPE: String="patch523:1282"
const GEM: int=3702
const COIN: int=3631
const COIN_COLLECTION: String="35971"
const COIN_CARD: String="102891"

func result_marker() -> String:return "CRAFT_COLLECTION_REGISTER_MAIN_RESULT"
func pack_part() -> String:return "crafted items in the original collection on actual Main"

func exact(_archive: String) -> void:
	controller=h.original_main_ui_controller
	var uid: String=await _craft()
	if uid.is_empty():return
	ck(w._save_game(true)==OK,"the crafted piece is saved")
	w._load_game(true)
	await frames()
	if not ck(w.item_instances.has(uid),"reload keeps the crafted piece"):return
	_processed(uid)
	await _register_from_bag(uid)
	await _coin()
	await _engraving()
	await _token()

## 쿠작의 두건 cannot be worn; its text is "갑옷 마법 주문서로 강화 후 아이템
## 컬렉션 등록". One of two is raised to +4 by real attempts and registers.
func _token() -> void:
	const HOOD: int=234774
	if not ck(grant(HOOD,2,"two 쿠작의 두건") and grant(6411,4,"갑옷 마법 주문서"),"tokens and scrolls are held"):return
	var bulk: String=_uid_of(HOOD)
	var scroll: String=_uid_of(6411)
	var item: String=str(w.item_instances[bulk].name)
	var paper: String=str(w.item_instances[scroll].name)
	var raised: String=bulk
	w.enhancement_series_quiet=true
	w.gold=10000000
	for step: int in 4:
		h.inventory_item_activated.emit(paper+"@@@"+scroll)
		h.enhancement_requested.emit(paper,item+"@@@"+raised)
		for id: String in w.item_instances:
			if int(w.item_instances[id].get(STACK.TOKEN_RANK,0))>0:raised=id
	h._close_workspace();await frames()
	if not ck(raised!=bulk and int(w.item_instances[raised].get(STACK.TOKEN_RANK,0))==4 and int(w.inventory[item])==2,"one of the two is +4"):return
	var owner: RefCounted=w.item_book523
	ck(owner.quote("33064","92654",{"item_class_id":HOOD,"uid":raised}).get("ok",false)==false and owner.quote("33064","92654",{"item_class_id":HOOD,"uid":bulk}).get("ok",false),"the +0 slot takes the +0 one only")
	ck(not STACK.stage_debit(w,REFINE._debit_requests([{"uid":raised,"owned":STACK.proof(w,raised)}],1)).get("ok",false),"other consumers still refuse the enhanced one")
	var target: Array=["33074","92694",false,HOOD]
	h.open_item_book();await frames()
	if not await _search("쿠작의 장비"):return
	for row: Dictionary in book._shown:
		for card: Dictionary in row.cards:
			if int(card.item_class_id)==HOOD:ck(card.possible==(int(card.enchant) in [0,4]),"+%d slot is marked by the held ranks" % int(card.enchant))
	if not await tap(_row_action("_card_pressed",target),"the +4 slot"):return
	var file: String=hash_file()
	w.source_save_blocked=true
	if not await _confirm("the +4 token with a refused save"):return
	w.source_save_blocked=false
	ck(hash_file()==file and int(w.item_instances[raised][STACK.TOKEN_RANK])==4 and int(w.inventory[item])==2 and not owner.card_registered("33074","92694"),"a refused save keeps the token and the slot")
	if not await _confirm("the +4 token"):return
	for pass_label: String in ["registered","reloaded"]:
		ck(not w.item_instances.has(raised) and int(STACK.proof(w,bulk).get("remaining",0))==1 and int(w.inventory[item])==1 and owner.card_registered("33074","92694"),pass_label+": exactly the +4 one is consumed")
		ck(str(w.patch523_owner_state_problem).is_empty() and w._save_game(true)==OK,pass_label+": the bag's receipts still prove and save")
		if pass_label=="registered":w._load_game(true)
	h._close_workspace()

func _uid_of(id: int) -> String:
	for uid: String in w.item_instances:
		if int(w.item_instances[uid].get("record",{}).get("source_item_class_id",0))==id:return uid
	return ""

## 마족의 검 is made plain, its slot takes the 각인 copy: the slot is not offered
## and 등록 says why at the usual place.
func _engraving() -> void:
	if not ck(grant(3192,1,"plain 마족의 검",1),"a plain 마족의 검 +1 is held"):return
	ck(not w.item_book523.registrable_summary().collections.has("36442"),"the red dot does not count it")
	h.open_item_book();await frames()
	if not await _search("마족의 무기 연구"):return
	var action: Array=["36442","104162",false,5441]
	for row: Dictionary in book._shown:
		if str(row.id)!=action[0]:continue
		for card: Dictionary in row.cards:
			if str(card.id)==action[1]:ck(not card.possible,"the slot is not shown as possible")
	if not await tap(_row_action("_card_pressed",action),"the 각인 slot"):return
	if not await tap(_root_button("ItemInfo/Btn_Register"),"등록 with the other 각인 state"):return
	ck(str(h.message_label.text).contains("각인된 같은 이름의 아이템이 필요합니다"),"the refusal names the 각인 item: "+str(h.message_label.text))
	h._close_workspace()

func _craft() -> String:
	var need: int=int(w.patch523_equipment.recipes[NECKLACE_RECIPE].material_slots[0].candidates[0].quantity) if w.patch523_equipment.recipes[NECKLACE_RECIPE].has("material_slots") else 15
	if not ck(grant(GEM,need,"craft material"),"the recipe's material is held"):return ""
	w.gold=10000000
	var before: Array=w.item_instances.keys()
	h._close_workspace();await frames()
	h._navigate("crafting");await frames()
	controller._production_window.select_recipe(NECKLACE_RECIPE);await frames()
	if not await tap(_pressing("_craft_requested"),"the original 제작 button"):return ""
	for _page: int in 3:
		var accept: Control=_pressing("_accept")
		if accept!=null and not await tap(accept,"the craft confirmation"):return ""
	await frames()
	var made: Array=w.item_instances.keys().filter(func(id: String) -> bool:return not before.has(id) and int(w.item_instances[id].get("record",{}).get("source_item_class_id",0))==NECKLACE)
	if not ck(made.size()==1,"one crafted necklace is in the bag (%s)" % str(h.message_label.text)):return ""
	h._close_workspace()
	await CALM.wait(self)
	return str(made[0])

func _pressing(method: String, from: Node=h) -> Control:
	if from is CanvasItem and not from.is_visible_in_tree():return null
	if from.has_meta("source_button"):
		var source: Variant=from.get_meta("source_button")
		if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method())==method and source._input_available():return source._input_area
	for child: Node in from.get_children():
		var found: Control=_pressing(method,child)
		if found!=null:return found
	return null

## The mark of a registrable item and the registration itself agree.
func _processed(uid: String) -> void:
	var owner: RefCounted=w.item_book523
	owner._bag_valid=false
	owner._index_bag()
	ck(REFINE.equipment(w,uid).get("ok",false) and owner._bag.has(NECKLACE),"the crafted piece is plain equipment and marked as registrable")
	w.item_instances[uid]["honing"]={"level":1}
	owner._index_bag()
	ck(REFINE.equipment(w,uid).get("code")=="extra_record" and not owner._bag.has(NECKLACE),"a honed piece is refused and not marked")
	w.item_instances[uid].erase("honing")
	owner._bag_valid=false

func _register_from_bag(uid: String) -> void:
	var item: String=str(w.item_instances[uid].name)
	var count: int=int(w.inventory[item])
	h.toggle_inventory();await frames()
	view=controller._inventory_view
	if not await select_reference(item+"@@@"+uid) or not await tap(view._detail_area,"crafted necklace details"):return
	var popup: RefCounted=controller.item_tooltip()
	if not ck(controller.item_tooltip_is_open() and registration_offered(popup,true),"the crafted piece offers its registration"):return
	if not await tap(popup_button(popup,"ToolTip_Button/Registration_On/Button"),"register from the bag"):return
	book=controller.feature_window("item_book")
	if not ck(book!=null and book.is_open() and book._focus_item_uid==uid,"the collection opens for this exact piece"):return
	var target: Array=[]
	for row: Dictionary in book._shown:
		for card: Dictionary in row.cards:
			if target.is_empty() and card.get("focus_match",false) and card.get("possible",false) and not card.registered:target=[str(row.id),str(card.id)]
	if not ck(not target.is_empty(),"an open slot takes the crafted piece"):return
	if not await tap(_row_action("_card_pressed",[target[0],target[1],false,NECKLACE]),"the slot"):return
	if not await _confirm("the crafted piece"):return
	ck(not w.item_instances.has(uid) and int(w.inventory.get(item,0))==count-1 and w.item_book523.card_registered(target[0],target[1]),"exactly one piece is consumed for one slot")
	w._load_game(true)
	ck(not w.item_instances.has(uid) and int(w.inventory.get(item,0))==count-1 and w.item_book523.card_registered(target[0],target[1]),"reload keeps the debit and the slot")
	h._close_workspace()
	await CALM.wait(self)

func _confirm(label: String) -> bool:
	if not await tap(_root_button("ItemInfo/Btn_Register"),"register "+label):return false
	var review: Control=h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(is_instance_valid(review),"registration asks first: "+label):return false
	for _page: int in review._pages.size():
		if not await tap(review.confirm_button,"confirm "+label):return false
	return true

func _coin() -> void:
	var recipe: String="patch523:250193"
	var rules: RefCounted=w.patch523_equipment
	var output: Dictionary=rules.recipes[recipe].result
	var made: Dictionary={"ok":true,"selected_output":output,"result_quantity":int(output.quantity),"inventory":{"명예 코인":int(output.quantity)},"item_instances":{}}
	ck(int(output.source_id)==COIN,"the coin recipe")
	var joined: Dictionary=STACK.join_craft_output(w,rules,made,{"source_recipe_id":recipe})
	ck(joined.get("ok",false) and joined.item_instances.is_empty() and int(joined.inventory["명예 코인"])==int(output.quantity),"a coin craft pays its wallet: "+str(joined.get("reason","")))
	# Its only slot is a period collection (2024-11-29), which is not listed.
	w.inventory["명예 코인"]=3
	var owner: RefCounted=w.item_book523
	ck(not owner.quote(COIN_COLLECTION,COIN_CARD).get("ok",false) and not owner.registrable_summary().collections.has(COIN_COLLECTION) and owner.source.item_rows(COIN).is_empty(),"the ended coin collection takes no coin")
	h.open_item_book();await frames()
	var listed: Array=book._rows_of("Btn_Event").map(func(row: Dictionary) -> String:return str(row.id))
	ck(listed.size()==86 and listed.all(func(id: String) -> bool:return int(SOURCE.row("ItemBookCollection",int(id)).ExpireDateTimeID)==0),"이벤트 lists only the collections without an end: %d" % listed.size())
	h._close_workspace()
	# 시련의 증표 is asked for by period collections alone: its item detail has
	# no requirement left for a 컬렉션 button, the crafted necklace keeps its own.
	for item: Array in [[327824,false],[NECKLACE,true]]:
		var rows: Array=SOURCE.related("ItemBookItem","ItemClassID",item[0])
		ck(not rows.is_empty() and rows.any(func(row: Dictionary) -> bool:return owner.Source.takes(int(row.ID)))==item[1],"collection button of %d" % item[0])
