extends RefCounted
## The 각성서 a card skill awakening can spend, as the bag holds them.
##
## Phone report 2026-12-11 (스킬 각성 창): with a 각성서 in the bag the
## window's 각성서 list was empty and 각 성 refused with the owner's internal
## "정확한 소지 개체 선택 필요 · 잠금·정체·수량을 보존합니다". The book was a
## receipted original stack (current523_native_stack: the catalog grant, the
## floor and box supply issue every 523 item that way), which the paid
## transaction (current523_owned_card_material.prepare) did not read, and a
## plain name balance had no stack to select at all.
##
## The books are the original ItemClass rows the 523 tables tie to an
## awakening pool (BonusType *AwakenSkillEnchantProbGroupID -> Bonus ->
## ItemBonus.ItemClassID, current523_skill_awakening_input._books). A row is
## one bag form of such a book:
##   native_stack  a receipted original stack (its proven remaining count)
##   supply        a typed awakening supply stack (source_awakening_quantity)
##   quest         a quest reward receipt (its proven quantity)
##   physical      one plain catalog-issued object
##   plain_balance the name balance no physical form accounts for (adopted
##                 into one receipted stack before it is spent, as a bag use
##                 does: current523_native_stack.adopt_plain_balance)
## Nothing here grants, spends or saves.
const STACK=preload("res://scripts/loot/current523_native_stack.gd")
const SUPPLY=preload("res://scripts/cards/native_awakening_supply.gd")
const OWN=preload("res://scripts/quests/quest_reward_ownership.gd")

## Bag rows of the books `item_class_ids`, physical stacks first (in bag id
## order), then a remaining plain balance per inventory key. `prove(world,
## uid)` returns the native stack proof (tests pass a fixture; the game uses
## current523_native_stack.proof).
static func held(world: Object, item_class_ids: Array, prove: Callable=Callable()) -> Array[Dictionary]:
	var wanted: Dictionary={}
	for value: Variant in item_class_ids:wanted[int(value)]=true
	var rows: Array[Dictionary]=[]
	var accounted: Dictionary={}
	var names: Dictionary={}
	var instances: Variant=world.get("item_instances")
	var bag: Variant=world.get("inventory")
	if not instances is Dictionary or not bag is Dictionary:return rows
	var ids: Array=(instances as Dictionary).keys()
	ids.sort()
	for raw_uid: Variant in ids:
		var uid: String=str(raw_uid)
		var entry: Variant=instances[raw_uid]
		if not entry is Dictionary or not entry.get("record") is Dictionary:continue
		var item_id: int=int(entry.record.get("source_item_class_id",0))
		if not wanted.has(item_id):continue
		var name: String=str(entry.get("name",""))
		if name.is_empty():continue
		var form: String="physical"
		var quantity: int=1
		if entry.has(STACK.RECEIPT):
			var owned: Dictionary=prove.call(world,uid) if prove.is_valid() else STACK.proof(world as Node,uid)
			if owned.is_empty():continue
			form="native_stack";quantity=int(owned.get("remaining",0))
		elif entry.has(SUPPLY.QUANTITY):
			form="supply";quantity=int(entry.get(SUPPLY.QUANTITY,0))
		elif entry.has("quest_reward_receipt"):
			if world.get("quest_service")==null:continue
			var reward: Dictionary=OWN.proof(world as Node,uid)
			if not reward.get("ok",false):continue
			form="quest";quantity=int(reward.get("quantity",0))
		if quantity<1:continue
		accounted[name]=int(accounted.get(name,0))+quantity
		names[name]=item_id
		rows.append(_row(world,uid,name,item_id,quantity,form))
	# Inventory keys of the books: the held forms' names and the catalog's
	# registered rows (m523 / m508 source IDs) of each book.
	if world.has_method("_catalog_item_from_source_id"):
		for item_id: int in wanted:
			for prefix: String in ["m523:item:","m508:item:"]:
				var record: Variant=world.call("_catalog_item_from_source_id",prefix+str(item_id))
				if record is Dictionary and int(record.get("source_item_class_id",0))==item_id and not str(record.get("name","")).is_empty():names[str(record.name)]=item_id
	var keys: Array=names.keys()
	keys.sort()
	for name: String in keys:
		var amount: Variant=bag.get(name,0)
		if not (amount is int or amount is float):continue
		var rest: int=int(amount)-int(accounted.get(name,0))
		if rest>0:rows.append(_row(world,"",name,int(names[name]),rest,"plain_balance"))
	return rows

static func _row(world: Object, uid: String, name: String, item_id: int, quantity: int, form: String) -> Dictionary:
	var locked: bool=false
	if world.has_method("_item_locked"):
		locked=bool(world.call("_item_locked",name)) or (not uid.is_empty() and bool(world.call("_item_locked",name,uid)))
	return {"id":uid,"key":uid if not uid.is_empty() else "plain:"+name,"name":name,"label":label(name),"item_class_id":item_id,"quantity":quantity,"form":form,"locked":locked}

## The book's player name: the inventory key without its " · 원본#<id>" tag.
static func label(name: String) -> String:
	return name.get_slice(" · 원본#",0).strip_edges()

## The row 각 성 spends for the required book: the row `selected_key` names
## when it is that book and not locked, else the first such row. {} when the
## bag holds none.
static func choose(rows: Array, item_class_id: int, selected_key: String="") -> Dictionary:
	var first: Dictionary={}
	for row: Dictionary in rows:
		if int(row.item_class_id)!=item_class_id or bool(row.get("locked",false)):continue
		if str(row.key)==selected_key and not selected_key.is_empty():return row
		if first.is_empty():first=row
	return first

## How the paid transaction spends `row`: the receipted-stack debit, the
## selected-object debit, or adoption of the plain balance first.
static func route(row: Dictionary) -> String:
	match str(row.get("form","")):
		"native_stack":return "native_stack"
		"plain_balance":return "adopt_plain_balance"
		"":return ""
	return "selected_physical"
