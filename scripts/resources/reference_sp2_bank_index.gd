extends RefCounted
## Cold actor-bank preparation uses the existing verified record format.
## Keep the shared manifest reader and its code identity for definition-table
## consumers and installed bakes.
const INDEX = preload("res://scripts/resources/reference_sp2_manifest_index.gd")
const BAKE = INDEX.BAKE
const RECORDS = preload("res://scripts/resources/current523_compact_records.gd")
const PackedRows = preload("res://scripts/resources/packed_rows.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
## false = the record offsets and static pictures stay plain Dictionaries
## (the comparison of reference_sp2_packed_tables_test.gd).
static var compact: bool = true
# The boot worker and a direct reader share the same cache writer filenames.
static var _prepare_lock := Mutex.new()

static func open(path: String, expected: String, maximum: int, valid_sha: bool) -> Dictionary:
	if valid_sha and ready(path, expected, maximum):
		return {"ok":true,"index":INDEX._shared[expected]}
	if INDEX._shared.has(expected):
		return INDEX.open(path,expected,maximum,valid_sha)
	if not valid_sha:
		return {"ok":false,"error":"Bank JSON SHA256 mismatch: " + path}
	var prepared := prepare(path, expected, maximum)
	if not prepared.ok: return prepared
	if not publish(prepared): return {"ok":false,"error":"Bank JSON changed during preparation: " + path}
	return {"ok":true,"index":INDEX._shared[expected]}

static func ready(path: String, expected: String, maximum: int) -> bool:
	var pin: Variant = INDEX._pins.get(path)
	return INDEX._shared.has(expected) and pin is Array and pin[0] == expected and pin[1] <= maximum and _same_source(path, pin)

static func _same_source(path: String, pin: Array) -> bool:
	return FileAccess.get_size(path) == pin[1] and FileAccess.get_modified_time(path) == pin[2]

## Only the worker owns this reader until the loading screen joins it. The
## runtime's pins, readers and actor/texture caches stay on the main thread.
static func prepare(path: String, expected: String, maximum: int) -> Dictionary:
	_prepare_lock.lock()
	var result := _prepare(path, expected, maximum)
	_prepare_lock.unlock()
	return result

static func _prepare(path: String, expected: String, maximum: int) -> Dictionary:
	if expected.length() != 64 or not expected.is_valid_hex_number(false):
		return {"ok":false,"error":"Bank JSON SHA256 mismatch: " + path}
	var modified := FileAccess.get_modified_time(path)
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length() <= 0 or file.get_length() > maximum:
		return {"ok":false,"error":"Missing or oversized bank JSON: " + path}
	var pin: Array = [expected, file.get_length(), modified]
	var key: String = BAKE.key([expected,BAKE.code_key(INDEX.CODE)])
	var index := INDEX.new()
	var baked := false
	if BAKE.present("sp2_manifest_top", key):
		if FileAccess.get_sha256(path) != expected or not _same_source(path, pin):
			return {"ok":false,"error":"Bank JSON SHA256 mismatch: " + path}
		baked = _open_bake(index, key)
	if not baked:
		# Reuse the verified buffer when the on-disk index needs to be made.
		var bytes := file.get_buffer(pin[1])
		if bytes.size() != pin[1] or BAKE._sha(bytes) != expected or not _same_source(path, pin):
			return {"ok":false,"error":"Bank JSON SHA256 mismatch: " + path}
		var started: int = FRAME_HITCH.now()
		# An empty bake key uses the original whole-JSON fallback directly.
		baked = _bake_registries(index, bytes, key)
		var built: Dictionary = {"ok":true} if baked else index._build(bytes, "")
		FRAME_HITCH.detail("sp2.index_build",started)
		if not built.ok:return built
	file.close()
	_pack_top(index)
	return {"ok":true,"root":path,"sha":expected,"pin":pin,"index":index,"baked":baked}

## The source can have been replaced while the worker was preparing it. Use
## the same stamp check as live readers before publishing the verified pin.
static func publish(prepared: Dictionary) -> bool:
	if OS.get_thread_caller_id() != OS.get_main_thread_id() or not prepared.ok or not _same_source(prepared.root, prepared.pin):
		return false
	INDEX._pins[prepared.root] = prepared.pin
	if not INDEX._shared.has(prepared.sha): INDEX._shared[prepared.sha] = prepared.index
	return true

static func _bake_registries(index: RefCounted, bytes: PackedByteArray, key: String) -> bool:
	var writers: Dictionary = {}
	for registry: String in INDEX.SPLIT:
		var writer = BAKE.record_writer("sp2_manifest_" + registry,key)
		if writer == null:break
		writers[registry] = writer
	var split: Dictionary = _split_once(bytes,writers) if writers.size() == INDEX.SPLIT.size() else {}
	var stored: bool = not split.is_empty()
	for registry: String in writers:
		if stored and split.kinds.has(registry):stored = BAKE.finish_records(writers[registry])
		else:writers[registry].abort()
	if not stored:return false
	return BAKE.write("sp2_manifest_top",key,{"top":split.top,"kinds":split.kinds}) and _open_bake(index, key)

## INDEX._open_bake with the same checks and files, but each record file keeps
## its 78,461 ids packed instead of as a Dictionary of Strings (~12 MB). Done
## here because the shared reader's own bytes are part of the bake keys.
static func _open_bake(index: RefCounted, key: String) -> bool:
	if not compact: return index._open_bake(key)
	var meta: Variant = BAKE.read("sp2_manifest_top", key)
	if not meta is Dictionary or not meta.get("top") is Dictionary or not meta.get("kinds") is Dictionary: return false
	var files: Dictionary = {}
	for registry: String in INDEX.SPLIT:
		if int(meta.kinds.get(registry, TYPE_NIL)) != TYPE_DICTIONARY: continue
		var records: RefCounted = RECORDS.open("sp2_manifest_" + registry, key)
		if records == null: return false
		files[registry] = records
	index.top = meta.top
	index.registry_kinds = meta.kinds
	index._files = files
	return true

## Only while the index is still private to its preparation: a published one
## is never changed under a reader. reference_sp2_bank.gd reads either form.
static func _pack_top(index: RefCounted) -> void:
	if not compact or not index.top.get("static_pictures") is Dictionary: return
	var packed: RefCounted = PackedRows.of(index.top.static_pictures, "sprite:")
	if packed != null: index.top["static_pictures"] = packed

## Read the registry's member boundaries as soon as its top-level key is
## seen. The regular reader first scans past the whole value, then repeats
## that walk to find each actor or member. Individual values still use JSON.
static func _split_once(bytes: PackedByteArray, writers: Dictionary) -> Dictionary:
	var at: int = INDEX._space(bytes,0)
	if at >= bytes.size() or bytes[at] != 123:return {}
	var cursor: int = INDEX._space(bytes,at + 1)
	var top: Dictionary = {}
	var kinds: Dictionary = {}
	var parser := JSON.new()
	while cursor < bytes.size() and bytes[cursor] == 34:
		var key_end: int = INDEX._string_end(bytes,cursor)
		if key_end < 0:return {}
		var name: Variant = INDEX._parse(bytes,cursor,key_end)
		if not name is String:return {}
		var colon: int = INDEX._space(bytes,key_end)
		if colon >= bytes.size() or bytes[colon] != 58:return {}
		var start: int = INDEX._space(bytes,colon + 1)
		if start >= bytes.size():return {}
		var end: int
		if name in INDEX.SPLIT:
			if kinds.has(name) or bytes[start] != 123:return {}
			end = _write_registry(bytes,start,writers[name],parser)
			if end < 0:return {}
			kinds[name] = TYPE_DICTIONARY
		else:
			end = INDEX._value_end(bytes,start)
			if end < 0:return {}
			if parser.parse(bytes.slice(start,end).get_string_from_utf8()) != OK:return {}
			top[name] = parser.data
		cursor = INDEX._space(bytes,end)
		if cursor >= bytes.size():return {}
		if bytes[cursor] == 125:break
		if bytes[cursor] != 44:return {}
		cursor = INDEX._space(bytes,cursor + 1)
		if cursor >= bytes.size() or bytes[cursor] != 34:return {}
	if cursor >= bytes.size() or bytes[cursor] != 125 or INDEX._space(bytes,cursor + 1) != bytes.size():return {}
	return {"top":top,"kinds":kinds}

## Stream each verified member into the existing record writer. Only the
## current value is retained while finding the next member's boundary.
static func _write_registry(bytes: PackedByteArray, start: int, writer: RefCounted, parser: JSON) -> int:
	var cursor: int = INDEX._space(bytes,start + 1)
	if cursor < bytes.size() and bytes[cursor] == 125:return cursor + 1
	while cursor < bytes.size() and bytes[cursor] == 34:
		var key_end: int = INDEX._string_end(bytes,cursor)
		if key_end < 0 or parser.parse(bytes.slice(cursor,key_end).get_string_from_utf8()) != OK or not parser.data is String:return -1
		var key: String = parser.data
		var colon: int = INDEX._space(bytes,key_end)
		if colon >= bytes.size() or bytes[colon] != 58:return -1
		var value_start: int = INDEX._space(bytes,colon + 1)
		var end: int = INDEX._value_end(bytes,value_start)
		if end < 0 or parser.parse(bytes.slice(value_start,end).get_string_from_utf8()) != OK:return -1
		writer.add(key,parser.data)
		cursor = INDEX._space(bytes,end)
		if cursor >= bytes.size():return -1
		if bytes[cursor] == 125:return cursor + 1
		if bytes[cursor] != 44:return -1
		cursor = INDEX._space(bytes,cursor + 1)
	return -1
