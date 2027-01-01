extends "res://tests/source_inventory_controls_main_test.gd"
## User report "퀘스트보상 장비들은 삭제도 판매도 안되고". With the original 523 pack,
## actual Main and real touches on the original bag:
## worn quest reward gear comes off (장착 -> 해제) and is then deleted through the
## original dialog or sold to the original buyer, for every quest gear class the
## current reward plans pay; also from a save in which it is already worn.
## A record that really changed (강화, 축복, 속성, 각인, other enchant data, another
## identity) is never accepted as the quest piece and gets no quest effect; as
## ordinary gear it comes off, is worn again and is deleted. The 장비 SET switch
## takes quest gear off and puts it on.
## Without the pack: SKIPPED (not a pass).
const OWN=preload("res://scripts/quests/quest_reward_ownership.gd")
const GEAR=preload("res://scripts/quests/quest_equipment523.gd")
const DROPS=preload("res://scripts/loot/patch523_monster_drops.gd")
const PREPARE=preload("res://scripts/crafting/patch523_enhancement.gd")
const FIXTURE=preload("res://tests/support/held_quest_reward523.gd")
const BLESS=preload("res://scripts/refine523/bless_refine523_service.gd")
const HELD: String="[원본 보상] "
const UID: String="9001"
var evidence: Dictionary={"worn":{},"skipped_classes":{},"effects":{}}
var rewards: Dictionary={} ## item class -> {quest, item}

func result_marker() -> String:return "QUEST_GEAR_DISPOSE_RESULT"
func pack_part_ran(_source: String) -> bool:return installed_exact
func pack_part() -> String:return "quest reward gear taken off, deleted and sold on actual Main"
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
	collect_rewards()
	if not ck(rewards.size()>=60,"the original reward plans pay quest gear: "+str(rewards.size())):return
	await parts()
	print(result_marker().trim_suffix("RESULT")+"EVIDENCE ",JSON.stringify(evidence))

func parts() -> void:
	await worn_classes()
	await already_worn_save()
	await changed_records()
	await enchanted_gear()
	await set_switch()
	await locked_gear()

## --- Fixture: the held row quest_auto_runner wrote until 2027-01-01 for one paid
## reward; a save of that build still holds it, and the load makes it plain gear. ---

func collect_rewards() -> void:
	var service: Variant=w.quest_service
	w.quest_auto.refresh_context(w)
	for row: Dictionary in service.source.quests:
		var quest: Dictionary=service.full(row,false)
		for reward: Dictionary in quest.get("source_rewards",[]):
			if reward.get("type_name")!="Item":continue
			var id: int=int(reward.RewardClassID)
			if rewards.has(id) or not DROPS.equipment(DROPS.definition_id(str(id)).get("native_record",{})):continue
			var context: Dictionary=w.quest_auto.context.duplicate()
			if int(reward.CharacterClassID)!=0:context["class_id"]=int(reward.CharacterClassID)
			var plan: Dictionary=service.source.reward_plan(quest,context)
			if not plan.ok:continue
			for item: Dictionary in plan.items:
				if int(item.get("source_reward_id",0))==int(reward.ID):
					rewards[id]={"quest":str(quest.id),"item":item.merged({"record":FIXTURE.held_record(reward)},true),"immediate":bool(reward.UseImmediately)}

func reset() -> void:
	w.inventory={};w.item_instances={};w.equipped_items=w._empty_equipment_slots()
	w.quest_service.item_grants={};w.quest_service.save_blocked=false
	w.consumable_service.import_state({})
	w.ui_preferences["item_locks"]={}
	w.mark_ownership_changed();w._invalidate_equipment_static()
	w.hp=w._effective_max_hp()

## The held reward `id` in the bag; its reference.
func give(id: int,uid: String=UID) -> String:
	var paid: Dictionary=rewards[id]
	var record: Dictionary=paid.item.record.duplicate(true)
	w.quest_service.claimed[paid.quest]=true
	w.item_instances[uid]={"name":str(record.name),"level":0,"record":record,"quest_reward_receipt":{"schema":1,"quest_id":paid.quest,"reward_id":int(paid.item.source_reward_id),"item_class_id":id,"bless_code_id":int(paid.item.get("source_bless_code_id",1)),"source_sha256":w.quest_service.source.SOURCE_SHA,"quantity":int(paid.item.quantity)},"source_reward_quantity":int(paid.item.quantity)}
	w.inventory[record.name]=int(w.inventory.get(record.name,0))+int(paid.item.quantity)
	w.mark_ownership_changed()
	return str(record.name)+"@@@"+uid

func open_bag() -> bool:
	w._publish_player_hud(false);h.refresh_inventory(w.inventory)
	if not h.original_inventory_is_open():h.toggle_inventory()
	await frames()
	if not ck(h.original_inventory_is_open(),"original bag open"):return false
	view=controller._inventory_view
	return true

## First touch shows the marker, the second one does it.
func bag_action(reference: String,marker: String) -> bool:
	if not await open_bag():return false
	bag.disarm_item_action()
	var slot: Control=view._hits.get(reference,{}).get("control")
	if not ck(is_instance_valid(slot),"bag slot of "+reference):return false
	await tap(slot,marker+" "+reference)
	if not ck(bag.item_action_label(reference)==marker,"first touch shows "+marker+" on "+reference+": "+str(bag.item_action_label(reference))):return false
	h.message_label.text=""
	await tap(view._hits.get(reference,{}).get("control"),marker+" again "+reference)
	await frames()
	return true

func output() -> String:
	for uid: String in w.item_instances:
		if w.item_instances[uid].has("quest_equipment_lineage") or w.item_instances[uid].get("source_m_reward_proof",{}).get("supplier",{}).get("kind")=="quest_equipment_current523":return uid
	return ""

func reference_of(uid: String) -> String:return str(w.item_instances[uid].name)+"@@@"+uid

## Wear the held reward by touch; the worn physical ID ("" when refused).
func wear(id: int) -> String:
	reset()
	var reference: String=give(id)
	if not ck(w._save_game(true)==OK,"#%d: held fixture saves" % id):return ""
	if not await bag_action(reference,"사용"):return "" ## the held row offers 사용
	var uid: String=output()
	if uid.is_empty() or not w._is_instance_equipped(uid):
		evidence.skipped_classes[str(id)]=str(h.message_label.text)
		return ""
	return uid

func take_off(uid: String,label: String) -> bool:
	if not await bag_action(reference_of(uid),"해제"):return false
	return ck(not w._is_instance_equipped(uid) and w.item_instances.has(uid),label+": 해제 takes it off: "+str(h.message_label.text))

func delete_by_touch(reference: String,label: String) -> bool:
	var name_value: String=reference.get_slice("@@@",0)
	var uid: String=reference.get_slice("@@@",1)
	if not await open_bag():return false
	bag.disarm_item_action()
	if not await select_reference(reference):return false
	if not await open_delete():return false
	ck(w.item_instances.has(uid),label+": the confirmation alone deletes nothing")
	if not ck(delete_dialog().stage=="confirm",label+": one piece goes straight to the confirmation"):return false
	await tap(popup_button(delete_dialog(),"Btn_Yes"),"permanent deletion")
	return ck(not w.item_instances.has(uid) and int(w.inventory.get(name_value,0))==0,label+": deleted: "+str(h.message_label.text))

func reload(label: String) -> bool:
	var bag_before: Dictionary=counts();var gold: int=int(w.gold)
	var claims: Dictionary=w.quest_service.claimed.duplicate(true)
	ck(w._save_game(true)==OK,label+": saves")
	w._load_game(true);await frames()
	return ck(w.patch523_owner_state_problem.is_empty() and not w.quest_service.save_blocked and counts()==bag_before and int(w.gold)==gold and w.quest_service.claimed==claims,label+": reload keeps bag, adena and quest completions: "+w.patch523_owner_state_problem)

func counts() -> Dictionary:
	var out: Dictionary={}
	for key: Variant in w.inventory:
		if int(w.inventory[key])>0:out[str(key)]=int(w.inventory[key])
	return out

## --- 1. Every quest gear class: worn, taken off, deleted / sold ------------------

func worn_classes() -> void:
	var done: int=0
	for id: int in GEAR.IDS:
		if not rewards.has(id) or rewards[id].immediate:
			evidence.skipped_classes[str(id)]="immediate reward" if rewards.has(id) else "not paid by the current plan"
			continue
		var label: String="#%d %s" % [id,str(rewards[id].item.record.source_display_name)]
		var uid: String=await wear(id)
		if uid.is_empty():continue
		done+=1
		effects_once(id,uid)
		# The enchant step writes only fields the comparison knows about.
		var canonical: Dictionary=w.quest_item_provider.equipment_owner.profile(id,1)
		var stored: Dictionary=w.item_instances[uid].record
		var extra: Array=stored.keys().filter(func(key: String) -> bool:return not canonical.has(key) and key!="bless_state")
		ck(not extra.is_empty() and w.quest_item_provider.equipment_owner.has_method("_prepared_fields") and extra.all(func(key: String) -> bool:return key in w.quest_item_provider.equipment_owner._prepared_fields(w,canonical)),label+": added fields are the enchant step's own: "+str(extra))
		if done==1 or done%6==0:
			# Wear again after taking off: the same physical piece.
			if await take_off(uid,label+" (first)") and await bag_action(reference_of(uid),"장착"):
				ck(w._is_instance_equipped(uid),label+": the same piece can be worn again: "+str(h.message_label.text))
		if done%2==0:
			await reload(label+" worn")
			# The load makes it plain gear; its original effects still count once.
			ck(not w.item_instances[uid].has("quest_source_input_receipt") and BLESS.plain_entry(w.item_instances[uid]),label+": plain gear after the load: "+str(w.item_instances[uid].keys()))
			effects_once(id,uid,false)
		if not await take_off(uid,label):continue
		var reference: String=reference_of(uid)
		if await delete_by_touch(reference,label):await reload(label+" deleted")
		uid=await wear(id)
		if uid.is_empty() or not await take_off(uid,label+" (sale)"):continue
		reference=reference_of(uid)
		var row: Dictionary=w.source_shop.buy_row(id)
		var gold: int=int(w.gold)
		var sold: Dictionary=w.source_shop.sell_to_merchant(reference.get_slice("@@@",0),1,uid)
		var price: int=0
		if not row.is_empty():
			@warning_ignore("integer_division")
			price=int(SOURCE.row("ItemClass",id).Cost)*int(row.Percentage)*int(row.get("Amount",1))/100
		if ck(sold.get("ok",false)==(price>0) and int(w.gold)==gold+price and w.item_instances.has(uid)==(price<=0),label+": sold at the original price %d: %s" % [price,str(sold.get("reason",""))]):
			await reload(label+" sold")
		evidence.worn[str(id)]=price
	ck(done>=25,"quest gear classes worn, taken off, deleted and sold: %d %s" % [done,str(evidence.skipped_classes)])

## Original per-item effects count once while the gear is worn.
func effects_once(id: int,uid: String,quest_record: bool=true) -> void:
	var owner: Variant=w.quest_item_provider.equipment_owner
	ck(owner._state_matches(w,uid).get("ok",false)==quest_record,"#%d: worn gear is recognised" % id)
	var regen: Dictionary={}
	for row: Dictionary in DROPS.definition_id(str(id)).get("item_bonus",[]):
		if row.bonus_type.Name in ["RegenHP","RegenMP"]:regen[str(row.bonus_type.Name)]=int(row.bonus.Value)
	w._invalidate_equipment_static();w._refresh_equipment_effects()
	var passive: Dictionary=w.equipment_effects.source_item_passives
	var quest: Dictionary={}
	for record: Dictionary in w._all_equipped_records():
		var part: Dictionary=owner.recovery_for_worn(w,record)
		for key: String in part:quest[key]=int(quest.get(key,0))+int(part[key])
	if not regen.is_empty() or not quest.is_empty():
		evidence.effects[str(id)]={"original":regen,"passive":passive.duplicate(),"quest_owner":quest}
		ck(int(passive.get("RegenHP",0))+int(quest.get("hp",0))==int(regen.get("RegenHP",0)) and int(passive.get("RegenMP",0))+int(quest.get("mp",0))==int(regen.get("RegenMP",0)),"#%d: original recovery counts once: %s" % [id,str(evidence.effects[str(id)])])
	var percent: float=w._equipment_inven_sum("magic_damage_reduction_pct")
	var after: int=owner.reduce_hit(w,10000,"magic")
	if id==30213 or percent>0.0 or after!=10000:
		evidence.effects[str(id)+" magic"]={"shared_percent":percent,"quest_owner_10000_to":after}
		ck(is_equal_approx(percent+float(10000-after)/100.0,3.0),"#%d: the original 3%% magic reduction counts once: %s" % [id,str(evidence.effects[str(id)+" magic"])])

## --- 2. A save in which the gear is already worn ----------------------------------

func already_worn_save() -> void:
	# --old-save=<file>: a save written by the build that could not take it off.
	var path: String=""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--write-worn-save="):path=argument.trim_prefix("--write-worn-save=")
	var uid: String=await wear(427)
	if not ck(not uid.is_empty(),"은장검 worn"):return
	ck(w._save_game(true)==OK,"save with worn quest gear")
	if not path.is_empty():DirAccess.copy_absolute(w.save_path(),path)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--old-save="):
			DirAccess.copy_absolute(argument.trim_prefix("--old-save="),w.save_path())
			evidence["old_save"]=true
	reset()
	w._load_game(true);await frames()
	uid=output()
	if not ck(not uid.is_empty() and w._is_instance_equipped(uid),"the loaded save still wears it: "+w.patch523_owner_state_problem):return
	ck(not Delete.quote(w,reference_of(uid)).get("ok",false),"worn: deletion stays refused")
	ck(not w.source_shop.sale_quote(str(w.item_instances[uid].name),1,uid).get("ok",false),"worn: sale stays refused")
	if not await take_off(uid,"loaded save"):return
	if await delete_by_touch(reference_of(uid),"loaded save"):await reload("loaded save deleted")

## --- 3. Really changed records stay protected --------------------------------------

func changed_records() -> void:
	var uid: String=await wear(427)
	if not ck(not uid.is_empty(),"은장검 worn for the refusals"):return
	var owner: Variant=w.quest_item_provider.equipment_owner
	var original: Dictionary=w.item_instances[uid].duplicate(true)
	ck(owner._state_matches(w,uid).get("ok",false),"unchanged record accepted")
	# Evidence only: whether the ordinary enhancement offers this worn piece.
	evidence["enhancement_offers_quest_gear"]=w._enhancement_candidates("weapon","normal").any(func(row: Dictionary) -> bool:return JSON.stringify(row).contains(uid))
	var changes: Dictionary={
		"강화 +1":func(p: Dictionary) -> void:p.level=1,
		"축복":func(p: Dictionary) -> void:p.bless_state="blessed",
		"속성":func(p: Dictionary) -> void:p.element="fire";p.element_level=1,
		"각인":func(p: Dictionary) -> void:p.record["bound"]=not bool(p.record.get("bound",false)),
		"ItemClass":func(p: Dictionary) -> void:p.record["source_item_class_id"]=249,
		"이름":func(p: Dictionary) -> void:p.record["name"]="다른 검",
		"능력치":func(p: Dictionary) -> void:p.record["small_damage"]=int(p.record.get("small_damage",0))+1,
		"다른 추가 필드":func(p: Dictionary) -> void:p.record["custom_bonus"]=1,
		"출처 없는 강화표":func(p: Dictionary) -> void:p.record.erase("patch523_effect_basis"),
		"출처가 다른 강화표":func(p: Dictionary) -> void:p.record["patch523_effect_basis"]={"selection":"custom"},
		"영수증":func(p: Dictionary) -> void:p.quest_source_input_receipt["reward_id"]=int(p.quest_source_input_receipt.reward_id)+1,
		"모르는 개체 필드":func(p: Dictionary) -> void:p["future_state"]=true,
	}
	for what: String in changes:
		var changed: Dictionary=original.duplicate(true)
		changes[what].call(changed)
		w.item_instances[uid]=changed
		ck(not owner._state_matches(w,uid).get("ok",false) and not owner.quote(w,uid,"",true).get("ok",false),what+": a changed record is still refused")
	w.item_instances[uid]=original
	w.mark_ownership_changed()
	ck(owner._state_matches(w,uid).get("ok",false),"the untouched record is accepted again")

## --- 4. A piece the player enhanced / blessed is ordinary gear -----------------------

func enchanted_gear() -> void:
	for what: String in ["강화 +1","축복"]:
		var uid: String=await wear(427)
		if not ck(not uid.is_empty(),what+": 은장검 worn"):return
		if what=="축복":
			# As consumable_service leaves a blessed piece.
			var piece: Dictionary=w.item_instances[uid]
			piece.merge({"bless_state":"blessed","blessed":true,"source_bless_code":2},true)
			piece.record.merge({"bless_state":"blessed","blessed":true,"source_bless_raw":2},true)
			piece.record=PREPARE.prepare(w.patch523_equipment,piece.record,2)
		else:w.item_instances[uid].level=1
		w.mark_ownership_changed();w._invalidate_equipment_static()
		await reload(what+" worn")
		if not await take_off(uid,what):continue
		if await bag_action(reference_of(uid),"장착"):ck(w._is_instance_equipped(uid),what+": worn again: "+str(h.message_label.text))
		if not await take_off(uid,what+" (again)"):continue
		var sale: Dictionary=w.source_shop.sale_quote(str(w.item_instances[uid].name),1,uid)
		evidence[what+" sale"]=str(sale.get("reason",sale.get("payment","")))
		ck(not sale.ok,what+": the original buys normal bless +0 only")
		if await delete_by_touch(reference_of(uid),what):await reload(what+" deleted")
	# A tampered record worn through the ordinary code gets no quest effect.
	var uid: String=await wear(30213)
	if not ck(not uid.is_empty(),"각반 worn"):return
	var owner: Variant=w.quest_item_provider.equipment_owner
	w.item_instances[uid].quest_source_input_receipt["reward_id"]=1
	w.equipped_items.gaiters.erase("magic_damage_reduction_pct")
	ck(owner.reduce_hit(w,10000,"magic")==10000,"a tampered receipt gets no quest magic reduction")
	w._invalidate_equipment_static()
	for record: Dictionary in w._all_equipped_records():ck(owner.recovery_for_worn(w,record).is_empty(),"a tampered receipt gets no quest recovery")

func set_switch() -> void:
	var uid: String=await wear(427)
	if not ck(not uid.is_empty(),"은장검 worn for the SET switch"):return
	w.equipment_sets=w.EQUIPMENT_SETS.default_state()
	ck(w.switch_equipment_set(1).get("ok",false) and w._is_instance_equipped(uid),"an unused SET starts with the worn gear")
	if not await take_off(uid,"SET 2"):return
	ck(w.switch_equipment_set(0).get("ok",false) and w._is_instance_equipped(uid),"SET 1 puts the quest gear on: "+str(h.message_label.text))
	ck(w.switch_equipment_set(1).get("ok",false) and not w._is_instance_equipped(uid),"SET 2 takes the quest gear off: "+str(h.message_label.text))
	await reload("SET switched")

## A locked worn piece comes off like ordinary locked gear and stays locked.
func locked_gear() -> void:
	var uid: String=await wear(427)
	if not ck(not uid.is_empty(),"은장검 worn for the lock"):return
	var reference: String=reference_of(uid)
	w._set_item_locked(reference,true)
	if not await take_off(uid,"locked"):return
	ck(w._item_locked(reference.get_slice("@@@",0),uid) and not Delete.quote(w,reference).get("ok",false) and not w.source_shop.sale_quote(reference.get_slice("@@@",0),1,uid).get("ok",false),"the lock stays and still refuses deletion and sale")
	ck(not w.quest_item_provider.equipment_owner.quote(w,uid).get("ok",false),"wearing a locked piece stays refused")
	w._set_item_locked(reference,false)
	w.equipment_sets=w.EQUIPMENT_SETS.default_state()
	w.switch_equipment_set(1)
	if not await bag_action(reference,"장착") or not ck(w._is_instance_equipped(uid),"worn in SET 2 only"):return
	w._set_item_locked(reference,true)
	w.equipment_sets.sets[0]={"slots":{}}
	ck(w.switch_equipment_set(0).get("ok",false) and not w._is_instance_equipped(uid) and w._item_locked(reference.get_slice("@@@",0),uid),"the SET switch takes a locked piece off, lock kept: "+str(h.message_label.text))
	w._set_item_locked(reference,false)
	if await delete_by_touch(reference,"unlocked again"):await reload("unlocked again deleted")
