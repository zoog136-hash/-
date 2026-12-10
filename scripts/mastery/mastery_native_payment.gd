extends RefCounted
## Weapon mastery costs paid in one original ItemClass (normal bless):
## 상급 축복의 가루 (MasteryPointPayment) and 숙련 옵션 변경 티켓 (184652).
## With the original 523 pack these are receipted native stacks; this reads
## and plans them through current523_native_stack's own proof
## (material_owned), receipt fields and debit (stage_owned_debits), and never
## spends by bag name.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const RECEIPT = STACK.RECEIPT

## The proven quantity of one original ItemClass (normal bless) held in
## receipted physical stacks, as plan_owned_class counts it (locks aside).
static func owned_class_quantity(world: Node,item_class_id: int) -> int:
	var total: int=0
	for uid: String in world.item_instances:
		var entry: Variant=world.item_instances[uid]
		if not entry is Dictionary:continue
		var native: Variant=entry.get(RECEIPT)
		var quest: Variant=entry.get("quest_reward_receipt")
		if not ((native is Dictionary and native.get("item_class_id")==item_class_id) or (quest is Dictionary and quest.get("item_class_id")==item_class_id)):continue
		var owned: Dictionary=STACK.material_owned(world,uid)
		if owned.is_empty() or owned.record.get("source_item_class_id")!=item_class_id or owned.record.get("source_bless_raw")!=1:continue
		total+=int(owned.remaining)
	return total

## A cost paid in one original ItemClass (normal bless, e.g. 상급 축복의 가루 /
## 숙련 옵션 변경 티켓): exact proven physical stacks of that class, in physical-id
## order, with the same proof, lock and use-eligibility checks as a spell
## material. {"handled": false} when the bag holds no receipted stack of it
## (the caller's legacy key path); stage_owned_debits spends the requests.
static func plan_owned_class(world: Node,item_class_id: int,quantity: int) -> Dictionary:
	if quantity<1 or item_class_id<1:return {"handled":false}
	var physical_ids: Array[String]=[]
	for uid: String in world.item_instances:
		var entry: Variant=world.item_instances[uid]
		if not entry is Dictionary:continue
		var native: Variant=entry.get(RECEIPT)
		var quest: Variant=entry.get("quest_reward_receipt")
		if (native is Dictionary and native.get("item_class_id")==item_class_id) or (quest is Dictionary and quest.get("item_class_id")==item_class_id):physical_ids.append(uid)
	if physical_ids.is_empty():return {"handled":false}
	physical_ids.sort()
	var remaining: int=quantity;var requests: Array=[];var locked: bool=false
	for uid: String in physical_ids:
		var owned: Dictionary=STACK.material_owned(world,uid)
		if owned.is_empty() or owned.record.get("source_item_class_id")!=item_class_id or owned.record.get("source_bless_raw")!=1:continue
		if world._item_locked(str(owned.inventory_key)) or world._item_locked(str(owned.inventory_key),uid):locked=true;continue
		if not str(load("res://scripts/loot/patch523_item_use.gd").call("eligibility",world,owned.record)).is_empty():continue
		var amount: int=mini(remaining,int(owned.remaining))
		var request: Dictionary={"physical_id":uid,"quantity":amount,"expected_quantity":owned.remaining,"expected_remaining":int(owned.remaining)-amount}
		request["quest_reward_receipt" if owned.ownership_kind=="quest" else RECEIPT]=owned.receipt.duplicate(true)
		requests.append(request);remaining-=amount
		if remaining==0:break
	if remaining>0:return {"handled":true,"ok":false,"reason":"material_locked" if locked else "insufficient_material"}
	return {"handled":true,"ok":true,"requests":requests,"item_class_id":item_class_id,"quantity":quantity}

