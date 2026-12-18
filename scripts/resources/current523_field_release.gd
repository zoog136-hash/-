extends RefCounted
## Runtime-only release policy at the World -> play boundary. The drop reader
## uses these joins for both idle preparation and death. Keep only compact
## indexes the same reader already admitted. Never request a table or retain
## rows, file contents, source documents, outcomes or RNG here.
const Rows = preload("res://scripts/resources/current523_definition_rows.gd")
const LIMIT_BYTES := 6400 * 1024
const JOIN_KEYS := [
	"DescData_Korean:ID", "NpcItemDropView:NpcClassID",
	"ItemClass:ID", "ItemBonus:ItemClassID", "ItemEquipSlot:ItemClassID", "ItemClassLimit:ItemClassID",
]

static func release() -> Dictionary:
	var kept := {}
	var used := 0
	# release_caches replaces the relation map, while preserving the open
	# archive and its generation. Keep the reader's own objects by reference
	# through this synchronous call only. Its reset still clears every index.
	var generation := Rows.cache_generation()
	for key: String in JOIN_KEYS:
		var index: Dictionary = Rows._relations.get(key,{})
		if not index.get("keys") is PackedInt64Array or not index.get("starts") is PackedInt32Array or not index.get("rows") is PackedInt32Array: continue
		var size_bytes: int = index.keys.size()*8 + (index.starts.size()+index.rows.size())*4
		if size_bytes > LIMIT_BYTES - used: continue
		used += size_bytes
		kept[key] = index
	var result := Rows.release_caches()
	if generation != Rows.cache_generation(): return result
	Rows._relations.merge(kept)
	result.relations -= kept.size()
	result.loot_indexes = kept.size()
	result.loot_index_bytes = used
	return result
