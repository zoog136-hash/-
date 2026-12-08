extends RefCounted
## Change fingerprint of a bag (physical ID -> entry) without hashing every
## item record again. Records are locked once saved or loaded
## (save_provenance_trim.lock_records): a locked record cannot change in place,
## so its deep hash is taken once and kept while the entry holds that same
## record object. Everything else in an entry (quantities, level, locks...)
## and every unlocked record is hashed on each call, as before.
## Same answer as hash(instances) for change detection; a bag of 300 items:
## ~6 ms (deep hash of every record) -> about the cost of the entries alone.

## physical ID -> [locked record, its hash]
static var _record_hashes: Dictionary = {}

static func of(instances: Variant) -> int:
	if not instances is Dictionary: return hash(instances)
	var bag: Dictionary = instances
	if _record_hashes.size() > bag.size() * 2 + 64: _record_hashes.clear()
	var parts := PackedInt64Array()
	parts.resize(bag.size() * 2 + 1)
	parts[0] = bag.size()
	var at: int = 1
	for uid: Variant in bag:
		parts[at] = hash(uid)
		parts[at + 1] = entry_hash(str(uid), bag[uid])
		at += 2
	return hash(parts)

static func entry_hash(uid: String, entry: Variant) -> int:
	if not entry is Dictionary: return hash(entry)
	var record: Variant = (entry as Dictionary).get("record")
	if not (record is Dictionary and (record as Dictionary).is_read_only()): return (entry as Dictionary).hash()
	var kept: Variant = _record_hashes.get(uid)
	var record_hash: int
	if kept is Array and is_same(kept[0], record): record_hash = int(kept[1])
	else:
		record_hash = (record as Dictionary).hash()
		_record_hashes[uid] = [record, record_hash]
	var rest: Dictionary = (entry as Dictionary).duplicate(false)
	rest.erase("record")
	return hash([rest, record_hash])
