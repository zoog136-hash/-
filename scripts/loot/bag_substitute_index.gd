extends RefCounted
## The substitute index of test items in lucky bags, kept on storage.
##
## current523_native_item_projection.gd builds it from the whole Bonus and
## ItemBonus tables on the first bag that is read. When the start-up data comes
## from bakes, nothing reads a bag while loading, so that first read happened in
## play: 523.1901 stopped 1.7 s on one boss drop (drop.idle_describe_item).
## ensure() runs under the loading screen before drops are read. The first run
## builds the index with the owner's own code and stores it; later runs read it.
## Anything unusable leaves the owner to build it on first use, as before.
const OWNER = preload("res://scripts/loot/current523_native_item_projection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const NAME := "bag_substitute_index"
## Every script that decides the index.
const CODE: Array[String] = ["res://scripts/loot/bag_substitute_index.gd",
	"res://scripts/loot/current523_native_item_projection.gd",
	"res://scripts/resources/current523_definition_rows.gd",
	"res://scripts/resources/current523_cut_tables.gd",
	"res://scripts/quests/source_dummy523.gd"]

static func ready(identity: String) -> bool:
	return not identity.is_empty() and OWNER._substitutes_identity == identity

## True when the index is in memory. Costs one string compare after the first.
static func ensure() -> bool:
	var identity: String = str(SOURCE.identity().get("source_sha256", ""))
	if identity.is_empty(): return false
	if ready(identity): return true
	var started: int = FRAME_HITCH.now()
	var key: String = _key(identity)
	var stored: Variant = BAKE.read(NAME, key) if not key.is_empty() else null
	if valid(stored):
		OWNER._substitutes = stored
		OWNER._substitutes_identity = identity
	else:
		# Item 0 matches nothing: the call only builds the index.
		OWNER._substitute_for({"ID":0})
		if ready(identity) and not key.is_empty() and valid(OWNER._substitutes): BAKE.write(NAME, key, OWNER._substitutes)
	OWNER._substitute_keys(0) # its groups by item, under the loading screen too
	OWNER._substitute_keys(0) # its groups by item, under the loading screen too
	FRAME_HITCH.detail("drop.bag_substitutes", started)
	return ready(identity)

static func _key(identity: String) -> String:
	var code: String = BAKE.code_key(CODE)
	return BAKE.key([NAME + ".v1", identity, SOURCE.STORE_FORMAT, code]) if not code.is_empty() else ""

## {"<type>:<value>": {"items": [ascending item IDs], "test": {item ID: true}}}
static func valid(value: Variant) -> bool:
	if not value is Dictionary or (value as Dictionary).is_empty(): return false
	for key: Variant in value:
		var entry: Variant = value[key]
		if not key is String or not entry is Dictionary or entry.size() != 2 or not entry.get("items") is Array or not entry.get("test") is Dictionary: return false
		var last: int = -1
		for id: Variant in entry.items:
			if not id is int or id < last: return false
			last = id
		for id: Variant in entry.test:
			if not id is int or not entry.test[id] is bool: return false
	return true
