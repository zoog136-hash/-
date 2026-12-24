extends "res://tests/chaos_menu_main_test.gd"
## A tap in 질서의 연금 and 혼돈의 연금 changes the page in place, and the page
## then looks exactly like one built anew. Mounted 523/UI52 only.
const REFINE=preload("res://scripts/ui/original_ui/source_main_refine_window.gd")

func run() -> void:
	if preload("res://tests/pack_presence.gd").absent(self,"CHAOS_MENU_RESULT","original alchemy tables and window"):return
	await super.run()

## Everything drawn below `node`: places, colours, texts, pictures and button actions.
static func look(node: Node, at: String="", rows: Dictionary={}) -> Dictionary:
	if node is CanvasItem and not node.visible:return rows
	var index:=0
	for child: Node in node.get_children():
		if child.is_queued_for_deletion():continue
		if child.get_script()!=null and str(child.get_script().resource_path).ends_with("source_particle.gd"):continue # drifts at random
		var key:="%s/%d" % [at,index]
		index+=1
		if child is CanvasItem and child.visible:
			var row: Array=[child.modulate,child.self_modulate]
			if child is Node2D:row.append(child.transform)
			if child is Sprite2D:row.append(child.texture.get_instance_id() if child.texture!=null else 0)
			if child.has_meta("source_button"):
				var action: Callable=child.get_meta("source_button")._activation
				row.append([action.get_method(),action.get_bound_arguments()] if action.is_valid() else [])
			if child.has_meta("source_text"):row.append(child.get_meta("source_text").source_lines)
			rows[key]=row
		look(child,key,rows)
	return rows

func same_as_built(page: Node2D, rebuild: Callable, label: String) -> void:
	var drawn:=look(page)
	rebuild.call()
	var built:=look(rebuilt.call())
	var other: Array=drawn.keys().filter(func(key: String) -> bool:return not built.has(key) or built[key]!=drawn[key])
	other.append_array(built.keys().filter(func(key: String) -> bool:return not drawn.has(key)))
	check(drawn.size()>100 and other.is_empty(),"%s looks like a new page: %s" % [label,str(other.slice(0,3).map(func(key: String) -> Array:return [key,drawn.get(key),built.get(key)]))])

var rebuilt: Callable

func exercise() -> void:
	var granted: Array=[{"item_class_id":117544,"amount":60000,"bless_raw":1,"enchant":0}]
	for id: int in [135352,135352,424,430,601,608]:granted.append({"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0})
	if not check(INV.commit(world,granted,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"materials"):return
	world.gold=100000000
	if not await menu("refine523") or not await press("_choose_order"):return
	var window: RefCounted=controller.refine_window()
	rebuilt=func() -> Node2D:return window._scene
	var rebuild:=func() -> void:
		window._drawn={}
		window._registered=false
		window._restage()
	var targets: Array=window._materials(world,window.ORDER.snapshot(world)).filter(func(entry: Dictionary) -> bool:return entry.kind=="target")
	if not check(targets.size()>=2,"two targets"):return
	for still: bool in [true,false]:
		world.presentation_settings["reduced_motion"]=still
		rebuild.call()
		var page: Node2D=window._scene
		for step: Array in [["_slot_pressed","0"],["_set_mode","max"],["_amount_step","1000"],["_amount_step","100"],["_set_mode","min"],["_slot_pressed","1"],["_powder_info",""],["_special_info",""],["_slot_pressed","1"]]:
			var pressed: bool=await press(step[0],step[1]) if not str(step[1]).is_empty() else await press(step[0])
			check(pressed and window._scene==page,"%s %s keeps the page" % step)
			# Clips move with time: compare them only where they are over.
			if still or window.selected().is_empty() and window._notice.is_empty():
				if still:_rest_notice(window)
				same_as_built(page,func() -> void:
					rebuild.call()
					if still:_rest_notice(window),"질서 %s %s" % step)
				page=window._scene
		check(window.selected().is_empty(),"the target is off again")
	hud._close_workspace()
	await frames()
	if not await menu("refine523") or not await press("_choose_chaos"):return
	var c: RefCounted=window.chaos
	rebuilt=func() -> Node2D:return c.scene
	var build:=func() -> void:
		c._drawn={}
		c._show_inventory(c._first)
	var ids: Array=c._items.map(func(entry: Dictionary) -> String:return entry.uid)
	if not check(ids.size()>=4,"four materials"):return
	for still: bool in [true,false]:
		world.presentation_settings["reduced_motion"]=still
		build.call()
		var page: Node2D=c.scene
		for at: int in [0,1,2,3,0,1,2,3]:
			check(await press("_inspect",ids[at]) and c.scene==page,"재료 %d keeps the page" % at)
			if still or c._selected.is_empty():
				same_as_built(page,build,"혼돈 재료 %d (%d개)" % [at,c._selected.size()])
				page=c.scene
		check(c._selected.is_empty(),"every material is off again")
	# A question is over once the selection it was asked about changed.
	for at: int in 3:await press("_inspect",ids[at])
	if not await press("_review"):return
	var callback: Callable=hud.get_node("Root/TwilightConfirmation")._callback
	await tap(hud.get_node("Root/TwilightConfirmation").cancel_button,"cancel")
	await press("_inspect",ids[2])
	await press("_inspect",ids[3])
	var gold: int=world.gold
	callback.call(1)
	check(world.gold==gold and world.item_instances.has(ids[0]) and c._selected==[ids[0],ids[1],ids[3]],"an old question starts nothing")

func _rest_notice(window: RefCounted) -> void:
	var notice: Dictionary=REFINE.NamedTree.locate(window._scene,window._last_out,REFINE.P_ALL+"Label_Notice")
	window._rest_notice(notice)
