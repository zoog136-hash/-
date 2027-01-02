extends RefCounted
## The rows of one original relation table in columns, grouped by its join
## field (shop model, ~31,000 rows in nine tables). As one byte run per row and
## one array per group they took ~13 MB, mostly the field names of every row.
## Every row read is a fresh Dictionary with the original fields, order and
## types; a table whose rows do not all fit is not packed.
const INT32_MAX: int = 2147483647
var _fields: PackedStringArray = PackedStringArray()
var _types: PackedByteArray = PackedByteArray()
## Per field: PackedInt32Array (float and int values, place in `_texts`) or
## PackedByteArray (bool values).
var _columns: Array = []
var _texts: PackedStringArray = PackedStringArray()
var _size: int = 0
var _groups: PackedInt32Array = PackedInt32Array() # join IDs, ascending
var _starts: PackedInt32Array = PackedInt32Array() # first place of each group, one more for the end
var _positions: PackedInt32Array = PackedInt32Array() # row positions, in table order inside a group
var _ids: PackedInt32Array = PackedInt32Array() # record IDs, ascending
var _id_positions: PackedInt32Array = PackedInt32Array()

static func _fits(value: Variant) -> bool:
	return is_finite(float(value)) and float(value) == floorf(float(value)) and absf(float(value)) <= INT32_MAX and not (value is float and value == 0.0 and 1.0 / value < 0.0)

## The packed form of `rows`, or null. `index` is the staged ID index: str(ID)
## -> the same row object.
static func pack(rows: Array, join: String, index: Variant) -> RefCounted:
	if rows.is_empty() or not rows[0] is Dictionary: return null
	var table: RefCounted = new()
	return table if table._pack(rows, join, index if index is Dictionary else {}) else null

func _pack(rows: Array, join: String, index: Dictionary) -> bool:
	var keys: Array = (rows[0] as Dictionary).keys()
	if not keys.has(join): return false
	for key: Variant in keys:
		if not key is String: return false
		_fields.append(key)
		_types.append(typeof(rows[0][key]))
	for row: Variant in rows:
		if not row is Dictionary or row.is_typed() or row.keys() != keys: return false
	_size = rows.size()
	var places: Dictionary = {}
	for at: int in _fields.size():
		var key: String = _fields[at]
		var type: int = _types[at]
		if type == TYPE_BOOL:
			var flags := PackedByteArray()
			for row: Dictionary in rows:
				if typeof(row[key]) != type: return false
				flags.append(1 if row[key] else 0)
			_columns.append(flags)
			continue
		if type not in [TYPE_INT, TYPE_FLOAT, TYPE_STRING] or (key == join and type == TYPE_STRING): return false
		var column := PackedInt32Array()
		for row: Dictionary in rows:
			var value: Variant = row[key]
			if typeof(value) != type: return false
			if type == TYPE_STRING:
				if not places.has(value):
					places[value] = _texts.size()
					_texts.append(value)
				column.append(places[value])
			else:
				if not _fits(value): return false
				column.append(int(value))
		_columns.append(column)
	_group(_columns[_fields.find(join)])
	return index.is_empty() or _identify(rows, index)

## Sorting value and position together groups equal values and keeps the table
## order inside each group.
static func _sorted(column: PackedInt32Array) -> PackedInt64Array:
	var order := PackedInt64Array()
	order.resize(column.size())
	for position: int in column.size(): order[position] = (column[position] << 32) | position
	order.sort()
	return order

func _group(column: PackedInt32Array) -> void:
	for value: int in _sorted(column):
		if _groups.is_empty() or _groups[-1] != value >> 32:
			_groups.append(value >> 32)
			_starts.append(_positions.size())
		_positions.append(value & 0xFFFFFFFF)
	_starts.append(_positions.size())

func _identify(rows: Array, index: Dictionary) -> bool:
	var at: int = _fields.find("ID")
	# The staged index names every row once, by its own ID.
	if at < 0 or _types[at] not in [TYPE_INT, TYPE_FLOAT] or index.size() != rows.size(): return false
	for position: int in rows.size():
		if not is_same(index.get(str(_columns[at][position])), rows[position]): return false
	for value: int in _sorted(_columns[at]):
		_ids.append(value >> 32)
		_id_positions.append(value & 0xFFFFFFFF)
	return true

func size() -> int:
	return _size

func row(position: int) -> Dictionary:
	var result: Dictionary = {}
	for at: int in _fields.size():
		var value: int = _columns[at][position]
		match _types[at]:
			TYPE_FLOAT: result[_fields[at]] = float(value)
			TYPE_INT: result[_fields[at]] = value
			TYPE_BOOL: result[_fields[at]] = value == 1
			_: result[_fields[at]] = _texts[value]
	return result

func _group_at(id: int) -> int:
	var at: int = _groups.bsearch(id)
	return at if at < _groups.size() and _groups[at] == id else -1

func has_group(id: int) -> bool:
	return _group_at(id) >= 0

## The rows joined to `id`, in table order.
func related(id: int) -> Array:
	var result: Array = []
	var at: int = _group_at(id)
	if at >= 0:
		for place: int in range(_starts[at], _starts[at + 1]): result.append(row(_positions[place]))
	return result

## The row of this ID; {} when there is none or the table has no ID index.
func record(id: int) -> Dictionary:
	var at: int = _ids.bsearch(id)
	return row(_id_positions[at]) if at < _ids.size() and _ids[at] == id else {}
