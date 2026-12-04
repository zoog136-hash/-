extends RefCounted
## JSON.stringify(payload, "", true, true) of a save, byte for byte, without
## re-serializing bag records that did not change.
##
## Bag records are locked once saved or loaded (save_provenance_trim
## lock_records): a locked record cannot change in place, so the text of the
## same record object is the same text. Each save serializes only the entries
## and the records that changed; the rest of the payload goes through
## JSON.stringify as before. Keys are sorted exactly as JSON.stringify sorts
## them (String order); any non-String key falls back to JSON.stringify.
## Editor-binary runs (tests, CI) compare the result with JSON.stringify on
## every call and use the full text on any difference; exported games do not.

const BAGS := ["item_instances"]
## physical-ID path -> [locked record, its JSON]
static var _record_text: Dictionary = {}
static var record_hits: int = 0
static var record_misses: int = 0
static var mismatches: int = 0
static var verify: bool = OS.has_feature("editor")

## The worker and a synchronous writer never share the cache at once.
static var _lock := Mutex.new()

static func stringify(payload: Dictionary) -> String:
	_lock.lock()
	var text: String = _compose(payload)
	_lock.unlock()
	if verify:
		var full: String = JSON.stringify(payload, "", true, true)
		if text != full:
			mismatches += 1
			push_error("save_json: composed text differs from JSON.stringify; using the full text")
			return full
	return text

static func _compose(payload: Dictionary) -> String:
	var keys: Array = payload.keys()
	for key: Variant in keys:
		if not key is String: return JSON.stringify(payload, "", true, true)
	keys.sort()
	var parts := PackedStringArray()
	var seen: Dictionary = {}
	for key: String in keys:
		var value: Variant = payload[key]
		var text: String
		if key in BAGS and value is Dictionary: text = _bag(key, value, seen)
		elif key == "warehouse" and value is Dictionary and (value as Dictionary).get("instances") is Dictionary: text = _warehouse(value, seen)
		else: text = JSON.stringify(value, "", true, true)
		parts.append(JSON.stringify(key) + ":" + text)
	if _record_text.size() > seen.size() * 2 + 64:
		for path: Variant in _record_text.keys():
			if not seen.has(path): _record_text.erase(path)
	return "{" + ",".join(parts) + "}"

static func _warehouse(value: Dictionary, seen: Dictionary) -> String:
	var keys: Array = value.keys()
	for key: Variant in keys:
		if not key is String: return JSON.stringify(value, "", true, true)
	keys.sort()
	var parts := PackedStringArray()
	for key: String in keys:
		var text: String = _bag("warehouse/instances", value[key], seen) if key == "instances" and value[key] is Dictionary else JSON.stringify(value[key], "", true, true)
		parts.append(JSON.stringify(key) + ":" + text)
	return "{" + ",".join(parts) + "}"

static func _bag(root: String, bag: Dictionary, seen: Dictionary) -> String:
	var uids: Array = bag.keys()
	for uid: Variant in uids:
		if not uid is String: return JSON.stringify(bag, "", true, true)
	uids.sort()
	var parts := PackedStringArray()
	for uid: String in uids:
		parts.append(JSON.stringify(uid) + ":" + _entry(root + "/" + uid, bag[uid], seen))
	return "{" + ",".join(parts) + "}"

static func _entry(path: String, entry: Variant, seen: Dictionary) -> String:
	if not entry is Dictionary: return JSON.stringify(entry, "", true, true)
	var record: Variant = (entry as Dictionary).get("record")
	if not (record is Dictionary and (record as Dictionary).is_read_only()): return JSON.stringify(entry, "", true, true)
	var keys: Array = (entry as Dictionary).keys()
	for key: Variant in keys:
		if not key is String: return JSON.stringify(entry, "", true, true)
	keys.sort()
	var parts := PackedStringArray()
	for key: String in keys:
		var text: String
		if key == "record":
			seen[path] = true
			var kept: Variant = _record_text.get(path)
			if kept is Array and is_same(kept[0], record):
				record_hits += 1
				text = kept[1]
			else:
				record_misses += 1
				text = JSON.stringify(record, "", true, true)
				_record_text[path] = [record, text]
		else: text = JSON.stringify(entry[key], "", true, true)
		parts.append(JSON.stringify(key) + ":" + text)
	return "{" + ",".join(parts) + "}"
