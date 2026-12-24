extends RefCounted
## Permanent deletion (휴지통) is not a floor drop or 용해. Every bag item can be
## deleted (user 2026-12-08 "모든 아이템 하나도 빼지 말고 삭제 가능하게"): bound/각인,
## 기간제 (also expired), quest, event, 재화, held rewards ("[원본 보상] …"),
## retired items, equipment and items whose original ItemClass says
## IsDeletable=false or TestItem. Only the original client's own refusal
## stays: UIText #31582 "장착 중이거나 잠겨있는 아이템은 삭제할 수 없습니다." (the
## trash shows disabled while the item is worn or locked).
##
## The exact selection and its quantity/receipts are revalidated on confirm,
## then one durable save carries the debit together with each owner's ledger:
## a receipted native stack writes its use-ledger row (current523_native_stack),
## a held quest reward its held-use receipt (quest_service item_grants), so
## the ownership proofs stay valid after reload. References to units that
## leave the bag (quick slots, locks, HUD potion, automation rules, order)
## are cleared in that same save.
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const OWN=preload("res://scripts/quests/quest_reward_ownership.gd")
const Identity=preload("res://scripts/ui/source523_item_identity.gd")
const BAG=preload("res://scripts/ui/lineage_inventory_ui.gd")
const AUTOMATION=preload("res://scripts/warehouse/inventory_automation.gd")
## Original UITextData #31582.
const WORN_OR_LOCKED="장착 중이거나 잠겨있는 아이템은 삭제할 수 없습니다."
const QUANTITY_FIELDS: Array[String]=["source_awakening_quantity","source_card_currency_quantity"]
const CONSUMER="twilight_inventory_item_delete_v1"

static func _fail(message: String) -> Dictionary:
	return {"ok":false,"message":message}

## The deletable units one selection stands for, without changing anything:
## {ok, reference, name, display_name, uid, units, maximum, item_class_id}.
static func quote(world: Node, reference: String) -> Dictionary:
	if reference.is_empty():return _fail("삭제할 아이템을 먼저 선택하세요.")
	var parsed: Dictionary=world._parse_enhancement_target(reference)
	var name: String=str(parsed.name)
	var uid: String=str(parsed.id)
	if name.is_empty() or reference!=name+("@@@"+uid if not uid.is_empty() else ""):return _fail("선택한 아이템을 확인할 수 없습니다.")
	var held: Variant=world.inventory.get(name)
	if not STACK.integer(held) or int(held)<1:return _fail("선택한 아이템을 더 이상 보유하지 않습니다.")
	if world._item_locked(name) or (not uid.is_empty() and world._item_locked(name,uid)):return _fail(WORN_OR_LOCKED)
	if world.hp<=0 or world.death_recovery.blocked() or world._option_awakening_busy():return _fail("현재 상태에서는 아이템을 삭제할 수 없습니다.")
	if _ammo_worn(world,name,uid):return _fail(WORN_OR_LOCKED)
	var record: Dictionary={}
	var units: Array=[]
	if not uid.is_empty():
		var physical: Variant=world.item_instances.get(uid)
		if not physical is Dictionary or physical.get("name")!=name:return _fail("선택한 아이템 개체를 확인할 수 없습니다.")
		if world._is_instance_equipped(uid):return _fail(WORN_OR_LOCKED)
		var head: Dictionary=_unit(world,uid)
		if not head.get("ok",false):return head
		units.append(head.unit)
		# A grouped held-reward row shows several grants as one slot: its
		# quantity covers every grant in the row (each still proven alone).
		for member: String in _group_members(world,reference):
			var unit: Dictionary=_unit(world,member)
			if "unproven_reward" in [str(head.unit.kind),str(unit.get("unit",{}).get("kind",""))]:continue
			if unit.get("ok",false) and not world._item_locked(name,member) and not world._is_instance_equipped(member):units.append(unit.unit)
		record=physical.get("record",{}) if physical.get("record") is Dictionary else {}
	else:
		# A name row: the bare balance, then the physical copies the bag itself
		# shows inside this one slot (a source book stack), unlocked and unworn.
		# A name never stands in for a physical unit the bag shows separately.
		var physical_total: int=0
		var copies: Array[String]=[]
		var shown: Dictionary=_bag_groups(world)
		for id: Variant in world.item_instances:
			var entry: Variant=world.item_instances[id]
			if not entry is Dictionary or entry.get("name")!=name:continue
			physical_total+=BAG._owned_slot_amount(entry)
			if shown.get(name+"@@@"+str(id))==name:copies.append(str(id))
		copies.sort_custom(Callable(BAG,"instance_id_less"))
		var bare: int=int(held)-physical_total-_worn_by_name(world,name)
		if bare>0:units.append({"kind":"plain","uid":"","amount":bare})
		for id: String in copies:
			if world._item_locked(name,id) or world._is_instance_equipped(id):continue
			var unit: Dictionary=_unit(world,id)
			if unit.get("ok",false) and unit.unit.kind!="unproven_reward":units.append(unit.unit)
		if units.is_empty():return _fail(WORN_OR_LOCKED if _worn_by_name(world,name)>0 else "합쳐진 이름으로는 삭제할 수 없습니다. 아이템 개체를 선택하세요.")
	if record.is_empty():record=world._find_catalog_item_record(name)
	var maximum: int=0
	for unit: Dictionary in units:maximum+=int(unit.amount)
	if maximum<1 or maximum>int(held):return _fail("선택한 아이템의 보유 수량을 확인할 수 없습니다.")
	var class_id: int=int(record.get("source_item_class_id",0)) if record.get("source_m_native_item",false) or record.get("source")=="lineagem_patch523" else 0
	return {"ok":true,"reference":reference,"name":name,"display_name":Identity.display_name(record,name) if not record.is_empty() else name,"uid":uid,"units":units,"maximum":maximum,"item_class_id":class_id}

## One physical unit and its owner: a receipted native stack, a held quest
## grant, a counted card/awakening stack or a single item (equipment etc.).
static func _unit(world: Node, uid: String) -> Dictionary:
	var entry: Dictionary=world.item_instances[uid]
	if entry.has(STACK.RECEIPT):
		var owned: Dictionary=STACK.proof(world,uid)
		if owned.is_empty():return _fail("원본 물리 묶음의 영수증을 확인할 수 없어 보존합니다.")
		return {"ok":true,"unit":{"kind":"native_stack","uid":uid,"amount":int(owned.remaining),"entry":entry.duplicate(true)}}
	if entry.has("quest_reward_receipt"):
		# A quest row that cannot be read right now proves nothing either way.
		var quest_id: String=str(entry.quest_reward_receipt.get("quest_id","")) if entry.quest_reward_receipt is Dictionary else ""
		if world.quest_service.index.has(quest_id) and not world.quest_service.full_quest(quest_id).has("source_rewards"):return _fail("원본 보상 지급 영수증을 확인할 수 없어 보존합니다: 원본 퀘스트 기록을 읽을 수 없음")
		var owned: Dictionary=OWN.proof(world,uid)
		if not owned.get("ok",false):return _unproven(world,uid,str(owned.get("reason","")))
		return {"ok":true,"unit":{"kind":"quest_reward","uid":uid,"amount":int(owned.quantity),"entry":entry.duplicate(true)}}
	for field: String in QUANTITY_FIELDS:
		if entry.has(field):
			if not STACK.integer(entry[field]) or int(entry[field])<1:return _fail("선택한 아이템 개체의 수량을 확인할 수 없습니다.")
			return {"ok":true,"unit":{"kind":"counted","field":field,"uid":uid,"amount":int(entry[field]),"entry":entry.duplicate(true)}}
	if entry.has("source_reward_quantity"):return _unproven(world,uid,"지급 영수증 없음")
	return {"ok":true,"unit":{"kind":"single","uid":uid,"amount":1,"entry":entry.duplicate(true)}}

## A held reward an older build stored without a provable grant (no receipt, or
## one no quest row matches any more). Nothing can debit it, so only deletion of
## this exact piece is left; the quest ledger is not touched. While the quest
## owner itself is unavailable the proof may still exist: refused as before.
static func _unproven(world: Node, uid: String, reason: String) -> Dictionary:
	var service: Variant=world.quest_service
	if service.save_blocked or service.index.is_empty() or not str(service.problem).is_empty():return _fail("원본 보상 지급 영수증을 확인할 수 없어 보존합니다: "+reason)
	var entry: Dictionary=world.item_instances[uid]
	return {"ok":true,"unit":{"kind":"unproven_reward","uid":uid,"amount":clampi(OWN.positive(entry.get("source_reward_quantity")),1,maxi(1,int(world.inventory.get(str(entry.name),0)))),"entry":entry.duplicate(true)}}

## The bag's own slot grouping (member reference -> shown reference).
static func _bag_groups(world: Node) -> Dictionary:
	var bag: Variant=world.hud.get("lineage_inventory_ui") if is_instance_valid(world.hud) else null
	return bag._grouped_bag_references if is_instance_valid(bag) and bag.get("_grouped_bag_references") is Dictionary else {}

static func _group_members(world: Node, reference: String) -> Array[String]:
	var members: Array[String]=[]
	var groups: Dictionary=_bag_groups(world)
	for member: String in groups:
		if member!=reference and groups[member]==reference and member.contains("@@@"):
			var parsed: Dictionary=world._parse_enhancement_target(member)
			var entry: Variant=world.item_instances.get(str(parsed.id))
			if entry is Dictionary and entry.get("name")==parsed.name and entry.has("quest_reward_receipt"):members.append(str(parsed.id))
	members.sort_custom(Callable(BAG,"instance_id_less"))
	return members

static func _ammo_worn(world: Node, name: String, uid: String) -> bool:
	if str(world.get("equipped_ammo"))!=name or bool(world.get("ammo_unequipped")):return false
	var worn: Variant=world.consumable_service.export_state().get(STACK.AMMO_EQUIPPED,{})
	return uid.is_empty() or not worn is Dictionary or worn.get("physical_id","") in ["",uid]

## Older name-only equipment worn by name keeps its unit in the bag count.
static func _worn_by_name(world: Node, name: String) -> int:
	var count: int=0
	for slot: Variant in world.equipped_items:
		var worn: Variant=world.equipped_items[slot]
		if worn is Dictionary and str(worn.get("instance_id",""))=="" and str(worn.get("name",""))==name:count+=1
	return count

static func request(world: Node, reference: String) -> Dictionary:
	var offered: Dictionary=quote(world,reference)
	if not offered.get("ok",false):
		world.hud.show_message(offered.message)
		return offered
	# The name the bag shows (+7 축복받은 장검): a +0 and a +7 one must not
	# read alike in the question that deletes them.
	var bag: Object=world.hud.lineage_inventory_ui
	var title: String=bag._enhanced_display_name(bag._find_item_record(reference),reference) if is_instance_valid(bag) else ""
	var opened: Dictionary=world.hud.confirm_inventory_delete(title if not title.is_empty() else str(offered.display_name),int(offered.item_class_id),int(offered.maximum),
		func(quantity: int) -> bool:
			if world.hud.lineage_inventory_ui.selected_item!=reference:
				world.hud.show_message("선택한 아이템이 바뀌어 삭제하지 않았습니다.")
				return false
			var result: Dictionary=commit(world,offered,quantity)
			world.hud.show_message(result.message)
			return result.ok)
	return {"ok":opened.get("handled",false),"pending":opened.get("handled",false),"popup":opened}

static func commit(world: Node, expected: Dictionary, quantity: int) -> Dictionary:
	var current: Dictionary=quote(world,str(expected.get("reference","")))
	if not current.get("ok",false):return current
	if current!=expected or quantity<1 or quantity>int(current.maximum):return _fail("아이템 개체나 수량이 바뀌어 삭제하지 않았습니다.")
	var name: String=current.name
	var bag: Dictionary=world.inventory.duplicate(true)
	var instances: Dictionary=world.item_instances.duplicate(true)
	var payload: Dictionary={}
	var ledger: Dictionary={}
	var quest_state: Dictionary={}
	var removed: Array[String]=[]
	var left: int=quantity
	for unit: Dictionary in current.units:
		if left==0:break
		var take: int=mini(left,int(unit.amount))
		var rest: int=int(unit.amount)-take
		var uid: String=unit.uid
		match str(unit.kind):
			"native_stack":
				var owned: Dictionary=STACK.proof(world,uid)
				if owned.is_empty() or int(owned.remaining)!=int(unit.amount):return _fail("원본 물리 수량을 확인할 수 없습니다. 아이템은 보존했습니다.")
				var used: int=int(owned.used)+take
				if ledger.is_empty():
					var state: Dictionary=world.consumable_service.export_state()
					if not state.get(STACK.USES,{}) is Dictionary:return _fail("원본 물리 사용 장부 형식을 확인할 수 없습니다.")
					payload["consumable_state"]=state
					ledger=state.get(STACK.USES,{})
					state[STACK.USES]=ledger
				ledger[uid]=STACK.ledger_row(owned,used,rest)
				if rest==0:instances.erase(uid)
				else:
					instances[uid][STACK.QUANTITY]=rest
					instances[uid].source_native_stack_used_quantity=used
			"quest_reward":
				if quest_state.is_empty():quest_state=world.quest_service.export_state()
				var issue: String=quest_debit(world,quest_state,uid,take)
				if not issue.is_empty():return _fail(issue)
				if rest==0:instances.erase(uid)
				else:instances[uid].source_reward_quantity=rest
			"unproven_reward":
				if rest==0:instances.erase(uid)
				else:instances[uid].source_reward_quantity=rest
			"counted":
				if rest==0:instances.erase(uid)
				else:instances[uid][str(unit.field)]=rest
			"single":
				instances.erase(uid)
		if rest==0 and not uid.is_empty():removed.append(uid)
		left-=take
	if left!=0:return _fail("아이템 개체나 수량이 바뀌어 삭제하지 않았습니다.")
	bag[name]=int(bag[name])-quantity
	if int(bag[name])==0:bag.erase(name)
	payload["inventory"]=bag
	payload["item_instances"]=instances
	if not quest_state.is_empty():
		if not world.quest_service.validate_saved_state(quest_state).is_empty():return _fail("원본 보상 사용 영수증 형식을 확인할 수 없습니다.")
		payload["quest_state"]=quest_state
	var gone: bool=not bag.has(name)
	var automation: Dictionary=_automation_without(world,name,removed,gone)
	if not automation.is_empty():payload["inventory_automation"]=automation
	# References live in the same save: change them, write, undo on failure.
	var kept_slots: Array=world.quickslots.duplicate(true)
	var kept_preferences: Dictionary=world.ui_preferences.duplicate(true)
	var forgotten: Dictionary=_forget_references(world,name,removed,gone)
	var saved: Error=STACK.sealed_delete_save(world,payload)
	if saved!=OK:
		world.quickslots.clear();world.quickslots.append_array(kept_slots)
		world.ui_preferences.clear();world.ui_preferences.merge(kept_preferences)
		return _fail("저장하지 못해 아이템을 삭제하지 않았습니다.")
	STACK.forget_proofs(removed)
	world.inventory=payload.inventory
	world.item_instances=payload.item_instances
	if payload.has("consumable_state"):world.consumable_service.import_state(payload.consumable_state)
	if payload.has("quest_state") and not world.quest_service.import_state(payload.quest_state):
		world.patch523_owner_state_problem="아이템 삭제 후 원본 보상 장부 채택 미확정 · 정상 불러오기 전 거래 중지"
		return _fail(world.patch523_owner_state_problem)
	if payload.has("inventory_automation"):world.inventory_automation.state=payload.inventory_automation
	world.deferred_save.cancel()
	world._quickslot_rebind_revision=-1
	# Do not fold compatible neighbours after committing one selected UID.
	world._publish_player_hud(false)
	world.hud.refresh_inventory(world.inventory)
	if forgotten.get("quickslots",false):world._publish_player_quickslot_hud()
	return {"ok":true,"message":"%s %d개를 삭제했습니다." % [str(current.display_name),quantity],"removed":removed,"forgotten":forgotten}

## The held reward's own use receipt (the same row quest consumers write),
## so its grant proof stays consistent after the units leave.
## quest_held_trade523 books the sale of reward gear with this same debit.
static func quest_debit(world: Node, state: Dictionary, uid: String, quantity: int, consumer: String=CONSUMER) -> String:
	var owned: Dictionary=OWN.proof(world,uid)
	if not owned.get("ok",false):return "원본 보상 지급 영수증을 확인할 수 없어 보존합니다."
	if quantity<1 or quantity>int(owned.quantity):return "원본 보상 수량을 확인할 수 없습니다."
	if not state.has("item_grants"):state["item_grants"]={}
	if not state.item_grants.has(owned.quest_id):state.item_grants[owned.quest_id]=[]
	var rows: Array=state.item_grants[owned.quest_id]
	var used: int=int(owned.original_quantity)-int(owned.quantity)
	var existing: Dictionary={}
	for row: Dictionary in rows:
		if int(row.reward_id)==int(owned.reward_id):existing=row
	if not existing.is_empty():
		if existing.get("origin")!="held_use" or int(existing.get("used_quantity",0))!=used or int(existing.quantity)!=int(owned.original_quantity) or existing.inventory_key!=owned.inventory_key or existing.get("source_sha256")!=owned.source_sha256:
			return "원본 보상 사용 영수증 불일치 · 아이템 보존"
	elif used!=0:return "원본 보상 잔여 수량의 이전 사용 영수증 없음 · 아이템 보존"
	else:
		existing={"schema":1,"origin":"held_use","source_sha256":owned.source_sha256,"reward_id":int(owned.reward_id),"item_class_id":int(owned.item_class_id),"quantity":int(owned.original_quantity),"bless_raw":int(owned.bless_code_id),"inventory_key":str(owned.inventory_key),
			"pack_sha256":JSON.stringify({"consumer":consumer,"source_sha256":str(owned.source_sha256)}).sha256_text()}
		rows.append(existing)
	existing["used_quantity"]=used+quantity
	return ""

static func _automation_without(world: Node, name: String, removed: Array[String], gone: bool) -> Dictionary:
	var automation: Variant=world.get("inventory_automation")
	if automation==null or not automation.get("state") is Dictionary:return {}
	var next: Dictionary=automation.state.duplicate(true)
	var changed: bool=false
	for mode: String in ["deposit","sell"]:
		var rules: Variant=next.get(mode,[])
		if not rules is Array:continue
		for index: int in range(rules.size()-1,-1,-1):
			var rule: Variant=rules[index]
			if not rule is Dictionary or rule.get("name")!=name:continue
			var id: String=str(rule.get("id",""))
			if (not id.is_empty() and id in removed) or (id.is_empty() and gone):
				rules.remove_at(index);changed=true
	return next if changed and AUTOMATION.valid(next) else {}

static func _forget_references(world: Node, name: String, removed: Array[String], gone: bool) -> Dictionary:
	var result: Dictionary={"quickslots":false,"locks":0,"hud_potion":false,"order":0}
	# Quick slots: an item slot of this name is cleared once nothing of it is
	# held. While other units remain, a slot bound to a deleted unit keeps the
	# existing binding rule (the same definition takes the slot over).
	if gone:
		for index: int in world.quickslots.size():
			var slot: Variant=world.quickslots[index]
			if slot is Dictionary and slot.get("kind")=="item" and str(slot.get("id",""))==name:
				world.quickslots[index]={};result.quickslots=true
		if str(world.ui_preferences.get(world.HUD_POTION_KEY,""))==name:
			world.ui_preferences.erase(world.HUD_POTION_KEY);result.hud_potion=true
	var locks: Variant=world.ui_preferences.get("item_locks",{})
	var keys: Array[String]=[]
	for uid: String in removed:keys.append(name+"@@@"+uid)
	if gone:keys.append(name)
	if locks is Dictionary:
		for key: String in keys:
			if locks.erase(key):result.locks+=1
	var order: Variant=world.ui_preferences.get("inventory_order")
	if order is Array:
		for key: String in keys:
			while order.has(key):order.erase(key);result.order+=1
	return result
