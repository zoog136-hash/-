extends "res://tests/original_ui_refine_outcome_main_test.gd"
const ORDER = preload("res://scripts/refine523/order_equipment.gd")

func run() -> void:
	var rows := [
		{"id":10,"category":9,"rank":5,"row":5},{"id":11,"category":9,"rank":0,"row":9},
		{"id":10,"category":9,"rank":0,"row":8},{"id":12,"category":3,"rank":0,"row":4}]
	check(ORDER._pick(rows,10,9,3).row==8,"never upgrade from a higher rank")
	check(ORDER._pick(rows,11,9,5).row==9,"prefer the same item")
	check(ORDER._pick(rows,13,9,7).row==5,"highest eligible category match")
	rows.reverse()
	check(ORDER._pick(rows,13,9,3).row==8,"stable row tie-break")
	check(ORDER._pick([],10,9,0).is_empty(),"absent grade has no borrowed outcome")
	var required := OS.get_cmdline_user_args().has("--test-order-grades")
	if required: check(not SOURCE.not_installed(),"grade audit needs the mounted 523 archive")
	if not SOURCE.not_installed():
		root.size=Vector2i(1280,720)
		var w: Node = load("res://Main.tscn").instantiate()
		root.add_child(w)
		w.set_process(false)
		w.save_timer=-100000
		check(QA.enter_game(w,"기사"),"enter isolated Main")
		w.field_population.set_process(false)
		w.player.set_physics_process(false)
		w._clear_monsters()
		w._clear_drops()
		for frame in 120:
			if w.hud.original_main_ui_controller!=null and w.loading_readiness().get("ready",false):break
			await process_frame
		check(is_instance_valid(w.hud.original_main_ui_controller),"original UI controller")
		if failures.is_empty():await _covered(w)
		w.queue_free()
		await process_frame
	print("ORDER_EQUIPMENT_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},not SOURCE.not_installed(),"actual equipment through Order menu")))
	quit(0 if failures.is_empty() else 1)

func _covered(w: Node) -> void:
	var originals := {}
	for row: Dictionary in SOURCE.rows("RefineItem"):
		originals.get_or_add(int(row.ItemClassID),[]).append(int(row.Enchant))
	var by_grade := {}
	var examples := {}
	var known := {}
	for record: Dictionary in w.catalog_db["아이템"]:
		if not record.get("source_m_native_item",false) or not DROPS.equipment(record):continue
		var id := int(record.get("source_item_class_id",-1))
		if id<1 or known.has(id):continue
		known[id]=true
		var item := RULES.item_row(id)
		if item.get("TestItem") != false:continue
		var grade := int(item.GradeID)
		var totals: Array=by_grade.get_or_add(grade,[0,0,0,0])
		totals[0]+=1
		if originals.has(id):totals[1]+=1
		if 0 in originals.get(id,[]):
			totals[2]+=1
			continue
		var group := ORDER._pick(ORDER._sources(grade),id,int(item.CategoryID),0)
		if group.is_empty():continue
		totals[3]+=1
		if examples.has(grade):continue
		var input := {"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0}
		if not SUPPLY.quote_grant(w,input).get("ok",false):continue
		var entry := RULES.refine_entry(group.id,group.rank)
		if not entry.ok or entry.outputs.size()!=1 or entry.outputs[0].ItemClassID==id:continue
		if not SUPPLY.quote_grant(w,{"item_class_id":entry.outputs[0].ItemClassID,"amount":1,"bless_raw":1,"enchant":entry.outputs[0].Enchant}).get("ok",false):continue
		examples[grade] = [input,entry]
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"order.eligible","by_grade":by_grade,"exercised":examples.keys()}))
	check(not examples.is_empty(),"original equipment formerly missing")
	for grade: int in by_grade:
		if by_grade[grade][3]>0:check(examples.has(grade),"an executable sample for grade %d" % grade)
	var opened: RefCounted
	for grade: int in examples:
		var input: Dictionary=examples[grade][0]
		var entry: Dictionary=examples[grade][1]
		w.inventory={}
		w.item_instances={}
		w.equipped_items={}
		w.gold=3*int(entry.cost)+9
		var amount := int(entry.input.MinAmount)
		check(grant(w,[input,{"item_class_id":RULES.ADVANCED_BLESS_POWDER_ITEM,"amount":3*amount,"bless_raw":1,"enchant":0}]),"original stock")
		var held := physical_of(w,input.item_class_id)
		check(held.size()==1,"one physical equipment UID")
		if held.size()!=1:return
		var uid: String=held[0]
		check(SERVICE.refine_recipe(w,uid).get("code")=="not_refine_target","old exact pair misses")
		var plan:=ORDER.recipe(w,uid)
		check(plan.get("expanded",false) and plan.entry==entry and int(RULES.item_row(entry.target_row.ItemClassID).GradeID)==grade,"same-grade group with all original fields")
		if not plan.ok:return
		var shown := ORDER.identity(plan)
		var lock_key: String = w.item_instances[uid].name+"@@@"+uid
		w.ui_preferences.item_locks[lock_key]=true
		check(ORDER.execute(w,uid,"min",shown).get("code")=="locked","locked after selection")
		w.ui_preferences.item_locks.erase(lock_key)
		w.equipped_items["weapon"]={"instance_id":uid}
		check(ORDER.execute(w,uid,"min",shown).get("code")=="equipped","equipped after selection")
		w.equipped_items.clear()
		check(ORDER.execute(w,uid,"min",[]).get("code")=="changed","no unseen exchange")
		if opened==null:
			opened=await _menu(w)
			if opened==null:return
		else:opened.refresh()
		await process_frame
		await _exchange(w,opened,uid,grade,amount,entry)
		if not failures.is_empty():return

func _menu(w: Node) -> RefCounted:
	var hud: Node=w.hud
	hud.toggle_menu()
	await process_frame
	var tile: Button=hud.menu_page.find_child("MenuTile_refine523", true, false)
	check(tile!=null,"실제 질서의 연금 메뉴")
	if tile==null:return null
	hud.menu_scroll_view.ensure_control_visible(tile)
	await process_frame
	tap(tile)
	await process_frame
	var controller: Node=hud.original_main_ui_controller
	check(controller.refine_window_is_open(),"original refine window")
	if not controller.refine_window_is_open():return null
	var window: RefCounted=controller.refine_window()
	if window.chaos!=null:
		tap(window.chaos.scene.source_nodes[3352].get_meta("source_button")._input_area)
		await process_frame
		check(window.chaos==null,"Order selected, Chaos not active")
	return window if window.chaos==null else null

func _exchange(w: Node, window: RefCounted, uid: String, grade: int, amount: int, entry: Dictionary) -> void:
	var gold: int=w.gold
	var saved := FileAccess.get_sha256(w.save_path())
	await select_target(window)
	check(window.selected()==uid and window.last_result.quote_ok,"expanded item selected")
	if window.selected()!=uid:return
	var expected: Dictionary=entry.outputs[0]
	await request_preview(window)
	var preview: Node2D=window.modal_input_scene()
	if preview!=null:
		var label: Node2D=preview.source_nodes[3204].get_meta("source_text")
		check(str(label.original_options.text).contains(REFINE._item_name(expected.ItemClassID)),"source outcome name")
		tap(preview.source_nodes[692].get_meta("source_button")._input_area)
		await process_frame
	else:check(str(window.last_result.notice).contains(REFINE._item_name(expected.ItemClassID)),"older installed preview label")
	var clear:=control_at(window._scene,window.node_keys(),REFINE.P_ITEM+"Nd_Slot_Target/Refine_Slot/Nd_Slot/Common_Slot/Btn")
	check(clear!=null,"cancel selection")
	if clear==null:return
	tap(clear)
	await process_frame
	check(window.selected().is_empty() and FileAccess.get_sha256(w.save_path())==saved and w.gold==gold,"cancel debits nothing")
	await select_target(window)
	w.rng.seed=seed_for(int(entry.input.MinProbability),true)
	var before: int=w.rng.state
	w.equipment_collections.test_save_writer=func(_path: String,_payload: Dictionary)->Error:return ERR_CANT_CREATE
	await attempt(w,window)
	w.equipment_collections.test_save_writer=Callable()
	check(window.last_result.get("refine",{}).get("code")=="save" and w.item_instances.has(uid) and w.gold==gold and SERVICE.powder_owned(w).total==3*amount and w.rng.state==before and FileAccess.get_sha256(w.save_path())==saved,"atomic save refusal")
	w.rng.seed=seed_for(int(entry.input.MinProbability),true)
	await attempt(w,window)
	var result: Dictionary=window.last_result.get("refine",{})
	check(result.get("success",false) and result.get("output_item_class_id")==expected.ItemClassID and result.get("output_enchant")==expected.Enchant and result.get("cost")==entry.cost and result.get("registered_amount")==amount,"same product, enchant, fee and amount")
	if not result.get("success",false):return
	if current_outcome(window)!=null:
		for i in 160:
			if not current_outcome(window).playback_status().playing:break
			await create_timer(0.02).timeout
		tap(current_outcome(window).source_nodes[ROULETTE_CONFIRM].get_meta("source_button")._input_area)
		await process_frame
	check(not ORDER.execute(w,uid,"min",window._shown_order).ok,"spent UID cannot replay")
	var output := physical_of(w,expected.ItemClassID)
	check(output.size()==1 and not w.item_instances.has(uid) and w.gold==gold-entry.cost and SERVICE.powder_owned(w).total==2*amount,"one debit and one result")
	w._load_game(true)
	check(physical_of(w,expected.ItemClassID)==output and not w.item_instances.has(uid) and w.gold==gold-entry.cost and SERVICE.powder_owned(w).total==2*amount,"one transaction after reload")
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"order.transaction","grade":grade,"template":entry.target_row.ID,"group":entry.group_id,"result":expected.ItemClassID,"cost":entry.cost,"powder":amount,"failures":failures.size()}))
