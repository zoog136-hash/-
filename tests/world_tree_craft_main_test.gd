extends "res://tests/original_production_lookup_main_test.gd"
const TOP_MENU = preload("res://scripts/ui/original_ui/source_main_menu_bindings.gd")
const LINKS = preload("res://scripts/acquisition523/item_acquisition523.gd")
const TICKET = 361032
const RECIPES = [251312,251322]

func result_marker() -> String:return "WORLD_TREE_CRAFT_RESULT"
func pack_part_ran(source: String) -> bool:return not source.is_empty()
func pack_part() -> String:return "original ticket detail to verified 523 production and reload"

func fallback() -> void:
	var policy: Script=preload("res://scripts/shop/market_removal_policy523.gd")
	ck(not policy.exempt(361052) and not policy.exempt(361142),"no exemption without the sold ticket")
	ck(not OS.get_cmdline_user_args().has("--require-ticket-ui"),"ticket audit needs original tables and UI")
	ck(LINKS.connected_crafts(TICKET,{}).is_empty(),"no fabricated recipes without mounted definitions")

func exact(_archive: String) -> void:
	for i in 120:
		if h.original_main_ui_controller!=null and w.loading_readiness().get("ready",false):break
		await process_frame
	controller=h.original_main_ui_controller
	if not ck(is_instance_valid(controller),"original Main HUD"):return
	w.level=90
	w.gold=100000000
	w._clear_monsters()
	w._clear_drops()
	var policy: Script=preload("res://scripts/shop/market_removal_policy523.gd")
	var runtime: Script=preload("res://scripts/loot/retired_runtime_items523.gd")
	for box: int in [361052,361142]:
		var choices: Array=policy._direct_contents(box)
		ck(choices.size()==(12 if box==361052 else 3),"original direct choice count")
		for option: int in choices:
			ck(not policy.box_row_removed(option) and not runtime.item(option),"deliverable original ticket choice "+str(option))
	var links:=LINKS.connected_crafts(TICKET,w.crafting.recipes,true)
	var expected: Array=[]
	for id: int in RECIPES:
		expected.append("patch523:%d"%id)
	# The popup also lists the recipe producing this ticket. Check both
	# directions against the actual rows before touching either spending row.
	var found: Array=[]
	var supplies: Array=[]
	for link: Dictionary in links:
		var original: Dictionary=w.patch523_equipment.recipe_evidence(int(link.craft_id))
		var spends: bool=original.inputs.any(func(v: Dictionary)->bool:return v.ItemClassID==TICKET)
		var gives: bool=original.outputs.any(func(v: Dictionary)->bool:return v.ItemClassID==TICKET)
		if not ck(spends!=gives,"unambiguous ticket direction "+str(link.recipe_id)):return
		if spends:found.append(link.recipe_id)
		else:supplies.append(link.recipe_id)
	if not ck(supplies==["patch523:262174"],"retain original ticket acquisition route "+str(supplies)):return
	found.sort()
	expected.sort()
	if not ck(found==expected,"only exact admitted original recipes on this profile"):return
	if not ck(_seed(TICKET,expected.size()) and _stock(TICKET)==expected.size(),"original physical tickets issued"):return
	for recipe: String in expected:
		await _one_craft(recipe)
		if not failures.is_empty():return
	ck(_stock(TICKET)==0,"exhausted the exact ticket stack")

func _real_button(scene: Node, method: String, bindings: Array) -> Control:
	for node: Node in scene.find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var button: Node=node.get_meta("source_button")
		var action: Callable=button._activation
		if action.is_valid() and action.get_method()==method and action.get_bound_arguments()==bindings and button._input_available() and button._input_area.is_visible_in_tree():return area(node)
	return null

func _one_craft(id: String) -> void:
	var recipe: Dictionary=w.crafting.recipes[id]
	var output: int=int(recipe.result.source_id)
	var original: Dictionary=w.patch523_equipment.recipe_evidence(int(recipe.source_craft_id))
	if not ck(original.inputs.size()==1 and original.outputs.size()==1 and original.views.size()==1,"one authored contract"):return
	var input: Dictionary=original.inputs[0]
	var product: Dictionary=original.outputs[0]
	if not ck(input.ItemClassID==TICKET and input.Amount==1 and product.ItemClassID==output and product.Amount==1 and product.Probability==1000000 and original.views[0].ServerLimitSetID==732,"KR1 ticket and payout"):return
	if not ck(output=={251312:361052,251322:361142}[int(recipe.source_craft_id)],"unchanged recipe/output correspondence"):return
	var stock:=_stock(TICKET)
	var outcome:=_stock(output)
	var cost: int=preload("res://scripts/crafting/patch523_rules.gd").recipe_cost(recipe,1)
	var before_gold: int=w.gold
	var path: String=w.save_path()
	var held: String=""
	for uid: String in w.item_instances:
		if int(w.item_instances[uid].get("record",{}).get("source_item_class_id",0))==TICKET:
			held=w.item_instances[uid].name+"@@@"+uid
			break
	if not ck(not held.is_empty(),"ticket receipt, not its supply box"):return
	w._set_item_locked(held,true)
	ck(not w._craft_quote(id,1).get("ok",false),"a locked ticket cannot pay")
	w._set_item_locked(held,false)
	w.deferred_save.cancel()
	w._update_hud()
	h.refresh_inventory(w.inventory)
	await frames()
	if not h.original_inventory_is_open():
		if not await tap(area(controller._menu_scene.source_nodes.get(TOP_MENU.INVENTORY)),"HUD inventory"):return
		await frames()
	if not ck(h.original_inventory_is_open(),"inventory opened"):return
	view=controller._inventory_view
	h.original_inventory_scroll_by(4096.0)
	for attempt: int in 6:
		var slot: Control=view._hits.get(held,{}).get("control")
		if is_instance_valid(slot) and view._inside_scroll_view(slot.get_global_transform_with_canvas()*(slot.size*0.5)):break
		h.original_inventory_scroll_by(-164.0)
		await frames()
	h.pointer_transfer.reset_tap_history()
	bag.disarm_item_action()
	if not await select_reference(held) or not await tap(view._detail_area,"ticket details"):return
	if not ck(controller.item_tooltip_is_open(),"ticket tooltip"):return
	if not await tap(popup_button(controller.item_tooltip(),"BasicInfo/Button"),"native crafting entry"):return
	await frames()
	if not ck(controller.acquisition_is_open(),"recipe list from this ingredient"):return
	var popup: RefCounted=controller._acquisition_popup
	if not await tap(_real_button(popup._scene,"_open_craft",[id]),"matching result in the native recipe list"):return
	await frames()
	if not ck(controller.production_window_is_open(),"craft UI"):return
	production=controller.production_window()
	# The player's open brings its lists over the next frames.
	while production.filling():await process_frame
	if not ck(production.selected()==id and production.last_result.get("quote_ok",false),"original recipe and payable stock: "+str(production.last_result.get("quote_reason",""))):return
	var checkpoint:=hash_file()
	if not await _craft_confirm(false,true):return
	ck(_stock(TICKET)==stock and _stock(output)==outcome and w.gold==before_gold and hash_file()==checkpoint,"cancel preserves inventory and save")
	if not await _craft_confirm(true):return
	ck(_stock(TICKET)==stock and _stock(output)==outcome and w.gold==before_gold and hash_file()==checkpoint,"refused save preserves inventory")
	if not await _craft_confirm(false):return
	ck(_stock(TICKET)==stock-1 and _stock(output)==outcome+1 and w.gold==before_gold-cost and hash_file()!=checkpoint,"one ticket for one selection box")
	for frame in 600:
		if not production.progress_active():break
		await create_timer(0.02).timeout
	if not ck(controller.feature_window_is_open("craft_result"),"original result appears"):return
	var result: RefCounted=controller.feature_window("craft_result")
	if not await tap(_real_button(result._scene,"_close_requested",[]),"accept result"):return
	await preload("res://tests/support/touch_calm.gd").wait(self)
	if not await tap(_button("Nd_TopMenu/Btn_Close"),"return from production"):return
	w._load_game(true)
	await frames()
	ck(w.save_path()==path and _stock(TICKET)==stock-1 and _stock(output)==outcome+1 and w.gold==before_gold-cost,"reload uses the exact same stock")
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"craft.ticket_trade","recipe":id,"output":output,"spent":stock-_stock(TICKET),"given":_stock(output)-outcome,"failures":failures.size()}))
