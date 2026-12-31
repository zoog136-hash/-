extends "res://tests/chaos_trade_main_test.gd"
## Crafted equipment was refused by 용해, 질서/혼돈의 연금 and 연마 until its
## 제작 mark counted as plain (2026-12-30). Actual Main by touch: pieces made by
## the real recipes with real materials go through each window once. Only the
## chosen piece and its cost leave the bag, one result comes, nothing can be
## spent twice, and a reload shows the same bag.
const REFINE=preload("res://scripts/refine523/bless_refine523_service.gd")
const RULES=preload("res://scripts/refine523/bless_refine523_rules.gd")
const HONING=preload("res://scripts/honing/honing523_service.gd")
const CALM=preload("res://tests/support/touch_calm.gd")
const BRACELET: int=149343 # 완력의 팔찌 (영웅)
const BRACELET_RECIPE: String="patch523:143302"
const DAGGER: int=425 # 바람칼날의 단검 (신화), an ItemHoningEntity
const DAGGER_RECIPE: String="patch523:41122"
const PIECES: int=5

func exercise() -> void:
	world.level=90
	for made: int in PIECES:
		if not _craft(BRACELET_RECIPE,BRACELET):return
	if not _craft(DAGGER_RECIPE,DAGGER):return
	if not check(world._save_game_durable(true)==OK,"the crafted pieces are saved"):return
	world._load_game(true)
	await frames(6)
	if not check(_held(BRACELET).size()==PIECES and _held(DAGGER).size()==1,"reload keeps every crafted piece"):return
	if not await _chaos() or not await _order() or not await _dissolve():return
	await _hone()

func _held(id: int) -> Array:
	var found: Array=[]
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0))==id:found.append(uid)
	found.sort()
	return found

func _bag() -> Array:
	return [world.inventory.duplicate(true),world.item_instances.keys(),world.gold]

## The bag after a load is the bag that was saved.
func _reloaded(label: String) -> bool:
	var before: Array=_bag()
	world._load_game(true)
	await frames(6)
	var after: Array=_bag()
	before[1].sort();after[1].sort()
	return check(before==after,label+": reload shows the same bag")

func _craft(recipe: String, id: int) -> bool:
	var grants: Array=[]
	for slot: Dictionary in world.patch523_equipment.recipes[recipe].material_slots:
		var material: Dictionary=slot.candidates[0]
		if int(material.source_id)!=26:grants.append({"item_class_id":int(material.source_id),"amount":int(material.quantity),"bless_raw":1,"enchant":0})
	world.gold=600000000
	var before: Array=_held(id)
	if not check(INV.commit(world,grants,{"kind":"crafted_uses_test"}),"materials of "+recipe):return false
	var key: String=recipe
	world._patch523_craft_requested(key,1)
	return check(_held(id).size()==before.size()+1,"crafted %d (%s)" % [id,hud.message_label.text])

func _chaos() -> bool:
	var all: Array=_held(BRACELET)
	ids=all.slice(0,3)
	world.gold=1000000
	if not await menu("refine523") or not await press("_choose_chaos"):return false
	catalog=controller.refine_window().chaos
	if not await _select():return false
	var rng:=RandomNumberGenerator.new()
	rng.state=world.rng.state
	var output: Dictionary=Trade.A.roll(catalog._trade._pack,catalog._quote,rng).output
	var before: Array=world.item_instances.keys()
	var counted: int=int(world.inventory[world.item_instances[ids[0]].name])
	var item: String=str(world.item_instances[ids[0]].name)
	var cost: int=int(catalog._quote.gold_cost)
	if not await press("_review"):return false
	var callback: Callable=hud.get_node("Root/TwilightConfirmation")._callback
	if not await _acknowledge(true):return false
	callback.call(1)
	var left: Array=before.filter(func(uid: String) -> bool:return uid not in ids)
	var gained: Array=world.item_instances.keys().filter(func(uid: String) -> bool:return not before.has(uid))
	var again: int=1 if int(output.source_id)==BRACELET else 0
	check(world.item_instances.keys().filter(func(uid: String) -> bool:return before.has(uid))==left and int(world.inventory.get(item,0))==counted-3+again and world.gold==1000000-cost,"혼돈의 연금 takes exactly the three chosen pieces and its fee once")
	check(gained.size()==1 and int(world.item_instances[gained[0]].record.source_item_class_id)==int(output.source_id),"혼돈의 연금 gives one result")
	check(not catalog._trade.quote(world,ids).get("ok",false),"spent pieces are not taken again")
	await _roulette(int(output.source_id))
	await press("_close_requested")
	return await _reloaded("혼돈의 연금")

func _seed(chance: int, scale: int) -> void:
	for value: int in 100000:
		var rng:=RandomNumberGenerator.new()
		world.rng.seed=value
		rng.state=world.rng.state
		if rng.randi_range(0,scale-1)<chance:return

func _order() -> bool:
	var uid: String=_held(BRACELET)[0]
	var plan: Dictionary=preload("res://scripts/refine523/order_equipment.gd").recipe(world,uid)
	if not check(plan.get("ok",false),"질서의 연금 takes a crafted piece: "+str(plan.get("reason",""))):return false
	var powder: int=int(plan.entry.input.MinAmount)
	if not check(INV.commit(world,[{"item_class_id":RULES.ADVANCED_BLESS_POWDER_ITEM,"amount":powder*2,"bless_raw":1,"enchant":0}],{"kind":"crafted_uses_test"}),"powder for two attempts"):return false
	world.gold=int(plan.entry.cost)*2
	if not await menu("refine523") or not await press("_choose_order"):return false
	var window: RefCounted=controller.refine_window()
	for index: int in 12:
		if window.selected()==uid:break
		var slot: Control=find_button(hud,"_slot_pressed","[%d]" % index)
		if slot==null:break
		await tap(slot,"질서의 연금 slot")
	if not check(window.selected()==uid,"the crafted piece is chosen by touch"):return false
	var before: Array=world.item_instances.keys()
	_seed(int(plan.entry.input.MinProbability),RULES.SCALE)
	if not await press("_refine_requested"):return false
	var dialog: Control=hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(dialog),"질서의 연금 asks first"):return false
	var callback: Callable=dialog._callback
	if not await tap(dialog.confirm_button,"질서의 연금 확인"):return false
	callback.call(1)
	var result: Dictionary=window.last_result.get("refine",{})
	var gained: Array=world.item_instances.keys().filter(func(id: String) -> bool:return not before.has(id))
	check(result.get("success",false) and not world.item_instances.has(uid) and gained.size()==1 and int(world.item_instances[gained[0]].record.source_item_class_id)==int(result.output_item_class_id),"질서의 연금 changes one piece into one result")
	check(int(REFINE.powder_owned(world).total)==powder and world.gold==int(plan.entry.cost),"질서의 연금 pays its powder and fee once")
	check(not REFINE.equipment(world,uid).get("ok",false),"the spent piece is not taken again")
	hud._close_workspace()
	controller.close_feature_windows()
	return await _reloaded("질서의 연금")

func _dissolve() -> bool:
	await CALM.wait(self)
	var uid: String=_held(BRACELET)[0]
	var reference: String=str(world.item_instances[uid].name)+"@@@"+uid
	var quote: Dictionary=REFINE.dissolve_quote(world,[uid])
	if not check(quote.get("ok",false),"용해 takes a crafted piece: "+str(quote.get("reason",""))):return false
	var before: Array=world.item_instances.keys()
	var powder: int=int(REFINE.stacks_of(world,int(quote.output_item_class_id)).total)
	hud._navigate("inventory")
	await frames(15)
	var view: RefCounted=controller._inventory_view
	hud.lineage_inventory_ui.selected_item=""
	view._chrome.refresh_selected_controls(view._inventory_scene)
	await frames()
	if not await press("start_multi"):return false
	if not await tap(view._hits.get(reference,{}).get("control"),"the crafted piece in the bag"):return false
	if not await press("dissolve_checked"):return false
	var popup: RefCounted=controller._dissolve_popup
	if not check(popup._uids==[uid],"the confirmation holds the crafted piece"):return false
	if not await press("_confirm"):return false
	var kept: Array=before.filter(func(id: String) -> bool:return id!=uid)
	check(kept.all(func(id: String) -> bool:return world.item_instances.has(id)) and not world.item_instances.has(uid),"용해 takes only that piece")
	check(int(REFINE.stacks_of(world,int(quote.output_item_class_id)).total)==powder+int(quote.total),"용해 gives its powder once")
	check(not REFINE.dissolve(world,[uid]).get("ok",false),"a dissolved piece cannot be dissolved again")
	hud._close_workspace()
	controller.close_inventory()
	return await _reloaded("용해")

func _hone() -> void:
	await CALM.wait(self)
	var uid: String=_held(DAGGER)[0]
	world.item_instances[uid]["level"]=7 # 연마 starts at +7
	var rule: Dictionary=HONING.entry(DAGGER,7)
	var grants: Array=[]
	for cost: Dictionary in rule.costs:grants.append({"item_class_id":int(cost.item_class_id),"amount":int(cost.amount)*2,"bless_raw":1,"enchant":0})
	if not check(INV.commit(world,grants,{"kind":"crafted_uses_test"}),"연마 materials for two attempts"):return
	if not await menu("forge523"):return
	var window: RefCounted=controller.feature_window("forge")
	if not check(window!=null and window.is_open(),"the original 대장간"):return
	for index: int in 12:
		if window.selected==uid:break
		var slot: Control=find_button(hud,"_entry_pressed","[%d]" % index)
		if slot==null:break
		await tap(slot,"대장간 slot")
	if not check(window.selected==uid,"the crafted weapon is chosen by touch"):return
	var before: Array=world.item_instances.keys()
	_seed(int(rule.probability),HONING.SCALE)
	if not await press("_hone"):return
	var dialog: Control=hud.get_node_or_null("Root/TwilightConfirmation")
	if not check(is_instance_valid(dialog),"연마 asks first"):return
	var callback: Callable=dialog._callback
	for page: int in dialog._pages.size():
		if not await tap(dialog.confirm_button,"연마 확인"):return
	callback.call(1)
	check(world.item_instances.has(uid) and world.item_instances[uid].get("honing",{}).get("epithet_id")==int(rule.epithet.id) and before.all(func(id: String) -> bool:return world.item_instances.has(id)),"연마 marks the crafted weapon and keeps every item")
	for cost: Dictionary in rule.costs:check(int(REFINE.stacks_of(world,int(cost.item_class_id)).total)==int(cost.amount),"연마 pays %d once" % int(cost.item_class_id))
	check(HONING.quote(world,uid).get("code")=="honed" and REFINE.equipment(world,uid).get("code")=="extra_record","a honed weapon is not taken again")
	await _reloaded("연마")
	check(world.item_instances[uid].get("honing",{}).get("epithet_id")==int(rule.epithet.id),"reload keeps the 연마")
