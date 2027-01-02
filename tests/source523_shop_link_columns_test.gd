extends SceneTree
## The shop model keeps its nine original relation tables (JOINS) packed
## (performance, 2026-12-10): one PackedByteArray of rows per table plus row
## positions per join key, instead of ~31,000 resident row Dictionaries. Every
## read must give the same rows, in the same order, as the original tables.
##   godot --headless --path . --script res://tests/source523_shop_link_columns_test.gd -- --source523-pack=<root>
const Catalog = preload("res://scripts/shop/source523_shop_catalog.gd")
const Definitions = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SHOP_LINK_COLUMNS_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var ran: bool = not Definitions.not_installed()
	if ran: _run()
	print("SHOP_LINK_COLUMNS_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "original shop relation tables")))
	quit(0 if failures.is_empty() else 1)

func _run() -> void:
	var session = Catalog.session()
	if not check(session.available(), "the original shop model loads: " + str(session.get("error"))): return
	for table: String in Catalog.JOINS:
		var field: String = Catalog.JOINS[table]
		var original: Array = Definitions.rows(table)
		evidence[table] = original.size()
		check(not original.is_empty(), table + " has original rows")
		# Packed, not resident Dictionaries.
		check((session._tables.get(table, [1]) as Array).is_empty() and session._join_offsets.has(table), table + " rows are packed")
		var all_packed: bool = true
		for group: Variant in (session._links.get(table, {}) as Dictionary).values():
			if not group is PackedInt32Array: all_packed = false
		check(all_packed, table + " groups hold row positions")
		# Since 2027-01-01 in columns (packed_relation_rows.gd), not row bytes.
		check(session._packed.has(table) and session._packed[table].size() == original.size() and not session._packed[table]._positions.is_empty(), table + " is kept in columns")
		check(session.rows(table) == original, table + ": rows() equals the original table, in order")
		var grouped: Dictionary = {}
		for row: Dictionary in original:
			var key: int = int(row[field])
			if not grouped.has(key): grouped[key] = []
			grouped[key].append(row)
		var same: bool = true
		for key: int in grouped:
			if session._related(table, key) != grouped[key] or session._definition_related(table, field, key) != grouped[key] or session._link_rows(table, key) != grouped[key]:
				same = false
				printerr("SHOP_LINK_COLUMNS_DIFF ", table, " ", key)
				break
		check(same, table + ": every join group equals its original rows, in order")
		check(session._related(table, -987654).is_empty(), table + ": an unknown key has no rows")
		# A read is a fresh copy: changing it leaves the model unchanged.
		if not grouped.is_empty():
			var key: int = grouped.keys()[0]
			var first: Array = session._related(table, key)
			first[0]["_changed"] = true
			check(session._related(table, key) == grouped[key], table + ": reads are copies")
		if original[0].has("ID"):
			var by_id: bool = true
			for row: Dictionary in original:
				if session.record(table, int(row.ID)) != row: by_id = false; break
			check(by_id, table + ": record(ID) equals the original row")
		# Another field than the join field still filters the original rows.
		for other: String in (original[0] as Dictionary).keys():
			if other == field or not (original[0][other] is int or original[0][other] is float): continue
			var value: int = int(original[0][other])
			var expected: Array = original.filter(func(row: Dictionary) -> bool: return Catalog._integer(row.get(other)) and int(row[other]) == value)
			check(session._definition_related(table, other, value) == expected, table + ": filter by " + other)
			break
	var market: Dictionary = session.market_offer(int(Definitions.rows("MarketPurchaseProduct")[0].MarketPurchaseID))
	check(not market.is_empty() and not (market.products as Array).is_empty(), "a market offer still lists its original products")
