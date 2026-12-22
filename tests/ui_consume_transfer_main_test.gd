extends "res://tests/bag_box_quantity_main_test.gd"
## Installed UI52 + disposable profile. No changes to startup producer inputs.
const Review=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
var h:Node
func run()->void:
	if preload("res://tests/pack_presence.gd").absent(self,"UI_CONSUME_RESULT","original bag, candle and blessing windows"):return
	if OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json"):
		quit(2)
		return
	var logger:=ScriptErrors.new()
	OS.add_logger(logger)
	root.size=Vector2i(2048,919)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer=-100000
	if ck(QA.enter_game(world),"Main"):
		h=world.hud
		for i in 120:
			if _controller()!=null and world.loading_readiness().get("ready",false):break
			await process_frame
		world.player.set_physics_process(false)
		world.field_population.set_process(false)
		world._clear_monsters()
		await QA.wait_for_aden_source(self,world)
		ck(await transfers(),"quantity finished")
		h._close_workspace()
		await process_frame
		ck(await candle(),"bag candle finished")
		h._close_workspace()
		await process_frame
		ck(await blessing(),"protection finished")
		h._close_workspace()
		await process_frame
	world.queue_free()
	await process_frame
	OS.remove_logger(logger)
	for err in logger.errors:ck(false,err)
	print("UI_CONSUME_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func modal():
	return h.get_node_or_null("Root/TwilightConfirmation")

func answer(yes:bool)->bool:
	await process_frame
	var b=modal()
	if not ck(b is Review and b._scene.source_member=="UI/CommonUi/Common_MessageBox.csb","checked 523 message"):return false
	if not yes:tap(point(b.cancel_button))
	else:
		for page in b._pages.size():
			tap(point(b.confirm_button))
			await process_frame
	await process_frame
	return ck(modal()==null,"dismissed")

func candle()->bool:
	var id=186024
	var owner=world.half_elixir
	if not ck(owner.link_bundled().get("ok",false),"original half elixir"):return false
	var context: String=""
	for pair: String in owner.source.pairs:
		if owner.source.enabled("HalfElixirInitialize",pair):context=pair;break
	if not ck(not context.is_empty() and owner.execute(owner.request("context",context)).get("ok",false),"select reset context"):return false
	var can_invest: Dictionary=owner.source.profile(context)
	var allocation: String=""
	var cost: int=0
	for code: String in can_invest:
		var price: int=int(can_invest[code].raw.Cost)
		if price>0 and price<=owner.capacity(owner.state,owner.source) and price<=owner.source.cap(code,0):allocation=code;cost=price;break
	if not ck(not allocation.is_empty(),"real allocation"):return false
	var funded: Dictionary=owner.state.duplicate(true)
	funded.points=cost
	owner.accept(funded)
	if not ck(owner.execute(owner.request("invest",allocation)).get("ok",false),"invest points"):return false
	if not _issue(id,1):return false
	var disk=_save_hash()
	var before=owner.state.duplicate(true)
	if not await open_bag_button():return false
	await _bag_action(id)
	if not await answer(false):return false
	ck(_save_hash()==disk and owner.state==before and _proof(id).remaining==1,"cancel keeps item and investment")
	await _bag_action(id)
	if not await answer(true):return false
	ck(owner.state.allocations.is_empty() and _proof(id).is_empty(),"only selected candle used")
	if h.original_inventory_is_open():h.toggle_inventory()
	reload_inventory()
	return ck(owner.state.allocations.is_empty() and _proof(id).is_empty(),"candle reloaded")

func blessing()->bool:
	world.level=85
	var rt=world.protection523
	var rows=rt.records_for(200723)
	if not ck(rows.size()==1,"actual protection"):return false
	var item=str(rows[0].name)
	world.inventory[item]=1
	world.inventory["명예 코인"]=100
	if not ck(rt.quote_use(item).get("ok",false),"protection usable"):return false
	if not ck(world._save_game(true)==OK,"save before protection"):return false
	var disk=_save_hash()
	# The dedicated protection menu is intentionally retired. Verify the
	# pre-existing owner request directly without enabling an inventory use.
	for yes in [false,true]:
		world._request_protection523_use(item)
		if not await answer(yes):return false
		if not yes:ck(_save_hash()==disk and world.inventory["명예 코인"]==100,"cancel honors")
	if h.original_inventory_is_open():h.toggle_inventory()
	reload_inventory()
	return ck(world.inventory.get(item,0)==1 and world.inventory.get("명예 코인")==90,"only coins consumed")

func transfers()->bool:
	var ui=_controller()
	# The optional panel sells plain legacy quantities. Retain the original
	# receipt stock and add a loose stack of the very same catalog item.
	var loose=""
	for name_value:String in world.inventory:
		if int(world._find_catalog_item_record(name_value).get("source_item_class_id",0))==385:
			loose=name_value
			break
	if not ck(not loose.is_empty(),"mana potion defined"):return false
	world.inventory[loose]+=3
	if not ck(world._save_game(true)==OK,"plain stock saved"):return false
	for sell in [true,false]:
		h._open_window("sell" if sell else "warehouse","이동","")
		var view=preload("res://scripts/ui/renewal_sell.gd").new() if sell else preload("res://scripts/ui/renewal_warehouse.gd").new()
		h.workspace.mount(view)
		h.transaction_view=view
		view.configure(h)
		await process_frame
		var item=""
		for index in view.entries.size():
			var row=view.entries[index]
			if sell and str(row.name)!=loose:continue
			if row.count<2 or not str(row.get("instance_id","")).is_empty():continue
			view.listing.select(index)
			view.listing.item_selected.emit(index)
			if view.action.disabled:continue
			item=row.name
			break
		if not ck(not item.is_empty(),"transferable stack "+str(sell)):return false
		var disk=_save_hash()
		var bag=world.inventory.duplicate(true)
		if sell:ck(int(view.quantity.max_value)==3,"only loose units offered")
		view.request_drop(item)
		await process_frame
		var pop=ui.drop_confirm_popup()
		if not ck(is_instance_valid(pop) and pop.is_open() and pop.last_result.member==POPUP.KEYPAD,"calculator"):return false
		await key(pop,"Btn_Cancel")
		ck(not pop.is_open() and world.inventory==bag and disk==_save_hash(),"keypad cancel")
		view.request_drop(item)
		await process_frame
		await key(pop,"Btn_No_2")
		ck(pop.count()==2,"selected 2")
		await key(pop,"Btn_Select")
		if sell:
			if not await answer(false):return false
		else:
			if not ck(pop.stage=="confirm" and pop.last_result.member==POPUP.BOX,"warehouse review"):return false
			await key(pop,"Btn_Cancel")
		ck(not pop.is_open() and world.inventory==bag and disk==_save_hash(),"cancel from review")
		var funds=world.gold
		var quote=world.inventory_automation.sale_quote(item,2,"",world.inventory,world.item_instances,int(funds),false)
		view.request_drop(item)
		await process_frame
		await key(pop,"Btn_No_2")
		await key(pop,"Btn_Select")
		if sell:
			if not await answer(true):return false
		else:await key(pop,"Btn_Yes")
		await process_frame
		ck(int(world.inventory.get(item,0))==int(bag[item])-2,"two removed")
		if sell:ck(world.gold==funds+int(quote.payment),"sale paid exactly")
		else:ck(world.warehouse.stacks.get(item,0)==2,"stored two")
		h._close_workspace()
		await process_frame
		reload_inventory()
		ck(int(world.inventory.get(item,0))==int(bag[item])-2,"quantity survives reload")
	return true
