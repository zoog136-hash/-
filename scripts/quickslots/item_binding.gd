extends RefCounted
## Old slots keep a name key. A bag selection also carries its physical ID.
## A spent/folded native stack can be replaced by the same original variant.
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const RECEIPT := "source_native_stack_receipt"

static func create(selection: Dictionary, row: Dictionary) -> Dictionary:
	var entry: Dictionary = {"kind":"item","id":selection.name,"auto":false}
	if str(selection.id).is_empty(): return entry
	entry["instance_id"] = str(selection.id)
	var record: Dictionary = row.get("record",{})
	if row.has(RECEIPT) and record.get("source_m_native_item",false) and FIELDS.field(record,"source_is_stackable")==true:
		entry["stock_source"] = str(record.get("sourceId",""))
		entry["stock_bless"] = int(record.get("source_bless_raw",0))
	elif not str(record.get("sourceId","")).is_empty():
		# Any other physical unit (equipment, unreceipted stacks): the same
		# definition takes over the slot when this unit is gone (enchant
		# loss, used up and bought again), instead of the slot showing 0.
		entry["unit_source"] = str(record.sourceId)
		entry["unit_bless"] = int(record.get("source_bless_raw",0))
	return entry

static func catalog_entry(key: String, record: Dictionary) -> Dictionary:
	return {"kind":"item","id":str(record.name),"auto":false,"catalog_source":key,
		"catalog_bless":int(record.get("source_bless_raw",0))}

static func catalog_key(record: Dictionary) -> String:
	var item_name: String = str(record.get("name", ""))
	if item_name.is_empty(): return ""
	var source: String = str(record.get("sourceId", ""))
	if record.get("source") == "lineagem_patch523_growth":
		# Growth rewards are a different owned item even when the native item
		# has this same ItemClass ID. Both names are stable save identities.
		var growth_id: int = int(record.get("growth96_item_id", 0))
		if growth_id <= 0 or item_name != "m523-growth-item:%d" % growth_id or source != "m523:item:%d" % growth_id:
			return ""
		return "catalog-name:" + item_name
	return "catalog-name:" + item_name if source.is_empty() else source

static func catalog_matches(entry: Dictionary, record: Dictionary) -> bool:
	if record.get("name") != entry.get("id") or int(record.get("source_bless_raw", 0)) != entry.get("catalog_bless", 0):
		return false
	return catalog_key(record) == entry.get("catalog_source")

## At most one pass over physical stock for all occupied catalogue slots
## when ownership changes. Lookups only visit instances with this name.
static func index_catalog_stock(instances: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for id: String in instances:
		var name_value: String = str(instances[id].get("name", ""))
		if not result.has(name_value): result[name_value] = []
		result[name_value].append(id)
	return result

static func catalog_reference(entry: Dictionary, ids: Array, instances: Dictionary, unique_name: bool, locked: Callable) -> String:
	var item_name: String = str(entry.id)
	if ids.is_empty(): return item_name if unique_name else ""
	var locked_reference: String = ""
	for id: String in ids:
		var stock: Dictionary = instances.get(id, {})
		if stock.get("name") != item_name or _physical_quantity(stock) <= 0: continue
		var record: Dictionary = stock.get("record", {})
		if not catalog_matches(entry, record) and not (record.is_empty() and unique_name): continue
		var reference: String = item_name + "@@@" + id
		if not locked.call(item_name, id): return reference
		if locked_reference.is_empty(): locked_reference = reference
	return locked_reference

## A bound unit that is gone (spent, folded or merged) is replaced by the same
## original stock, else by the remaining name-only balance of that item, so a
## held item never shows 0 on its slot. Callers cache the stale case per
## ownership revision: this scan only runs when the bound unit is missing.
static func resolve_reference(entry: Dictionary, inventory: Dictionary, instances: Dictionary, locked: Callable) -> String:
	var name: String = str(entry.get("id",""))
	var id: String = str(entry.get("instance_id",""))
	if id.is_empty(): return name
	var total: int = int(inventory.get(name,0))
	if total>0 and not instances.has(id):
		var stock: bool = not str(entry.get("stock_source","")).is_empty()
		var locked_stock: String = ""
		var physical: int = 0
		for replacement: String in instances:
			var row: Dictionary = instances[replacement]
			if row.get("name") != name: continue
			physical += maxi(0, _physical_quantity(row))
			if not stock or not _same_stock(entry,row): continue
			if locked.call(name,replacement):
				if locked_stock.is_empty(): locked_stock = replacement
				continue
			id = replacement
			break
		if not instances.has(id) and not locked_stock.is_empty(): id = locked_stock
		elif not instances.has(id) and total > physical: return name
		if not instances.has(id):
			var unit: String = _same_unit(entry, name, instances, locked)
			if not unit.is_empty(): id = unit
	return name+"@@@"+id

## A held unit of the bound unit's definition (unlocked first). Older slots
## without a stored definition take one only when every held unit of the
## name is the same definition.
static func _same_unit(entry: Dictionary, name: String, instances: Dictionary, locked: Callable) -> String:
	var wanted: String = str(entry.get("unit_source", entry.get("stock_source", "")))
	var bless: int = int(entry.get("unit_bless", entry.get("stock_bless", 0)))
	var found: String = ""
	var found_locked: String = ""
	var seen: String = ""
	for candidate: String in instances:
		var row: Dictionary = instances[candidate]
		if row.get("name") != name or _physical_quantity(row) <= 0: continue
		var record: Variant = row.get("record", {})
		if not record is Dictionary: continue
		var source: String = str(record.get("sourceId", ""))
		if wanted.is_empty():
			if source.is_empty() or (not seen.is_empty() and seen != source): return ""
			seen = source
		elif source != wanted or int(record.get("source_bless_raw", 0)) != bless: continue
		if locked.call(name, candidate):
			if found_locked.is_empty(): found_locked = candidate
		elif found.is_empty(): found = candidate
	return found if not found.is_empty() else found_locked

static func _same_stock(entry: Dictionary, row: Dictionary) -> bool:
	if row.get("name")!=entry.id or not row.has(RECEIPT): return false
	var record: Dictionary = row.get("record",{})
	return record.get("source_m_native_item",false) and record.get("sourceId")==entry.stock_source and record.get("source_bless_raw")==entry.get("stock_bless",0)

static func count(selection: Dictionary, inventory: Dictionary, instances: Dictionary) -> int:
	var total: int = int(inventory.get(selection.name,0))
	if str(selection.id).is_empty(): return total
	var row: Dictionary = instances.get(selection.id,{})
	if row.get("name")!=selection.name: return 0
	return clampi(_physical_quantity(row), 0, maxi(0, total))

static func _physical_quantity(row: Dictionary) -> int:
	for field: String in ["source_native_stack_quantity","source_reward_quantity","source_awakening_quantity","source_card_currency_quantity"]:
		if row.has(field): return int(row[field])
	return 1
