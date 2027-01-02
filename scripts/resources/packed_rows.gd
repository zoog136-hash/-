extends RefCounted
## Read-only rows of a table keyed "<prefix><id>", for tables that are read one
## row at a time and rarely: unpacked, every row is several small Dictionaries,
## Arrays and Strings of the allocator (64 bytes an entry). Each row is kept as
## the engine's own bytes (same values, number types and key order), compressed
## in groups. row() decodes a new value each time (~15 us on a PC, against
## 0.5 us for a Dictionary); nothing is kept between reads, and reading from
## several threads is safe.
const GROUP: int = 32
var _ids := PackedInt32Array() # ascending
var _place := PackedInt32Array() # row number of _ids[i], in the original order
var _row_ends := PackedInt32Array() # by row number, inside its unpacked group
var _group_ends := PackedInt32Array() # by group, inside _data
var _data := PackedByteArray()

## null when a key is not exactly "<prefix><id>"; the caller keeps the table.
static func of(rows: Dictionary, prefix: String = "") -> RefCounted:
	var packed := new()
	var order := PackedInt32Array()
	var group := PackedByteArray()
	for key: Variant in rows:
		var id: int = int(key.trim_prefix(prefix)) if key is String else -1
		if id < 0 or id > 0x7fffffff or key != prefix + str(id): return null
		order.append(id)
		group.append_array(var_to_bytes(rows[key]))
		packed._row_ends.append(group.size())
		if order.size() % GROUP == 0 or order.size() == rows.size():
			packed._data.append_array(group.compress(FileAccess.COMPRESSION_ZSTD))
			packed._group_ends.append(packed._data.size())
			group.clear()
	packed._ids = order.duplicate()
	packed._ids.sort()
	packed._place.resize(order.size())
	for place: int in order.size(): packed._place[packed._ids.bsearch(order[place])] = place
	return packed

func size() -> int:
	return _ids.size()

func _find(id: int) -> int:
	var at: int = _ids.bsearch(id)
	return _place[at] if at < _ids.size() and _ids[at] == id else -1

func has_id(id: int) -> bool:
	return _find(id) >= 0

## The value the table held for "<prefix><id>", or null when absent.
func row(id: int) -> Variant:
	var place: int = _find(id)
	if place < 0: return null
	var group: int = place / GROUP
	var start: int = _group_ends[group - 1] if group > 0 else 0
	var last: int = mini((group + 1) * GROUP, _row_ends.size()) - 1
	var bytes: PackedByteArray = _data.slice(start, _group_ends[group]).decompress(_row_ends[last], FileAccess.COMPRESSION_ZSTD)
	return bytes_to_var(bytes.slice(_row_ends[place - 1] if place % GROUP > 0 else 0, _row_ends[place]))
