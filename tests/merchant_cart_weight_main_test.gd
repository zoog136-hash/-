extends "res://tests/store_sell523_test.gd"
## New disposable Main on the same isolated profile for the second boot.
const SHOP=preload("res://scripts/shop/source523_shop_runtime.gd")
const ENTRY=preload("res://tests/qa_class_selection.gd")
const ORIGINAL_HUD=preload("res://scripts/ui/original_ui/source_main_hud.gd")
var expected: Dictionary={}

func run() -> void:
	root.size=Vector2i(1280,720)
	var required: bool="--combined-cart" in OS.get_cmdline_user_args()
	if required:check(PRESENCE.definitions(),"original 523 definitions required")
	if PRESENCE.definitions():
		var w: Node=await fresh()
		if failures.is_empty():await play(w)
		w.queue_free()
		for i: int in 4:await process_frame
		if not expected.is_empty():
			var reopened: Node=await fresh()
			if failures.is_empty():
				check(reopened.save_path()==expected.path,"same profile")
				check(reopened.gold==expected.gold and reopened.source_shop.state.revision==expected.revision,"reload amount and transaction revision")
				check(reopened.inventory.get(expected.a)==expected.n and reopened.inventory.get(expected.b)==expected.m,"reload two stacks")
				check(reopened._inventory_weight_units()==expected.units,"reload exact fractional weight")
				print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"combined.reopened","counts":[reopened.inventory.get(expected.a),reopened.inventory.get(expected.b)],"units":reopened._inventory_weight_units(),"failures":failures.size()}))
			reopened.queue_free()
			await process_frame
	print("MERCHANT_CART_WEIGHT_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures},not expected.is_empty(),"original 523 merchant on Main")))
	quit(0 if failures.is_empty() else 1)

func fresh() -> Node:
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer=-100000
	w.set_process(false)
	check(ENTRY.enter_game(w,"기사"),"isolated Main")
	for i: int in 20:await process_frame
	w.field_population.set_process(false)
	w.player.set_physics_process(false)
	w._clear_monsters()
	return w

func play(w: Node) -> void:
	var ctl: Variant=w.hud.original_main_ui_controller
	if not check(is_instance_valid(ctl) and ctl.can_open_shop_window(),"original shop sheet"):return
	var runtime: Object=w.source_shop
	var synthetic: bool=not w.current523_aden_source_active()
	if synthetic:
		if w.field_map==null:
			w.field_map=PlayableField.new()
			w.field_map.data={"npc_spawn":[]}
		if not w.field_map.data.has("npc_spawn"):w.field_map.data.npc_spawn=[]
		for id: int in [27,58]:
			var source: Dictionary=TOWN._first("EarthObjectClass",id)
			var name_row: Dictionary=TOWN._first("DescData_Korean",int(source.get("DescID",0)))
			var displayed: Dictionary=TOWN.display_name(str(name_row.get("Description","")))
			if not str(displayed.display).contains("잡화상인"):continue
			var p: Vector2=w.player.global_position+Vector2(80,0)
			w.field_map.data.npc_spawn.append({"id":"m523npc:qa-"+str(id),"name":displayed.display,"source523_earth_object_class_id":id,"source523_actions":TOWN.actions_for_class(id),"position":[p.x,p.y]})
			break
	var npc: Dictionary={}
	for row: Dictionary in w.field_map.data.get("npc_spawn",[]):
		if "잡화상인" in str(row.get("name","")) and "shop" in row.get("source523_actions",[]):
			npc=row
			break
	if not check(not npc.is_empty(),"original 잡화상인"):return
	w.gold=5000000
	var at:=Vector2(float(npc.position[0]),float(npc.position[1]))
	w.player.global_position=at+Vector2(65,0)
	w.player.camera.reset_smoothing()
	w.player.camera.force_update_scroll()
	w._update_hud()
	for i: int in 4:await process_frame
	var initial: int=runtime.merchant_inventory_reads
	await _tap(root.get_canvas_transform()*(at+Vector2(0,-28)))
	for i: int in 5:await process_frame
	var window: Variant=ctl.get("_store_window")
	var entered: bool=is_instance_valid(window) and window.is_open()
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"combined.enter","fixture_map":synthetic,"touch":entered,"reads":runtime.merchant_inventory_reads-initial}))
	if not check(entered and window._manual and window.sells(),"NPC touch opens Store_Sale and Store_Cart"):return
	var offers: Array=window.goods()
	check(offers.all(func(o: Dictionary)->bool:return not o.has("owned_count")) and window.bag_rows().is_empty() and window.line_stats.lookups==0,"no bag grid or ownership column")
	var candidates: Array=[]
	for i: int in mini(4,offers.size()):
		var q: Dictionary=runtime.preview_merchant(int(offers[i].id))
		if not q.ok or q.get("physical_equipment",false) or not q.payment_binding.get("gold",false):continue
		var info: Dictionary=runtime.bag_limits(q,{})
		if info.ok and info.net>0 and info.maximum>=4:candidates.append({"index":i,"id":int(offers[i].id),"raw":info})
	if not check(candidates.size()>=2,"two visible stackable goods"):return
	var first: Dictionary=candidates[0]
	var second: Dictionary=candidates[1]
	for candidate: Dictionary in candidates:
		if candidate.raw.net%candidate.raw.scale!=0:
			second=candidate
			break
	for candidate: Dictionary in candidates:
		if candidate.raw.name!=second.raw.name:
			first=candidate
			break
	var start: int=w._inventory_weight_units()
	var expected_units: int=start+int(first.raw.net)+2*int(second.raw.net)
	var a: int=first.id
	var b: int=second.id
	if not await stage(window,first.index,1) or not await stage(window,second.index,1):return
	var wallet: int=w.gold
	var revision: int=runtime.state.revision
	var faces: Dictionary=window.weight_max.scene.source_nodes
	var counts: Array=[]
	for target: int in [499,829]:
		await _tap(PURCHASE.button_point(faces[45872 if target==499 else 44512]))
		var reserved: Dictionary=second.raw.duplicate()
		reserved.current=start+first.raw.net
		@warning_ignore("integer_division")
		reserved.maximum=mini(reserved.maximum,(wallet-int(first.raw.cost))/int(second.raw.cost))
		var lots: int=SHOP.weight_lots(reserved,target)
		counts.append(lots)
		if not check(lots>0 and window.order.lines[a].count==1 and window.order.lines[b].target==target and window.order.lines[b].count==lots,"MAX reserves first item "+str(target)):return
	for action: String in ["Btn_Select","Btn_Cancel"]:
		var point: Vector2=second_slot(window)
		if not check(point.is_finite(),"second cart slot reachable"):return
		await _tap(point)
		if not check(window.calculator.is_open() and window.calculator._purchase.name==second.raw.name and window.calculator.selected_lots()==(counts[1] if action=="Btn_Select" else 2),"edit current second line"):return
		await _tap(PURCHASE.keypad_point(window.calculator,"Nd_Keypad/Btn_No_2" if action=="Btn_Select" else "Nd_Keypad/Btn_No_3"))
		await _tap(PURCHASE.keypad_point(window.calculator,action))
		check(window.order.lines[a].count==1 and window.order.lines[b].count==2 and window.order.lines[b].target==0 and w.gold==wallet,"cancel preserves two-lot edit")
	if not check(runtime.merchant_inventory_reads==initial,"no shelf, MAX or edit reads before checkout"):return
	var one: int=int(w.inventory.get(first.raw.name,0))+int(first.raw.bundle)
	var two: int=int(w.inventory.get(second.raw.name,0))+2*int(second.raw.bundle)
	var fee: int=first.raw.cost+2*second.raw.cost
	var paypoint: Vector2=PURCHASE.button_point(window.order.scene.source_nodes[35228])
	await _tap(paypoint)
	await _tap(paypoint)
	var delta: int=runtime.merchant_inventory_reads-initial
	check(delta>0 and runtime.state.revision==revision+1 and w.gold==wallet-fee,"only live checkout reads stock and pays once")
	check(w.inventory.get(first.raw.name)==one and w.inventory.get(second.raw.name)==two,"exactly one grant for each line")
	check(w._inventory_weight_units()==expected_units and expected_units%int(w.carried_weight.scale)!=0,"fractional weight and preview agree")
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"combined.payment","ids":[a,b],"max":counts,"lots":[1,2],"paid":wallet-w.gold,"delta":delta,"units":w._inventory_weight_units(),"failures":failures.size()}))
	if failures.is_empty():expected={"path":w.save_path(),"a":first.raw.name,"b":second.raw.name,"n":one,"m":two,"units":expected_units,"gold":wallet-fee,"revision":revision+1}
	# Check the compact listing against the independent original lookup
	# after settling the real purchase, including rejected rows.
	var ids: Array[int]=[]
	var shelf: Dictionary={}
	var expected_rows: Dictionary={}
	for entry: Dictionary in offers:
		var id: int=entry.id
		ids.append(id)
		shelf[id]=runtime.catalog.merchant_offer(id)
		var class_id: int=entry.class_id
		check(runtime.catalog.shelf_identity(class_id).get("excluded",false)==runtime.catalog.item_identity(class_id).get("excluded",false),"same original exclusion "+str(id))
		var full: Dictionary=runtime.preview_merchant(id)
		if full.ok:check(full.source_reference.item.has("item_class"),"individual preview retains source item")
		expected_rows[id]={"ok":true,"payment":full.payment} if full.ok else {"ok":false,"reason":str(full.get("reason",""))}
		if full.has("owned_count"):expected_rows[id]["owned_count"]=full.owned_count
		if full.get("physical_equipment",false):expected_rows[id]["physical_equipment"]=true
	check(runtime.merchant_listing(ids,true,shelf)==expected_rows,"all prices, equipment flags and refusal reasons match individual quotes")
	window.close()

func stage(window: Object, index: int, count: int) -> bool:
	await _tap(PURCHASE.button_point(window._list.content.get_child(index).source_nodes[4444]))
	if not check(window.calculator.is_open(),"list row "+str(index)):return false
	await _tap(PURCHASE.keypad_point(window.calculator,"Nd_Keypad/Btn_No_"+str(count)))
	await _tap(PURCHASE.keypad_point(window.calculator,"Btn_Select"))
	return check(not window.calculator.is_open() and window.order.pending.get("count")==count,"row staged")

func second_slot(window: Object) -> Vector2:
	var found: Array=[]
	ORIGINAL_HUD._collect_native_buttons(window.order._slot,found)
	var points: Array[Vector2]=[]
	for button: Variant in found:
		if not button.has_method("_input_available") or not button.call("_input_available"):continue
		var point: Vector2=PURCHASE.button_point(button)
		if point.is_finite():points.append(point)
	points.sort_custom(func(a: Vector2,b: Vector2)->bool:return a.x<b.x)
	return points[1] if points.size()==2 else Vector2.INF
