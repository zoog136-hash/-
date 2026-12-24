extends RefCounted
# Serverless local warehouse. Enhancement, element and custom record state
# travel WITH the original physical instance ID, never with just its item name.
## The largest count a save file keeps exactly. The 523 tables hold no lower
## storage quantity; ItemClass.MaxStackAmount limits one stack, not the total.
const MAX_STORED: int = 9007199254740991
var stacks: Dictionary = {}
var instances: Dictionary = {}

static func fail(reason: String) -> Dictionary:
	return {"ok":false, "reason":reason}

## How many units of weight `each` still fit (all three in weight units).
static func room(carried: int, capacity: int, each: int) -> int:
	if carried > capacity: return 0
	if each <= 0: return MAX_STORED
	@warning_ignore("integer_division")
	return (capacity - carried) / each

static func overweight(fits: int) -> String:
	return "소지 무게 한도를 초과합니다 · 지금은 %d개까지 찾을 수 있습니다" % fits if fits > 0 else "소지 무게 한도를 초과합니다"

static func equipped_id(equipped: Dictionary, instance_id: String) -> bool:
	for value: Variant in equipped.values():
		if value is Dictionary and str((value as Dictionary).get("instance_id", "")) == instance_id:
			return true
	return false

func snapshot() -> Dictionary:
	return {"stacks":stacks.duplicate(true), "instances":instances.duplicate(true)}

## The world save's copy: a locked item record cannot change, so it is shared
## and the save knows it again; everything else is copied as in snapshot().
func save_snapshot() -> Dictionary:
	return {"stacks":stacks.duplicate(true), "instances":preload("res://scripts/save/owned_snapshot.gd").copy_sharing_locked(instances)}

## Borrowed roots for synchronous validation; save/transactions use snapshot().
func native_stack_validation_state() -> Dictionary:
	return {"stacks":stacks, "instances":instances}

func restore(raw: Variant) -> void:
	stacks.clear()
	instances.clear()
	if not (raw is Dictionary):
		return
	var data: Dictionary = raw as Dictionary
	var loaded_stacks: Variant = data.get("stacks", {})
	var loaded_instances: Variant = data.get("instances", {})
	if loaded_stacks is Dictionary:
		for name: Variant in (loaded_stacks as Dictionary).keys():
			var count: int = int((loaded_stacks as Dictionary)[name])
			if count > 0 and count <= MAX_STORED and not str(name).is_empty():
				stacks[str(name)] = count
	if loaded_instances is Dictionary:
		for raw_id: Variant in (loaded_instances as Dictionary).keys():
			var id: String = str(raw_id)
			var value: Variant = (loaded_instances as Dictionary)[raw_id]
			if not id.is_empty() and value is Dictionary:
				var item: Dictionary = value as Dictionary
				var name: String = str(item.get("name", ""))
				if int(stacks.get(name,0)) > 0:
					instances[id] = item.duplicate(true)

func store(item_name: String, quantity: int, specific_id: String, inventory: Dictionary, physical: Dictionary, equipped: Dictionary, is_equipment: bool) -> Dictionary:
	if item_name.is_empty() or quantity < 1:
		return fail("보관 수량이 유효하지 않습니다")
	if int(inventory.get(item_name,0)) < quantity:
		return fail("인벤토리에 아이템이 부족합니다")
	if int(stacks.get(item_name,0)) > MAX_STORED - quantity:
		return fail("기존 창고 저장 수량 한도 초과")
	var move_ids: Array[String] = []
	if is_equipment:
		for raw_id: Variant in physical.keys():
			var id: String = str(raw_id)
			if specific_id != "" and id != specific_id:
				continue
			var value: Variant = physical[raw_id]
			if not (value is Dictionary) or str((value as Dictionary).get("name", "")) != item_name:
				continue
			if equipped_id(equipped,id):
				continue
			if instances.has(id):
				continue
			move_ids.append(id)
		move_ids.sort()
		if specific_id != "" and quantity != 1:
			return fail("개별 장비는 한 개씩 지정해 보관합니다")
		if move_ids.size() < quantity:
			return fail("장착 중인 장비 또는 존재하지 않는 장비는 보관할 수 없습니다")
	for index: int in range(quantity if is_equipment else 0):
		var id: String = move_ids[index]
		instances[id] = (physical[id] as Dictionary).duplicate(true)
		physical.erase(id)
	inventory[item_name] = int(inventory.get(item_name,0)) - quantity
	stacks[item_name] = int(stacks.get(item_name,0)) + quantity
	return {"ok":true, "quantity":quantity}

func retrieve(item_name: String, quantity: int, specific_id: String, inventory: Dictionary, physical: Dictionary, is_equipment: bool, carried_weight: int, carrying_capacity: int, unit_weight: int) -> Dictionary:
	if item_name.is_empty() or quantity < 1:
		return fail("찾는 수량이 유효하지 않습니다")
	if int(stacks.get(item_name,0)) < quantity:
		return fail("창고에 아이템이 부족합니다")
	if int(inventory.get(item_name,0)) > MAX_STORED - quantity:
		return fail("소지 수량 한도 초과")
	# The carried total saturates at INT64_MAX. Compare against remaining
	# space so adding another stack cannot wrap an overweight bag.
	if unit_weight < 0 or carried_weight < 0 or carried_weight > carrying_capacity or quantity > room(carried_weight,carrying_capacity,unit_weight):
		return fail(overweight(room(carried_weight,carrying_capacity,unit_weight)))
	var move_ids: Array[String] = []
	var name_only: int = 0
	if is_equipment:
		var backed: int = 0
		for raw_id: Variant in instances.keys():
			var id: String = str(raw_id)
			var value: Variant = instances[raw_id]
			if not (value is Dictionary) or str((value as Dictionary).get("name", "")) != item_name:
				continue
			backed += 1
			if specific_id != "" and specific_id != id:
				continue
			if not physical.has(id):
				move_ids.append(id)
		move_ids.sort()
		if specific_id != "" and quantity != 1:
			return fail("개별 장비는 한 개씩 지정해 찾습니다")
		# An older save stored gear here by name only: without a selected ID
		# those units come back first and the bag gives each a +0 record.
		if specific_id == "":
			name_only = mini(quantity, maxi(0, int(stacks.get(item_name,0)) - backed))
		if move_ids.size() + name_only < quantity:
			return fail("창고 장비 개체 데이터가 일치하지 않습니다")
	for index: int in range(quantity - name_only if is_equipment else 0):
		var id: String = move_ids[index]
		physical[id] = (instances[id] as Dictionary).duplicate(true)
		instances.erase(id)
	stacks[item_name] = int(stacks.get(item_name,0)) - quantity
	if int(stacks[item_name]) <= 0:
		stacks.erase(item_name)
	inventory[item_name] = int(inventory.get(item_name,0)) + quantity
	return {"ok":true, "quantity":quantity}
