extends RefCounted
## Original tables read from a bake or a JSON file hold a text of their own for
## every key of every row ("ItemClassID" 11,000 times), and equal rows once per
## place they are named in. After world entry, a few rows per frame, the keys of
## the big tables that stay for the run become one text each, and in tables
## nobody writes to equal rows become one row (shared_values.gd). A Dictionary
## keeps its identity, its order and its values, so readers see no difference.
## Main thread only: no table of the list is read by a worker.
const SHARED = preload("res://scripts/resources/shared_values.gd")
const LINKS = preload("res://scripts/maps/patch523_world_links.gd")
const BUDGET_USEC: int = 1000
const LARGE: int = 256
## [path from the world, whether equal rows are shared (read-only tables)]
const TABLES: Array = [
	["original_skills/catalog/source523/profiles", false],
	["patch523_equipment/recipes", true],
	["patch523_equipment/data", false],
	["source_shop/inventory_tickets/document/tickets", true],
	["source_shop/inventory_tickets/document/pools", true],
	["quest_service/index", false],
	["titles/source/quests", true],
	["growth/guardian_source/data", false],
	["monsterbook523/_indexes", false],
	["equipment_collections/_rows", false],
	["option_awakening/core/native_conditions/profiles", false],
	# Not `pack` itself: its indexes and set cache are written there.
	["equipment523/store/pack/tables", true],
	["equipment523/store/pack/bonuses", true],
	["equipment523/store/pack/items", true],
	["equipment523/store/pack/bindings", true],
	# A list of records that the skill catalog holds, too: each record stays the
	# same object (spell_group_conversion compares them).
	["hud/job_skills", true],
]
## Containers still to visit, and the texts in use.
static var _stack: Array = []
static var _names: Dictionary = {}
static var _world: int = 0
## Tables whose equal parts are still to be shared: [holder, keys left, whether
## it is the table itself].
static var _rows: Array = []
static var _equal: Dictionary = {}
## Lands and condition files done: key -> the reader object that holds it.
static var _read: Dictionary = {}

static func _table(world: Object, path: String) -> Variant:
	var value: Variant = world
	for part: String in path.split("/"):
		if value is Dictionary: value = (value as Dictionary).get(part)
		elif value is Object and is_instance_valid(value): value = (value as Object).get(part)
		else: return null
	return value

## One frame's share of the work; true while some is left.
static func step(world: Object, budget_usec: int = BUDGET_USEC) -> bool:
	if _world != world.get_instance_id():
		reset()
		_world = world.get_instance_id()
		for row: Array in TABLES:
			var table: Variant = _table(world, row[0])
			if not (table is Dictionary or table is Array) or table.is_empty(): continue
			if row[1]: _rows.append([table, _places(table), true])
			else: _stack.append(table)
	if _stack.is_empty() and _rows.is_empty() and _equal.is_empty() and not _add_land():
		# The last turn's budget can end with its last piece.
		_names = {}
		return false
	var started: int = Time.get_ticks_usec()
	while Time.get_ticks_usec() - started < budget_usec:
		if not _rows.is_empty(): _share_row()
		elif not _equal.is_empty(): _drop_equal()
		elif not _stack.is_empty(): _share_keys(_stack.pop_back())
		elif not _add_land():
			_names = {}
			return false
	return true

## A Land's own rows and the condition rows of all Lands, once per read.
static func _add_land() -> bool:
	for key: String in LINKS._shared_conditions:
		if _read.has(key): continue
		_read[key] = true
		_stack.append(LINKS._shared_conditions[key])
	for key: String in LINKS._shared_lands:
		var land: RefCounted = LINKS._shared_lands[key]
		if _read.get(key) == land.get_instance_id(): continue
		_read[key] = land.get_instance_id()
		_stack.append(land.shard)
	return not _stack.is_empty()

static func _share_row() -> void:
	var row: Array = _rows[-1]
	var holder: Variant = row[0]
	if (row[1] as Array).is_empty():
		_rows.pop_back()
		if row[2]: _stack.append(holder)
		return
	var key: Variant = (row[1] as Array).pop_back()
	var value: Variant = holder[key]
	if not (value is Dictionary or value is Array) or value.is_read_only(): return
	# The table's own rows stay as they are. A large part is shared piece by
	# piece: one step must fit into a frame.
	if row[2] or _entries(value, LARGE) >= LARGE: _rows.append([value, _places(value), false])
	else: holder[key] = SHARED.intern(value, _equal, 12)

static func _places(value: Variant) -> Array:
	return value.keys() if value is Dictionary else range(value.size())

## Entries in a value and all it holds, counted up to `limit`.
static func _entries(value: Variant, limit: int) -> int:
	var count: int = value.size()
	for child: Variant in (value.values() if value is Dictionary else value):
		if count >= limit: return count
		if child is Dictionary or child is Array: count += _entries(child, limit - count)
	return count

static func _share_keys(value: Variant) -> void:
	if value is Array:
		_visit_later(value)
		return
	var row: Dictionary = value
	var values: Array = row.values()
	_visit_later(values)
	# A long Dictionary is a table by ID: no key of it occurs twice.
	if row.is_read_only() or row.is_empty() or row.size() > LARGE: return
	var keys: Array = row.keys()
	if not keys[0] is String: return
	row.clear()
	for index: int in keys.size():
		var key: Variant = keys[index]
		row[_names.get_or_add(key, key) if key is String else key] = values[index]

static func _visit_later(values: Array) -> void:
	if values.size() > LARGE * 2:
		for at: int in range(0, values.size(), LARGE): _stack.append(values.slice(at, at + LARGE))
		return
	for child: Variant in values:
		if child is Dictionary or child is Array: _stack.append(child)

## The index of equal rows goes piece by piece as well.
static func _drop_equal() -> void:
	var part: Array = []
	for key: Variant in _equal:
		part.append(key)
		if part.size() >= LARGE: break
	for key: Variant in part: _equal.erase(key)

static func reset() -> void:
	_stack = []; _names = {}; _rows = []; _equal = {}; _read = {}
	_world = 0
