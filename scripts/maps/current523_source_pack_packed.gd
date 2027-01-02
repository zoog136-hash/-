extends "res://scripts/maps/current523_source_pack.gd"
## The same reader with the member rows of its AssetPath kept as bytes.
##
## A map's reader is asked for one row when a chunk is read and otherwise only
## for names. The rows of the largest map (677 Dictionaries of seven sections
## each) held 10 MB in every open field; as bytes they hold 1.5 MB, and a row is
## built again in about 0.01 ms. The parent file is an input of its own bake
## key, so this lives beside it.
const READER = preload("res://scripts/maps/current523_source_pack.gd")
## member -> var_to_bytes(row). Written by select_asset only.
var _rows: Dictionary = {}

## What fork_catalog() makes of a loaded catalog, as this reader.
static func of(catalog: RefCounted) -> RefCounted:
	if catalog == null or not catalog.catalog_loaded: return null
	var result: RefCounted = new()
	result._root = catalog._root
	result._manifest_sha256 = catalog._manifest_sha256
	result._manifest_stamp = catalog._manifest_stamp.duplicate()
	result._catalog_members = catalog._catalog_members.duplicate()
	result._records = catalog._records
	result._assets = catalog._assets.duplicate()
	result._lands = catalog._lands.duplicate()
	result.catalog_loaded = true
	return result

func _clear() -> void:
	super._clear()
	_rows = {}

func select_asset(asset_path: String) -> bool:
	_rows = {}
	if not super.select_asset(asset_path): return false
	for member: String in _members: _rows[member] = var_to_bytes(_members[member])
	_members = {}
	return true

func source_members() -> Array:
	var result: Array = _rows.keys() if loaded else []
	result.sort()
	return result

func source_metadata(member: String) -> Dictionary:
	return bytes_to_var(_rows[member]) if loaded and _rows.has(member) else {}

## Called on workers: the parent's checks on a reader of this one row, so no
## shared table is written.
func read_member_job(member: String) -> Dictionary:
	var reader: RefCounted = READER.new()
	reader._root = _root
	reader.source_asset = source_asset
	reader.loaded = loaded
	if loaded and _supported.has(member):
		reader._supported[member] = true
		reader._members[member] = bytes_to_var(_rows[member])
	return reader.read_member_job(member)
