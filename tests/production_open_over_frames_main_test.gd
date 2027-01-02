extends "res://tests/production_in_place_main_test.gd"
## The player's 제작 open (HUD open_crafting) over several frames (phone
## 523.2622: 1,301 ms in the frame of the tap). Actual Main, original pack: the
## tap's frame shows the window without list or recipe and asks no recipe; the
## answers and rows come a slice a frame; the finished window draws, lists and
## answers the same as one built at once. Also while it fills: closing, another
## tab, the order button, an item's own recipe, a changing bag, a caller that
## wants the whole window, and the world going away.
const CRAFT=preload("res://scripts/ui/renewal_crafting.gd")
const FIRST_KINDS: int=25

func result_marker() -> String:return "PRODUCTION_OPEN_FRAMES_RESULT"
func pack_part() -> String:return "제작 opened over several frames on actual Main compared with a window built at once"

func materials(count: int, from: int=0) -> void:
	var wanted: Dictionary={}
	for id: String in w.crafting.recipes:
		if not id.begins_with("patch523:"):continue
		for row: Dictionary in w.crafting.recipes[id].get("materials",[]):
			if int(row.get("source_id",0))>0 and not row.get("physical",true) and not row.get("wallet",false) and int(row.quantity)<50:wanted[int(row.source_id)]=true
	var given: int=0
	for id: int in wanted.keys().slice(from):
		if given<count and SUPPLY.commit(w,[{"item_class_id":id,"amount":50,"bless_raw":1,"enchant":0}],{"kind":"qa_craft_open"}):given+=1
	w._sync_item_instances();w.mark_ownership_changed()
	ck(given==count,"%d kinds of material are held" % given)

func shut() -> void:
	controller.close_production_window()
	h._close_workspace()
	await frames()

## Nothing of the list or the recipe is on the screen.
func covered(x: Object) -> bool:
	for row: Variant in x._item_rows.values():
		if is_instance_valid(row) and row.is_visible_in_tree():return false
	return x.is_open() and x._scene.is_visible_in_tree() and not x._field_target("Production_Tab_List/Nd_Production").player.source_nodes[x._field_target("Production_Tab_List/Nd_Production").offset].is_visible_in_tree()

## Runs the fill to its end: {frames, most: the most recipes asked in one,
## msec: the longest frame, total}.
func fill(x: Object, label: String, each: Callable=Callable()) -> Dictionary:
	var run_of: Dictionary={"frames":0,"most":0,"last":0,"msec":0.0,"total":0.0}
	var clear: bool=true
	while x.filling() and int(run_of.frames)<2000:
		clear=clear and covered(x)
		var asked: int=x.craftable_checks
		var from: int=Time.get_ticks_usec()
		await process_frame
		var msec: float=(Time.get_ticks_usec()-from)/1000.0
		run_of.frames+=1
		run_of.last=x.craftable_checks-asked
		run_of.most=maxi(run_of.most,run_of.last)
		run_of.msec=maxf(run_of.msec,msec)
		run_of.total+=msec
		if each.is_valid() and x.filling():each.call(run_of.frames)
	ck(clear,label+": list and recipe stay empty until they are ready")
	ck(not x.filling() and x.is_open() and x.last_result.get("ok",false) and not x.last_result.get("filling",false) and not covered(x),label+": then the window is whole: "+str(x.last_result))
	ck(x._opening.is_empty() and x._spares.is_empty() and not process_frame.is_connected(x._fill_frame) and x._scene.get_children().filter(func(node: Node) -> bool:return not node.is_queued_for_deletion() and node.get_class()=="Node2D" and node.get_script()==null and not node.visible and node.get_child_count()>0 and node.get_child(0).has_meta("row_shape")).is_empty(),label+": nothing of the fill is left")
	return run_of

func opened(label: String, recipe: String="") -> Object:
	h.open_crafting(recipe)
	var x: Object=controller.production_window()
	ck(x!=null and x.is_open(),label+": the window is shown in the frame of the tap")
	return x

func exact(_archive: String) -> void:
	installed_exact=true
	controller=h.original_main_ui_controller
	w.level=85;w.gold=2000000000
	if w.death_recovery.blocked():w.death_recovery.resurrect()
	w.deferred_save_enabled=true
	materials(FIRST_KINDS)
	# 1. The first open of the run.
	var from: int=Time.get_ticks_usec()
	var x: Object=opened("first open")
	if x==null:return
	evidence["tap_msec"]=(Time.get_ticks_usec()-from)/1000.0
	var step: bool=x.has_method("filling") and x.filling()
	if not ck(step and x.craftable_checks==0 and x._item_ids.is_empty() and covered(x),"the frame of the tap asks no recipe and builds no row"):return
	ck(h.original_main_ui_status.production_window.get("handled",false) and x.refresh().get("ok",false) and x.filling(),"a bag refresh meanwhile leaves it to the fill")
	from=Time.get_ticks_usec()
	var first: Dictionary=await fill(x,"first open")
	evidence["first"]=first
	ck(x.craftable_checks>20 and first.most<x.craftable_checks and first.frames>=3,"the recipes are asked over %d frames, at most %d of %d in one" % [first.frames,first.most,x.craftable_checks])
	ck(x.selected()==x._item_ids[0] and x._item_ids.size()>100 and h.original_main_ui_status.production_window==x.last_result,"the first recipe is shown and the HUD has the result")
	same("first open",false)
	var direct: Dictionary=x.last_result.duplicate()
	# 2. The same window asked for at once, as every other caller gets it.
	await shut()
	x.discard_parked();x._order_key=[];x._ready_key=[];x._selected=""
	ck(controller.try_open_production_window(w).get("recipes",0)==direct.recipes and not x.filling(),"another caller gets the whole window at once")
	for field: String in ["reused_rows","pictures"]:direct.erase(field)
	ck(direct.keys().all(func(field: String) -> bool:return x.last_result[field]==direct[field]),"with the same answers: %s %s" % [direct,x.last_result])
	same("at once",false)
	# 3. Kept window: the same bag shows it at once, another bag fills it anew.
	await shut()
	opened("same bag")
	ck(not x.filling() and not covered(x),"the kept window of the same bag is whole at once")
	same("same bag",false)
	var kept: Node2D=x._scene
	await shut()
	materials(4,40)
	opened("another bag")
	ck(x.filling() and covered(x),"another bag: its old list and recipe are not shown")
	evidence["another_bag"]=await fill(x,"another bag")
	ck(x._scene==kept,"in the kept window")
	same("another bag",false)
	var category: String=str(x._categories(w)[1][0])
	for press: String in ["category","tab","close"]:
		await shut()
		w.gold+=1
		opened("kept, "+press)
		await process_frame
		ck(x.filling() and covered(x),"kept, %s: filling" % press)
		match press:
			"category":x._set_category(category)
			"tab":x._set_tab("other")
			"close":await shut();opened("kept, closed")
		ck(x.filling()==(press!="category"),"kept, %s: only the category press finishes it" % press)
		await fill(x,"kept, "+press)
		same("kept, "+press,false)
		x._set_category("")
	x._set_tab("equip")
	# A link to the recipe the kept window showed in another tab or category.
	for from_tab: String in ["search","forge"]:
		x._set_tab(from_tab)
		if from_tab=="search":
			x._query="검"
			x._stage()
		else:x._set_category(str(x._categories(w)[1][0]))
		var linked: String=""
		for id: String in x._item_ids:
			if linked.is_empty() and id.begins_with("patch523:"):linked=id
		if not ck(not linked.is_empty(),from_tab+": has a recipe to link to"):continue
		x._select(linked)
		ck(x.last_result.selected==linked,from_tab+": it is chosen")
		var was: Array=[x.tab(),x.category()]
		ck(was[0]==from_tab and (from_tab=="search" or not was[1].is_empty()),"%s: shown in %s" % [from_tab,was])
		await shut()
		opened("link from "+from_tab,linked)
		ck(x.selected()==linked,from_tab+": the link keeps its recipe")
		evidence["link_"+from_tab]=[was,[x.tab(),x.category()]]
		await fill(x,"link from "+from_tab)
		same("link from "+from_tab,false)
	x._query=""
	x._set_tab("equip");x._set_category("")
	# 4. Closed while it fills: nothing is kept, and it opens again.
	for after: int in [0,1,3]:
		await shut()
		x.discard_parked();x._order_key=[];x._ready_key=[]
		opened("closed after %d" % after)
		for i: int in after:await process_frame
		ck(x.filling(),"still filling after %d" % after)
		var old: Node2D=x._scene
		await shut()
		ck(not x.is_open() and not x.filling() and not is_instance_valid(old) and x._parked==null and not process_frame.is_connected(x._fill_frame),"closed after %d frames: nothing is left" % after)
	opened("after closing")
	await fill(x,"after closing")
	same("after closing",false)
	# 5. Another tab, and the order button, before the list is there.
	await again(x)
	await process_frame
	var empty: Node2D=x._scene
	x._set_tab("other")
	ck(x.filling() and covered(x) and x._scene==empty and x.tab()=="other","another tab goes on filling")
	await fill(x,"another tab")
	same("another tab",false)
	for other: String in ["main","search","favorites"]:
		await again(x)
		await process_frame
		x._set_tab(other)
		ck(not x.filling() and x.is_open() and x.tab()==other and x.last_result.get("ok",false),other+" is shown at once")
		same("tab "+other,false)
		x._set_tab("equip")
		same("back from "+other,false)
	await again(x)
	await process_frame
	x._toggle_ready_first()
	ck(not x.filling() and not covered(x) and not x._ready_first,"the order button finishes the window")
	same("order button",false)
	x._toggle_ready_first()
	x._set_tab("equip")
	# 6. An item's own recipe, far down the list.
	var target: String=x._item_ids[-3]
	await again(x,target)
	ck(x.filling() and x.selected()==target and CRAFT.last_focus.get("focused",false) and CRAFT.pending_focus.is_empty(),"the wanted recipe is taken with the tap")
	await fill(x,"wanted recipe")
	ck(x.selected()==target and x._item_rows.has(x._item_ids.find(target)),"and shown, its row in view")
	same("wanted recipe",false)
	await again(x)
	await process_frame
	x.select_recipe(x._pool[5])
	ck(not x.filling() and x.selected()==x._pool[5] and not covered(x),"a recipe chosen meanwhile shows the whole window")
	same("recipe chosen",false)
	# 7. The bag changes under the fill.
	x._selected=""
	await again(x)
	await fill(x,"bag changed",func(at: int) -> void:
		if at==2:w.inventory={};w.item_instances={};w._sync_item_instances();w.mark_ownership_changed())
	ck(x._item_rows.values().all(func(row: Node) -> bool:return not row.get_meta("row_ok")),"no recipe is payable with the bag that is now empty")
	same("bag changed",false)
	materials(FIRST_KINDS)
	await again(x)
	# Hunting: nothing is asked again for the adena or an arrow, and a bag that
	# never rests neither starves the fill nor puts the rest in one frame.
	var arrows: String="화살"
	var worn: Array=[w.equipped_ammo,w.ammo_unequipped,w.equipped_items.get("weapon",{})]
	w.equipped_items["weapon"]={"name":"시험 활","type":"활","slot":"weapon","instance_id":""}
	w.equipped_ammo=arrows;w.ammo_unequipped=false
	w._invalidate_equipment_static()
	w.inventory[arrows]=5000
	arrows=w._current_ammo_name()
	ck(not arrows.is_empty(),"arrows are worn: "+arrows)
	var moves: Dictionary={"adena":func(_at: int) -> void:w.gold+=1,
		"arrow":func(_at: int) -> void:w.inventory[arrows]=int(w.inventory[arrows])-1,
		"bag":func(at: int) -> void:w.inventory["시험 물약"]=at}
	for what: String in moves:
		w.inventory[arrows]=5000
		await again(x)
		var begun: int=x.craftable_checks
		var restarts: Array[int]=[0]
		var moving: Dictionary=await fill(x,what+" moves every frame",func(at: int) -> void:
			restarts[0]=maxi(restarts[0],x._opening.restarts)
			moves[what].call(at))
		evidence[what+"_moves"]=moving
		var asked: int=x.craftable_checks-begun
		ck(restarts[0]==(1 if what=="bag" else 0),what+" moves: begun again %d times" % restarts[0])
		ck(moving.last<=40 and moving.most<asked and asked<x._item_ids.size()*2,"%s moves: the last frame asks %d, the most in one %d of %d" % [what,moving.last,moving.most,asked])
		same(what+" moves",false,true)
		var order: Array[String]=x._item_ids.duplicate()
		ck(x._ready_key.is_empty(),what+" moves: answers of several bags are not kept")
		x._order_key=[];x._stage()
		ck(x._item_ids==order,what+" moves: the order is the one of a new window")
	w.inventory.erase("시험 물약");w.inventory.erase(arrows);w.equipped_ammo=worn[0];w.ammo_unequipped=worn[1];w.equipped_items["weapon"]=worn[2]
	w._invalidate_equipment_static()
	w._sync_item_instances();w.mark_ownership_changed()
	# 8. A caller that wants all of it now.
	await again(x)
	ck(x.filling() and x.complete().get("recipes",0)==x._item_ids.size() and not x.filling(),"complete() gives the whole window")
	same("complete",false)
	# 9. The bag changes again and again once it is open: as before.
	w.gold=0;x.refresh()
	same("no adena",true,true)
	# 10. The world goes away while it fills (the end of this test).
	await again(x)
	await process_frame
	ck(x.filling(),"filling as the world goes")
	print("PRODUCTION_OPEN_FRAMES_EVIDENCE ",JSON.stringify(evidence))

## The 대장간 icons move: both windows are compared at the same frame of them.
func fresh_of(shown: Object,kept_order: bool) -> Object:
	var fresh: Object=super.fresh_of(shown,kept_order)
	for x: Object in [shown,fresh]:
		for node: Node in x._scene.find_children("*","Node2D",true,false):
			if node.has_method("playback_status") and node.playback_status().get("playing",false):node.seek_frame(0.0)
	return fresh

## Opened with nothing ready.
func again(x: Object, recipe: String="") -> void:
	await shut()
	x.discard_parked();x._order_key=[];x._ready_key=[]
	opened("opened again",recipe)
