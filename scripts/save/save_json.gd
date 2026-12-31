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
## physical-ID path -> [locked record, its JSON as UTF-8: a String takes four
## bytes a character (626 records: 5.5 MB against 1.4 MB, 1 ms to read back)].
## Used under _lock only: the save worker fills it too.
static var _record_text: Dictionary = {}
static var record_hits: int = 0
static var record_misses: int = 0
static var mismatches: int = 0
static var verify: bool = OS.has_feature("editor")

## The worker and a synchronous writer never share the cache at once.
static var _lock := Mutex.new()

## JSON.stringify(value, "", true, true). JSON.stringify writes into every
## read-only dictionary it reads (the engine keeps one scratch value in each), so
## two threads that stringify the same locked item record crash the game (Godot
## 4.7.2, a save beside an automatic sale's preview). Away from the main thread
## the locked parts are therefore written from copies of its own. The main thread
## may then stringify those whenever it likes. That is not enough for a record of
## the live game: a shallow copy of an array on either thread shares its buffer,
## and the next stringify moves the original's while the other thread reads it.
## The world save therefore hands over none (save_provenance_trim._private).
static func text_of(value: Variant) -> String:
	return JSON.stringify(value if OS.get_thread_caller_id() == OS.get_main_thread_id() else _own(value), "", true, true)

## `value` with every read-only container replaced by a writable copy; what holds
## none is shared, not copied. An array is rebuilt, never copied shallow (above).
static func _own(value: Variant) -> Variant:
	if value is Dictionary:
		if (value as Dictionary).is_read_only(): return value.duplicate(true)
		var out: Dictionary = value
		for key: Variant in value:
			var child: Variant = value[key]
			if typeof(child) != TYPE_DICTIONARY and typeof(child) != TYPE_ARRAY: continue
			var own: Variant = _own(child)
			if is_same(own, child): continue
			if is_same(out, value): out = value.duplicate(false)
			out[key] = own
		return out
	if value is Array:
		if (value as Array).is_read_only(): return value.duplicate(true)
		var list: Array = []
		var changed: bool = false
		for child: Variant in value:
			var own: Variant = _own(child) if typeof(child) == TYPE_DICTIONARY or typeof(child) == TYPE_ARRAY else child
			changed = changed or not is_same(own, child)
			list.append(own)
		return list if changed else value
	return value

static func stringify(payload: Dictionary) -> String:
	_lock.lock()
	var text: String = _compose(payload)
	_lock.unlock()
	if verify:
		var full: String = text_of(payload)
		if text != full:
			mismatches += 1
			push_error("save_json: composed text differs from JSON.stringify; using the full text")
			return full
	return text

static func _compose(payload: Dictionary) -> String:
	var keys: Array = payload.keys()
	for key: Variant in keys:
		if not key is String: return text_of(payload)
	keys.sort()
	var parts := PackedStringArray()
	var seen: Dictionary = {}
	for key: String in keys:
		var value: Variant = payload[key]
		var text: String
		if key in BAGS and value is Dictionary: text = _bag(key, value, seen)
		elif key == "warehouse" and value is Dictionary and (value as Dictionary).get("instances") is Dictionary: text = _warehouse(value, seen)
		else: text = text_of(value)
		parts.append(JSON.stringify(key) + ":" + text)
	if _record_text.size() > seen.size() * 2 + 64:
		for path: Variant in _record_text.keys():
			if not seen.has(path): _record_text.erase(path)
	return "{" + ",".join(parts) + "}"

static func _warehouse(value: Dictionary, seen: Dictionary) -> String:
	var keys: Array = value.keys()
	for key: Variant in keys:
		if not key is String: return text_of(value)
	keys.sort()
	var parts := PackedStringArray()
	for key: String in keys:
		var text: String = _bag("warehouse/instances", value[key], seen) if key == "instances" and value[key] is Dictionary else text_of(value[key])
		parts.append(JSON.stringify(key) + ":" + text)
	return "{" + ",".join(parts) + "}"

static func _bag(root: String, bag: Dictionary, seen: Dictionary) -> String:
	var uids: Array = bag.keys()
	for uid: Variant in uids:
		if not uid is String: return text_of(bag)
	uids.sort()
	var parts := PackedStringArray()
	for uid: String in uids:
		parts.append(JSON.stringify(uid) + ":" + _entry(root + "/" + uid, bag[uid], seen))
	return "{" + ",".join(parts) + "}"

static func _entry(path: String, entry: Variant, seen: Dictionary) -> String:
	if not entry is Dictionary: return text_of(entry)
	var record: Variant = (entry as Dictionary).get("record")
	if not (record is Dictionary and (record as Dictionary).is_read_only()): return text_of(entry)
	var keys: Array = (entry as Dictionary).keys()
	for key: Variant in keys:
		if not key is String: return text_of(entry)
	keys.sort()
	var parts := PackedStringArray()
	for key: String in keys:
		var text: String
		if key == "record":
			seen[path] = true
			var kept: Variant = _record_text.get(path)
			if kept is Array and is_same(kept[0], record):
				record_hits += 1
				text = (kept[1] as PackedByteArray).get_string_from_utf8()
			else:
				record_misses += 1
				text = text_of(record)
				_record_text[path] = [record, text.to_utf8_buffer()]
		else: text = text_of(entry[key])
		parts.append(JSON.stringify(key) + ":" + text)
	return "{" + ",".join(parts) + "}"
