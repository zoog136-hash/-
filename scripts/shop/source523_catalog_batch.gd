extends RefCounted
## Batch only candidates for the existing validated lookup. No record, price,
## quantity, picture or refusal survives here. The normal single-name path
## still handles live replacements, removed items, instance and quest owners.
const Lookup = preload("res://scripts/catalog_item_lookup.gd")

static func prime(host: Object, names: Dictionary) -> void:
	if names.size() < 2 or not host is Node: return
	var script: Script = host.get_script()
	if script == null or script.resource_path not in ["res://scripts/world.gd","res://scripts/potion_feedback_world.gd"]: return
	var remaining: Dictionary = names.duplicate()
	for source: Variant in [host.catalog_db.get("아이템",[]),host.item_db]:
		if remaining.is_empty(): break
		if not source is Array or source.is_empty(): continue
		var found := Lookup.first_by_names(source,remaining)
		for name: String in found: remaining.erase(name)
