extends SceneTree
## The client's 제작 중 presentation in the original 523 제작 window
## (source_main_production_window _start_progress), actual Main with the
## private UI pack (--source523-pack):
## - the craft is committed (materials paid, product granted, log entry,
##   save) before anything is shown;
## - Nd_Production/ProgressBar/ProgressBar (Production_ProgressBar.csb at
##   (316, 93), scale (1, 0.6)) plays Gauge_Active under Label_Loading
##   "제작 중...", Slot_Gauge's FX_Back_OutGlow is shown and
##   Btn_Production_Cancel (disabled) takes Btn_Production's place;
## - the result window opens only when Gauge_Active ends, then the window
##   is restored and refreshed once;
## - a refusal is told at once; only the result line waits for the bar;
## - a chance recipe is made once per press, and a substitute the player did
##   not choose is never spent;
## - a batch shows the bar once; closing the window mid-bar shows the result
##   at once.
## With a GL display the bar's pixels are compared shown / hidden.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const Craft=preload("res://scripts/ui/renewal_crafting.gd")
## Production_Tab_List authored positions (Cocos, parent ProgressBar space).
const BAR_POINT=Vector2(316.0,93.0)
const BAR_SCALE=Vector2(1.0,0.6)
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var controller: Object

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CRAFT_PROGRESS_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i: int in range(count):await process_frame

func window() -> Object:
	return controller.production_window() if controller!=null and controller.has_method("production_window") else null

func result_open() -> bool:
	return controller.has_method("feature_window_is_open") and controller.feature_window_is_open("craft_result")

## Enough of the selected recipe's materials and Adena for `count` crafts.
func stock(count: int) -> void:
	var w: Object=window()
	var quote: Dictionary=world._craft_quote(w.selected(),count)
	for row: Dictionary in w._material_rows(world,quote):
		var name: String=str(row.get("item",""))
		if not name.is_empty():world.inventory[name]=int(world.inventory.get(name,0))+int(row.get("required",1))*count+5
	world.gold=int(world.gold)+10000000
	world.mark_ownership_changed()
	world._update_hud()

func node(suffix: String) -> Node2D:
	var found: Dictionary=window()._progress_node(suffix)
	return found.get("node") as Node2D

func finish(mounted: bool) -> void:
	var result: Dictionary={"checks":checks,"failures":failures,"mounted":mounted,"evidence":evidence}
	result=PRESENCE.partial(result,mounted,"original 제작 window")
	if mounted:result=PRESENCE.partial(result,DisplayServer.get_name()!="headless","GL pixel comparison","a GL display (xvfb-run)")
	print("CRAFT_PROGRESS_RESULT ",JSON.stringify(result))
	if is_instance_valid(world):world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_production_window.gd")
	check(source.contains('const GAUGE_CLIP="Gauge_Active"') and source.contains("func _end_progress()") and source.contains('_progress={"entry":entry,"deferred":true}'),"a committed craft starts the original Gauge_Active presentation and the result waits for it")
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.max_hp=999999;world.hp=999999
	world.death_recovery.state=world.death_recovery.fresh()
	for slot: Variant in world.quickslots:
		if slot is Dictionary:(slot as Dictionary)["auto"]=false
	controller=world.hud.original_main_ui_controller
	var opened: Dictionary=controller.try_open_production_window(world) if controller!=null and controller.has_method("try_open_production_window") else {}
	await frames(3)
	var w: Object=window()
	if w==null or not opened.get("ok",false) or w.selected().is_empty():
		await finish(false)
		return
	stock(3)
	await frames(3)
	var recipe: String=w.selected()
	var log_before: int=(world.crafting_log as Array).size()
	var runs: int=int(w.progress_runs)
	# 1. One craft.
	w._craft_confirmed(1,recipe,1)
	check(int(w.progress_runs)==runs+1 and w.progress_active(),"a committed craft starts 제작 중")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(w.is_open() and w.progress_active(),"the phone's back button does not end 제작 중")
	check((world.crafting_log as Array).size()==log_before+1,"the craft is committed before the presentation (log entry written)")
	check(not result_open(),"the result window waits for the presentation")
	var told: Array=world.hud.log_history.filter(func(line: String) -> bool:return line.begins_with("제작 "))
	check(told.is_empty() and not str(world.hud.message_label.text).begins_with("제작 "),"nothing names the result while the bar runs")
	var bar: Node2D=node("ProgressBar/ProgressBar")
	var label: Node2D=node("ProgressBar/Label_Loading")
	var cancel: Node2D=node("Btn_Production_Cancel")
	var craft: Node2D=node("Btn_Production")
	var glow: Node2D=node("Fx_Slot_Gauge/Slot_Gauge/Slot_Gauge/FX_Back_OutGlow")
	if check(bar!=null and label!=null and cancel!=null and craft!=null,"the authored 제작 중 nodes exist"):
		check(bar.is_visible_in_tree() and label.is_visible_in_tree(),"Production_ProgressBar and Label_Loading are shown")
		check(cancel.is_visible_in_tree() and not craft.is_visible_in_tree(),"Btn_Production_Cancel takes Btn_Production's place")
		check(glow==null or glow.is_visible_in_tree(),"Slot_Gauge's FX_Back_OutGlow is shown")
		var authored: Vector2=Vector2(bar.position.x,-bar.position.y)
		evidence["bar_position"]=[snappedf(authored.x,0.01),snappedf(authored.y,0.01)]
		evidence["bar_scale"]=[snappedf(bar.scale.x,0.001),snappedf(bar.scale.y,0.001)]
		check(authored.distance_to(BAR_POINT)<0.5 and bar.scale.distance_to(BAR_SCALE)<0.01,"the bar sits at the authored (316, 93) with scale (1, 0.6): %s %s" % [str(authored),str(bar.scale)])
		var texts: Array=[]
		for child: Node in label.find_children("*","",true,false)+[label]:
			if child.has_meta("source_text"):texts.append(str(child.get_meta("source_text").original_options.text))
		evidence["loading_text"]=texts
		check("제작 중..." in texts,"Label_Loading reads the authored 제작 중...")
		if DisplayServer.get_name()!="headless":
			await frames(60)
			var mode=w._scene.process_mode
			w._scene.process_mode=Node.PROCESS_MODE_DISABLED
			await RenderingServer.frame_post_draw
			var shown: Image=root.get_texture().get_image()
			var centre: Vector2=bar.get_global_transform_with_canvas().origin*Vector2(shown.get_size())/root.get_visible_rect().size
			bar.hide()
			await RenderingServer.frame_post_draw
			var hidden: Image=root.get_texture().get_image()
			bar.show()
			w._scene.process_mode=mode
			var change: float=0.0
			for y: int in range(maxi(0,int(centre.y)-10),mini(shown.get_height(),int(centre.y)+10)):
				for x: int in range(maxi(0,int(centre.x)-110),mini(shown.get_width(),int(centre.x)+110)):
					var a: Color=shown.get_pixel(x,y)
					var b: Color=hidden.get_pixel(x,y)
					change+=absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)
			evidence["bar_pixel_change"]=snappedf(change,0.01)
			check(change>5.0,"the progress bar draws at its authored place (%f)" % change)
	var waited: int=0
	while w.progress_active() and waited<600:
		await process_frame
		waited+=1
	evidence["frames_to_result"]=waited
	check(not w.progress_active(),"Gauge_Active ends")
	await frames(2)
	check(result_open(),"the result window opens after the presentation")
	check(world.hud.log_history.filter(func(line: String) -> bool:return line.begins_with("제작 ")).size()==1,"the chat log has the result then")
	check(bar==null or not is_instance_valid(bar) or not bar.is_visible_in_tree(),"the bar is hidden again")
	var craft_after: Node2D=node("Btn_Production")
	check(craft_after!=null and craft_after.is_visible_in_tree(),"Btn_Production is back")
	controller.close_feature_windows("")
	await frames(3)
	# 2. A batch (a recipe without probability outcomes) shows the bar once.
	var batch_recipe: String=""
	for id: Variant in w._item_ids:
		if not Craft.recipe_of(world,str(id)).has("outcomes"):
			batch_recipe=str(id)
			break
	evidence["batch_recipe"]=batch_recipe
	if check(not batch_recipe.is_empty(),"a recipe without probability outcomes is listed"):
		w._select(batch_recipe)
		await frames(3)
		stock(3)
		await frames(3)
		var batch_log: int=(world.crafting_log as Array).size()
		runs=int(w.progress_runs)
		w._craft_confirmed(1,batch_recipe,2)
		check((world.crafting_log as Array).size()==batch_log+1 and int((world.crafting_log as Array)[-1].get("batch",0))==2,"the batch of two is committed as one craft")
		check(int(w.progress_runs)==runs+1 and w.progress_active(),"a batch of two shows the bar once")
		while w.progress_active():await process_frame
		await frames(2)
		controller.close_feature_windows("")
		await frames(3)
	# 3. Closing mid-bar shows the (saved) result at once.
	stock(1)
	await frames(3)
	w._craft_confirmed(1,w.selected(),1)
	check(w.progress_active(),"another craft starts the bar")
	# The window's own 닫기 (Btn_Close) path.
	var log_now: int=(world.crafting_log as Array).size()
	var disk:=FileAccess.get_sha256(world.save_path())
	var touched:=false
	for n in w._scene.find_children("*","Node2D",true,false):
		if not n.has_meta("source_button"):continue
		var b=n.get_meta("source_button")
		if b._activation.get_method()!="_close_requested" or not b._input_available():continue
		var area=b._input_area
		var point: Vector2=area.get_global_transform_with_canvas()*(area.size/2.0)
		if not b._hit_viewport(point):continue
		for pressed:bool in [true,false]:
			var e=InputEventScreenTouch.new()
			e.index=0
			e.pressed=pressed
			e.position=point
			root.push_input(e,true)
			await process_frame
		touched=true
		break
	check(touched,"real production close button")
	await frames(3)
	evidence["close_mid_bar"]={"active":w.progress_active(),"result_open":result_open(),"production_open":w.is_open()}
	check(not w.progress_active(),"closing the window mid-bar ends the presentation")
	check(not w.is_open() and result_open(),"saved outcome still visible after closing the production sheet")
	check(not disk.is_empty() and disk==FileAccess.get_sha256(world.save_path()),"no rewrite on mid-animation close")
	check((world.crafting_log as Array).size()==log_now,"closing mid-bar changes nothing saved (the craft was already committed)")
	controller.close_feature_windows("")
	await window_details()
	await finish(true)

func touch(point: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.pressed=pressed
		event.position=point
		root.push_input(event,true)
		await process_frame

## A shown button whose callable is `method` with `arguments` ([] = any).
func press(method: String, arguments: Array=[]) -> bool:
	for n: Node in window()._scene.find_children("*","Node2D",true,false):
		if not n.has_meta("source_button") or not n.is_visible_in_tree():continue
		var b: Node2D=n.get_meta("source_button")
		if b._activation.get_method()!=method or not b._input_available():continue
		if not arguments.is_empty() and b._activation.get_bound_arguments()!=arguments:continue
		var area: Control=b._input_area
		var point: Vector2=area.get_global_transform_with_canvas()*(area.size/2.0)
		if not b._hit_viewport(point):continue
		await touch(point)
		return true
	return false

## 보유 / 필요, the adena row, sources, in-place presses, chance crafts, 메인.
func window_details() -> void:
	const STAFF="patch523:1002"
	if not check(controller.try_open_production_window(world,STAFF).get("ok",false),"the chance recipe opens"):return
	var w: Object=window()
	var grants: Array=[]
	for row: Dictionary in w._material_rows(world,{}):
		if str(row.item)!="아데나":grants.append({"item_class_id":int(row.source_id),"amount":int(row.required)*4,"bless_raw":1,"enchant":0})
	check(preload("res://scripts/loot/patch523_item_inventory.gd").commit(world,grants,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"materials for four")
	world.gold=20000000
	world.level=maxi(80,world.level)
	w.refresh()
	await frames(2)
	var bag: int=int(world.inventory.get("최고급 철 · 원본#3672",0))
	var held: Array=w._material_rows(world,world._craft_quote(STAFF,1)).map(func(row: Dictionary) -> int:return int(row.get("held",row.available)))
	check(held[0]==bag and bag>=16 and held[-1]==20000000 and held.size()==4 and w.last_result.quote_ok,"보유 is the bag's amount, not the craft's use: %s" % [held])
	world.gold=0
	var short: Array=w._material_rows(world,world._craft_quote(STAFF,1))
	check(str(short[-1].item)=="아데나" and int(short[-1].record.source_item_class_id)==26 and int(short[-1].required)==500000,"the adena row stays when it is short")
	world.gold=20000000
	w._scrolls.items.moved=0.0
	var opened: Dictionary=w._material_info(0)
	check(opened.get("handled",false) and controller.acquisition_is_open() and int(opened.get("rows",0))>0,"a material opens its sources")
	controller.close_acquisition()
	# Presses keep the scene.
	var scene: Node2D=w._scene
	var other: String=w._item_ids[1] if w._item_ids[0]==STAFF else w._item_ids[0]
	check(await press("_select",[other]) and w.selected()==other and w._scene==scene,"another recipe is shown in the kept scene")
	var expected: Dictionary=w._recipe_spec(world,Craft.recipe_of(world,other))
	var name_node: Dictionary=preload("res://scripts/ui/original_ui/source_main_named_tree.gd").locate(w._scene,w._last_out,w.P_PROD+"ProgressBar/Label_Item_Name")
	check(str(name_node.player.source_nodes[name_node.offset].get_meta("source_text").original_options.text)==str(expected[w.P_PROD+"ProgressBar/Label_Item_Name"].text),"its name is written")
	check(await press("_toggle_favorite",[other]) and w._scene==scene and w._favorites(world).get(other)==true,"the star changes one row")
	check(await press("_toggle_ready_first") and w._scene==scene and not w._ready_first,"the order button keeps the scene")
	w._toggle_ready_first()
	await one_at_a_time(STAFF)
	await one_at_a_time("patch523:232728")
	await chosen_material_only(STAFF)
	await reports(STAFF)
	# 메인.
	check(await press("_set_tab",["main"]) and w.last_result.get("ok",false) and str(w.last_result.tab)=="main","메인 opens")
	check(w._last_out.keys().any(func(key: String) -> bool:return key.ends_with("Production_Tab_Main/Nd_Bookmark")) and (w._main_ids.bookmark as Array).has(other),"it is Production_Tab_Main with the starred recipe")
	var advised: Array=w.source_tab_ids(world,"main")
	check(w._main_ids.recommend==advised and w._item_ids.all(func(id: String) -> bool:return advised.has(id) or w._favorites(world).get(id)==true),"추천 is the original recommendation list, nothing stands in for it")
	var drawn: Dictionary=w._main_spec(world)
	check(drawn["Production_Tab_Main/Nd_Limited"].get("exclude",false) and drawn["Production_Tab_Main/Nd_Recommend/Label_Notice"].visible==advised.is_empty(),"an empty 추천 shows its authored text")
	w._source_ids.assign([STAFF])
	w._stage()
	check(not w._main_spec(world)["Production_Tab_Main/Nd_Recommend/Label_Notice"].visible and w._item_ids.has(STAFF),"a recommendation is shown under 추천")
	check(await press("_select",[other]) and w.selected()==other and w.tab()=="equip","its item opens in its own tab")
	w._set_tab("favorites")
	w._toggle_favorite(other)
	var notices: Dictionary=w._spec(world,[] as Array[String],{},{})
	check(not notices[w.P_ALL+"Nd_Notice"].exclude and notices[w.P_LIST+"Nd_ItemList/Label_Notice"].exclude,"an empty list has one notice")
	w.close()

func bag_of(item: Dictionary) -> int:
	return int(world.inventory.get(str(item.item),0))

func grant(rows: Array) -> bool:
	return preload("res://scripts/loot/patch523_item_inventory.gd").commit(world,rows,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})

func grant_row(material: Dictionary, amount: int) -> Dictionary:
	return {"item_class_id":int(material.source_id),"amount":amount,"bless_raw":int(material.get("bless_code",1)),"enchant":int(material.get("level",0))}

## Presses the confirmation's 확인 (each page's; true when one was open).
func accept() -> bool:
	var pressed: bool=false
	for page: int in 5:
		await frames(3)
		var button: Node2D=null
		for n: Node in root.find_children("*","Node2D",true,false):
			if not n.has_meta("source_button") or not n.is_visible_in_tree():continue
			var b: Node2D=n.get_meta("source_button")
			if b._activation.is_valid() and b._activation.get_method()=="_accept" and b._input_available():button=b
		if button==null:break
		await touch(button._input_area.get_global_transform_with_canvas()*(button._input_area.size/2.0))
		pressed=true
	return pressed

func settle() -> void:
	while window().progress_active():await process_frame
	await frames(2)
	controller.close_feature_windows("")
	await frames(2)

## Coordinator rule 1: a chance recipe is made exactly once per press.
func one_at_a_time(recipe: String) -> void:
	var w: Object=window()
	var rows: Array=[]
	for slot: Dictionary in world.crafting.recipes[recipe].material_slots:
		if not (slot.candidates[0] as Dictionary).get("wallet",false):rows.append(grant_row(slot.candidates[0],int(slot.candidates[0].quantity)*4))
	if not check(grant(rows),recipe+": materials for four"):return
	world.gold=20000000
	check(w.select_recipe(recipe).get("ok",false),recipe+" is shown")
	w._add_count(10)
	w._add_count(50)
	w._change_count(20)
	check(w.count()==1,recipe+": the count stays 1")
	var before: int=(world.crafting_log as Array).size()
	var cost: int=int(world._craft_quote(recipe,1).get("cost",0))
	check(w.last_result.quote_ok and await press("_craft_requested") and await accept(),recipe+": 제 작 and 확인: "+str(w.last_result.quote_reason))
	await settle()
	var made: Array=(world.crafting_log as Array).slice(before)
	check(made.size()==1 and int(made[0].batch)==1 and cost>0 and world.gold==20000000-cost,recipe+": one press makes and pays one: %s" % [made])
	world._craft_requested(recipe,3)
	check((world.crafting_log as Array).size()==before+1 and world.gold==20000000-cost,recipe+": three at once are refused")

## Coordinator rule 2: a material the player did not choose is never spent, by
## one craft, a craft of several, another press or a press after the bag changed.
func chosen_material_only(chance: String) -> void:
	var w: Object=window()
	for id: String in [chance,"patch523:38074"]:
		var slots: Array=world.crafting.recipes[id].material_slots
		var slot: Dictionary=slots.filter(func(row: Dictionary) -> bool:return (row.candidates as Array).size()>1)[0]
		var key: String=str(int(slot.slot_index))
		var other: Dictionary=slot.candidates[0] if id==chance else slot.candidates[5]
		var mine: Dictionary=slot.candidates[1] if id==chance else slot.candidates[9]
		var rows: Array=[grant_row(other,20*int(other.quantity))]
		for row: Dictionary in slots:
			if (row.candidates as Array).size()==1 and not row.candidates[0].get("wallet",false):rows.append(grant_row(row.candidates[0],int(row.candidates[0].quantity)*20))
		rows.append(grant_row(mine,3*int(mine.quantity)))
		if not check(grant(rows) and bag_of(mine)==3*int(mine.quantity),id+": both substitutes are held"):continue
		world.gold=20000000
		w.select_recipe(id)
		for step: int in 3:
			if int(world.patch523_material_choices.get(id,{}).get(key,-1))!=int(mine.row_id):await press("_replace",[key])
			await frames(2)
		if not check(int(w.last_result.choices.get(key,-1))==int(mine.row_id) and w.last_result.quote_ok,id+": 대체 takes the wanted one"):continue
		var kept: int=bag_of(other)
		var runs: int=(world.crafting_log as Array).size()
		var use: int=1
		if id!=chance:
			# A craft of several: more than the chosen material pays for.
			w._change_count(5)
			await refused(id+" ×5",mine,other,3,5)
			w._craft_confirmed(1,id,5)
			check((world.crafting_log as Array).size()==runs and bag_of(other)==kept,id+": ×5 never falls back when it is confirmed")
			w._change_count(3)
			use=3
		else:
			# The confirmation is open while the chosen material leaves the bag.
			var bag: Array=[world.inventory,world.item_instances]
			check(await press("_craft_requested"),"the confirmation of the chosen one opens")
			take_away(mine)
			await accept()
			check((world.crafting_log as Array).size()==runs and bag_of(other)==kept,"a bag changed under the confirmation spends nothing")
			await refused(id+" after the bag changed",mine,other,0,1)
			world.inventory=bag[0]
			world.item_instances=bag[1]
			world.mark_ownership_changed()
			w.refresh()
			await frames(2)
		while bag_of(mine)>0 and (world.crafting_log as Array).size()<runs+3:
			var made: int=(world.crafting_log as Array).size()
			if not check(await press("_craft_requested") and await accept(),id+": the chosen one is crafted"):break
			await settle()
			if not check((world.crafting_log as Array).size()==made+1,id+": made"):break
		check(bag_of(mine)==0 and bag_of(other)==kept,id+": only the chosen one is spent (%d / %d of %d)" % [bag_of(mine),bag_of(other),kept])
		await refused(id+" again",mine,other,0,use)
		# 대체 pressed again is a new choice.
		await press("_replace",[key])
		check(int(w.last_result.choices.get(key,-1))==int(other.row_id) and w.last_result.quote_ok,id+": 대체 takes the other one again")
		# An automatic choice that left the bag since the cell was drawn.
		w.select_recipe(id)
		if id!=chance:
			grant([grant_row(mine,3*int(mine.quantity))])
			w.refresh()
			var shown: int=int(w.last_result.choices.get(key,-1))
			var drawn: Dictionary=other if shown==int(other.row_id) else mine
			var rest: Dictionary=mine if shown==int(other.row_id) else other
			var rest_held: int=bag_of(rest)
			var bag: Array=[world.inventory,world.item_instances]
			take_away(drawn)
			var crafts: int=(world.crafting_log as Array).size()
			check(await press("_craft_requested") and not await accept(),id+": a cell that is out of date asks for nothing")
			check((world.crafting_log as Array).size()==crafts and bag_of(rest)==rest_held and str(world.hud.message_label.text).begins_with("재료가 부족합니다."),id+": it is refused, the new one is shown first")
			world.inventory=bag[0]
			world.item_instances=bag[1]
			world.mark_ownership_changed()
			w.refresh()

## The bag without `material` (the caller puts the old one back).
func take_away(material: Dictionary) -> void:
	world.inventory=world.inventory.duplicate(true)
	world.item_instances=world.item_instances.duplicate(true)
	world.inventory.erase(str(material.item))
	for uid: String in world.item_instances.keys():
		if str(world.item_instances[uid].get("name",""))==str(material.item):world.item_instances.erase(uid)
	world.mark_ownership_changed()

## 제 작 answers with the client's own line and opens no confirmation.
func refused(label: String, mine: Dictionary, other: Dictionary, held: int, count: int) -> void:
	var kept: int=bag_of(other)
	var crafts: int=(world.crafting_log as Array).size()
	var gold: int=world.gold
	world.hud.show_message("-")
	var pressed: bool=await press("_craft_requested")
	var asked: bool=await accept()
	var text: String=world.hud.message_label.text
	check(pressed and not asked and (world.crafting_log as Array).size()==crafts and bag_of(other)==kept and world.gold==gold,label+": no confirmation, nothing spent")
	check(text.begins_with("재료가 부족합니다.") and text.contains(str(mine.item).get_slice(" · 원본#",0)) and text.contains("보유 %d / 필요 %d" % [held*int(mine.quantity),count*int(mine.quantity)]),label+": refused with the original line: "+text)

func result_lines() -> int:
	return world.hud.log_history.filter(func(line: String) -> bool:return line.begins_with("제작 ")).size()

## Refusals are told at once; the kept result line comes when the bar ends or
## the window is closed from outside; sources do not stay under the result.
func reports(recipe: String) -> void:
	var w: Object=window()
	var rows: Array=[]
	for slot: Dictionary in world.crafting.recipes[recipe].material_slots:
		if not (slot.candidates[0] as Dictionary).get("wallet",false):rows.append(grant_row(slot.candidates[0],int(slot.candidates[0].quantity)*4))
	check(grant(rows),"materials for the reports")
	world.gold=20000000
	w.select_recipe(recipe)
	var crafts: int=(world.crafting_log as Array).size()
	# An overweight bag: the refusal starts with 제작 as the result line does.
	var bag: Dictionary=world.inventory.duplicate(true)
	var heavy: String=str(world.crafting.recipes[recipe].material_slots[0].candidates[0].item)
	for amount: int in [100000,10000000,1000000000]:
		world.inventory[heavy]=amount
		if world._inventory_total_weight()>=world._carrying_capacity():break
	world.mark_ownership_changed()
	var reason: String=str(world._craft_quote(recipe,1).get("reason",""))
	world.hud.show_message("-")
	w._craft_confirmed(1,recipe,1)
	evidence["overweight"]=[reason,world.hud.message_label.text]
	check((world.crafting_log as Array).size()==crafts and reason.begins_with("제작 ") and str(world.hud.message_label.text)==reason,"a refusal starting with 제작 is told at once: %s / %s" % [reason,world.hud.message_label.text])
	world.inventory=bag
	world.mark_ownership_changed()
	w.refresh()
	# Sources opened during the bar.
	var lines: int=result_lines()
	w._craft_confirmed(1,recipe,1)
	check(w.progress_active() and w._material_info(0).get("handled",false) and controller.acquisition_is_open(),"sources open during the bar")
	while w.progress_active():await process_frame
	await frames(2)
	check(result_open() and not controller.acquisition_is_open(),"no sources popup lies under the result")
	check(result_lines()==lines+1 and str(world.hud.message_label.text).begins_with("제작 "),"the result line comes with the result")
	controller.close_feature_windows("")
	# Closed from outside during the bar.
	world.hud.show_message("-")
	w._craft_confirmed(1,recipe,1)
	check(w.progress_active() and result_lines()==lines+1 and str(world.hud.message_label.text)=="-","kept while the bar runs")
	world.hud._close_workspace()
	await frames(2)
	check(not w.is_open() and result_lines()==lines+2 and str(world.hud.message_label.text).begins_with("제작 "),"closed from outside, the result is still told: "+str(world.hud.message_label.text))
	controller.close_feature_windows("")
	controller.try_open_production_window(world,recipe)
	await frames(2)
