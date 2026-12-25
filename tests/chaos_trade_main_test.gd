extends "res://tests/chaos_menu_main_test.gd"
## Mounted 523/UI52, through the inherited runner; needs a profile without a save.
const DOUBLE_TAP=preload("res://tests/support/double_tap.gd")
const Trade=preload("res://scripts/refine523/chaos_trade523.gd")
var ids: Array=[]
var catalog: RefCounted
var writer_calls:=0

func run() -> void:
	if preload("res://tests/pack_presence.gd").absent(self,"CHAOS_MENU_RESULT","original alchemy tables and window"):return
	await super.run()

func _select() -> bool:
	for uid: String in ids:
		if not await press("_inspect",uid):return false
	return check(catalog._selected==ids and catalog._quote.get("ok",false),"physical slots selected")

func _acknowledge(accept: bool) -> bool:
	var dialog: Control=hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(dialog),"source review"):return false
	var pages: String=" ".join(dialog._pages)
	check(dialog._pages.size()==1 and pages=="연금을 진행하시겠습니까?\n주의! 연금 시작 시 모든 재료 아이템이 사라집니다.","the client's question on one page: "+pages)
	if not accept:return await tap(dialog.cancel_button,"cancel")
	for i: int in range(dialog._pages.size()):
		if not await tap(dialog.confirm_button,"accept page"):return false
	return true

func _compare(service: RefCounted, id: int, lo: int, hi: int, expected: Array) -> void:
	var materials: Array=[{"instance_id":"a","source_id":424},{"instance_id":"b","source_id":430},
		{"instance_id":"c","source_id":id,"level":lo}]
	var low: Dictionary=service.evaluate(materials,world.level)
	materials[2].level=hi
	var high: Dictionary=service.evaluate(materials,world.level)
	if not check(low.ok and high.ok,"valid pair %d" % id):return
	var scores: Array=[low.alchemy.score,high.alchemy.score]
	check(scores==expected and high.alchemy.score>low.alchemy.score,"monotonic scores %d" % id)
	for threshold: int in [3,4,5]:
		var totals: Array=[]
		for quote: Dictionary in [low,high]:
			var sum:=0
			for grade: int in quote.totals:
				if grade>=threshold:sum+=int(quote.totals[grade])
			totals.append(sum)
		check(totals[1]>=totals[0],"no regression in pair %d grade %d" % [id,threshold])
	print("CHAOS_PAIR ",id," ",scores," ",low.totals," ",high.totals)

func _tables(service: RefCounted) -> void:
	_compare(service,601,0,9,[21,30])
	_compare(service,423,6,7,[36,47])
	_compare(service,608,2,3,[32,43])
	var groups: Dictionary={}
	var results: Dictionary={}
	for row: Dictionary in service._pack.tables.AlchemyResult:
		var id:=int(row.ItemClassID)
		var key:=int(row.PriceLow)
		groups[key]=int(groups.get(key,0))+int(row.Probability)
		if results.has(id):continue
		results[id]=true
		var grant: Dictionary={"item_class_id":id,"amount":int(row.Amount),"bless_raw":int(row.BlessCode),"enchant":int(row.Enchant)}
		check(Trade.Owner._grant(world,world.inventory,world.item_instances,0,[grant],{"kind":"twilight_chaos_v1"}).ok,"stage result %d" % id)
	check(groups.size()==19 and results.size()==171 and service._pack.tables.AlchemyResult.size()==2496,"Base result coverage")
	for key: int in groups:check(groups[key]==Trade.A.PROBABILITY_TOTAL,"denominator %d" % key)

## The saved result by touches: beam, turning reel, stop, result, 확인.
func _roulette(output_id: int) -> void:
	var show: RefCounted=catalog.roulette
	if not check(show!=null and is_instance_valid(catalog._reel),"the original roulette opens on the saved result"):return
	var seen: Array=[show.phase()]
	for i: int in 4000:
		if show.phase()!=seen[-1]:seen.append(show.phase())
		if show.phase()=="spin":break
		await process_frame
	check(seen==["lead","start","spin"],"beam, flash, turning reel: "+str(seen))
	check(not hud.message_label.text.contains("획득") or not hud.message_label.is_visible_in_tree(),"the result is not told before the reel stops")
	var state: int=world.rng.state
	var file: String=FileAccess.get_sha256(world.save_path())
	await create_timer(1.0).timeout
	check(show.phase()=="spin","it turns until a touch")
	await press("touch")
	check(show.phase()=="stop","a touch slows it down")
	await press("touch")
	check(show.settled() and catalog._reel.playback_status().clip=="Roulette_Result_Loop","another touch goes to the result")
	check(Trade.D.row("ItemClass",output_id).size()>0 and catalog._won.contains(CHAOS.Identity.original_name(output_id)),"it names the granted item: "+catalog._won)
	await preload("res://tests/support/touch_calm.gd").wait(self)
	await press("_finish_roulette")
	check(catalog.roulette==null and catalog.member==CHAOS.ROOT and is_instance_valid(catalog.scene) and catalog.scene.is_visible_in_tree(),"확인 returns to the page")
	check(world.rng.state==state and FileAccess.get_sha256(world.save_path())==file,"the sequence rolls and saves nothing")
	# The same saved result once more, skipped by two quick taps where 확인 appears.
	await preload("res://tests/support/touch_calm.gd").wait(self)
	check(catalog._open_roulette({"item_class_id":output_id,"amount":1},[{"ItemClassID":output_id}]),"the reel opens again")
	var found: Dictionary=preload("res://scripts/ui/original_ui/source_main_named_tree.gd").locate(catalog._reel,catalog.roulette.names,"Btn_Confirm")
	var area: Control=found.player.source_nodes[found.offset].get_meta("source_button")._input_area
	var skipped: Dictionary=await DOUBLE_TAP.skip(self,world,controller.refine_window(),area.get_global_transform_with_canvas()*(area.size*0.5))
	check(DOUBLE_TAP.good(skipped) and catalog.roulette!=null and catalog.roulette.settled(),"two quick taps bring the result and do not press 확인: "+str(skipped))
	await preload("res://tests/support/touch_calm.gd").wait(self)
	await press("_finish_roulette")
	check(catalog.roulette==null,"확인 then closes it")

func exercise() -> void:
	var grants: Array=[]
	for id: int in [601,423,608]:
		grants.append({"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0})
	if not check(INV.commit(world,grants,{"kind":"qa_chaos_materials"}),"three physical materials"):return
	world.gold=1000000
	if not check(world._save_game_durable(true)==OK,"baseline"):return
	if not await menu("refine523") or not await press("_choose_chaos"):return
	catalog=controller.refine_window().chaos
	for entry: Dictionary in catalog._items:ids.append(entry.uid)
	if not check(ids.size()==3,"eligible physical items"):return
	var service: RefCounted=catalog._trade
	var saved:=FileAccess.get_sha256(world.save_path())
	var bag: Dictionary=world.inventory.duplicate(true)
	var items: Dictionary=world.item_instances.duplicate(true)
	var state: int=world.rng.state
	_tables(service)
	check(not service.quote(world,[ids[0],ids[0],ids[1]]).ok,"duplicate physical ID")
	if not await _select():return
	await press("_inspect",ids[0])
	check(catalog._selected.size()==2 and catalog._quote.is_empty(),"unregister disables transaction")
	await press("_inspect",ids[0])
	var quote: Dictionary=catalog._quote
	check(quote.ok and quote.alchemy.score==21 and quote.gold_cost==100000 and quote.pool.size()==134,"initial pool and price")
	check("100,000" in str(catalog.scene.source_nodes[6528].get_meta("source_text").source_lines),"source price label")
	if not await press("_odds"):return
	var seen: Dictionary={}
	for page: int in range(10):
		if not check(is_instance_valid(catalog.popup) and catalog.pictures==catalog._rows.size() and catalog.pictures>0,"probability icons"):return
		for i: int in range(catalog._rows.size()):
			var index: int=5*catalog._line+i
			check(int(quote.pool[index].ItemClassID)==catalog._rows[i],"same pool as draw")
			seen[index]=true
		if seen.size()==quote.pool.size():break
		await touch_at(catalog.scene,Vector2(0,155),Vector2(0,-300))
	check(seen.size()==134,"all probability rows reached by swipe")
	await press("_identify",str(catalog._rows[0]))
	await press("dismiss")
	if not await press("_review") or not await _acknowledge(false):return
	check(catalog._quote==quote and state==world.rng.state and saved==FileAccess.get_sha256(world.save_path()),"preview and cancel no save or RNG")
	for reason: String in ["lock","funds","stale","slots","weight","save"]:
		if not await press("_review"):return
		var key: String=items[ids[0]].name+"@@@"+ids[0]
		var locks: Dictionary=world.ui_preferences.get("item_locks",{}).duplicate()
		match reason:
			"lock":world.ui_preferences.item_locks={key:true}
			"funds":world.gold=99999
			"stale":world.item_instances[ids[1]].level=1
			"slots":
				for n: int in range(313):world.inventory["QA%d" % n]=1
			"weight":world.inventory["QA overload"]=100000000
			"save":
				world.equipment_collections.test_save_writer=func(_path: String,_payload: Dictionary) -> Error:
					writer_calls+=1
					return ERR_CANT_CREATE
		var before: Array=[world.inventory.duplicate(true),world.item_instances.duplicate(true),world.gold,world.rng.state]
		if not await _acknowledge(true):return
		world.equipment_collections.test_save_writer=Callable()
		check(before==[world.inventory,world.item_instances,world.gold,world.rng.state] and saved==FileAccess.get_sha256(world.save_path()),"unchanged on "+reason)
		world.ui_preferences.item_locks=locks
		world.gold=1000000
		world.inventory=bag.duplicate(true)
		world.item_instances=items.duplicate(true)
		await press("_close_requested")
		if not await menu("refine523") or not await press("_choose_chaos"):return
		catalog=controller.refine_window().chaos
		if not await _select():return
	check(writer_calls==1,"writer failed once")
	var rng:=RandomNumberGenerator.new()
	rng.state=world.rng.state
	var chosen:=Trade.A.roll(catalog._trade._pack,catalog._quote,rng)
	var output_id:=int(chosen.output.source_id)
	if not await press("_review"):return
	var callback: Callable=hud.get_node("Root/TwilightConfirmation")._callback
	if not await _acknowledge(true):return
	callback.call(1)
	check(world.rng.state==rng.state and world.gold==900000 and catalog._selected.is_empty(),"one charge and draw including delayed duplicate")
	for uid: String in ids:check(not world.item_instances.has(uid),"consumed physical material")
	var final_bag: Dictionary=world.inventory.duplicate()
	var final_instances: Dictionary=world.item_instances.duplicate(true)
	var credited:=false
	for uid: String in final_instances:
		if not items.has(uid) and final_instances[uid].record.get("source_item_class_id")==output_id:credited=true
	check(credited,"actual grant matches preview draw")
	await _roulette(output_id)
	await press("_close_requested")
	world._load_game(true)
	await frames(6)
	check(world.gold==900000 and world.inventory==final_bag and world.item_instances.keys().size()==final_instances.size(),"one transaction after reload")
	for uid: String in final_instances:check(world.item_instances.has(uid),"retained physical receipt")
	for uid: String in ids:check(not world.item_instances.has(uid),"no material resurrection")
	if not await menu("refine523") or not await press("_choose_order"):return
	check(controller.refine_window().chaos==null and controller.refine_window().is_open(),"order still reachable")
