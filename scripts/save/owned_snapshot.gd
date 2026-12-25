extends RefCounted
## A worker handoff of a newly built save payload. `owned` is private to the
## caller: only audited deep exporters may contribute roots, never live state.
## Exact root identity is required. Without an ownership record for the new
## root, a replacement is copied. Ownership is scoped to this save payload.
static func capture(owned: Dictionary, key: String, exported: Variant) -> Variant:
	owned[key] = exported
	return exported

## Their locked rows and records are the save's own copies already
## (save_provenance_trim.for_file). Any other locked container is one of the
## live game, which the worker must not even read (see _private there).
const ROWS := ["item_instances", "warehouse"]

## Exported roots that still hold containers of the live game: the AI rankings
## hand out their locked lists (rank_users, exp_ranking).
const KEEPS_LIVE := ["ai_users"]

static func freeze(data: Dictionary, owned: Dictionary) -> Dictionary:
	var result: Dictionary = data.duplicate(false)
	for key: Variant in data:
		var value: Variant = data[key]
		if owned.has(key) and is_same(value, owned[key]) and not (key is String and key in KEEPS_LIVE): continue
		if value is Dictionary and key is String and key == KEPT:
			result[key] = _kept_slots(value)
		elif key is String and key in ROWS and value is Dictionary:
			result[key] = copy_sharing_locked(value)
		elif value is Dictionary or value is Array:
			result[key] = value.duplicate(true)
		elif typeof(value) >= TYPE_PACKED_BYTE_ARRAY and typeof(value) <= TYPE_PACKED_VECTOR4_ARRAY:
			result[key] = value.duplicate()
	return result

## Worn items as the save writes them: whole records without a locked part, the
## largest part of the main-thread copy. They rarely change between saves, so
## the copy of each slot is kept, read-only, and handed over again while the
## worn entry still equals it. The engine compares every value of the entry:
## an edit nobody announced is copied like any other.
const KEPT: String = "equipped_items"
static var _slots: Dictionary = {}
static var kept_slot_hits: int = 0
## Test switch: false copies every slot as before.
static var keep_slots_enabled: bool = true

static func _kept_slots(value: Dictionary) -> Dictionary:
	if value.is_read_only() or not keep_slots_enabled: return value.duplicate(true)
	var out: Dictionary = {}
	var kept_now: int = 0
	for slot: Variant in value:
		var worn: Variant = value[slot]
		if not worn is Dictionary:
			out[slot] = worn.duplicate(true) if worn is Array else worn
			continue
		var kept: Variant = _slots.get(slot)
		if kept is Dictionary and kept == worn: kept_slot_hits += 1
		else:
			kept = (worn as Dictionary).duplicate(true)
			_lock(kept)
			_slots[slot] = kept
		out[slot] = kept
		kept_now += 1
	if _slots.size() > kept_now:
		for slot: Variant in _slots.keys():
			if not out.get(slot) is Dictionary: _slots.erase(slot)
	return out

static func _lock(value: Variant) -> void:
	if value is Dictionary:
		for child: Variant in value.values():
			if typeof(child) >= TYPE_DICTIONARY: _lock(child)
		value.make_read_only()
	elif value is Array:
		for child: Variant in value:
			if typeof(child) >= TYPE_DICTIONARY: _lock(child)
		value.make_read_only()

## A bag or warehouse entry holds a few small fields and one locked record. The
## engine copies all but the record; the record keeps its place and is shared.
static func _copy_child(child: Variant) -> Variant:
	if child is Dictionary:
		if (child as Dictionary).is_read_only(): return child
		var record: Variant = child.get("record")
		if record is Dictionary and (record as Dictionary).is_read_only():
			var entry: Dictionary = (child as Dictionary).duplicate(false)
			entry["record"] = null
			entry = entry.duplicate(true)
			entry["record"] = record
			return entry
	return copy_sharing_locked(child)

## A deep copy that shares read-only containers (locked item records and
## their on-disk forms) instead of copying them: nothing can change them. For
## the main thread; the worker gets only what freeze() lets it share.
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
