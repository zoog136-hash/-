extends RefCounted
## Grants a native 523 stack the way the game holds one with the original
## pack: the ItemClass's own definition record (normal bless), one receipted
## physical stack (current523_native_stack.stage_grant) and its bag count.
## Test fixture only: the origin names the debug catalog grant.
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")

## The bag key of the granted stack, or "" (with the reason in `last_error`).
static var last_error: String = ""
static func grant(world: Node, item_class_id: int, quantity: int) -> String:
	last_error = ""
	var definition: Dictionary = DROPS.definition_id(str(item_class_id))
	var record: Dictionary = DROPS.variant_item(definition.get("native_record",{}),1)
	if record.is_empty(): last_error = "no native record"; return ""
	var staged: Dictionary = STACK.stage_grant(record,quantity,world.item_instances,{"kind":"twilight_debug_catalog"})
	if not staged.get("ok",false): last_error = str(staged.get("error","stage_grant refused")); return ""
	world.item_instances = staged.item_instances
	world.inventory[str(record.name)] = int(world.inventory.get(str(record.name),0)) + quantity
	return str(record.name)
