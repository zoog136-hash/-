extends RefCounted
## A worker handoff of a newly built save payload. `owned` is private to the
## caller: only audited deep exporters may contribute roots, never live state.
## Exact root identity is required. Without an ownership record for the new
## root, a replacement is copied. Ownership is scoped to this save payload.
static func capture(owned: Dictionary, key: String, exported: Variant) -> Variant:
	owned[key] = exported
	return exported

static func freeze(data: Dictionary, owned: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(false)
	for key: Variant in data:
		var value: Variant = data[key]
		if owned.has(key) and is_same(value, owned[key]): continue
		if value is Dictionary and key is String and key in ENGINE_COPIED:
			result[key] = value.duplicate(true)
		elif value is Dictionary or value is Array:
			result[key] = copy_sharing_locked(value)
		elif typeof(value) >= TYPE_PACKED_BYTE_ARRAY and typeof(value) <= TYPE_PACKED_VECTOR4_ARRAY:
			result[key] = value.duplicate()
	return result

## Worn items as the save writes them: whole records without a locked part, so
## the engine copies them in one call (key by key it was the largest part of
## the main-thread copy, 3.5 ms for 21 items on a PC).
const ENGINE_COPIED: Array[String] = ["equipped_items"]

## A bag or warehouse entry holds a few small fields and one locked record. The
## engine copies all but the record; the record keeps its place and is shared.
static func _copy_child(child: Variant) -> Variant:
	if child is Dictionary and not (child as Dictionary).is_read_only():
		var record: Variant = child.get("record")
		if record is Dictionary and (record as Dictionary).is_read_only():
			var entry: Dictionary = (child as Dictionary).duplicate(false)
			entry["record"] = null
			entry = entry.duplicate(true)
			entry["record"] = record
			return entry
	return copy_sharing_locked(child)

## A deep copy that shares read-only containers (locked item records and
## their on-disk forms) instead of copying them: nothing can change them, so
## the worker reads the same bytes the main thread saw.
static func copy_sharing_locked(value: Variant) -> Variant:
	if value is Dictionary:
		if (value as Dictionary).is_read_only(): return value
		# Plain values are copied by the engine; only containers (and packed
		# arrays, the types after them) need a step of their own.
		var out: Dictionary = {}
		out.merge(value)
		for key: Variant in value:
			var child: Variant = value[key]
			if typeof(child) >= TYPE_DICTIONARY: out[key] = _copy_child(child)
		return out
	if value is Array:
		if (value as Array).is_read_only(): return value
		var list: Array = (value as Array).duplicate(false)
		for index: int in list.size():
			if typeof(list[index]) >= TYPE_DICTIONARY: list[index] = copy_sharing_locked(list[index])
		return list
	if typeof(value) >= TYPE_PACKED_BYTE_ARRAY and typeof(value) <= TYPE_PACKED_VECTOR4_ARRAY:
		return value.duplicate()
	return value
