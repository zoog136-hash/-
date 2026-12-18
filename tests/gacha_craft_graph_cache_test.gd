extends SceneTree
## A crafting book's ItemData (희귀 제작 비법서 #754) carries its whole
## GachaCraft graph (GachaCraft 1: 1,703 outputs, ~8 MB). Each read rebuilt
## it (PC ~105 ms) and each drop admission walked it (PC 65-85 ms), in one
## frame (idle warm-up unit 149 ms, phone several hundred ms).
## current523_gacha_craft_data keeps a built graph per archive, frozen
## read-only, and builds it in slices (build_step); patch523_monster_drops
## keeps a kept graph's walked evidence and replays it (graph_evidence_step).
## Checks with the original definitions (--source523-pack):
## - describe() equals a fresh unkept build, built at once or in slices;
##   each call's top level is its own (calling_item_input stays with that
##   caller) and the kept nested data is read-only;
## - an item's admission with the kept graph equals the walk of an unfrozen
##   deep copy, item by item, also when something was found before the graph
##   (its exclusions are then not recorded) and when the caller added a key;
## - gacha_craft_ids() names the graphs describe() builds;
## - warm_item_step() warms a book in bounded slices and the item entry then
##   reads the kept graph.
##   godot --headless --path <repo> --script res://tests/gacha_craft_graph_cache_test.gd [-- --source523-pack=<root>]
const GRAPHS = preload("res://scripts/resources/current523_gacha_craft_data.gd")
const ITEMS = preload("res://scripts/resources/current523_item_data.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const BOOK := 754
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("GACHA_CRAFT_GRAPH_CACHE_FAIL: " + label)
	return ok

func _initialize() -> void: _run.call_deferred()

func _fresh_build(id: int, slice: int) -> Dictionary:
	var builder: Dictionary = GRAPHS._builder(id)
	while not GRAPHS._builder_step(builder, slice): pass
	return builder.result

func _reset() -> void:
	GRAPHS._graphs.clear()
	GRAPHS._pending = {}
	DROPS._graph_evidence.clear()
	DROPS._graph_walk = {}
	DROPS._warm_graph_ids.clear()

func _run() -> void:
	var source: String = FileAccess.get_file_as_string("res://scripts/resources/current523_gacha_craft_data.gd")
	check(source.contains("static func build_step(") and source.contains("make_read_only()"), "graphs are kept frozen and can be built in slices")
	if SOURCE.verified_key().is_empty() or SOURCE.row("ItemClass", BOOK).is_empty():
		evidence["runtime"] = "original definitions not installed: graph checks skipped"
		_finish(); return
	_reset()
	var ids: Array[int] = ITEMS.gacha_craft_ids(BOOK)
	check(ids.size() == 1, "the crafting book selects one GachaCraft graph: " + str(ids))
	if ids.is_empty(): _finish(); return
	var id: int = ids[0]
	var reference: Dictionary = _fresh_build(id, 0x7fffffff)
	var sliced: Dictionary = _fresh_build(id, 3)
	var outputs: int = 0
	for group: Dictionary in reference.groups: outputs += (group.outputs as Array).size()
	evidence["graph"] = {"id": id, "groups": (reference.groups as Array).size(), "outputs": outputs, "bytes": var_to_bytes(reference).size()}
	check(var_to_str(sliced) == var_to_str(reference), "a build in slices equals a build at once")
	var first: Dictionary = GRAPHS.describe(id)
	var second: Dictionary = GRAPHS.describe(id)
	check(var_to_str(first) == var_to_str(reference) and var_to_str(second) == var_to_str(reference), "describe() equals a fresh build, built and kept")
	check(not first.is_read_only() and not is_same(first, second) and (first.groups as Array).is_read_only() and is_same(first.groups, second.groups), "each caller has its own top level over the same read-only graph")
	first["calling_item_input"] = {"caller": 1}
	check(not GRAPHS.describe(id).has("calling_item_input"), "a caller's top-level key stays with that caller")
	# Built in slices through build_step: the same kept value.
	_reset()
	var slices: int = 0
	while not GRAPHS.build_step(id, 2000): slices += 1
	evidence["build_slices"] = slices
	check(slices > 1 and var_to_str(GRAPHS.describe(id)) == var_to_str(reference), "build_step builds the same graph over several slices")
	# Admission: replayed evidence equals the walk of an unfrozen copy.
	for item_id: int in [BOOK, 19423]:
		_reset()
		var detail: Dictionary = ITEMS.describe(item_id, false)
		var walked: Dictionary = DROPS._current_host_condition_admission(detail.duplicate(true))
		var replayed: Dictionary = DROPS._current_host_condition_admission(detail)
		var again: Dictionary = DROPS._current_host_condition_admission(ITEMS.describe(item_id, false))
		check(var_to_str(replayed) == var_to_str(walked) and var_to_str(again) == var_to_str(walked), "item %d: admission with the kept graph equals the full walk" % item_id)
	_reset()
	var book: Dictionary = ITEMS.describe(BOOK, false)
	var plain: Dictionary = book.duplicate(true)
	evidence["book_admission"] = {"reason": DROPS._current_host_condition_admission(plain).get("reason", ""), "evidence": DROPS._current_host_condition_admission(plain).get("evidence", []).size()}
	# Something found before the graph: the graph's exclusions are not kept.
	var early: Dictionary = {"zz_first": {"blockers": ["missing_source_reference:Test:1"]}}
	early.merge(book)
	var early_plain: Dictionary = {"zz_first": {"blockers": ["missing_source_reference:Test:1"]}}
	early_plain.merge(plain)
	var missing_a: Array = []; var excluded_a: Array = []
	var missing_b: Array = []; var excluded_b: Array = []
	DROPS._collect_item_reference_evidence(early_plain, [], missing_a, excluded_a)
	DROPS._collect_item_reference_evidence(early, [], missing_b, excluded_b)
	check(var_to_str(missing_a) == var_to_str(missing_b) and var_to_str(excluded_a) == var_to_str(excluded_b), "with an earlier finding the replay equals the walk")
	var clear_a: Array = []; var clear_ex_a: Array = []
	var clear_b: Array = []; var clear_ex_b: Array = []
	DROPS._collect_item_reference_evidence(plain, [], clear_a, clear_ex_a)
	DROPS._collect_item_reference_evidence(book, [], clear_b, clear_ex_b)
	evidence["walk"] = {"missing": clear_a.size(), "exclusions": clear_ex_a.size(), "with_earlier_missing": missing_a.size(), "with_earlier_exclusions": excluded_a.size()}
	check(var_to_str(clear_a) == var_to_str(clear_b) and var_to_str(clear_ex_a) == var_to_str(clear_ex_b), "without an earlier finding the replay equals the walk")
	# Interrupt both reading and the combined post-order walk. Keep the
	# identity of a partial graph as evidence that no second build ran.
	for during_walk: bool in [false, true]:
		_reset()
		var prepare := DROPS._walk_graph.bind(true)
		GRAPHS.build_step(id, 1, prepare)
		if during_walk:
			while not GRAPHS._pending.has("freeze") and not GRAPHS._pending.is_empty():
				GRAPHS.build_step(id, 1200, prepare)
		if not check(not GRAPHS._pending.is_empty(), "interrupted a private book"): break
		var partial: Dictionary = GRAPHS._pending.result
		check(GRAPHS.cached_graph(id) == null and DROPS._graph_evidence.is_empty(), "no partial result published")
		var current := GRAPHS.describe(id)
		check(is_same(current.groups, partial.groups) and GRAPHS._pending.is_empty(), "exact interrupted graph completed once")
		check(var_to_bytes(current) == var_to_bytes(reference), "one walk preserves every original output and its order")
		check(partial.is_read_only() and partial.groups[0].outputs[0].item_input.is_read_only(), "deeply frozen after resuming")
		var findings: Variant = DROPS._graph_evidence_for(current.groups)
		var miss: Array = []
		var excl: Array = []
		DROPS._collect_item_reference_evidence(current.duplicate(true), [], miss, excl)
		check(findings != null and findings.missing == miss and findings.exclusions == excl, "resumed evidence equals a fresh ordered traversal")
	# The warm-up: bounded slices, then the entry reads the kept graph.
	_reset()
	DROPS._definition_lru.erase(str(BOOK))
	DROPS._definition_ids.erase(str(BOOK))
	var units: int = 0
	while not DROPS.warm_item_step(BOOK, 2000) and units < 100000: units += 1
	evidence["warm_units"] = units
	check(units > 1 and GRAPHS.cached_graph(id) != null and DROPS._graph_evidence_for(GRAPHS.cached_graph(id).groups) != null, "warm_item_step keeps the graph and its walk over several units")
	_finish()

func _finish() -> void:
	print("GACHA_CRAFT_GRAPH_CACHE_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "evidence": evidence}))
	quit(0 if failures.is_empty() else 1)
