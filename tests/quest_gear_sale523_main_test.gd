extends "res://tests/quest_gear_dispose523_main_test.gd"
## User report "퀘스트보상 장비들은 삭제도 판매도 안되고", held "[원본 보상]" gear that
## was never worn. Original 523 pack, actual Main:
## - a class with an original BuyList row sells at exactly that price at the NPC
##   (real touches), on the sale screen and by registered automatic / schedule
##   sale, with the reward-ledger debit deletion books; a class without a row is
##   not listed, not sold, but deletable;
## - no adena loop: a sold reward is never granted again, also after reload and
##   for repeatable quests; a failed save changes nothing;
## - automatic sale touches it only after the player registered that piece;
## - an older record whose grant can no longer be proven can be deleted (only
##   that piece, quest state untouched) and never sold.
## - a load makes a provable held piece ordinary quest gear (사용자 보고 2027-01-01):
##   the same class, still sold at the original price only for adena.
## Without the pack: SKIPPED (not a pass).
const TOWN=preload("res://scripts/npc/source523_town_npcs.gd")
const HELD_TRADE=preload("res://scripts/quests/quest_held_trade523.gd")
const DIAMOND=preload("res://scripts/exchange/hero_buyback523.gd")
const SWORD: int=427 ## 은장검 (각인), BuyList 650
const NO_ROW: int=292652 ## 마검사의 가더 (각인), no BuyList row

func result_marker() -> String:return "QUEST_GEAR_SALE_RESULT"
func pack_part() -> String:return "held quest reward gear sold, and unprovable records deleted, on actual Main"

func parts() -> void:
	evidence={"sold":{},"not_bought":{},"skipped_classes":{},"repeat":[]}
	if not ck(rewards.has(SWORD) and rewards.has(NO_ROW),"fixture classes are paid by the current plans"):return
	await every_class()
	await store_touch()
	await worn_hero_touch()
	await refusals()
	await claimed_once()
	repeatable_quests()
	await registered_sale()
	await sale_screen()
	await unprovable()
	await compact_records()
	unreadable_quest()

## The original price, read from the tables and not from the shop code.
func table_price(id: int) -> int:
	var best: Dictionary={}
	for row: Dictionary in SOURCE.related("MerchantGoods","ItemClassID",id):
		if int(row.DialogActionTypeID)==2 and int(row.ItemBlessCodeID)==1 and int(row.Enchant)==0 and (best.is_empty() or int(row.ID)<int(best.ID)):best=row
	@warning_ignore("integer_division")
	return 0 if best.is_empty() else int(SOURCE.row("ItemClass",id).Cost)*int(best.Percentage)*int(best.Amount)/100

func auto_quote(reference: String) -> Dictionary:
	return w.inventory_automation.sale_quote(reference.get_slice("@@@",0),1,reference.get_slice("@@@",1),w.inventory,w.item_instances,int(w.gold),false)

func sale(reference: String) -> Dictionary:return w.source_shop.sale_quote(reference.get_slice("@@@",0),1,reference.get_slice("@@@",1))

func sell(reference: String) -> Dictionary:return w.source_shop.sell_to_merchant(reference.get_slice("@@@",0),1,reference.get_slice("@@@",1))

func booked(id: int) -> bool:
	return w.quest_service.item_grants.get(rewards[id].quest,[]).any(func(row: Dictionary) -> bool:return int(row.reward_id)==int(rewards[id].item.source_reward_id) and row.get("origin")=="held_use" and int(row.used_quantity)==int(row.quantity))

## Save and load: each held class in `ids` is now one ordinary quest piece.
## Their references, in order; empty when one is missing.
func reload_moved(label: String,ids: Array) -> Array:
	var gold: int=int(w.gold)
	var claims: Dictionary=w.quest_service.claimed.duplicate(true)
	ck(w._save_game(true)==OK,label+": saves")
	w._load_game(true);await frames()
	ck(w.patch523_owner_state_problem.is_empty() and int(w.gold)==gold and w.quest_service.claimed==claims,label+": reload keeps adena and quest completions: "+w.patch523_owner_state_problem)
	var out: Array=[]
	for id: int in ids:
		var found: Array=moved(id)
		if not ck(found.size()==1 and not w.inventory.keys().any(func(key: Variant) -> bool:return str(key).begins_with(HELD) and int(w.inventory[key])>0),label+": #%d is one ordinary piece now: %d" % [id,found.size()]):return []
		out.append(reference_of(str(found[0])))
	return out

func moved(id: int) -> Array:
	return w.item_instances.keys().filter(func(uid: String) -> bool:return int(w.item_instances[uid].get("source_m_reward_proof",{}).get("item_class_id",0))==id and HELD_TRADE.from_quest(w,uid))

func every_class() -> void:
	var sold: int=0
	var total: int=0
	var hero:=DIAMOND.new()
	for id: int in rewards:
		reset()
		var reference: String=give(id)
		var label: String="#%d %s" % [id,str(rewards[id].item.record.source_display_name)]
		var price: int=table_price(id)
		ck(int(rewards[id].item.quantity)==1 or price==0,label+": a sellable grant is one piece")
		var quoted: Dictionary=sale(reference)
		var automatic: Dictionary=auto_quote(reference)
		var row: Dictionary={"name":reference.get_slice("@@@",0),"instance_id":UID,"count":1}
		ck(quoted.get("ok",false)==(price>0) and automatic.get("ok",false)==(price>0) and HELD_TRADE.listed(w,row)==(price>0),label+": NPC, automatic sale and the list agree with the table price %d: %s / %s" % [price,str(quoted.get("reason","")),str(automatic.get("reason",""))])
		ck(hero.quote(w,row,1).is_empty(),label+": held reward gear is never paid in diamonds")
		ck(not HELD_TRADE.quote(w,row.name,UID,1,true).ok,label+": warehouse deposit stays refused")
		if price<=0:
			evidence.not_bought[str(id)]=str(rewards[id].item.record.source_display_name)
			ck(not sell(reference).get("ok",false) and w.item_instances.has(UID),label+": not sold")
			ck(Delete.quote(w,reference).get("ok",false),label+": deletable")
			continue
		ck(int(quoted.payment)==price and int(automatic.payment)==price,label+": the original price %d" % price)
		var gold: int=int(w.gold)
		var claims: Dictionary=w.quest_service.claimed.duplicate(true)
		var result: Dictionary=sell(reference)
		if not ck(result.get("ok",false) and int(w.gold)==gold+price and not w.item_instances.has(UID) and not w.inventory.has(row.name),label+": sold for %d: %s" % [price,str(result.get("reason",""))]):continue
		ck(booked(id) and w.quest_service.claimed==claims,label+": the reward ledger records the sale, completion unchanged")
		evidence.sold[str(id)]=[price,"immediate" if rewards[id].immediate else ""]
		total+=price
		sold+=1
		if sold%10==1:await reload(label+" sold")
	evidence["sold_classes"]=sold
	evidence["all_classes_once_adena"]=total
	ck(sold>=55,"reward gear classes sold: %d" % sold)

## --- Real touches at the original 아이템 매입 상인 ----------------------------------

func find_button(node: Node,method: String,args: Array) -> Control:
	var source: Variant=node.get_meta("source_button") if node.has_meta("source_button") else null
	if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method())==method and source._activation.get_bound_arguments()==args and source._input_area.is_visible_in_tree():return source._input_area
	for child: Node in node.get_children():
		var found: Control=find_button(child,method,args)
		if found!=null:return found
	return null

func open_buyer() -> RefCounted:
	if h.original_inventory_is_open():h.toggle_inventory()
	if w.field_map==null:
		w.field_map=PlayableField.new()
		w.field_map.data={"npc_spawn":[]}
	var source: Dictionary=TOWN._first("EarthObjectClass",23)
	var display: Dictionary=TOWN.display_name(str(TOWN._first("DescData_Korean",int(source.get("DescID",0))).get("Description","")))
	var at: Vector2=w.player.global_position
	var npc: Dictionary={"id":"m523npc:qa-23","name":display.display,"source523_earth_object_class_id":23,"source523_actions":TOWN.actions_for_class(23),"position":[at.x,at.y]}
	var spawns: Array=w.field_map.data.get("npc_spawn",[])
	if not spawns.any(func(row: Dictionary) -> bool:return row.get("id")==npc.id):spawns.append(npc)
	w.field_map.data["npc_spawn"]=spawns
	w._open_town_npc_function(npc)
	await frames()
	var window: RefCounted=controller.get("_store_window")
	if not ck(window!=null and window.is_open() and window.sells(),"the original 아이템 매입 상인 opens"):return null
	if window._tab.is_empty():window._set_tab("all")
	await frames()
	return window

func store_touch() -> void:
	reset()
	var sword: String=give(SWORD,"9001")
	var gauntlet: String=give(NO_ROW,"9002")
	ck(w._save_game(true)==OK,"store fixture saves")
	var window: RefCounted=await open_buyer()
	if window==null:return
	var rows: Array=window.bag_rows()
	var ids: Array=rows.map(func(row: Dictionary) -> String:return str(row.get("instance_id","")))
	ck(ids.has("9001") and not ids.has("9002"),"the buyer lists the gear it buys and leaves out the one without a BuyList row: "+str(ids))
	var gold: int=int(w.gold)
	window.close()
	w._set_item_locked(sword,true)
	window=await open_buyer()
	if window==null:return
	ck(bag_slot(window,"9001")==null and not sale(sword).ok and str(sale(sword).reason).contains("잠긴"),"locked reward gear is not listed; a sale request still names the reason")
	window.close()
	w._set_item_locked(sword,false)
	window=await open_buyer()
	if window==null:return
	if not await sell_by_touch(window,"9001",table_price(SWORD)):return
	ck(not w.item_instances.has("9001") and int(w.gold)==gold+table_price(SWORD) and booked(SWORD),"sold by touch for %d: %s" % [table_price(SWORD),str(h.message_label.text)])
	ck(w.item_instances.has("9002"),"the other reward is untouched")
	window.close()
	var plain: Array=await reload_moved("sold by touch",[NO_ROW])
	if plain.is_empty():return
	gauntlet=plain[0]
	if await delete_by_touch(gauntlet,"gear without a BuyList row"):await reload("gear without a BuyList row deleted")

func refusals() -> void:
	reset()
	var reference: String=give(SWORD)
	var original: Dictionary=w.item_instances[UID].duplicate(true)
	var name_value: String=reference.get_slice("@@@",0)
	w.ui_preferences["item_locks"]={reference:true}
	ck(not sale(reference).ok and not auto_quote(reference).ok and not Delete.quote(w,reference).ok,"locked: neither sold nor deleted")
	w.ui_preferences["item_locks"]={}
	for change: Array in [["level",1],["future_state",true]]:
		w.item_instances[UID][change[0]]=change[1]
		ck(not sale(reference).ok and not auto_quote(reference).ok,"%s: refused" % change[0])
		w.item_instances[UID]=original.duplicate(true)
	w.item_instances[UID].quest_reward_receipt.bless_code_id=2
	ck(not sale(reference).ok,"another blessing than the grant: refused")
	w.item_instances[UID]=original.duplicate(true)
	ck(not w.source_shop.sale_quote(name_value,2,UID).ok and not w.source_shop.sale_quote(name_value,1,"").ok,"one exact piece at a time")
	w.quest_service.save_blocked=true
	ck(not sale(reference).ok,"protected quest save: refused")
	w.quest_service.save_blocked=false
	ck(w._save_game(true)==OK,"refusal fixture saves")
	var disk: String=hash_file();var gold: int=int(w.gold);var state: Dictionary=w.quest_service.export_state()
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary)->Error:return ERR_CANT_CREATE
	var failed: Dictionary=sell(reference)
	w.equipment_collections.test_save_writer=Callable()
	ck(not failed.get("ok",false) and w.item_instances.get(UID)==original and int(w.inventory[name_value])==1 and int(w.gold)==gold and w.quest_service.export_state()==state and hash_file()==disk,"a failed save keeps the piece, the adena, the ledger and the file")
	ck(sell(reference).get("ok",false) and not sell(reference).get("ok",false) and int(w.gold)==gold+table_price(SWORD),"sold once; the same request again pays nothing")

## --- No loop: the quest owner's own claim, save, reload, sale -------------------------

func claimed_once() -> void:
	reset()
	var quest_id: String="m523:quest:9811"
	w.quest_service.claimed.erase(quest_id)
	var quest: Dictionary=w.quest_service.index.get(quest_id,{})
	w.quest_auto.refresh_context(w)
	for step: int in 64:
		var found: RegExMatch=RegEx.create_from_string("선행 퀘스트 (\\d+) 필요").search(str(w.quest_service.source.gate(quest,w.quest_auto.context,w.quest_service.claimed,int(Time.get_unix_time_from_system()))))
		if found==null:break
		w.quest_service.claimed["m523:quest:"+found.get_string(1)]=true
	if not ck(w.quest_auto.complete(w,[quest_id] as Array[String]),"the quest owner pays 9811: "+str(w.quest_auto.failures.get(quest_id,""))):return
	var paid: Callable=func() -> Array:return w.item_instances.keys().filter(func(uid: String) -> bool:return HELD_TRADE.from_quest(w,uid))
	var ids: Array=paid.call()
	if not ck(ids.size()==1,"one piece of quest gear granted"):return
	await reload("claimed")
	var reference: String=reference_of(str(paid.call()[0]))
	ck(sell(reference).get("ok",false),"the claimed and reloaded piece is sold")
	for round: String in ["at once","after reload"]:
		var gold: int=int(w.gold)
		w.quest_auto.complete(w,[quest_id] as Array[String])
		ck(paid.call().is_empty() and int(w.gold)==gold and w.quest_service.done(quest_id),"a sold reward cannot be claimed again "+round)
		await reload("sold claim "+round)

func repeatable_quests() -> void:
	var service: Variant=w.quest_service
	for row: Dictionary in service.source.quests:
		var rule: Dictionary=service.SOURCE.repeat_rule(row)
		if rule.is_empty():continue
		var quest: Dictionary=service.full(row,false)
		var gear: Array=quest.get("source_rewards",[]).filter(func(reward: Dictionary) -> bool:return reward.get("type_name")=="Item" and DROPS.equipment(DROPS.definition_id(str(int(reward.RewardClassID))).get("native_record",{})))
		if gear.is_empty():continue
		var plan: Dictionary=service.source.reward_plan(quest,w.quest_auto.context)
		evidence.repeat.append({"quest":str(quest.id),"rule":rule,"gear":gear.map(func(reward: Dictionary) -> int:return int(reward.RewardClassID)),"again":service.repeat_reward_problem(plan)})
		var pays: Array=gear.map(func(reward: Dictionary) -> int:return int(reward.ID))
		ck(not plan.ok or not plan.items.any(func(item: Dictionary) -> bool:return int(item.get("source_reward_id",0)) in pays) or not service.repeat_reward_problem(plan).is_empty(),str(quest.id)+": a repeat never grants the gear again")

## --- Automatic / schedule sale -----------------------------------------------------------

func registered_sale() -> void:
	reset()
	var automation: Variant=w.inventory_automation
	automation.restore({"version":1,"deposit":[],"sell":[]})
	var reference: String=give(SWORD,"9001")
	give(383,"9002")
	var name_value: String=reference.get_slice("@@@",0)
	ck(w._save_game(true)==OK,"automatic sale fixture saves")
	var plan: Dictionary=automation.preview("sell")
	ck(plan.get("ok",false) and plan.cart.is_empty() and automation.maintenance.preview(false,true).cart.is_empty(),"unregistered quest gear is never picked")
	for grade: String in ["일반","고급"]:
		for slot: String in ["weapon","helmet"]:
			var config: Dictionary=automation.equipment_categories.fresh()
			config.merge({"grade":grade,"slot":slot,"marking":2},true)
			ck(automation.equipment_categories.candidates(config).is_empty(),"no category offers held quest gear: %s %s" % [grade,slot])
	ck(not automation.set_target("deposit",name_value,"9001",true).get("ok",false),"held gear cannot be registered for storage")
	ck(not automation.set_target("sell",name_value,"",true).get("ok",false),"a name alone registers nothing")
	var chosen: Dictionary=automation.set_target("sell",name_value,"9001",true)
	if not ck(chosen.get("ok",false),"the player registers this piece: "+str(chosen.get("reason",""))):return
	var scheduled: Dictionary=automation.maintenance.preview(true,true)
	ck(scheduled.get("ok",false) and scheduled.cart.size()==1 and str(scheduled.cart[0].id)=="9001" and int(scheduled.payment)==table_price(SWORD),"the schedule plan holds the registered piece only: "+str(scheduled.get("cart",scheduled)))
	var gold: int=int(w.gold)
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary)->Error:return ERR_CANT_CREATE
	var failed: Dictionary=automation.commit_plan(automation.preview("sell"))
	w.equipment_collections.test_save_writer=Callable()
	ck(not failed.ok and w.item_instances.has("9001") and int(w.gold)==gold and not booked(SWORD),"a failed automatic save keeps everything")
	var done: Dictionary=automation.commit_plan(automation.maintenance.preview(true,true))
	ck(done.get("ok",false) and not w.item_instances.has("9001") and not w.inventory.has(name_value) and w.item_instances.has("9002") and int(w.gold)==gold+table_price(SWORD) and booked(SWORD),"scheduled sale: one piece, the original price, the ledger: "+str(done.get("reason","")))
	ck(automation.state.sell.is_empty() and automation.preview("sell").cart.is_empty(),"the used registration is gone")
	# After a load the same gear is ordinary: registered and sold the same way.
	reset()
	name_value=give(SWORD,"9001").get_slice("@@@",0)
	ck(automation.set_target("sell",name_value,"9001",true).get("ok",false),"registered before the load")
	var plain: Array=await reload_moved("registered",[SWORD])
	if plain.is_empty():return
	ck(automation.maintenance.preview(true,true).cart.is_empty(),"the piece of the new record is not sold without its own registration")
	var uid: String=str(plain[0]).get_slice("@@@",1)
	for grade: String in ["일반","고급"]:
		var config: Dictionary=automation.equipment_categories.fresh()
		config.merge({"grade":grade,"slot":"weapon","marking":2},true)
		ck(not automation.equipment_categories.candidates(config).any(func(row: Dictionary) -> bool:return row.id==uid and row.ok),"no category sells the ordinary quest gear: "+grade)
	chosen=automation.set_target("sell",str(plain[0]).get_slice("@@@",0),uid,true)
	ck(chosen.get("ok",false),"the player registers the ordinary piece: "+str(chosen.get("reason","")))
	gold=int(w.gold)
	done=automation.commit_plan(automation.maintenance.preview(true,true))
	ck(done.get("ok",false) and not w.item_instances.has(uid) and int(w.gold)==gold+table_price(SWORD),"scheduled sale of the ordinary piece at the original price: "+str(done.get("reason","")))
	await reload("scheduled sale")

func sale_screen() -> void:
	reset()
	var reference: String=give(SWORD)
	ck(w._save_game(true)==OK,"sale screen fixture saves")
	var gold: int=int(w.gold)
	w._sell_shop_item(reference.get_slice("@@@",0),1,UID)
	ck(not w.item_instances.has(UID) and int(w.gold)==gold+table_price(SWORD) and booked(SWORD),"the sale screen request pays the same: "+str(h.message_label.text))
	await reload("sale screen")

## --- Records an older build stored without a provable grant -----------------------------

func unprovable() -> void:
	var variants: Dictionary={
		"영수증 없음":func(p: Dictionary) -> void:p.erase("quest_reward_receipt"),
		"완료 이력 없음":func(_p: Dictionary) -> void:w.quest_service.claimed.erase(rewards[SWORD].quest),
		"다른 원본":func(p: Dictionary) -> void:p.quest_reward_receipt["source_sha256"]="0".repeat(64),
		"없는 퀘스트":func(p: Dictionary) -> void:p.quest_reward_receipt["quest_id"]="m523:quest:999999999",
		"다른 원본 행":func(p: Dictionary) -> void:p.record["source_original_item"]={"ID":SWORD},
		"가방 수량 불일치":func(p: Dictionary) -> void:w.inventory[p.name]=2,
		"같은 지급 두 개":func(p: Dictionary) -> void:
			w.item_instances["9009"]=p.duplicate(true)
			w.inventory[p.name]=2,
	}
	var touched: int=0
	for what: String in variants:
		reset()
		var reference: String=give(SWORD)
		variants[what].call(w.item_instances[UID])
		w.mark_ownership_changed()
		ck(not OWN.proof(w,UID).get("ok",false),what+": the grant cannot be proven")
		ck(not sale(reference).ok and not auto_quote(reference).ok and not sell(reference).get("ok",false),what+": sale stays refused")
		w.ui_preferences["item_locks"]={reference:true}
		ck(not Delete.quote(w,reference).ok,what+": locked stays refused")
		w.ui_preferences["item_locks"]={}
		w.quest_service.save_blocked=true
		ck(not Delete.quote(w,reference).ok,what+": refused while the quest save is protected")
		w.quest_service.save_blocked=false
		await reload(what)
		if not ck(w.item_instances.has(UID),what+": the record survives a reload"):continue
		var state: Variant=JSON.parse_string(JSON.stringify(w.quest_service.export_state()))
		var others: Array=w.item_instances.keys().filter(func(uid: String) -> bool:return uid!=UID)
		var count: int=int(w.inventory.get(reference.get_slice("@@@",0),0))
		if touched<2:
			touched+=1
			if not await delete_by_touch(reference,what):continue
		else:
			var offered: Dictionary=Delete.quote(w,reference)
			if not ck(offered.get("ok",false) and int(offered.maximum)==1 and Delete.commit(w,offered,1).get("ok",false),what+": deleted: "+str(offered.get("message",""))):continue
		ck(not w.item_instances.has(UID) and int(w.inventory.get(reference.get_slice("@@@",0),0))==count-1 and others.all(func(uid: String) -> bool:return w.item_instances.has(uid)),what+": exactly this piece is gone")
		ck(JSON.parse_string(JSON.stringify(w.quest_service.export_state()))==state,what+": quest state unchanged")
		# The twin left alone is provable again: the load makes it ordinary.
		if what=="같은 지급 두 개":await reload_moved(what+" deleted",[SWORD])
		else:await reload(what+" deleted")

## The older compact held record: a shell and the receipt, no class in the record.
func compact_records() -> void:
	for id: int in [SWORD,NO_ROW]:
		reset()
		var reference: String=give(id)
		var name_value: String=reference.get_slice("@@@",0)
		w.item_instances[UID].record={"name":name_value,"slot":"quest_reward","type":"원본 보상 보관","source_pending_use":true,"quest_item":true}
		w.mark_ownership_changed()
		var price: int=table_price(id)
		ck(OWN.proof(w,UID).get("ok",false),"compact #%d: the grant is proven" % id)
		ck(HELD_TRADE.listed(w,{"name":name_value,"instance_id":UID})==(price>0) and sale(reference).get("ok",false)==(price>0) and auto_quote(reference).get("ok",false)==(price>0),"compact #%d: list, NPC and automatic sale agree: %s" % [id,str(sale(reference).get("reason",""))])
		ck(Delete.quote(w,reference).get("ok",false),"compact #%d: deletable" % id)
		var copy: Dictionary=w.item_instances[UID].duplicate(true)
		var plain: Array=await reload_moved("compact #%d" % id,[id])
		if price<=0 or plain.is_empty():continue
		var gold: int=int(w.gold)
		ck(sell(plain[0]).get("ok",false) and int(w.gold)==gold+price and moved(id).is_empty(),"compact #%d: sold for %d after the load" % [id,price])
		reset()
		give(id);w.item_instances[UID]=copy;w.mark_ownership_changed()
		gold=int(w.gold)
		ck(sell(reference).get("ok",false) and int(w.gold)==gold+price and booked(id) and not w.item_instances.has(UID),"compact #%d: sold for %d with the ledger" % [id,price])
		await reload("compact #%d sold" % id)

## A quest row that could not be read: full() answers the resident compact row.
func unreadable_quest() -> void:
	reset()
	var reference: String=give(SWORD)
	var quest_id: String=rewards[SWORD].quest
	var cache: Dictionary=w.quest_service.source._cache
	ck(Delete.quote(w,reference).units[0].kind=="quest_reward","readable quest: the ordinary ledger deletion")
	cache[quest_id]=w.quest_service.index[quest_id]
	ck(not w.quest_service.full_quest(quest_id).has("source_rewards") and not Delete.quote(w,reference).get("ok",false),"unreadable quest: a provable reward is kept, not deleted without its ledger")
	cache.erase(quest_id)
	ck(Delete.quote(w,reference).units[0].kind=="quest_reward","read again: the ledger deletion is back")

func bag_slot(window: RefCounted,uid: String) -> Control:
	return find_button(window._scene,"_bag_tapped",[window.bag_rows().map(func(row: Dictionary) -> String:return str(row.get("instance_id",""))).find(uid)])

## Touch the slot and 확인; a window that shows an amount first must show `price`.
func sell_by_touch(window: RefCounted,uid: String,price: int) -> bool:
	h.message_label.text=""
	if not await tap(bag_slot(window,uid),"reward slot"):return false
	if window.sell_list.index_of(str(w.item_instances[uid].name),uid)>=0:
		await tap(window.sell_list.scene.source_nodes[33372].get_meta("source_button")._input_area,"모두 팔기")
	else:
		# A reward still in its reward ledger is sold on its own.
		if not ck(window.calculator.is_open() and window.calculator.maximum==1,"the original keypad opens for one piece: "+str(h.message_label.text)):return false
		await tap(popup_button(window.calculator,"Btn_Select"),"keypad 확인")
	await frames()
	var review: Node=h.get_node("Root").find_child("TwilightConfirmation",true,false)
	if review!=null:
		var shown: String="\n".join(review.get("_pages"))
		ck(shown.replace(",","").contains(str(price)) and not shown.contains("다이아"),"the confirmation shows the paid adena: "+shown)
		for page: int in 6:
			if not is_instance_valid(review) or review.is_queued_for_deletion():break
			await tap(review.confirm_button,"sale review")
			await frames()
	return true

## User "퀘스트 아이템은 아데나로": the hero classes the store pays diamonds for.
func worn_hero_touch() -> void:
	evidence["hero"]={}
	for id: int in [9091,30213,85643]:
		var uid: String=await wear(id)
		if not ck(not uid.is_empty(),"#%d worn" % id):continue
		ck(not HELD_TRADE.listed(w,{"name":str(w.item_instances[uid].name),"instance_id":uid}),"#%d worn: not listed" % id)
		if not await take_off(uid,"#%d" % id):continue
		await reload("#%d taken off" % id)
		var plain: Dictionary=w.item_instances[uid].duplicate(true)
		for what: String in ["강화","축복"]:
			var piece: Dictionary=plain.duplicate(true)
			if what=="강화":piece.level=1
			else:
				piece.merge({"bless_state":"blessed","blessed":true,"source_bless_code":2},true)
				piece.record.merge({"bless_state":"blessed","blessed":true,"source_bless_raw":2},true)
				piece.record=PREPARE.prepare(w.patch523_equipment,piece.record,2)
			w.item_instances[uid]=piece;w.mark_ownership_changed()
			var closed: RefCounted=await open_buyer()
			if closed==null:return
			var row: Dictionary={"name":str(piece.name),"instance_id":uid,"count":1}
			ck(bag_slot(closed,uid)==null and not sale(reference_of(uid)).ok and closed._diamonds.quote(w,row,1).is_empty() and not auto_quote(reference_of(uid)).get("ok",false),"#%d %s: not listed, not bought for adena or diamonds" % [id,what])
			closed.close()
		w.item_instances[uid]=plain;w.mark_ownership_changed()
		w.item_instances[uid]["bless_state"]="blessed"
		ck(not HELD_TRADE.listed(w,{"name":str(plain.name),"instance_id":uid}),"#%d blessed only on the piece itself: not listed" % id)
		w.item_instances[uid]["bless_state"]="normal"
		ck(HELD_TRADE.listed(w,{"name":str(plain.name),"instance_id":uid}),"#%d normal again: listed" % id)
		var price: int=table_price(id)
		var gold: int=int(w.gold);var diamonds: int=int(w.inventory.get(DIAMOND.WALLET,0))
		var window: RefCounted=await open_buyer()
		if window==null:return
		if not await sell_by_touch(window,uid,price):continue
		ck(not w.item_instances.has(uid) and int(w.gold)==gold+price and int(w.inventory.get(DIAMOND.WALLET,0))==diamonds,"#%d worn and taken off: sold for %d adena, no diamonds: %s" % [id,price,str(h.message_label.text)])
		evidence.hero[str(id)]=int(w.gold)-gold
		window.close()
		await reload("#%d sold" % id)
		# The older conversion keeps its supplier kind through a save.
		reset()
		give(id)
		var converted: Dictionary=GEAR.convert_held(w,UID)
		if ck(converted.get("ok",false),"#%d converted as an older build did" % id):
			await reload("#%d converted" % id)
			var row: Dictionary={"name":str(converted.name),"instance_id":str(converted.id),"count":1}
			ck(HELD_TRADE.from_quest(w,str(converted.id)) and DIAMOND.new().quote(w,row,1).is_empty() and int(sale(str(converted.name)+"@@@"+str(converted.id)).get("payment",0))==price,"#%d converted: still known as quest gear, %d adena" % [id,price])
			# The same class from elsewhere keeps the ordinary diamond rule.
			w.item_instances[converted.id].source_m_reward_proof["supplier"]={"kind":"twilight_debug_catalog"}
			ck(not HELD_TRADE.from_quest(w,str(converted.id)) and not DIAMOND.new().quote(w,row,1).is_empty(),"#%d from elsewhere: diamond rule unchanged" % id)
