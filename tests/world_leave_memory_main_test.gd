extends SceneTree
## Leaving for the character list and coming back loads the world again. Caches
## in static variables outlive a world: the name index kept one whole item
## catalog more per entry, others held the old tables until the next world was
## loaded. Actual Main: after it is gone, no static variable of a loaded script
## reaches its item tables, its bag or its physical items, and the next world
## reads the same answers.
const QA = preload("res://tests/qa_class_selection.gd")
const LOOKUP = preload("res://scripts/catalog_item_lookup.gd")
const SHARING = preload("res://scripts/resources/kept_table_sharing.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const CASH = preload("res://scripts/shop/source523_cash_packages.gd")
const LEGACY = preload("res://scripts/loot/legacy_item_migration523.gd")
## Deep enough for a table in a list of entries in a cache.
const DEPTH: int = 5
var checks: int = 0
var failures: Array[String] = []
## [table, its name] of the world that was left.
var old: Array = []
var seen: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WORLD_LEAVE_MEMORY_FAIL: ", label)

func _initialize() -> void:
	run.call_deferred()

func scripts(folder: String, out: Array) -> void:
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"): out.append(folder + "/" + file)
	for inner: String in DirAccess.get_directories_at(folder): scripts(folder + "/" + inner, out)

## Name of the old table that `value` is or holds, "" for none.
func reach(value: Variant, depth: int) -> String:
	if value is Object:
		if not is_instance_valid(value) or value is Node or value is Script or value.get_script() == null or seen.has(value.get_instance_id()): return ""
		seen[value.get_instance_id()] = true
		for property: Dictionary in value.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				var found: String = reach(value.get(property.name), depth + 1)
				if not found.is_empty(): return found
		return ""
	if not (value is Dictionary or value is Array) or value.is_empty(): return ""
	for row: Array in old:
		if typeof(row[0]) == typeof(value) and is_same(row[0], value): return row[1]
	# A table of plain rows by name or ID is no holder of tables.
	if depth >= DEPTH or value.size() > 3000: return ""
	for child: Variant in (value.values() if value is Dictionary else value):
		if child is Object or child is Dictionary or child is Array:
			var found: String = reach(child, depth + 1)
			if not found.is_empty(): return found
	return ""

func holders() -> Array:
	var paths: Array = []
	scripts("res://scripts", paths)
	var statics := RegEx.create_from_string("(?m)^static var (\\w+)")
	var out: Array = []
	seen = {}
	for path: String in paths:
		if not ResourceLoader.has_cached(path): continue
		var script: Script = load(path)
		for found: RegExMatch in statics.search_all(FileAccess.get_file_as_string(path)):
			var table: String = reach(script.get(found.get_string(1)), 0)
			if not table.is_empty(): out.append("%s.%s <- %s" % [path.get_file(), found.get_string(1), table])
	return out

func enter() -> Node:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -1e9
	check(QA.enter_game(world, "기사"), "actual Main entry")
	if not world.CURRENT523_DEFINITION_ROWS.verified_key().is_empty(): await QA.wait_for_aden_source(self, world)
	for i: int in 6: await process_frame
	return world

## What play asks of the caches.
func use(world: Node) -> Array:
	var items: Array = world.catalog_db["아이템"]
	var name: String = str(items[items.size() / 2].name)
	SHARING.step(world, 200)
	var catalog: Dictionary = world.loot_catalog
	var unique: Variant = catalog.get("patch523_by_name")
	if unique is Dictionary and not unique.is_empty(): DROPS._catalog_index(unique, "source")
	CASH._exact_owner(items, int(items[0].get("source_item_class_id", 0)))
	var index: Dictionary = LEGACY.name_index(world)
	return [LOOKUP.first_by_name(items, name).duplicate(true), LOOKUP.first_by_name(items, "없는 아이템"), index.size(), items.size()]

func run() -> void:
	var answers: Array = []
	for turn: int in 3:
		var world: Node = await enter()
		answers.append(use(world))
		check(answers[0] == answers[-1], "visit %d answers alike" % turn)
		check(not LOOKUP._indexed_sources.is_empty(), "the caches are in use")
		old = [[world.catalog_db["아이템"], "catalog_db"], [world.catalog_item_by_source_id, "catalog_item_by_source_id"], [world.loot_catalog, "loot_catalog"],
			[world.inventory, "inventory"], [world.item_instances, "item_instances"]]
		var unique: Variant = world.loot_catalog.get("patch523_by_name")
		if unique is Dictionary and not unique.is_empty(): old.append([unique, "loot_catalog by name"])
		old = old.filter(func(row: Array) -> bool: return not row[0].is_empty())
		if turn == 0: check(not holders().is_empty(), "the walk finds what holds them while the world is there")
		var id: int = world.get_instance_id()
		world.queue_free()
		world = null
		for i: int in 4: await process_frame
		check(not is_instance_id_valid(id), "the world is gone")
		var kept: Array = holders()
		check(kept.is_empty(), "visit %d: nothing keeps its tables (%s)" % [turn, kept])
		check(SHARING._stack.is_empty() and SHARING._rows.is_empty() and LOOKUP._indexed_sources.is_empty(), "no index and no unfinished work is left")
		old = []
	print("WORLD_LEAVE_MEMORY_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
