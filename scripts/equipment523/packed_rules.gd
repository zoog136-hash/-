extends RefCounted
## The game pack's equipment rules in packed form (110 MB as Dictionaries, for
## tables of which a fight reads a few rows). Tables of equal flat rows are kept
## as columns, items and bonuses as packed rows; every other table and the rest
## of the pack stay as they are. Readers go through rule_rows.gd, which takes
## both forms. Main thread only: decoded rows are kept in between.
const PACKED_ROWS = preload("res://scripts/resources/packed_rows.gd")
## Large tables whose readers ask by column (rule_rows.gd matching()).
const TABLES: Array[String] = ["ItemClass", "Bonus", "AlchemyResult", "ItemBonus", "ItemBlessReinforcementBonus", "AlchemyItem", "ItemEquipSlot", "ItemInvokeReplacementBonus"]
const BINDING: String = "m523:item:"

## Rows of one shape: the same keys in the same order, each with one type.
class Columns:
	var names: Array = []
	## JSON numbers as PackedInt32Array (read back as float), whole numbers as
	## PackedInt64Array, flags as PackedByteArray, texts as PackedStringArray.
	var values: Array = []
	var count: int = 0

	## null when the rows would not read back byte for byte.
	static func of(source: Array) -> Columns:
		if source.is_empty() or not source[0] is Dictionary: return null
		var table := Columns.new()
		table.names = source[0].keys()
		table.count = source.size()
		for name: Variant in table.names:
			var column: Variant
			match typeof(source[0][name]):
				TYPE_FLOAT: column = PackedInt32Array()
				TYPE_INT: column = PackedInt64Array()
				TYPE_BOOL: column = PackedByteArray()
				TYPE_STRING: column = PackedStringArray()
				_: return null
			for row: Variant in source:
				if not row is Dictionary or typeof(row.get(name)) != typeof(source[0][name]): return null
				column.append(row[name])
			table.values.append(column)
		return table if var_to_bytes(table.rows()) == var_to_bytes(source) else null

	static func from_data(data: Variant) -> Columns:
		if not data is Array or data.size() != 2 or not data[0] is Array or not data[1] is Array or data[0].is_empty() or data[0].size() != data[1].size(): return null
		var table := Columns.new()
		table.names = data[0]
		table.values = data[1]
		for column: Variant in table.values:
			if typeof(column) not in [TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_STRING_ARRAY] or column.size() != table.values[0].size(): return null
		table.count = table.values[0].size()
		return table

	func row(at: int) -> Dictionary:
		var out: Dictionary = {}
		for index: int in names.size():
			var value: Variant = values[index][at]
			match typeof(values[index]):
				TYPE_PACKED_INT32_ARRAY: value = float(value)
				TYPE_PACKED_BYTE_ARRAY: value = value != 0
			out[names[index]] = value
		return out

	func rows() -> Array:
		var out: Array = []
		for at: int in count: out.append(row(at))
		return out

	## The numbers of a column, or null.
	func numbers(name: String) -> Variant:
		var at: int = names.find(name)
		return values[at] if at >= 0 and typeof(values[at]) in [TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY] else null

	## As the index of common.gd find(): the last row with the ID.
	func find(identity: int) -> Dictionary:
		var ids: Variant = numbers("ID")
		var at: int = ids.rfind(identity) if ids != null else -1
		return row(at) if at >= 0 and ids[at] == identity else {}

	## The rows, in order, with these numbers in these columns.
	func matching(equal: Dictionary, most: Dictionary, least: Dictionary) -> Array:
		var tests: Array = []
		for part: Array in [[equal, 0], [most, 1], [least, 2]]:
			for name: String in part[0]:
				var column: Variant = numbers(name)
				if column == null: return rows()
				tests.append([column, int(part[0][name]), part[1]])
		var out: Array = []
		var first: Variant = tests.pop_front()[0]
		var wanted: int = int(equal.values()[0])
		var at: int = first.find(wanted)
		while at >= 0:
			var fits: bool = first[at] == wanted
			for test: Array in tests:
				var value: int = test[0][at]
				if value != test[1] if test[2] == 0 else value > test[1] if test[2] == 1 else value < test[1]:
					fits = false
					break
			if fits: out.append(row(at))
			at = first.find(wanted, at + 1)
		return out

## Nested rows by ID. What was read stays decoded, so gear read on every hit
## costs a lookup as before; a crowded memory starts over.
class Kept:
	const LIMIT: int = 256
	var packed: RefCounted
	var kept: Dictionary = {}

	func size() -> int: return packed.size()

	func row(identity: int) -> Dictionary:
		var key: String = str(identity)
		var known: Variant = kept.get(key)
		if known != null: return known
		var value: Variant = packed.row(identity)
		if value == null: return {}
		if kept.size() >= LIMIT: kept = {}
		kept[key] = value
		return value

static func _kept(data: Variant) -> Kept:
	var types: Array = [TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_BYTE_ARRAY]
	if not data is Array or data.map(func(part: Variant) -> int: return typeof(part)) != types or data[0].size() != data[1].size() or data[0].size() != data[2].size(): return null
	var rows := Kept.new()
	rows.packed = PACKED_ROWS.new()
	rows.packed._ids = data[0]; rows.packed._place = data[1]; rows.packed._row_ends = data[2]
	rows.packed._group_ends = data[3]; rows.packed._data = data[4]
	return rows

## {"rules": all that stays plain, "columns", "kept", "bindings"}: plain data of
## a loaded pack for a bake. A table that does not fit stays in "rules".
static func data_of(pack: Dictionary) -> Dictionary:
	var rules: Dictionary = pack.duplicate()
	for key: String in ["_indexes", "_equipment523_set_cache"]: rules.erase(key)
	rules.tables = pack.tables.duplicate()
	var out: Dictionary = {"rules": rules, "columns": {}, "kept": {}, "bindings": []}
	for name: String in TABLES:
		var table: Columns = Columns.of(rules.tables[name]) if rules.tables.get(name) is Array else null
		if table == null: continue
		# The place stays: readers of the table list see the same order.
		rules.tables[name] = null
		out.columns[name] = [table.names, table.values]
	for name: String in ["items", "bonuses"]:
		var packed: RefCounted = PACKED_ROWS.of(rules[name]) if not rules[name].is_empty() else null
		if packed == null or not rules[name].values().all(func(row: Variant) -> bool: return row is Dictionary): continue
		rules[name] = null
		out.kept[name] = [packed._ids, packed._place, packed._row_ends, packed._group_ends, packed._data]
	var ids := PackedInt32Array()
	for key: String in rules.bindings:
		var id: int = int(key.trim_prefix(BINDING))
		if key != BINDING + str(id) or id < 0 or id > 0x7fffffff or not ids.is_empty() and id <= ids[-1]: return out
		ids.append(id)
	var bound: Columns = Columns.of(rules.bindings.values())
	if bound != null:
		rules.bindings = null
		out.bindings = [ids, [bound.names, bound.values]]
	return out

## The pack from that data, or {} when it is not whole.
static func pack_of(data: Variant) -> Dictionary:
	if not data is Dictionary or not data.get("rules") is Dictionary or not data.rules.get("tables") is Dictionary or not data.get("columns") is Dictionary or not data.get("kept") is Dictionary or not data.get("bindings") is Array: return {}
	var pack: Dictionary = data.rules.duplicate()
	pack.tables = pack.tables.duplicate()
	for name: Variant in data.columns:
		var table: Columns = Columns.from_data(data.columns[name])
		if table == null: return {}
		pack.tables[name] = table
	for name: Variant in data.kept:
		pack[name] = _kept(data.kept[name])
	if not data.bindings.is_empty():
		var bound: Columns = Columns.from_data(data.bindings[1]) if data.bindings.size() == 2 else null
		if bound == null or not data.bindings[0] is PackedInt32Array or data.bindings[0].size() != bound.count: return {}
		pack.bindings = Bindings.new()
		pack.bindings.ids = data.bindings[0]
		pack.bindings.table = bound
	for name: String in ["items", "bonuses", "bindings"]:
		if pack.get(name) == null: return {}
	for table: Variant in pack.tables.values():
		if table == null: return {}
	return pack

## "m523:item:<id>" -> row, IDs ascending.
class Bindings:
	var ids: PackedInt32Array
	var table: Columns

	func size() -> int: return ids.size()

	func row(host_id: String) -> Dictionary:
		if not host_id.begins_with(BINDING): return {}
		var id: int = int(host_id.trim_prefix(BINDING))
		var at: int = ids.bsearch(id)
		return table.row(at) if at < ids.size() and ids[at] == id and host_id == BINDING + str(id) else {}
