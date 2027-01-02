extends "res://scripts/equipment523/common.gd"
## common.gd for readers of the loaded rules, whose large tables can be packed
## (packed_rules.gd). Plain Dictionaries (tests, the compact smelting rules, the
## native smith's own scope) are read exactly as in common.gd, which itself is an
## input of existing bake keys and stays as it is.
const PLAIN = preload("res://scripts/equipment523/common.gd")
const PACKED = preload("res://scripts/equipment523/packed_rules.gd")

## Decodes a packed table as a whole; readers of a large one use matching().
static func rows(pack: Dictionary, table_name: String) -> Array:
	var table: Variant = pack.get("tables", {}).get(table_name)
	return table.rows() if table is PACKED.Columns else PLAIN.rows(pack, table_name)

## For loops over a large table: of a packed one only the rows, in order, with
## these numbers ("most"/"least": limits), of a plain one all rows. The loop
## keeps its own conditions, so both give the same answer.
static func matching(pack: Dictionary, table_name: String, equal: Dictionary, most: Dictionary = {}, least: Dictionary = {}) -> Array:
	var table: Variant = pack.get("tables", {}).get(table_name)
	return table.matching(equal, most, least) if table is PACKED.Columns else PLAIN.rows(pack, table_name)

static func find(pack: Dictionary, table_name: String, identity: int) -> Dictionary:
	var table: Variant = pack.get("tables", {}).get(table_name)
	return table.find(identity) if table is PACKED.Columns else PLAIN.find(pack, table_name, identity)

static func bonus(pack: Dictionary, identity: int) -> Dictionary:
	var table: Variant = pack.get("bonuses")
	return table.row(identity) if table is PACKED.Kept else PLAIN.bonus(pack, identity)

static func item(pack: Dictionary, identity: int) -> Dictionary:
	var table: Variant = pack.get("items")
	return table.row(identity) if table is PACKED.Kept else PLAIN.item(pack, identity)

static func binding(pack: Dictionary, host_id: String) -> Variant:
	var table: Variant = pack.get("bindings", {})
	return table.row(host_id) if table is PACKED.Bindings else table.get(host_id, {})

## A pack native_catalog.gd can read for this item: it is an input of existing
## bake keys, too, and looks up "items" itself.
static func item_view(pack: Dictionary, identity: int) -> Dictionary:
	if not pack.get("items") is PACKED.Kept: return pack
	return {"source_sha256": pack.get("source_sha256"), "items": {str(identity): item(pack, identity)}}

static func effect_records(pack: Dictionary, identities: Array) -> Array[Dictionary]:
	if not pack.get("bonuses") is PACKED.Kept: return PLAIN.effect_records(pack, identities)
	var read: Dictionary = {}
	for identity: Variant in identities: read[str(int(identity))] = bonus(pack, int(identity))
	return PLAIN.effect_records({"bonuses": read}, identities)
