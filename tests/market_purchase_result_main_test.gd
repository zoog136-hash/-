extends "res://tests/source_inventory_controls_main_test.gd"
const Scene=preload("res://scripts/ui/original_ui/sprite_scene.gd")
const Menu=preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const ShopQA=preload("res://tests/shop_purchase523_test.gd")
const Shop=preload("res://scripts/ui/original_ui/source_main_shop_window.gd")
func result_marker() -> String:return "MARKET_REVIEW_RESULT"
func pack_part_ran(source: String) -> bool:return not source.is_empty()
func pack_part() -> String:return "523 original shop purchase"
const Result=preload("res://scripts/ui/original_ui/source_market_purchase_result.gd")
## 110142 is the eighth of its tab; 1471 before it is not listed (2026-12-24).
const BOX_CARD: int = 6
func fallback() -> void:
	ck(Result.record("res://project.godot").is_empty(),"missing original record")
	var item: Dictionary={"unit_id":4,"class_id":549,"amount":10}
	for order: Dictionary in [
		{"kind":"market","status":"pending","goods":[item]},
		{"kind":"market","status":"claimed","goods":[item,item]},
		{"kind":"market","status":"claimed","goods":[{"unit_id":35}]},
		{"kind":"merchant","status":"claimed","goods":[item]}]:
		ck(Result.token_for(order).is_empty(),"unsupported delivery stays on its own path")
func exact(_source: String) -> void:
	await QA.wait_for_aden_source(self,w)
	controller=h.original_main_ui_controller
	w.inventory["다이아"]=500000
	w.gold=100000000
	w.level=90
	w._update_hud()
	if not ck(w._save_game(true)==OK,"fresh test state"):return
	if not await tap(area(controller._menu_scene.source_nodes[Menu.STORE]),"authored shop button"):return
	await frames()
	view=controller._shop_window
	if not ck(view!=null and view.is_open(),"original shop"):return
	var id:=110142
	if not ck(view.products.size()>BOX_CARD and view.products[BOX_CARD].id==id,"original shop order"):return
	var quote: Dictionary=w.source_shop.quote(id,2)
	if not ck(quote.ok and int(quote.payment.amount)==900000 and quote.payment_binding.gold,"in-game currency only"):return
	var goods: Dictionary=quote.goods[0]
	if not ck(quote.goods.size()==1 and int(goods.class_id)==346903 and int(goods.amount)==2,"two actual chosen boxes"):return
	var baseline: Dictionary=w.inventory.duplicate(true)
	var gold: int=w.gold
	var disk:=hash_file()
	var old: Dictionary=w.source_shop.state.duplicate(true)
	for mode: String in ["cancel","buy"]:
		if not await order(mode):return
		if mode!="buy":
			ck(gold==w.gold and baseline==w.inventory and old==w.source_shop.state and disk==hash_file(),"no mutation "+mode)
			ck(not h.has_node("Root/TwilightConfirmation"),"no receipt "+mode)
	if not ck(view.last_purchase.get("delivered",false) and gold-w.gold==900000,"single checkout"):return
	var order_id: String=view.last_purchase.order_id
	var committed: Dictionary=w.source_shop.state.orders[order_id].duplicate(true)
	var received: Array=w.inventory.keys().filter(func(k: String) -> bool:return int(w.inventory[k])-int(baseline.get(k,0))==2)
	if not ck(received.size()==1,"received two boxes"):return
	ck(committed.status=="claimed" and int(committed.quantity)==2 and int(committed.offer_id)==id,"actual delivered receipt")
	if not await close_receipt(2):return
	if not await order("buy"):return
	if not await close_receipt(2):return
	if not await order("missing"):return
	ck(not h.has_node("Root/TwilightConfirmation") and view.last_purchase.get("ok",false) and view.is_open(),"missing addon receipt keeps prior completion and shop")
	var balance: int=w.gold
	var bought: Dictionary=w.inventory.duplicate(true)
	ck(int(w.inventory[received[0]])-int(baseline.get(received[0],0))==6 and gold-balance==2700000 and w.source_shop.state.orders.size()==old.orders.size()+3,"three distinct debits")
	disk=hash_file()
	var sold: Dictionary=w.source_shop.state.duplicate(true)
	if not await order("failure"):return
	# The write failed and the file is the last confirmed one: the shop stays
	# usable (32d8f6534, 2026-12-22; it was blocked for the session before).
	ck(not w.source_shop.save_blocked and balance==w.gold and bought==w.inventory and sold==w.source_shop.state and disk==hash_file(),"write failure preserves previous order, funds, goods and save")
	ck(not h.has_node("Root/TwilightConfirmation"),"no success after failed write")
	if not await tap(area(view._scene.source_nodes[Shop.CLOSE]),"shop close"):return
	await frames()
	ck(not view.is_open(),"close shop")
	w._load_game(true)
	await frames()
	ck(w.gold==balance and w.inventory==bought and not w.source_shop.save_blocked,"reload preserves goods and gold")
	# Claimed receipts are intentionally pruned by accept_load.
	ck(not w.source_shop.state.orders.has(order_id) and w.source_shop.state.next_order==sold.next_order and not w.source_shop.claim(order_id).ok,"compacted receipt cannot pay again")
	if not await tap(area(controller._menu_scene.source_nodes[Menu.STORE]),"reopen"):return
	await frames()
	ck(view.is_open() and not h.has_node("Root/TwilightConfirmation"),"no replay on reopen")

func order(mode: String) -> bool:
	var point:=ShopQA.button_point(ShopQA.routable_button(view._cards[BOX_CARD]))
	if not ck(point.is_finite() and root.get_visible_rect().has_point(point),"visible buy button"):return false
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=6;event.position=point;event.pressed=pressed;root.push_input(event,true)
		await process_frame
	await frames()
	if not ck(view.calculator.is_open(),"purchase opens keypad"):return false
	if not await tap(popup_button(view.calculator,"Nd_Keypad/Btn_No_2"),"two"):return false
	await frames()
	if not ck(view.calculator.value==2,"two displayed"):return false
	var original:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if mode=="missing":OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS","user://missing/selection.json")
	if mode=="failure":w.equipment_collections.test_save_writer=func(_p: String,_v: Dictionary)->Error:return ERR_CANT_CREATE
	var ok:=await tap(popup_button(view.calculator,"Btn_Cancel" if mode=="cancel" else "Btn_Select"),mode)
	if mode!="cancel":ck(await ShopQA.confirm_sale(self,h),"asked once more "+mode)
	if mode=="missing":OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS",original)
	w.equipment_collections.test_save_writer=Callable()
	await frames()
	if mode=="failure":ck(not view.last_purchase.get("ok",true),"write failed")
	return ok and ck(not view.calculator.is_open(),"keypad closed "+mode)

func close_receipt(count: int) -> bool:
	var popup: Node=h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(popup is Result,"original success overlay"):return false
	var nodes: Dictionary=popup._scene.source_nodes
	ck(popup._scene.source_member==Result.MEMBER and not nodes.has(2620),"no editor sample")
	ck(nodes[Result.TITLE].get_meta("source_text").original_options.text=="\"%s\" 구매 성공"%view.last_purchase.name,"actual title")
	ck(popup._slot.source_nodes[Result.Slots.ICON].is_visible_in_tree() and popup._slot.source_nodes[Result.Slots.AMOUNT].get_meta("source_text").original_options.text==str(count),"verified picture and amount")
	var disk:=hash_file()
	var paid: int=w.gold
	if not await tap(area(nodes[Result.CLOSE]),"tap on original close area"):return false
	await frames()
	return ck(not h.has_node("Root/TwilightConfirmation") and view.is_open() and disk==hash_file() and w.gold==paid,"no second transaction")
