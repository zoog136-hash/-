extends "res://tests/original_item_book_controls_main_test.gd"
## Requires the original table archive and UI pack, in an isolated profile.
func result_marker() -> String:return "ORIGINAL_ITEM_BOOK_EFFECT_MARKET_RESULT"

func exact(_archive: String) -> void:
	controller=h.original_main_ui_controller
	if not ck(is_instance_valid(controller),"authored UI controller available"):return
	if not ck(h.open_item_book(),"actual Main opens original collection"):return
	book=controller.feature_window("item_book")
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
