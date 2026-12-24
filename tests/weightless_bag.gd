extends "res://scripts/loot/carried_weight523.gd"
## A bag that weighs nothing, for suites that put far more material in the bag
## than anyone can carry: above 82% of the capacity the original refuses every
## attack and spell (rules523_weight_main_test covers that rule).

static func apply(world: Node) -> void:
	var weightless: RefCounted = load("res://tests/weightless_bag.gd").new()
	for property: Dictionary in world.carried_weight.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE: weightless.set(property.name, world.carried_weight.get(property.name))
	world.carried_weight = weightless
	world._update_hud()

func total(_bag: Dictionary, _index: Dictionary) -> int: return 0
