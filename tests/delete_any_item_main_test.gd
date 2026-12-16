extends SceneTree
## User 2026-12-08: "모든 아이템 하나도 빼지 말고 삭제 가능하게 해줘". The bag's
## delete (휴지통) refused many kinds. With the original 523 pack, actual Main:
## one item of each kind is granted through the original supply owners and
## deleted through the bag's delete entry and the original quantity/confirm
## dialog: ordinary stack, equipment (incl. one worn), 각인 (bound), original
## IsDeletable=false, 기간제 (expired), 재화 (name-only coin and the original card
## currency stack), older name-only equipment and a held quest reward
## ("[원본 보상] …"). Each must leave the bag and item_instances, its quick
## slot / HUD potion / automation / lock / order references must be cleared,
## the worn and locked ones are refused (original UIText #31582) until taken
## off / unlocked, and the save must reload with patch523_owner_state_problem
## empty and the same bag. Without the pack: SKIPPED (not a pass).
## The retired period item is prior name-only stock: new supply must refuse
## it, while its exact archived definition identifies what the old save held.
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY=preload("res://scripts/loot/patch523_item_inventory.gd")
const Delete=preload("res://scripts/loot/inventory_item_delete.gd")
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const DEFINITION=preload("res://scripts/loot/patch523_monster_drops.gd")
const FIELDS=preload("res://scripts/loot/current523_native_fields.gd")
const RETIRED=preload("res://scripts/loot/retired_runtime_items523.gd")
const OWN=preload("res://scripts/quests/quest_reward_ownership.gd")
const ORIGIN={"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}
const NORMAL: int=366 ## 가죽
const WEAPON: int=326 ## 오크족 단검
const BOUND: int=233 ## 체력 회복제 (각인)
const NOT_DELETABLE: int=289062 ## 카탈리스트, original IsDeletable=false
const PERIOD: int=19543 ## 국왕의 하사품(백작), original DeleteTime 2024-02-14
const CARD_COIN: int=3252 ## [화폐] 마법인형 제작 코인
## Held quest rewards ("[원본 보상] …", quest_item, receipt): 9811 issues
## 은장검 (각인) to keep; 59912 issues use-immediately rewards.
const HELD_QUEST: String="m523:quest:9811"
const IMMEDIATE_QUEST: String="m523:quest:59912"
## Original UITextData #31582 (the only refusal the original client shows).
const WORN_OR_LOCKED: String="장착 중이거나 잠겨있는 아이템은 삭제할 수 없습니다."
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var w: Node
var h: Node
var bag: Control
var prior_period_record: Dictionary={}

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("DELETE_ANY_ITEM_FAIL ",label)
	return ok

func finish(skipped: bool=false) -> void:
	if is_instance_valid(w):w.queue_free()
	print("DELETE_ANY_ITEM_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

func grant(id: int, amount: int) -> Array[String]:
	var before: Dictionary=w.item_instances.duplicate()
	var bag_before: Dictionary=w.inventory.duplicate()
	var staged: Dictionary=INVENTORY.stage(w,[{"item_class_id":id,"amount":amount,"bless_raw":1,"enchant":0}],ORIGIN)
	if not ck(staged.get("ok",false),"original supply grants #%d: %s" % [id,str(staged.get("error",""))]):return []
	w.inventory=staged.overrides.inventory;w.item_instances=staged.overrides.item_instances
	var made: Array[String]=[]
	for uid: String in w.item_instances:
		if not before.has(uid):made.append(str(w.item_instances[uid].name)+"@@@"+uid)
	if made.is_empty():
		# A source stack the supplier keeps as a name balance (card currency).
		for key: Variant in w.inventory:
			if int(w.inventory[key])>int(bag_before.get(key,0)):made.append(str(key))
	return made

## docs/ITEMS523_REMOVAL.md preserves an already-held exact original key
## even without a catalog record. This is saved stock, never a new grant or
## a fabricated supply receipt; keep the normal supplier's refusal intact.
func prior_period_stock() -> Array[String]:
	var before: Dictionary={"inventory":w.inventory.duplicate(true),"instances":w.item_instances.duplicate(true),"gold":w.gold,"next":w.next_item_instance_id}
	var staged: Dictionary=INVENTORY.stage(w,[{"item_class_id":PERIOD,"amount":2,"bless_raw":1,"enchant":0}],ORIGIN)
	var preserved: bool=w.inventory==before.inventory and w.item_instances==before.instances and w.gold==before.gold and w.next_item_instance_id==before.next
	var details: Dictionary={"ownership":"prior_name_only_balance","new_supply_ok":staged.get("ok",false),"new_supply_error":staged.get("error",""),"supply_input_preserved":preserved}
	evidence["period_preparation"]=details
	var refused: bool=ck(RETIRED.item(PERIOD) and not staged.get("ok",true) and staged.get("error")==RETIRED.REASON,"retired period item refuses new supply: "+str(staged.get("error","")))
	if not ck(preserved,"refused period supply preserves the input bag, physical units and funds") or not refused:return []
	var raw: Dictionary=SOURCE.row("ItemClass",PERIOD)
	var definition: Dictionary=DEFINITION.definition_id(str(PERIOD))
	var record: Dictionary=definition.get("native_record",{})
	var deletion: Variant=FIELDS.field(record,"source_delete_time_raw")
	var deleted_at: int=DEFINITION.source_deadline_unix(int(deletion),540) if STACK.integer(deletion) else -1
	details.merge({"source_id":record.get("sourceId",""),"item_class_id":record.get("source_item_class_id",0),"name":record.get("name",""),
		"raw_id":raw.get("ID",0),"raw_name":raw.get("Name",""),"definition_matches_common_source":not raw.is_empty() and definition.get("original_item",{})==raw,
		"delete_time":deletion,"delete_at":deleted_at,"deadline_message":DEFINITION.deadline_problem(record) if not record.is_empty() else ""})
	if not ck(raw.get("ID")==PERIOD and raw.get("TestItem")==false and definition.get("original_item",{})==raw \
			and record.get("source_m_native_item",false) and record.get("source_item_class_id")==PERIOD and record.get("sourceId")=="m523:item:%d" % PERIOD \
			and DEFINITION.item_definition(record).get("original_item",{})==raw and str(record.get("name","")).ends_with(" · 원본#%d" % PERIOD) \
			and deleted_at>0 and deleted_at<=int(Time.get_unix_time_from_system()),"prior period stock has the exact common original definition and its past DeleteTime: "+str(details)):return []
	var name: String=record.name
	if not ck(not w.inventory.has(name) and not w.item_instances.values().any(func(entry: Dictionary) -> bool:return entry.get("name")==name),"prior period fixture starts without another balance or receipt"):return []
	prior_period_record=record.duplicate(true)
	w.inventory[name]=2
	w.mark_ownership_changed()
	details["prepared_count"]=int(w.inventory[name])
	details["actual_lookup"]=w._find_catalog_item_record(name).duplicate(true)
	return [name]

## The quest owner's own claim; the test records only the predecessors.
func held_reward(quest_id: String) -> Array[String]:
	var made: Array[String]=[]
	var service: Variant=w.quest_service
	var quest: Dictionary=service.index.get(quest_id,{})
	if not ck(not quest.is_empty(),"original quest "+quest_id):return made
	w.quest_auto.refresh_context(w)
	for step: int in 64:
		var gate: String=str(service.source.gate(quest,w.quest_auto.context,service.claimed,int(Time.get_unix_time_from_system())))
		var found: RegExMatch=RegEx.create_from_string("선행 퀘스트 (\\d+) 필요").search(gate)
		if found==null:break
		service.claimed["m523:quest:"+found.get_string(1)]=true
	var before: Dictionary=w.item_instances.duplicate()
	if not ck(w.quest_auto.complete(w,[quest_id] as Array[String]),"quest owner claims %s: %s" % [quest_id,str(w.quest_auto.failures.get(quest_id,""))]):return made
	for uid: String in w.item_instances:
		var entry: Dictionary=w.item_instances[uid]
		if not before.has(uid) and entry.has("quest_reward_receipt"):made.append(str(entry.name)+"@@@"+uid)
	return made

func gone(reference: String) -> bool:
	var parsed: Dictionary=w._parse_enhancement_target(reference)
	return not w.item_instances.has(str(parsed.id)) if not str(parsed.id).is_empty() else int(w.inventory.get(parsed.name,0))==0

## Bag delete entry -> original quantity keypad -> separate confirmation.
func delete_through_dialog(label: String, reference: String, quantity: int) -> bool:
	bag._select_item(reference)
	await process_frame
	var before: Dictionary=w.inventory.duplicate(true)
	var offered: Dictionary=Delete.quote(w,reference)
	if not ck(offered.get("ok",false),label+": quote "+str(offered.get("message",""))):return false
	ck(bag.selected_can_delete_native(),label+": bag delete control enabled")
	var opened: Dictionary=bag.request_selected_delete()
	if not ck(opened.get("pending",false),label+": delete confirmation opens "+str(opened)):return false
	ck(w.inventory==before,label+": opening the confirmation deletes nothing")
	var controller: Variant=h.original_main_ui_controller
	if is_instance_valid(controller) and controller.drop_confirm_is_open():
		var popup: RefCounted=controller.drop_confirm_popup()
		ck(popup.last_result.get("permanent_delete",false) or popup.get("_operation")=="delete",label+": the dialog is the permanent-delete dialog")
		if popup.stage=="keypad":
			ck(int(offered.maximum)>1,label+": quantity keypad only for several units")
			popup._set_count(quantity)
			popup._keypad_done()
		ck(popup.stage=="confirm",label+": separate confirmation step")
		var result: Dictionary=popup._confirm()
		ck(result.get("confirmed",false) and result.get("result",false)==true,label+": confirmation commits "+str(result)+" "+str(h.message_label.text if h.get("message_label") else ""))
	else:
		var dialog: Node=h.get_node("Root").find_child("TwilightConfirmation",false,false)
		if not ck(dialog!=null,label+": fallback confirmation dialog"):return false
		var committed: Dictionary=Delete.commit(w,offered,quantity)
		dialog.queue_free()
		ck(committed.get("ok",false),label+": fallback commit "+str(committed))
	await process_frame
	return true

func _run() -> void:
	if SOURCE.not_installed():
		print("DELETE_ANY_ITEM SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	root.size=Vector2i(2048,919)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w);w.save_timer=-100000
	if not ck(QA.enter_game(w),"actual Main entry"):
		finish();return
	await process_frame
	w.field_population.set_process(false);w.player.set_physics_process(false);w.player.set_auto_enabled(false)
	w._clear_monsters()
	h=w.hud;bag=h.lineage_inventory_ui
	if w.death_recovery.blocked():w.death_recovery.resurrect()
	w.inventory={};w.item_instances={};w.equipped_items=w._empty_equipment_slots()
	var refs: Dictionary={}
	refs["normal"]=grant(NORMAL,4)
	refs["equipment"]=grant(WEAPON,2)
	refs["bound"]=grant(BOUND,3)
	refs["not_deletable"]=grant(NOT_DELETABLE,1)
	refs["period"]=prior_period_stock()
	refs["card_currency"]=grant(CARD_COIN,3)
	# 재화 and an older equipment kept only as a name balance in older saves.
	w.inventory["명예 코인"]=5
	w.inventory["기르타스의 단검"]=1
	refs["coin"]=["명예 코인"]
	refs["legacy_equipment"]=["기르타스의 단검"]
	ck(w._save_game(true)==OK,"granted fixture saves")
	# A name balance the save owner turned into a physical unit is shown (and
	# deleted) as that unit.
	for kind: String in ["card_currency","coin","legacy_equipment"]:
		var shown: Array[String]=[]
		for name_value: String in refs[kind]:
			var unit: String=name_value
			for uid: String in w.item_instances:
				if w.item_instances[uid].get("name")==name_value:unit=name_value+"@@@"+uid;break
			shown.append(unit)
		refs[kind]=shown
	refs["held_reward"]=held_reward(HELD_QUEST)
	ck(not refs.held_reward.is_empty() and str(refs.held_reward[0]).begins_with("[원본 보상] "),"the quest owner issued a held reward with its receipt: "+str(refs.held_reward))
	refs["held_immediate"]=held_reward(IMMEDIATE_QUEST)
	var held: String=str(refs.held_reward[0]) if not refs.held_reward.is_empty() else ""
	ck(w._save_game(true)==OK and w.patch523_owner_state_problem.is_empty(),"held reward fixture saves")
	evidence["refs"]=refs
	# Original flags of the fixture rows (the user's "CanDelete" kinds).
	var flags: Dictionary={}
	for kind: String in refs:
		if refs[kind].is_empty():continue
		var reference: String=refs[kind][0]
		var id: String=reference.get_slice("@@@",1)
		var lookup: Dictionary=w.item_instances.get(id,{}).get("record",{}) if not id.is_empty() else w._find_catalog_item_record(reference)
		var archived: bool=kind=="period" and id.is_empty() and reference==prior_period_record.get("name","")
		var record: Dictionary=prior_period_record if archived else lookup
		var source: Dictionary=DEFINITION.item_definition(record).get("original_item",{}) if record.get("source_m_native_item",false) else {}
		flags[kind]={"IsDeletable":source.get("IsDeletable"),"TestItem":source.get("TestItem"),"slot":record.get("slot",""),"native":lookup.get("source_m_native_item",false),
			"definition_origin":"archived definition for prior name-only stock" if archived else "actual held/catalog lookup","lookup_source_id":lookup.get("sourceId",""),
			"delete_time":FIELDS.field(record,"source_delete_time_raw"),
			"quest_item":record.get("quest_item",false),"deadline":DEFINITION.deadline_problem(record) if record.get("source_m_native_item",false) else ""}
	evidence["flags"]=flags
	ck(flags.get("not_deletable",{}).get("IsDeletable")==false,"fixture holds an original IsDeletable=false row")
	ck(flags.get("period",{}).get("delete_time")!=null,"fixture holds an original 기간제 (DeleteTime) row")
	h.toggle_inventory()
	await process_frame
	await process_frame
	# Before any deletion: which kinds does the delete owner admit?
	var admitted: Dictionary={}
	for kind: String in refs:
		for reference: String in refs[kind]:
			var offered: Dictionary=Delete.quote(w,reference)
			admitted[kind+":"+reference.get_slice("@@@",1).left(8)]=str(offered.get("message","ok")) if not offered.get("ok",false) else "ok"
	evidence["admitted_before"]=admitted
	if not refs.normal.is_empty():
		ck(not Delete.quote(w,str(refs.normal[0]).get_slice("@@@",0)).get("ok",false),"a bare name never stands in for a physical unit the bag shows separately")
	# References that must follow the deleted items.
	var potion: String=str(refs.bound[0]).get_slice("@@@",0) if not refs.bound.is_empty() else ""
	w.ui_preferences[w.HUD_POTION_KEY]=potion
	for index: int in w.quickslots.size():w.quickslots[index]={}
	if not refs.bound.is_empty():w._on_quickslot_assignment_requested(0,"item",refs.bound[0])
	if not refs.normal.is_empty():w._on_quickslot_assignment_requested(1,"item",refs.normal[0])
	if not refs.coin.is_empty():w._on_quickslot_assignment_requested(2,"item",refs.coin[0])
	ck(str(w.quickslots[0].get("id",""))==potion,"bound potion registered on a quick slot")
	var spare: String=""
	var worn: String=""
	if refs.equipment.size()==2:
		worn=refs.equipment[0];spare=refs.equipment[1]
		var automation: Variant=w.inventory_automation
		var rule_name: String=spare.get_slice("@@@",0)
		automation.state.deposit.append({"name":rule_name,"id":spare.get_slice("@@@",1),"keep":0,"identity":automation._identity(rule_name,spare.get_slice("@@@",1))})
		w.equipped_items["weapon"]={"instance_id":worn.get_slice("@@@",1),"name":worn.get_slice("@@@",0)}
		w._invalidate_equipment_static()
	ck(w._save_game(true)==OK,"references fixture saves")
	# 1. Worn and locked items: the original refusal and a disabled trash.
	if not worn.is_empty():
		var refused: Dictionary=Delete.quote(w,worn)
		bag._select_item(worn)
		ck(not refused.get("ok",false) and refused.get("message")==WORN_OR_LOCKED and not bag.selected_can_delete_native(),"worn equipment: original #31582 refusal, trash disabled "+str(refused))
	if not refs.normal.is_empty():
		var lock_ref: String=refs.normal[0]
		w._set_item_locked(lock_ref,true)
		var refused: Dictionary=Delete.quote(w,lock_ref)
		ck(not refused.get("ok",false) and refused.get("message")==WORN_OR_LOCKED,"locked item: original #31582 refusal "+str(refused))
		w._set_item_locked(lock_ref,false)
	# 2. Delete one of each kind through the bag entry and the dialog.
	var deleted: Dictionary={}
	var plan: Array=[["normal",2],["bound",3],["not_deletable",1],["period",2],["card_currency",3],["coin",5],["legacy_equipment",1],["held_reward",1],["held_immediate",1],["equipment_spare",1]]
	for step: Array in plan:
		var kind: String=step[0]
		var reference: String=spare if kind=="equipment_spare" else (str(refs[kind][0]) if not refs.get(kind,[]).is_empty() else "")
		if not ck(not reference.is_empty(),kind+": fixture present"):continue
		var offered: Dictionary=Delete.quote(w,reference)
		var quantity: int=mini(int(step[1]),int(offered.get("maximum",step[1])))
		var before_count: int=int(w.inventory.get(reference.get_slice("@@@",0),0))
		if not await delete_through_dialog(kind,reference,quantity):continue
		var after_count: int=int(w.inventory.get(reference.get_slice("@@@",0),0))
		deleted[kind]={"reference":reference,"quantity":quantity,"before":before_count,"after":after_count,"message":str(h.message_label.text) if h.get("message_label") else ""}
		ck(after_count==before_count-quantity,kind+": bag count drops by %d (%d -> %d)" % [quantity,before_count,after_count])
		if quantity==int(offered.get("maximum",0)):ck(gone(reference),kind+": the unit leaves item_instances / the bag")
	evidence["deleted"]=deleted
	# Quest rewards also paid this potion: delete every remaining unit of it so
	# its quick slot and HUD potion choice have nothing left to point at.
	if not potion.is_empty():
		ck(not w.quickslots[0].is_empty() and str(w.ui_preferences.get(w.HUD_POTION_KEY,""))==potion if int(w.inventory.get(potion,0))>0 else true,"references stay while the potion is still held")
		for round: int in 8:
			if int(w.inventory.get(potion,0))<=0:break
			var remaining: String=potion
			for uid: String in w.item_instances:
				if w.item_instances[uid].get("name")==potion:remaining=potion+"@@@"+uid;break
			var offered: Dictionary=Delete.quote(w,remaining)
			if not ck(offered.get("ok",false),"remaining potion units are deletable: "+str(offered)):break
			await delete_through_dialog("bound_rest",remaining,int(offered.maximum))
		ck(int(w.inventory.get(potion,0))==0,"every unit of the potion deleted")
	# 3. The worn one after taking it off.
	if not worn.is_empty():
		w._unequip_item_reference(worn)
		ck(not w._is_instance_equipped(worn.get_slice("@@@",1)),"worn weapon taken off")
		if await delete_through_dialog("equipment_worn",worn,1):ck(gone(worn),"taken-off weapon deleted")
	# 4. References.
	ck(not w.ui_preferences.has(w.HUD_POTION_KEY),"HUD potion choice of the deleted potion is cleared")
	ck(w.quickslots[0].is_empty() and w.quickslots[2].is_empty(),"quick slots of fully deleted items are cleared: "+str([w.quickslots[0],w.quickslots[2]]))
	ck(str(w.quickslots[1].get("id",""))==str(refs.normal[0]).get_slice("@@@",0) if not refs.normal.is_empty() else true,"a quick slot of a still-held item stays")
	var rules: Array=w.inventory_automation.state.get("deposit",[])
	ck(not rules.any(func(rule: Dictionary) -> bool: return rule.get("id")==spare.get_slice("@@@",1)),"automation rule of the deleted unit is removed")
	var locks: Dictionary=w.ui_preferences.get("item_locks",{})
	var order: Array=w.ui_preferences.get("inventory_order",[])
	for kind: String in deleted:
		var reference: String=deleted[kind].reference
		if gone(reference):ck(not locks.has(reference) and not order.has(reference),kind+": no lock or bag-order entry remains")
	# 5. Receipts and reload.
	var problem: String=STACK.override_error(w,{})
	evidence["ownership_proof"]=problem
	ck(problem.is_empty(),"live bag ownership proof after deletions: "+problem)
	if not refs.normal.is_empty():ck(int(STACK.proof(w,str(refs.normal[0]).get_slice("@@@",1)).get("remaining",-1))==2,"partially deleted native stack keeps a valid proof with 2 left")
	var expected_bag: Dictionary=w.inventory.duplicate(true)
	var expected_ids: Array=w.item_instances.keys();expected_ids.sort()
	ck(w._save_game(true)==OK,"post-deletion save")
	w._load_game(true)
	await process_frame
	var ids_after: Array=w.item_instances.keys();ids_after.sort()
	evidence["owner_problem"]=w.patch523_owner_state_problem
	ck(w.patch523_owner_state_problem.is_empty(),"reload: patch523_owner_state_problem empty: "+w.patch523_owner_state_problem)
	var normal_bag: Callable=func(value: Dictionary) -> Dictionary:
		var out: Dictionary={}
		for key: Variant in value:out[str(key)]=int(value[key])
		return out
	ck(normal_bag.call(w.inventory)==normal_bag.call(expected_bag),"reload: same bag "+JSON.stringify(w.inventory)+" vs "+JSON.stringify(expected_bag))
	ck(ids_after==expected_ids,"reload: same physical units")
	ck(not w.quest_service.save_blocked,"reload: quest ledger accepted")
	if not held.is_empty():
		var uid: String=held.get_slice("@@@",1)
		var receipt_rows: Array=w.quest_service.item_grants.get(HELD_QUEST,[])
		evidence["held_receipts"]=receipt_rows
		ck(not w.item_instances.has(uid) and receipt_rows.any(func(row: Dictionary) -> bool: return row.get("origin")=="held_use" and int(row.get("used_quantity",0))==int(row.get("quantity",-1))),"held reward: grant ledger records the whole grant as used")
	ck(w._save_game(true)==OK,"a further ordinary save after reload")
	finish()
