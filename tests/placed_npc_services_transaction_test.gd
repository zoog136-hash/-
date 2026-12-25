extends "res://tests/item_sell_touch_main_test.gd"
## Starts the unchanged release map at the normal Giran spawn and never creates
## or moves an NPC. The player is put beside each of them before the touch.
const TOWN = preload("res://scripts/npc/source523_town_npcs.gd")
const BUYER := "m523npc:108"
const KEEPER := "m523npc:144"
const BOOTS := 230
var ui: Node

func _enter_world() -> bool:
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.save_timer=-100000
	if not check(QA.enter_game(world,"기사"),"ordinary character entry"):return false
	await QA.wait_for_aden_source(self,world)
	await frames(12)
	ui=world.hud.original_main_ui_controller
	return check(world.current523_aden_source_active() and is_instance_valid(ui),"original Land 4 and UI49 open in normal Main")

func _tap_service(npc_id: String, by_name: bool) -> bool:
	var record: Dictionary=TOWN.record(world,npc_id)
	if not check(not record.is_empty() and record.placement_policy==TOWN.PLACEMENT,"the original spawn is present: "+npc_id):return false
	var bodies: Node=world._current523_aden_play_controller._town_npc_bodies
	for frame: int in range(240):
		if bodies.bodies.has(npc_id):break
		await process_frame
	var beside: Dictionary=world.field_map.nearest_clear_point(COORD.array_vector(record.position)+Vector2(160,60),6)
	if not check(beside.get("ok",false),"a clear place beside "+str(record.name)):return false
	world.player.global_position=beside.position
	await frames(24)
	var holder: Node2D=bodies.bodies.get(npc_id)
	if not check(is_instance_valid(holder),"the original NPC is drawn: "+str(record.name)):return false
	var label: Label=holder.get_child(1) as Label
	var feet: Vector2=COORD.array_vector(record.position)
	var point: Vector2=center(label) if by_name else COORD.world_to_screen(root,feet+Vector2(0,-28))
	if not check(root.get_visible_rect().has_point(point) and not world.hud.blocks_world_input(point),"the name or body is exposed at "+str(point)):return false
	var before: float=world.player.global_position.distance_to(feet)
	var on_terrain: bool=not world.find_world_path(world.player.global_position,COORD.screen_to_world(root,point)).is_empty()
	await tap(point)
	for frame: int in range(240):
		if ui.storage_window_is_open() or (ui._store_window!=null and ui._store_window.is_open()):break
		if world.town_npc_visit.is_empty() and world.player.click_path.is_empty():break
		await process_frame
	var opened: bool=ui.storage_window_is_open() if by_name else ui._store_window!=null and ui._store_window.is_open() and ui._store_window._npc_id==npc_id
	var receipt: Dictionary={"name":record.name,"id":npc_id,"source_position":record.source_position,
		"clicked_name":by_name,"raw_tap_path":on_terrain,"start_distance":before,
		"end_distance":world.player.global_position.distance_to(feet),"opened":opened}
	print("PLACED_SERVICE_TAP ",JSON.stringify(receipt))
	check(opened and TOWN.nearby(world,record),"one exposed touch opens the correct service inside interaction range")
	return opened

func _stock() -> Dictionary:
	var issued: bool=SUPPLY.commit(world,[{"item_class_id":POTION,"amount":4,"bless_raw":1,"enchant":0},
		{"item_class_id":BOOTS,"amount":2,"bless_raw":1,"enchant":0}],{"kind":"warehouse_ui_test"})
	if not check(issued,"supply authentic potion stack and two same-name +0 equipment instances in this profile"):return {}
	var result: Dictionary={}
	for id: String in world.item_instances:
		var entry: Dictionary=world.item_instances[id]
		var kind: int=int(entry.get("record",{}).get("source_item_class_id",0))
		if kind in [POTION,BOOTS]:
			if not result.has(kind):result[kind]={"name":entry.name,"ids":[]}
			result[kind].ids.append(id)
	return result

func _sell_exact(stock: Dictionary) -> bool:
	if not await _tap_service(BUYER,false):return false
	var window: RefCounted=ui._store_window
	check(window.sells() and window.goods().is_empty(),"original buyback shows the player's bag and has no sale stock of its own")
	var potion: Dictionary=stock[POTION]
	var name: String=potion.name
	var id: String=potion.ids[0]
	var quote: Dictionary=world.source_shop.sale_quote(name,2,id)
	if not check(quote.get("ok",false) and quote.get("buy_row")==9801,"original BuyList prices the exact potion stack"):return false
	var before: int=_count(name)
	var gold: int=world.gold
	var stack_before: int=int(STACK.proof(world,id).get("remaining",0))
	if not await _hit(await _bag_slot(window,_bag_index(window,name,id)),"authored sale slot for the exact potion"):return false
	var calc: RefCounted=window.calculator
	if not check(calc.is_open(),"the original sale quantity panel opens"):return false
	if not await _hit(_calc_button(calc,"Nd_Keypad/Btn_No_2"),"quantity two in the sale keypad"):return false
	var confirm: Control=_calc_button(calc,"Btn_Select")
	var confirm_at: Vector2=center(confirm)
	if not await _hit(confirm,"sale confirmation"):return false
	await tap(confirm_at)
	await SALE_REVIEW.confirm_sale(self,world.hud)
	var sold: Dictionary=window.last_sale
	check(not calc.is_open() and sold.get("ok",false) and world.gold==gold+int(quote.payment) and _count(name)==before-2
		and STACK.proof(world,id).get("remaining")==stack_before-2,"the exact receipt pays the verified price once, even with a repeated tap")
	var boots: Dictionary=stock[BOOTS]
	var locked: String=boots.ids[0]
	var selected: String=boots.ids[1]
	world._set_item_locked(str(boots.name)+"@@@"+locked,true)
	var no_sale: Dictionary=await _sell(window,boots.name,locked,1)
	check(str(no_sale.get("result","")).contains("잠긴") and world.item_instances.has(locked),"locked equipment remains in its own slot")
	quote=world.source_shop.sale_quote(boots.name,1,selected)
	var one: Dictionary=await _sell(window,boots.name,selected,1)
	check(quote.get("ok",false) and one.get("paid")==quote.payment and world.item_instances.has(locked)
		and not world.item_instances.has(selected),"equipment sale removes only the chosen physical ID")
	check(await _hit(_button_for(window._scene,"_close_requested",[]),"original shop close"),"shop closes on its authored button")
	print("PLACED_SERVICE_SALE ",JSON.stringify({"potion":sold,"locked":no_sale,"equipment":one}))
	return true

func _transfer_exact(stock: Dictionary) -> bool:
	if not await _tap_service(KEEPER,true):return false
	var window: RefCounted=ui._storage_window
	var item: String=stock[POTION].name
	var id: String=stock[POTION].ids[0]
	var before: int=_count(item)
	var held: int=int(world.warehouse.stacks.get(item,0))
	var owned: String=item+"@@@"+id
	if not await _hit(_slot(window,"bag",owned),"the physical potion in the original 소지품 grid"):return false
	if not await _answer(ui,"deposit",2,true):return false
	check(_count(item)==before and int(world.warehouse.stacks.get(item,0))==held,"cancelling the original review never transfers stock")
	if not await _hit(_slot(window,"bag",owned),"the same selected potion after cancel"):return false
	if not await _answer(ui,"deposit",2):return false
	var stored: Array=window.rows("store").filter(func(row: Dictionary)->bool:return row.name==item and not str(row.instance_id).is_empty())
	if not check(stored.size()==1 and stored[0].count==2 and _count(item)==before-2
			and int(world.warehouse.stacks.get(item,0))==held+2,"two exact physical units appear in the authored 창고 grid"):return false
	if not await _hit(_slot(window,"store",STORAGE.reference_of(stored[0])),"the same receipt in the original 창고 grid"):return false
	if not await _answer(ui,"withdraw",1):return false
	check(_count(item)==before-1 and int(world.warehouse.stacks.get(item,0))==held+1,"withdrawal moves exactly one unit to the bag")
	check(await _hit(_button_for(window._scene,"_close_requested",[]),"original warehouse close"),"warehouse closes on its authored button")
	print("PLACED_SERVICE_WAREHOUSE ",JSON.stringify({"item":item,"bag":[before,_count(item)],"warehouse":[held,int(world.warehouse.stacks.get(item,0))]}))
	return true

func _refuse_save(stock: Dictionary) -> void:
	if not await _tap_service(BUYER,false):return
	var item: String=stock[POTION].name
	# The withdrawal can merge the bag portions into a new physical stack.
	var id: String=""
	for row: Dictionary in ui._store_window.bag_rows():
		if row.name==item and row.get("native_stack",false):
			id=str(row.instance_id)
			break
	if not check(not id.is_empty(),"the post-withdrawal receipt is shown in the sale grid"):return
	var original: Array=[world.gold,_count(item),FileAccess.get_sha256(world.save_path())]
	world.source_save_blocked=true
	var attempt: Dictionary=await _sell(ui._store_window,item,id,1)
	world.source_save_blocked=false
	check(attempt.has("last_sale") and not attempt.last_sale.get("ok",false) and not world.source_shop.save_blocked
		and [world.gold,_count(item),FileAccess.get_sha256(world.save_path())]==original,
		"a refused write preserves the item, Adena and disk bytes and leaves the shop open")
	print("PLACED_SERVICE_SALE_REFUSED ",JSON.stringify(attempt))

func run() -> void:
	if OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():
		print("PLACED_NPC_SERVICES_RESULT ",JSON.stringify(preload("res://tests/pack_presence.gd").skipped({"checks":checks,"failures":failures},false,"the original Giran shop and warehouse keepers on actual Main")))
		quit(0)
		return
	if not check(not FileAccess.file_exists("user://twilight_v20_save.json"),"a disposable profile"):quit(1);return
	root.size=Vector2i(2408,1080)
	Engine.max_fps=60
	if await _enter_world():
		var stock: Dictionary=_stock()
		if check(stock.has(POTION) and stock.has(BOOTS) and stock[BOOTS].ids.size()==2,"the isolated bag holds the exact test IDs"):
			var sales: bool=await _sell_exact(stock)
			var moved: bool=await _transfer_exact(stock) if sales else false
			if moved:
				var item: String=stock[POTION].name
				var expected: Array=[world.gold,_count(item),int(world.warehouse.stacks.get(item,0))]
				await _refuse_save(stock)
				world.queue_free()
				await frames()
				if await _enter_world():
					check([world.gold,_count(item),int(world.warehouse.stacks.get(item,0))]==expected
						and world.item_instances.has(stock[BOOTS].ids[0]) and not world.item_instances.has(stock[BOOTS].ids[1])
						and not world.source_shop.save_blocked,
						"the same character reloads exact Adena, bag, warehouse and equipment identities")
	world.queue_free()
	await frames()
	print("PLACED_NPC_SERVICES_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
