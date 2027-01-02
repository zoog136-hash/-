extends "res://scripts/cards/source_collection_conditions.gd"
## The same answers as source_collection_conditions.gd (a bake key input, so it
## stays as it is) without a Dictionary per ServerLimit row. Each of the seven
## owners held its own deep copy of thousands of rows (~14 MB together). A row
## is three integers here: its region's place in `_regions`, WorldNo and ID.
## Rows that do not fit (another type, a broken or huge number) keep the full
## form in `profiles`, which is empty otherwise.
const INT32_MAX: int = 2147483647
## Test switch: false keeps every row as before.
static var enabled: bool = true
var _sets: PackedInt32Array = PackedInt32Array() # limit set IDs, ascending
var _starts: PackedInt32Array = PackedInt32Array() # first row of each set, one more for the end
var _rows: PackedInt32Array = PackedInt32Array() # region, WorldNo, ID; a set keeps its row order
var _regions: PackedStringArray = PackedStringArray()
var _world_type: int = TYPE_FLOAT
var _empties_rows: bool = false # pack_relics

func configure(rows: Array) -> void:
	profiles.clear()
	_clear()
	if not enabled or not _pack(rows):
		_clear()
		super.configure(rows)
	elif _empties_rows and not rows.is_read_only(): rows.clear()

func _clear() -> void:
	_sets = PackedInt32Array()
	_starts = PackedInt32Array()
	_rows = PackedInt32Array()
	_regions = PackedStringArray()

func _pack(rows: Array) -> bool:
	var order := PackedInt64Array() # set ID and position: sorting groups the sets and keeps their row order
	var flat := PackedInt32Array()
	var known: Dictionary = {}
	var ascending: bool = true
	var last: int = 0
	for row: Dictionary in rows:
		var set_id: Variant = row.get("ServerLimitSetID", -1)
		if not (set_id is float or set_id is int): return false
		var set_number: int = int(set_id)
		if set_number != set_id or set_number > INT32_MAX: return false
		if set_number < 1: continue
		var region: Variant = row.get("ServiceRegionCode")
		var world_no: Variant = row.get("WorldNo")
		var id: Variant = row.get("ID")
		if not region is String or not (world_no is float or world_no is int) or not (id is float or id is int): return false
		var world_number: int = int(world_no)
		var id_number: int = int(id)
		# Not whole, or outside 32 bits.
		if world_number != world_no or id_number != id or (world_number + 0x80000000) >> 32 != 0 or (id_number + 0x80000000) >> 32 != 0: return false
		if order.is_empty(): _world_type = typeof(world_no)
		elif typeof(world_no) != _world_type: return false
		var place: int = known.get(region, -1)
		if place < 0:
			place = known.size()
			known[region] = place
			_regions.append(region)
		if set_number != last:
			if set_number < last: ascending = false
			last = set_number
			_sets.append(set_number)
			_starts.append(order.size())
		order.append((set_number << 32) | order.size())
		flat.append(place)
		flat.append(world_number)
		flat.append(id_number)
	if not ascending:
		order.sort()
		var sorted := PackedInt32Array()
		for key: int in order:
			var from: int = (key & 0xFFFFFFFF) * 3
			sorted.append(flat[from])
			sorted.append(flat[from + 1])
			sorted.append(flat[from + 2])
		flat = sorted
		_sets.clear()
		_starts.clear()
		for at: int in order.size():
			if _sets.is_empty() or _sets[-1] != order[at] >> 32:
				_sets.append(order[at] >> 32)
				_starts.append(at)
	_rows = flat.duplicate() # without the room appending left
	_starts.append(order.size())
	return true

func evaluate(limit_id: int, context: Dictionary) -> Dictionary:
	if limit_id == 0 or not profiles.is_empty(): return super.evaluate(limit_id, context)
	var at: int = _sets.bsearch(limit_id)
	if at >= _sets.size() or _sets[at] != limit_id: return {"status":"definition_missing", "limit_id":limit_id}
	if not valid_context(context): return {"status":"context_missing", "limit_id":limit_id}
	var region: int = _regions.find(str(context.ServiceRegionCode))
	var world_no: int = int(context.WorldNo)
	if region >= 0:
		for row: int in range(_starts[at] * 3, _starts[at + 1] * 3, 3):
			if _rows[row + 1] == world_no and _rows[row] == region:
				return {"status":"eligible", "limit_id":limit_id, "matched_source_row_id":_rows[row + 2]}
	return {"status":"ineligible", "limit_id":limit_id}

## Every server the rows name, once: {"ServiceRegionCode", "WorldNo"} with the
## values (and number type) of the rows.
func servers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen: Dictionary = {}
	for group: Array in profiles.values():
		for row: Dictionary in group:
			if seen.has([row.ServiceRegionCode, row.WorldNo]): continue
			seen[[row.ServiceRegionCode, row.WorldNo]] = true
			result.append({"ServiceRegionCode":row.ServiceRegionCode, "WorldNo":row.WorldNo})
	for at: int in range(0, _rows.size(), 3):
		var key: int = (_rows[at] << 32) | (_rows[at + 1] & 0xFFFFFFFF)
		if seen.has(key): continue
		seen[key] = true
		result.append({"ServiceRegionCode":_regions[_rows[at]], "WorldNo":type_convert(_rows[at + 1], _world_type)})
	return result

## The relic rules (relic_spell_levels.gd) are hashed into bakes, so their file
## keeps naming the full form. Main gives them this one before they load. Their
## `_rules` hold one more whole ServerLimit table ("server_rows") that only
## configure() reads: it is emptied once packed.
static func pack_relics(levels: GDScript) -> void:
	var current: Variant = levels.get("_conditions")
	if not enabled or not current is RefCounted or current.get("_empties_rows") == true: return
	var conditions: RefCounted = new()
	conditions._empties_rows = true
	# Rules loaded before this world: theirs are packed now.
	var rules: Variant = levels.get("_rules")
	if rules is Dictionary and rules.get("server_rows") is Array: conditions.configure(rules.server_rows)
	levels.set("_conditions", conditions)
