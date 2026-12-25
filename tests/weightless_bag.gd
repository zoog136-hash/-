extends "res://scripts/loot/carried_weight523.gd"
## A bag that weighs nothing, for suites that put far more material in the bag
## than anyone can carry: above 82% of the capacity the original refuses every
## attack and spell (rules523_weight_main_test covers that rule).

static func apply(world: Node) -> void: _use(world, load("res://tests/weightless_bag.gd").new())

## The game's own weights again, for a case that needs them.
static func weigh(world: Node) -> void: _use(world, load("res://scripts/loot/carried_weight523.gd").new())

static func _use(world: Node, bag: RefCounted) -> void:
	for property: Dictionary in world.carried_weight.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE: bag.set(property.name, world.carried_weight.get(property.name))
	world.carried_weight = bag
	world._update_hud()

func total(_bag: Dictionary, _index: Dictionary) -> int: return 0
