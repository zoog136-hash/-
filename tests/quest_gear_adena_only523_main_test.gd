extends "res://tests/source_inventory_controls_main_test.gd"
## User decision "퀘스트 아이템은 아데나로". Original 523 pack, actual Main, touches on
## the original 아이템 매입 상인 window: the hero-grade quest rewards 9091, 30213 and
## 85643, worn and replaced by other gear, are bought at their original BuyList
## adena price and never for diamonds; enhanced or blessed they are not bought at
## all, with the reason shown. The same gear from elsewhere still sells for
## diamonds. Without the pack: SKIPPED (not a pass).
const GEAR=preload("res://scripts/quests/quest_equipment523.gd")
const DIAMOND=preload("res://scripts/exchange/hero_buyback523.gd")
const PREPARE=preload("res://scripts/crafting/patch523_enhancement.gd")
const TOWN=preload("res://scripts/npc/source523_town_npcs.gd")
const FIXTURE=preload("res://tests/support/held_quest_reward523.gd")
const HELD_UID: String="9001"
## Quest reward class -> the same gear without 각인, sold for diamonds.
const PAIRS: Dictionary={9091:611,30213:602,85643:4131}
var evidence: Dictionary={}

func result_marker() -> String:return "QUEST_GEAR_ADENA_RESULT"
func pack_part_ran(_source: String) -> bool:return installed_exact
func pack_part() -> String:return "hero quest gear sold for adena at the original buyer on actual Main"
func pack_part_other() -> String:return ""

func fallback() -> void:
	var installed: String=OS.get_environment("TWILIGHT_PATCH523_CONTENT")
	if not PRESENCE.definitions() or installed.is_empty() or OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():return
	await exact(installed)

func exact(_archive: String) -> void:
	installed_exact=true
	controller=h.original_main_ui_controller
	w.level=80
	if w.death_recovery.blocked():w.death_recovery.resurrect()
	w.quest_auto.refresh_context(w)
	for id: int in PAIRS:await one_class(id)
	print("QUEST_GEAR_ADENA_EVIDENCE ",JSON.stringify(evidence))

func adena(id: int) -> int:
	var best: Dictionary={}
	for row: Dictionary in SOURCE.related("MerchantGoods","ItemClassID",id):
		if int(row.DialogActionTypeID)==2 and int(row.ItemBlessCodeID)==1 and int(row.Enchant)==0 and (best.is_empty() or int(row.ID)<int(best.ID)):best=row
	@warning_ignore("integer_division")
	return 0 if best.is_empty() else int(SOURCE.row("ItemClass",id).Cost)*int(best.Percentage)*int(best.Amount)/100

func reset() -> void:
	w.inventory={};w.item_instances={};w.equipped_items=w._empty_equipment_slots()
	w.quest_service.item_grants={};w.ui_preferences["item_locks"]={}
	w.consumable_service.import_state({})
	w.mark_ownership_changed();w._invalidate_equipment_static()
	w.hp=w._effective_max_hp()

## The held row quest_auto_runner wrote until 2027-01-01 for a quest that pays
## class `id`.
func give(id: int) -> String:
	var service: Variant=w.quest_service
	for row: Dictionary in service.source.quests:
		var quest: Dictionary=service.full(row,false)
		for reward: Dictionary in quest.get("source_rewards",[]):
			if reward.get("type_name")!="Item" or int(reward.RewardClassID)!=id:continue
			var context: Dictionary=w.quest_auto.context.duplicate()
			if int(reward.CharacterClassID)!=0:context["class_id"]=int(reward.CharacterClassID)
			var plan: Dictionary=service.source.reward_plan(quest,context)
			for item: Dictionary in plan.get("items",[]):
				if int(item.get("source_reward_id",0))!=int(reward.ID):continue
				var record: Dictionary=FIXTURE.held_record(reward)
				service.claimed[str(quest.id)]=true
				w.item_instances[HELD_UID]={"name":str(record.name),"level":0,"record":record,"quest_reward_receipt":{"schema":1,"quest_id":str(quest.id),"reward_id":int(reward.ID),"item_class_id":id,"bless_code_id":int(item.get("source_bless_code_id",1)),"source_sha256":service.source.SOURCE_SHA,"quantity":int(item.quantity)},"source_reward_quantity":int(item.quantity)}
				w.inventory[record.name]=int(item.quantity)
				w.mark_ownership_changed()
				return str(record.name)+"@@@"+HELD_UID
	return ""

func ref(uid: String) -> String:return str(w.item_instances[uid].name)+"@@@"+uid
func row_of(uid: String) -> Dictionary:return {"name":str(w.item_instances[uid].name),"instance_id":uid,"count":1}

func reload(label: String) -> void:
	ck(w._save_game(true)==OK,label+": saves")
	w._load_game(true);await frames()
	ck(w.patch523_owner_state_problem.is_empty(),label+": loads: "+w.patch523_owner_state_problem)

func button(node: Node,args: Array) -> Control:
	var source: Variant=node.get_meta("source_button") if node.has_meta("source_button") else null
	if is_instance_valid(source) and source._activation.is_valid() and str(source._activation.get_method())=="_bag_tapped" and source._activation.get_bound_arguments()==args and source._input_area.is_visible_in_tree():return source._input_area
	for child: Node in node.get_children():
		var found: Control=button(child,args)
		if found!=null:return found
	return null

func open_buyer() -> RefCounted:
	if h.original_inventory_is_open():h.toggle_inventory()
	var kept: RefCounted=controller.get("_store_window")
	if kept!=null and kept.is_open():kept.close()
	if w.field_map==null:
		w.field_map=PlayableField.new()
		w.field_map.data={}
	var at: Vector2=w.player.global_position
	var source: Dictionary=TOWN._first("EarthObjectClass",23)
	var title: Dictionary=TOWN.display_name(str(TOWN._first("DescData_Korean",int(source.get("DescID",0))).get("Description","")))
	var npc: Dictionary={"id":"m523npc:qa-23","name":title.display,"source523_earth_object_class_id":23,"source523_actions":TOWN.actions_for_class(23),"position":[at.x,at.y]}
	var spawns: Array=w.field_map.data.get("npc_spawn",[]).filter(func(row: Dictionary) -> bool:return row.get("id")!=npc.id)
	spawns.append(npc)
	w.field_map.data["npc_spawn"]=spawns
	w._open_town_npc_function(npc)
	await frames()
	var window: RefCounted=controller.get("_store_window")
	if not ck(window!=null and window.is_open() and window.sells(),"the original 아이템 매입 상인 opens"):return null
	if window._tab.is_empty():window._set_tab("all")
	await frames()
	return window

func slot(window: RefCounted,uid: String) -> Control:
	return button(window._scene,[window.bag_rows().map(func(row: Dictionary) -> String:return str(row.get("instance_id",""))).find(uid)])

func confirmation() -> Node:return h.get_node("Root").find_child("TwilightConfirmation",true,false)

## The original box keeps its text in pages; 확인 turns them, then accepts.
func texts(dialog: Node) -> String:return "\n".join(dialog.get("_pages")) if dialog.get("_pages")!=null else ""

func accept_confirmation() -> void:
	var dialog: Node=confirmation()
	for page: int in 6:
		if not is_instance_valid(dialog) or dialog.is_queued_for_deletion() or confirmation()!=dialog:return
		await tap(dialog.confirm_button,"confirmation 확인")
		await frames()

func one_class(id: int) -> void:
	var price: int=adena(id)
	reset()
	var held: String=give(id)
	if not ck(not held.is_empty() and price>0,"#%d: a quest pays it and the BuyList lists it" % id):return
	ck(grant(int(PAIRS[id]),2,"twin"),"#%d: two ordinary twins" % id)
	var twins: Array=w.item_instances.keys().filter(func(uid: String) -> bool:return uid!=HELD_UID)
	# Wear the reward, then the twin in the same slot: the reward leaves it.
	w._on_inventory_item_activated(held)
	var uid: String=""
	for key: String in w.item_instances:
		if w.item_instances[key].has("quest_equipment_lineage"):uid=key
	if not ck(not uid.is_empty() and w._is_instance_equipped(uid),"#%d: worn: %s" % [id,str(h.message_label.text)]):return
	w._on_inventory_item_activated(ref(str(twins[0])))
	if not ck(not w._is_instance_equipped(uid) and w._is_instance_equipped(str(twins[0])),"#%d: replaced by other gear: %s" % [id,str(h.message_label.text)]):return
	await reload("#%d replaced" % id)
	var hero:=DIAMOND.new()
	var quoted: Dictionary=w.source_shop.sale_quote(str(w.item_instances[uid].name),1,uid)
	ck(quoted.get("ok",false) and int(quoted.payment)==price and hero.quote(w,row_of(uid),1).is_empty(),"#%d: quoted %d adena, no diamond quote: %s" % [id,price,str(quoted.get("reason",""))])
	# Enhanced or blessed: the original buys neither.
	var plain: Dictionary=w.item_instances[uid].duplicate(true)
	for what: String in ["강화","축복"]:
		var piece: Dictionary=plain.duplicate(true)
		if what=="강화":piece.level=1
		else:
			piece.merge({"bless_state":"blessed","blessed":true,"source_bless_code":2},true)
			piece.record.merge({"bless_state":"blessed","blessed":true,"source_bless_raw":2},true)
			piece.record=PREPARE.prepare(w.patch523_equipment,piece.record,2)
		w.item_instances[uid]=piece;w.mark_ownership_changed()
		ck(hero.quote(w,row_of(uid),1).is_empty() and not w.source_shop.sale_quote(str(piece.name),1,uid).ok and not w.inventory_automation.sale_quote(str(piece.name),1,uid,w.inventory,w.item_instances,int(w.gold),false).get("ok",false),"#%d %s: neither adena nor diamonds, also not automatically" % [id,what])
		var refused: RefCounted=await open_buyer()
		if refused==null:return
		var area: Control=slot(refused,uid)
		if area!=null:
			h.message_label.text=""
			await tap(area,"%s quest gear" % what)
			ck(not refused.calculator.is_open() and str(h.message_label.text).contains("원본 매입은"),"#%d %s: the reason is shown: %s" % [id,what,str(h.message_label.text)])
			evidence["%d %s" % [id,what]]=str(h.message_label.text)
	w.item_instances[uid]=plain;w.mark_ownership_changed()
	var window: RefCounted=await open_buyer()
	if window==null:return
	var gold: int=int(w.gold)
	var diamonds: int=int(w.inventory.get(DIAMOND.WALLET,0))
	h.message_label.text=""
	h.log_history.clear()
	if not await tap(slot(window,uid),"quest gear slot") or not ck(window.sell_list.index_of(str(w.item_instances[uid].name),uid)>=0,"#%d: the piece is on the sale list: %s" % [id,str(h.message_label.text)]):return
	await tap(window.sell_list.scene.source_nodes[33372].get_meta("source_button")._input_area,"모두 팔기")
	await frames()
	if confirmation()!=null:
		var shown: String=texts(confirmation())
		ck(shown.replace(",","").contains(str(price)) and not shown.contains("다이아"),"#%d: the confirmation shows the paid adena: %s" % [id,shown])
		await accept_confirmation()
	ck(not w.item_instances.has(uid),"#%d: the piece is sold" % id)
	ck(int(w.gold)==gold+price,"#%d: %d adena paid: %d" % [id,price,int(w.gold)-gold])
	ck(int(w.inventory.get(DIAMOND.WALLET,0))==diamonds,"#%d: no diamonds: %d" % [id,int(w.inventory.get(DIAMOND.WALLET,0))-diamonds])
	# The original sentence names no amount; the log keeps it (store_sell523_test).
	ck(str(h.message_label.text)=="아이템 판매에 성공 했습니다.","#%d: the original sentence: %s" % [id,str(h.message_label.text)])
	var sold: Array=h.log_history.filter(func(line: String) -> bool:return line.contains("판매 완료"))
	ck(sold.size()==1 and str(sold[0]).replace(",","").contains("판매 완료 1건 · %d 아데나" % price),"#%d: the log keeps the %d adena once: %s" % [id,price,str(sold)])
	evidence[str(id)]=int(w.gold)-gold
	await reload("#%d sold" % id)
	# Ordinary hero gear keeps the diamond purchase.
	window=await open_buyer()
	if window==null:return
	var twin: String=str(twins[1])
	var offer: Dictionary=hero.quote(w,row_of(twin),1)
	if ck(offer.get("ok",false),"ordinary #%d: diamond quote: %s" % [PAIRS[id],str(offer.get("reason",""))]):
		await tap(slot(window,twin),"ordinary hero gear")
		await tap(popup_button(window.calculator,"Btn_Select"),"keypad 확인")
		await frames()
		if ck(confirmation()!=null and texts(confirmation()).contains("다이아"),"ordinary #%d: diamond confirmation: %s" % [PAIRS[id],texts(confirmation()) if confirmation()!=null else str(h.message_label.text)]):
			await accept_confirmation()
		ck(not w.item_instances.has(twin) and int(w.inventory.get(DIAMOND.WALLET,0))==diamonds+int(offer.payment),"ordinary #%d: still sold for %d diamonds" % [PAIRS[id],int(offer.payment)])
	window.close()
	# A reward an older build converted keeps its supplier kind through a save.
	reset()
	give(id)
	var converted: Dictionary=GEAR.convert_held(w,HELD_UID)
	if not ck(converted.get("ok",false),"#%d: converted as an older build did" % id):return
	await reload("#%d converted" % id)
	var old: String=str(converted.id)
	ck(hero.quote(w,row_of(old),1).is_empty() and int(w.source_shop.sale_quote(str(converted.name),1,old).get("payment",0))==price,"#%d converted: %d adena, no diamonds" % [id,price])
	w.item_instances[old].source_m_reward_proof["supplier"]={"kind":"twilight_debug_catalog"}
	ck(hero.quote(w,row_of(old),1).get("ok",false),"#%d from elsewhere: diamond rule unchanged" % id)
