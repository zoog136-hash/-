extends Node
## patch523_item_inventory.stage() reads inventory, item_instances and gold
## and the catalog lookup from its world. This short-lived view hands it
## staged values (a transaction that is not committed yet); free it after use.
var _world: Object
var inventory: Dictionary
var item_instances: Dictionary
var gold: int

static func make(world: Object, staged_inventory: Dictionary, staged_instances: Dictionary, staged_gold: int) -> Node:
	var view = load("res://scripts/loot/patch523_stage_view.gd").new()
	view._world = world; view.inventory = staged_inventory; view.item_instances = staged_instances; view.gold = staged_gold
	return view

func _catalog_item_from_source_id(id: String) -> Dictionary:
	return _world.call("_catalog_item_from_source_id",id)

func source_symbol_reward_record(item_id: int, registered: Dictionary, authored: Dictionary) -> Dictionary:
	return _world.source_symbol_reward_record(item_id, registered, authored) if _world.has_method("source_symbol_reward_record") else {}

## {ok, overrides{inventory,item_instances,gold}} or {ok:false,error}.
## `shared_entries`: the result shares the untouched entries of
## `staged_instances` (new IDs are only added) instead of copying every record.
static func stage_one(world: Object, staged_inventory: Dictionary, staged_instances: Dictionary, staged_gold: int, item_class_id: int, amount: int, bless: int, origin: Dictionary, shared_entries: bool = false) -> Dictionary:
	var view: Node = make(world,staged_inventory,staged_instances,staged_gold)
	var result: Dictionary = preload("res://scripts/loot/patch523_item_inventory.gd").stage(view,[{"item_class_id":item_class_id,"amount":amount,"bless_raw":bless,"enchant":0}],origin,shared_entries)
	view.free()
	return result
