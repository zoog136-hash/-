extends "res://tests/original_item_book_controls_main_test.gd"
## Requires the original table archive and UI pack, in an isolated profile.
func result_marker() -> String:return "ORIGINAL_ITEM_BOOK_EFFECT_MARKET_RESULT"
func pack_part_ran(source: String) -> bool:return not source.is_empty()
func pack_part() -> String:return "original item book effects, prices and presses on actual Main"
func pack_part_other() -> String:return ""

func exact(_archive: String) -> void:
	controller=h.original_main_ui_controller
	if not ck(is_instance_valid(controller),"authored UI controller available"):return
	if not ck(h.open_item_book(),"actual Main opens original collection"):return
	book=controller.feature_window("item_book")
	await _entry()
	await _presses_in_place()
	await _status_rings()
	if not await _search("일반 벨트 모음"):return
	var detail_input: Control=_effect_area(book._scene,"item_book523:"+COLLECTION)
	if not await tap(detail_input,"actual effect row"):return
	await frames()
	if not ck(book._effect_focus=="item_book523:"+COLLECTION and not book._effect_detail.effects.is_empty(),"effect tap selects exact collection"):
		return
	if not await tap(_root_button("EffectInfo/Btn_Back"),"original effect detail back"):return
	if not ck(book._effect_focus.is_empty() and book._effect_detail.is_empty(),"back keeps the collection and clears detail"):return
	if not await tap(_row_action("_card_pressed",[COLLECTION,CARD,false,ITEM]),"exact normal belt opens its original detail"):return
	var money: int=int(w.inventory.get("다이아",0))
	var inventory: Dictionary=w.inventory.duplicate()
	var save_sha: String=hash_file()
	# The authored 거래소 checkbox opens the 시세 panel; its 거래소 바로 가기
	# is the exact offer shortcut.
	var check_box: Dictionary=book._locate(book._scene,book._out,"ItemInfo/CheckBox_Trade")
	var check_node: Node=check_box.player.source_nodes.get(check_box.offset) if check_box.get("ok",false) else null
	var check_area: Control=check_node.get_meta("source_checkbox")._input_area if is_instance_valid(check_node) and check_node.has_meta("source_checkbox") else null
	var mounted: Node2D=book._scene
	if not await tap(check_area,"authored 거래소 checkbox"):return
	ck(book._scene==mounted,"the prices open without a new window build")
	await frames()
	if not ck(book.market_open,"거래소 checkbox opens the 시세 panel"):return
	var average: Dictionary=book._locate(book._scene,book._out,"ItemInfo/Node_MarketPrice/ListView_PriceInfo/Panel_Set/Nd_Avg/Text_Volume")
	ck(average.get("ok",false) and average.player.source_nodes.get(average.offset).is_visible_in_tree(),"평균 거래 단가 is drawn")
	_prices_agree()
	for covered: String in ["ItemInfo/ListView_BasicInfo","ItemInfo/ND_ItemSlot/Label_Info"]:
		ck(not _node(covered).is_visible_in_tree(),"the prices lie on nothing else: "+covered)
	if not await tap(check_area,"close the prices"):return
	ck(not book.market_open and _node("ItemInfo/ListView_BasicInfo").is_visible_in_tree() and _node("ItemInfo/ND_ItemSlot/Label_Info").is_visible_in_tree()
		and not _node("ItemInfo/Node_MarketPrice").is_visible_in_tree(),"closing them shows the description and the notice again")
	if not await tap(check_area,"open the prices again"):return
	if not await tap(_root_button("ItemInfo/Node_MarketPrice/Exchange_On/Button"),"authored exact offer shortcut"):return
	var trade: RefCounted=controller.feature_window("trade")
	if not ck(trade!=null and trade.is_open() and trade.result_item==ITEM and trade.popup.is_empty(),"same exact ItemClass opens listings without a buy popup"):return
	ck(w.inventory==inventory and int(w.inventory.get("다이아",0))==money and hash_file()==save_sha,"offer inspection does not spend or save")
	h._close_workspace()

func _lines() -> Array:
	return _collection_list().mounted.values().map(func(scene: Node2D) -> Dictionary:return scene.get_meta(WINDOW.LINE_META))

## The window shows before its slots; they follow, or a press brings them.
func _entry() -> void:
	ck(not book._late.is_empty() and book.is_open() and _lines().size()>3,"the window shows with its rows before every slot is made")
	var waited: int=0
	while not book._late.is_empty() and waited<200:
		waited+=1
		await process_frame
	ck(waited<200 and _lines().all(func(line: Dictionary) -> bool:
		return line.cells.size()>=line.count and range(line.count).all(func(i: int) -> bool:return line.cells[i].picture and line.cells[i].scene.visible)),
		"every slot is filled with its picture (%d frames)" % waited)
	await _same_as_rebuilt(book._scene,"the finished entry")
	# Closed before it is done, twice, then opened again.
	for _round: int in 2:
		book.close()
		h.open_item_book()
		ck(not book._late.is_empty(),"a new entry owes its slots again")
		await process_frame
		book.close()
		await frames()
		ck(book._late.is_empty() and not book.is_open(),"closing drops what was due")
	h.open_item_book()
	# A finger that lands where a slot is still due selects that slot.
	var last: Dictionary=_lines()[1]
	ck(last.cells.is_empty(),"the second row's slots are still due")
	var card: Dictionary=last.view.cards[1]
	var place: Rect2=Rect2(Vector2(last.pitch*1.0,last.geometry.size.y-last.size.y),Vector2(last.geometry.size.x,-last.geometry.size.y))
	var point: Vector2=(last.content as Node2D).get_global_transform_with_canvas()*place.abs().get_center()
	for pressed: bool in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.index=7;touch.position=point;touch.pressed=pressed
		root.push_input(touch,true)
		await process_frame
	ck(book._late.is_empty() and book._selected_slot==[str(last.view.id),str(card.id)],"an early press completes the window and reaches its slot: "+str(book._selected_slot))
	book._close_item_detail()
	await frames()

## Every press changes the open window in place, to what a new build shows.
func _presses_in_place() -> void:
	ck(SUPPLY.commit(w,[{"item_class_id":ITEM,"amount":2,"bless_raw":1,"enchant":0}],
		{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"a registrable item in the bag")
	var mounted: Node2D=book._scene
	book.refresh()
	await _same_as_rebuilt(mounted,"a changed bag")
	for index: int in 3:
		var row: Dictionary=book._shown[index]
		for card: Dictionary in row.cards.slice(0,2):
			mounted=book._scene
			var nodes: int=get_node_count()
			if not await tap(_row_action("_card_pressed",[str(row.id),str(card.id),bool(card.registered),int(card.item_class_id)]),"slot %s" % card.id):return
			ck(book._selected_slot==[str(row.id),str(card.id)] and not book._detail.is_empty(),"the slot's detail is shown")
			ck(get_node_count()-nodes<600,"a slot press adds at most its detail page: %d" % (get_node_count()-nodes))
			await _same_as_rebuilt(mounted,"slot %s" % card.id)
	for step: Array in [["market",book._toggle_market],["market closed",book._toggle_market],["detail closed",book._close_item_detail],
			["scrolled",func() -> void:book._scroll_to("/"+WINDOW.COLLECTION_LIST,-733.0)],
			["effect row",func() -> void:book._effect_pressed(book._favorite_key(book._shown[2]))],["another effect row",func() -> void:book._effect_pressed(book._favorite_key(book._shown[5]))],
			["slot over the effect",func() -> void:book._card_pressed(str(book._shown[7].id),str(book._shown[7].cards[0].id),false,int(book._shown[7].cards[0].item_class_id))],
			["back to the effects",func() -> void:book._close_item_detail();book._close_effect_detail()],
			["star",func() -> void:book._toggle_favorite(book._favorite_key(book._shown[6]))],["star off",func() -> void:book._toggle_favorite(book._favorite_key(book._shown[6]))],
			["status",book._toggle_status],["status tab",book._select_tab.bind("Btn_Dungeon")],["status closed",book._toggle_status]]:
		mounted=book._scene
		step[1].call()
		await frames()
		await _same_as_rebuilt(mounted,step[0])
	# Several changes on the same nodes, compared once at the end.
	mounted=book._scene
	for button: String in WINDOW.TABS:book._select_tab(button)
	for _state: int in WINDOW.STATES.size()+1:book._cycle_state()
	book._select_tab("Btn_All");book._select_category(1);book._select_category(0)
	await _same_as_rebuilt(mounted,"tabs, sort states and categories")
	book._cycle_state();book._cycle_state();book._cycle_state();book._cycle_state()
	# Items without a picture: a reused slot is empty, not the last card's.
	mounted=book._scene
	book._select_tab("Btn_Event")
	var bare: bool=false
	for index: int in book._shown.size():
		if not str(book._shown[index].name).begins_with("조우의 증표 (HP)"):continue
		for step: float in [0.5,1.0]:book._scroll_to("/"+WINDOW.COLLECTION_LIST,-step*float(index)*float(book._scrolls["/"+WINDOW.COLLECTION_LIST].pitch))
		bare=await _same_as_rebuilt(mounted,"slots without a picture")
		break
	ck(bare,"a collection of items without a picture was compared")
	# Rows that went away and came back still drag their own wide card list.
	book._select_tab("Btn_All")
	book._query="빛나는 용사의 장비"
	book._restage()
	for _state: int in WINDOW.STATES.size():book._cycle_state()
	var wide: int=0
	for scene: Node2D in book._scrolls["/"+WINDOW.COLLECTION_LIST].mounted.values():
		var line: Dictionary=scene.get_meta(WINDOW.LINE_META)
		if line.pitch*float(line.count)-(line.pitch-line.geometry.size.x)<=line.size.x:continue
		wide+=1
		ck(is_same(book._scrolls.get(line.key,{}).get("content"),line.content),"a wide card list drags after every sort state: "+str(line.key))
	ck(wide==3,"three wide collections are shown: %d" % wide)
	book._query=""
	book._restage()
	# The effect list starts at its top again after a detail.
	book._scroll_to("/"+WINDOW.EFFECT_LIST,-300.0)
	ck(book._scrolls["/"+WINDOW.EFFECT_LIST].value==-300.0,"the effect list scrolls")
	book._effect_pressed(book._favorite_key(book._shown[2]))
	book._close_effect_detail()
	ck(book._scrolls["/"+WINDOW.EFFECT_LIST].value==0.0 and (book._scrolls["/"+WINDOW.EFFECT_LIST].content as Node2D).position.y==0.0,"the effect list is back at its top")
	mounted=book._scene
	book._open_effect_filter()
	book.refresh()
	ck(is_same(book._scene,mounted) and is_instance_valid(book._filter_panel) and book._filter_panel.is_visible_in_tree(),"a refresh leaves the open filter popup alone")
	book._close_effect_filter()
	# The refresh after a registration.
	var offer: Dictionary=w.item_book523.quote(COLLECTION,CARD,{})
	if ck(offer.get("ok",false),"the belt can be registered: "+str(offer.get("message",""))):
		var projected: int=w.item_book523.listed_projections
		ck(w.item_book523.execute(COLLECTION,CARD,int(offer.revision),{"offer":offer}).get("ok",false),"registered")
		book.refresh()
		ck(w.item_book523.listed_projections-projected<100,"only the collections of the used item are listed again: %d" % (w.item_book523.listed_projections-projected))
		await _same_as_rebuilt(mounted,"after a registration")
		ck(JSON.stringify(w.item_book523.listed_rows("Btn_All"))==JSON.stringify(w.item_book523.rows("Btn_All")),"the kept rows equal newly made ones")
		w.item_book523.import_state(null)
		book.refresh()
	await frames()

func _node(path: String) -> Node2D:
	var shown: Dictionary=book._locate(book._scene,book._out,path)
	return shown.player.source_nodes[shown.offset]

func _price(row: String) -> String:
	return "".join(_node("ItemInfo/Node_MarketPrice/ListView_PriceInfo/Panel_Set/%s/Text_Volume" % row).get_meta("source_text").source_lines)

func _prices_agree() -> void:
	var offers: Array=book._market().listings(ITEM)
	if not ck(not offers.is_empty(),"the item has an offer today"):return
	var paid: float=0.0
	var units: int=0
	for offer: Dictionary in offers:
		paid+=float(offer.bundle_price);units+=int(offer.bundle_size)
	ck(_price("Nd_Avg")==book.TradeWindow._unit(paid/units),"평균 거래 단가 is the average of the same offers")
	ck(offers.size()>1 or (_price("Nd_Avg")==_price("Nd_Low") and _price("Nd_Avg")==_price("Nd_High")),"one offer: 최저, 최고 and 평균 agree")

func _status_rings() -> void:
	var mounted: Node2D=book._scene
	if not await tap(_root_button("Nd_Info_Effect/Btn_Collection_Condition"),"authored 컬렉션 현황"):return
	ck(book.showing_status and book._scene==mounted,"컬렉션 현황 opens without a new window build")
	for pair: Array in [["Nd_Item_Register/Graph_Register",Color8(228,177,54)],["Nd_Item_Complete/Graph_Complete",Color8(115,218,248)]]:
		var sprite: Sprite2D=_node(str(pair[0])).get_meta("source_sprite")
		ck(sprite.is_visible_in_tree() and sprite.get_meta("source_radial_fill",-1.0)==0.0,"nothing registered: the ring is empty")
		ck(sprite.self_modulate.is_equal_approx(pair[1]),"the ring keeps its authored colour")
	if not await tap(_root_button("Nd_Info_Condition/Btn_Collection_Effect"),"authored 컬렉션 효과"):return
	ck(not book.showing_status and _node("Nd_Info_Set/Nd_Info_Effect").is_visible_in_tree() and not _node("Nd_Info_Set/Nd_Info_Condition").is_visible_in_tree(),"the effects come back")

func _effect_area(n: Node,key: String) -> Control:
	var button: Variant=n.get_meta("source_button") if n.has_meta("source_button") else null
	if is_instance_valid(button):
		var action: Callable=button._activation
		if action.get_method()==&"_effect_pressed" and action.get_bound_arguments()==[key]:return button._input_area
	for child: Node in n.get_children():
		var found: Control=_effect_area(child,key)
		if found!=null:return found
	return null
