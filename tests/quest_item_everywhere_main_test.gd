extends "res://tests/source_inventory_controls_main_test.gd"
## 사용자 보고 2027-01-01 "퀘스트 아이템들도 제작처럼 id가 다른듯": quest gear, the
## craft coins and arrows came as "[원본 보상] …" pieces that no other owner took,
## although the original 컬렉션 names exactly the 각인 classes the quests give.
## Actual Main with the original pack, every such reward through the real claim:
## - gear is the same bag entry another supplier of its class writes: 컬렉션 marks
##   and registers it, 강화 and 용해 offer it; coins add to their wallet, arrows to
##   the shop's count;
## - an older save's held, partly used, locked and worn pieces become the same
##   items on load: nothing is lost, the lock stays, a second load changes nothing;
## - unchanged: bought for adena only, never stored, a claim is paid once.
const HELD=preload("res://scripts/quests/quest_held_trade523.gd")
const QUESTS=preload("res://scripts/quests/source_quest523.gd")
const FIXTURE=preload("res://tests/support/held_quest_reward523.gd")
const DROPS=preload("res://scripts/loot/patch523_monster_drops.gd")
const AMMO=preload("res://scripts/shop/source523_ammo.gd")
const REFINE=preload("res://scripts/refine523/bless_refine523_service.gd")
const OWN=preload("res://scripts/quests/quest_reward_ownership.gd")
const CLOAK: int=305 ## 마법 망토 (각인)
const RING: int=2862 ## 항마의 반지 (각인)
const SWORD: int=427 ## 은장검 (각인)
const ARROW: int=337
const LONGSWORD: int=929 ## 장검 (각인)
var rewards: Dictionary={} ## item class -> {quest, reward, class_id}
var evidence: Dictionary={}

func result_marker() -> String:return "QUEST_ITEM_EVERYWHERE_RESULT"
func pack_part_ran(_source: String) -> bool:return installed_exact
func pack_part() -> String:return "quest rewards used like every other item on actual Main"
func pack_part_other() -> String:return ""

func exact(_archive: String) -> void:
	installed_exact=true
	controller=h.original_main_ui_controller
	w.level=90
	if w.death_recovery.blocked():w.death_recovery.resurrect()
	collect()
	if ck(rewards.size()>=70 and rewards.has(CLOAK) and rewards.has(ARROW),"the original rewards pay gear, coins and arrows: %d" % rewards.size()):
		claims()
		wearing()
		registration()
		older_save()
	print("QUEST_ITEM_EVERYWHERE_EVIDENCE ",JSON.stringify(evidence))

func collect() -> void:
	var service: Variant=w.quest_service
	for row: Dictionary in service.source.quests:
		var quest: Dictionary=service.full(row,false)
		for reward: Dictionary in quest.get("source_rewards",[]):
			var id: int=int(reward.get("RewardClassID",0))
			if reward.get("type_name")!="Item" or rewards.has(id) or reward.source_item.get("TestItem",true):continue
			if SUPPLY.coin_wallet(id).is_empty() and not AMMO.FAMILIES.has(id) and not DROPS.equipment(DROPS.definition_id(str(id)).get("native_record",{})):continue
			if QUESTS.TUTORIAL.quest(QUESTS.TUTORIAL.quest_row_id(row)):continue
			rewards[id]={"quest":str(quest.id),"reward":reward,"class_id":int(reward.CharacterClassID)}

func reset() -> void:
	w.inventory={};w.item_instances={};w.equipped_items=w._empty_equipment_slots()
	w.quest_service.import_state({"schema_version":2})
	w.ui_preferences["item_locks"]={}
	w.mark_ownership_changed();w._invalidate_equipment_static()

## The reward `id` as the quest pays it now.
func paid(id: int) -> Dictionary:
	var context: Dictionary=w.quest_auto.context.duplicate()
	if rewards[id].class_id!=0:context["class_id"]=rewards[id].class_id
	var plan: Dictionary=w.quest_service.source.reward_plan(w.quest_service.full_quest(rewards[id].quest),context)
	for item: Dictionary in plan.get("items",[]):
		if int(item.source_reward_id)==int(rewards[id].reward.ID):return item
	return {}

## The real claim of its quest, its parents done. "" or the refusal.
func claim(id: int) -> String:
	var quest: Dictionary=w.quest_service.full_quest(rewards[id].quest)
	for condition: Dictionary in quest.prerequisites:
		if condition.type_name=="Quest":w.quest_service.claimed["m523:quest:"+str(int(condition.Value))]=true
		if condition.type_name=="Class":as_class(int(condition.Value))
	if rewards[id].class_id!=0:as_class(rewards[id].class_id)
	return "" if w.quest_auto.claim(w,rewards[id].quest) else str(w.quest_auto.failures.get(rewards[id].quest,h.message_label.text))

func as_class(class_id: int) -> void:
	for job: String in w.quest_service.source.class_ids:
		if int(w.quest_service.source.class_ids[job])==class_id:w.job_class=job

func pieces(id: int) -> Array:
	return w.item_instances.keys().filter(func(uid: String) -> bool:return int(w.item_instances[uid].get("record",{}).get("source_item_class_id",0))==id)

func marked(id: int) -> bool:
	w.item_book523._bag_valid=false
	w.item_book523._index_bag()
	return w.item_book523._bag.has(id)

func claims() -> void:
	var closed: Dictionary={}
	var gear: int=0
	var registrable: Array=[]
	w.item_book523.prepare()
	for id: int in rewards:
		reset()
		var amount: int=int(rewards[id].reward.Amount)
		var title: String=str(rewards[id].reward.source_item.Name)
		var problem: String=claim(id)
		if problem.is_empty() and paid(id).is_empty():continue # a deleted item: its quest pays the rest
		if not problem.is_empty():
			closed[str(id)+" "+title]=problem
			# A closed quest still shows what it would pay.
			ck(not paid(id).get("record",{}).get("source_pending_use",false),"%d %s: no held form" % [id,title])
			continue
		ck(not w.inventory.keys().any(func(key: String) -> bool:return key.begins_with(HELD.PREFIX) and key.contains(title)),"%d %s: no held piece" % [id,title])
		if not SUPPLY.coin_wallet(id).is_empty():
			ck(int(w.inventory.get(SUPPLY.coin_wallet(id),0))==amount and pieces(id).is_empty(),"%d %s: %d in the wallet" % [id,title,amount])
			continue
		if AMMO.FAMILIES.has(id):
			var name: String=str(AMMO._items()[str(id)].name)
			ck(int(w.inventory.get(name,0))==amount and not AMMO.definition(w._find_catalog_item_record(name)).is_empty() and pieces(id).is_empty(),"%d %s: %d %s as from the shop" % [id,title,amount,name])
			continue
		gear+=1
		var held: Array=pieces(id)
		if not ck(held.size()==amount,"%d %s: in the bag" % [id,title]):continue
		if not ck(SUPPLY.commit(w,[{"item_class_id":id,"amount":1,"bless_raw":int(rewards[id].reward.ItemBlessCodeID),"enchant":0}],{"kind":"qa_shop"}),"%d %s: the same item from a shop" % [id,title]):continue
		w._sync_item_instances()
		var entry: Dictionary=w.item_instances[held[0]]
		for uid: String in pieces(id):
			if uid in held:continue
			var other: Dictionary=w.item_instances[uid].duplicate();var mine: Dictionary=entry.duplicate()
			var proof: Dictionary=other.source_m_reward_proof
			other.erase("source_m_reward_proof");mine.erase("source_m_reward_proof")
			ck(mine==other and entry.source_m_reward_proof.keys()==proof.keys(),"%d %s: the same entry as from a shop" % [id,title])
			w.item_instances.erase(uid)
		w.inventory[entry.name]=held.size();w.mark_ownership_changed()
		ck(REFINE.plain_entry(entry),"%d %s: plain gear" % [id,title])
		ck(HELD.from_quest(w,held[0]),"%d %s: still quest gear for the buyers" % [id,title])
		ck(not w._warehouse_refusal(entry.name,"deposit",held[0]).is_empty(),"%d %s: not stored" % [id,title])
		if not w.item_book523.source.item_rows(id).is_empty():
			registrable.append(id)
			ck(marked(id),"%d %s: marked for its collection slots" % [id,title])
		if SOURCE.row("ItemClass",id).IsSoluble:
			var quote: Dictionary=REFINE.dissolve_quote(w,[held[0]])
			ck(quote.get("code","")!="extra_record","%d %s: 용해 reads it: %s" % [id,title,quote.get("reason","")])
		ck(REFINE.refine_recipe(w,held[0]).get("code","")!="extra_record","%d %s: 연마 reads it" % [id,title])
	evidence["closed"]=closed
	ck(gear>=55 and registrable.size()>=40,"%d classes of gear came, %d have collection slots" % [gear,registrable.size()])

## Gear the quest just gave is put on like any other, the starting 장검 (an
## original 즉시 사용 reward no one could wear before) too, and stays plain gear.
func wearing() -> void:
	for id: int in [CLOAK,LONGSWORD]:
		reset()
		if not ck(claim(id).is_empty() and pieces(id).size()==1,"%d is paid" % id):continue
		var uid: String=pieces(id)[0]
		w._on_inventory_item_activated(str(w.item_instances[uid].name)+"@@@"+uid)
		ck(w._is_instance_equipped(uid) and pieces(id)==[uid] and REFINE.plain_entry(w.item_instances[uid]),"%d is worn as plain gear: %s" % [id,str(h.message_label.text)])

## Registers the cloak from the quest, saves and loads; its quest stays done.
func registration() -> void:
	reset()
	if not ck(claim(CLOAK).is_empty() and claim(CLOAK)!="","one claim pays the cloak"):return
	var uid: String=pieces(CLOAK)[0]
	var item: String=w.item_instances[uid].name
	ck(w._enhancement_candidates("armor","normal","").any(func(row: Dictionary) -> bool:return row.get("instance_id")==uid) if w._enhancement_kind_for_record(w.item_instances[uid].record)=="armor" else false,"강화 lists it")
	var done: bool=false
	for row: Dictionary in w.item_book523.source.item_rows(CLOAK):
		for card: Dictionary in row.cards:
			for option: Dictionary in card.items:
				if done or int(option.item_class_id)!=CLOAK or int(option.bless)!=1:continue
				# Raised to the rank its slot asks for.
				w.item_instances[uid]["level"]=int(option.enchant);w._sync_item_instances();w.mark_ownership_changed()
				var offer: Dictionary=w.item_book523.quote(str(row.id),str(card.id))
				if not ck(offer.get("ok",false),"its slot takes the +%d cloak: %s" % [int(option.enchant),offer.get("reason","")]):return
				done=w.item_book523.execute(str(row.id),str(card.id),int(w.item_book523.state.revision)).get("ok",false) and w.item_book523.card_registered(str(row.id),str(card.id))
	ck(done and not w.item_instances.has(uid) and not w.inventory.has(item),"the registered cloak is gone")
	ck(w._save_game(true)==OK,"saved");w._load_game(true)
	ck(pieces(CLOAK).is_empty() and w.quest_service.claimed.has(rewards[CLOAK].quest) and not w.quest_service.save_blocked,"reload keeps the slot and the finished quest")

## The entry builds before 2027-01-01 wrote for a reward; `left` of its amount.
func held(id: int,uid: String,left: int=-1) -> String:
	var reward: Dictionary=rewards[id].reward
	var record: Dictionary=FIXTURE.held_record(reward,"실제 아이템 소비자 미연결")
	var amount: int=int(reward.Amount)
	w.quest_service.claimed[rewards[id].quest]=true
	w.item_instances[uid]={"name":str(record.name),"level":0,"record":record,"source_reward_quantity":amount if left<0 else left,
		"quest_reward_receipt":{"schema":1,"quest_id":rewards[id].quest,"reward_id":int(reward.ID),"item_class_id":id,"bless_code_id":int(reward.ItemBlessCodeID),"quantity":amount,"source_sha256":QUESTS.SOURCE_SHA}}
	w.inventory[record.name]=int(w.inventory.get(record.name,0))+(amount if left<0 else left)
	w.mark_ownership_changed()
	return str(record.name)

func older_save() -> void:
	reset()
	w.job_class="기사"
	var coin: int=3242
	held(CLOAK,"9001")
	var locked: String=held(RING,"9002")
	w.ui_preferences.item_locks[locked+"@@@9002"]=true
	held(coin,"9003")
	# 4,999 of the arrows were used through the held form.
	held(ARROW,"9004",int(rewards[ARROW].reward.Amount)-4999)
	w.quest_service.item_grants[rewards[ARROW].quest]=[{"schema":1,"origin":"held_use","source_sha256":QUESTS.SOURCE_SHA,"reward_id":int(rewards[ARROW].reward.ID),"item_class_id":ARROW,"quantity":int(rewards[ARROW].reward.Amount),"bless_raw":1,
		"inventory_key":str(w.item_instances["9004"].name),"pack_sha256":"0".repeat(64),"used_quantity":4999}]
	held(SWORD,"9005")
	# The sword was put on by an older build.
	var worn: Dictionary=w.quest_item_provider.equipment_owner.commit(w,w.quest_item_provider.equipment_owner.quote(w,"9005"))
	evidence["worn"]=str(worn.get("reason","ok"))
	var coins: int=int(rewards[coin].reward.Amount);var arrows: int=int(rewards[ARROW].reward.Amount)-4999
	ck(w._save_game(true)==OK,"the older save")
	for pass_label: String in ["first load","second load"]:
		w._load_game(true)
		ck(not w.quest_service.save_blocked and str(w.patch523_owner_state_problem).is_empty(),pass_label+": the save opens")
		ck(not w.inventory.keys().any(func(key: String) -> bool:return key.begins_with(HELD.PREFIX)),pass_label+": no held piece is left: "+str(w.inventory.keys()))
		for id: int in [CLOAK,RING,SWORD]:
			var found: Array=pieces(id)
			if not ck(found.size()==1 and int(w.inventory.get(w.item_instances[found[0]].name,0))==1,"%s: one %d" % [pass_label,id]):continue
			ck(REFINE.plain_entry(w.item_instances[found[0]]) and HELD.from_quest(w,found[0]),"%s: %d is plain quest gear" % [pass_label,id])
			ck(w._item_locked(w.item_instances[found[0]].name,found[0])==(id==RING),"%s: %d keeps its lock state" % [pass_label,id])
			ck(marked(id)==(id==CLOAK or id==SWORD),"%s: %d collection mark" % [pass_label,id])
		ck(int(w.inventory.get(SUPPLY.coin_wallet(coin),0))==coins and int(w.inventory.get(str(AMMO._items()[str(ARROW)].name),0))==arrows,pass_label+": coins and arrows")
		ck(w.quest_service.claimed.has(rewards[CLOAK].quest) and w.quest_service.validate_saved_state(w.quest_service.export_state()).is_empty(),pass_label+": the quests stay finished")
		ck(w._save_game(true)==OK,pass_label+": saves")
