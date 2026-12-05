extends RefCounted
## An optional, release-pinned seed of the game's own first-run bakes.
## No saves, configuration, originals or executable resources are mounted.
const PIN_PATH := "res://startup_bake_pin.json"
const BUILD_PIN_PATH := "res://prepared_startup/source523_seed.json"
const APK_PROOF_PATH := "res://prepared_startup/builtin_startup_proof.json"
const BUILD_PIN_SCHEMA := "twilight.current523.startup-build.v1"
const MAX_BUILD_PINS := 12
const REUSE_PATH := "res://startup_bake_reuse.json"
const REUSE_SCHEMA := "twilight.current523.startup-bake-reuse.v1"
const ITEM_TEMPLATE_REUSE_SCHEMA := "twilight.current523.item-template-reuse.v2"
const INSTALLED_REUSE_SCHEMA := "twilight.current523.installed-seed-reuse.v1"
const PUBLISHED_REUSE_SCHEMA := "twilight.current523.published-seed-reuse.v1"
const RELEASE_DOWNLOAD := "https://github.com/zoog136-hash/Twm/releases/download/"
const BUILD_INFO_PATH := "res://build_info.json"
const ACTIVE_UPDATE_PATH := "user://update/active.json"
const MAX_UPDATE_BYTES := 2_000_000_000
const FOLDER := "startup_bakes"
const INDEX := "startup_bakes.json"
const SCHEMA := "twilight.current523.startup-bakes.v1"
const COMPACT := "godot-zstd.v1"
const CHUNK := 1024 * 1024
const MAX_INDEX := 256 * 1024
const MAX_FILES := 700
const MAX_PAYLOAD := 1536 * 1024 * 1024

static var _root := ""
static var _files: Dictionary = {}
static var _installed_index := ""
static var _prepared_files: Dictionary = {}
static var _reuse: Dictionary = {}
static var _installed_reuse: Dictionary = {}
static var _published: Dictionary = {}
static var _downloads: Array[Dictionary] = []

var _zip: ZIPReader
var _target := ""
var _manifest: PackedByteArray
var _entries: Dictionary
var _names: Array
var _file_index := 0
var _chunk_index := 0
var _length := 0
var _key := ""
var _written := 0
var _total := 0
var _output: FileAccess
var _digest: HashingContext
var _decoded: FileAccess
var _decoded_remaining: int = 0
var done := false
var problem := ""

static func _sha(value: Variant) -> bool:
	return value is String and value.length() == 64 and value.is_valid_hex_number(false)

static func pin() -> Dictionary:
	var file := FileAccess.open(PIN_PATH, FileAccess.READ)
	if file == null or file.get_length() < 2 or file.get_length() > 4096: return {}
	var value: Variant = JSON.parse_string(file.get_as_text())
	if not value is Dictionary or not _sha(value.get("archive_sha256")) or not _sha(value.get("index_sha256")): return {}
	if not _size_ok(value.get("archive_bytes")): return {}
	return value

## A published receipt is usable after select() checks the built-in APK or
## mounted OTA and the selected source. Private APK pins match the source.
static func build_pins(source: String) -> Array:
	if not _sha(source): return []
	if source == _published.get("source"): return _published.pins.duplicate(true)
	var value := _build_receipt(_bounded_bytes(BUILD_PIN_PATH, 4096))
	if value.has("release_tag") or value.get("source") != source: return []
	return _build_pin_entries(value)

static func _build_receipt(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty(): return {}
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not parsed is Dictionary or parsed.get("schema") != BUILD_PIN_SCHEMA or not _sha(parsed.get("source")): return {}
	return parsed

static func _build_pin_entries(value: Dictionary) -> Array:
	var archives: Variant = value.get("archives")
	if not archives is Array or archives.is_empty() or archives.size() > MAX_BUILD_PINS: return []
	var indexes: Dictionary = {}
	var digests: Dictionary = {}
	for archive: Variant in archives:
		if not archive is Dictionary or not _sha(archive.get("index_sha256")) or not _sha(archive.get("archive_sha256")): return []
		if not _size_ok(archive.get("archive_bytes")) or archive.archive_bytes >= 100_000_000: return []
		if indexes.has(archive.index_sha256) or digests.has(archive.archive_sha256): return []
		indexes[archive.index_sha256] = true
		digests[archive.archive_sha256] = true
	return archives

static func installation_pin(source: String, length: int, digest: String = "") -> Dictionary:
	var pins: Array = build_pins(source)
	pins.append(pin())
	for candidate: Dictionary in pins:
		if candidate.get("archive_bytes") == length and (digest.is_empty() or candidate.get("archive_sha256") == digest):
			return candidate
	return {}

## Called after no pin matched the file length. Only display bounded
## receipt metadata. This path never authorizes the selected file.
static func installation_preflight_issue(source: String) -> String:
	if not _sha(source): return "source_unconfigured"
	if not build_pins(source).is_empty(): return "archive_size_mismatch"
	var receipt := _build_receipt(_bounded_bytes(BUILD_PIN_PATH, 4096))
	if not receipt.is_empty() and not receipt.has("release_tag") and receipt.source != source:
		return "source_mismatch"
	return "receipt_unavailable"

static func _size_ok(value: Variant) -> bool:
	return _positive_int(value, MAX_PAYLOAD)

static func _positive_int(value: Variant, limit: int) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value == floorf(float(value)) and value > 0 and value <= limit

static func storage_size(meta: Dictionary) -> int:
	return int(meta.get("stored_bytes", meta.get("bytes", -1)))

static func storage_digest(meta: Dictionary) -> String:
	return str(meta.get("stored_sha256", meta.get("sha256", "")))

static func _hash(bytes: PackedByteArray) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	return digest.finish().hex_encode()

static func _decode(bytes: PackedByteArray, expected: String) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MAX_INDEX or _hash(bytes) != expected: return {}
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not parsed is Dictionary or parsed.get("schema") != SCHEMA or not parsed.get("files") is Dictionary: return {}
	var files: Dictionary = parsed.files
	if files.is_empty() or files.size() > MAX_FILES: return {}
	var total: int = 0
	for key: String in files:
		if not key.is_valid_identifier() or key.length() > 180: return {}
		var entry: Variant = files[key]
		if not entry is Dictionary or not _sha(entry.get("key")) or not _sha(entry.get("sha256")): return {}
		var length: Variant = entry.get("bytes")
		if not _size_ok(length): return {}
		if entry.has("encoding") or entry.has("stored_bytes") or entry.has("stored_sha256"):
			if entry.get("encoding") != COMPACT or not _size_ok(entry.get("stored_bytes")) \
				or entry.stored_bytes >= length or not _sha(entry.get("stored_sha256")): return {}
		total += int(length)
		if total > MAX_PAYLOAD: return {}
	return files

## The manifest is a resource of the new release. The release builder only
## lists entries whose independently produced output bytes match a pinned older
## archive. A device still needs the current producer key and verified bytes.
static func _decode_reuse(bytes: PackedByteArray, source: String) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MAX_INDEX or not _sha(source): return {}
	var value: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	var version: Dictionary = Engine.get_version_info()
	var engine := str(version.get("string", "")) + "|" + str(version.get("hash", ""))
	if not value is Dictionary or value.get("engine") != engine: return {}
	var two_versions: bool = value.get("schema") == ITEM_TEMPLATE_REUSE_SCHEMA
	if value.get("schema") != REUSE_SCHEMA and not two_versions: return {}
	if value.get("source") != source or not value.get("files") is Dictionary: return {}
	var index: Variant = value.get("index_sha256")
	if not index is String or (not index.is_empty() and not _sha(index)): return {}
	var files: Dictionary = value.files
	if files.size() > MAX_FILES: return {}
	if two_versions and (value.size() != 6 or not index.is_empty() or not _sha(value.get("build_sha256")) \
		or files.size() != 1 or not files.has("native_item_templates")): return {}
	for name: String in files:
		var row: Variant = files[name]
		if not name.is_valid_identifier() or name.length() > 180 or not row is Dictionary: return {}
		if not _sha(row.get("previous_key")) or not _sha(row.get("key")) or row.previous_key == row.key: return {}
		if not _sha(row.get("sha256")) or not _size_ok(row.get("bytes")): return {}
		if two_versions:
			if row.size() != 5 or not _sha(row.get("earlier_key")) or row.earlier_key in [row.previous_key, row.key]: return {}
		elif row.has("earlier_key"): return {}
	var decoded := {"index_sha256": index, "files": files}
	if two_versions: decoded["build_sha256"] = value.build_sha256
	return decoded

static func reusable(name: String, previous: Dictionary, current_key: String) -> bool:
	var row: Variant = (_reuse.get("files", {}) as Dictionary).get(name)
	var stored_key: Variant = previous.get("key")
	return row is Dictionary and row.key == current_key \
		and (row.previous_key == stored_key or (row.has("earlier_key") and row.earlier_key == stored_key)) \
		and row.sha256 == previous.get("sha256") and row.bytes == previous.get("bytes")

## The installed pack selection owns this path. Nothing is extracted
## at startup. Every consumer still requests its original, code-keyed bake.
static func select(base: String, expected: String, source: String = "") -> void:
	_root = ""
	_files = {}
	_installed_index = ""
	_prepared_files = {}
	_reuse = {}
	_installed_reuse = {}
	_published = {}
	_downloads.clear()
	if base.is_empty(): return
	var proof := _bounded_bytes(REUSE_PATH, MAX_INDEX)
	var receipt_bytes := _bounded_bytes(BUILD_PIN_PATH, 4096)
	var receipt := _build_receipt(receipt_bytes)
	if receipt.has("release_tag"):
		var receipt_sha := _hash(receipt_bytes)
		if _running_builtin_apk():
			var builtin_proof := _bounded_bytes(APK_PROOF_PATH, MAX_INDEX)
			_published = _published_selection(builtin_proof, receipt, receipt_sha, source, true)
		else:
			_published = _published_selection(proof, receipt, receipt_sha, source)
		if not _published.is_empty(): refresh_published(base)
		return
	# Device caches can be proven independently of the optional seed pin.
	_reuse = _decode_reuse(proof, source)
	if _reuse.has("build_sha256") and not _selected_ota_matches(_reuse.build_sha256):
		_reuse = {}
	if _reuse.is_empty():
		var installed_proof := _decode_installed_reuse(proof, source)
		if not installed_proof.is_empty() and _selected_ota_matches(installed_proof.build_sha256):
			_installed_reuse = _select_installed_reuse(base, installed_proof)
	for candidate: Dictionary in build_pins(source):
		var directory: String = base.path_join(FOLDER).path_join(candidate.index_sha256)
		var installed := _read_index(directory, candidate.index_sha256)
		for name: String in installed:
			_prepared_files[name] = {"meta": installed[name], "path": directory.path_join(name + ".bin")}
	if not _sha(expected): return
	var directory := base.path_join(FOLDER).path_join(expected)
	_files = _read_index(directory, expected)
	if not _files.is_empty():
		_root = directory
		_installed_index = expected

static func _running_builtin_apk() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null: return false
	var updater := tree.root.get_node_or_null("Updater")
	if updater == null: return false
	# A marker can be empty or describe a pack that failed to mount.
	var active: Variant = updater.get("active")
	return active is Dictionary and active.is_empty()

static func _read_index(directory: String, expected: String) -> Dictionary:
	var file := FileAccess.open(directory.path_join(INDEX), FileAccess.READ)
	if file == null or file.get_length() > MAX_INDEX: return {}
	return _decode(file.get_buffer(file.get_length()), expected)

## Installed-seed and two-version proofs belong to one exact OTA. The downloader
## records the release SHA after checking it. Recheck that file before letting
## this optional proof authorize any installed data on a later start.
static func _selected_ota_matches(build_sha256: String) -> bool:
	var build := _bounded_bytes(BUILD_INFO_PATH, 4096)
	if build.is_empty() or _hash(build) != build_sha256: return false
	var active_bytes := _bounded_bytes(ACTIVE_UPDATE_PATH, 4096)
	if active_bytes.is_empty(): return false
	var info: Variant = JSON.parse_string(build.get_string_from_utf8())
	var active: Variant = JSON.parse_string(active_bytes.get_string_from_utf8())
	if not info is Dictionary or info.get("schema") != "twilight-build-info-v1" or not active is Dictionary: return false
	var version: Variant = info.get("version_code")
	if not _size_ok(version) or info.get("version_name") != "523.%d" % int(version) or not _sha(info.get("compat_key")): return false
	for field: String in ["version_code", "version_name", "compat_key"]:
		if info.get(field) != active.get(field): return false
	var name: Variant = active.get("file")
	var length: Variant = active.get("size")
	if not name is String or not name.is_valid_filename() or not name.ends_with(".pck") or not _sha(active.get("sha256")): return false
	if not _positive_int(length, MAX_UPDATE_BYTES): return false
	var path := "user://update/".path_join(name)
	return FileAccess.file_exists(path) and FileAccess.get_size(path) == int(length) and FileAccess.get_sha256(path) == active.sha256

static func _bounded_bytes(path: String, limit: int) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 2 or file.get_length() > limit: return PackedByteArray()
	return file.get_buffer(file.get_length())

## Authorizes individual entries of already installed, previously pinned
## shards. Unlike a build pin, this cannot authorize installing a ZIP.
static func _decode_installed_reuse(bytes: PackedByteArray, source: String) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MAX_INDEX or not _sha(source): return {}
	var value: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not value is Dictionary or value.get("schema") != INSTALLED_REUSE_SCHEMA or value.get("source") != source: return {}
	var version: Dictionary = Engine.get_version_info()
	var engine := str(version.get("string", "")) + "|" + str(version.get("hash", ""))
	if value.get("engine") != engine or not _sha(value.get("build_sha256")): return {}
	return value if _valid_proof_indexes(value.get("indexes")) else {}

static func _valid_proof_indexes(indexes: Variant) -> bool:
	if not indexes is Dictionary or indexes.is_empty() or indexes.size() > MAX_BUILD_PINS: return false
	var names: Dictionary = {}
	var total: int = 0
	for index: String in indexes:
		if not _sha(index) or not indexes[index] is Dictionary or indexes[index].is_empty(): return false
		for name: String in indexes[index]:
			var row: Variant = indexes[index][name]
			if not name.is_valid_identifier() or name.length() > 180 or names.has(name) or not row is Dictionary: return false
			if not _sha(row.get("previous_key")) or not _sha(row.get("key")) or not _sha(row.get("sha256")) or not _size_ok(row.get("bytes")): return false
			names[name] = true
			total += int(row.bytes)
			if names.size() > MAX_FILES or total > MAX_PAYLOAD: return false
	return true

static func _published_selection(bytes: PackedByteArray, receipt: Dictionary, receipt_sha: String, source: String, builtin_apk: bool = false) -> Dictionary:
	if not _sha(source) or bytes.is_empty(): return {}
	var tag: Variant = receipt.get("release_tag")
	if not tag is String or not tag.begins_with("startup-523."): return {}
	var number: String = tag.trim_prefix("startup-523.")
	if number.is_empty() or number.length() > 8 or not number.is_valid_int() or str(int(number)) != number or int(number) <= 0: return {}
	var pins := _build_pin_entries(receipt)
	if pins.is_empty(): return {}
	var value: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not value is Dictionary or value.get("schema") != PUBLISHED_REUSE_SCHEMA or value.get("pin_sha256") != receipt_sha: return {}
	var version := Engine.get_version_info()
	if value.get("engine") != str(version.get("string", "")) + "|" + str(version.get("hash", "")): return {}
	var sources: Variant = value.get("sources")
	if not sources is Dictionary or sources.size() > 2 or not sources.has(receipt.source) or not sources.has(source): return {}
	var indexes: Variant = sources[source]
	if not _valid_proof_indexes(indexes) or not _sha(value.get("build_sha256")): return {}
	for index: String in indexes:
		if not pins.any(func(row: Dictionary) -> bool: return row.index_sha256 == index): return {}
	if builtin_apk:
		if _hash(_bounded_bytes(BUILD_INFO_PATH, 4096)) != value.build_sha256: return {}
	elif not _selected_ota_matches(value.build_sha256): return {}
	return {"source": source, "tag": tag, "pins": pins, "indexes": indexes}

## The installer only calls this after authenticating a complete shard.
## Do not hash the entire OTA again or make a partial index visible.
static func refresh_published(base: String) -> void:
	if _published.is_empty(): return
	_downloads.clear()
	var installed: Dictionary = {}
	for part: int in range(_published.pins.size()):
		var row: Dictionary = _published.pins[part]
		var index: String = row.index_sha256
		if not _published.indexes.has(index): continue
		var directory := base.path_join(FOLDER).path_join(index)
		var entries := _read_index(directory, index)
		if entries.is_empty():
			var filename := "twilight523-startup-%02d.zip" % (part + 1)
			_downloads.append({"name": filename, "bytes": int(row.archive_bytes),
				"url": RELEASE_DOWNLOAD + _published.tag + "/" + filename})
		else:
			installed[index] = entries
	_installed_reuse = _select_installed_reuse(base, _published, installed)

static func pending_downloads(source: String) -> Array[Dictionary]:
	var pending: Array[Dictionary] = []
	if source == _published.get("source"): pending = _downloads.duplicate(true)
	return pending

static func _select_installed_reuse(base: String, proof: Dictionary, installed: Variant = null) -> Dictionary:
	var selected: Dictionary = {}
	for index: String in proof.indexes:
		var directory := base.path_join(FOLDER).path_join(index)
		var original: Dictionary = _read_index(directory, index) if installed == null else installed.get(index, {})
		for name: String in proof.indexes[index]:
			var row: Dictionary = proof.indexes[index][name]
			var meta: Variant = original.get(name)
			if not meta is Dictionary or meta.key != row.previous_key or meta.sha256 != row.sha256 or meta.bytes != row.bytes:
				continue
			selected[name] = {"entry": {"meta": meta, "path": directory.path_join(name + ".bin"), "reused": true},
				"key": row.key}
	return selected

static func entry(name: String, key: String) -> Dictionary:
	var prepared: Variant = _prepared_files.get(name)
	# A fresh runtime request still supplies its original producer key. Return
	# a new entry because the caller annotates it with lookup diagnostics.
	if prepared is Dictionary and prepared.meta.key == key:
		return prepared.duplicate()
	var carried: Variant = _installed_reuse.get(name)
	if carried is Dictionary and carried.key == key:
		return carried.entry.duplicate()
	if _root.is_empty(): return {}
	var meta: Variant = _files.get(name)
	if not meta is Dictionary: return {}
	var reused: bool = meta.key != key
	# Only a proof generated against this authenticated installed index
	# can change its keys. A device-cache proof has an empty index.
	if reused and (_reuse.get("index_sha256") != _installed_index or not reusable(name, meta, key)): return {}
	return {"meta": meta, "path": _root.path_join(name + ".bin"), "reused": reused}

## The caller hashes the installer-owned ZIP copy before opening it.
func begin(path: String, base: String, installed_pin: Dictionary, archive_sha: String) -> bool:
	problem = ""
	if not _sha(archive_sha) or installed_pin.get("archive_sha256") != archive_sha or not _sha(installed_pin.get("index_sha256")):
		problem = "archive_sha_mismatch"
		return false
	_zip = ZIPReader.new()
	if _zip.open(path) != OK:
		problem = "archive_open_failed"
		return false
	_manifest = _zip.read_file(INDEX)
	var expected: String = installed_pin.index_sha256
	_entries = _decode(_manifest, expected)
	if _entries.is_empty():
		problem = "archive_index_invalid"
		return false
	_target = base.path_join(FOLDER).path_join(expected)
	if DirAccess.make_dir_recursive_absolute(_target) != OK:
		problem = "install_directory_failed"
		return false
	_names = _entries.keys()
	for row: Dictionary in _entries.values():
		_total += storage_size(row) + (int(row.bytes) if row.get("encoding") == COMPACT else 0)
	return true

func progress_text() -> String:
	return "시작 데이터 설치 중 · %d / %d MB" % [_written >> 20, _total >> 20]

## One bounded decompression/write per step. A published manifest only
## references authenticated files. Each replacement is atomic on restart.
func advance() -> void:
	if done or not problem.is_empty(): return
	if _decoded != null:
		_verify_decoded()
		return
	if _file_index == _names.size():
		var pending := _target.path_join(INDEX + ".part")
		var file := FileAccess.open(pending, FileAccess.WRITE)
		if file == null: _fail("index_open"); return
		var saved := file.store_buffer(_manifest) and file.get_error() == OK
		file.close()
		if not saved or DirAccess.rename_absolute(pending, _target.path_join(INDEX)) != OK: _fail("index_write"); return
		done = true
		return
	if _output == null:
		_key = _names[_file_index]
		_length = storage_size(_entries[_key])
		_chunk_index = 0
		_output = FileAccess.open(_target.path_join(_key + ".part"), FileAccess.WRITE)
		if _output == null: _fail("data_open"); return
		_digest = HashingContext.new()
		_digest.start(HashingContext.HASH_SHA256)
	var chunk := _zip.read_file("data/%s/%d" % [_key, _chunk_index])
	var count := mini(CHUNK, _length - _chunk_index * CHUNK)
	if chunk.size() != count or _digest.update(chunk) != OK or not _output.store_buffer(chunk) or _output.get_error() != OK:
		_fail("data_write"); return
	_written += count
	_chunk_index += 1
	if _chunk_index * CHUNK < _length: return
	_output.close()
	_output = null
	var meta: Dictionary = _entries[_key]
	if _digest.finish().hex_encode() != storage_digest(meta):
		_fail("data_verify"); return
	if meta.get("encoding") == COMPACT:
		# Bind the stored representation to the existing canonical bake once
		# at install. Restarts authenticate the smaller representation.
		_decoded = FileAccess.open_compressed(_target.path_join(_key + ".part"), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		if _decoded == null or _decoded.get_length() != int(meta.bytes):
			_fail("decoded_size"); return
		_decoded_remaining = int(meta.bytes)
		_digest.start(HashingContext.HASH_SHA256)
		return
	_publish_member()

func _verify_decoded() -> void:
	var count := mini(CHUNK, _decoded_remaining)
	var bytes := _decoded.get_buffer(count)
	if bytes.size() != count or _digest.update(bytes) != OK:
		_fail("decoded_read"); return
	_decoded_remaining -= count
	_written += count
	if _decoded_remaining > 0: return
	_decoded.close()
	_decoded = null
	if _digest.finish().hex_encode() != _entries[_key].sha256:
		_fail("decoded_verify"); return
	_publish_member()

func _publish_member() -> void:
	if DirAccess.rename_absolute(_target.path_join(_key + ".part"), _target.path_join(_key + ".bin")) != OK:
		_fail("data_rename"); return
	_key = ""
	_file_index += 1

func _fail(reason: String) -> void:
	problem = reason
	close()

func close() -> void:
	if _zip != null:
		_zip.close()
		_zip = null
	if _output != null:
		_output.close()
		_output = null
	if _decoded != null:
		_decoded.close()
		_decoded = null
	if not _target.is_empty():
		if not _key.is_empty(): DirAccess.remove_absolute(_target.path_join(_key + ".part"))
		DirAccess.remove_absolute(_target.path_join(INDEX + ".part"))
