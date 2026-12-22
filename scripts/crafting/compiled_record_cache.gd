extends RefCounted
## Compiled equipment catalog records that are read again and again.
##
## The compiled rules keep each item's catalog identity on storage and decode it
## on every read. Checking one worn item reads it twice, and every attack, HUD
## publish and one-second tick checks each worn slot. A compiled record never
## changes for a loaded model, so records asked for repeatedly stay decoded here.
## A pass over the whole catalog (the craft index) reads each record up to
## three times and keeps none, so it does not push the worn items out. Kept records are read only: a reader that must edit one takes a
## copy (rules.record()), as before.
const LIMIT: int = 64
const KEEP_AT_READ: int = 4
const ASKED_LIMIT: int = 256

var source: Object
var _kept: Dictionary = {}
var _asked: Dictionary = {}

## Puts the cache in front of a loaded model's stored records (once per model).
static func install(rules: Object) -> void:
	var records: Variant = rules.get("_records")
	if not records is Object or (records as Object).get_script() == preload("res://scripts/crafting/compiled_record_cache.gd"): return
	var cache: RefCounted = new()
	cache.source = records
	rules.set("_records", cache)

func has(id: String) -> bool:
	return source.has(id)

func read(id: String) -> Variant:
	if _kept.has(id): return _kept[id]
	var value: Variant = source.read(id)
	if not value is Dictionary: return value
	var reads: int = int(_asked.get(id, 0)) + 1
	if reads < KEEP_AT_READ:
		if _asked.size() >= ASKED_LIMIT: _asked.clear()
		_asked[id] = reads
		return value
	_asked.erase(id)
	if _kept.size() >= LIMIT:
		for oldest: String in _kept:
			_kept.erase(oldest)
			break
	_seal(value)
	_kept[id] = value
	return value

static func _seal(value: Variant) -> void:
	if value is Dictionary:
		for child: Variant in (value as Dictionary).values(): _seal(child)
		(value as Dictionary).make_read_only()
	elif value is Array:
		for child: Variant in value: _seal(child)
		(value as Array).make_read_only()
