extends RefCounted
## Original tables read from a bake or a JSON file hold a text of their own for
## every key of every row ("ItemClassID" 11,000 times), and equal rows once per
## place they are named in. After world entry, a few rows per frame, the keys of
## the big tables that stay for the run become one text each, and in tables
## nobody writes to equal rows become one row (shared_values.gd). A Dictionary
## keeps its identity, its order and its values, so readers see no difference.
## Repeated String values become one text in the same walk. The biggest tables
## are shared right where start-up has read them (share_now), so that their
## repeated texts are gone before the next table is read.
## Main thread only: no table of the list is read by a worker.
const SHARED = preload("res://scripts/resources/shared_values.gd")
const LINKS = preload("res://scripts/maps/patch523_world_links.gd")
const FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const BUDGET_USEC: int = 1000
const BUDGET_SLOW_USEC: int = 2000
const BUDGET_SPARE_USEC: int = 3000
const LARGE: int = 256
## Value texts and key lists remembered by the pass at once: most texts are
## unique, and their index must neither grow nor be dropped in one long step.
const TEXTS: int = 4096
const SHAPES: int = 1024
## Frames between two looks for new lazily opened tables once the pass is over.
const LOOK: int = 64
## Longer texts stay as they are: each look-up would read them whole.
const LONG_TEXT: int = 512
## [path from the world, whether equal rows are shared (read-only tables), the
## table of the loading path that holds the same rows]
const TABLES: Array = [
	["original_skills/catalog/source523/profiles", false],
	["patch523_equipment/recipes", true],
	["patch523_equipment/data", false],
	["source_shop/inventory_tickets/document/pools", true],
	["quest_service/index", false],
	["titles/source/quests", true],
	["growth/guardian_source/data", true],
	["growth/source523/data", true],
	["unconfirmed523/source/_metadata", false],
	# Chunk workers read `_members` and the open record file, never the Lands.
	["_current523_aden_play_controller/_cached_catalog/_lands", false],
	["monsterbook523/_indexes", false],
	["equipment_collections/_rows", false],
	# Not `pack` itself: its indexes and set cache are written there.
	["equipment523/store/pack/tables", true],
	["equipment523/store/pack/bonuses", true],
	["equipment523/store/pack/items", true],
	["equipment523/store/pack/bindings", true],
	# A list of records that the skill catalog holds, too: each record stays the
	# same object (spell_group_conversion compares them).
	["hud/job_skills", true, "original_skills/catalog/records"],
]
## Containers still to visit, and the texts in use.
static var _stack: Array = []
static var _names: Dictionary = {}
static var _names_world: int = 0
static var _texts: Dictionary = {}
static var _shapes: Dictionary = {}
static var _world: int = 0
## Tables whose equal parts are still to be shared: [holder, keys left, whether
## it is the table itself, whether its keys are to be shared afterwards].
static var _rows: Array = []
static var _equal: Dictionary = {}
## Lands and condition files done: key -> the reader object that holds it.
static var _read: Dictionary = {}
## What was opened in play and is done: manifests by their SHA, the original
## index, the newest item template; and the frames until the next look for more.
static var _opened: Dictionary = {}
static var _index_done: bool = false
static var _template_done: String = ""
static var _template_seen: String = ""
static var _look_in: int = 0
static var _spare: int = 0
## Tables shared on the loading path: path -> the world they belong to.
static var _done: Dictionary = {}
## Test switch: false leaves the loading path's tables to the pass.
static var early_enabled: bool = true

static func _table(world: Object, path: String) -> Variant:
	var value: Variant = world
	for part: String in path.split("/"):
		if value is Dictionary: value = (value as Dictionary).get(part)
		elif value is Object and is_instance_valid(value): value = (value as Object).get(part)
		else: return null
	return value

## Shares one table of `world` at once, where start-up has just read it. The
## pass then skips it (a table whose equal rows are shared keeps that part).
## Not for the dungeon model: it is released after world entry, and its walk
## with what it did to the later reads took 1.5 s of an entry of 12 s on PC.
static func share_now(world: Object, path: String, share_texts: bool = true) -> void:
	if not early_enabled: return
	var table: Variant = _table(world, path)
	if not (table is Dictionary or table is Array) or table.is_empty(): return
	share_keys_now(table, _boot_names(world), share_texts)
	_done[path] = world.get_instance_id()

## All tables of one start-up use the same key texts.
static func _boot_names(world: Object) -> Dictionary:
	if _names_world != world.get_instance_id():
		_names_world = world.get_instance_id()
		_names = {}
	return _names

## The whole of `root` without a time budget: for a loading screen only. Every
## Dictionary and Array stays the same object with the same order and values.
static func share_keys_now(root: Variant, names: Dictionary, share_texts: bool = false) -> void:
	var texts: Dictionary = {}
	var shapes: Dictionary = {}
	var stack: Array = [root]
	while not stack.is_empty():
		var value: Variant = stack.pop_back()
		if value is Array:
			var fixed: bool = not share_texts or value.is_read_only()
			for index: int in value.size():
				var child: Variant = value[index]
				if child is Dictionary or child is Array: stack.append(child)
				elif not fixed and child is String and child.length() <= LONG_TEXT: value[index] = texts.get_or_add(child, child)
			continue
		if not value is Dictionary or value.is_empty(): continue
		var row: Dictionary = value
		var values: Array = row.values()
		for index: int in values.size():
			var child: Variant = values[index]
			if child is Dictionary or child is Array: stack.append(child)
			elif share_texts and child is String and child.length() <= LONG_TEXT: values[index] = texts.get_or_add(child, child)
		_refill(row, values, names, shapes, share_texts)

## The row's entries again, in place, with the shared texts. Rows of one kind
## have the same keys: their list is looked up once (`shapes`), not key by key.
static func _refill(row: Dictionary, values: Array, names: Dictionary, shapes: Dictionary, share_texts: bool) -> void:
	if row.is_read_only() or row.is_empty(): return
	var keys: Array = row.keys()
	# A long Dictionary is a table by ID: no key of it occurs twice.
	if keys.size() > LARGE or not keys[0] is String:
		if share_texts:
			for index: int in keys.size():
				if values[index] is String: row[keys[index]] = values[index]
		return
	var shared: Variant = shapes.get(keys)
	if shared == null:
		for index: int in keys.size():
			if keys[index] is String: keys[index] = names.get_or_add(keys[index], keys[index])
		shapes[keys] = keys
		shared = keys
	row.clear()
	var at: int = 0
	for key: Variant in shared:
		row[key] = values[at]
		at += 1

## What a frame may spend: a twentieth of a slow one, and more and more while the
## frames reach the frame limit, when the time would only be waited out. A frame
## that is late takes it back. 1 ms a frame took minutes on a phone.
static func budget(delta: float) -> int:
	var spent: float = delta / maxf(Engine.time_scale, 0.001)
	if Engine.max_fps > 0 and spent <= 1.05 / Engine.max_fps: _spare = mini(_spare + 250, BUDGET_SPARE_USEC)
	else: _spare = 0
	return maxi(BUDGET_USEC + _spare, mini(int(spent * 50000.0), BUDGET_SLOW_USEC))

## One frame's share of the work; true while some is left.
static func step(world: Object, budget_usec: int = BUDGET_USEC) -> bool:
	if _world != world.get_instance_id():
		_start(world)
	if _stack.is_empty() and _rows.is_empty() and _equal.is_empty() and not _add_land() and not _add_opened():
		# The last turn's budget can end with its last piece.
		_names = {}; _texts = {}; _shapes = {}
		return false
	var started: int = Time.get_ticks_usec()
	while Time.get_ticks_usec() - started < budget_usec:
		if not _rows.is_empty(): _share_row()
		elif not _equal.is_empty(): _drop_equal()
		elif not _stack.is_empty(): _share_keys(_stack.pop_back())
		elif not _add_land() and not _add_opened():
			_names = {}; _texts = {}; _shapes = {}
			return false
	return true

static func _start(world: Object) -> void:
	var names: Dictionary = _boot_names(world)
	var done: Dictionary = _done
	reset(true)
	_world = world.get_instance_id()
	# What start-up has shared already stays done, its key texts are used on.
	_names = names
	_names_world = _world
	_done = done
	for row: Array in TABLES:
		var table: Variant = _table(world, row[0])
		if not (table is Dictionary or table is Array) or table.is_empty(): continue
		var done_early: bool = _done.get(row[2] if row.size() > 2 else row[0]) == _world
		if row[1]: _rows.append([table, _places(table), true, not done_early])
		elif not done_early: _stack.append(table)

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

## Tables that are opened during play and then stay, looked for now and then.
static func _add_opened() -> bool:
	if _look_in > 0:
		_look_in -= 1
		return false
	_look_in = LOOK
	# The SP2 manifest's own fields (its two big registries are packed).
	var manifests: Dictionary = _opened_table("res://scripts/resources/reference_sp2_manifest_index.gd", "_shared")
	for sha: String in manifests:
		if _opened.has(sha): continue
		_opened[sha] = true
		var top: Dictionary = manifests[sha].top
		for field: String in top:
			if top[field] is Dictionary or top[field] is Array: _stack.append(top[field])
	# The original index is dropped after world entry and read again on demand.
	var index: Dictionary = _opened_table("res://scripts/resources/current523_definition_rows.gd", "_metadata")
	if index.is_empty(): _index_done = false
	elif not _index_done:
		_index_done = true
		_stack.append(index)
	_add_templates()
	return not _stack.is_empty()

static func _opened_table(path: String, name: String) -> Dictionary:
	var script: Script = ResourceLoader.get_cached_ref(path) as Script
	var value: Variant = script.get(name) if script != null else null
	return value if value is Dictionary else {}

## Item templates read since the last look, once the reads have settled: a
## window that runs through the whole catalog keeps none of them for long.
static func _add_templates() -> void:
	var order: Array[String] = FIELDS._order
	var newest: String = order[-1] if not order.is_empty() else ""
	if newest == _template_done: return
	if newest != _template_seen:
		_template_seen = newest
		return
	for at: int in range(order.size() - 1, -1, -1):
		if order[at] == _template_done: break
		if FIELDS._cache.has(order[at]): _stack.append(FIELDS._cache[order[at]])
	_template_done = newest

static func _share_row() -> void:
	var row: Array = _rows[-1]
	var holder: Variant = row[0]
	if (row[1] as Array).is_empty():
		_rows.pop_back()
		if row[3]: _stack.append(holder)
		return
	var key: Variant = (row[1] as Array).pop_back()
	var value: Variant = holder[key]
	if not (value is Dictionary or value is Array) or value.is_read_only(): return
	# The table's own rows stay as they are. A large part is shared piece by
	# piece: one step must fit into a frame.
	if row[2] or _entries(value, LARGE) >= LARGE: _rows.append([value, _places(value), false, false])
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
	if _texts.size() > TEXTS: _texts = {}
	if _shapes.size() > SHAPES: _shapes = {}
	var values: Array = value if value is Array else value.values()
	# A long table is visited piece by piece, its own texts stay as they are.
	if values.size() > LARGE * 2:
		for at: int in range(0, values.size(), LARGE): _stack.append(values.slice(at, at + LARGE))
		return
	var fixed: bool = value.is_read_only()
	for index: int in values.size():
		var child: Variant = values[index]
		if child is Dictionary or child is Array: _stack.append(child)
		elif child is String and not fixed and child.length() <= LONG_TEXT: values[index] = _texts.get_or_add(child, child)
	if value is Dictionary and not fixed: _refill(value, values, _names, _shapes, true)

## The index of equal rows goes piece by piece as well.
static func _drop_equal() -> void:
	var part: Array = []
	for key: Variant in _equal:
		part.append(key)
		if part.size() >= LARGE: break
	for key: Variant in part: _equal.erase(key)

## `leaving` is the end of a world: the Lands and what else outlives it stay
## shared, the next world only brings its own tables.
static func reset(leaving: bool = false) -> void:
	# Work that was cut off is taken again.
	var kept: bool = leaving and _stack.is_empty()
	_stack = []; _names = {}; _texts = {}; _shapes = {}; _rows = []; _equal = {}; _done = {}
	_world = 0; _names_world = 0
	_look_in = 0
	if kept: return
	_read = {}; _opened = {}
	_index_done = false; _template_done = ""; _template_seen = ""
