extends "res://tests/original_item_book_controls_main_test.gd"

const ACQ=preload("res://scripts/acquisition523/item_acquisition523.gd")
const CRAFT_ITEM: int=5461
const CRAFT_RECIPE: String="patch523:1002"
const TRIAL_COIN: int=3242
const TRIAL_MAP: int=8371
const SOURCE_BUTTON: String="ItemInfo/ND_ItemSlot/Btn_ItemDrop"
const CRAFT_BUTTON: String="ItemInfo/ND_ItemSlot/Btn_Production"

func result_marker() -> String:return "ORIGINAL_ITEM_BOOK_SHORTCUTS_RESULT"

func exact(_archive: String) -> void:
	controller=h.original_main_ui_controller
	if not ck(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA and is_instance_valid(controller),
			"actual Main selected the pinned original definitions and UI"):return
	h.toggle_menu()
	await frames()
	var tile: Control=h.workspace.find_child("MenuTile_equipment_collections",true,false)
	if not ck(is_instance_valid(tile),"Main collection tile is present"):return
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames()
	if not await tap(tile,"open the collection from the actual menu"):return
	book=controller.feature_window("item_book")
	if not ck(book!=null and book.is_open(),"original ItemBook_All opens"):return
	if not await _unowned_and_no_recipe():return
	if not await _exact_craft():return
	if not await _same_name_ids():return
	await _trial_source()
	h._close_workspace()
	if "--production-progress" in OS.get_cmdline_user_args():
		await _progress_order()

func _unowned_and_no_recipe() -> bool:
	if not await _select("일반 벨트 모음",COLLECTION,CARD,ITEM):return false
	var before: Array=_ownership()
	if not ck(not book._detail.offer.get("ok",false) and _held_uid(ITEM).is_empty(),"the highlighted belt is unowned"):return false
	var craft: Control=_root_button(CRAFT_BUTTON)
	if not ck(is_instance_valid(craft) and craft.get_parent().current_state=="disabled","the native craft button is disabled without connected recipes"):return false
	if not await tap(craft,"tap the unavailable original crafting shortcut"):return false
	if not ck(not controller.acquisition_is_open() and not controller.production_window_is_open(),
			"a recipe-free item cannot navigate to production"):return false
	if not await tap(_root_button(SOURCE_BUTTON),"tap the native acquisition button on the unowned belt"):return false
	var popup: RefCounted=controller._acquisition_popup
	if not ck(controller.acquisition_is_open() and popup.last_result.get("mode")=="drop" and popup.last_result.get("item_class_id")==ITEM
			and popup.last_result.get("rows",0)>0 and not popup.data().drops.is_empty(),"normal acquisition shows the exact unowned belt's original monster rows"):return false
	if not await tap(_root_button(SOURCE_BUTTON),"dismiss the source overlay above the original collection"):
		return false
	return ck(not controller.acquisition_is_open() and book.is_open() and book._selected_slot==[COLLECTION,CARD]
		and int(book._detail.option.item_class_id)==ITEM and book._query=="일반 벨트 모음" and _ownership()==before,
		"dismissal preserves the selected slot and cannot activate the button underneath or change inventory")

func _exact_craft() -> bool:
	if not await _select("마족의 무기 연구 Ⅰ","36432","104112",CRAFT_ITEM):return false
	var links: Array[Dictionary]=ACQ.connected_crafts(CRAFT_ITEM,w.crafting.recipes,true)
	if not ck(links.any(func(link: Dictionary) -> bool:return link.recipe_id==CRAFT_RECIPE)
			and _held_uid(CRAFT_ITEM).is_empty(),"verified live recipe #1002 produces the unowned source item #5461"):return false
	var before: Array=_ownership()
	if not await tap(_root_button(SOURCE_BUTTON),"tap the normal acquisition entry for the craftable item"):return false
	var popup: RefCounted=controller._acquisition_popup
	var normal: Dictionary=ACQ.sources(CRAFT_ITEM,h.has_method("open_trial_dungeon"))
	if not ck(controller.acquisition_is_open() and popup.data()==normal,
			"acquisition keeps the normal original data, including drops and acquirements, for craftable items"):return false
	if not await tap(_root_button(SOURCE_BUTTON),"close acquisition over the collection selection"):return false
	if not ck(not controller.acquisition_is_open() and book._selected_slot==["36432","104112"],"closing source popup returns to the retained weapon selection"):return false
	if not await tap(_root_button(CRAFT_BUTTON),"tap the separate native production shortcut"):return false
	if not ck(controller.acquisition_is_open() and popup.last_result.get("mode")=="craft"
			and popup.data().get("item_class_id")==CRAFT_ITEM and popup.data().get("crafts")==links,
			"craft shortcut lists only exact recipes admitted by Production"):return false
	if not await tap(_root_button(CRAFT_BUTTON),"close recipe choices without selecting a recipe"):return false
	if not ck(not controller.acquisition_is_open() and book._selected_slot==["36432","104112"] and _ownership()==before,
			"closing choices retains the exact source selection, currency and durable save"):return false
	if not await tap(_root_button(CRAFT_BUTTON),"reopen the original recipe picker"):return false
	var action: Control=_recipe_button(popup._scene,CRAFT_RECIPE)
	if not await tap(action,"touch recipe #1002 in the original picker"):return false
	var production: RefCounted=controller.production_window()
	if not ck(production!=null and production.is_open() and production.selected()==CRAFT_RECIPE
			and popup.last_navigation.get("focused",false) and _ownership()==before,
			"existing exact navigation opens #1002 and does not execute or save a craft"):return false
	if "--production-progress" in OS.get_cmdline_user_args():
		await _production_progress(production)
	h._close_workspace()
	return true

func _same_name_ids() -> bool:
	const CID: String="29453"
	const SLOT: String="80123"
	const DEFAULT: int=8731
	const PEER: int=645
	if not ck(h.open_item_book(),"reopen the original collection"):return false
	if not await _select("티칼 사원 아이템 I",CID,SLOT,DEFAULT):return false
	var source: Object=w.item_book523.source
	if not ck(source.item_name(DEFAULT)==source.item_name(PEER) and ACQ.sources(DEFAULT).crafts_total>0
			and ACQ.sources(PEER).crafts_total==0,"the original same-name alternatives have different recipe evidence"):return false
	var before: Array=_ownership()
	if not await tap(_root_button(SOURCE_BUTTON),"tap sources on the default same-name alternative"):return false
	var popup: RefCounted=controller._acquisition_popup
	ck(controller.acquisition_is_open() and popup.data().get("item_class_id")==DEFAULT and int(popup.data().get("crafts_total",0))>0,
		"first alternative keeps its own original recipe evidence")
	if not await tap(_root_button(SOURCE_BUTTON),"dismiss the default alternative's sources"):return false
	if not ck(_ownership()==before,"browsing the default item did not write to the bag or save"):return false
	h._close_workspace()
	if not ck(grant(PEER,1,"same-label item book lookup"),"fixture supplies the genuine peer ItemClass before touching its slot"):return false
	var uid: String=_held_uid(PEER)
	if not ck(not uid.is_empty() and h.open_bag_item_collection(PEER,uid).get("handled",false),"bag entry focuses the exact physical peer in the collection"):return false
	book=controller.feature_window("item_book")
	if not await _select("티칼 사원 아이템 I",CID,SLOT,PEER):return false
	before=_ownership()
	if not await tap(_root_button(SOURCE_BUTTON),"touch acquisition for the second same-name ItemClass"):return false
	if not ck(controller.acquisition_is_open() and popup.data().get("item_class_id")==PEER and popup.data().get("crafts_total")==0,
			"peer ID never borrows recipe evidence from the identical name"):return false
	if not await tap(_root_button(SOURCE_BUTTON),"dismiss the peer acquisition overlay"):return false
	if not await tap(_root_button(CRAFT_BUTTON),"tap the peer's disabled craft button"):return false
	ck(not controller.acquisition_is_open() and _ownership()==before and int(book._detail.option.item_class_id)==PEER,
		"same-name peer remains selected and cannot borrow production or lose an item")
	h._close_workspace()
	return true

func _trial_source() -> void:
	var before: Array=_ownership()
	if not ck(h.open_item_acquisition523(TRIAL_COIN).get("handled",false),"shared source popup can show the exact transform currency"):return
	var coin: Dictionary=controller._acquisition_popup.data()
	var original: Dictionary=ACQ.sources(TRIAL_COIN)
	var trial_open: bool=h.has_method("open_trial_dungeon")
	if trial_open:
		ck(coin==original and coin.acquirements.any(func(row: Dictionary) -> bool:return row.get("row_id")==71),
			"the independent main still shows the authored trial acquisition text")
	else:
		ck(coin.retired_acquirements.any(func(row: Dictionary) -> bool:return row.get("row_id")==71)
			and coin.retired_drops.size()>0 and coin.acquirements.all(func(row: Dictionary) -> bool:return row.get("row_id")!=71)
			and coin.drops.all(func(row: Dictionary) -> bool:return row.location!="시련 던전")
			and coin.drop_rows_total>0 and original.drop_rows_total>coin.drop_rows_total,
			"the retired path keeps the raw coin evidence while the popup still lists other sources")
		ck(ACQ.sources(75234,false)==ACQ.sources(75234,true),"Orim evidence remains usable")
	controller.close_acquisition()
	if not ck(_ownership()==before,"browsing currency sources preserves gameplay state"):return
	if not ck(grant(TRIAL_MAP,1,"ordinary trial source lookup"),"the bag receives one genuine source map with trial drop evidence"):return
	var uid: String=_held_uid(TRIAL_MAP)
	if not ck(not uid.is_empty(),"the exact map has a physical source identity"):return
	var reference: String="%s@@@%s" % [str(w.item_instances[uid].name),uid]
	h.toggle_inventory()
	await frames()
	view=controller._inventory_view
	if not view._hits.has(reference):
		if view._native_capacity!=8 and not await resize_bag(8,"open the expanded original bag"):return
		if not await tap(native_button(Chrome.SEARCH_BUTTON),"authored bag search for the currency"):return
		var search: RefCounted=view._search
		var label: String=bag._display_item_name(bag._find_item_record(reference),reference)
		if not await type_query(search.input_control(),label):return
		if not await tap(area(search._renderer.source_nodes.get(5072)),"apply the bound coin search"):return
		if not await tap(area(search._renderer.source_nodes.get(2808)),"close the coin search"):return
	if not await select_reference(reference) or not await tap(view._detail_area,"original treasure map details"):return
	before=_ownership()
	if not await tap(popup_button(controller.item_tooltip(),"ToolTip_Button/ItemDrop_On/Button"),"open the treasure map's original acquisition popup"):return
	if not ck(controller.item_tooltip().drop_info_is_open() and controller.item_tooltip().drop_info.data.get("item_class_id")==TRIAL_MAP,
			"the actual bag-to-source gesture resolves the exact treasure map ID"):return
	var data: Dictionary=controller.item_tooltip().drop_info.data
	if trial_open:
		ck(data==ACQ.sources(TRIAL_MAP),"the independent main still recognizes the original trial spots")
	else:
		ck(data.retired_drops.size()>0 and data.drops.all(func(row: Dictionary) -> bool:return row.location!="시련 던전"),
			"the displayed map sources exclude retired trial spots and keep their original evidence")
	ck(_ownership()==before and bag.selected_item==reference,"source browsing leaves the bag, currency and save unchanged")

func _select(query: String,collection: String,card: String,id: int) -> bool:
	if not book._query.is_empty():
		if not await tap(_root_button("Nd_SearchBar/Btn_Reset_All"),"clear the previous original collection search"):return false
	if not await _search(query):return false
	if not await tap(_row_action("_card_pressed",[collection,card,false,id]),"touch the original collection item #%d" % id):return false
	return ck(book._selected_slot==[collection,card] and book._detail.option.get("item_class_id")==id,"native details select exact ItemClass #%d" % id)

func _held_uid(id: int) -> String:
	for uid: String in w.item_instances:
		if int(w.item_instances[uid].get("record",{}).get("source_item_class_id",0))==id:return uid
	return ""

func _ownership() -> Array:
	return [w.inventory.duplicate(true),w.item_instances.duplicate(true),w.gold,hash_file(),w.item_book523.export_state()]

func _recipe_button(scene: Node, id: String) -> Control:
	for node: Node in scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var button: Node=node.get_meta("source_button")
		var action: Callable=button._activation
		if button._input_available() and action.get_method()==&"_open_craft" and action.get_bound_arguments()==[id]:
			return area(node)
	return null

func _count_label(node: Node) -> String:
	if node==null or not node.is_visible_in_tree() or not node.has_meta("source_text"):return ""
	return str(node.get_meta("source_text").original_options.text)

func _production_progress(production: RefCounted) -> void:
	var runtime: RefCounted=w.item_book523
	var rows: Array=runtime.source.item_rows(CRAFT_ITEM)
	var original: Dictionary=runtime.export_state().duplicate(true)
	for marked: int in [0,1,rows.size()]:
		if marked>0:
			h._close_workspace()
			await frames()
			# Simulate already applied legacy registrations on re-entry. No
			# products are created or consumed by the navigation.
			for row: Dictionary in rows.slice(0,marked):
				runtime.state.legacy_links[str(row.id)]={}
				for slot: Dictionary in row.cards:
					if slot.items.any(func(item: Dictionary)->bool:return item.item_class_id==CRAFT_ITEM):
						runtime.state.legacy_links[str(row.id)][str(slot.id)]={"kind":"fixture"}
			runtime.state.revision+=1
			h.open_crafting(CRAFT_RECIPE)
			await frames()
		while production.filling():await process_frame
		var expected: int=rows.size()-marked
		var entry: Node=production._item_rows.get(production._item_ids.find(CRAFT_RECIPE))
		if not ck(entry!=null and entry.is_visible_in_tree(),"selected craft is mounted"):break
		var badge: Node=entry.find_child("Nd_Collection",true,false)
		var label: Node=badge.find_child("Label",true,false) if badge!=null else null
		ck(_count_label(label)==("(%d)"%expected if expected>0 else ""),"authored list count %d: "%expected+_count_label(label))
		var jump: Node=production._scene.find_child("Btn_Collection",true,false)
		if not ck(jump!=null,"original collection jump"):break
		var title: Node=jump.find_child("Normal",true,false).find_child("Label_Amount",true,false)
		ck(_count_label(title)=="(%d)"%expected,"unregistered collection count %d: "%expected+_count_label(title))
		var snapshot:=_ownership()
		if not await tap(area(jump),"navigate even when the last collection is registered"):break
		await frames()
		ck(book.is_open() and book._focus_item_class_id==CRAFT_ITEM and _ownership()==snapshot,"exact item focus and unchanged progress")
	h._close_workspace()
	runtime.import_state(original)
	await frames()

func _progress_order() -> void:
	# Give the normal belt its real physical slot. The first collection has
	# that item available and two or more empty slots; the other has only
	# one left but no matching item in the bag.
	var runtime: RefCounted=w.item_book523
	if not ck(SUPPLY.commit(w,[{"item_class_id":ITEM,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"isolated_fixture"}),"supply belt"):return
	var saved: Dictionary=runtime.export_state()
	var near: String=""
	var far: String=""
	for row: Dictionary in runtime.rows("Btn_All"):
		if row.complete or row.registered!=0 or row.required<2:continue
		if near.is_empty() and not WINDOW.registrable(row):
			near=row.id
			runtime.state.legacy_links[near]={}
			for card: Dictionary in row.cards.slice(1):runtime.state.legacy_links[near][card.id]={"kind":"fixture"}
		elif far.is_empty() and row.required>=3 and WINDOW.registrable(row):
			far=row.id
			for card: Dictionary in row.cards:
				if not card.possible:
					runtime.state.legacy_links[far]={card.id:{"kind":"fixture"}}
					break
			if not runtime.state.legacy_links.has(far):far=""
		if not near.is_empty() and not far.is_empty():break
	runtime.state.revision+=1
	if ck(not near.is_empty() and not far.is_empty(),"two original unfinished rows") and ck(h.open_item_book(),"re-enter full book"):
		await frames()
		var before:=_ownership()
		var ids: Array=book._shown.map(func(row: Dictionary):return row.id)
		ck(ids.find(far)>=0 and ids.find(far)<ids.find(near),"전체 keeps registration first")
		if await tap(_root_button("Btn_Sort"),"switch to 진행 중"):
			ids=book._shown.map(func(row: Dictionary):return row.id)
			ck(book.state==1 and ids.find(near)>=0 and ids.find(near)<ids.find(far),"fewest open slots before availability")
			ck(before==_ownership(),"progress filter spends nothing")
	h._close_workspace()
	runtime.import_state(saved)
	await frames()
