extends SceneTree
## A craft weighs its materials and results as the bag does: the original
## fractions are added up and rounded once. The whole points of 10,000 약탈한
## 황금 (0.31 each) once outweighed the bag that held them, and the starting
## bag was refused with 무게 for 78 recipes. Actual Main, every recipe.
const PRESENCE=preload("res://tests/pack_presence.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const MARKER="CRAFT_BAG_WEIGHT_RESULT"
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const INVENTORY=preload("res://scripts/loot/patch523_item_inventory.gd")
## 가죽 weighs 0.30; 212671 is a box of one weapon.
const LIGHT: int=366
const BOX: int=212671
const FILLER="무게 시험 추"
const REFUSED="제작 결과를 보관할 무게가 부족합니다"
const HOME={"ServiceRegionCode":"KR","WorldNo":1}
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var book: Object

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CRAFT_BAG_WEIGHT_FAIL: ",label)
	return ok

func _initialize() -> void:
	if PRESENCE.absent(self,MARKER,"every craft in the starting bag of actual Main"):return
	run.call_deferred()

## The starting bag with exactly one craft's materials; `turn` picks the
## substitute of every slot.
func prepared(recipe: Dictionary, turn: int) -> Dictionary:
	var choices: Dictionary={}
	for slot: Dictionary in recipe.get("material_slots",[]):choices[str(int(slot.slot_index))]=int(slot.candidates[turn%slot.candidates.size()].row_id)
	var resolved: Dictionary=book.material_selection(recipe.id,choices).get("recipe",{})
	if resolved.is_empty():return {}
	var bag: Dictionary=world.inventory.duplicate()
	var instances: Dictionary=world.item_instances.duplicate()
	var next: int=900001
	for material: Dictionary in resolved.materials:
		if material.get("wallet",false) and str(material.source_id)=="26":continue
		var key: String=book.ownership_key(material)
		bag[key]=int(bag.get(key,0))+int(material.quantity)
		if not material.physical:continue
		for _i: int in int(material.quantity):
			var record: Dictionary=book.record(str(material.source_id))
			record["bless_state"]="blessed" if int(material.bless_code)==2 else "normal"
			if record.get("source_m_native_item",false):record["source_bless_raw"]=int(material.bless_code)
			instances[str(next)]={"name":material.item,"record":record,"sourceId":record.sourceId,"level":int(material.level),"element":"","element_level":0,"bless_state":record.bless_state,"source_bless_code":int(material.bless_code)}
			next+=1
	return {"bag":bag,"instances":instances,"next":next,"choices":choices,"gold":book.recipe_cost(resolved,1)}

func units(bag: Dictionary) -> int:
	return world.carried_weight.total(bag,world.item_weight_index)

func craft(id: String, state: Dictionary, capacity: int, roll: int) -> Dictionary:
	var context: Dictionary={"level":100,"usage":{},"now":int(Time.get_unix_time_from_system()),"server_profile":HOME,"awakening_world":world,"source_recipe_id":id,"carried_units":units(state.bag)}
	return book.execute(id,1,state.bag,state.gold,world._patch523_craft_items_for_recipe(id),state.instances,{},world.carried_weight.points(units(state.bag)),capacity,state.next,{},state.choices,roll,context)

func run() -> void:
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer=-100000
	if check(QA.enter_game(world),"actual Main starts"):
		for _i: int in 10:await process_frame
		book=world.patch523_equipment
		every_recipe()
		await real_craft()
		await other_owners()
	print(MARKER," ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	world.queue_free()
	for _i: int in 3:await process_frame
	quit(0 if failures.is_empty() else 1)

func every_recipe() -> void:
	var capacity: int=world._carrying_capacity()
	var tried: int=0
	var made: int=0
	var rounded: int=0
	var others: Dictionary={}
	var wrong: Array=[]
	var limits: int=0
	for id: String in book.recipes:
		var recipe: Dictionary=book.recipes[id]
		var turns: int=1
		for slot: Dictionary in recipe.get("material_slots",[]):turns=maxi(turns,slot.candidates.size())
		for turn: int in turns:
			var state: Dictionary=prepared(recipe,turn)
			if state.is_empty():continue
			tried+=1
			# Room for anything first: what the craft leaves is the reference.
			var done: Dictionary=craft(id,state,1<<30,0)
			if not done.get("ok",false):
				var reason: String=str(done.get("reason",""))
				others[reason.get_slice(":",0).left(30)]=int(others.get(reason.get_slice(":",0).left(30),0))+1
				if reason==REFUSED:wrong.append([id,turn])
				continue
			made+=1
			var after: int=units(done.inventory)
			if int(done.new_weight)!=world.carried_weight.points(after):wrong.append([id,turn,"weight",done.new_weight,world.carried_weight.points(after)])
			var spent: int=0
			for key: String in done.materials:spent+=int(done.materials[key])*maxi(0,int(world.item_weight_index.get(key,3)))
			if spent>world.carried_weight.points(units(state.bag)):rounded+=1
			if not craft(id,state,capacity,0).get("ok",false):wrong.append([id,turn,"refused in the starting bag"])
			if turn>0:continue
			# The limit itself: the heaviest result fits, one point less does not.
			var most: int=after
			var drawn: Dictionary=done.selected_output
			for outcome: Dictionary in recipe.get("outcomes",[]):
				if outcome.get("empty_result",false):continue
				var bag: Dictionary=done.inventory.duplicate()
				if not drawn.get("empty_result",false):bag[book.ownership_key(drawn)]=int(bag.get(book.ownership_key(drawn),0))-int(done.result_quantity)
				bag[book.ownership_key(outcome)]=int(bag.get(book.ownership_key(outcome),0))+int(outcome.quantity)
				most=maxi(most,units(bag))
			var limit: int=world.carried_weight.points(most)
			limits+=1
			if not craft(id,state,limit,0).get("ok",false) or str(craft(id,state,limit-1,0).get("reason",""))!=REFUSED:wrong.append([id,"limit",limit])
	evidence["recipes"]={"all":book.recipes.size(),"tried":tried,"made":made,"rounded_outweighs_bag":rounded,"limits":limits,"other_reasons":others}
	check(made>1000 and limits>1000 and rounded>=70,"the recipes are really crafted: %s"%[evidence.recipes])
	check(wrong.is_empty(),"nothing fails for 무게 in the starting bag, the limit holds, new_weight is the bag's: %d %s"%[wrong.size(),wrong.slice(0,12)])

## 해적의 갑옷 by the player's own path, saved, and the bag weighed again.
func real_craft() -> void:
	var id: String=""
	for key: String in book.recipes:
		if str(book.recipes[key].result.item).begins_with("해적의 갑옷"):id=key
	if not check(not id.is_empty(),"해적의 갑옷 has a recipe"):return
	var made_name: String=book.recipes[id].result.item
	var state: Dictionary=prepared(book.recipes[id],0)
	world.level=maxi(world.level,int(book.recipes[id].get("craft_conditions",{}).get("min_level",0)))
	world.inventory=state.bag
	world.item_instances=state.instances
	world.gold=state.gold
	world.mark_ownership_changed()
	world.patch523_material_choices[id]=state.choices
	var quote: Dictionary=world._craft_quote(id,1)
	check(quote.get("ok",false),"해적의 갑옷 is quoted: "+str(quote.get("reason","")))
	var held: Dictionary=world.inventory.duplicate()
	var made: int=world.crafting_log.size()
	world._craft_requested(id,1)
	check(world.crafting_log.size()==made+1 and int(world.inventory.get(made_name,0))==int(held.get(made_name,0))+1,"해적의 갑옷 is made: "+str(world.hud.message_label.text))
	check(int(quote.get("new_weight",-1))==world._inventory_total_weight() and world._inventory_total_weight()==world._inventory_total_weight_uncached(),"the quoted weight is the bag's: %s %d"%[quote.get("new_weight",-1),world._inventory_total_weight()])
	evidence["pirate"]=[id,made_name,quote.get("new_weight",-1)]
	await process_frame

func grant(id: int, amount: int) -> bool:
	return INVENTORY.commit(world,[{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})

func reference_of(id: int) -> String:
	var name: String=str(world.source_item_record(id).name)
	for uid: String in world.item_instances:
		if str(world.item_instances[uid].get("name",""))==name:return name+"@@@"+uid
	return name

## Fills the bag until exactly `room` points stay free.
func leave(room: int) -> void:
	world.item_weight_index[FILLER]=1
	world.inventory.erase(FILLER)
	var free: int=world._carrying_capacity()-world._inventory_total_weight_uncached()-room
	if free>0:world.inventory[FILLER]=free
	world.mark_ownership_changed()

## 거래소, 줍기 and a box's reward commit accept what exactly fits, by the same
## fractions, refuse one point more without a change, and leave the weight the
## bag really has. (The bag's own box prompt opens above the limit on purpose:
## carried_weight523.box_refusal.)
func other_owners() -> void:
	world.level=90
	world.field_population.set_process(false)
	world.player.set_physics_process(false)
	world.player.auto_enabled=false
	world._clear_monsters()
	world._clear_drops()
	world.inventory.clear()
	world.item_instances.clear()
	world.equipped_items.clear()
	world.gold=0
	world.crafting_log.clear()
	world.mark_ownership_changed()
	var leather: String=str(world.source_item_record(LIGHT).name)
	var each: int=world.carried_weight.unit(leather,world.item_weight_index)
	check(each>0 and world.carried_weight.points(each*1000)<1000,"one weighs less than the point it is rounded to: %d / %d"%[each,world.carried_weight.scale])
	# 거래소
	world.inventory["다이아"]=1000
	var need: int=world.carried_weight.points(each*1000)
	for spare: int in [0,-1]:
		leave(need+spare)
		var lot: Dictionary=world.stage_source_item_grants([{"item_class_id":LIGHT,"amount":1000,"bless_raw":1,"enchant":0}],{"kind":"trade523_local","bundle_price":10})
		check(lot.get("ok",false)==(spare==0),"거래소: 1,000 at %d points of room for %d: %s"%[need+spare,need,lot.get("error","")])
		if lot.get("ok",false):check(world.carried_weight.points(units(lot.overrides.inventory))==world._carrying_capacity(),"거래소: the bought bag is exactly full")
	# 줍기 of a pile the player put down
	world.inventory.erase(FILLER)
	if not check(grant(LIGHT,1000),"1,000 가죽: "+str(world.hud.message_label.text)):return
	if not check(world._drop_inventory_reference(reference_of(LIGHT),world.player.global_position+Vector2(40,10),1000) and int(world.inventory.get(leather,0))==0,"put down: "+str(world.hud.message_label.text)):return
	for _i: int in 20:await process_frame
	await create_timer(float(world.ground_loot.MIN_VISIBLE_MS+50)/1000.0).timeout
	for spare: int in [-1,0]:
		leave(need+spare)
		var before: Dictionary=world.inventory.duplicate()
		var taken: bool=false
		var said: String=""
		for id: String in world.ground_loot.records.keys():
			var record: Dictionary=world.ground_loot.records[id]
			if str(record.get("item_name",""))!=leather:continue
			world.player.global_position=Vector2(float(record.position[0]),float(record.position[1]))
			taken=world._collect_ground_drop(world.ground_loot.views[id])
			said=str(world.hud.message_label.text)
		check(taken==(spare==0) and int(world.inventory.get(leather,0))==(1000 if spare==0 else 0),"줍기: 1,000 at %d points of room for %d: %s"%[need+spare,need,said])
		if spare<0:check(said.contains("무게") and world.inventory==before,"줍기: refused for 무게 without a change")
	check(world._inventory_total_weight()==world._carrying_capacity() and world._inventory_total_weight()==world._inventory_total_weight_uncached(),"줍기: the bag is exactly full")
	# 상자
	world.inventory.erase(FILLER)
	if not check(grant(BOX,1),"one box: "+str(world.hud.message_label.text)):return
	var box: String=reference_of(BOX)
	var box_name: String=box.get_slice("@@@",0)
	var reward: String=str(world.source_item_record(212661).name)
	var after: Dictionary=world.inventory.duplicate()
	after.erase(box_name)
	after[reward]=int(after.get(reward,0))+1
	var grows: int=world.carried_weight.points(units(after))-world._inventory_total_weight_uncached()
	for spare: int in [-1,0]:
		leave(grows+spare)
		var before: Dictionary=world.inventory.duplicate()
		var uid: String=box.get_slice("@@@",1)
		var owned: Dictionary=STACK.proof(world,uid)
		var said: Dictionary=STACK.use_bag(world,uid,owned,owned.record,STACK.profile(owned.record).spec)
		check((int(world.inventory.get(box_name,0))==0)==(spare==0) and int(world.inventory.get(reward,0))==(1 if spare==0 else 0),"상자: at %d points of room for %d: %s"%[grows+spare,grows,said.get("reason",said.get("message",""))])
		if spare<0:check(world.inventory==before,"상자: refused without a change")
	check(world._inventory_total_weight()==world._carrying_capacity() and world._inventory_total_weight()==world._inventory_total_weight_uncached(),"상자: the bag is exactly full")
