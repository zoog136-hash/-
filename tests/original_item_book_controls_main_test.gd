extends "res://tests/source_inventory_controls_main_test.gd"

const COLLECTION: String="27883"
const CARD: String="74693"
const ITEM: int=669
const WINDOW=preload("res://scripts/ui/original_ui/source_main_item_book_window.gd")
var book: RefCounted

func result_marker() -> String:return "ORIGINAL_ITEM_BOOK_CONTROLS_MAIN_RESULT"

func fallback() -> void:
	ck(not WINDOW.Search.supports_item_book(null),"the original search requires its authored scene")

func exact(_archive: String) -> void:
	if not ck(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA,"Main boot selected the authenticated 523 tables"):return
	controller=h.original_main_ui_controller
	h.toggle_menu();await frames()
	var tile: Control=h.workspace.find_child("MenuTile_equipment_collections",true,false)
	if not ck(is_instance_valid(tile),"actual equipment collection tile"):return
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames()
	if not await tap(tile,"actual collection menu"):return
	book=controller.feature_window("item_book")
	if not ck(book!=null and book.is_open(),"the original ItemBook_All opens"):return
	var label: String="일반 벨트 모음"
	if not await _search(label):return
	if not ck(book._shown.any(func(r: Dictionary)->bool:return r.id==COLLECTION),"the authenticated collection id appears in name results"):return
	var title: String="item_book523:"+COLLECTION
	var prior_inventory: Dictionary=w.inventory.duplicate()
	var prior_progress: Dictionary=w.item_book523.export_state()
	if not await tap(_row_action("_toggle_favorite",[title]),"the authored unmarked star"):return
	ck(w.ui_preferences.get(WINDOW.FAVORITES_KEY,{}).get(title)==true and w.inventory==prior_inventory and w.item_book523.export_state()==prior_progress,
		"the star only changes the intended collection preference")
	ck(w._save_game(true)==OK,"normal save persists the collection preference")
	w._load_game(true)
	ck(w.ui_preferences.get(WINDOW.FAVORITES_KEY,{}).get(title)==true,"star survives actual Main reload")
	if not book.is_open():h.open_item_book()
	if book._query!=label and not await _search(label):return
	if not await tap(_row_action("_toggle_favorite",[title]),"the authored marked star"):return
	ck(not w.ui_preferences.get(WINDOW.FAVORITES_KEY,{}).has(title),"second touch unmarks the same collection")
	var entry: Dictionary=w._catalog_item_from_source_id("m523:item:%d" % ITEM)
	if not ck(SUPPLY.commit(w,[{"item_class_id":ITEM,"amount":1,"bless_raw":1,"enchant":0}],
			{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"one original registration item issued"):return
	book.refresh()
	var initial_qty: int=int(w.inventory.get(entry.name,0))
	var before: String=hash_file()
	for condition: String in ["cancel","save_blocked","confirm"]:
		if not await tap(_row_action("_card_pressed",[COLLECTION,CARD,false,ITEM]),"source collection item slot"):return
		if not ck(book._detail.get("option",{}).get("item_class_id")==ITEM and not book._detail.registered,"source slot shows the exact item in the collection's detail pane"):return
		if not await tap(_root_button("ItemInfo/Btn_Register"),"the authored item detail registration button"):return
		var review: Control=h.get_node_or_null("Root/TwilightConfirmation")
		if not ck(is_instance_valid(review),"the original registration review opens"):return
		if condition!="cancel":
			w.source_save_blocked=condition=="save_blocked"
			for _page: int in review._pages.size():
				if not await tap(review.confirm_button,"original register confirmation"):return
			w.source_save_blocked=false
		else:
			if not await tap(review.cancel_button,"original register cancellation"):return
		if condition!="confirm":
			ck(int(w.inventory.get(entry.name,0))==initial_qty and not w.item_book523.card_registered(COLLECTION,CARD) and hash_file()==before,
				"cancel or failed write keeps the exact item and durable collection recording")
	ck(int(w.inventory.get(entry.name,0))==initial_qty-1 and w.item_book523.card_registered(COLLECTION,CARD),"one item is consumed and exactly one slot registered")
	if not await tap(_row_action("_card_pressed",[COLLECTION,CARD,true,ITEM]),"the registered original slot"):return
	ck(book._detail.get("option",{}).get("item_class_id")==ITEM and book._detail.registered,"registered slots still show their exact item information")
	if not await tap(_root_button("ItemInfo/Btn_Tooltip_Close"),"the authored details close button"):return
	ck(book._detail.is_empty() and book._query==label and book.tab=="Btn_All","closing details preserves search and tab")
	if not await tap(_root_button("Nd_SearchBar/Btn_Reset_All"),"original search reset"):return
	ck(book._query.is_empty() and book.tab=="Btn_All","reset preserves the current original tab")
	w._load_game(true)
	ck(w.item_book523.card_registered(COLLECTION,CARD) and not w.item_book523.complete(COLLECTION),
		"reload keeps the registered slot without completing the remaining requirements")
	await _replacement()
	h._close_workspace()

func _replacement() -> void:
	const CID: String="612"
	const SLOT_ID: String="11342"
	const GUARDER: int=607
	const BLESSED_OPTION: int=14923
	if not ck(SUPPLY.commit(w,[{"item_class_id":GUARDER,"amount":1,"bless_raw":1,"enchant":1},
			{"item_class_id":GUARDER,"amount":1,"bless_raw":2,"enchant":1}],
			{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"same exact guarder issued in both original blessing states"):return
	var normal: Dictionary=w.item_book523.quote(CID,SLOT_ID,{"book_item_id":11342})
	var blessed: Dictionary=w.item_book523.quote(CID,SLOT_ID,{"book_item_id":BLESSED_OPTION})
	if not ck(normal.get("ok",false) and blessed.get("ok",false) and normal.items[0].uid!=blessed.items[0].uid,
			"the original slot permits two distinct blessing rows"):return
	if not book.is_open():h.open_item_book()
	if not await _search("무게를 위한 투자 I"):return
	if not await tap(_row_action("_card_pressed",[CID,SLOT_ID,false,GUARDER]),"the actual original alternate-capable slot"):return
	if not await tap(_root_button("ItemInfo/Btn_Replace"),"the authored replacement button"):return
	if not await tap(_row_action("_select_replacement",[BLESSED_OPTION]),"the original blessed replacement choice"):return
	ck(book._detail.focus.get("book_item_id")==BLESSED_OPTION and book._detail.option.get("bless")==2,
		"the popup selects the blessed source row even when the ordinary one is also held")
	if not await tap(area(book._scene.find_child("Btn_Registration",true,false)),"the authored alternative registration button"):return
	var review: Control=h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(is_instance_valid(review),"the alternative uses the same registration review"):return
	for _page: int in review._pages.size():
		if not await tap(review.confirm_button,"confirm the exact alternative"):return
	ck(w.item_instances.has(str(normal.items[0].uid)) and not w.item_instances.has(str(blessed.items[0].uid))
		and w.item_book523.state.registered.get(CID,{}).get(SLOT_ID,{}).get("book_item_id")==BLESSED_OPTION,
		"only the chosen physical blessed guarder is spent and its original row is recorded")

func _root_button(path: String) -> Control:
	var shown: Dictionary=book._locate(book._scene,book._out,path)
	return area(shown.player.source_nodes.get(shown.offset)) if shown.get("ok",false) else null

func _row_action(method: StringName, args: Array) -> Control:
	for node: Node in book._scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var button: Node=node.get_meta("source_button")
		if not button._input_available():continue
		var action: Callable=button._activation
		if action.get_method()==method and action.get_bound_arguments()==args:return area(node)
	return null

func _search(value: String) -> bool:
	if not await tap(_root_button("Nd_SearchBar/Btn_Search"),"authored search button"):return false
	if not ck(book.search_is_open(),"authored ItemBook keypad opens"):return false
	var dialog: Dictionary=book.search_presentation()
	var editor: LineEdit=dialog.editor
	if not await type_query(editor,value):return false
	if not await tap(area(dialog.renderer.source_nodes.get(5072)),"authored item book search submit"):return false
	return ck(not book.search_is_open() and book._query==value,"the actual keypad query filters the collection")
