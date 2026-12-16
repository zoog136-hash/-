extends "res://tests/source_inventory_controls_main_test.gd"

const ONE := "qa_craft_lookup_iron"
const TWO := "qa_craft_lookup_leather"
const HELMET_ID := "patch523:13"
const HELMET := "해골 투구 (각인) · 원본#4891"
const IRON := "철 · 원본#379"
const STAFF_RECIPE := "patch523:1002"
const AURA_RECIPE := "patch523:38064"

var production: RefCounted

func result_marker() -> String:return "ORIGINAL_PRODUCTION_LOOKUP_RESULT"

func fallback() -> void:
	h.open_crafting()
	await frames()
	ck(h.workspace.is_visible_in_tree() and h.active_section=="crafting","an unconfigured game keeps its offline crafting route")

func exact(_archive: String) -> void:
	controller=h.original_main_ui_controller
	if not ck(is_instance_valid(controller),"pinned original UI is selected"):return
	if "--focus-reopen" in OS.get_cmdline_user_args():
		await _focus_reopen()
		return
	var actual_recipe: bool="--actual-recipes" in OS.get_cmdline_user_args()
	var heading: String="검증용 철제 투구"
	if not actual_recipe:
		w.crafting.recipes[ONE]={"name":heading,"category":"방어구","result":{"item":heading,"quantity":1},"materials":[{"item":"검증 철 조각","quantity":1}]}
		w.crafting.recipes[TWO]={"name":heading,"category":"방어구","result":{"item":heading,"quantity":1},"materials":[{"item":"검증 가죽 조각","quantity":1}]}
	h.toggle_menu()
	await frames()
	var tile: Control=h.workspace.find_child("MenuTile_crafting",true,false)
	if not ck(is_instance_valid(tile),"the full HUD menu contains the crafting entry"):return
	h.menu_scroll_view.ensure_control_visible(tile)
	await frames()
	if not await tap(tile,"actual crafting menu entry"):return
	if not ck(controller.production_window_is_open() and not h.workspace.visible,"the original Production window owns crafting"):return
	production=controller.production_window()
	if actual_recipe:
		for recipe_index: int in [18,19,13]:
			await _actual_recipe(recipe_index)
		h._close_workspace()
		return
	if "--alternatives" in OS.get_cmdline_user_args():
		await _actual_alternatives()
		h._close_workspace()
		return
	var before: String=hash_file()
	var items: Dictionary=w.inventory.duplicate()
	var gold: int=w.gold
	if not await tap(_button("Nd_TabMenu/Btn_Search_Off"),"original crafting search tab"):return
	ck(production.tab()=="search" and production._item_ids.is_empty(),"empty searches do not scan or display a recipe list")
	ck(not TREE.locate(production._scene,production.node_keys(),"Production_Tab_List/Nd_Production/Btn_Production").get("ok",false),"empty search does not mount the hidden product panel")
	if not await _search_for("검증 철 조각",false):return
	ck(production._item_ids==[ONE] and production.selected()==ONE,"material search chooses the matching recipe ID")
	ck(is_instance_valid(_button("Production_Tab_List/Nd_Production/Btn_Production")),"selecting a result mounts the original product panel")
	if not await tap(_button("Nd_SearchBar/Btn_Select/Btn_Material"),"original search kind chooser"):return
	if not await tap(_button("Nd_SearchBar/Nd_Popup_Select/Btn_Premium_Off"),"authored result search kind"):return
	if not await _search_for(heading,true):return
	ck(production._item_ids==[ONE,TWO],"result search keeps both distinct recipes for an identical item name")
	ck(w.inventory==items and w.gold==gold and before==hash_file(),"search routing never charges or saves")
	if not await tap(_row_action(TWO,"_toggle_favorite"),"original recipe star"):return
	ck(w.ui_preferences.get("craft_recipe_favorites",{})=={TWO:true},"only the second recipe ID is bookmarked")
	if not await tap(_button("Nd_TabMenu/Btn_Bookmark_Off"),"authored favorites tab"):return
	ck(production.tab()=="favorites" and production._item_ids==[TWO] and not h.workspace.visible,"favorites stay in the original recipe list")
	w.deferred_save.cancel()
	ck(w._save_game(true)==OK,"bookmarks ride the existing settings save")
	w._load_game(true)
	await frames()
	ck(w.ui_preferences.get("craft_recipe_favorites",{})=={TWO:true},"reload retains the exact favorite among equal output names")
	if not await tap(_row_action(TWO,"_toggle_favorite"),"enabled star removes this favorite"):return
	ck(production._item_ids.is_empty() and w.ui_preferences.get("craft_recipe_favorites",{}).is_empty(),"removing the last star empties the original favorites tab")
	ck(w.gold==gold,"saving optional display metadata does not change costs")
	root.size=Vector2i(960,432)
	await frames()
	if not await tap(_button("Nd_TabMenu/Btn_Search_Off"),"search tab remains reachable at compact size"):return
	if not await _search_for(heading,false):return
	h._close_workspace()

func _button(suffix: String) -> Control:
	var located: Dictionary=TREE.locate(production._scene,production.node_keys(),suffix)
	return area(located.player.source_nodes.get(located.offset)) if located.get("ok",false) else null

func _row_action(id: String, method: String) -> Control:
	var row: Node2D=production._item_rows.get(production._item_ids.find(id))
	if not is_instance_valid(row):return null
	for node: Node in row.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var button: Node=node.get_meta("source_button")
		var action: Callable=button._activation
		if action.is_valid() and action.get_method()==method and action.get_bound_arguments()==[id] and button._input_available() and button._input_area.is_visible_in_tree():return area(node)
	return null

func _search_for(query: String, enter: bool) -> bool:
	if not await tap(_button("Nd_SearchBar/Btn_Search"),"original production search keypad entry"):return false
	if not ck(production.search_is_open() and controller.crafting_search_is_open(),"the authored keypad is the active modal"):return false
	var modal: Dictionary=production.search_presentation()
	var editor: LineEdit=modal.editor
	editor.clear()
	var previous: Array=production._item_ids.duplicate()
	if not await type_query(editor,query):return false
	ck(production._item_ids==previous,"typing alone does not rebuild the recipe list")
	if enter:
		var key:=InputEventKey.new()
		key.pressed=true
		key.keycode=KEY_ENTER
		root.push_input(key,true)
		await frames()
	else:
		if not await tap(area(modal.renderer.source_nodes.get(5072)),"authored keypad search button"):return false
	return ck(not production.search_is_open() and production._query==query,"submitting returns to the original results list")

func _actual_recipe(recipe_index: int) -> void:
	var recipe_id: String="patch523:%d" % recipe_index
	var output_id: int={13:4891,18:5321,19:5311}[recipe_index]
	var recipe: Dictionary=w.crafting.recipes.get(recipe_id,{})
	if not ck(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA and not recipe.is_empty(),"the pinned archive is mounted before Main builds the helmet recipe"):return
	for id: int in [379,output_id]:
		var item: Dictionary=w._catalog_item_from_source_id("m523:item:%d" % id)
		if not ck(w.patch523_equipment.catalog_identity_matches(item,str(id)) and w.catalog_item_variant_count.get(item.get("name"),0)==1,
			"normal startup indexes original item once: "+str(id)):return
	var output: Dictionary=recipe.result
	if not ck(output.source_id==str(output_id) and w.patch523_equipment.ownership_key(output)==w._catalog_item_from_source_id("m523:item:%d" % output_id).get("name"),"the recipe has the exact original payout key"):return
	w.gold=10000
	w.inventory["철"]=20
	ck(not w._craft_quote(recipe_id,1).get("ok",false),"an unqualified legacy iron name cannot fund this exact recipe")
	w.inventory.erase("철")
	if not ck(_seed(379,20) and _stock(379)==20 and _stock(output_id)==0,"start with owned and receipted original iron, no helmet"):return
	var iron_uid: String=""
	for uid: String in w.item_instances:
		var entry: Dictionary=w.item_instances[uid]
		if int(entry.get("record",{}).get("source_item_class_id",0))==379:
			iron_uid=uid
			break
	if not ck(not iron_uid.is_empty() and STACK.proof(w,iron_uid).get("remaining")==20,"the iron has one verified physical stack"):return
	var iron_reference: String=IRON+"@@@"+iron_uid
	w._set_item_locked(iron_reference,true)
	ck(not w._craft_quote(recipe_id,1).get("ok",false),"the fixed slot refuses the same iron while locked")
	w._set_item_locked(iron_reference,false)
	w.deferred_save.cancel()
	if production.tab()!="search" and not await tap(_button("Nd_TabMenu/Btn_Search_Off"),"original crafting search tab"):return
	if production._search_kind=="material":
		if not await tap(_button("Nd_SearchBar/Btn_Select/Btn_Material"),"original search kind chooser"):return
		if not await tap(_button("Nd_SearchBar/Nd_Popup_Select/Btn_Premium_Off"),"original result search kind"):return
	if not await _search_for(str(output.item).get_slice(" · 원본#",0),true):return
	if not ck(production._item_ids.has(recipe_id),"the actual source recipe appears in the native search list"):return
	if production.selected()!=recipe_id and not await tap(_row_action(recipe_id,"_select"),"actual result row"):return
	if not ck(production.selected()==recipe_id and production.last_result.get("quote_ok",false),
		"original equipment is craftable: "+str(production.last_result.get("quote_reason",""))):return
	var original: String=hash_file()
	if not await _craft_confirm(false,true):return
	ck(w.gold==10000 and _stock(379)==20 and _stock(output_id)==0 and original==hash_file(),"cancel preserves the original stock and save")
	if not await _craft_confirm(true):return
	ck(w.gold==10000 and _stock(379)==20 and _stock(output_id)==0 and original==hash_file(),"blocked save preserves the original stock and save")
	if not await _craft_confirm(false):return
	if not ck(w.gold==0 and int(w.inventory.get(IRON,0))==0 and _stock(output_id)==1 and original!=hash_file(),"confirmation spends 20 original iron and 10,000 Adena for one original equipment item"):return
	var debit: Dictionary=w.consumable_service.export_state().get(STACK.USES,{}).get(iron_uid,{})
	ck(not w.item_instances.has(iron_uid) and debit.get("used_quantity")==20 and debit.get("remaining_quantity")==0,
		"the exact iron receipt is debited once and closed")
	if recipe_index!=13:return
	var helmet_uid: String=""
	for uid: String in w.item_instances:
		var entry: Dictionary=w.item_instances[uid]
		if int(entry.get("record",{}).get("source_item_class_id",0))==4891:
			helmet_uid=uid
			break
	if not ck(not helmet_uid.is_empty(),"crafted helmet has a physical UID and its original class"):return
	await _equip_crafted_helmet(helmet_uid)

func _equip_crafted_helmet(uid: String) -> void:
	h._close_workspace()
	h.toggle_inventory()
	await frames()
	if not ck(h.original_inventory_is_open(),"original bag owns the equipment interaction"):return
	view=controller._inventory_view
	var reference: String=HELMET+"@@@"+uid
	h.original_inventory_scroll_by(4096.0)
	for attempt: int in 6:
		var slot: Control=view._hits.get(reference,{}).get("control")
		if is_instance_valid(slot) and view._inside_scroll_view(slot.get_global_transform_with_canvas()*(slot.size*0.5)):break
		h.original_inventory_scroll_by(-164.0)
		await frames()
	bag.disarm_item_action()
	if not await select_reference(reference):return
	if not ck(bag.item_action_label(reference)=="장착","the crafted original item has its equip action"):return
	if not await tap(view._hits.get(reference,{}).get("control"),"equip the exact crafted original item"):return
	if not ck(w.equipped_items.get("helmet",{}).get("instance_id")==uid,"the crafted UID occupies the helmet slot"):return
	w.deferred_save.cancel()
	if not ck(w._save_game(true)==OK,"the equipped helmet is saved through the normal owner"):return
	w._load_game(true)
	await frames()
	ck(_stock(379)==0 and _stock(4891)==1 and w.gold==0 and w.item_instances.has(uid)
		and w.equipped_items.get("helmet",{}).get("instance_id")==uid,"reload restores the same equipped UID and exact debit")

func _seed(id: int, amount: int) -> bool:
	return SUPPLY.commit(w,[{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}],
		{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})

func _stock(id: int) -> int:
	var key: String=w._catalog_item_from_source_id("m523:item:%d" % id).get("name","")
	return int(w.inventory.get(key,0))

func _craft_confirm(block_save: bool, cancel: bool=false) -> bool:
	if not await tap(_button("Production_Tab_List/Nd_Production/Btn_Production"),"authored craft button"):return false
	var review: Control=h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(is_instance_valid(review) and review.get_script().resource_path=="res://scripts/ui/original_ui/source_main_awakening_review.gd","original recipe confirmation"):return false
	if cancel:return await tap(review.cancel_button,"cancel original craft confirmation")
	w.source_save_blocked=block_save
	for _page: int in review._pages.size():
		if not await tap(review.confirm_button,"authored craft confirmation"):break
	w.source_save_blocked=false
	return true

func _actual_alternatives() -> void:
	if not ck(SOURCE.identity().get("source_sha256")==SOURCE.SOURCE_SHA and w.crafting.recipes.has(STAFF_RECIPE),"authenticated sources were mounted before Main boot"):return
	for grant: Array in [[3672,8],[3732,400],[8321,3]]:
		if not ck(_seed(grant[0],grant[1]),"owned receipted original material #%d" % grant[0]):return
	w.gold=0
	if not await tap(_button("Nd_TabMenu/Btn_Search_Off"),"authored production search tab"):return
	if not await tap(_button("Nd_SearchBar/Btn_Select/Btn_Material"),"authored search target control"):return
	if not await tap(_button("Nd_SearchBar/Nd_Popup_Select/Btn_Premium_Off"),"authored recipe result search"):return
	if not await _search_for("마족의 지팡이",true):return
	if production.selected()!=STAFF_RECIPE and not await tap(_row_action(STAFF_RECIPE,"_select"),"original staff recipe row"):return
	var quote: Dictionary=w._craft_quote(STAFF_RECIPE,1)
	var material_rows: Array=production._material_rows(w,quote)
	ck(not quote.get("ok",false) and material_rows.any(func(r: Dictionary)->bool:return r.source_id=="8321" and r.available==3),
		"the owned alternative is selected and displayed while Adena blocks the craft")
	w.gold=1000000
	production.refresh()
	quote=w._craft_quote(STAFF_RECIPE,1)
	if not ck(quote.get("ok",false) and quote.get("material_rows",[]).any(func(r: Dictionary)->bool:return r.source_id=="8321"),
		"the original quote chooses the held alternate and both fixed receipted inputs"):return
	ck(not w._craft_quote(STAFF_RECIPE,2).get("ok",false),"the original random payout retains one attempt per confirmation")
	var previous: String=hash_file()
	if not await _craft_confirm(true):return
	ck(_stock(3672)==8 and _stock(3732)==400 and _stock(8321)==3 and _stock(5461)==0 and w.gold==1000000 and hash_file()==previous,
		"protected save rejects the real confirmation and preserves inputs, result and wallet")
	if not await _craft_confirm(false):return
	ck(_stock(3672)==4 and _stock(3732)==200 and _stock(8321)==2 and _stock(5461)==1 and w.gold==500000,"the original confirm spends each selected input once and creates one staff")
	if not ck(_seed(754,1),"default recipe book issued"):return
	var both: Dictionary=w._craft_quote(STAFF_RECIPE,1)
	# 사용자 지시 2026-12-07: 보유중인 재료 우선, 둘 다 보유면 원재료.
	ck(_uses_material(both,"754"),"the owned default takes priority when a substitute is also owned")
	var blocked: Dictionary=w._craft_quote(STAFF_RECIPE,2)
	ck(not blocked.get("ok",false) and str(blocked.get("reason","")).contains("1회씩") and production._material_rows(w,blocked).any(func(r: Dictionary) -> bool:return r.source_id=="8321"),"a non-material limit still blocks execution while the owned material covering the batch is shown")
	var slot_index: int=-1
	var choice_count: int=0
	for item: Dictionary in w.crafting.recipes[STAFF_RECIPE].material_slots:
		if item.candidates.size()>1 and item.candidates[0].source_id=="754":
			slot_index=int(item.slot_index)
			choice_count=item.candidates.size()
	if not ck(slot_index>=0,"located the original material choice slot"):return
	var locked: String=""
	for uid: String in w.item_instances:
		var item: Dictionary=w.item_instances[uid]
		if int(item.get("record",{}).get("source_item_class_id",0))==754:
			locked=str(item.name)+"@@@"+uid
			break
	if not ck(not locked.is_empty(),"located the exact default stack"):return
	w._set_item_locked(locked,true)
	ck(_uses_material(w._craft_quote(STAFF_RECIPE,1),"8321"),"a locked default falls back to the owned substitute")
	w._set_item_locked(locked,false)
	production.refresh()
	var before: String=hash_file()
	var materials: Array[Dictionary]=production._material_rows(w,w._craft_quote(STAFF_RECIPE,1))
	ck(materials.any(func(r: Dictionary) -> bool:return r.source_id=="754" and r.required==1 and r.available>=r.required),"the original material cell shows the default allocated to this craft")
	for index: int in range(choice_count):
		if not await tap(_replace_button(str(slot_index)),"original material replacement button"):return
		if index==0:ck(_uses_material(w._craft_quote(STAFF_RECIPE,1),"8321"),"the owned substitute can be chosen from the original cell")
		if index==1 and choice_count>2:ck(not w._craft_quote(STAFF_RECIPE,1).get("ok",false),"an explicitly selected absent option stays selected without spending another item")
	ck(_uses_material(w._craft_quote(STAFF_RECIPE,1),"754"),"an explicit original default selection survives the automatic preference")
	if not await _craft_confirm(false,true):return
	ck(_stock(8321)==2 and _stock(754)==1 and _stock(5461)==1 and w.gold==500000 and hash_file()==before,"cancelling the manual selection's confirmation spends nothing")
	if not await tap(_replace_button(str(slot_index)),"cycle back to the original substitute"):return
	ck(_uses_material(w._craft_quote(STAFF_RECIPE,1),"8321"),"the substitute can be selected again from the same original cell")
	# Begin the confirmation case with no manual override, as on first open.
	w.patch523_material_choices.erase(STAFF_RECIPE)
	production.refresh()
	if not await _craft_confirm(false):return
	w._load_game(true)
	ck(_stock(8321)==2 and _stock(754)==0 and _stock(5461)==2 and _stock(3672)==0 and not w._craft_quote(STAFF_RECIPE,1).get("ok",false),
		"reload retains the default and both exact results; depleted required stock disables another craft")
	# The reported fragment recipe accepts the original unengraved aura book.
	# The identically named engraved book is outside this authored slot.
	ck(_seed(5831,1) and not w._craft_quote(AURA_RECIPE,1).get("ok",false),"an unlisted engraved item is not treated as the same recipe input")
	ck(_seed(1581,2) and w._craft_quote(AURA_RECIPE,2).get("ok",false) and not w._craft_quote(AURA_RECIPE,3).get("ok",false),
		"the original guaranteed fragment uses exact aura stock for the whole batch and refuses a larger request")

func _uses_material(quote: Dictionary, item_id: String) -> bool:
	return quote.get("ok",false) and quote.get("material_rows",[]).any(func(row: Dictionary) -> bool:return row.source_id==item_id)

func _replace_button(slot: String) -> Control:
	for node: Node in production._scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var owner: Node=node.get_meta("source_button")
		var action: Callable=owner._activation
		if action.get_method()==&"_replace" and action.get_bound_arguments()==[slot] and owner._input_available():return area(node)
	return null

## --focus-reopen with the installed 523 pack. Supply exact recipe links to
## the original source popup, then use the actual touch areas for navigation.
func _focus_reopen() -> void:
	var before:=hash_file()
	var bag: Dictionary=w.inventory.duplicate(true)
	var coins: int=w.gold
	for recipe_index: int in [13,18,19,13]:
		var id: String="patch523:%d" % recipe_index
		var recipe: Dictionary=w.crafting.recipes.get(id,{})
		if not ck(not recipe.is_empty(),"installed recipe "+id):return
		var product: Dictionary=recipe.result
		var links: Array[Dictionary]=[{"recipe_id":id,"craft_id":recipe_index}]
		var opened: Dictionary=h.open_item_acquisition523(int(product.source_id),str(product.item),"",links)
		if not ck(opened.get("handled",false) and controller.acquisition_is_open(),"source popup "+id):return
		await frames()
		var row: Control
		var popup: Node=controller._acquisition_popup._scene
		for node: Node in popup.find_children("*","Node2D",true,false):
			if not node.has_meta("source_button"):continue
			var button: Node=node.get_meta("source_button")
			var action: Callable=button._activation
			if action.get_method()==&"_open_craft" and action.get_bound_arguments()==[id] and button._input_available():
				row=area(node)
				break
		if not await tap(row,"source recipe row "+id):return
		production=controller.production_window()
		if not ck(not controller.acquisition_is_open() and controller.production_window_is_open() and production.selected()==id and production.count()==1,"correct target "+id):return
		if not await tap(_button("Nd_TopMenu/Btn_Close"),"close production"):return
		if not ck(not controller.production_window_is_open() and not h.workspace.visible,"closed before next acquisition"):return
		ck(w.inventory==bag and w.gold==coins and hash_file()==before,"read-only focus and reopen")
