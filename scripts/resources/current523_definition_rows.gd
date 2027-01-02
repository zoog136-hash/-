extends RefCounted
## Read-only access to the already supplied original definition archive.
## No installation, grants, aliases, saved ownership or generated media.
const SOURCE_SHA := "d5192c3c735ff95c6b181bf2d4d77448d8b562fdb28dbd43f897fa4eae1f4832"
const SOURCE_BYTES: int = 25031173
const INSTALLED := "user://growth96_definitions/source.zip"
const EXISTING_ARCHIVES := [
	INSTALLED,"user://source_rules/death523.zip","user://title523/source.zip",
	# Exact existing original-ZIP receivers, after the original priorities.
	# tj/source523.gd::CACHE (its SHA is SOURCE_SHA).
	"user://tj523-source.zip",
	# cards/relic_spell_levels.gd::INSTALLED (same SHA and SOURCE_BYTES).
	"user://source_rules/relic-patch523.zip",
	# unconfirmed523/source523.gd::SOURCE_PATH (same SHA and SOURCE_BYTES).
	"user://unconfirmed523/source.zip",
	# skills/spell_group_conversion.gd::DEFAULT_SOURCE (same SOURCE_SHA).
	"user://sources/lineagem_patch523_all_content_validated_and_508_520_deltas.zip",
	# growth/half_elixir_runtime.gd::ROOT + source_for()'s saved SHA suffix.
	# Only this exact original identity is a candidate; no save is inspected or
	# rebound, and no other saved-SHA archive or derived pack is searched.
	"user://half_elixir523/packs/"+SOURCE_SHA+".zip",
]
const CUT = preload("res://scripts/resources/current523_cut_tables.gd")
## Tables the user cut from the game: never loaded through this reader.
const EXCLUDED_TABLES: Dictionary = CUT.TABLES
static var _archive: ZIPReader
static var _archive_path := ""
static var _tables: Dictionary = {}
static var _relations: Dictionary = {}
static var _small_reference_rows: Dictionary = {}
static var _exclusion_owner: Script
static var _exclusion_fields: bool = false
static var _metadata: Dictionary = {}
static var _consumable_territories: Variant = null
static var _problem := ""
static var _not_installed := false
## The frame and environment of the last full resolution of the open archive.
## _open() runs for nearly every row read (~100 per item while item templates
## rebuild, ~3 million file checks per rebuild), and each call re-resolved the
## candidate archives through file_exists()/open(). Within one frame and an
## unchanged TWILIGHT_PATCH523_CONTENT the open archive is reused; every
## candidate receiver holds the same pinned original (SOURCE_SHA/SOURCE_BYTES),
## so a receiver appearing mid-frame changes no content. reset() clears it.
static var _resolved_frame: int = -1
static var _resolved_env: String = ""
## Process-local invalidation epoch for short-lived derived read caches. Even
## reopening the same pinned archive after reset is a new read lifetime.
## This is not persisted, part of identity(), or a substitute for the source pin.
static var _cache_generation: int = 0

static func cache_generation() -> int:
	return _cache_generation

static func reset() -> void:
	_resolved_frame = -1
	_resolved_env = ""
	_cache_generation += 1
	if _archive != null: _archive.close()
	_archive = null
	_archive_path = ""
	_verified_sha = ""
	_verified_bytes = -1
	_tables.clear()
	_store_failures.clear()
	_relations.clear()
	_small_reference_rows.clear()
	_exclusion_owner = null
	_exclusion_fields = false
	_integer_fields.clear()
	_metadata.clear()
	_consumable_territories = null
	_problem = ""
	_not_installed = false

## Drops what the reader keeps only to answer later queries faster, after
## start-up has read what it needs (Lineage M style: rows stay on storage):
## the columns read from disk tables, the small packed tables (read again from
## their verified device bake on the next query), most relation indexes and the
## parsed archive index. The verified archive, its identity, disk table handles
## (row offsets; reopening one would hash the whole file again), the problem
## and store-failure records stay. Every later query returns the same values.
## Returns released counts plus the number of bounded encounter indexes kept.
## This only frees acceleration data for the same verified archive; logical
## source values and cache_generation() remain unchanged. reset() invalidates
## source-dependent read lifetimes instead.
## Tables this device has opened, kept in a small list next to the stored
## tables. After an update changes a stored table's key, the loading screen
## converts these again (prepare_used_tables) instead of the game converting
## each one in the middle of play (seconds per large table on a phone).
const USED_LIST := "user://current523_bake/definition_tables_used.json"
static var _used_saved: Dictionary = {}
static var _used_loaded: bool = false

static func used_tables() -> PackedStringArray:
	_load_used()
	var names := PackedStringArray(_used_saved.keys())
	names.sort()
	return names

static func _load_used() -> void:
	if _used_loaded: return
	_used_loaded = true
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(USED_LIST)) if FileAccess.file_exists(USED_LIST) else null
	if value is Array:
		for name: Variant in value:
			if name is String and (name as String).is_valid_identifier() and not name in EXCLUDED_TABLES: _used_saved[name] = true

## Adds the tables opened in this process to the list (writes only when new).
static func remember_used_tables() -> int:
	_load_used()
	var added: int = 0
	for table: String in _tables.keys():
		if not _used_saved.has(table) and table.is_valid_identifier():
			_used_saved[table] = true
			added += 1
	if added > 0:
		DirAccess.make_dir_recursive_absolute(USED_LIST.get_base_dir())
		var file := FileAccess.open(USED_LIST + ".part", FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(used_tables()))
			file.close()
			DirAccess.rename_absolute(USED_LIST + ".part", USED_LIST)
	return added

## True when this table's stored form for the current original and format is
## on the device (its key matches; contents are verified when opened).
static func stored_current(table: String) -> bool:
	if not _open() or not _archive.file_exists("content/"+table+".json"): return true
	var on_disk: bool = int(table_metadata(table).get("row_count", 0)) >= DISK_ROWS
	var name := ("disk_" if on_disk else "definitions_") + table
	return not _existing_store_key(name, table, _bake_key(table)).is_empty()

## Tables kept in the archive and opened on demand only, never converted on
## the loading screen even when an earlier run used them: DialogData_Korean
## (NPC talk text, 5,427 rows) is no longer read by an NPC tap since NPCs open
## their function directly (2026-11-19); converting it cost ~170 ms (PC) and
## 1.7 MB of stored form after every update.
const PREPARE_ON_DEMAND_ONLY: Dictionary = {"DialogData_Korean": true}

## Used tables whose stored form is missing or outdated.
static func tables_to_prepare() -> PackedStringArray:
	var missing := PackedStringArray()
	if _not_installed or not _open(): return missing
	for table: String in used_tables():
		if PREPARE_ON_DEMAND_ONLY.has(table): continue
		if not stored_current(table): missing.append(table)
	return missing

## Converts one table to its stored form now; the in-memory copy is released
## by the caller with release_caches() once preparation ends.
static func prepare_table(table: String) -> bool:
	return not _store(table).is_empty()

## Only indexes of actually queried NPC inputs may survive World release.
## Never open an extra table on the loading screen. The switch is diagnostic:
## off retains the former lazy index builder/release policy for total-cost A/B.
const ENCOUNTER_RELATIONS: Dictionary = {
	"NpcAttack": "NpcClassID", "NpcAttribute": "NpcClassID",
	"NpcSpecialResistance": "NpcClassID", "SpellClass": "ID",
}
const ENCOUNTER_INDEX_BYTES: int = 2 * 1024 * 1024
static var npc_fast_index_builds: int = 0

static func npc_index_fast_enabled() -> bool:
	return OS.get_environment("TWILIGHT_NPC_RELATION_FAST") != "0"

## Keep only compact indexes within a fixed total budget across both loading
## and World's release. Disk handles already survive release; columns do not.
## reset()/source changes still discard everything. Fallback group dictionaries
## are not retained, and a too-large index simply uses the normal later read.
static func _encounter_indexes() -> Dictionary:
	var retained: Dictionary = {}
	var remaining: int = ENCOUNTER_INDEX_BYTES
	for table: String in ENCOUNTER_RELATIONS:
		var key: String = table + ":" + str(ENCOUNTER_RELATIONS[table])
		var relation: Dictionary = _relations.get(key, {})
		if not relation.get("keys") is PackedInt64Array or not relation.get("starts") is PackedInt32Array or not relation.get("rows") is PackedInt32Array: continue
		var bytes: int = relation.keys.size() * 8 + relation.starts.size() * 4 + relation.rows.size() * 4
		if bytes > remaining: continue
		retained[key] = relation
		remaining -= bytes
	return retained

static func release_caches() -> Dictionary:
	var retained: Dictionary = _encounter_indexes() if npc_index_fast_enabled() else {}
	var released: Dictionary = {"tables": 0, "disk_columns": 0, "relations": _relations.size() - retained.size(), "encounter_indexes": retained.size()}
	for table: String in _tables.keys():
		var store: Variant = _tables[table]
		if store is Dictionary and (store as Dictionary).has("disk"):
			var disk: Variant = store.disk
			released.disk_columns += (disk.loaded as Dictionary).size()
			(disk.loaded as Dictionary).clear()
		else:
			_tables.erase(table)
			released.tables += 1
	_relations = retained
	_small_reference_rows.clear()
	_metadata.clear()
	return released

static func problem() -> String:
	return _problem

## True only when no ZIP was named and none is present on disk. A ZIP that is
## present but unreadable, named empty, or has another identity is not this
## state: those stay problems that protect existing owned data.
static func not_installed() -> bool:
	_open()
	return _not_installed

static func _open() -> bool:
	_not_installed = false
	var explicit: bool = OS.has_environment("TWILIGHT_PATCH523_CONTENT")
	var path: String = OS.get_environment("TWILIGHT_PATCH523_CONTENT")
	var env_state: String = ("1:" + path) if explicit else "0:"
	if _archive != null and _resolved_frame == Engine.get_process_frames() and _resolved_env == env_state: return true
	var resolved: bool = _open_resolved(explicit, path)
	if resolved and _archive != null:
		_resolved_frame = Engine.get_process_frames()
		_resolved_env = env_state
	return resolved

static func _open_resolved(explicit: bool, path: String) -> bool:
	if explicit and path.is_empty():
		if _archive != null: reset()
		_problem = "원본523 정의 ZIP 경로를 빈 값으로 명시했습니다. 다른 입력으로 우회하지 않습니다."
		return false
	if not explicit:
		for existing: String in EXISTING_ARCHIVES:
			if FileAccess.file_exists(existing):
				path = existing
				break
			# file_exists() can also be false for an inaccessible input. Only an
			# actual missing-file result permits the next original-ZIP receiver.
			var candidate := FileAccess.open(existing,FileAccess.READ)
			var candidate_error: Error = FileAccess.get_open_error()
			if candidate != null:
				candidate.close()
				path = existing
				break
			if candidate_error != ERR_FILE_NOT_FOUND:
				path = existing
				break
		if path.is_empty(): path = INSTALLED
	if _archive != null and path == _archive_path: return true
	if _archive != null: reset()
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null:
		var open_error: Error = FileAccess.get_open_error()
		_not_installed = not explicit and open_error == ERR_FILE_NOT_FOUND
		_problem = "보유 원본523 정의 ZIP을 읽을 수 없습니다: "+error_string(open_error)+". 기존 정의와 소유 상태는 보존합니다."
		return false
	var size: int = file.get_length()
	file.close()
	var measured_sha: String = FileAccess.get_sha256(path)
	if size != SOURCE_BYTES or measured_sha != SOURCE_SHA:
		_problem = "원본523 정의 ZIP 정체가 다릅니다. 참조 관계를 추정하지 않습니다."
		return false
	var archive := ZIPReader.new()
	if archive.open(path) != OK:
		_problem = "원본523 정의 ZIP을 읽을 수 없습니다."
		return false
	_archive = archive
	_archive_path = path
	# Bakes key on what was actually measured here, not on the pin constant, so
	# a later change of how the original is pinned (e.g. receipts) can never
	# reuse a bake made from a different archive.
	_verified_sha = measured_sha
	_verified_bytes = size
	_problem = ""
	return true

static func identity() -> Dictionary:
	if not _open(): return {}
	return {"kind":"twilight.current523.original-definitions.v1","source_snapshot":"patch523","source_sha256":_verified_sha,"source_bytes":_verified_bytes}

## JSON turns identity()["source_bytes"] into a float, and a Dictionary with
## 25031173.0 is not == one with 25031173, so every 523 item receipt read
## back from a save failed its archive check (owner state "증명 불일치").
## Restores the integer in place for every identity dictionary in `value`.
static func normalize_loaded_identities(value: Variant) -> void:
	var pending: Array = [value]
	while not pending.is_empty():
		var item: Variant = pending.pop_back()
		if item is Dictionary:
			var dict: Dictionary = item
			if dict.get("kind") == "twilight.current523.original-definitions.v1":
				var bytes: Variant = dict.get("source_bytes")
				if bytes is float and is_equal_approx(bytes, roundf(bytes)): dict["source_bytes"] = int(bytes)
			for child: Variant in dict.values():
				if child is Dictionary or child is Array: pending.append(child)
		elif item is Array:
			for child: Variant in item:
				if child is Dictionary or child is Array: pending.append(child)

## JSON also turns every integer of a 523 ownership proof (receipts, the use
## ledger, partitions) into a float, and a Dictionary of floats is never ==
## the integer row rebuilt in memory ("잔량·소비 장부 불일치" after reload).
## Restores whole floats to int inside `value` (only call it on proof data).
## Copies of original definition rows (source_original_item and the other
## heavy native fields) stay as parsed: the original rows are float-typed too.
static func normalize_loaded_integers(value: Variant) -> Variant:
	if value is float and is_equal_approx(value, roundf(value)) and absf(value) <= 9007199254740991.0: return int(value)
	if value is Dictionary:
		for key: Variant in (value as Dictionary).keys():
			if str(key) in preload("res://scripts/loot/current523_native_fields.gd").HEAVY: continue
			value[key] = normalize_loaded_integers(value[key])
	elif value is Array:
		for index: int in (value as Array).size(): value[index] = normalize_loaded_integers(value[index])
	return value

## Restores the integer types of the 523 ownership proof data in a parsed save.
static func normalize_loaded_save(data: Dictionary) -> void:
	normalize_loaded_identities(data)
	_normalize_native_ownership(data)
	# All characters share quantity journals. Inactive receipts must have the
	# same integer proof representation as the active bag and shared journal.
	var account: Variant = data.get("character_account",{})
	if not account is Dictionary: return
	if account.get("shared") is Dictionary: _normalize_native_ownership(account.shared)
	var characters: Variant = account.get("characters",[])
	if not characters is Array: return
	for record: Variant in characters:
		if record is Dictionary and record.get("state") is Dictionary:
			_normalize_native_ownership(record.state)

static func _normalize_native_ownership(data: Dictionary) -> void:
	const RECEIPT := "source_native_stack_receipt"
	if data.get("consumable_state") is Dictionary: normalize_loaded_integers(data.consumable_state)
	var holders: Array = []
	if data.get("item_instances") is Dictionary: holders.append(data.item_instances)
	if data.get("warehouse") is Dictionary and data.warehouse.get("instances") is Dictionary: holders.append(data.warehouse.instances)
	for holder: Dictionary in holders:
		for entry: Variant in holder.values():
			if entry is Dictionary and entry.has(RECEIPT): normalize_loaded_integers(entry[RECEIPT])
	if data.get("ground_drops") is Array:
		for drop: Variant in data.ground_drops:
			if drop is Dictionary and drop.get("physical_item") is Dictionary and drop.physical_item.get("data") is Dictionary and drop.physical_item.data.has(RECEIPT):
				normalize_loaded_integers(drop.physical_item.data[RECEIPT])

## Bake key part for the archive verified in _open(); "" when none is open.
static var _verified_sha: String = ""
static var _verified_bytes: int = -1
static func verified_key() -> String:
	if not _open() or _verified_sha.is_empty() or _verified_bytes < 0: return ""
	return _verified_sha + ":" + str(_verified_bytes)

static func archive_path() -> String:
	# Reuse existing whole-archive parsers without copying/installing another
	# input. Callers must retain their own parsing guards and never save this path.
	return _archive_path if _open() else ""

static func declared_exclusion(table: String, row: Dictionary, scope: String = "record") -> Dictionary:
	# PR269 owns the original declarations. Its optional SPI never substitutes
	# local names, ID lists or heuristics when that owner module is unavailable.
	if _exclusion_owner == null:
		var path: String = "res://scripts/quests/source_dummy523.gd"
		if not preload("res://scripts/resources/retired_assets.gd").usable(path): return {}
		var owner: Script = load(path) as Script
		if owner == null or not owner.has_method("evidence"): return {}
		_exclusion_owner = owner
		_exclusion_fields = owner.has_method("evidence_fields")
	var evidence: Variant
	if _exclusion_fields:
		evidence = _exclusion_owner.call("evidence_fields",table,row.get("ID",0),row.get("Name"),scope)
	else:
		evidence = _exclusion_owner.call("evidence",table,row.duplicate(true),scope)
	if not evidence is Dictionary or evidence.get("source_sha256") != SOURCE_SHA or evidence.get("excluded_from_connection") != true: return {}
	return evidence.duplicate(true)

static func table_metadata(table: String) -> Dictionary:
	# Original index provenance for existing derived input formats. These are
	# input metadata, not a new table-use observation or a generated-pack hash.
	if table in EXCLUDED_TABLES or not table.is_valid_identifier() or not _open(): return {}
	if _metadata.is_empty():
		if not _archive.file_exists("index.json"): return {}
		var index: Variant = JSON.parse_string(_archive.read_file("index.json").get_string_from_utf8())
		if not index is Array: return {}
		for entry: Variant in index:
			if not entry is Dictionary or not entry.get("path") is String: continue
			# As bytes: 1,065 entries of 14 fields were 4 MB of small blocks.
			_metadata[entry.path] = var_to_bytes(entry)
	var stored: Variant = _metadata.get("content/"+table+".json")
	return bytes_to_var(stored) if stored != null else {}

# Parsed original tables are kept column-packed. A JSON row dictionary costs
# about 1.2 KB in Godot (Bonus alone, 217,916 rows, was ~255 MB), and the game
# loads ~150 tables at start: the dictionaries alone passed 3 GB and Android
# killed the process for LOW_MEMORY. Columns of numbers are PackedFloat64Array
# (JSON numbers are floats, so callers see exactly the same values and types),
# strings PackedStringArray, everything else a plain Array. Each call still
# returns fresh dictionaries, as the previous duplicate(true) did.
## [store-format-begin] Everything from here to [store-format-end] decides
## what a stored (baked or on-disk) table holds. Changing it requires a new
## STORE_FORMAT; tests/definition_store_format_test.gd enforces this.
static func _store(table: String) -> Dictionary:
	# User-excluded game word filters are never loaded through this reader.
	# The original archive and fixed inventory/byte denominators stay intact.
	if table in EXCLUDED_TABLES:
		_tables.erase(table)
		_problem = "사용자 제외 원본 표: "+table
		return {}
	if not _open(): return {}
	if _tables.has(table): return _tables[table]
	# Table names are member basenames, never paths or external references.
	if table.is_empty() or not table.is_valid_identifier():
		_problem = "원본 표 이름이 유효하지 않습니다."
		return {}
	var member: String = "content/"+table+".json"
	if not _archive.file_exists(member):
		_problem = "원본 표가 없습니다: "+table
		return {}
	# Mobile-style baked table: the packed form of this member, made on this
	# device from the verified archive, skips re-parsing the JSON (a transient
	# several times the table's size) on later starts.
	var bake_key: String = _bake_key(table)
	# Large tables stay on the device's storage: only their row offsets and
	# the columns actually queried are held in memory (DiskTable below).
	var on_disk: bool = int(table_metadata(table).get("row_count", 0)) >= DISK_ROWS
	if on_disk:
		var read_key: String = _stored_read_key("disk_"+table,table,bake_key)
		var opened: Dictionary = _open_disk(table, read_key)
		if not opened.is_empty():
			_tables[table] = opened
			return opened
	var baked: Variant = null if on_disk else BAKE.read("definitions_"+table, _stored_read_key("definitions_"+table,table,bake_key))
	if _valid_store(baked):
		_tables[table] = baked
		return baked
	# A large table whose storage bake failed earlier in this process is not
	# converted again on every query (each attempt is a full conversion); the
	# same problem is reported until reset() or the next start retries it.
	if _store_failures.has(table):
		_problem = str(_store_failures[table])
		return {}
	# Bounded first conversion: the member's bytes are scanned and the rows
	# array is parsed and packed in small batches (see _convert()), so the
	# whole UTF-8 string and every row dictionary never exist at once. The
	# packed result is identical to the former JSON.parse_string() + _pack().
	# Boot progress: one line per cold table conversion (not per row).
	var log_started: int = LOG.begin("def_table", {"table": table, "disk": on_disk})
	var converted: Dictionary = _convert_pinned_member(table,_archive.read_file(member))
	LOG.end("def_table", log_started, {"table": table, "ok": bool(converted.ok)})
	if not converted.ok:
		_problem = ("원본 행 구조가 다릅니다: " if converted.reason == "row" else "원본 표 구조를 읽을 수 없습니다: ")+table
		return {}
	var packed: Dictionary = converted.store
	converted = {}
	if on_disk and not packed.has("rows"):
		var published: Dictionary = _publish_disk(table, bake_key, packed)
		packed = {}
		if published.is_empty():
			_problem = str(_store_failures[table])
			return {}
		_tables[table] = published
		return published
	_tables[table] = packed
	if not on_disk:
		BAKE.write("definitions_"+table, bake_key, packed)
	return packed

## Writes a packed large table to storage and returns the verified, reopened
## disk table. A failed write/commit/reopen is a safe stop for this table
## ({} + a recorded problem, the same contract as an unreadable member)
## instead of keeping the whole packed table resident; originals and saves are
## untouched, and the next start (or reset()) retries the bake.
static func _publish_disk(table: String, bake_key: String, packed: Dictionary) -> Dictionary:
	var reopened: Dictionary = _open_disk(table, bake_key) if _write_disk(table, bake_key, packed) else {}
	if reopened.is_empty() or int(reopened.get("count", -1)) != int(packed.get("count", -2)) or reopened.get("columns") != packed.get("columns"):
		_store_failures[table] = "원본 표 저장소 변환에 실패했습니다(저장 공간·쓰기 권한 확인 후 다시 시작하세요): "+table+". 원본과 저장 데이터는 변경하지 않았습니다."
		return {}
	return reopened

## Large tables whose storage bake failed in this process (table -> problem).
static var _store_failures: Dictionary = {}

const SCAN = preload("res://scripts/resources/reference_sp2_manifest_index.gd")
## Rows parsed per batch of the bounded conversion (and a byte cap per batch),
## so the transient row dictionaries are bounded by the batch, not the table.
const CONVERT_BATCH_ROWS: int = 512
const CONVERT_BATCH_BYTES: int = 1048576

## {ok:true, store} with exactly _pack(JSON.parse_string(text).rows) of the
## member bytes, or {ok:false, reason:"structure"|"row"} exactly when the
## former whole parse failed in the same way. Only one batch of parsed rows
## and the packed columns are alive at a time; the input bytes stay with the
## caller. Anything the byte scanner does not positively recognise (a second BOM,
## trailing bytes, a second "rows" member, a row that is not an object, rows
## with different key sets, a batch that does not parse) falls back to the
## former whole parse, so every result is the former result by construction.
static func _convert(bytes: PackedByteArray) -> Dictionary:
	var streamed: Dictionary = _convert_streaming(bytes)
	return streamed if not streamed.is_empty() else _convert_whole(bytes)

## The offline index certifies the layout and column kinds of exact original
## members. Only matching bytes can skip the generic shape and type scans.
static func _convert_pinned_member(table: String, bytes: PackedByteArray) -> Dictionary:
	var spec: Dictionary=preload("res://scripts/resources/current523_boot_row_spans.gd").TABLES.get(table,{})
	var converted: Dictionary = _convert_pinned_spans(bytes,spec)
	return converted if not converted.is_empty() else _convert(bytes)

static func _convert_pinned_spans(bytes: PackedByteArray, spec: Dictionary) -> Dictionary:
	if spec.is_empty() or bytes.size()!=int(spec.bytes):return {}
	var hash:=HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256)!=OK or hash.update(bytes)!=OK or hash.finish().hex_encode()!=spec.sha:return {}
	var packer:=RowPacker.new()
	var spans: Array = spec.spans
	var kinds: Array = spec.kinds
	if spans.size() % 3 != 0 or kinds.is_empty(): return {}
	for i:int in range(0,spans.size(),3):
		var start:int=spans[i];var end:int=spans[i+1];var count:int=spans[i+2]
		if start<0 or end>bytes.size() or end<=start or end-start>CONVERT_BATCH_BYTES or count<1 or count>CONVERT_BATCH_ROWS:return {}
		var parser:=JSON.new()
		if parser.parse("{\"rows\":["+bytes.slice(start,end).get_string_from_utf8()+"]}")!=OK:return {}
		var rows:Array=parser.data.rows
		if rows.size()!=count or not _append_pinned_batch(packer,rows,kinds):return {}
	if packer.count!=int(spec.rows):return {}
	return {"ok":true,"store":packer.finish()}

static func _append_pinned_batch(packer: RowPacker, rows: Array, kinds: Array) -> bool:
	if packer.count == 0:
		packer.columns = PackedStringArray((rows[0] as Dictionary).keys())
		if packer.columns.size() != kinds.size(): return false
		for kind: int in kinds:
			match kind:
				TYPE_FLOAT: packer.data.append(PackedFloat64Array())
				TYPE_STRING: packer.data.append(PackedStringArray())
				TYPE_NIL: packer.data.append([])
				_: return false
	# The producer verifies the same key insertion order in every row.
	# Fetch its values once through the native Dictionary API.
	var values: Array[Array] = []
	values.resize(rows.size())
	for index: int in rows.size(): values[index] = (rows[index] as Dictionary).values()
	var cells: Array = []
	cells.resize(rows.size())
	for position: int in kinds.size():
		for index: int in rows.size(): cells[index] = values[index][position]
		match int(kinds[position]):
			TYPE_FLOAT:
				var numbers: PackedFloat64Array = packer.data[position]
				packer.data[position] = null
				numbers.append_array(PackedFloat64Array(cells))
				packer.data[position] = numbers
			TYPE_STRING:
				var strings: PackedStringArray = packer.data[position]
				packer.data[position] = null
				strings.append_array(PackedStringArray(cells))
				packer.data[position] = strings
			TYPE_NIL:
				(packer.data[position] as Array).append_array(cells)
	packer.count += rows.size()
	return true

## The former conversion (reference and fallback): the same parser and values
## as JSON.parse_string(), which is this parse plus an engine error print.
static func _convert_whole(bytes: PackedByteArray) -> Dictionary:
	var parser := JSON.new()
	var parsed: Variant = parser.data if parser.parse(bytes.get_string_from_utf8()) == OK else null
	parser = null
	if not parsed is Dictionary or not parsed.get("rows") is Array: return {"ok":false,"reason":"structure"}
	var source: Array = parsed.rows
	for value: Variant in source:
		if not value is Dictionary: return {"ok":false,"reason":"row"}
	var store: Dictionary = _pack(source)
	return {"ok":true,"store":store}

## The streaming form of _convert_whole(), or {} when it must fall back.
static func _convert_streaming(bytes: PackedByteArray) -> Dictionary:
	var size: int = bytes.size()
	# Every member of the installed original starts with a UTF-8 BOM; the
	# whole parse ignores it (get_string_from_utf8() drops it), so one leading
	# BOM is skipped here too. Without this every real table fell back to the
	# whole parse. A second BOM still falls back.
	var start: int = 3 if size >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF else 0
	var at: int = SCAN._space(bytes, start)
	if at >= size or bytes[at] != 123: return {}
	var index: int = SCAN._space(bytes, at + 1)
	var packer := RowPacker.new()
	var seen_rows: bool = false
	if index < size and bytes[index] == 125:
		return {} # {} has no rows: the whole parse reports it
	while index < size:
		if bytes[index] != 34: return {}
		var key_end: int = SCAN._string_end(bytes, index)
		if key_end < 0: return {}
		var key: Variant = SCAN._parse(bytes, index, key_end)
		if not key is String: return {}
		var colon: int = SCAN._space(bytes, key_end)
		if colon >= size or bytes[colon] != 58: return {}
		var value_start: int = SCAN._space(bytes, colon + 1)
		if value_start >= size: return {}
		var value_end: int = -1
		if key == "rows":
			if seen_rows or bytes[value_start] != 91: return {}
			seen_rows = true
			value_end = _stream_rows(bytes, value_start, packer)
		else:
			value_end = SCAN._value_end(bytes, value_start)
			# Other top-level members are validated as the whole parse did.
			if value_end < 0 or _parse_value(bytes, value_start, value_end).is_empty(): return {}
		if value_end < 0: return {}
		index = SCAN._space(bytes, value_end)
		if index >= size: return {}
		if bytes[index] == 125:
			if SCAN._space(bytes, index + 1) != size or not seen_rows: return {}
			return {"ok":true,"store":packer.finish()}
		if bytes[index] != 44: return {}
		index = SCAN._space(bytes, index + 1)
	return {}

## [value] parsed from bytes[start, end) at the same nesting depth it has in
## the member ({"r":[value]} like {"rows":[row]}), or [] when it does not parse.
static func _parse_value(bytes: PackedByteArray, start: int, end: int) -> Array:
	var parser := JSON.new()
	if parser.parse("{\"r\":" + bytes.slice(start, end).get_string_from_utf8() + "}") != OK or not parser.data is Dictionary: return []
	return [parser.data.r]

## Streams the rows array at `at` ('[') into `packer` in batches; returns the
## index after ']' or -1 when the streaming form must fall back.
static func _stream_rows(bytes: PackedByteArray, at: int, packer: RowPacker) -> int:
	var size: int = bytes.size()
	var index: int = SCAN._space(bytes, at + 1)
	if index < size and bytes[index] == 93: return index + 1
	var batch_start: int = -1
	var batch_end: int = -1
	var batch_count: int = 0
	var scanner := RowScanner.new(bytes)
	while index < size:
		# Only objects are rows; anything else is the whole parse's "row" error.
		if bytes[index] != 123: return -1
		var end: int = scanner.object_end(index)
		if end < 0: return -1
		if batch_start < 0: batch_start = index
		batch_end = end
		batch_count += 1
		index = SCAN._space(bytes, end)
		if index >= size: return -1
		var last: bool = bytes[index] == 93
		if not last and bytes[index] != 44: return -1
		if last or batch_count >= CONVERT_BATCH_ROWS or batch_end - batch_start >= CONVERT_BATCH_BYTES:
			var parser := JSON.new()
			# Same depth as in the member: {"rows":[ ... ]}.
			if parser.parse("{\"rows\":[" + bytes.slice(batch_start, batch_end).get_string_from_utf8() + "]}") != OK: return -1
			var data: Variant = parser.data
			parser = null
			if not data is Dictionary or not data.get("rows") is Array or (data.rows as Array).size() != batch_count: return -1
			if not packer.add_batch(data.rows): return -1
			data = null
			batch_start = -1
			batch_count = 0
		if last: return index + 1
		index = SCAN._space(bytes, index + 1)
	return -1

## End (exclusive) of the JSON object or array at `at`, skipping strings; -1
## when unterminated. Bracket kinds are not matched here: a mismatch makes the
## batch parse fail and the conversion falls back to the whole parse.
static func _object_end(bytes: PackedByteArray, at: int) -> int:
	var size: int = bytes.size()
	var depth: int = 0
	var index: int = at
	while index < size:
		var current: int = bytes[index]
		if current == 34:
			index = SCAN._string_end(bytes, index)
			if index < 0: return -1
			continue
		if current == 123 or current == 91: depth += 1
		elif current == 125 or current == 93:
			depth -= 1
			if depth == 0: return index + 1
		index += 1
	return -1

## Definition-private delimiter cursor. Each of the five native searches
## advances monotonically across the entire member, including across rows.
## A missing token remains exhausted (-1), never searched again per row.
## Strings keep the established escape handling; JSON parsing still validates
## bracket kinds and malformed input before any packed table is accepted.
class RowScanner extends RefCounted:
	const TOKENS = [34,123,125,91,93]
	var bytes: PackedByteArray
	var positions := PackedInt64Array()
	var find_calls: int = 0
	func _init(source: PackedByteArray) -> void:
		bytes = source
		for token: int in TOKENS:
			positions.append(bytes.find(token,0)); find_calls += 1
	func object_end(at: int) -> int:
		var index: int = at
		var depth: int = 0
		while index < bytes.size():
			var nearest: int = -1
			var token: int = 0
			for cursor: int in TOKENS.size():
				var position: int = positions[cursor]
				if position >= 0 and position < index:
					position = bytes.find(TOKENS[cursor],index)
					positions[cursor] = position; find_calls += 1
				if position >= 0 and (nearest < 0 or position < nearest):
					nearest = position; token = TOKENS[cursor]
			if nearest < 0: return -1
			if token == 34:
				index = SCAN._string_end(bytes,nearest)
				if index < 0: return -1
				continue
			if token == 123 or token == 91: depth += 1
			else:
				depth -= 1
				if depth == 0: return nearest + 1
			index = nearest + 1
		return -1

## Incremental _pack(): the same columns (first row's key order), the same
## column kinds (PackedFloat64Array / PackedStringArray only when every row
## has that type, otherwise a plain Array of the original values) and the same
## values. add_batch() is false when a row's keys differ from the first row's,
## where _pack() returns the rows themselves; the caller then falls back.
## Packed columns are taken out of `data` while they grow, so appending never
## copies them (packed arrays are copy-on-write values).
class RowPacker extends RefCounted:
	var count: int = 0
	var columns := PackedStringArray()
	var data: Array = []
	var kinds := PackedInt32Array() # TYPE_FLOAT / TYPE_STRING / TYPE_NIL (plain Array)
	func add_batch(rows: Array) -> bool:
		if rows.is_empty(): return true
		for row: Variant in rows:
			if not row is Dictionary: return false
		if count == 0:
			columns = PackedStringArray((rows[0] as Dictionary).keys())
			for column: String in columns:
				var first: int = typeof(rows[0][column])
				if first == TYPE_FLOAT: data.append(PackedFloat64Array())
				elif first == TYPE_STRING: data.append(PackedStringArray())
				else:
					first = TYPE_NIL
					data.append([])
				kinds.append(first)
		for row: Dictionary in rows:
			if row.size() != columns.size(): return false
			for column: String in columns:
				if not row.has(column): return false
		var added: int = rows.size()
		for position: int in columns.size():
			var column: String = columns[position]
			var kind: int = kinds[position]
			if kind != TYPE_NIL:
				for row: Dictionary in rows:
					if typeof(row[column]) != kind:
						kind = TYPE_NIL
						break
				if kind == TYPE_NIL:
					# Not uniform: the column becomes a plain Array of the values.
					data[position] = Array(data[position])
					kinds[position] = TYPE_NIL
			var current: Variant = data[position]
			data[position] = null
			if kind == TYPE_FLOAT:
				var numbers: PackedFloat64Array = current
				current = null
				var base: int = numbers.size()
				numbers.resize(base + added)
				for offset: int in added: numbers[base + offset] = rows[offset][column]
				data[position] = numbers
			elif kind == TYPE_STRING:
				var texts: PackedStringArray = current
				current = null
				var base: int = texts.size()
				texts.resize(base + added)
				for offset: int in added: texts[base + offset] = rows[offset][column]
				data[position] = texts
			else:
				var values: Array = current
				for row: Dictionary in rows: values.append(row[column])
				data[position] = values
		count += added
		return true
	func finish() -> Dictionary:
		if count == 0: return {"count": 0, "columns": PackedStringArray(), "data": []}
		return {"count": count, "columns": columns, "data": data}

## Tables with at least this many rows are kept on storage once baked.
const DISK_ROWS: int = 5000
const DISK_SCHEMA := "twilight.current523.disk-table.v2"

## A column-packed table on storage. row() is exactly _row_at() of the packed
## table it was written from; column() is the same packed column.
class DiskTable extends RefCounted:
	var file: FileAccess
	var row_offsets: PackedInt64Array
	var column_offsets: PackedInt64Array
	var columns: PackedStringArray
	var loaded: Dictionary = {}
	func row(index: int) -> Dictionary:
		# Values only are stored; keys come from the shared column names, as
		# in _row_at(), so retained rows do not each own their key strings.
		file.seek(row_offsets[index])
		var values: Variant = file.get_var()
		var result: Dictionary = {}
		if not values is Array or (values as Array).size() != columns.size(): return result
		for position: int in columns.size(): result[columns[position]] = values[position]
		return result
	func column(position: int) -> Variant:
		if not loaded.has(position):
			file.seek(column_offsets[position])
			loaded[position] = file.get_var()
		return loaded[position]

static func _write_disk(table: String, bake_key: String, store: Dictionary) -> bool:
	var path: String = BAKE.data_path("disk_"+table)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path + ".part", FileAccess.WRITE)
	if file == null: return false
	var column_offsets := PackedInt64Array()
	var columns: Array = store.data
	var column_count: int = columns.size()
	for position: int in column_count:
		column_offsets.append(file.get_position())
		file.store_var(columns[position])
	var row_offsets := PackedInt64Array()
	var row_count: int = int(store.count)
	row_offsets.resize(row_count)
	var values: Array = []
	values.resize(column_count)
	# The writer serializes synchronously. Read each cell in column order
	# without constructing a named row or detaching nested cells for readers.
	for index: int in row_count:
		row_offsets[index] = file.get_position()
		for position: int in column_count:
			values[position] = columns[position][index]
		file.store_var(values)
	var index_position: int = file.get_position()
	file.store_var({"schema":DISK_SCHEMA,"count":int(store.count),"columns":store.columns,"column_offsets":column_offsets,"row_offsets":row_offsets})
	file.store_64(index_position)
	var stored: bool = file.get_error() == OK
	file.close()
	if not stored or not BAKE.commit_file("disk_"+table, bake_key, path + ".part"):
		DirAccess.remove_absolute(path + ".part")
		return false
	return true

static func _open_disk(table: String, bake_key: String) -> Dictionary:
	var file := BAKE.open_verified_file("disk_"+table, bake_key)
	if file == null or file.get_length() < 8: return {}
	file.seek(file.get_length() - 8)
	var index_position: int = file.get_64()
	if index_position < 0 or index_position >= file.get_length() - 8: return {}
	file.seek(index_position)
	var index: Variant = file.get_var()
	if not index is Dictionary or index.get("schema") != DISK_SCHEMA or not _integer(index.get("count")): return {}
	if not index.get("columns") is PackedStringArray or not index.get("row_offsets") is PackedInt64Array or not index.get("column_offsets") is PackedInt64Array: return {}
	if (index.row_offsets as PackedInt64Array).size() != int(index.count) or (index.column_offsets as PackedInt64Array).size() != (index.columns as PackedStringArray).size(): return {}
	var disk := DiskTable.new()
	disk.file = file
	disk.row_offsets = index.row_offsets
	disk.column_offsets = index.column_offsets
	disk.columns = index.columns
	return {"count": int(index.count), "columns": index.columns, "disk": disk}

## Packed column `position` of a column store (read from storage for a disk table).
static func _column_data(store: Dictionary, position: int) -> Variant:
	if store.has("disk"): return (store.disk as DiskTable).column(position)
	return store.data[position]

const LOG = preload("res://scripts/boot/boot_progress_log.gd")
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
## Stored tables are keyed by their format, not by this whole script: any
## edit here (a new lookup helper, a log line) used to discard every stored
## table on the phone, which then re-converted each one from JSON during
## play (seconds per large table) after every update.
const STORE_FORMAT := "twilight.current523.definition-store.v7"
const COMPATIBLE_V6 := "twilight.current523.definition-store.v6"
const COMPATIBLE_V1 := "twilight.current523.definition-store.v1"
const COMPATIBLE_V2 := "twilight.current523.definition-store.v2"
const COMPATIBLE_V3 := "twilight.current523.definition-store.v3"
const COMPATIBLE_V4 := "twilight.current523.definition-store.v4"
const COMPATIBLE_V5 := "twilight.current523.definition-store.v5"
const COMPATIBLE_STORE_FORMATS := [COMPATIBLE_V6, COMPATIBLE_V5, COMPATIBLE_V4, COMPATIBLE_V3, COMPATIBLE_V2, COMPATIBLE_V1]
const BAKE_CODE: Array[String] = ["res://scripts/resources/current523_bake_cache.gd"]
## BAKE.code_key(BAKE_CODE) before the storage-reader change. The format of
## the decoded definitions and relation rows is identical. Editor scripts
## and the production Godot 4.7.2 tokenized export have different keys.
const RAW_BAKE_SCRIPT_KEY := "b21055a4cbc91eaab4e5ebb4373bb8a3e0153a57af4b6cdf560ac3ce31dc53a6"
const RAW_BAKE_EXPORT_KEY := "4361652a6dc343c94d8903404821077117e49ac1d297ba77b1fde0e867dcf5cf"
## The code part of the current key. It was BAKE.code_key(BAKE_CODE), the
## bake store's own script, which never shapes a row: STORE_FORMAT (and the
## bake SCHEMA) already name the stored layout, and the rows are a function
## of the verified archive. Any store fix re-baked every definitions table on
## the phone (523.1380: 34 tables cold), and the editor and the tokenized
## export disagreed on it. A fixed value is the same everywhere; change it
## (or STORE_FORMAT) only together with the stored layout.
## v7 holds exactly the v6 rows; only the key's code part changed.
const STORE_CODE := "twilight.current523.definition-store-code.v1"
static var _legacy_code: String = ""

## These versions encode identical rows and columns. The same key lookup
## serves local generations and pinned startup seeds. Readers still verify
## the complete digest and schema before accepting either source.
static func _existing_store_key(name: String, table: String, current: String) -> String:
	if current.is_empty(): return ""
	if BAKE.present(name, current): return current
	var raw_code := _raw_bake_code()
	var legacy_code := _legacy_bake_code()
	for format: String in COMPATIBLE_STORE_FORMATS:
		var key := _bake_key(table, format)
		if BAKE.present(name, key): return key
		var legacy_key := _bake_key(table, format, legacy_code)
		if BAKE.present(name, legacy_key): return legacy_key
		var raw_key := _bake_key(table, format, raw_code)
		if BAKE.present(name, raw_key): return raw_key
	return ""

## The code part the v1-v6 keys were written with: the bake store's code hash
## (editor or export, whichever runs). Tables a device already holds keep
## serving until the store script itself changes.
static func _legacy_bake_code() -> String:
	if _legacy_code.is_empty(): _legacy_code = BAKE.code_key(BAKE_CODE)
	return _legacy_code

static func _stored_read_key(name: String, table: String, current: String) -> String:
	var existing := _existing_store_key(name, table, current)
	return current if existing.is_empty() else existing

static func _raw_bake_code() -> String:
	return RAW_BAKE_SCRIPT_KEY if FileAccess.file_exists(BAKE_CODE[0]) else RAW_BAKE_EXPORT_KEY

static func _bake_key(table: String, format: String=STORE_FORMAT, code: String="") -> String:
	if code.is_empty(): code = STORE_CODE
	return BAKE.key([verified_key(), table, format, code])

static func _valid_store(value: Variant) -> bool:
	if not value is Dictionary or not _integer(value.get("count")) or int(value.count) < 0: return false
	if value.has("rows"): return value.rows is Array and (value.rows as Array).size() == int(value.count)
	if not value.get("columns") is PackedStringArray or not value.get("data") is Array: return false
	if (value.data as Array).size() != (value.columns as PackedStringArray).size(): return false
	for column: Variant in value.data:
		if not (column is PackedFloat64Array or column is PackedStringArray or column is Array) or column.size() != int(value.count): return false
	return true

static func _pack(source: Array) -> Dictionary:
	var count: int = source.size()
	if count == 0: return {"count": 0, "columns": PackedStringArray(), "data": []}
	var columns: PackedStringArray = PackedStringArray((source[0] as Dictionary).keys())
	for value: Dictionary in source:
		if value.size() != columns.size(): return {"count": count, "rows": source}
		for column: String in columns:
			if not value.has(column): return {"count": count, "rows": source}
	var data: Array = []
	for column: String in columns:
		var kind: int = typeof(source[0][column])
		for value: Dictionary in source:
			if typeof(value[column]) != kind:
				kind = TYPE_NIL
				break
		if kind == TYPE_FLOAT:
			var numbers := PackedFloat64Array()
			numbers.resize(count)
			for index: int in count: numbers[index] = source[index][column]
			data.append(numbers)
		elif kind == TYPE_STRING:
			var texts := PackedStringArray()
			texts.resize(count)
			for index: int in count: texts[index] = source[index][column]
			data.append(texts)
		else:
			var values: Array = []
			values.resize(count)
			for index: int in count: values[index] = source[index][column]
			data.append(values)
	return {"count": count, "columns": columns, "data": data}

static func _row_at(store: Dictionary, index: int) -> Dictionary:
	if store.has("rows"): return (store.rows[index] as Dictionary).duplicate(true)
	if store.has("disk"): return (store.disk as DiskTable).row(index)
	var result: Dictionary = {}
	var columns: PackedStringArray = store.columns
	for column_index: int in columns.size():
		var value: Variant = store.data[column_index][index]
		result[columns[column_index]] = value.duplicate(true) if value is Array or value is Dictionary else value
	return result
## [store-format-end]

## TWILIGHT 근사 2026-11-17 (2026-11-17 지시, docs/PATCH523_CRAFTING_EQUIPMENT.md): the
## TestItem=true ItemClass rows that are required by an original craft, quest or
## expedition reward are read as ordinary items where explicitly verified — an allow list,
## never a global TestItem pass. Their own rows (BuffCardID, LuckyBagClassID …) give
## the effect. Every other test item stays refused.
const APPROX_TEST_ITEMS := {
	1067:"[변신 카드] 아크 나이트",1068:"[변신 카드] 아크 쉐도우",1069:"[변신 카드] 아크 스카우터",1070:"[변신 카드] 아크 위자드",
	111114:"[변신 카드] 아크 머스킷티어",115802:"[변신 카드] 아크 드래곤 나이트",189614:"[변신 카드] 아크 리퍼",221871:"[변신 카드] 아크 랜서",
	# Quest #71834 awards #96114. Its knight/elf/mage branches each have one
	# original intermediate box and one fixed card with BuffCardCannotSwap.
	96054:"[마법인형 카드 확정 상자] 나이트발드",96064:"[마법인형 카드 확정 상자] 시어",96074:"[마법인형 카드 확정 상자] 리치",
	98494:"[마법인형 카드] 나이트발드(업적)",98504:"[마법인형 카드] 시어(업적)",98514:"[마법인형 카드] 리치(업적)",
	125502:"봉인된 정상의 가호(1단) 상자",125512:"봉인된 정상의 가호(2단) 상자",125522:"봉인된 정상의 가호(3단) 상자",
	124562:"[+8] 빛나는 완력의 티셔츠 상자",124572:"[+8] 빛나는 민첩의 티셔츠 상자",124582:"[+8] 빛나는 지식의 티셔츠 상자",
	124592:"[+9] 빛나는 완력의 티셔츠 상자",124602:"[+9] 빛나는 민첩의 티셔츠 상자",124612:"[+9] 빛나는 지식의 티셔츠 상자",
	130631:"[+7] 회복의 인장 상자",130641:"[+8] 회복의 인장 상자",
	97434:"빛나는 붉은빛 귀걸이 패키지",97444:"빛나는 보랏빛 귀걸이 패키지",97454:"빛나는 검은빛 귀걸이 패키지",
	111654:"빛나는 용사 반지 패키지",111664:"빛나는 지혜 반지 패키지",111674:"빛나는 방어 반지 패키지",
	# The most common find of every 마법인형 탐험 and 성물 제단. Their twin of the
	# 용병 파견 (#341384, the same four chances) carries no TestItem mark.
	116032:"[탐험] 마법인형 제작 코인 단지",268982:"[성물 제단] 성물 제작 코인 단지"}
## Off while a payload pinned to the unmodified original is projected (the
## quest pack: source_quest523.gd PAYLOAD_SHA); the approximation is a game
## rule, not original data (2026-11-17: it changed the quest payload bytes and
## every start failed "퀘스트 팩 SHA-256 불일치" with no quests).
static var approximate_test_items: bool = true
static func _view(table: String, value: Dictionary) -> Dictionary:
	if approximate_test_items and table == "ItemClass" and value.get("TestItem") == true and _integer(value.get("ID")) and APPROX_TEST_ITEMS.has(int(value.ID)): value["TestItem"] = false
	return value

## An original ItemClass row as this game reads it (APPROX_TEST_ITEMS), for
## a row kept unmodified elsewhere (a quest reward's pinned source_item).
static func approximated_item(value: Dictionary) -> Dictionary:
	return _view("ItemClass", value.duplicate(true))

## These callers only need rows referenced by ConsumeTerritories. Read the
## verified source spans once instead of converting and publishing the entire
## 25,465-row table on the first timed use. Keep ordinary lookups as fallback.
static func consumable_territories(ids: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if ids.is_empty() or not _open(): return result
	if _consumable_territories == null:
		_consumable_territories = _read_consumable_territories(_archive.read_file("content/Territories.json"))
	for id: int in _consumable_territories:
		if ids.has(id): result.append(_consumable_territories[id].duplicate(true))
	return result if result.size() == ids.size() else rows_matching("Territories", "ID", ids)

static func _read_consumable_territories(bytes: PackedByteArray) -> Dictionary:
	var spec: Dictionary = preload("res://scripts/resources/current523_boot_row_spans.gd").CONSUME_TERRITORIES
	if bytes.size() != int(spec.bytes): return {}
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(bytes) != OK or hash.finish().hex_encode() != spec.sha: return {}
	var spans: Array = spec.spans
	var result: Dictionary = {}
	var previous_end: int = 0
	for index: int in range(0, spans.size(), 2):
		var start: int = spans[index]
		var end: int = spans[index + 1]
		if start < previous_end or end <= start or end > bytes.size(): return {}
		var parser := JSON.new()
		if parser.parse(bytes.slice(start,end).get_string_from_utf8()) != OK: return {}
		var row: Variant = parser.data
		if not row is Dictionary or not _integer(row.get("ID")) or result.has(int(row.ID)): return {}
		result[int(row.ID)] = row
		previous_end = end
	return result

## Rows whose integer `field` is a key of `ids`, in original table order.
## Same rows as filtering rows(table), without building the whole table.
static func rows_matching(table: String, field: String, ids: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var store: Dictionary = _store(table)
	if store.is_empty() or ids.is_empty(): return result
	if store.has("rows"):
		for index: int in int(store.count):
			var value: Variant = (store.rows[index] as Dictionary).get(field)
			if _integer(value) and ids.has(int(value)): result.append(_view(table, _row_at(store, index)))
		return result
	var position: int = (store.columns as PackedStringArray).find(field)
	if position < 0: return result
	# An all-integer column has (or gets, once) the validated relation index
	# related() uses, cached on storage: the rows of the requested IDs are
	# read from it and put back in table order, instead of scanning the whole
	# table on every call (Twm diag 2026-11-19: opening 지배석 scanned
	# ItemClass/Bonus/Quest*/DescData_Korean, 613,248 integer checks).
	var indices: Variant = _indexed_positions(table, field, ids)
	if indices is PackedInt32Array:
		for index: int in (indices as PackedInt32Array): result.append(_view(table, _row_at(store, index)))
		return result
	var column: Variant = _column_data(store, position)
	for index: int in int(store.count):
		var value: Variant = column[index]
		if _integer(value) and ids.has(int(value)): result.append(_view(table, _row_at(store, index)))
	return result

## Table positions (ascending) of the rows whose `field` is one of the integer
## keys of `ids`, from the relation index; null when the field is not an
## all-integer column (the scan above then decides, as before).
static func _indexed_positions(table: String, field: String, ids: Dictionary) -> Variant:
	if not integer_field(table, field): return null
	var key: String = table + ":" + field
	if not _relations.has(key):
		for id: Variant in ids:
			if typeof(id) == TYPE_INT:
				related(table, field, int(id))
				break
	if not _relations.has(key): return null
	var relation: Dictionary = _relations[key]
	var positions := PackedInt32Array()
	# rows_matching() matches ids.has(int(value)): only integer keys can.
	for id: Variant in ids:
		if typeof(id) == TYPE_INT: positions.append_array(_relation_rows(relation, int(id)))
	positions.sort()
	return positions

## Row count and one fresh row by position, for streaming a table in order
## without materializing every row at once.
static func row_count(table: String) -> int:
	return int(_store(table).get("count", 0))

static func row_at(table: String, index: int) -> Dictionary:
	var store: Dictionary = _store(table)
	if index < 0 or index >= int(store.get("count", 0)): return {}
	return _view(table, _row_at(store, index))

## For a synchronous pass over one verified table. Keep the selected store for
## the pass so each row does not resolve the archive and table again.
static func row_reader(table: String) -> Dictionary:
	var store: Dictionary = _store(table)
	var count: int = int(store.get("count", 0))
	var generation: int = _cache_generation
	var read_row := func(index: int) -> Dictionary:
		if index < 0 or index >= count or generation != _cache_generation: return {}
		return _view(table, _row_at(store, index))
	var fields := PackedStringArray() if store.has("rows") else PackedStringArray(store.get("columns", PackedStringArray()))
	return {"count": count, "fields": fields, "row": read_row}

## One column's values in table order (a copy-on-write packed array when the
## column is uniform); empty when the field is not a column of every row.
static func column(table: String, field: String) -> Variant:
	var store: Dictionary = _store(table)
	if store.is_empty(): return []
	if store.has("rows"):
		var values: Array = []
		for value: Dictionary in store.rows:
			if not value.has(field): return []
			values.append(value[field])
		return values
	var position: int = (store.columns as PackedStringArray).find(field)
	return _column_data(store, position) if position >= 0 else []

static func rows(table: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var store: Dictionary = _store(table)
	for index: int in int(store.get("count", 0)): result.append(_view(table, _row_at(store, index)))
	return result

static func _integer(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) and float(value)==floorf(float(value)) and absf(float(value))<=9007199254740991.0

## True when every row has an integer value in `field` (so related() indexes it).
static var _integer_fields: Dictionary = {}
static func integer_field(table: String, field: String) -> bool:
	var key: String = table + ":" + field
	if _integer_fields.has(key) and _tables.has(table): return _integer_fields[key]
	_integer_fields[key] = _integer_column(table, field)
	return _integer_fields[key]

static func _integer_column(table: String, field: String) -> bool:
	var store: Dictionary = _store(table)
	if store.is_empty() or store.has("rows"): return false
	var position: int = (store.columns as PackedStringArray).find(field)
	if position < 0: return false
	var column: Variant = _column_data(store, position)
	if not column is PackedFloat64Array: return false
	return _integer_values(table, field, store, column)

static func _integer_values(table: String, field: String, store: Dictionary, column: PackedFloat64Array) -> bool:
	# A validated relation index for this column exists only when every value
	# was an integer (related() refuses to build one otherwise), so it already
	# answers the question without checking each row again every run (Twm diag
	# 2026-11-26: opening 상태판 ran ~91,000 integer checks).
	var key: String = table + ":" + field
	if _relations.has(key) and not (_relations[key] as Dictionary).has("ordered_ids"): return true
	if not _relations.has(key):
		var saved: Dictionary = _read_relation(table, field, store)
		if not saved.is_empty():
			_relations[key] = saved
			return true
	for value: float in column:
		if not _integer(value): return false
	return true

## Startup repeatedly joins these small domains from original items and
## bonuses. Remember only rows that the verified relation already selected,
## and give each caller a fresh copy, including nested values.
const SMALL_REFERENCE_TABLES := {
	"ItemCategory":true, "Grade":true, "Class":true, "EquipSlot":true,
	"BonusType":true, "Unit":true, "UIUnit":true, "BonusApplicationType":true,
}
const SMALL_REFERENCE_LIMIT: int = 512

static func _joined_row(table: String, store: Dictionary, index: int) -> Dictionary:
	if not SMALL_REFERENCE_TABLES.has(table): return _view(table,_row_at(store,index))
	var decoded: Dictionary = _small_reference_rows.get_or_add(table,{})
	if decoded.has(index): return (decoded[index] as Dictionary).duplicate(true)
	var value: Dictionary = _row_at(store,index)
	if decoded.size() >= SMALL_REFERENCE_LIMIT: return value
	decoded[index] = value
	return value.duplicate(true)

static func related(table: String, foreign_key: String, id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var store: Dictionary = _store(table)
	if not _tables.has(table): return result
	var key: String = table+":"+foreign_key
	if not _relations.has(key):
		var saved: Dictionary = _ordered_bonus_ids(store) if key == "Bonus:ID" else {}
		if saved.is_empty(): saved = _read_relation(table, foreign_key, store)
		if not saved.is_empty(): _relations[key] = saved
	if not _relations.has(key):
		var column: Variant = null
		if not store.has("rows"):
			var position: int = (store.columns as PackedStringArray).find(foreign_key)
			if position >= 0: column = _column_data(store, position)
		if column is PackedFloat64Array and ENCOUNTER_RELATIONS.get(table) == foreign_key and npc_index_fast_enabled():
			var fast: Dictionary = _npc_compact_relation(column)
			if not fast.is_empty():
				npc_fast_index_builds += 1
				_relations[key] = fast
				_write_relation(table, foreign_key, fast)
				for index: int in _relation_rows(fast, id): result.append(_view(table, _row_at(store, index)))
				return result
		# Compact sorted index (keys, starts, rows) instead of a Dictionary of
		# per-ID arrays: ~1.2M groups cost ~15 MB instead of ~190 MB. Rows
		# within one ID stay in table order.
		var count: int = int(store.count)
		var composite := PackedInt64Array()
		composite.resize(count)
		var compact: bool = count < RELATION_ROW_LIMIT
		var groups: Dictionary = {}
		for index: int in count:
			var value: Variant = column[index] if column != null else (store.rows[index] as Dictionary).get(foreign_key) if store.has("rows") else null
			if not _integer(value):
				_problem = "원본 정수 참조가 없습니다: "+table+"."+foreign_key
				return result
			var identifier: int = int(value)
			if compact and absi(identifier) >= RELATION_VALUE_LIMIT: compact = false
			if compact: composite[index] = identifier * RELATION_ROW_LIMIT + index
			else:
				if not groups.has(identifier): groups[identifier] = []
				(groups[identifier] as Array).append(index)
		if compact:
			composite.sort()
			var keys := PackedInt64Array()
			var starts := PackedInt32Array()
			var rows := PackedInt32Array()
			rows.resize(count)
			for position: int in count:
				var index: int = posmod(composite[position], RELATION_ROW_LIMIT)
				var identifier: int = (composite[position] - index) / RELATION_ROW_LIMIT
				if keys.is_empty() or keys[keys.size() - 1] != identifier:
					keys.append(identifier)
					starts.append(position)
				rows[position] = index
			starts.append(count)
			_relations[key] = {"keys": keys, "starts": starts, "rows": rows}
			_write_relation(table, foreign_key, _relations[key])
		else:
			# Fallback for very large values or tables: per-ID arrays.
			if groups.is_empty():
				for index: int in count:
					var value: Variant = column[index] if column != null else (store.rows[index] as Dictionary).get(foreign_key) if store.has("rows") else null
					var identifier: int = int(value)
					if not groups.has(identifier): groups[identifier] = []
					(groups[identifier] as Array).append(index)
			for identifier: int in groups: groups[identifier] = PackedInt32Array(groups[identifier])
			_relations[key] = {"groups": groups}
	for index: int in _relation_rows(_relations[key], id): result.append(_joined_row(table,store,index))
	return result

## Equivalent compact index for numeric NPC columns. Typed checks avoid the
## per-row Variant type test and temporary type-list allocation. Every integer
## is still validated. Compact bounds are stricter than the original integer
## bounds. Anything else uses the unchanged builder (including its diagnostics).
## Sorted owner columns need one script pass, no composite sort or division.
static func _npc_compact_relation(column: PackedFloat64Array) -> Dictionary:
	var count: int = column.size()
	if count >= RELATION_ROW_LIMIT: return {}
	var composite := PackedInt64Array()
	composite.resize(count)
	var keys := PackedInt64Array()
	var starts := PackedInt32Array()
	var rows := PackedInt32Array()
	rows.resize(count)
	var ordered: bool = true
	for index: int in count:
		var value: float = column[index]
		if not is_finite(value) or value != floorf(value) or absf(value) >= RELATION_VALUE_LIMIT: return {}
		var identifier: int = int(value)
		composite[index] = identifier * RELATION_ROW_LIMIT + index
		if index > 0 and value < column[index - 1]: ordered = false
		if ordered:
			if keys.is_empty() or keys[keys.size() - 1] != identifier:
				keys.append(identifier)
				starts.append(index)
			rows[index] = index
	if not ordered:
		keys.clear(); starts.clear()
		composite.sort()
		for position: int in count:
			var index: int = posmod(composite[position], RELATION_ROW_LIMIT)
			var identifier: int = (composite[position] - index) / RELATION_ROW_LIMIT
			if keys.is_empty() or keys[keys.size() - 1] != identifier:
				keys.append(identifier)
				starts.append(position)
			rows[position] = index
	starts.append(count)
	return {"keys": keys, "starts": starts, "rows": rows}

## Table positions (0-based, table order) of the rows related() returns for
## the same arguments, from the same relation index (no rows decoded here).
static func related_indices(table: String, foreign_key: String, id: int) -> PackedInt32Array:
	# Retained indexes are acceleration data, never permission to use an old
	# source after the configured archive changes (including a missing pack).
	if table in EXCLUDED_TABLES or not _open(): return PackedInt32Array()
	var key: String = table+":"+foreign_key
	if not _relations.has(key):
		related(table, foreign_key, id)
		if not _relations.has(key): return PackedInt32Array()
	return _relation_rows(_relations[key], id)

## Small per-table lookup indexes (value -> row positions) are kept on the
## device next to the stored table, so a later start finds a monster's or an
## item's rows without scanning the whole column again (Bonus: 217,916 rows,
## DescData_Korean: 298,319). Only large tables; same verified key + format.
const RELATION_FORMAT := "twilight.current523.relation-index.v1"
const RELATION_SAVE_ROWS: int = 4096
static var relation_disk_reads: int = 0

static func _relation_key(table: String, foreign_key: String, code: String = "") -> String:
	# The current writer preserves row positions across the compatible formats.
	# RELATION_FORMAT versions the layout and row mapping independently.
	var table_key: String = _bake_key(table,COMPATIBLE_V1,code)
	return "" if table_key.is_empty() else BAKE.key([RELATION_FORMAT, table_key, foreign_key])

static func _relation_name(table: String, foreign_key: String) -> String:
	return "definitions_index_" + table + "_" + foreign_key

static func _read_relation(table: String, foreign_key: String, store: Dictionary) -> Dictionary:
	var count: int = int(store.get("count", 0))
	if count < RELATION_SAVE_ROWS or not foreign_key.is_valid_identifier(): return {}
	var key: String = _relation_key(table, foreign_key)
	if key.is_empty(): return {}
	var name := _relation_name(table, foreign_key)
	# An index a device wrote under the v1-v6 code part keeps serving (looked
	# up quietly first, so it is not reported as a key change).
	var legacy: String = _relation_key(table, foreign_key, _legacy_bake_code())
	var value: Variant = BAKE.read(name, legacy) if not BAKE.present(name, key) and BAKE.present(name, legacy) else BAKE.read(name, key)
	if value == null: value = BAKE.read(name, _relation_key(table, foreign_key, _raw_bake_code()))
	if not value is Dictionary: return {}
	var keys: Variant = value.get("keys")
	var starts: Variant = value.get("starts")
	var rows: Variant = value.get("rows")
	if not keys is PackedInt64Array or not starts is PackedInt32Array or not rows is PackedInt32Array: return {}
	if (rows as PackedInt32Array).size() != count or (starts as PackedInt32Array).size() != (keys as PackedInt64Array).size() + 1: return {}
	if int(starts[starts.size() - 1]) != count: return {}
	relation_disk_reads += 1
	return {"keys": keys, "starts": starts, "rows": rows}

static func _write_relation(table: String, foreign_key: String, relation: Dictionary) -> void:
	if (relation.rows as PackedInt32Array).size() < RELATION_SAVE_ROWS or not foreign_key.is_valid_identifier(): return
	var key: String = _relation_key(table, foreign_key)
	if key.is_empty(): return
	BAKE.write(_relation_name(table, foreign_key), key, relation)

const RELATION_ROW_LIMIT: int = 1048576
const RELATION_VALUE_LIMIT: int = 4398046511104 # 2^42 keeps value * 2^20 + row in 63 bits

## The original 523 Bonus.ID column is strictly increasing and integral.
## Its index in the column is already its source row. Verify the actual
## packed column before relying on this property. Every other layout uses
## the ordinary relation builder, including its duplicate/error handling.
const BONUS_ID_COLUMN_SHA256 := "b122b12509ac10cc3ef0204c873993b0113abbb356c04e51ce18c2af352aad26"

static func _ordered_bonus_ids(store: Dictionary) -> Dictionary:
	if int(store.get("count", 0)) != 217916 or not store.has("disk"): return {}
	var position: int = (store.columns as PackedStringArray).find("ID")
	if position < 0: return {}
	var column: Variant = _column_data(store, position)
	if not column is PackedFloat64Array or column.size() != store.count: return {}
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK or hash.update(column.to_byte_array()) != OK: return {}
	if hash.finish().hex_encode() != BONUS_ID_COLUMN_SHA256: return {}
	return {"ordered_ids": column}

static func _relation_rows(relation: Dictionary, id: int) -> PackedInt32Array:
	if relation.has("groups"): return relation.groups.get(id, PackedInt32Array())
	if relation.has("ordered_ids"):
		var index: int = _unique_relation_row(relation, id)
		return PackedInt32Array([index]) if index >= 0 else PackedInt32Array()
	var keys: PackedInt64Array = relation.keys
	var position: int = keys.bsearch(id, true)
	if position >= keys.size() or keys[position] != id: return PackedInt32Array()
	return (relation.rows as PackedInt32Array).slice(int(relation.starts[position]), int(relation.starts[position + 1]))

## Index of the only matching row (-1 missing, -2 duplicated). This reads the
## same relation built by related(), without allocating its slice/result array.
## Rejected duplicate groups still take row()'s former path below, preserving
## its row decoding and diagnostics; accepted rows are reconstructed fresh.
static func _unique_relation_row(relation: Dictionary, id: int) -> int:
	if relation.has("ordered_ids"):
		var ids: PackedFloat64Array = relation.ordered_ids
		var index: int = ids.bsearch(float(id))
		return index if index < ids.size() and int(ids[index]) == id else -1
	if relation.has("groups"):
		var groups: Dictionary = relation.groups
		if not groups.has(id): return -1
		var indices: PackedInt32Array = groups[id]
		return int(indices[0]) if indices.size() == 1 else (-1 if indices.is_empty() else -2)
	var keys: PackedInt64Array = relation.keys
	var position: int = keys.bsearch(id, true)
	if position >= keys.size() or keys[position] != id: return -1
	var start: int = int(relation.starts[position])
	var count: int = int(relation.starts[position + 1]) - start
	return int(relation.rows[start]) if count == 1 else (-1 if count == 0 else -2)

static func row(table: String, id: int) -> Dictionary:
	# _store keeps the original archive/pin/bake/schema checks. The first ID
	# lookup uses related() unchanged to build its validated relation index.
	var store: Dictionary = _store(table)
	var key: String = table + ":ID"
	if _tables.has(table) and _relations.has(key):
		var index: int = _unique_relation_row(_relations[key], id)
		if index >= 0: return _joined_row(table,store,index)
		if index == -1:
			_problem = "원본 ID가 없습니다: " + table + "#" + str(id)
			return {}
	var matches: Array[Dictionary] = related(table,"ID",id)
	if matches.size()!=1:
		if matches.size()>1: _problem = "원본 ID가 중복됩니다: "+table+"#"+str(id)
		elif _tables.has(table): _problem = "원본 ID가 없습니다: "+table+"#"+str(id)
		return {}
	return matches[0]
