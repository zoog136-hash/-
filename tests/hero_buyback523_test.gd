extends "res://tests/store_sell523_test.gd"
const BUYBACK=preload("res://scripts/exchange/hero_buyback523.gd")
const MARKET=preload("res://scripts/exchange/trade523_market.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const SUPPLY=preload("res://scripts/loot/patch523_item_inventory.gd")
const DROP=preload("res://scripts/loot/patch523_monster_drops.gd")
const NAMED=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
var sales: Array=[]

func run() -> void:
	for sample: Array in [[100,90],[11,9],[1,0],[0,0]]:
		var unit:=BUYBACK.unit_for(sample[0],MARKET.local_lot(100,sample[0]))
		check(unit==sample[1] and BUYBACK.payment(unit,7,0)==int(sample[1])*7,"unit first %d"%sample[0])
	for price: float in [0.1,1.0,1.2,11.0,100.0,9999.0,999999.0,99999999.0]:
		for size: int in [1,2,100,99999]:
			var lot:=MARKET.local_lot(size,price)
			check(BUYBACK.unit_for(price,lot)*int(lot.size)<=int(lot.price),"no profit on repurchase")
	check(BUYBACK.payment(90,3,MARKET.LIMIT-270)==270 and BUYBACK.payment(90,3,MARKET.LIMIT-269)==0,"exact integer cap")
	check(not BUYBACK.eligible(3) and not BUYBACK.eligible(6) and BUYBACK.eligible(4) and BUYBACK.eligible(5) and BUYBACK.eligible(32) and BUYBACK.eligible(52),"not a numeric grade threshold")
	if OS.get_cmdline_user_args().has("--hero-sale"):check(not SOURCE.not_installed(),"mounted archive required")
	if not SOURCE.not_installed():
		root.size=Vector2i(1280,720)
		var w: Node=load("res://Main.tscn").instantiate()
		root.add_child(w)
		w.set_process(false)
		w.save_timer=-100000
		check(QA.enter_game(w,"기사"),"isolated Main")
		w.field_population.set_process(false)
		w.player.set_physics_process(false)
		w._clear_monsters()
		w._clear_drops()
		for frame in 120:
			if w.hud.original_main_ui_controller!=null and w.loading_readiness().get("ready",false):break
			await process_frame
		var examples:=census(w)
		if check(is_instance_valid(w.hud.original_main_ui_controller),"original UI controller") and check(examples.has("gear") and examples.has("stack"),"two original goods"):
			await mounted(w,examples)
		w.queue_free()
		await process_frame
	print("HERO_BUYBACK_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},not SOURCE.not_installed(),"hero inventory through original NPC calculator")))
	quit(0 if failures.is_empty() else 1)

func census(w: Node) -> Dictionary:
	var audit:=BUYBACK.new()
	var totals: Dictionary={}
	var seen: Dictionary={}
	var examples: Dictionary={}
	var categories: Dictionary={}
	for row: Dictionary in SOURCE.rows("ItemCategory"):categories[int(row.ID)]=row
	for item: Dictionary in w.catalog_db["아이템"]:
		var id:=int(item.get("source_item_class_id",0))
		if id<=0 or seen.has(id):continue
		seen[id]=true
		var raw: Dictionary=SOURCE.row("ItemClass",id)
		var grade:=int(raw.get("GradeID",-1))
		if not BUYBACK.eligible(grade) or raw.get("TestItem")!=false or BUYBACK.RETIRED.item(id):continue
		var gear:=DROP.equipment(item)
		var ref:=audit.buyback_reference(w,raw,1,gear)
		var category: Dictionary=categories.get(int(raw.CategoryID),{})
		var tag:=str(raw.get("Name",""))+str(category.get("Name",""))
		var kind: String="gear" if gear else "card" if tag.contains("카드") or tag.contains("Card") else "box" if tag.contains("상자") or tag.contains("Box") else "consumable" if category.get("IsConsumable")==true else "other"
		var key: String="%d/%s"%[grade,kind]
		var row: Array=totals.get_or_add(key,[0,0,0,0,0])
		row[0]+=1
		if raw.get("IsTradable")!=true:row[1]+=1
		if ref.is_empty():
			row[2]+=1
			continue
		if ref.unit<=0:
			row[3]+=1
			continue
		row[4]+=1
		check(int(ref.unit)*int(ref.lot.size)<=int(ref.lot.price),"capped resale #%d"%id)
		var family: String="gear" if gear else "stack"
		if examples.has(family) or not gear and int(raw.get("MaxStackAmount",0))<4:continue
		var input: Dictionary={"item_class_id":id,"amount":1 if gear else 4,"bless_raw":1,"enchant":0}
		if not SUPPLY.quote_grant(w,input).get("ok",false):continue
		var candidate:=SUPPLY.stage(w,[input],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
		if not candidate.get("ok",false):continue
		for entry: Dictionary in candidate.overrides.item_instances.values():
			if entry.get("record",{}).get("source_item_class_id")==id and (gear or entry.has(BUYBACK.STACK.RECEIPT)):
				examples[family]=input
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"sale.grades","counts":totals,"examples":examples}))
	return examples

func mounted(w: Node, examples: Dictionary) -> void:
	if w.field_map==null:
		w.field_map=PlayableField.new()
		w.field_map.data={"npc_spawn":[]}
	var general: Dictionary={}
	for npc: Dictionary in w.field_map.data.get("npc_spawn",[]):
		if "buyback" in npc.get("source523_actions",[]) and "shop" not in npc.source523_actions:
			general=npc
			break
	if general.is_empty():
		for class_id: int in [27,58]:
			var source: Dictionary=TOWN._first("EarthObjectClass",class_id)
			var title: Dictionary=TOWN._first("DescData_Korean",int(source.get("DescID",0)))
			var display: Dictionary=TOWN.display_name(str(title.get("Description","")))
			if not str(display.display).contains("잡화상인"):continue
			var position: Vector2=w.player.global_position
			general={"id":"m523npc:qa-"+str(class_id),"name":display.display,"source523_earth_object_class_id":class_id,"source523_actions":TOWN.actions_for_class(class_id),"position":[position.x,position.y]}
			w.field_map.data.npc_spawn.append(general)
			break
	if not check(not general.is_empty(),"original buyback or general merchant"):return
	w.inventory={"다이아":13}
	w.item_instances={}
	w.equipped_items={}
	var issued:=SUPPLY.stage(w,[examples.gear,examples.stack],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not check(issued.get("ok",false),"issue original gear and stack"):return
	if not check(w._save_game_durable(true,issued.overrides)==OK,"save prepared stock"):return
	w.inventory=issued.overrides.inventory
	w.item_instances=issued.overrides.item_instances
	w.gold=issued.overrides.gold
	w.player.global_position=Vector2(float(general.position[0])+38.0,float(general.position[1]))
	w._visit_placed_town_npc(general)
	for frame: int in 4:await process_frame
	var window: RefCounted=w.hud.original_main_ui_controller._store_window
	if not check(window!=null and window.is_open() and window.sells(),"open NPC Store_All"):return
	if window._tab.is_empty():
		var found:=NAMED.locate(window._scene,window._last_out,STORE.P_BAG+"Tab/Btn_All_Off")
		if not check(found.ok,"all tab"):return
		await _tap(PURCHASE.button_point(found.player.source_nodes[found.offset]))
	for family: String in ["gear","stack"]:
		var id:=int(examples[family].item_class_id)
		var index: int=-1
		var uid: String=""
		for i: int in window.bag_rows().size():
			var held: Dictionary=window.bag_rows()[i]
			var physical: Dictionary=w.item_instances.get(held.instance_id,{})
			if physical.get("record",{}).get("source_item_class_id")==id:
				index=i
				uid=held.instance_id
				break
		if not check(index>=0 and index<4,"first visible row "+family):return
		var name: String=w.item_instances[uid].name
		var row: Dictionary=window.bag_rows()[index]
		var quantity:=1 if family=="gear" else 2
		var q: Dictionary=window._diamonds.quote(w,row,quantity)
		if not check(q.get("ok",false),"quote "+family+" "+str(q.get("reason",""))):return
		var record: Dictionary=w.item_instances[uid].record
		var raw: Dictionary=SOURCE.row("ItemClass",id)
		var equipped_kind: bool=DROP.equipment(record)
		if not check(equipped_kind==(family=="gear") and int(q.grade)==int(raw.GradeID) and BUYBACK.eligible(q.grade),"actual class and original grade "+family):return
		var base: Dictionary=window._diamonds.buyback_reference(w,raw,int(q.bless),equipped_kind)
		if not check(base.has("reference") and base.reference>0,"market basis "+family):return
		var expected_unit: int=floori(float(base.reference)*9.0/10.0)
		if not check(expected_unit>0 and q.unit==expected_unit and q.payment==expected_unit*quantity,"90% of the market unit, then multiply "+family):return
		var point:=PURCHASE.button_point(_slot_button(window._bag.content.get_child(0),index))
		if not check(point.is_finite(),"live button"):return
		var gold: int=w.gold
		var balance:=int(w.inventory["다이아"])
		var stock:=int(w.inventory[name])
		w.ui_preferences.item_locks[name+"@@@"+uid]=true
		await _tap(point)
		check(not window.calculator.is_open(),"locked physical")
		w.ui_preferences.item_locks.erase(name+"@@@"+uid)
		if family=="gear":
			w.equipped_items.weapon={"instance_id":uid}
			await _tap(point)
			check(not window.calculator.is_open(),"equipped")
			w.equipped_items.clear()
		await _tap(point)
		if not check(window.calculator.is_open(),"quantity keypad "+family):return
		await _tap(PURCHASE.keypad_point(window.calculator,"Btn_Cancel"))
		for accept: bool in [false,true]:
			await _tap(point)
			if not check(window.calculator.is_open(),"reopen keypad"):return
			await _tap(PURCHASE.keypad_point(window.calculator,"Nd_Keypad/Btn_No_%d"%quantity))
			await _tap(PURCHASE.keypad_point(window.calculator,"Btn_Select"))
			var dialog: Control=w.hud.get_node_or_null("Root/TwilightConfirmation")
			if not check(dialog!=null and dialog.get("confirm_button")!=null,"original amount confirmation"):return
			check(int(w.inventory[name])==stock and int(w.inventory["다이아"])==balance,"cancel and preview have no debit")
			var control: Control=dialog.confirm_button if accept else dialog.cancel_button
			var at: Vector2=control.get_global_transform_with_canvas()*(control.size*0.5)
			await _tap(at)
			if accept:
				for page in 4:
					if not is_instance_valid(dialog) or not dialog.visible:break
					await _tap(at)
				await _tap(at)
		var after:=balance+quantity*expected_unit
		if not check(int(w.inventory.get(name,0))==stock-quantity and int(w.inventory["다이아"])==after and w.gold==gold,"one payout "+family+" "+str(window.last_sale.get("reason",""))):return
		check(not window._diamonds.execute(w,row,q).ok,"stale quote rejected")
		sales.append([id,quantity,q.unit,after,q.grade,equipped_kind,base.reference])
		if family=="stack":
			var next_row: Dictionary={}
			for remaining: Dictionary in window.bag_rows():
				if remaining.instance_id==uid:next_row=remaining
			if not check(not next_row.is_empty(),"two units remain"):return
			var final: Dictionary=window._diamonds.quote(w,next_row,1)
			_failed_sale(w,window,next_row,final,name,uid,after)
			window.close()
			w._load_game(true)
			check(w.inventory.get(name)==1 and int(w.inventory["다이아"])==after+int(final.payment) and w.item_instances.has(uid),"the reload keeps exactly the three paid units")
			_changed_file(w,window,name,uid)
	print("SHOP_LIST_BENCH ",JSON.stringify({"scope":"sale.touch","sales":sales}))

## A write that fails with the save file untouched refuses the sale and nothing
## else (save_refusal_recovers_main_test): the same sale then goes through once.
func _failed_sale(w: Node,window: RefCounted,row: Dictionary,quoted: Dictionary,name: String,uid: String,diamonds: int) -> void:
	var file: String=FileAccess.get_sha256(w.save_path())
	var bag: Dictionary=w.inventory.duplicate(true)
	var writes: Array[int]=[0]
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary)->Error:
		writes[0]+=1
		return ERR_CANT_CREATE
	var failed: Dictionary=window._diamonds.execute(w,row,quoted)
	w.equipment_collections.test_save_writer=Callable()
	check(writes[0]>0 and not failed.ok,"a failed write refuses the sale: "+str(failed.get("reason","")))
	check(w.inventory==bag and w.inventory[name]==2 and w.item_instances.has(uid),"the refused sale keeps the bag")
	check(int(w.inventory["다이아"])==diamonds,"the refused sale pays no diamonds")
	check(FileAccess.get_sha256(w.save_path())==file,"the refused sale leaves the save file as it was")
	check(not w.source_shop.save_blocked and w.patch523_owner_state_problem.is_empty(),"the shop goes on after it")
	var sold: Dictionary=window._diamonds.execute(w,row,quoted)
	check(sold.ok and w.inventory.get(name)==1 and int(w.inventory["다이아"])==diamonds+int(quoted.payment),"then the same sale pays: "+str(sold.get("reason","")))
	check(FileAccess.get_sha256(w.save_path())!=file,"and is on the disk")
	check(not window._diamonds.execute(w,row,quoted).ok and w.inventory.get(name)==1 and int(w.inventory["다이아"])==diamonds+int(quoted.payment),"once")

## A write that changed the file and still reports an error may have paid: the
## shop stops until a reload, whatever the live bag says.
func _changed_file(w: Node,window: RefCounted,name: String,uid: String) -> void:
	var row: Dictionary={}
	for held: Dictionary in window.bag_rows():
		if held.instance_id==uid:row=held
	if not check(not row.is_empty(),"the last unit is listed"):return
	var quoted: Dictionary=window._diamonds.quote(w,row,1)
	if not check(quoted.get("ok",false),"the last unit has a price: "+str(quoted.get("reason",""))):return
	var diamonds: int=int(w.inventory["다이아"])
	var file: String=FileAccess.get_sha256(w.save_path())
	w.equipment_collections.test_save_writer=func(target: String,data: Dictionary)->Error:
		var out:=FileAccess.open(target,FileAccess.WRITE)
		out.store_string(JSON.stringify(data))
		out.close()
		return ERR_CANT_CREATE
	var unsure: Dictionary=window._diamonds.execute(w,row,quoted)
	w.equipment_collections.test_save_writer=Callable()
	check(not unsure.ok and FileAccess.get_sha256(w.save_path())!=file and w.source_shop.save_blocked,"a failure that changed the file stops the shop: "+str(unsure.get("reason","")))
	check(not window._diamonds.execute(w,row,quoted).ok and w.inventory.get(name)==1 and int(w.inventory["다이아"])==diamonds,"no second sale before a reload")
	w._load_game(true)
	check(not w.source_shop.save_blocked and not w.inventory.has(name) and int(w.inventory["다이아"])==diamonds+int(quoted.payment),"the reload takes the written sale, paid once")
