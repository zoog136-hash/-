extends RefCounted
## Typed source rows for one NPC, spell, buff or invoke node. Packed by ID
## range to bound the verified read on the first encounter of each range.
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRODUCER := "npc_typed_inputs523"
const PREFIX := "npc_typed_inputs523_"
const SCHEMA := "twilight.current523.npc-typed-inputs.v1"
const HEADER := "@schema"
const IDS_PER_SHARD := 1024
const MAX_SHARD_BYTES := 8 * 1024 * 1024
const OPEN_SHARDS := 8

static var _generation: int = -1
static var _source: String = ""
static var _readers: Dictionary = {}
static var _missing: Dictionary = {}

static func bake_name(id: int) -> String:
	@warning_ignore("integer_division")
	return PREFIX + str(id / IDS_PER_SHARD)

static func bake_key(name: String, source: String) -> String:
	return BAKE.producer_key(name, PRODUCER, SCHEMA, source)

static func unit_key(kind: String, id: int) -> String:
	return "%s:%d" % [kind, id]

static func unit(kind: String, id: int) -> Variant:
	if id < 0: return null
	var generation := SOURCE.cache_generation()
	if generation != _generation:
		_generation = generation
		_source = SOURCE.verified_key()
		_readers = {}
		_missing = {}
	if _source.is_empty(): return null
	var name := bake_name(id)
	if _missing.has(name): return null
	var reader: Variant = _readers.get(name)
	if reader == null:
		# On installs without the optional bake, avoid constructing the
		# producer fingerprint just to discover that there is no candidate.
		var seeds := BAKE.STARTUP_BAKES
		if not seeds._prepared_files.has(name) and not seeds._files.has(name) and not FileAccess.file_exists(BAKE.ROOT.path_join(name + ".json")):
			_missing[name] = true
			return null
		reader = BAKE.open_records(name, bake_key(name, _source))
		if reader == null or reader.read(HEADER) != SCHEMA:
			_missing[name] = true
			return null
	else:
		_readers.erase(name)
	_readers[name] = reader
	if _readers.size() > OPEN_SHARDS: _readers.erase(_readers.keys()[0])
	# RecordFile returns a new decoded value. A published selection owns the rows
	# it has read and does not share mutable row dictionaries across encounters.
	return reader.read(unit_key(kind, id))
