extends RefCounted
## Load-time rekey of proven original stacks. Old receipts stay in the spent
## ledger, so their issued count, partitions and handoffs remain verifiable.
## The next ordinary snapshot writes the resulting ownership together.
const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
const ITEMS = preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const STAGE = preload("res://scripts/loot/patch523_stage_view.gd")
const DEFINITIONS = preload("res://scripts/loot/patch523_monster_drops.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const QUICK = preload("res://scripts/quickslots/item_binding.gd")
const MAX_COUNT := 9007199254740991

static func retained_problem(record: Dictionary, reference: String, offset: int) -> String:
	var id: int = PERIOD.held_id(record.get("source_item_class_id"))
	if id == 0: id = PERIOD.old_reference(reference)
	if not PERIOD.MAP.has(id):return ""
	var original: Dictionary = DEFINITIONS.definition_id(str(id)).get("native_record",{})
	if not FIELDS.has_field(original,"source_delete_time_raw"):
		return "이 아이템의 사용 기한을 확인할 수 없습니다."
	var problem: String = DEFINITIONS.deadline_problem(original,offset)
	if problem.contains("만료"):return "사용 기한이 만료된 아이템입니다."
	if problem.contains("시작 전"):return "이 아이템의 사용 기간이 아직 시작되지 않았습니다."
	return "이 아이템의 사용 기한을 확인할 수 없습니다." if not problem.is_empty() else ""

static func _candidates(instances: Dictionary, offset: int, moment: int) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	for uid: String in instances:
		var physical: Variant = instances[uid]
		if not physical is Dictionary:continue
		if not PERIOD.record_alias(physical.get("record",{})) or not physical.has(STACK.RECEIPT) or physical.has(STACK.TOKEN_RANK):continue
		var owned: Dictionary = STACK.proof_entry(physical,uid)
		if owned.is_empty() or not FIELDS.has_field(owned.record,"source_delete_time_raw") or not DEFINITIONS.deadline_problem(owned.record,offset,moment).is_empty():continue
		candidates.append({"uid":uid,"owned":owned})
	return candidates

## Older catalog grants also used the complete, ID-bearing original key
## without issuing a physical receipt. Ambiguous bare cash names stay intact.
static func _plain_candidates(counts: Dictionary, instances: Dictionary, offset: int, moment: int) -> Array[Dictionary]:
	var covered: Dictionary = {}
	for physical: Dictionary in instances.values():covered[str(physical.get("name",""))]=true
	var result: Array[Dictionary] = []
	for key: String in counts:
		var id: int = PERIOD.old_reference(key)
		if id==0 or covered.has(key) or not STACK.integer(counts[key]) or counts[key]<1:continue
		var original: Dictionary = DEFINITIONS.definition_id(str(id)).get("native_record",{})
		if not FIELDS.has_field(original,"source_delete_time_raw") or not DEFINITIONS.deadline_problem(original,offset,moment).is_empty():continue
		for bless: int in [1,2,3]:
			var variant: Dictionary = DEFINITIONS.variant_item(original,bless)
			if variant.get("name")==key:result.append({"record":variant,"remaining":int(counts[key]),"bless":bless});break
	return result

static func _move_stacks(world: Node, candidates: Array[Dictionary], counts: Dictionary, instances: Dictionary,
		ledger: Dictionary, locks: Dictionary, moved: Dictionary, maximum: int) -> int:
	var converted: int = 0
	for entry: Dictionary in candidates:
		var owned: Dictionary = entry.owned
		var old_name: String = str(owned.record.name)
		var id: int = int(owned.record.source_item_class_id)
		var units: int = int(owned.remaining)
		var bless: int = int(entry.get("bless",owned.get("receipt",{}).get("bless_raw",0)))
		var target: Dictionary = ITEMS.period_record(world,id,bless)
		if target.is_empty() or target.get("name")==old_name or not STACK.integer(counts.get(old_name,0)) or int(counts.get(old_name,0))<units:continue
		var new_name: String = str(target.name)
		if not STACK.integer(counts.get(new_name,0)) or int(counts.get(new_name,0))>maximum-units:continue
		var origin := {"kind":"twilight_period_consolidation"}
		var additions: Dictionary = {}
		if target.get("type")=="문양 재료":
			var specialist: Dictionary = STAGE.stage_one(world,{}, {},0,id,units,bless,origin)
			if not specialist.get("ok",false):continue
			additions=specialist.overrides.item_instances
			for uid: String in additions:
				if instances.has(uid):additions={};break
		else:
			var granted: Dictionary = STACK.stage_grant(target,units,instances,origin,true)
			if not granted.get("ok",false):continue
			additions[str(granted.id)]=granted.item_instances[granted.id]
		if additions.is_empty():continue
		var new_id: String = str(additions.keys()[0])
		instances.merge(additions)
		var uid: String = str(entry.uid)
		var old_ref: String = old_name
		if not uid.is_empty():
			instances.erase(uid)
			ledger[uid]=STACK.ledger_row(owned,int(owned.used)+units,0)
			old_ref+="@@@"+uid
		counts[old_name]=int(counts[old_name])-units
		if counts[old_name]==0:counts.erase(old_name)
		counts[new_name]=int(counts.get(new_name,0))+units
		if locks.get(old_ref,false) or locks.get(old_name,false):
			for new_uid: String in additions:locks[new_name+"@@@"+new_uid]=true
		if not uid.is_empty():locks.erase(old_ref)
		moved[old_ref if uid.is_empty() else uid]={"name":new_name,"id":new_id}
		if not uid.is_empty() and not counts.has(old_name):moved[old_name]={"name":new_name,"id":""}
		converted+=units
	return converted

static func _slot_refs(value: Variant, moved: Dictionary, instances: Dictionary) -> Variant:
	if value is Array:
		var result: Array = []
		for slot: Variant in value:result.append(_slot_refs(slot,moved,instances))
		return result
	if not value is Dictionary:return value
	if value.get("kind")=="item":
		var found: Dictionary = moved.get(str(value.get("instance_id",value.get("id",""))),{})
		if found.is_empty():return value
		var replacement: Dictionary = QUICK.create(found,instances.get(found.id,{}))
		var updated: Dictionary = value.merged(replacement,true)
		updated["auto"]=bool(value.get("auto",false))
		if not replacement.has("instance_id"):updated.erase("instance_id")
		if not replacement.has("stock_source"):
			updated.erase("stock_source")
			updated.erase("stock_bless")
		if not replacement.has("unit_source"):
			updated.erase("unit_source")
			updated.erase("unit_bless")
		return updated
	var pages: Dictionary = {}
	for key: Variant in value:pages[key]=_slot_refs(value[key],moved,instances)
	return pages

static func apply_loaded(world: Node) -> int:
	var offset: int = int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540))
	var moment: int = int(Time.get_unix_time_from_system())
	var bag: Array[Dictionary] = _candidates(world.item_instances,offset,moment)
	var vault: Array[Dictionary] = _candidates(world.warehouse.instances,offset,moment)
	for owned: Dictionary in _plain_candidates(world.inventory,world.item_instances,offset,moment):
		bag.append({"uid":"","owned":owned,"bless":owned.bless})
	for owned: Dictionary in _plain_candidates(world.warehouse.stacks,world.warehouse.instances,offset,moment):
		vault.append({"uid":"","owned":owned,"bless":owned.bless})
	if bag.is_empty() and vault.is_empty():return 0
	var balances: Dictionary = world.inventory.duplicate()
	var instances: Dictionary = world.item_instances.duplicate()
	var warehouse: Dictionary = world.warehouse.snapshot()
	var state: Dictionary = world.consumable_service.export_state()
	var ledger: Dictionary = state.get(STACK.USES,{}).duplicate()
	var locks: Dictionary = world.ui_preferences.get("item_locks",{}).duplicate()
	var moved: Dictionary = {}
	var converted: int = _move_stacks(world,bag,balances,instances,ledger,locks,moved,MAX_COUNT)
	converted += _move_stacks(world,vault,warehouse.stacks,warehouse.instances,ledger,locks,{},preload("res://scripts/warehouse/local_warehouse.gd").MAX_STORED)
	if converted==0:return 0
	state[STACK.USES]=ledger
	var problem: String = STACK.state_error(balances,instances,state,warehouse,world._ground_drops_snapshot(),world.dormant_character_items())
	if not problem.is_empty():return 0
	world.inventory=balances
	world.item_instances=instances
	if not vault.is_empty():world.warehouse.restore(warehouse)
	world.consumable_service.import_state(state)
	world.ui_preferences["item_locks"]=locks
	if not moved.is_empty():
		world.quickslots=_slot_refs(world.quickslots,moved,instances)
		world.ui_preferences["quickslot_pages"]=_slot_refs(world.ui_preferences.get("quickslot_pages",{}),moved,instances)
	return converted
