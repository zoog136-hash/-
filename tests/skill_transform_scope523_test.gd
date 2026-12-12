extends SceneTree
## TWILIGHT_PATCH523_CONTENT=<approved source.zip> godot --headless --path . --script res://tests/skill_transform_scope523_test.gd
## No character, inventory or combat simulation is needed for the row comparison.
const SOURCE = preload("res://scripts/skills/player_skills523.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const CATALOG = preload("res://scripts/skills/skill_catalog.gd")

class Host extends Node:
	var job_class := "A"
	var equipped_items := {}
	var item_instances := {}
	var grants := []
	func current523_land_rule(_name: String) -> Array:
		return grants

var checks := 0
var failed := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		printerr("SKILL_TRANSFORM_FAIL ", label)

func _initialize() -> void:
	run.call_deferred()

func check_scope() -> void:
	var host := Host.new()
	var catalog := CATALOG.new()
	catalog.world = host
	catalog.source523.equip_spell_items = {100:[25]}
	catalog.records = [
		{"id":"foreign","class":"B"}, {"id":"learned","class":"A"},
		{"id":"gear","class":"A","equipment_spell523":100}, {"id":"zone","class":"A","map_spell523":101}]
	catalog.learned = {"foreign":1}
	var scope := catalog.possible_owned_records()
	check(scope.size() == 2 and not catalog.owned(scope[0]) and not catalog.owned(scope[1]), "only potential grants")
	host.equipped_items = {"weapon":{"source_item_class_id":25}}
	host.grants = [101]
	check(is_same(scope, catalog.possible_owned_records()) and catalog.owned(scope[0]) and catalog.owned(scope[1]), "live gear and Land grants")
	host.equipped_items.clear()
	host.grants.clear()
	check(not catalog.owned(scope[0]) and not catalog.owned(scope[1]), "grant removal")
	catalog.learned.learned = 1
	var learned := catalog.possible_owned_records()
	check(not is_same(scope, learned) and learned.size() == 3 and catalog.owned(learned[0]), "learning invalidates candidates")
	host.job_class = "B"
	var changed := catalog.possible_owned_records()
	check(changed.size() == 1 and changed[0].id == "foreign", "class switch invalidates candidates")
	host.free()

func run() -> void:
	check_scope()
	var model := SOURCE.new()
	var all_owned := func(_id: String) -> bool: return true
	var empty: Array[Dictionary] = []
	check(model.transformed_effect(120712, all_owned, empty) == 120712, "no bindings")
	if ROWS.not_installed():
		print("SKILL_TRANSFORM_SCOPE partial: original rows unavailable, checks=", checks, " failures=", failed)
		quit(failed)
		return
	model.configure_arguments()
	if model.profiles.is_empty():
		printerr("SKILL_TRANSFORM_FAIL no verified profiles")
		quit(1)
		return
	# Binding order wins even if a catalog enumerates in the opposite order.
	var raw := SOURCE.new()
	raw.bindings = model.bindings
	var expected: Dictionary = raw.source_transforms()
	var reversed: Array[Dictionary] = []
	for id: String in model.bindings.skills: reversed.append({"id":id})
	reversed.reverse()
	var actual: Dictionary = model.source_transforms(reversed)
	check(not expected.is_empty() and actual == expected and actual.keys() == expected.keys(), "all direct and prepared edges, including tie order")
	for from: int in expected:
		check(model.transformed_effect(from, all_owned, reversed) == raw.transformed_effect(from, all_owned), "chain %d" % from)
	var impact := "lmref_4460f363814d0aef"
	var halphas := "lmref_42430b8b7121347d"
	var candidates: Array[Dictionary] = [{"id":halphas}, {"id":impact}, {"id":"not_bound"}]
	var active := {impact:true}
	var owns := func(id: String) -> bool: return active.has(id)
	check(model.transformed_effect(122992, owns, empty) == 122992, "empty scope is not the entire catalog")
	check(model.transformed_effect(122992, owns, candidates) == 64163, "scope replacement")
	var memo: Dictionary = model.source_transforms(candidates)
	active[halphas] = true
	check(model.transformed_effect(122992, owns, candidates) == 123142, "live grant")
	check(model.source_attack_multiple(123142) == 4 and is_same(memo, model.source_transforms(candidates)), "one hit lookup preserves scoped memo")
	active.erase(impact)
	check(model.transformed_effect(122992, owns, candidates) == 122992, "lost grant blocks chain")
	check(model.transformed_effect(120712, all_owned, candidates) == 120712, "unrelated transforms absent")
	check(model.transformed_effect(120712, all_owned, reversed) == 77761, "replacement scope resolves upgraded arrow")
	var previous: Dictionary = model.source_transforms(reversed)
	ROWS.reset()
	check(model.source_transforms(reversed) == expected and not is_same(previous, model.source_transforms(reversed)), "reopened archive invalidates edges")
	print("SKILL_TRANSFORM_SCOPE ", JSON.stringify({"checks":checks,"failures":failed,"bindings":reversed.size(),"sources":expected.size()}))
	quit(1 if failed else 0)
