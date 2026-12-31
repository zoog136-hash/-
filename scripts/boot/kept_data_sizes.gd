extends RefCounted
## About how many KB the game's big kept tables and caches hold, for the phone
## report: the native heap (2.3-3.0 GB on the phone) is one number there, and
## nothing said what fills it. One table per heartbeat, on the main thread, from
## a sample of at most SAMPLES values scaled to the whole table; each visit takes
## other rows, and the average is kept. Shared values count in each holder,
## except the fields named in KEPT: those belong to another table.
## Nothing is loaded for this and no value leaves the file, only sizes.
const SAMPLES: int = 120
## name -> [script, static variable, fields (or positions in a list) that only
## point to another table]
const KEPT: Dictionary = {
	"drop_documents": ["res://scripts/loot/patch523_monster_drops.gd", "_current_documents"],
	"drop_rolls": ["res://scripts/loot/patch523_monster_drops.gd", "_roll_memo", ["index", "document", "item"]],
	"item_definitions": ["res://scripts/loot/patch523_monster_drops.gd", "_definition_lru"],
	"item_sources": ["res://scripts/catalog_item_lookup.gd", "_indexed_sources", ["source"]],
	"item_templates": ["res://scripts/loot/current523_native_fields.gd", "_cache"],
	"cards": ["res://scripts/lineagem_base508.gd", "_cards"],
	"map_conditions": ["res://scripts/maps/patch523_world_links.gd", "_shared_conditions"],
	"definition_tables": ["res://scripts/resources/current523_definition_rows.gd", "_tables"],
	"definition_relations": ["res://scripts/resources/current523_definition_rows.gd", "_relations"],
	"sp2_members": ["res://scripts/resources/reference_sp2_asset_service.gd", "_entries"],
	"ui_scenes": ["res://scripts/ui/original_ui/sprite_scene.gd", "_scoped_trees"],
	"craft_tabs": ["res://scripts/crafting/craft_tabs523.gd", "_view_memo", [0]],
	"save_texts": ["res://scripts/save/save_json.gd", "_record_text"],
	"save_rows": ["res://scripts/loot/save_provenance_trim.gd", "_kept_rows"],
}
## name -> [average bytes, visits]
static var _sizes: Dictionary = {}
static var _next: int = 0

## Measures the next table; called with the 5-second heartbeat.
static func step() -> void:
	var name: String = KEPT.keys()[_next % KEPT.size()]
	var turn: int = _next / KEPT.size()
	_next += 1
	var script: Script = ResourceLoader.get_cached_ref(KEPT[name][0]) as Script
	var value: Variant = script.get(KEPT[name][1]) if script != null else null
	if not (value is Dictionary or value is Array): return
	# The save worker may be filling this table (save_json.gd): next time then.
	var guard: Variant = script.get("_lock")
	if guard is Mutex and not (guard as Mutex).try_lock(): return
	var bytes: float = estimate(value, turn, SAMPLES, KEPT[name][2] if KEPT[name].size() > 2 else [])
	if guard is Mutex: (guard as Mutex).unlock()
	var row: Array = _sizes.get_or_add(name, [0.0, 0])
	# The last few visits count: tables grow while the game runs.
	row[1] = mini(row[1] + 1, 8)
	row[0] += (bytes - row[0]) / row[1]

## Estimated bytes of a container and all it holds. `turn` moves the sample.
static func estimate(value: Variant, turn: int = 0, samples: int = SAMPLES, elsewhere: Array = []) -> float:
	return _bytes(value, samples, turn, elsewhere)

static func _bytes(value: Variant, samples: int, turn: int, elsewhere: Array) -> float:
	match typeof(value):
		TYPE_STRING: return 32.0 + 4.0 * (value as String).length()
		TYPE_DICTIONARY:
			var size: int = (value as Dictionary).size()
			if size == 0: return 64.0
			var taken: int = clampi(samples, 1, size)
			var keys: Array = (value as Dictionary).keys()
			var inner: float = 0.0
			for index: int in taken:
				var key: Variant = keys[_place(index, taken, size, turn)]
				inner += _bytes(key, 1, turn, elsewhere)
				if not key in elsewhere: inner += _bytes(value[key], samples / taken, turn, elsewhere)
			return 160.0 + 88.0 * size + inner * size / taken
		TYPE_ARRAY:
			var count: int = (value as Array).size()
			if count == 0: return 64.0
			var read: int = clampi(samples, 1, count)
			var held: float = 0.0
			for index: int in read:
				var place: int = _place(index, read, count, turn)
				if not place in elsewhere: held += _bytes(value[place], samples / read, turn, elsewhere)
			return 96.0 + 24.0 * count + held * count / read
		TYPE_PACKED_BYTE_ARRAY: return 32.0 + value.size()
		TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_VECTOR2_ARRAY: return 32.0 + 8.0 * value.size()
		TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_FLOAT32_ARRAY: return 32.0 + 4.0 * value.size()
		TYPE_PACKED_STRING_ARRAY: return 32.0 + 64.0 * value.size()
	return 0.0

## The index-th of `taken` rows spread over `size`, moved on by each turn.
static func _place(index: int, taken: int, size: int, turn: int) -> int:
	return (index * size / taken + turn * 7) % size

## The largest first: [[name, KB], ...].
static func summary() -> Array:
	var rows: Array = []
	for name: String in _sizes: rows.append([name, int(_sizes[name][0]) / 1024])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return rows
