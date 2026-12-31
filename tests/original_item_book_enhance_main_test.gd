extends "res://tests/original_item_book_shortcuts_main_test.gd"

const PATH_ENHANCE="ItemInfo/Enchant_Info/Nd_Enchant/Enchant_On/Button"
const HELM=910
const BOOK_ID="28651"
const HELM_CARD="77201"

func result_marker() -> String:return "COLLECTION_ENHANCE_RESULT"

## The +N drawn at `path` under `scene`, "" while hidden.
func _number_at(scene: Node2D, out: Dictionary, path: String) -> String:
	var found: Dictionary=book._locate(scene,out,path)
	var node: Variant=found.player.source_nodes.get(found.offset) if found.get("ok",false) else null
	return str(node.get_meta("source_text").original_options.text) if node is Node2D and node.is_visible_in_tree() else ""

func _glint_at(scene: Node2D, out: Dictionary, path: String) -> String:
	var found: Dictionary=book._locate(scene,out,path)
	return WINDOW.BLESS_FX.shown_panel(found.player.source_nodes[found.offset]) if found.get("ok",false) else "missing"

## The mounted slot of one card.
func _cell(collection: String, card: String) -> Dictionary:
	for node: Node in book._scene.find_children("*","Node2D",true,false):
		if not node.has_meta(WINDOW.LINE_META):continue
		var line: Dictionary=node.get_meta(WINDOW.LINE_META)
		for index: int in line.count:
			if str(line.view.id)==collection and str(line.view.cards[index].id)==card:return line.cells[index]
	return {}

## Every place that names a requirement or a held copy shows its +N.
func _numbers(uid: String) -> void:
	const SLOT_NUMBER="ItemInfo/ND_ItemSlot/Slot/Text_Amount"
	var held_number: String=WINDOW.HELD_ICON.get_base_dir()+"/Text_Amount"
	var cell: Dictionary=_cell(BOOK_ID,HELM_CARD)
	if not ck(not cell.is_empty(),"the card's slot is mounted"):return
	ck(_number_at(cell.scene,cell.mount.out,"CommonSlot/Text_Amount")=="+5","its slot asks for +5")
	ck(_number_at(book._scene,book._out,SLOT_NUMBER)=="+5","so does the detail")
	ck(_number_at(book._scene,book._out,held_number)=="","보유중 +0 shows no number")
	w.item_instances[uid]["level"]=3
	w.mark_ownership_changed()
	w.item_book523._bag_valid=false
	book.refresh()
	await frames()
	ck(_number_at(book._scene,book._out,held_number)=="+3" and _number_at(book._scene,book._out,SLOT_NUMBER)=="+5","보유중 shows its own +3 beside the +5 asked for")
	w.item_instances[uid]["level"]=0
	w.mark_ownership_changed()
	w.item_book523._bag_valid=false
	book.refresh()
	await frames()
	var kinds: Array=book._detail.alternatives.map(func(option: Dictionary) -> int:return int(option.bless))
	if not ck(kinds.has(1) and kinds.has(2) and book._open_replacement().get("ok",false),"its normal and blessed alternatives open: "+str(kinds)):return
	await frames()
	for index: int in kinds.size():
		var row: Array=[book._replacement.scenes[index],book._replacement.outs[index]]
		ck(_number_at(row[0],row[1],"CommonSlot/Text_Amount")=="+5","alternative %d shows +5" % index)
		ck(_glint_at(row[0],row[1],"CommonSlot/Sp_IconSample").is_empty()==(kinds[index]==1),"only a blessed alternative glints")
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--shots=") and DisplayServer.get_name()!="headless":
			for i: int in 20:await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(argument.trim_prefix("--shots=").path_join("book_replace.png"))
	book._close_replacement()
	await frames()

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
	await _numbers(uid)
	button=_root_button(PATH_ENHANCE)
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
