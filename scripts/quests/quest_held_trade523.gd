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
