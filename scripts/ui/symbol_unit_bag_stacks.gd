extends RefCounted
## Group presentation only (user report 2026-12-10, "안겹쳐지는거 여전히 있고"):
## a 문양 재료 (sigil material, e.g. 축복의 성수(대) #117304) reward is kept as
## one physical unit per piece, because the sigil service charges or resets
## with one explicitly selected unit (patch523_item_inventory). The bag showed
## every unit as its own slot (20 holy waters -> 20 slots of 1), while the
## original ItemClass stacks them (MaxStackAmount 9999). Identical plain units
## are shown as one slot per original stack cap; the slot's action target is
## its first unit, as for quest reward stacks (quest_reward_bag_stacks.gd).
## Nothing in the save, inventory count or unit records changes.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")

## True for a plain level-0 sigil material unit of `entry` (no other field).
static func unit(entry: Dictionary, physical: Dictionary) -> bool:
	for key: String in physical:
		if key not in ["name","level","record"]: return false
	var record: Variant = physical.get("record")
	if not record is Dictionary or int(physical.get("level",0)) != 0: return false
	return record.get("type") == "문양 재료" and record.get("source") == "lineagem_patch523" and record.get("source_snapshot") == "patch523" \
		and record.get("name") == entry.name and physical.get("name") == entry.name

## Same contract as quest_reward_bag_stacks.grouped_row: {} when `entry` starts
## (or is not) a shown slot, else the shown entry it joins (amount updated).
static func grouped_row(entry: Dictionary, physical: Dictionary, locks: Dictionary, caps: Dictionary, bins: Dictionary) -> Dictionary:
	var record: Dictionary = physical.record
	var raw_id: Variant = record.get("source_item_class_id")
	if not (raw_id is int or raw_id is float) or float(raw_id) != floorf(float(raw_id)) or raw_id < 1: return {}
	var id: int = int(raw_id)
	if record.get("sourceId") != "m523:item:" + str(id): return {}
	# Own key: the shared caps hold quest reward entries under the plain id.
	var cap_key: String = "symbol:%d" % id
	if not caps.has(cap_key):
		var row: Dictionary = SOURCE.row("ItemClass", id)
		caps[cap_key] = int(row.get("MaxStackAmount", 0)) if row.get("TestItem") == false else 0
	var cap: int = int(caps[cap_key])
	if cap <= 1: return {}
	var key: Array = ["symbol", id, bool(locks.get(entry.reference, false))]
	var bin: Dictionary = bins.get(key, {})
	if not bin.is_empty() and int(bin.amount) + 1 <= cap:
		bin.amount = int(bin.amount) + 1
		return bin
	bins[key] = entry
	return {}
