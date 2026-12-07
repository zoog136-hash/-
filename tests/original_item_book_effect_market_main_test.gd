extends "res://tests/original_item_book_controls_main_test.gd"
## Requires the original table archive and UI pack, in an isolated profile.
func result_marker() -> String:return "ORIGINAL_ITEM_BOOK_EFFECT_MARKET_RESULT"

func exact(_archive: String) -> void:
	controller=h.original_main_ui_controller
	if not ck(is_instance_valid(controller),"authored UI controller available"):return
	if not ck(h.open_item_book(),"actual Main opens original collection"):return
	book=controller.feature_window("item_book")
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
	if not await tap(check_area,"authored 거래소 checkbox"):return
	await frames()
	if not ck(book.market_open,"거래소 checkbox opens the 시세 panel"):return
	var average: Dictionary=book._locate(book._scene,book._out,"ItemInfo/Node_MarketPrice/ListView_PriceInfo/Panel_Set/Nd_Avg/Text_Volume")
	ck(average.get("ok",false) and average.player.source_nodes.get(average.offset).is_visible_in_tree(),"평균 거래 단가 is drawn")
	if not await tap(_root_button("ItemInfo/Node_MarketPrice/Exchange_On/Button"),"authored exact offer shortcut"):return
	var trade: RefCounted=controller.feature_window("trade")
	if not ck(trade!=null and trade.is_open() and trade.result_item==ITEM and trade.popup.is_empty(),"same exact ItemClass opens listings without a buy popup"):return
	ck(w.inventory==inventory and int(w.inventory.get("다이아",0))==money and hash_file()==save_sha,"offer inspection does not spend or save")
	h._close_workspace()

func _effect_area(n: Node,key: String) -> Control:
	var button: Variant=n.get_meta("source_button") if n.has_meta("source_button") else null
	if is_instance_valid(button):
		var action: Callable=button._activation
		if action.get_method()==&"_effect_pressed" and action.get_bound_arguments()==[key]:return button._input_area
	for child: Node in n.get_children():
		var found: Control=_effect_area(child,key)
		if found!=null:return found
	return null
