extends "res://tests/source_inventory_controls_main_test.gd"

const COLLECTION: String="27883"
const CARD: String="74693"
const ITEM: int=669
const WINDOW=preload("res://scripts/ui/original_ui/source_main_item_book_window.gd")
const BACK_KEY=preload("res://scripts/ui/back_key.gd")
const STATE=preload("res://tests/item_book_window_state.gd")
var book: RefCounted

func result_marker() -> String:return "ORIGINAL_ITEM_BOOK_CONTROLS_MAIN_RESULT"
func pack_part_ran(source: String) -> bool:return not source.is_empty()
func pack_part() -> String:return "original item book controls on actual Main"
func pack_part_other() -> String:return ""

## Whether the detail offers to register this item: the Registration_On face
## bound to the bag's registration (renewal_inventory._tooltip_registration
## with register=true). User 523.1290 (824497f9): with a 제작 button the same
## face carries 컬렉션 (register=false), which only opens the collection.
## strict=true: only a bound register=true counts (for the positive check);
## otherwise any action that is not the known 컬렉션 binding counts as an offer.
func registration_offered(popup: RefCounted, strict: bool=false) -> bool:
	var exact_node: Dictionary=TREE.locate(popup._scene,popup._out,"ToolTip_Button/Registration_On/Button")
	if not exact_node.get("ok",false):return false
	var node: Node=exact_node.player.source_nodes.get(exact_node.offset)
	var button: Node=node.get_meta("source_button",null) if is_instance_valid(node) else null
	if not is_instance_valid(button) or not is_instance_valid(button.get("_input_area")):return false
	var action: Variant=button.get("_activation")
	if not action is Callable or not (action as Callable).is_valid():return false
	var bound: Array=(action as Callable).get_bound_arguments()
	var known: bool=(action as Callable).get_method()=="_tooltip_registration" and not bound.is_empty()
	if strict:return known and bound.back()==true
	return not known or bound.back()==true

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
	if not await _filters_and_scroll():return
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
			ck(not h.collection_row_unseen("item",COLLECTION) and not is_instance_valid(controller._collection_notice),
				"cancel or failed write does not create a collection notice")
	ck(int(w.inventory.get(entry.name,0))==initial_qty-1 and w.item_book523.card_registered(COLLECTION,CARD),"one item is consumed and exactly one slot registered")
	var banner: Node2D = controller._collection_notice
	ck(is_instance_valid(banner) and banner.is_visible_in_tree() and banner.position==Vector2(600,-337.5)
		and h.collection_row_unseen("item",COLLECTION), "committed registration plays the authored center banner and flags the exact collection")
	if not await tap(_row_action("_card_pressed",[COLLECTION,CARD,true,ITEM]),"the registered original slot"):return
	ck(not h.collection_row_unseen("item",COLLECTION), "reading the original row clears its new flag")
	ck(book._detail.get("option",{}).get("item_class_id")==ITEM and book._detail.registered,"registered slots still show their exact item information")
	if not await tap(_root_button("ItemInfo/Btn_Tooltip_Close"),"the authored details close button"):return
	ck(book._detail.is_empty() and book._query==label and book.tab=="Btn_All","closing details preserves search and tab")
	if not await tap(_root_button("Nd_SearchBar/Btn_Reset_All"),"original search reset"):return
	ck(book._query.is_empty() and book.tab=="Btn_All","reset preserves the current original tab")
	w._load_game(true)
	ck(w.item_book523.card_registered(COLLECTION,CARD) and not w.item_book523.complete(COLLECTION),
		"reload keeps the registered slot without completing the remaining requirements")
	ck(not h.collection_row_unseen("item",COLLECTION) and not is_instance_valid(controller._collection_notice), "reload does not announce the old registration")
	await _replacement()
	h._close_workspace()
	await _from_bag()
	await _from_stack()

func _from_bag() -> void:
	# An ordinary +2 guarder belongs to more than one original collection. Two
	# copies catch any attempt to substitute a same-ID piece for the selection.
	var item_id: int=607
	var other_id: int=247428
	if not ck(grant(item_id,2,"bag detail guarders",2) and grant(item_id,1,"mismatched enhancement") and grant(other_id,1,"distinct same-name guarder",2) and grant(237,1,"unrelated potion"),"issue original bag candidates"):return
	var guarders: Array[String]=[]
	var wrong_level: String=""
	var same_name: String=""
	var potion: String=""
	for uid: String in w.item_instances:
		var entry: Dictionary=w.item_instances[uid]
		var reference: String=str(entry.name)+"@@@"+uid
		var id: int=int(entry.get("record",{}).get("source_item_class_id",0))
		if id==item_id:
			if int(entry.level)==2:guarders.append(reference)
			elif int(entry.level)==0:wrong_level=reference
		elif id==other_id:same_name=reference
		elif id==237:potion=reference
	if not ck(guarders.size()==2 and not wrong_level.is_empty() and not same_name.is_empty() and not potion.is_empty(),"distinct UIDs, a mismatched level, a same-name item and an unrelated potion in the bag"):return
	h.toggle_inventory();await frames()
	view=controller._inventory_view
	potion=str(bag._grouped_bag_references.get(potion,potion))
	if not await select_reference(potion) or not await tap(view._detail_area,"unrelated potion details"):return
	var popup: RefCounted=controller.item_tooltip()
	ck(controller.item_tooltip_is_open() and not is_instance_valid(popup_button(popup,"ToolTip_Button/Registration_On/Button")),"unrelated original item has no registration action")
	if not await tap(popup_button(popup,"Btn_Close"),"close the potion details"):return
	if not await select_reference(wrong_level) or not await tap(view._detail_area,"ineligible guarder details"):return
	ck(controller.item_tooltip_is_open() and not registration_offered(popup),"same original ID at the wrong enhancement does not offer registration")
	if not await tap(popup_button(popup,"Btn_Close"),"close the ineligible guarder details"):return
	if not await select_reference(same_name) or not await tap(view._detail_area,"same displayed name from a different ItemClass"):return
	ck(controller.item_tooltip_is_open() and popup.last_result.item_class_id==other_id and not is_instance_valid(popup_button(popup,"ToolTip_Button/Registration_On/Button")),"another ItemClass cannot register the ordinary guarder's collection by name")
	if not await tap(popup_button(popup,"Btn_Close"),"close the same-name details"):return
	var ref: String=guarders[1]
	var uid: String=ref.get_slice("@@@",1)
	var other_uid: String=guarders[0].get_slice("@@@",1)
	if not await select_reference(ref) or not await tap(native_button(Chrome.LOCK_BUTTON),"lock this exact guarder"):return
	if not await tap(view._detail_area,"locked guarder details"):return
	ck(controller.item_tooltip_is_open() and not registration_offered(popup),"locked eligible gear has no registration button")
	if not await tap(popup_button(popup,"Btn_Close"),"close locked details") or not await tap(native_button(Chrome.LOCK_BUTTON),"unlock this exact guarder"):return
	w._equip_reference_in_slot(ref,"")
	if not ck(w._is_instance_equipped(uid),"the exact guarder is equipped in the isolated profile"):return
	if not await tap(view._detail_area,"details of the equipped guarder"):return
	ck(controller.item_tooltip_is_open() and not registration_offered(popup),"equipped eligible gear has no registration button")
	if not await tap(popup_button(popup,"Btn_Close"),"close equipped details"):return
	w._unequip_item_reference(ref)
	if not await tap(view._detail_area,"selected guarder details"):return
	ck(controller.item_tooltip_is_open() and registration_offered(popup,true),"the whole original bag tooltip has registration for this exact UID")
	if not await tap(popup_button(popup,"Btn_Close"),"close the full tooltip"):return
	# Recreate the supported header-only admission on the same original UI
	# archive. The normal bag gesture now opens the authored CommonType scene.
	popup._detail_available=false
	if not await tap(view._detail_area,"selected guarder common details"):return
	if not ck(controller.item_tooltip_is_open() and popup.member==popup.MEMBER,"header-only admission uses the original common tooltip"):return
	if not await tap(popup_button(popup,"Nd_Btn/Registration_On/Button"),"register from the common bag tooltip"):return
	if not ck(book.is_open() and book._focus_item_class_id==item_id and book._focus_item_uid==uid and book._shown.size()>1,"the bag opens multiple targets for the exact selected guarder"):return
	var target: Dictionary={}
	for row: Dictionary in book._shown:
		var options: Array=row.cards.filter(func(card: Dictionary) -> bool:return card.get("focus_match",false) and card.get("possible",false) and not card.registered)
		ck(not options.is_empty(),"every focused row offers an eligible unregistered slot")
		if target.is_empty() and not options.is_empty():target={"id":str(row.id),"card":str(options[0].id)}
	if not ck(not target.is_empty(),"found a native target for the selected guarder"):return
	var before: String=hash_file()
	for condition: String in ["cancel","save_blocked","confirm"]:
		if not await tap(_row_action("_card_pressed",[target.id,target.card,false,item_id]),"the focused original slot"):return
		if not await tap(_root_button("ItemInfo/Btn_Register"),"selected bag item's original registration"):return
		var review: Control=h.get_node_or_null("Root/TwilightConfirmation")
		if not ck(is_instance_valid(review),"registration still requires confirmation"):return
		if condition=="cancel":
			if not await tap(review.cancel_button,"cancel bag registration"):return
		else:
			w.source_save_blocked=condition=="save_blocked"
			for _page: int in review._pages.size():
				if not await tap(review.confirm_button,"confirm bag registration"):return
			w.source_save_blocked=false
		if condition!="confirm":
			ck(w.item_instances.has(uid) and not w.item_book523.card_registered(target.id,target.card) and hash_file()==before,"cancel or save failure preserves the selected UID and progress")
	ck(not w.item_instances.has(uid) and w.item_instances.has(other_uid) and w.item_book523.card_registered(target.id,target.card),"only the selected guarder is consumed once")
	w._load_game(true)
	ck(not w.item_instances.has(uid) and w.item_instances.has(other_uid) and w.item_book523.card_registered(target.id,target.card),"reload preserves the exact debit and progress")
	popup._detail_available=true
	h._close_workspace()

func _from_stack() -> void:
	var id: int=224132
	var collection_id: String="32572"
	var card_id: String="91102"
	if not ck(grant(id,4,"exact receipted collection material"),"issue four native pieces for a three-piece requirement"):return
	var ref: String=""
	var uid: String=""
	for value: String in w.item_instances:
		var entry: Dictionary=w.item_instances[value]
		if int(entry.get("record",{}).get("source_item_class_id",0))!=id:continue
		uid=value
		ref=str(entry.name)+"@@@"+uid
		break
	if not ck(not uid.is_empty() and STACK.proof(w,uid).get("remaining")==4,"exact native receipt proves all four pieces"):return
	# The bag stays open behind the item book it opened (_from_bag), so a
	# toggle here would close it.
	if ck(h.original_inventory_is_open(),"closing the item book leaves the bag it was opened from"):h.refresh_inventory(w.inventory)
	else:h.toggle_inventory()
	await frames()
	view=controller._inventory_view
	if not await select_reference(ref) or not await tap(view._detail_area,"receipted stack details"):return
	if not await tap(popup_button(controller.item_tooltip(),"ToolTip_Button/Registration_On/Button"),"register a receipted stack from the full original details"):return
	if not ck(book.is_open() and book._focus_item_uid==uid,"full detail opens only for the selected receipt"):return
	if not await tap(_row_action("_card_pressed",[collection_id,card_id,false,id]),"the exact original stack requirement"):return
	if not await tap(_root_button("ItemInfo/Btn_Register"),"register the required three pieces"):return
	var review: Control=h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(is_instance_valid(review),"the stack debit uses the same confirmation"):return
	for _page: int in review._pages.size():
		if not await tap(review.confirm_button,"confirm the receipt debit"):return
	ck(STACK.proof(w,uid).get("remaining")==1 and w.item_book523.card_registered(collection_id,card_id),"exactly three units are debited from the one receipt")
	w._load_game(true)
	ck(STACK.proof(w,uid).get("remaining")==1 and w.item_book523.card_registered(collection_id,card_id),"remaining unit and progress survive reload")
	h._close_workspace()

func _filters_and_scroll() -> bool:
	var original_rows: int=book._shown.size()
	var original_list: Dictionary=_collection_list()
	if not ck(original_rows>100 and original_list.mounted.size()<12,"the long original collection list mounts only visible rows and neighbors"):return false
	var first: Node2D=original_list.mounted[0]
	var star: Control=area(first.find_child("BookMark_Off",true,false))
	if not ck(is_instance_valid(star) and star.is_visible_in_tree(),"an original row button owns the first scroll gesture"):return false
	var point: Vector2=star.get_global_transform_with_canvas()*(star.size*0.5)
	var press:=InputEventScreenTouch.new()
	press.index=7
	press.position=point
	press.pressed=true
	root.push_input(press,true)
	await process_frame
	var scale_y: float=absf(original_list.content.get_global_transform_with_canvas().get_scale().y)
	for step: int in range(4):
		var move:=InputEventScreenDrag.new()
		move.index=7
		move.relative=Vector2(0,-90*scale_y)
		point+=move.relative
		move.position=point
		root.push_input(move,true)
		await process_frame
	var release:=InputEventScreenTouch.new()
	release.index=7
	release.position=point
	root.push_input(release,true)
	await frames()
	var scrolled: Dictionary=_collection_list()
	ck(scrolled.value<-345 and scrolled.span.x>0 and scrolled.mounted.size()<14
		and not scrolled.mounted.has(0) and book._favorites().is_empty(),
		"native drag keeps scrolling after its first row leaves the clip without activating its star (offset %.1f, rows %s)" %
		[scrolled.value,str(scrolled.mounted.keys())])
	if not await tap(_row_action("_select_category",[1]),"authored sidebar 일반"):return false
	var by_grade: int=book._shown.size()
	if not ck(by_grade>0 and by_grade<original_rows and book._shown.all(func(row: Dictionary) -> bool:
		return int(w.item_book523.source.collection(str(row.id)).get("grade_id",0))==1),
		"sidebar applies the authenticated subcategory table to the full list and returns to its start"):return false
	if not await tap(_row_action("_select_category",[0]),"authored sidebar 전체"):return false
	ck(book._shown.size()==original_rows and _collection_list().value==0.0,"전체 restores the full list at the top")
	var unfiltered_inventory: Dictionary=w.inventory.duplicate()
	var unfiltered_progress: Dictionary=w.item_book523.export_state()
	if not await tap(_root_button("Btn_Sort2"),"authored 모든 효과"):return false
	if not ck(is_instance_valid(book._filter_panel) and book._draft_effect_ids.size()==94 and book._effect_ids.is_empty(),
			"the authored popup opens with the original 94 ItemBook effect filters and all selected"):return false
	if not await tap(_filter_button("Nd_All/Btn_On"),"authored effect select all toggle"):return false
	if not ck(book._draft_effect_ids.is_empty() and book._shown.size()==original_rows,"unchecking all changes only the popup"):return false
	for effect: int in [41,44]:
		if not await tap(_row_action("_toggle_effect",[effect]),"authored effect checkbox"):return false
	w.deferred_save_enabled=true
	var prior_hash: String=hash_file()
	if not await tap(_filter_button("Btn_Save"),"authored save effect selections"):return false
	w._tick_automatic_save(w.DEFERRED_SAVE_SECONDS+0.1)
	await frames()
	w.deferred_save_enabled=false
	if not ck(hash_file()!=prior_hash and w.ui_preferences.get(WINDOW.EFFECTS_KEY,[])==[41,44],"the actual filter save button schedules a durable preference write"):return false
	if not await tap(_filter_button("Btn_Apply"),"authored apply effect filters"):return false
	var filtered_rows: int=book._shown.size()
	if not ck(book._effect_ids==[41,44] and filtered_rows>0 and filtered_rows<original_rows and _effects_match_rows(),
			"multiple effects match the unchanged original bonus table by either effect"):return false
	ck(w.inventory==unfiltered_inventory and w.item_book523.export_state()==unfiltered_progress,
		"filtering never changes collection progress or inventory")
	if not await tap(_root_button("Nd_SearchBar/Btn_Reset_All"),"authored reset filters"):return false
	ck(book._shown.size()==original_rows and book._effect_ids.is_empty(),"reset restores every collection")
	w._load_game(true)
	if not book.is_open():h.open_item_book()
	if not await tap(_root_button("Btn_Sort2"),"reopen effect filter after reload"):return false
	if not await tap(_filter_button("Btn_Back"),"authored import saved effects"):return false
	if not ck(book._draft_effect_ids==[41,44] and book._effect_ids.is_empty(),"saved filters can be restored after reload without applying"):return false
	if not await tap(_filter_button("Btn_Apply"),"apply restored filters"):return false
	ck(book._shown.size()==filtered_rows and _effects_match_rows(),"restored effect selections filter the same rows")
	if not await tap(_root_button("Btn_Sort2"),"reopen the applied effect filter"):return false
	if not await tap(_row_action("_toggle_effect",[41]),"edit a draft effect before closing"):return false
	var dismiss: Control=_filter_button("Btn_Close")
	if not ck(is_instance_valid(dismiss) and dismiss.is_visible_in_tree(),"authored outside close area"):return false
	var outside: Vector2=dismiss.get_global_transform_with_canvas()*(dismiss.size*Vector2(0.81,0.52))
	for pressed: bool in [true,false]:
		var touch:=InputEventScreenTouch.new()
		touch.index=7
		touch.position=outside
		touch.pressed=pressed
		root.push_input(touch,true)
		await process_frame
	ck(not is_instance_valid(book._filter_panel) and book._effect_ids==[41,44] and book._shown.size()==filtered_rows,
		"closing an edited draft leaves the applied filter unchanged")
	if not await tap(_root_button("Btn_Sort2"),"reopen to select every effect"):return false
	if not await tap(_filter_button("Nd_All/Btn_Off"),"select every original effect"):return false
	if not await tap(_filter_button("Btn_Apply"),"apply all effects"):return false
	if not ck(book._effect_ids.is_empty() and not is_instance_valid(book._filter_panel) and book._shown.size()==original_rows,
		"applying every effect returns to the full original list"):return false
	if not await tap(_root_button("ListView_Tab/Btn_Identified"),"the authored 각인 tab after effect changes"):return false
	if not ck(book.tab=="Btn_Identified" and not book._shown.is_empty() and book._shown.all(func(row: Dictionary) -> bool:
		return row.get("tab")=="Identified"),"changing tabs uses the original sources after clearing the filter"):return false
	if not await tap(_root_button("ListView_Tab/Btn_All"),"return to the authored 전체 tab"):return false
	return true

func _collection_list() -> Dictionary:
	for key: String in book._scrolls:
		if key.ends_with("/"+WINDOW.COLLECTION_LIST):return book._scrolls[key]
	return {}

func _filter_button(path: String) -> Control:
	var shown: Dictionary=book._locate(book._filter_panel,book._filter_nodes,path)
	return area(shown.player.source_nodes.get(shown.offset)) if shown.get("ok",false) else null

func _effects_match_rows() -> bool:
	for row: Dictionary in book._shown:
		if row.owner=="growth96":continue
		var links: Array=w.item_book523.source.collection(str(row.id)).get("effect_links",[])
		if not links.any(func(link: Dictionary) -> bool:
			return int(SOURCE.row("Bonus",int(link.bonus_id)).get("BonusTypeID",0)) in [41,44]):return false
	return true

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
	var before_slot: Node2D=book._scene
	if not await tap(_row_action("_card_pressed",[CID,SLOT_ID,false,GUARDER]),"the actual original alternate-capable slot"):return
	if not await tap(_root_button("ItemInfo/Btn_Replace"),"the authored replacement button"):return
	var popup: Dictionary=book._replacement
	var behind: Node2D=book._scene
	ck(is_same(behind,before_slot),"neither the slot nor its popup builds the window again")
	if not ck(not popup.is_empty() and popup.panel.is_inside_tree(),"the replacement popup is mounted"):return
	ck(_total_z(popup.panel)>_top_tab_z(),"the replacement popup is drawn over every tab")
	ck(popup.authored,"the popup uses its own original row")
	_names_beside_icons(popup)
	if not await tap(_row_action("_select_replacement",[BLESSED_OPTION]),"the original blessed replacement choice"):return
	ck(book._scene==behind and is_same(book._replacement.panel,popup.panel),"a choice rebuilds neither the window nor the popup")
	for index: int in popup.scenes.size():
		var light: Dictionary=book._locate(popup.scenes[index],popup.outs[index],"Btn_Normal/Fx_Select")
		ck(light.player.source_nodes[light.offset].visible==(int(book._detail.alternatives[index].book_item_id)==BLESSED_OPTION),"only the chosen row is lit")
	ck(book._detail.focus.get("book_item_id")==BLESSED_OPTION and book._detail.option.get("bless")==2,
		"the popup selects the blessed source row even when the ordinary one is also held")
	if not await tap(area(book._scene.find_child("Btn_Registration",true,false)),"the authored alternative registration button"):return
	var review: Control=h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(is_instance_valid(review),"the alternative uses the same registration review"):return
	# Back closes the review, then the popup, and leaves the window open.
	BACK_KEY.press_escape(root);await frames()
	ck(h.get_node_or_null("Root/TwilightConfirmation")==null and book._choosing_replacement,"back closes only the review")
	BACK_KEY.press_escape(root);await frames()
	if not ck(not book._choosing_replacement and book._replacement.is_empty() and book.is_open() and not book._detail.is_empty() and book._scene==behind,"back closes only the popup"):return
	# Without the original row record the slot row keeps its name readable too.
	book._replace_pack=null
	if not await tap(_root_button("ItemInfo/Btn_Replace"),"replacement without the row record"):return
	ck(not book._replacement.authored,"the slot row is the fallback")
	_names_beside_icons(book._replacement)
	if not await tap(area(book._scene.find_child("Btn_Cancel",true,false)),"the authored popup cancel"):return
	book._replace_pack_base=0
	if not await tap(_root_button("ItemInfo/Btn_Replace"),"open the replacement again"):return
	if not await tap(_row_action("_select_replacement",[BLESSED_OPTION]),"choose the blessed one again"):return
	if not await tap(area(book._scene.find_child("Btn_Registration",true,false)),"register the alternative"):return
	review=h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(is_instance_valid(review),"the review opens again"):return
	for _page: int in review._pages.size():
		if not await tap(review.confirm_button,"confirm the exact alternative"):return
	ck(w.item_instances.has(str(normal.items[0].uid)) and not w.item_instances.has(str(blessed.items[0].uid))
		and w.item_book523.state.registered.get(CID,{}).get(SLOT_ID,{}).get("book_item_id")==BLESSED_OPTION,
		"only the chosen physical blessed guarder is spent and its original row is recorded")
	ck(not is_instance_valid(popup.panel) and book._replacement.is_empty(),"the registration closes the popup")
	await _same_as_rebuilt(behind,"registration from the popup")
	if not book.showing_status:
		book._close_item_detail()
		book._toggle_status()
	var ring: Dictionary=book._locate(book._scene,book._out,"Nd_Item_Register/Graph_Register")
	var registered: int=0
	var required: int=0
	for row: Dictionary in book._tab_rows:
		registered+=int(row.registered);required+=int(row.required)
	ck(registered>0 and is_equal_approx(ring.player.source_nodes[ring.offset].get_meta("source_sprite").get_meta("source_radial_fill"),float(registered)/required),
		"the ring fills by the registered share")

func _total_z(node: Node) -> int:
	var z: int=0
	while node is CanvasItem:
		z+=node.z_index
		if not node.z_as_relative:break
		node=node.get_parent()
	return z

func _top_tab_z() -> int:
	var top: int=0
	for name: String in WINDOW.TABS:
		var tab: Dictionary=book._locate(book._scene,book._out,"ListView_Tab/"+name)
		var pending: Array=[tab.player.source_nodes[tab.offset]]
		while not pending.is_empty():
			var node: Node=pending.pop_back()
			top=maxi(top,_total_z(node))
			pending.append_array(node.get_children())
	return top

func _names_beside_icons(popup: Dictionary) -> void:
	var path: String="Btn_Normal/Label_Item_Name" if popup.authored else "Panel/Text_ItemName"
	for index: int in popup.scenes.size():
		var name_at: Dictionary=book._locate(popup.scenes[index],popup.outs[index],path)
		var icon_at: Dictionary=book._locate(popup.scenes[index],popup.outs[index],"CommonSlot/Sp_IconSample")
		if not ck(name_at.get("ok",false) and icon_at.get("ok",false),"row name and icon"):continue
		var text: Node2D=name_at.player.source_nodes[name_at.offset].get_meta("source_text")
		var icon: Sprite2D=icon_at.player.source_nodes[icon_at.offset].get_meta("source_sprite")
		var line: Dictionary=text.line_placements()[0]
		var left: float=(text.get_global_transform()*Vector2(float(line.x),0)).x
		var right: float=(icon.get_global_transform()*Vector2(icon.get_rect().end)).x
		ck(left>=right,"the item name starts right of the icon (%.0f >= %.0f)" % [left,right])

func _root_button(path: String) -> Control:
	var shown: Dictionary=book._locate(book._scene,book._out,path)
	return area(shown.player.source_nodes.get(shown.offset)) if shown.get("ok",false) else null

## The press before this changed the open window (`mounted`), and it shows
## exactly what a new build of the same state shows.
func _same_as_rebuilt(mounted: Node2D, label: String) -> bool:
	ck(is_same(book._scene,mounted),label+": the window is not built again")
	var shown: PackedStringArray=STATE.of(book)
	ck(shown.size()>200 and book._stage().get("ok",false) and not is_same(book._scene,mounted),label+": a full build of the same state")
	await frames()
	var different: Array=STATE.differences(shown,STATE.of(book))
	for line: String in different.slice(0,6):printerr("ITEM_BOOK_DIFFERS ",label," ",line)
	return ck(different.is_empty(),label+": shows the same as a full build")

func _row_action(method: StringName, args: Array) -> Control:
	# A press completes an entry that still fills its slots; this looks for one.
	book._settle_late()
	for node: Node in book._scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var button: Node=node.get_meta("source_button")
		if not button._input_available():continue
		var action: Callable=button._activation
		if action.get_method()==method and action.get_bound_arguments()==args:return area(node)
	return null

func _row_action_any(method: StringName) -> Control:
	for node: Node in book._scene.find_children("*","Node2D",true,false):
		if node.has_meta("source_button") and node.get_meta("source_button")._activation.get_method()==method:return area(node)
	return null

func _search(value: String) -> bool:
	if not await tap(_root_button("Nd_SearchBar/Btn_Search"),"authored search button"):return false
	if not ck(book.search_is_open(),"authored ItemBook keypad opens"):return false
	var dialog: Dictionary=book.search_presentation()
	ck(_total_z(dialog.scene)>_top_tab_z(),"the keypad is drawn over every tab")
	# The authored dark sheet lies on the list and takes the press.
	var sheet: Node2D=dialog.renderer.source_nodes.get(WINDOW.Search.ITEM_BOOK_KEYPAD_SHEET)
	var chosen: Array=book._selected_slot.duplicate()
	var below: Control=_row_action_any("_card_pressed")
	if ck(is_instance_valid(sheet) and sheet.is_visible_in_tree(),"the authored dark sheet covers the list") and is_instance_valid(below):
		var at: Vector2=below.get_global_transform_with_canvas()*(below.size*0.5)
		for pressed: bool in [true,false]:
			var touch:=InputEventScreenTouch.new()
			touch.index=7;touch.position=at;touch.pressed=pressed
			root.push_input(touch,true)
			await process_frame
		ck(book.search_is_open() and book._selected_slot==chosen,"a press on the sheet does not reach the list")
	var editor: LineEdit=dialog.editor
	if not await type_query(editor,value):return false
	if not await tap(area(dialog.renderer.source_nodes.get(5072)),"authored item book search submit"):return false
	return ck(not book.search_is_open() and book._query==value,"the actual keypad query filters the collection")
