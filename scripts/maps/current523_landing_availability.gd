extends RefCounted

const PACK = preload("res://scripts/maps/current523_source_pack.gd")
const INFERRED = preload("res://scripts/maps/current523_aden_inferred_placement.gd")

## A menu preview checks only installed members of this AssetPath. Entry
## still verifies the manifest, every byte it reads and the chosen cell.
static func has_installed_s32(catalog: RefCounted, asset_path: String, area: Rect2i, inferred_enabled: bool) -> bool:
	var asset_root: String = PACK._asset_root(asset_path)
	if asset_root.is_empty() or catalog.catalog_directory().is_empty(): return false
	var source_directory: String = catalog.catalog_directory().path_join("originals").path_join(asset_root).trim_suffix("/")
	if not PACK._no_links(source_directory): return false
	var directory := DirAccess.open(source_directory)
	if directory == null: return false
	var listed: Dictionary = catalog._asset_members(asset_path)
	for member: String in listed:
		var metadata: Dictionary = listed[member]
		if metadata.asset_path != asset_path or metadata.status != "ready": continue
		var origin: Variant = PACK.candidate_origin(member)
		if origin == null: origin = INFERRED.candidate(member, metadata, inferred_enabled)
		if not origin is Vector2i or (area.has_area() and not area.intersects(Rect2i(origin, Vector2i(64, 64)))): continue
		var storage: Dictionary = PACK._storage(metadata)
		if storage.is_empty() or metadata.path != storage.path: continue
		var filename: String = str(storage.path).get_file()
		if directory.is_link(filename): continue
		var file := FileAccess.open(source_directory.path_join(filename), FileAccess.READ)
		if file != null and file.get_length() == int(storage.bytes): return true
	return false
