extends SceneTree
## item_possession523.lands() resolves each carried ItemClass's original
## definition once per definition-cache generation instead of every carried
## physical's full description every second; only classes that name an
## IsPossession IgnoreNoTeleport Land take the exact per-record check.
const POSSESSION = preload("res://scripts/loot/item_possession523.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")

class FakeWorld extends Node:
	var item_instances: Dictionary = {}

var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("POSSESSION_LANDS_PER_CLASS_FAIL: ", label)

func _initialize() -> void:
	var world := FakeWorld.new()
	for i: int in 40:
		world.item_instances["u%d" % i] = {"name": "n%d" % (i % 5), "record": {"source_m_native_item": true, "source_item_class_id": 900000 + (i % 5)}}
	world.item_instances["plain"] = {"name": "plain", "record": {"name": "plain"}}
	var possession = POSSESSION.new()
	possession.configure(world)
	check(possession.lands().is_empty(), "classes naming no Land add none")
	check(possession._class_lands.size() == 5, "one definition read per carried class, not per physical")
	check(possession._class_lands_generation == ROWS.cache_generation(), "kept for the current definition generation")
	possession._checked_ms = -100000
	possession._class_lands[900000] = false
	possession._class_lands_generation = ROWS.cache_generation() - 1
	possession.lands()
	check(possession._class_lands_generation == ROWS.cache_generation() and possession._class_lands.size() == 5, "a new definition generation rebuilds the per-class answers")
	var source: String = FileAccess.get_file_as_string("res://scripts/loot/item_possession523.gd")
	check(source.find("if not _class_has_lands(") < source.find("D.item_definition(record)"), "the exact per-record check runs only for classes that name a Land")
	world.free()
	print("POSSESSION_LANDS_PER_CLASS_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
