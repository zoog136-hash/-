extends SceneTree
## Tables read rarely are kept packed: the ServerLimit rows of the card rules
## (packed_server_limits.gd), the shop's relation tables (packed_relation_rows.gd)
## and the cooked effect index (cooked_actor_store.gd). Each packed form answers
## exactly like the full one: on made-up rows always, on the original tables
## when they are installed.
##   godot --headless --path . --script res://tests/packed_rare_tables_test.gd -- --source523-pack=<root> --cooked-index=<cooked actor root>
const FULL = preload("res://scripts/cards/source_collection_conditions.gd")
const INPUT = preload("res://scripts/shop/source523_shop_input.gd")
const CATALOG = preload("res://scripts/shop/source523_shop_catalog.gd")
const RUNTIME = preload("res://scripts/shop/source523_shop_runtime.gd")
const ROWS = preload("res://scripts/shop/packed_relation_rows.gd")
const PROFILE = preload("res://scripts/loot/current523_server_profile.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const EFFECTS = preload("res://scripts/resources/current523_source_effect_selection.gd")
const AWAKENING = preload("res://scripts/resources/current523_source_awakening_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
# Last: in another order the engine reports these scripts as still in use at exit.
const LIMITS = preload("res://scripts/cards/packed_server_limits.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("PACKED_RARE_TABLES_FAIL: ", label)
	return ok

## Same values, number types and key order.
static func same(a: Variant, b: Variant) -> bool:
	return var_to_bytes(a) == var_to_bytes(b)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	limits_synthetic()
	relics()
	policy_choices(synthetic_limits(), "made-up")
	relations_synthetic()
	effect_index_synthetic()
	var ran: bool = PRESENCE.definitions()
	if ran:
		limits_same(SOURCE.rows("ServerLimit"), "original ServerLimit", true)
		policy_choices(SOURCE.rows("ServerLimit"), "original")
		relations_original()
	var cooked: bool = effect_index_original()
	print("PACKED_RARE_TABLES_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "cooked_index":cooked}, ran, "original ServerLimit and shop relation tables")))
	quit(0 if failures.is_empty() else 1)

func full_servers(full: RefCounted) -> Dictionary:
	var result: Dictionary = {}
	for group: Array in full.profiles.values():
		for row: Dictionary in group: result[row.ServiceRegionCode + "|" + str(int(row.WorldNo))] = [row.ServiceRegionCode, row.WorldNo]
	return result

func limits_same(rows: Array, label: String, packs: bool) -> void:
	var before: PackedByteArray = var_to_bytes(rows)
	var full := FULL.new()
	full.configure(rows)
	var packed := LIMITS.new()
	packed.configure(rows)
	check(var_to_bytes(rows) == before, label + ": the caller's rows are left alone")
	check(packed.profiles.is_empty() == packs, label + (": packed" if packs else ": kept whole"))
	var contexts: Array = [{}, {"source_snapshot":"base508", "ServiceRegionCode":"", "WorldNo":1}, {"source_snapshot":"patch523", "ServiceRegionCode":"none", "WorldNo":1.0}, {"source_snapshot":"patch523", "ServiceRegionCode":"KR", "WorldNo":1}, {"source_snapshot":"patch523", "ServiceRegionCode":"KR", "WorldNo":4294967297}]
	var servers: Dictionary = full_servers(full)
	for key: String in servers: contexts.append({"source_snapshot":"base508", "ServiceRegionCode":servers[key][0], "WorldNo":servers[key][1]})
	var ids: Array = full.profiles.keys() + [0, -1, 999999937, 4294967296 + int((full.profiles.keys() + [1])[0])]
	var unequal: int = 0
	# Every set on the edge contexts, and on servers spread over the list.
	for at: int in ids.size():
		for turn: int in contexts.size():
			if turn >= 5 and contexts.size() > 40 and (turn + at) % 7 != 0: continue
			if not same(packed.evaluate(ids[at], contexts[turn]), full.evaluate(ids[at], contexts[turn])): unequal += 1
	check(unequal == 0, "%s: %d sets answer as the full rows (%d differ)" % [label, ids.size(), unequal])
	var listed: Dictionary = {}
	for row: Dictionary in packed.servers(): listed[row.ServiceRegionCode + "|" + str(int(row.WorldNo))] = [row.ServiceRegionCode, row.WorldNo]
	var names: Array = listed.keys()
	var wanted: Array = servers.keys()
	names.sort()
	wanted.sort()
	check(names == wanted and wanted.all(func(key: String) -> bool: return same(listed[key], servers[key])), label + ": the same servers to choose from, with their number type")

static func limit(id: Variant, set_id: Variant, region: Variant, world_no: Variant) -> Dictionary:
	return {"ID":id, "ServerLimitSetID":set_id, "ServiceRegionCode":region, "WorldNo":world_no}

static func synthetic_limits() -> Array:
	var rows: Array = []
	for at: int in 400: rows.append(limit(float(1000 - at), float((at * 7) % 23), ["KR", "TW", "JP"][at % 3], float(at % 11)))
	return rows

func limits_synthetic() -> void:
	limits_same(synthetic_limits(), "interleaved sets", true)
	limits_same([], "no rows", true)
	limits_same([limit(5, 3, "KR", 1), limit(4, 3, "KR", 1)], "the first of two equal servers", true)
	limits_same([limit(5, 3, "KR", 1), limit(4, 3, "KR", 1.0)], "two number types", false)
	limits_same([limit(5000000000, 3, "KR", 1)], "a huge ID", false)
	limits_same([limit(5, 3, "KR", 1), limit(6, 3, "KR", 1.5)], "a broken world number", false)
	limits_same([limit(2147483648, 3, "KR", 1)], "one past 32 bits", false)
	limits_same([limit(-INF, 3, "KR", 1)], "an endless ID", false)
	limits_same([limit(2147483647, 2147483647, "KR", 2147483647.0), limit(-2147483647, 2147483647, "KR", -1.0)], "the largest numbers", true)
	var again := LIMITS.new()
	again.configure([limit(5000000000, 3, "KR", 1)])
	again.configure([limit(7, 4, "KR", 1)])
	check(again.evaluate(3, {}).status == "definition_missing" and again.evaluate(4, {}).status == "context_missing" and again.profiles.is_empty(), "new rows replace whole ones")
	again.configure([])
	check(again.evaluate(4, {}).status == "definition_missing" and again.servers().is_empty(), "and packed ones")

class PolicyOwner extends RefCounted:
	var core: RefCounted = load("res://scripts/cards/native_collection_rules.gd").new()
	var policy_values: Dictionary = {}
	var policy_problem: String = ""
	var selected: Dictionary = {}
	func source_server_context() -> Dictionary: return selected

## The server list of the policy window: the same labels, and the same context
## (it goes into the save) behind each.
func policy_choices(rows: Array, label: String) -> void:
	var full := FULL.new()
	full.configure(rows)
	var wanted: Dictionary = {}
	for group: Array in full.profiles.values():
		for row: Dictionary in group:
			var context: Dictionary = {"source_snapshot":"base508", "ServiceRegionCode":row.ServiceRegionCode, "WorldNo":row.WorldNo}
			if FULL.valid_context(context): wanted[str(row.ServiceRegionCode) + " · " + str(int(row.WorldNo))] = context
	var labels: Array = wanted.keys()
	labels.sort()
	var owner := PolicyOwner.new()
	for spec: Dictionary in load("res://scripts/cards/collection_policy.gd").SPECS: owner.policy_values[spec.key] = spec.get("min", 0)
	owner.selected = wanted[labels[2]]
	owner.core.conditions.configure(rows)
	var view: Window = load("res://scripts/ui/collection_policy_view.gd").new()
	root.add_child(view)
	view.configure(owner)
	var choice: OptionButton = view.server_profile
	var equal: bool = choice.item_count == labels.size() + 1 and choice.selected == 3
	for at: int in labels.size():
		if equal and (choice.get_item_text(at + 1) != labels[at] or not same(choice.get_item_metadata(at + 1), wanted[labels[at]])): equal = false
	check(equal, "%s: the policy window offers the same %d servers" % [label, labels.size()])
	view.free()

func relics() -> void:
	var levels := GDScript.new()
	levels.source_code = "extends RefCounted\nstatic var _rules: Dictionary = {}\nstatic var _conditions = preload(\"res://scripts/cards/source_collection_conditions.gd\").new()\n"
	check(levels.reload() == OK, "stand-in relic rules")
	levels.set("_rules", {"ok":true, "server_rows":[limit(5.0, 3.0, "KR", 1.0)]})
	LIMITS.pack_relics(levels)
	var conditions: RefCounted = levels.get("_conditions")
	var korea: Dictionary = {"source_snapshot":"patch523", "ServiceRegionCode":"KR", "WorldNo":1}
	check(conditions.get_script() == LIMITS and conditions.evaluate(3, korea).get("matched_source_row_id") == 5, "rules loaded before are packed")
	check((levels.get("_rules") as Dictionary).server_rows.is_empty(), "their second copy is released")
	LIMITS.pack_relics(levels)
	check(is_same(levels.get("_conditions"), conditions), "a second world keeps the packed ones")
	var newer: Array = [limit(6.0, 4.0, "KR", 1.0)]
	conditions.configure(newer)
	check(newer.is_empty() and conditions.evaluate(4, korea).status == "eligible" and conditions.evaluate(3, korea).status == "definition_missing", "a later load packs its own rows")
	var odd: Array = [limit(6.0, 4.0, "KR", 1.5)]
	conditions.configure(odd)
	check(odd.size() == 1, "rows kept whole are left where they are")
	# The real rules take it, too (their static variables are set by name).
	var real: GDScript = load("res://scripts/cards/relic_spell_levels.gd")
	var own: RefCounted = real._conditions
	LIMITS.pack_relics(real)
	check(real._conditions.get_script() == LIMITS, "the relic rules hold packed conditions")
	real._conditions = own
	levels.set("_conditions", null)

## One staged model of made-up tables: every table the input requires, the
## relation tables with rows.
func staged(script: GDScript, tables: Dictionary) -> RefCounted:
	var model: RefCounted = script.new()
	var all: Dictionary = {}
	var provenance: Dictionary = {}
	for table: String in INPUT.REQUIRED_TABLES:
		all[table] = tables.get(table, [])
		provenance[table] = {"packed_rows":all[table].size()}
	check(model._stage(all, provenance, "0".repeat(64), {"kind":"test"}), "staged: " + str(model.error))
	return model

func relations_synthetic() -> void:
	var tables: Dictionary = {"ServerLimit":[], "CurrencyUnitClass":[], "MarketPurchaseProduct":[], "MarketDisplay":[]}
	for at: int in 300:
		tables.ServerLimit.append({"ID":float(900 - at), "ServerLimitSetID":float(at % 7), "WorldNo":float(at % 5), "ServiceRegionCode":["KR", "TW"][at % 2]})
		tables.CurrencyUnitClass.append({"ForGive":at % 3 == 0, "ID":at, "CurrencyID":float(at / 4), "UnitID":4.0, "ClassID":float(at), "ConsumePriority":-1.0})
		tables.MarketPurchaseProduct.append({"MarketPurchaseID":float((at * 13) % 31), "MarketProductID":float(at)})
		tables.MarketDisplay.append({"ID":float(at), "PurchaseID":float(at % 9), "DisplayIndex":5000000000.0 if at == 150 else 1.0})
	var full: RefCounted = staged(INPUT, tables)
	var packed: RefCounted = staged(CATALOG, tables)
	relations_same(full, packed, "made-up")
	var names: Array = packed._packed.keys()
	names.sort()
	check(names == ["CurrencyUnitClass", "MarketPurchaseProduct", "ServerLimit"], "a table with a huge number keeps its old form: " + str(names))
	# One more row that does not fit: still the same answers, in the old form.
	tables.MarketPurchaseProduct.append({"MarketPurchaseID":3.0, "MarketProductID":1.0, "Extra":true})
	tables.CurrencyUnitClass.append({"ForGive":true, "ID":-0.0, "CurrencyID":1.0, "UnitID":4.0, "ClassID":1.0, "ConsumePriority":1.0})
	tables.CurrencyUnitClass.pop_front()
	var mixed: RefCounted = staged(CATALOG, tables)
	relations_same(staged(INPUT, tables), mixed, "uneven")
	check(mixed._packed.keys() == ["ServerLimit"], "uneven rows are not packed: " + str(mixed._packed.keys()))
	check(ROWS.pack([], "A", {}) == null and ROWS.pack([{"A":1.0}], "B", {}) == null and ROWS.pack([{"A":-0.0}], "A", {}) == null and ROWS.pack([{"A":1.0, "B":null}], "A", {}) == null and ROWS.pack([{"A":1.0, "ID":2.0}], "A", {"2":{"A":1.0, "ID":2.0}}) == null, "what does not fit is refused")
	# A broken table fails as before and keeps the loaded model.
	var broken: RefCounted = staged(CATALOG, {"ServerLimit":tables.ServerLimit})
	check(not broken._activate({"ServerLimit":[{"ServerLimitSetID":"x"}]}.merged(_empty_joins()), {}, "1", {}, {}) and not broken.error.is_empty() and broken._related("ServerLimit", 3).size() > 0, "a broken table is refused and changes nothing")
	# The runtime keeps its answer per set for packed rows only.
	var runtime := RUNTIME.new()
	runtime.catalog = packed
	for set_id: int in [0, 3, 6, 77]:
		for server: Array in [["KR", 1], ["TW", 4], ["JP", 1]]:
			var own: Array = full._related("ServerLimit", set_id)
			for turn: int in 2: check(runtime._server_set_allows(set_id, server[0], server[1]) == PROFILE.rows_allow(own, server[0], server[1]), "set %d on %s %d" % [set_id, server[0], server[1]])
	check(runtime._server_allowed.size() == 9 and packed.server_limits_packed(3) and not packed.server_limits_packed(77), "three known sets on three servers are remembered: %d" % runtime._server_allowed.size())

static func _empty_joins() -> Dictionary:
	var result: Dictionary = {}
	for table: String in INPUT.JOINS: result[table] = []
	return result

func relations_same(full: RefCounted, packed: RefCounted, label: String) -> void:
	for table: String in INPUT.JOINS:
		var rows: Array = full.rows(table)
		check(same(packed.rows(table), rows), "%s %s: the same rows in order, with their types" % [label, table])
		var field: String = INPUT.JOINS[table]
		var ids: Dictionary = {-987654:true, 4294967297:true}
		for row: Dictionary in rows: ids[int(row[field])] = true
		var unequal: int = 0
		for id: int in ids:
			var wanted: PackedByteArray = var_to_bytes(full._related(table, id))
			if var_to_bytes(packed._related(table, id)) != wanted or var_to_bytes(packed._link_rows(table, id)) != wanted or var_to_bytes(packed._definition_related(table, field, id)) != wanted: unequal += 1
		check(unequal == 0, "%s %s: %d groups equal (%d differ)" % [label, table, ids.size(), unequal])
		unequal = 0
		for id: int in [-1, 4294967297] + range(0, 40): if not same(packed.record(table, id), full.record(table, id)): unequal += 1
		for row: Dictionary in rows: if row.has("ID") and not same(packed.record(table, int(row.ID)), full.record(table, int(row.ID))): unequal += 1
		check(unequal == 0, "%s %s: each record equals (%d differ)" % [label, table, unequal])
		if rows.is_empty(): continue
		var key: int = int(rows[0][field])
		packed._related(table, key)[0]["changed"] = true
		check(same(packed._related(table, key), full._related(table, key)), "%s %s: reads are copies" % [label, table])

func relations_original() -> void:
	var packed: RefCounted = CATALOG.session()
	if not check(packed.available(), "the original shop model loads: " + str(packed.error)): return
	check(packed._packed.size() == INPUT.JOINS.size(), "all original relation tables are packed: " + str(packed._packed.keys()))
	var full := INPUT.new()
	check(full.load_original(), "the full form loads: " + str(full.error))
	relations_same(full, packed, "original")

## The installed index, fresh from its file and compacted in small turns.
func cooked(sha: String, full: Dictionary, label: String) -> Dictionary:
	STORE._effect_index_root = "-"
	var loaded: Dictionary = STORE.effect_index(sha)
	check(same(loaded, full), label + ": whole right after the read")
	var turns: int = 0
	var unequal: int = 0
	while STORE.compact_effect_index_step(1):
		turns += 1
		# Half done it answers the same.
		for key: String in ["sprite:%d" % (turns * 7), (full.excluded.keys() + ["sprite:1"])[turns % (full.excluded.size() + 1)]]:
			if not same(EFFECTS._cooked_action(full, int(key.trim_prefix("sprite:")), -1), EFFECTS._cooked_action(STORE.effect_index(sha), int(key.trim_prefix("sprite:")), -1)): unequal += 1
	check(unequal == 0 and turns > 20, "%s: the same answers in all %d turns (%d differ)" % [label, turns, unequal])
	check(STORE._compact_left.is_empty() and STORE._compact_lists.is_empty(), label + ": nothing is held afterwards")
	return loaded

func effect_index_same(full: Dictionary, compact: Dictionary, label: String) -> void:
	check(full.keys() == compact.keys() and same(full.domains, compact.domains) and same(full.compiled, compact.compiled), label + ": the same action lists in order")
	check(full.excluded.keys() == compact.excluded.keys(), label + ": the same excluded sprites")
	var unequal: int = 0
	var packed: int = 0
	for key: String in full.excluded:
		if compact.excluded[key] is PackedByteArray: packed += 1
		if not same(full.excluded[key], STORE.excluded_row(compact, key)) or not same(full.excluded[key], STORE.excluded_row(full, key)): unequal += 1
	check(unequal == 0 and packed == full.excluded.size(), "%s: each refusal's row is the same (%d differ, %d packed)" % [label, unequal, packed])
	unequal = 0
	for key: String in full.domains.keys() + full.excluded.keys() + ["sprite:-5"]:
		var sprite: int = int(key.trim_prefix("sprite:"))
		if not same(EFFECTS._cooked_action(full, sprite, -1), EFFECTS._cooked_action(compact, sprite, -1)) or not same(EFFECTS._cooked_action(full, sprite, 3), EFFECTS._cooked_action(compact, sprite, 3)) or not same(AWAKENING._cooked_roles(full, sprite), AWAKENING._cooked_roles(compact, sprite)): unequal += 1
	check(unequal == 0, "%s: every sprite is selected as before (%d differ)" % [label, unequal])

func effect_index_synthetic() -> void:
	var sha: String = "ab".repeat(32)
	var folder: String = OS.get_cache_dir().path_join("twilight_packed_rare_tables_test")
	var index: Dictionary = {"format":STORE.EFFECT_INDEX_FORMAT, "manifest_sha256":sha, "domain_basis":"test", "domains":{}, "compiled":{}, "excluded":{}}
	for at: int in 500:
		index.domains["sprite:%d" % at] = PackedInt32Array(range(at % 5))
		if at % 4: index.compiled["sprite:%d" % at] = PackedInt32Array(range(at % 3))
	for at: int in range(490, 520): index.excluded["sprite:%d" % at] = {"dummy":true, "sprite":at, "files":["a", "b"], "ratio":1.0}
	check(STORE.write_effect_index(folder.path_join(FORMAT.FORMAT_TAG).path_join(STORE.EFFECT_INDEX), index) == OK, "made-up index written")
	STORE.root_override = folder
	STORE._root_known = false
	var compact: Dictionary = cooked(sha, index, "made-up index")
	effect_index_same(index, compact, "made-up index")
	check(is_same(compact.domains["sprite:9"], compact.domains["sprite:4"]), "equal lists are one")
	# A read that replaces a half-done one starts anew; a reset forgets it.
	STORE._effect_index_root = "-"
	STORE.effect_index(sha)
	STORE.compact_effect_index_step(1)
	STORE._effect_index_root = "-"
	check(same(STORE.effect_index(sha), index) and STORE._compact_left.size() == 3 and STORE._compact_lists.is_empty(), "another read starts anew")
	STORE.compact_effect_index_step(1)
	STORE._effect_index_root = "-"
	STORE.root_override = "res://nowhere"
	STORE._root_known = false
	check(STORE.effect_index(sha).is_empty() and not STORE.compact_effect_index_step(), "no index, no work")
	STORE.root_override = ""
	STORE._root_known = false
	STORE._effect_index_root = "-"

func effect_index_original() -> bool:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--cooked-index="): STORE.root_override = argument.trim_prefix("--cooked-index=")
	STORE._root_known = false
	var path: String = STORE.root().path_join(STORE.EFFECT_INDEX)
	if STORE.root().is_empty() or not FileAccess.file_exists(path): return false
	var raw: Variant = bytes_to_var(STORE.zstd_frame_bytes(FileAccess.get_file_as_bytes(path), 256 * 1024 * 1024))
	if not check(raw is Dictionary, "the cooked index is read"): return false
	var sha: String = str(raw.manifest_sha256)
	effect_index_same(raw, cooked(sha, raw, "cooked index"), "cooked index")
	STORE._effect_index_root = "-"
	return true
