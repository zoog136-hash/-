extends RefCounted
## Transfers the still-owned units of older held quest buffs through their
## original reward authority. A normal stack received from another supplier
## and a quest-held lot can share a label without sharing ownership.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const OWN = preload("res://scripts/quests/quest_reward_ownership.gd")
const CONSUMPTION = preload("res://scripts/quests/quest_reward_consumption.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const WAREHOUSE = preload("res://scripts/warehouse/local_warehouse.gd")
const PREFIX := "[원본 보상] "
## Most reward lots one debit takes (quest_reward_consumption.stage).
const LOTS_AT_ONCE := 128
const NO_TRADE := "이 퀘스트 보상의 거래 조건을 확인할 수 없습니다."

## The consumer named in the reward ledger when the buyer takes held gear.
const GEAR_SALE := "twilight_quest_gear_sale_v1"

## Held reward equipment ("[원본 보상]" gear that was never worn).
static func is_gear(world: Node, item: String, uid: String) -> bool:
	var entry: Variant = world.item_instances.get(uid)
	if not item.begins_with(PREFIX) or not entry is Dictionary or entry.get("name") != item or not entry.get("record") is Dictionary: return false
	# The older compact record keeps its class only in the receipt.
	var id: int = int(entry.record.get("source_item_class_id", _receipt(entry, item).get("item_class_id", 0)))
	return id > 0 and DROPS.equipment(DROPS.definition_id(str(id)).get("native_record", {}))

## Reward proof suppliers of quest gear: given by the quest, worn from the held
## form, converted from it by an older build (quest_equipment523.convert_held).
const QUEST_SUPPLIERS: Array[String] = ["quest_current523", "quest_equipment_current523", "held_quest_reward_gear"]

## Ordinary gear that came from a quest, by its supplier kind (a worn reward
## of an unreconciled save by its input receipt and lineage). Only the piece's own marks count; the
## same class can come from elsewhere.
static func from_quest(world: Node, uid: String) -> bool:
	var entry: Variant = world.item_instances.get(uid)
	if not entry is Dictionary: return false
	if entry.has("quest_source_input_receipt") or entry.has("quest_equipment_lineage"): return true
	var proof: Variant = entry.get("source_m_reward_proof")
	var supplier: Variant = proof.get("supplier") if proof is Dictionary else null
	return supplier is Dictionary and supplier.get("kind") in QUEST_SUPPLIERS

## The warehouse never took a held reward piece; the same piece given as
## ordinary gear stays refused, whatever its class allows (IsStorable).
static func stored_problem(entry: Dictionary) -> String:
	var proof: Variant = entry.get("source_m_reward_proof")
	var supplier: Variant = proof.get("supplier") if proof is Dictionary else null
	if not supplier is Dictionary or supplier.get("kind") != "quest_current523" or entry.has(STACK.RECEIPT): return ""
	return "퀘스트 보상 장비는 창고에 맡길 수 없습니다"

## The one sale rule for held reward gear: the NPC store, the sale screen and
## registered automatic / schedule sale all ask it. The original BuyList row
## (normal bless, +0) decides the class and the price; the grant must be proven.
static func gear_quote(world: Node, item: String, uid: String, quantity: int) -> Dictionary:
	var receipt: Dictionary = _receipt(world.item_instances.get(uid), item)
	if receipt.is_empty() or not is_gear(world, item, uid): return OWN.denied(NO_TRADE)
	if not CONSUMPTION.available(world) or world.quest_service.save_blocked:
		return OWN.denied("퀘스트 보상 기록을 확인할 수 없습니다.")
	var price: Dictionary = world.source_shop.buy_list_price(int(receipt.item_class_id), int(receipt.bless_code_id))
	if not price.ok: return OWN.denied(str(price.reason))
	if world._item_locked(item) or world._item_locked(item, uid): return OWN.denied("잠긴 퀘스트 보상은 옮기거나 팔 수 없습니다.")
	if world._is_instance_equipped(uid): return OWN.denied("장착 중인 장비는 판매할 수 없습니다")
	var owned: Dictionary = OWN.proof(world, uid)
	if not owned.ok: return OWN.denied(NO_TRADE)
	if quantity != 1: return OWN.denied("장비는 한 개씩 판매합니다")
	var record: Dictionary = DROPS.variant_item(DROPS.definition_id(str(int(receipt.item_class_id))).get("native_record", {}), int(receipt.bless_code_id))
	if not DROPS.deadline_problem(record, int(world.ui_preferences.get("patch523_source_clock_offset_minutes", 540))).is_empty():
		return OWN.denied("기간이 지난 퀘스트 보상은 거래할 수 없습니다.")
	return {"ok": true, "maximum": 1, "record": record, "ids": [uid], "gear": true}

## The buyer's list shows only quest gear it buys now ("판매 가능한 아이템만"):
## not locked, not worn, a BuyList row, and for a worn-before piece still +0 and
## normal bless. Every other row is left to the caller (true).
static func listed(world: Node, row: Dictionary) -> bool:
	var item: String = str(row.get("name", ""))
	var uid: String = str(row.get("instance_id", ""))
	var worn_before: bool = from_quest(world, uid)
	if not worn_before and not is_gear(world, item, uid): return true
	if world._item_locked(item) or world._item_locked(item, uid) or world._is_instance_equipped(uid): return false
	if worn_before:
		var worn: Dictionary = world.item_instances[uid]
		var record: Dictionary = worn.record if worn.get("record") is Dictionary else {}
		# The piece's own blessing counts, also where its record still says normal.
		return int(worn.get("level", 0)) == 0 and world.patch523_equipment.bless_code(worn) == 1 and world.source_shop.buy_list_price(int(record.get("source_item_class_id", 0)), 1).ok
	var receipt: Dictionary = _receipt(world.item_instances.get(uid), item)
	return not receipt.is_empty() and world.source_shop.buy_list_price(int(receipt.item_class_id), int(receipt.bless_code_id)).ok and OWN.proof(world, uid).ok

## The reward ledger after these pieces are sold, on top of `state` (the ledger
## a chained plan already holds) or the live one: the debit deletion books.
static func gear_ledger(world: Node, ids: Array, state: Dictionary = {}) -> Dictionary:
	var next: Dictionary = state.duplicate(true) if not state.is_empty() else world.quest_service.export_state()
	for uid: String in ids:
		var issue: String = load("res://scripts/loot/inventory_item_delete.gd").quest_debit(world, next, uid, 1, GEAR_SALE)
		if not issue.is_empty(): return OWN.denied(issue)
	if not world.quest_service.validate_saved_state(next).is_empty(): return OWN.denied("퀘스트 보상 기록을 확인할 수 없습니다.")
	return {"ok": true, "state": next}

## One piece leaves the bag; a grant of several keeps the rest.
static func take_gear(inventory: Dictionary, instances: Dictionary, item: String, uid: String) -> void:
	var left: int = int(instances[uid].get("source_reward_quantity", 1)) - 1
	if left > 0: instances[uid].source_reward_quantity = left
	else: instances.erase(uid)
	inventory[item] = int(inventory[item]) - 1
	if int(inventory[item]) <= 0: inventory.erase(item)

static func _receipt(entry: Variant, item: String) -> Dictionary:
	if not entry is Dictionary or entry.get("name") != item or entry.get("level", 0) != 0: return {}
	if entry.size() != 5 or not entry.has_all(["name", "level", "record", "source_reward_quantity", "quest_reward_receipt"]): return {}
	var record: Variant = entry.get("record")
	var receipt: Variant = entry.get("quest_reward_receipt")
	if not record is Dictionary or record.get("source_pending_use") != true or not receipt is Dictionary: return {}
	if receipt.get("schema") != 1 or receipt.get("source_sha256") != SOURCE.SOURCE_SHA: return {}
	var id: int = OWN.positive(receipt.get("item_class_id"))
	var amount: int = OWN.positive(entry.get("source_reward_quantity"))
	var bless: int = OWN.positive(receipt.get("bless_code_id"))
	if id == 0 or amount == 0 or amount > OWN.positive(receipt.get("quantity")) or bless not in [1, 2, 3]: return {}
	if record.has("source_item_class_id") and record.source_item_class_id != id: return {}
	return receipt

static func _ordinary_reward(receipt: Dictionary) -> bool:
	var reward_id: int = OWN.positive(receipt.get("reward_id"))
	return reward_id > 0 and SOURCE.row("Reward", reward_id).get("UseImmediately") == false

## The shop and warehouse keep one row per compatible set of held lots.
## UID order is stable; exact proof and the action-specific rule run on use.
static func rows(world: Node, item: String, ids: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var groups: Dictionary = {}
	var ordered: Array = ids.duplicate()
	ordered.sort()
	for uid: String in ordered:
		var entry: Variant = world.item_instances.get(uid)
		var receipt: Dictionary = _receipt(entry, item)
		if receipt.is_empty(): continue
		var locked: bool = world._item_locked(item) or world._item_locked(item, uid)
		var ordinary: bool = _ordinary_reward(receipt)
		var key: Array = [int(receipt.item_class_id), int(receipt.bless_code_id), locked, ordinary]
		var row: Dictionary = groups.get(key, {})
		if row.is_empty():
			var original: Dictionary = SOURCE.row("ItemClass", key[0])
			var category: Dictionary = SOURCE.row("ItemCategory", int(original.get("CategoryID", 0)))
			var cap: int = OWN.positive(original.get("MaxStackAmount")) if original.get("TestItem") == false and category.get("IsStackable") == true and category.get("Name") not in ["Arrow", "Bullet", "Sting"] else 0
			row = {"name": item, "count": 0, "movable": 0, "instance_id": uid, "quest_stack": true,
				"item_class_id": key[0], "bless": key[1], "locked": locked, "ids": [], "cap": cap,
				"tab_hint": "consume" if category.get("Name") == "Potion" else "etc", "description": ""}
			if cap > 1 and ordinary: groups[key] = row
			result.append(row)
		row.count += int(entry.source_reward_quantity)
		row.ids.append(uid)
		if row.ids.size() <= LOTS_AT_ONCE: row.movable += int(entry.source_reward_quantity)
	return result

static func quote(world: Node, item: String, uid: String, quantity: int, deposit: bool) -> Dictionary:
	if not deposit and is_gear(world, item, uid): return gear_quote(world, item, uid, quantity)
	var receipt: Dictionary = _receipt(world.item_instances.get(uid), item)
	if not item.begins_with(PREFIX) or receipt.is_empty() or not _ordinary_reward(receipt): return OWN.denied(NO_TRADE)
	if not CONSUMPTION.available(world) or world.quest_service.save_blocked:
		return OWN.denied("퀘스트 보상 기록을 확인할 수 없습니다.")
	var ids: Array = []
	for id: String in world.item_instances:
		var entry: Variant = world.item_instances[id]
		if entry is Dictionary and entry.get("name") == item: ids.append(id)
	var selected: Dictionary = {}
	for row: Dictionary in rows(world, item, ids):
		if row.instance_id == uid:
			selected = row
			break
	if selected.is_empty(): return OWN.denied("보상 목록이 바뀌었습니다. 품목을 다시 선택하세요.")
	if selected.locked: return OWN.denied("잠긴 퀘스트 보상은 옮기거나 팔 수 없습니다.")
	var item_class: int = int(receipt.item_class_id)
	var definition: Dictionary = DROPS.definition_id(str(item_class))
	var original: Dictionary = definition.get("original_item", {})
	if original.is_empty() or original.get("TestItem") != false or PREFIX + str(original.get("Name", "")) != item:
		return OWN.denied(NO_TRADE)
	if deposit and original.get("IsStorable") != true: return OWN.denied("이 퀘스트 보상은 창고에 맡길 수 없습니다.")
	var record: Dictionary = DROPS.variant_item(definition.get("native_record", {}), int(receipt.bless_code_id))
	var profile: Dictionary = STACK.supply_profile(record)
	# Only ordinary timed-buff stacks already owned by the shared native
	# supplier. Keep quest-specific equipment, ammo and scripted effects held.
	if selected.cap <= 1 or profile.get("kind") != "buff" or record.get("slot") != "consumable" or world.item_life523.life_seconds(record) > 0:
		return OWN.denied(NO_TRADE)
	if profile.get("reusable", false) or profile.get("runtime_presentation", false):
		return OWN.denied("이 퀘스트 보상은 기존 사용 조건에 따라 거래할 수 없습니다.")
	if not DROPS.deadline_problem(record, int(world.ui_preferences.get("patch523_source_clock_offset_minutes", 540))).is_empty():
		return OWN.denied("기간이 지난 퀘스트 보상은 거래할 수 없습니다.")
	var maximum: int = int(selected.movable)
	if quantity < 1 or quantity > maximum: return OWN.denied("선택한 보상의 수량이 부족합니다.")
	return {"ok": true, "maximum": maximum, "cap": int(selected.cap), "record": record, "ids": selected.ids}

static func stage(world: Node, selection: Dictionary, quantity: int) -> Dictionary:
	if selection.get("gear", false):
		var uid: String = str(selection.ids[0])
		var ledger: Dictionary = gear_ledger(world, [uid])
		if not ledger.ok or quantity != 1: return ledger if not ledger.ok else OWN.denied(NO_TRADE)
		var bag: Dictionary = world.inventory.duplicate(true)
		var pieces: Dictionary = world.item_instances.duplicate(true)
		take_gear(bag, pieces, str(pieces[uid].name), uid)
		return {"ok": true, "overrides": {"inventory": bag, "item_instances": pieces, "quest_state": ledger.state}}
	var requests: Array[Dictionary] = []
	var remaining: int = quantity
	for uid: String in selection.ids:
		var entry: Dictionary = world.item_instances[uid]
		var before: int = int(entry.source_reward_quantity)
		var amount: int = mini(before, remaining)
		requests.append({"physical_id": uid, "quantity": amount, "expected_quantity": before,
			"expected_remaining": before - amount, "quest_reward_receipt": entry.quest_reward_receipt})
		remaining -= amount
		if remaining == 0: break
	if remaining != 0: return OWN.denied("선택한 보상의 수량이 부족합니다.")
	var staged: Dictionary = CONSUMPTION.stage(world, requests, SOURCE.SOURCE_SHA)
	return staged if staged.get("ok", false) else OWN.denied("선택한 보상의 지급 기록이나 남은 수량을 확인할 수 없습니다.")

static func deposit(world: Node, item: String, uid: String, quantity: int) -> Dictionary:
	var selection: Dictionary = quote(world, item, uid, quantity, true)
	if not selection.ok: return selection
	var consumed: Dictionary = stage(world, selection, quantity)
	if not consumed.ok: return consumed
	var payload: Dictionary = consumed.overrides
	var warehouse: Dictionary = world.warehouse.snapshot()
	var key: String = str(selection.record.name)
	if int(warehouse.stacks.get(key, 0)) > WAREHOUSE.MAX_STORED - quantity: return OWN.denied("창고 보관 한도를 초과합니다.")
	# One listed row can hold more than one original stack (MaxStackAmount).
	var left: int = quantity
	while left > 0:
		var amount: int = mini(left, int(selection.cap))
		var issued: Dictionary = STACK.stage_grant(selection.record, amount, warehouse.instances, {"kind": "quest_held_storage"})
		if not issued.get("ok", false): return OWN.denied("창고에 보관할 원본 수량을 확인할 수 없습니다.")
		warehouse.instances = issued.item_instances
		left -= amount
	warehouse.stacks[key] = int(warehouse.stacks.get(key, 0)) + quantity
	payload["warehouse"] = warehouse
	if world.quest_item_provider.commit_held_save(world, payload) != OK:
		if not world.patch523_owner_state_problem.is_empty():
			return OWN.denied("창고 저장 결과를 확인할 수 없습니다. 다시 접속해 확인하세요.")
		return OWN.denied("창고 저장 실패 · 소지품과 창고를 보존했습니다.")
	world.inventory = payload.inventory
	world.item_instances = payload.item_instances
	world.warehouse.stacks = warehouse.stacks
	world.warehouse.instances = warehouse.instances
	world.quest_service.item_grants = payload.quest_state.item_grants
	return {"ok": true}
