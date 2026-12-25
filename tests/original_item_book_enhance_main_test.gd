extends "res://tests/original_item_book_shortcuts_main_test.gd"

const PATH_ENHANCE="ItemInfo/Enchant_Info/Nd_Enchant/Enchant_On/Button"
const HELM=910
const BOOK_ID="28651"
const HELM_CARD="77201"

func result_marker() -> String:return "COLLECTION_ENHANCE_RESULT"

func exact(_archive: String) -> void:
	controller=h.original_main_ui_controller
	if not ck(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA and is_instance_valid(controller),"authenticated 523 definitions and UI"):return
	if not ck(SUPPLY.commit(w,[{"item_class_id":HELM,"amount":1,"bless_raw":1,"enchant":0}],
			{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"original Knight visor issued"):return
	var uid:=_held_uid(HELM)
	if not ck(not uid.is_empty(),"an exact physical receipt"):return
	var ref_key:String=w.item_instances[uid].name+"@@@"+uid
	h.toggle_menu()
	await frames()
	var tile: Control=h.workspace.find_child("MenuTile_equipment_collections",true,false)
	if not ck(is_instance_valid(tile),"collection menu tile"):return
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames()
	if not await tap(tile,"open the collection from Main"):return
	book=controller.feature_window("item_book")
	if not ck(book!=null and book.is_open(),"original ItemBook_All opens"):return
	if not await _select("대장장이의 장비 l",BOOK_ID,HELM_CARD,HELM):return
	if not ck(int(book._detail.option.enchant)==5 and not book._detail.offer.get("ok",false),"requires +5, +0 cannot be registered"):return
	var button:Control=_root_button(PATH_ENHANCE)
	if not ck(is_instance_valid(button) and button.is_visible_in_tree(),"native enhancement button for a lower level owned copy"):return
	# The 강화 part follows the detail: over the prices and to another slot.
	var opened: Node2D=book._scene
	var held: Dictionary=book._locate(book._scene,book._out,WINDOW.HELD_ICON)
	var picture: Node2D=held.player.source_nodes.get(held.offset) if held.get("ok",false) else null
	ck(is_instance_valid(picture) and picture.is_visible_in_tree() and picture.get_meta("source_sprite").texture!=null,"보유중 shows the held item's picture")
	book._toggle_market()
	ck(not button.is_visible_in_tree(),"the prices lie on nothing else")
	book._toggle_market()
	ck(button.is_visible_in_tree(),"and closing them shows it again")
	book._close_item_detail()
	ck(is_instance_valid(button) and not button.is_visible_in_tree(),"no detail, no 강화")
	book._card_pressed(BOOK_ID,HELM_CARD,false,HELM)
	await _same_as_rebuilt(opened,"a slot with 강화")
	button=_root_button(PATH_ENHANCE)
	var before:Array=_ownership()
	w.ui_preferences.item_locks[ref_key]=true
	if not await tap(button,"lock changed after display"):return
	if not ck(book.is_open() and not controller.enchant_window_is_open() and _ownership()==before,"a stale locked target cannot open or be consumed"):return
	w.ui_preferences.item_locks.erase(ref_key)
	book.refresh()
	await frames()
	if not await tap(_root_button(PATH_ENHANCE),"tap original detail enhancement"):return
	await frames()
	if not ck(controller.enchant_window_is_open() and controller.enchant_window()._bag_target==ref_key,"enchant opens on that physical UID"):return
	ck(_ownership()==before,"navigation neither spends nor registers gear")
	var view_enchant:RefCounted=controller.enchant_window()
	var close:Dictionary=TREE.locate(view_enchant._scene,view_enchant._last_out,"Enchant_Inventory_Layout/Nd_Inven/Btn_Close")
	if not ck(close.get("ok",false),"authored close"):return
	if not await tap(area(close.player.source_nodes.get(close.offset)),"leave enhancement without a roll"):return
	await frames()
	ck(not controller.enchant_window_is_open() and _ownership()==before,"cancel preserves inventory, progress, gold and save bytes")
