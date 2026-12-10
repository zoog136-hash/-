extends RefCounted
## Register the original 523 item definitions for crafting. No loot/use engine.
## The items come from the original definition tables read by
## patch523_monster_drops.data() (input_kind current523_original_reference_rows).
## The former shared-item / drop ZIP installers and their user:// store were
## retired 2026-12-10: a leftover store on a device is never read or deleted.
static var problem: String=""

static func available() -> Dictionary:
	var owner: Resource=load("res://scripts/loot/patch523_monster_drops.gd")
	var document: Dictionary=owner.call("data") if owner!=null else {}
	problem="current523_original_item_input_unavailable" if document.is_empty() else ""
	return document

static func register(catalog: Dictionary, document: Dictionary) -> Dictionary:
	if document.get("input_kind")=="current523_original_reference_rows":
		var owner: Resource=load("res://scripts/loot/patch523_monster_drops.gd")
		return owner.call("register_catalog",document,catalog) if owner!=null else {"ok":false,"reason":"current_item_projection_owner_missing"}
	return {"ok":false,"reason":problem if not problem.is_empty() else "current523_original_item_input_unavailable"}
