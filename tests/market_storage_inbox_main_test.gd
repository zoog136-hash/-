extends "res://tests/market_purchase_result_main_test.gd"
## Pending purchases are created through Delivery.BOX in the isolated profile.
## After that every action starts at a real Shop_All input target.
const Actions=preload("res://tests/original_commerce_subui_main_test.gd")
const Row=preload("res://scripts/ui/original_ui/source_market_storage_row.gd")
const SaveJSON=preload("res://scripts/save/save_json.gd")
const Writer=preload("res://scripts/skills/save_writer.gd")
func result_marker() -> String:return "MARKET_STORAGE_RESULT"
func pack_part() -> String:return "523 Shop_List_Storage and paid-order claims"

func fallback() -> void:
	ck(Row.record("res://project.godot").is_empty(),"missing original row")
	var item: Dictionary={"unit_id":4,"class_id":549,"amount":10}
	var pending: Dictionary={"display_name":"item","status":"pending","goods":[item]}
	ck(Row.parts(pending).items.size()==1,"single stack")
	pending.goods=[item,item,item,item,item]
	ck(Row.parts(pending).items.size()==5,"all authored slots")
	pending.goods.append(item)
	ck(Row.parts(pending).is_empty(),"no hidden sixth item")
	pending.goods=[{"unit_id":35,"class_id":1,"amount":1}]
	ck(Row.parts(pending).is_empty(),"no draw presented as inventory")

func press(method: String, args: Array=[]) -> bool:
	var button:=Actions.action_area(view._scene,method,args)
	if not await tap(button,method):return false
	await frames()
	return true

func enter() -> bool:
	if not await tap(area(controller._menu_scene.source_nodes[Menu.STORE]),"shop"):return false
	await frames()
	view=controller._shop_window
	if not ck(view!=null and view.is_open(),"actual Shop_All"):return false
	if not await press("_storage_requested"):return false
	return ck(view.storage and view.orders.size()==view._cards.size(),"all pending orders")

func leave() -> bool:
	if not await tap(area(view._scene.source_nodes[Shop.CLOSE]),"close shop"):return false
	await frames()
	return ck(not view.is_open(),"closed")

func drag_from_button(index: int, dy: float) -> void:
	var button:=Actions.action_area(view._scene,"claim",[str(view.orders[index].id)])
	if not ck(is_instance_valid(button),"drag origin"):return
	var start:=button.get_global_transform_with_canvas()*(button.size*0.5)
	var delta:=Vector2(0,dy)
	var down:=InputEventScreenTouch.new()
	down.index=8;down.position=start;down.pressed=true
	root.push_input(down,true)
	await process_frame
	var motion:=InputEventScreenDrag.new()
	motion.index=8;motion.relative=delta;motion.position=start+delta
	root.push_input(motion,true)
	await process_frame
	var up:=InputEventScreenTouch.new()
	up.index=8;up.position=motion.position;up.pressed=false
	root.push_input(up,true)
	await frames()

func inspect_row(index: int, amount: int, diamond: bool) -> void:
	var row: Node=view._cards[index]
	if not ck(row.source_member==Row.MEMBER,"original storage row "+str(index)):return
	var nodes: Dictionary=row.source_nodes
	ck(str(nodes[Row.TITLE].get_meta("source_text").original_options.text).begins_with(view.orders[index].display_name),"actual title")
	ck(nodes.has(3180)==diamond and nodes.has(2804)==diamond,"diamond only for a diamond order")
	if diamond and nodes.has(2804):
		ck(nodes[2804].get_meta("source_text").original_options.text==str(view.orders[index].payment.amount),"paid amount")
	if diamond:ck("마일리지 240" in str(nodes[Row.TITLE].get_meta("source_text").original_options.text),"real mileage")
	var project: Dictionary=row.project_player([Row.PROJECTS[0]])
	if not ck(project.ok,"item slot"):return
	ck(project.player.source_nodes[Row.Slots.ICON].is_visible_in_tree(),"verified inventory icon")
	ck(project.player.source_nodes[Row.Slots.AMOUNT].get_meta("source_text").original_options.text==str(amount),"actual grant count")
	ck(not nodes.has(Row.PROJECTS[1]),"no sample slots")

func receive(label: String, accepted: int, single: bool=false) -> bool:
	var count: int=view.orders.size()
	var before: int=w.hud_publish_counts.full+w.hud_publish_counts.bag_changes
	var balance: int=w.gold
	var diamonds: int=w.inventory["다이아"]
	print("STORAGE_BEGIN ",label)
	var ok:=await press("claim",[str(view.orders[0].id)]) if single else await press("claim_all")
	if not ok:return false
	var calls: int=w.hud_publish_counts.full+w.hud_publish_counts.bag_changes-before
	print("STORAGE_END ",label," ",count-view.orders.size()," ",calls)
	ck(balance==w.gold and diamonds==w.inventory["다이아"],label+" no second payment")
	ck(not h.has_node("Root/TwilightConfirmation"),label+" no purchase popup")
	ck(calls==int(accepted>0),label+" publish once per successful batch")
	return ck(view.orders.size()==count-accepted and w.source_shop.orders().size()==count-accepted,label+" committed prefix")

func exact(_source: String) -> void:
	await QA.wait_for_aden_source(self,w)
	controller=h.original_main_ui_controller
	w.inventory["다이아"]=500000
	w.gold=100000000
	w.level=90
	w._update_hud()
	if not ck(w._save_game(true)==OK,"fresh state"):return
	var purchases: Array[String]=[]
	for id: int in [110142,1381,110142,110142,110142,110142]:
		var purchased: Dictionary=w.source_shop.buy(id,1,Shop.Runtime.Delivery.BOX)
		if not ck(purchased.ok,"paid pending order "+str(id)):return
		purchases.append(str(purchased.order_id))
	ck(w.gold==100000000-5*450000 and w.inventory["다이아"]==500000-120,"exact initial payments")
	var disk:=hash_file()
	var inventory: Dictionary=w.inventory.duplicate(true)
	if not await enter():return
	if not ck(view.orders.size()==6 and view._cards[0].source_member==Row.MEMBER,"six original storage rows"):return
	inspect_row(0,1,false)
	inspect_row(1,10,true)
	await drag_from_button(2,-190.0)
	ck(view._scroll<0 and hash_file()==disk and view.orders.size()==6,"drag up without claim")
	await drag_from_button(3,190.0)
	ck(is_zero_approx(view._scroll) and hash_file()==disk,"back at first row")
	if not await press("_shop_requested"):return
	ck(not view.storage and not view.products.is_empty(),"back to offers")
	if not await leave():return
	ck(hash_file()==disk and inventory==w.inventory,"close leaves pending and balance intact")
	var icons:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS","user://missing/selection.json")
	var opened:=await enter()
	OS.set_environment("TWILIGHT_SOURCE523_UI_ICONS",icons)
	if not opened:return
	ck(view._cards[0].source_member==Shop.CARD and hash_file()==disk,"no original row keeps previous claim cards")
	if not await leave() or not await enter():return
	# Resolve the actual installed bag key (the native supply can carry an ID suffix).
	var staged: Dictionary=w.source_shop._grant(view.orders[1].goods,w.inventory.duplicate(true),w.gold,w.item_instances.duplicate(true),w.next_item_instance_id,true)
	if not ck(staged.ok,"dry-run the original grant for the second order"):return
	var dragon: String=""
	for key: String in staged.inventory:
		if int(staged.inventory[key])-int(w.inventory.get(key,0))==10:dragon=key
	if not ck(not dragon.is_empty(),"native item key"):return
	var old: Variant=w.item_weight_index.get(dragon)
	w.item_weight_index[dragon]=1000000
	if not await receive("overweight second",1):return
	disk=hash_file()
	if not await receive("overweight first",0):return
	ck(disk==hash_file() and view.orders[0].id==purchases[1],"full bag leaves paid order pending")
	if old==null:w.item_weight_index.erase(dragon)
	else:w.item_weight_index[dragon]=old
	if not await receive("single",1,true):return
	ck(int(w.inventory.get(dragon,0))==int(inventory.get(dragon,0))+10,"single delivery")
	var writes: Array[int]=[0]
	var first: Array[String]=[""]
	w.equipment_collections.test_save_writer=func(path: String,data: Dictionary)->Error:
		writes[0]+=1
		if writes[0]>1:
			first[0]=FileAccess.get_sha256(path)
			return ERR_CANT_CREATE
		return Writer.write_text(path,SaveJSON.stringify(data))
	var partial:=await receive("second write fails",1)
	w.equipment_collections.test_save_writer=Callable()
	if not partial:return
	ck(writes[0]==2,"stop at failed second save")
	# The second write left the file as the first one made it: a refusal, so the
	# shop goes on (save_refusal_recovers_main_test).
	ck(FileAccess.get_sha256(w.save_path())==first[0] and not w.source_shop.save_blocked,"the refused second save changes and blocks nothing")
	var after: Dictionary=w.inventory.duplicate(true)
	if not await leave():return
	w._load_game(true)
	await frames()
	if not await enter():return
	ck(view.orders.size()==3 and w.inventory==after,"only committed prefix restored")
	if not await receive("remaining",3):return
	ck(view.orders.is_empty() and view._cards.is_empty(),"empty after bulk")
	var final_bag: Dictionary=w.inventory.duplicate(true)
	ck(int(final_bag.get("마일리지",0))==int(inventory.get("마일리지",0))+240,"exact mileage")
	var boxes: Array=final_bag.keys().filter(func(key: String)->bool:return int(final_bag[key])-int(inventory.get(key,0))==5)
	ck(boxes.size()==1,"all five paid boxes once")
	if not await leave():return
	w._load_game(true)
	await frames()
	if not await enter():return
	ck(view.orders.is_empty() and w.inventory==final_bag,"no replay on reopen")
	for id: String in purchases:ck(not w.source_shop.claim(id).ok,"no duplicate "+id)
	if boxes.size()!=1:return
	# Exercise the normal purchase path as well. An overweight BAG_OR_BOX
	# order stays paid and pending until the character has room.
	if not await press("_shop_requested"):return
	if not ck(view.products.size()>BOX_CARD and view.products[BOX_CARD].id==110142,"original purchase card"):return
	var box_name: String=boxes[0]
	var previous: Variant=w.item_weight_index.get(box_name)
	w.item_weight_index[box_name]=1000000
	var balance: int=w.gold
	var prior:=hash_file()
	if not await order("cancel"):return
	ck(prior==hash_file() and w.gold==balance and w.source_shop.orders().is_empty(),"keypad cancel")
	if not await order("buy"):return
	if previous==null:w.item_weight_index.erase(box_name)
	else:w.item_weight_index[box_name]=previous
	if not ck(view.last_purchase.get("ok",false) and not view.last_purchase.get("delivered",true) and w.source_shop.orders().size()==1,"overweight purchase to storage"):return
	ck(not h.has_node("Root/TwilightConfirmation") and balance-w.gold==900000 and final_bag==w.inventory,"no receipt or items on a pending purchase")
	if not await press("_storage_requested"):return
	inspect_row(0,2,false)
	if not await receive("from keypad",1,true):return
	if not await leave():return
	w._load_game(true)
	await frames()
	ck(balance-w.gold==900000 and int(w.inventory[box_name])-int(final_bag[box_name])==2 and w.source_shop.orders().is_empty(),"one payment, two boxes after reload")
