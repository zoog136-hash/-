extends SceneTree
## skill_catalog.gd stores each record as prepare_source_direct() leaves it
## (bake "skill_source_direct523") and reads it back on later starts. On the
## actual Main: a catalog built without the bake, one that builds and writes
## it, and one that reads it back hold exactly the same records (values and key
## order), name/ID indexes and relations.
const QA = preload("res://tests/qa_class_selection.gd")
const CATALOG = preload("res://scripts/skills/skill_catalog.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("SKILL_SOURCE_DIRECT_BAKE_FAIL ", label)

func _initialize() -> void: call_deferred("run")

func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b): return false
	if a is Dictionary:
		if (a as Dictionary).keys() != (b as Dictionary).keys(): return false
		for key: Variant in a:
			if not _same(a[key], b[key]): return false
		return true
	if a is Array:
		if (a as Array).size() != (b as Array).size(): return false
		for index: int in (a as Array).size():
			if not _same(a[index], b[index]): return false
		return true
	return a == b

func _build(world: Node) -> RefCounted:
	var catalog: RefCounted = CATALOG.new()
	catalog.configure(world)
	return catalog

func run() -> void:
	var world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	QA.enter_game(world)
	for frame: int in range(5): await process_frame
	CATALOG.source_direct_bake_enabled = false
	var reference: RefCounted = _build(world)
	check(reference.source_direct_from == "off" and reference.records.size() > 100, "reference catalog computed without the bake (%d records)" % reference.records.size())
	CATALOG.source_direct_bake_enabled = true
	BAKE.clear(CATALOG.SOURCE_DIRECT_BAKE)
	var built: RefCounted = _build(world)
	var keyed: bool = built.source_direct_from != "off"
	var baked: RefCounted = _build(world) if keyed else null
	if keyed:
		check(built.source_direct_from == "built", "first catalog computes and writes the bake")
		check(baked.source_direct_from == "baked", "next catalog reads the bake")
		for pair: Array in [["built", built], ["baked", baked]]:
			var other: RefCounted = pair[1]
			var differing: Array = []
			for index: int in reference.records.size():
				if index >= other.records.size() or not _same(reference.records[index], other.records[index]): differing.append(str(reference.records[index].get("id", index)))
			check(other.records.size() == reference.records.size() and differing.is_empty(), "%s records equal the computed ones %s" % [pair[0], str(differing.slice(0, 8))])
			check(_same(reference.by_name, other.by_name) and reference.by_id.keys() == other.by_id.keys(), pair[0] + " name and ID indexes equal")
			check(_same(reference.relations, other.relations), pair[0] + " relations equal")
			for id: Variant in other.by_id:
				if not is_same(other.by_id[id], other.records[other.records.find(other.by_id[id])]) and other.records.find(other.by_id[id]) < 0:
					check(false, pair[0] + " by_id points at a catalog record " + str(id)); break
	print("SKILL_SOURCE_DIRECT_BAKE_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "keyed": keyed, "records": reference.records.size()}))
	quit(0 if failures.is_empty() else 1)
