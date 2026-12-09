extends RefCounted
## The consume contracts of the 523 event items (events_domain._item_contracts):
## str(ItemClassID) -> PackedInt64Array of (BonusType, Value) pairs, one pair per
## ItemBonus link of BonusType 110 / 5031 / 5774 on a consumable item of the
## matching category (78 / 10381 / 10394), in ItemBonus order.
##
## Building it scans the whole shared ItemBonus table (89,702 links) and took
## PC ~0.67 s on every start (phone several seconds), although it only depends
## on the verified original. With the production source (the shared store of
## the verified original) the result is kept as a device bake keyed by that
## original and the producer's own inputs ("unconfirmed523_item_contracts" in
## current523_bake_producers.gd); a test or fixture source is always built.
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const COMMON = preload("res://scripts/resources/current523_definition_rows.gd")
const BAKE_NAME := "unconfirmed523_item_contracts"
const SCHEMA := "item-contracts.v1"
## How the last load_or_build() got its value: "bake", "built", "built_unbaked".
static var last_origin: String = ""

## The contracts for `source`, from the device bake when it is current.
static func load_or_build(source: Object) -> Dictionary:
	var key: String = bake_key(source)
	if not key.is_empty():
		var baked: Variant = BAKE.read(BAKE_NAME, key)
		if valid(baked):
			last_origin = "bake"
			return baked
	var built: Dictionary = build(source)
	last_origin = "built_unbaked"
	if not key.is_empty() and BAKE.write(BAKE_NAME, key, built): last_origin = "built"
	return built

## "" unless `source` reads the verified original through the shared store
## (the production source523 over the same archive the common rows verified).
static func bake_key(source: Object) -> String:
	if source == null or not source.has_method("shared_column"): return ""
	var script: Script = source.get_script()
	if script == null: return ""
	var pinned: Variant = script.get_script_constant_map().get("SOURCE_SHA256")
	if not pinned is String or COMMON.identity().get("source_sha256") != pinned: return ""
	if source.call("shared_column", "ItemBonus", "BonusID") == null: return ""
	var verified: String = COMMON.verified_key()
	if verified.is_empty(): return ""
	return BAKE.producer_key(BAKE_NAME, BAKE_NAME, SCHEMA, verified)

static func valid(value: Variant) -> bool:
	if not value is Dictionary: return false
	for key: Variant in value:
		if not key is String or not value[key] is PackedInt64Array or (value[key] as PackedInt64Array).size() % 2 != 0: return false
	return true

## The same scan events_domain.setup() ran (unchanged order and checks).
static func build(source: Object) -> Dictionary:
	var item_contracts: Dictionary = {}
	# Bonus rows per item are resolved on demand (_bonuses_for); keeping all
	# 89,702 here held the whole Bonus table a second time.
	# The shared ItemBonus is scanned by column (one link row is read only when
	# its possession flag is not a column); same order and checks as rows().
	var bonus_ids: Variant = _shared_column(source, "ItemBonus", "BonusID")
	var link_items: Variant = _shared_column(source, "ItemBonus", "ItemClassID") if bonus_ids != null else null
	var possessions: Variant = _shared_column(source, "ItemBonus", "IsPossession") if link_items != null else null
	var consumable_bonus_ids: Variant = _consumable_bonus_ids(source) if link_items != null else null
	var links: Array = _rows(source, "ItemBonus") if link_items == null else []
	var link_count: int = links.size() if link_items == null else (link_items as Variant).size()
	for link_index: int in link_count:
		var link: Dictionary = links[link_index] if link_items == null else {}
		var bonus_id := int(link.get("BonusID", 0)) if link_items == null else int(bonus_ids[link_index])
		if consumable_bonus_ids != null and not consumable_bonus_ids.has(bonus_id): continue
		# Keep the unique-row lookup for admitted IDs, including duplicate checks.
		var bonus := _row(source, "Bonus", bonus_id)
		var type_id := int(bonus.get("BonusTypeID", 0))
		if type_id not in [110, 5031, 5774]: continue
		var possession: bool
		if link_items == null: possession = bool(link.get("IsPossession", false))
		elif possessions != null: possession = bool(possessions[link_index])
		else: possession = bool(source.call("shared_row_at", "ItemBonus", link_index).get("IsPossession", false))
		if possession: continue
		var item_id := int(link.get("ItemClassID", 0)) if link_items == null else int(link_items[link_index])
		var item := _row(source, "ItemClass", item_id)
		var category := _row(source, "ItemCategory", int(item.get("CategoryID", 0)))
		if not bool(category.get("IsConsumable", false)):
			continue
		var expected := 78 if type_id == 110 else (10381 if type_id == 5031 else 10394)
		if int(item.get("CategoryID", 0)) != expected:
			continue
		if not item_contracts.has(str(item_id)):
			item_contracts[str(item_id)] = PackedInt64Array()
		var contracts: PackedInt64Array = item_contracts[str(item_id)]
		contracts.append(type_id)
		contracts.append(int(bonus.get("Value", 0)))
		item_contracts[str(item_id)] = contracts
	return item_contracts

static func _rows(source: Object, table: String) -> Array:
	if source == null: return []
	return source.call("rows", table)

static func _row(source: Object, table: String, id: int) -> Dictionary:
	if source == null or id == 0: return {}
	return source.call("row", table, id)

static func _shared_column(source: Object, table: String, field: String) -> Variant:
	if source == null or not source.has_method("shared_column"): return null
	return source.call("shared_column", table, field)

static func _consumable_bonus_ids(source: Object) -> Variant:
	var ids: Variant = _shared_column(source, "Bonus", "ID")
	var types: Variant = _shared_column(source, "Bonus", "BonusTypeID") if ids != null else null
	if ids == null or types == null or ids.size() != types.size(): return null
	var admitted: Dictionary = {}
	for index: int in ids.size():
		if int(types[index]) in [110, 5031, 5774]: admitted[int(ids[index])] = true
	return admitted
