extends "res://tests/source_inventory_controls_main_test.gd"
## 사용자 보고 2027-01-01 "퀘스트 아이템들도 제작처럼 id가 다른듯": quest gear, the
## craft coins and arrows came as "[원본 보상] …" pieces that no other owner took,
## although the original 컬렉션 names exactly the 각인 classes the quests give.
## Actual Main with the original pack, every such reward through the real claim:
## - gear is the same bag entry another supplier of its class writes: 컬렉션 marks
##   and registers it, 강화 and 용해 offer it; coins add to their wallet, arrows to
##   the shop's count;
## - an older save's held, partly used, locked and worn pieces become the same
##   items on load: nothing is lost, the lock and the quick slot follow, a second
##   load changes nothing; every piece keeps its own reward receipt only, so the
##   save grows by piece, not by pieces x rewards; the added weight is told once; a count that would pass
##   the save's integer limit leaves only that reward held;
## - the warehouse takes a piece where its original row does (IsStorable);
## - unchanged: bought for adena only, a claim is paid once.
const HELD=preload("res://scripts/quests/quest_held_trade523.gd")
const QUESTS=preload("res://scripts/quests/source_quest523.gd")
const FIXTURE=preload("res://tests/support/held_quest_reward523.gd")
const DROPS=preload("res://scripts/loot/patch523_monster_drops.gd")
const AMMO=preload("res://scripts/shop/source523_ammo.gd")
const REFINE=preload("res://scripts/refine523/bless_refine523_service.gd")
const OWN=preload("res://scripts/quests/quest_reward_ownership.gd")
const QUICK=preload("res://scripts/quickslots/item_binding.gd")
const CLOAK: int=305 ## 마법 망토 (각인)
const RING: int=2862 ## 항마의 반지 (각인)
const SWORD: int=427 ## 은장검 (각인)
const ARROW: int=337
const LONGSWORD: int=929 ## 장검 (각인)
var rewards: Dictionary={} ## item class -> {quest, reward, class_id}
var evidence: Dictionary={}
var given: Array=[] ## gear classes claims() got as ordinary pieces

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
		storing()
		older_save()
		whole_bag()
		batch()
		full_count()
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
	var storable: Dictionary={}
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
		given.append(id)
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
		ck(w._warehouse_refusal(entry.name,"deposit",held[0]).is_empty()==bool(SOURCE.row("ItemClass",id).IsStorable),"%d %s: stored as its original row says: %s" % [id,title,w._warehouse_refusal(entry.name,"deposit",held[0])])
		storable[bool(SOURCE.row("ItemClass",id).IsStorable)]=true
		if not w.item_book523.source.item_rows(id).is_empty():
			registrable.append(id)
			ck(marked(id),"%d %s: marked for its collection slots" % [id,title])
		if SOURCE.row("ItemClass",id).IsSoluble:
			var quote: Dictionary=REFINE.dissolve_quote(w,[held[0]])
			ck(quote.get("code","")!="extra_record","%d %s: 용해 reads it: %s" % [id,title,quote.get("reason","")])
		ck(REFINE.refine_recipe(w,held[0]).get("code","")!="extra_record","%d %s: 연마 reads it" % [id,title])
	evidence["closed"]=closed
	evidence["storable"]=storable.keys()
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
	w.quickslots[3]=QUICK.create({"name":locked,"id":"9002"},w.item_instances["9002"])
	w.quickslots[3]["auto"]=true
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
			ck(one_receipt(found[0],id),"%s: %d keeps its own reward receipt" % [pass_label,id])
		var slot: Dictionary=w.quickslots[3]
		ck(slot.get("instance_id")==pieces(RING)[0] and slot.get("id")==w.item_instances[pieces(RING)[0]].name and slot.get("auto")==true,pass_label+": the quick slot follows the ring: "+str(slot))
		ck(int(w.inventory.get(SUPPLY.coin_wallet(coin),0))==coins and int(w.inventory.get(str(AMMO._items()[str(ARROW)].name),0))==arrows,pass_label+": coins and arrows")
		ck(w.quest_service.claimed.has(rewards[CLOAK].quest) and w.quest_service.validate_saved_state(w.quest_service.export_state()).is_empty(),pass_label+": the quests stay finished")
		ck(w._save_game(true)==OK,pass_label+": saves")

func one_receipt(uid: String,id: int) -> bool:
	var supplier: Dictionary=w.item_instances[uid].source_m_reward_proof.supplier
	if not supplier.has("quest_receipts"):return supplier.get("kind")=="quest_equipment_current523" # worn before
	var rows: Array=supplier.quest_receipts
	return rows.size()==1 and int(rows[0].item_class_id)==id and str(rows[0].quest_id)==rewards[id].quest

## Into the warehouse and back by the game's own transfer: the same piece, still
## bought for adena only.
func storing() -> void:
	reset()
	if not ck(claim(CLOAK).is_empty(),"the cloak is paid"):return
	var uid: String=pieces(CLOAK)[0]
	var item: String=w.item_instances[uid].name
	w._save_game(true)
	w._warehouse_transfer(item,1,"deposit",uid)
	ck(pieces(CLOAK).is_empty() and int(w.inventory.get(item,0))==0 and w.warehouse.instances.has(uid),"stored: "+str(h.message_label.text))
	w._load_game(true)
	w._warehouse_transfer(item,1,"withdraw",uid)
	ck(pieces(CLOAK)==[uid] and not w.warehouse.instances.has(uid) and HELD.from_quest(w,uid) and one_receipt(uid,CLOAK),"taken out as the same quest piece: "+str(h.message_label.text))
	var adena: Dictionary=w.inventory_automation.sale_quote(item,1,uid,w.inventory,w.item_instances,w.gold,false)
	var price: Dictionary=w.source_shop.buy_list_price(CLOAK,1)
	ck(adena.get("ok",false)==price.ok and (not price.ok or int(adena.payment)>0),"sold as before: "+str(adena.get("reason","")))

## Every piece of gear the quests give, held by an older save, moves at once.
func whole_bag() -> void:
	reset()
	w.ui_preferences["quickslot_pages"]={}
	var uid: int=9100
	var gear: Array=given
	for id: int in gear:
		uid+=1
		held(id,str(uid))
	var light: int=w._inventory_weight_units()
	ck(w._save_game(true)==OK,"the older save with every held piece")
	var before: int=FileAccess.get_file_as_bytes(w.save_path()).size()
	w._load_game(true)
	var told: String=h.message_label.text
	ck(w._inventory_weight_units()>light and told.contains("무게가 늘었습니다") and told.contains("83%") and told.contains("창고"),"the added weight is told: "+told)
	var wrong: Array=gear.filter(func(id: int) -> bool:return pieces(id).size()!=1 or not one_receipt(pieces(id)[0],id))
	ck(wrong.is_empty(),"every piece has its one receipt: "+str(wrong))
	ck(w._save_game(true)==OK,"saved after the move")
	var after: int=FileAccess.get_file_as_bytes(w.save_path()).size()
	evidence["save_bytes"]=[gear.size(),before,after]
	# Ordinary gear is written with its options (~0.8 KB more than the held row);
	# with every receipt on every piece it was ~12 KB more.
	ck(after-before<gear.size()*1200,"each piece adds its own row only: %d pieces, %d -> %d bytes" % [gear.size(),before,after])
	h.message_label.text=""
	w._load_game(true)
	ck(not h.message_label.text.contains("무게가 늘었습니다"),"told once")

## One press that claims several quests gives each piece its own receipt.
func batch() -> void:
	reset()
	w.job_class="기사"
	var context: Dictionary=w.quest_auto.context.duplicate()
	var ids: Array[String]=[]
	var classes: Array=[]
	for id: int in rewards:
		if rewards[id].class_id!=0 or ids.has(rewards[id].quest) or not DROPS.equipment(DROPS.definition_id(str(id)).get("native_record",{})):continue
		for condition: Dictionary in w.quest_service.full_quest(rewards[id].quest).prerequisites:
			if condition.type_name=="Quest":w.quest_service.claimed["m523:quest:"+str(int(condition.Value))]=true
		ids.append(rewards[id].quest)
		classes.append(id)
	for quest: String in ids:w.quest_service.claimed.erase(quest)
	w.quest_auto.complete(w,ids)
	var came: Array=classes.filter(func(id: int) -> bool:return pieces(id).size()>=1)
	evidence["batch"]=[ids.size(),came.size()]
	ck(came.size()>=3,"several quests paid gear at once: %d of %d: %s" % [came.size(),ids.size(),str(w.quest_auto.failures).left(300)])
	for id: int in came:
		for uid: String in pieces(id):
			var rows: Array=w.item_instances[uid].source_m_reward_proof.supplier.quest_receipts
			ck(rows.size()==1 and int(rows[0].item_class_id)==id,"%d: one receipt in a batch" % id)

## A wallet near the integer limit keeps that coin held; the rest still moves.
func full_count() -> void:
	reset()
	var coin: int=3242
	var wallet: String=SUPPLY.coin_wallet(coin)
	var amount: int=int(rewards[coin].reward.Amount)
	w.inventory[wallet]=SUPPLY.MAX_EXACT_JSON_INTEGER-amount
	held(coin,"9201")
	held(CLOAK,"9202")
	# Another quest's grant of the same coin: the two together pass the limit.
	var other: Dictionary=w.item_instances["9201"].duplicate(true)
	var second: bool=false
	for row: Dictionary in w.quest_service.source.quests:
		var quest: Dictionary=w.quest_service.full(row,false)
		for reward: Dictionary in quest.get("source_rewards",[]):
			if second or int(reward.get("RewardClassID",0))!=coin or str(quest.id)==rewards[coin].quest:continue
			other["source_reward_quantity"]=int(reward.Amount)
			other.record=FIXTURE.held_record(reward,"")
			other.quest_reward_receipt=other.quest_reward_receipt.merged({"quest_id":str(quest.id),"reward_id":int(reward.ID),"quantity":int(reward.Amount)},true)
			w.quest_service.claimed[str(quest.id)]=true
			w.item_instances["9203"]=other
			w.inventory[other.name]=int(w.inventory[other.name])+int(reward.Amount)
			second=true
	ck(second,"a second quest gives the coin")
	w.mark_ownership_changed()
	w.quest_item_provider.reconcile_held_bag_stacks(w)
	ck(pieces(CLOAK).size()==1 and not w.item_instances.has("9202"),"the cloak moves")
	ck(int(w.inventory[wallet])==SUPPLY.MAX_EXACT_JSON_INTEGER and not w.item_instances.has("9201") and w.item_instances.has("9203"),"only the coin that does not fit stays held: "+str(w.inventory.get(wallet)))
