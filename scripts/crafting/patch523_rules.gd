extends RefCounted
const RETIRED_ITEMS = preload("res://scripts/loot/retired_enhancement_items523.gd")
const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
## Private 523 rules. Existing TWILIGHT recipes and economic tables stay separate.
const BLESS = preload("res://scripts/equipment_blessing.gd")
const OPTIONS = preload("res://scripts/inven_option_adapter.gd")
const ITEM_USE = preload("res://scripts/crafting/patch523_item_use.gd")
const CONDITIONS = preload("res://scripts/crafting/patch523_craft_conditions.gd")
const EXPEDITION_MATERIALS=preload("res://scripts/crafting/patch523_expedition_materials.gd")
const QUEST_MATERIALS=preload("res://scripts/crafting/quest_material_inputs.gd")
const ENHANCEMENT = preload("res://scripts/crafting/patch523_enhancement.gd")
const SOURCE_DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const SOURCE_ITEMS = preload("res://scripts/resources/current523_item_data.gd")
const ORIGINAL_PROJECTION = preload("res://scripts/crafting/patch523_rules_projection.gd")
const APPROX = preload("res://scripts/crafting/patch523_craft_approx.gd")
const SCHEMA: String = "twilight-patch523-equipment-v1"
const MAX_BYTES: int = 128 * 1024 * 1024
const MAX_BATCH: int = 20
var data: Dictionary = {}
## sourceId -> live catalog record. Native items are compiled as slim
## identities (twilight_binding_slim); record() returns the live record.
var live_record: Callable
var recipes: Dictionary = {}
var problem: String = ""
var digest: String = ""

static func valid_material(value: Variant) -> bool:
	if not value is Dictionary: return false
	for key: String in ["item", "source_id"]:
		if not value.get(key) is String or str(value[key]).is_empty(): return false
	for key: String in ["quantity", "level", "bless_code"]:
		if typeof(value.get(key)) not in [TYPE_INT,TYPE_FLOAT] or float(value[key]) != float(int(value[key])): return false
	return int(value.quantity)>0 and int(value.quantity)<=(1000000000 if str(value.source_id)=="26" and bool(value.get("wallet",false)) else 100000000) and int(value.level)>=0 and int(value.level)<=21 and int(value.bless_code) in [1,2] and typeof(value.get("physical"))==TYPE_BOOL

static func valid_outcome(value: Variant) -> bool:
	if not value is Dictionary: return false
	if not value.get("empty_result",false): return valid_material(value)
	return value.get("empty_result")==true and value.get("source_id")=="0" and value.get("item")=="지급 없음" and value.get("label")=="실패" and value.get("quantity")==0 and value.get("level")==0 and value.get("bless_code")==1 and value.get("physical")==false and not value.has("inventory_key")

func load_original(binding_catalog_bytes: PackedByteArray = PackedByteArray()) -> bool:
	if not data.is_empty(): return true # Preserve an already accepted live model.
	# Recipes and seal rows bind to the registered catalog records: a compile
	# with no registered catalog yields an almost empty model, which is
	# refused rather than reported as a success (Main uses load_original_bound).
	if binding_catalog_bytes.is_empty():
		problem = "실제 등록된 제작 카탈로그 정체가 필요합니다"
		return false
	var projection = _new_projection()
	if _load_candidate(projection,projection.build(binding_catalog_bytes),"") != COMPILED: return false
	if recipes.is_empty():
		problem = "원본523 제작 규칙이 비어 있습니다"
		data = {}
		recipes = {}
		return false
	return true

## load_original() with the registered catalog given as items + contract; the
## same bytes are identified without building the whole binding text.
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const NATIVE_PROJECTION = preload("res://scripts/loot/current523_native_item_projection.gd")
const BAKE_NAME := "equipment_rules"
## Everything the compiled model depends on besides the inputs in the key.
const BAKE_CODE: Array[String] = ["res://scripts/crafting/patch523_rules.gd","res://scripts/crafting/patch523_rules_projection.gd",
	"res://scripts/loot/item_period_aliases523.gd",
	"res://scripts/loot/retired_enhancement_items523.gd","res://scripts/loot/item_label_exclusions523.gd","res://scripts/quests/retired_quest_items523.gd",
	"res://scripts/shop/market_removal_policy523.gd","res://scripts/shop/cash_box_removed523.gd",
	"res://scripts/crafting/patch523_enchantment_projection.gd","res://scripts/crafting/current523_equipment_spell_profiles.gd","res://scripts/crafting/patch523_packed_records.gd",
	"res://scripts/crafting/patch523_equipment_spells.gd",
	"res://scripts/crafting/patch523_craft_approx.gd","res://scripts/resources/current523_bake_cache.gd","res://data/crafting/patch523_crafting_policy.json",
	"res://data/crafting/patch523_enhancement_policy.json"]
## True when the model was read from this device's bake instead of compiled.
var loaded_from_bake: bool = false
var _bake_key: String = ""
var _model_key: String = ""
## Compiled catalog identities of an original-compiled model, kept on storage
## (keyed by the model's bake key) and read by source ID.
var _records: Object = null
const RECORDS_NAME := "equipment_rules_catalog_records"
const RECORDS_MARK := "twilight_catalog_record_offloaded"

## Identifies the registered catalog for the bake key without expanding every
## record: light records are hashed as stored and their template fields are
## identified by the item template bake key (full() = light + template).
static func _registered_catalog_key(items: Array, contract: Dictionary) -> String:
	# Template contents, not the code key: see template_content_key().
	var template_key: String = NATIVE_PROJECTION.template_content_key()
	if template_key.is_empty(): return ""
	var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256)
	hash.update(("templates:" + template_key + "\n").to_utf8_buffer())
	for item: Variant in items: hash.update(var_to_bytes(item))
	hash.update(var_to_bytes(contract))
	return hash.finish().hex_encode()

## `items`/`contract`: the registered catalog (catalog_db "아이템" without the
## Inven-scraped catalog_v19 rows, and its crafting contract).
func load_original_bound(items: Array, contract: Dictionary) -> bool:
	if not data.is_empty(): return true
	loaded_from_bake = false
	# The model is a pure function of these inputs; reuse this device's
	# compile of the same inputs (see current523_bake_cache.gd).
	_bake_key = BAKE.key([_registered_catalog_key(items,contract),
		str(SOURCE_DEFINITIONS.identity().get("source_sha256","")),SOURCE_DEFINITIONS.STORE_FORMAT,BAKE.code_key(BAKE_CODE)])
	_model_key = _bake_key
	var baked: Variant = BAKE.read(BAKE_NAME,_bake_key)
	var usable: bool = baked is Dictionary and baked.get("model") is Dictionary and baked.get("sha256") is String and baked.get("offloaded") == true
	if usable and OS.get_environment("TWILIGHT_RULES_RECORDS_RESIDENT") == "1": usable = false
	# Publish the same readers whose key, bytes and indexes were verified here.
	var catalog_records: BAKE.RecordFile
	var runtime_records: BAKE.RecordFile
	if usable:
		catalog_records = BAKE.open_records(RECORDS_NAME, _bake_key)
		usable = catalog_records != null
	if usable and (baked.model.get("equipment_runtime", {}) as Dictionary).get(RUNTIME_MARK) == true:
		runtime_records = BAKE.open_records(RUNTIME_NAME, _bake_key)
		usable = runtime_records != null
	if usable:
		if _accept(baked.model, baked.sha256, catalog_records, runtime_records):
			loaded_from_bake = true
			_release_cold()
			return true
		data = {}
	baked = null
	catalog_records = null
	runtime_records = null
	BOOT_LOG.mark("rules_cold_build", {"bake_usable": usable})
	return compile_original_bound(items,contract,_bake_key)

## Compile outcomes of _load_candidate().
const COMPILED: int = 1
const REJECTED: int = 0
## The record files could not be written or read back: nothing was accepted
## and the same inputs are compiled again with every part resident.
const RESIDENT_RETRY: int = -1
## Disk-required policy (current523_bake_cache.gd disk_required(), the default
## on Android/iOS): a record writer create / append / commit / reopen / index
## failure is an explicit failure instead of a resident recompile. Nothing is
## accepted, the state before the compile is restored, and the next start
## retries. Only the producer's own unfinished .part files are removed.
const STORE_FAILED: int = -2
## Test-visible: how often a resident recompile ran (never under disk-required).
var resident_retries: int = 0
## Last store failure of this owner ({} when none): stage and message.
var store_failure: Dictionary = {}

## Test seam: the definition reader the compile uses (null: the installed
## original through current523_definition_rows.gd).
var _projection_source: Variant = null

func _new_projection() -> Variant:
	var projection = ORIGINAL_PROJECTION.new()
	if _projection_source != null: projection.source = _projection_source
	return projection

## The cold compile behind load_original_bound(): `key` is the bake key of
## these inputs ("" = no device bake: everything stays resident). Bounded:
## the registered catalog identities are held packed, the big original tables
## are read by position, and the two per-item parts (catalog identities,
## equipment runtime) go from the compiler to their record files one item at
## a time (see _load_candidate). If a record file cannot be written, the
## documented fallback is kept: the model is compiled again fully resident and
## no bake is written, so the next start retries.
func compile_original_bound(items: Array, contract: Dictionary, key: String) -> bool:
	# The accepted state before this compile, restored unchanged if the
	# candidate cannot be stored (disk-required): a failed candidate never
	# replaces or clears what was accepted.
	var before: Dictionary = {"data":data,"recipes":recipes,"digest":digest,"records":_records,
		"runtime":_runtime,"model_key":_model_key,"bake_key":_bake_key,"cold_key":_cold_key}
	store_failure = {}
	_bake_key = ""
	_model_key = ""
	var outcome: int = _compile_bound(items,contract,key)
	if outcome == RESIDENT_RETRY and BAKE.disk_required():
		outcome = STORE_FAILED
		if store_failure.is_empty(): store_failure = {"stage":"verify","message":"원본523 장비 규칙 기록 파일을 다시 읽어 확인하지 못했습니다"}
	if outcome == STORE_FAILED:
		data = before.data
		recipes = before.recipes
		digest = before.digest
		_records = before.records
		_runtime = before.runtime
		_model_key = before.model_key
		_bake_key = before.bake_key
		_cold_key = before.cold_key
		problem = str(store_failure.get("message","")) + " · 기기 저장 공간을 확인한 뒤 다시 시작하면 다시 시도합니다"
		BOOT_LOG.mark("rules_store_failed", {"stage": str(store_failure.get("stage",""))})
		return false
	if outcome == RESIDENT_RETRY:
		resident_retries += 1
		BOOT_LOG.mark("rules_resident_retry")
		data = {}
		_records = null
		_runtime = null
		outcome = _compile_bound(items,contract,"")
		if outcome == COMPILED:
			# As before a failed record write: cold parts may still be offloaded.
			_cold_key = key
			_release_cold()
	return outcome == COMPILED

class BindingHash extends RefCounted:
	var reader: Object
	var items: Array
	var contract: Dictionary
	func run() -> Dictionary:
		var result: Dictionary=ORIGINAL_PROJECTION.binding_document(items,contract,false,false,reader)
		return result if reader.get("read_error")==OK else {}

## The private compiler borrows these inputs while its caller is blocked.
## Foreign objects/cycles keep the sequential path (no worker callbacks).
static func _binding_thread_values_safe(value: Variant, depth: int=0) -> bool:
	if depth>32:return false
	match typeof(value):
		TYPE_NIL,TYPE_BOOL,TYPE_INT,TYPE_FLOAT,TYPE_STRING,TYPE_STRING_NAME:return true
		TYPE_ARRAY:
			for child: Variant in value:
				if not _binding_thread_values_safe(child,depth+1):return false
			return true
		TYPE_DICTIONARY:
			for key: Variant in value:
				if not key is String or not _binding_thread_values_safe(value[key],depth+1):return false
			return true
		TYPE_PACKED_BYTE_ARRAY,TYPE_PACKED_INT32_ARRAY,TYPE_PACKED_INT64_ARRAY,TYPE_PACKED_FLOAT32_ARRAY,TYPE_PACKED_FLOAT64_ARRAY,TYPE_PACKED_STRING_ARRAY:return true
	return false

func _parallel_binding_reader(items: Array, contract: Dictionary) -> Object:
	# Real private synchronous owner only. Public/injected/subclass/provider
	# paths preserve the old sequential API, calls and cache observations.
	if _projection_source!=null or get_script().resource_path!="res://scripts/crafting/patch523_rules.gd" or items.size()<1024 or OS.get_processor_count()<2 or OS.get_thread_caller_id()!=OS.get_main_thread_id() or OS.get_environment("TWILIGHT_BINDING_SEQUENTIAL")=="1":return null
	if not NATIVE_FIELDS._weight_store_exact or NATIVE_FIELDS._store==null or NATIVE_FIELDS._store.get_script()!=NATIVE_FIELDS._weight_script:return null
	if not _binding_thread_values_safe(items) or not _binding_thread_values_safe(contract) or not _binding_thread_values_safe(NATIVE_FIELDS._cache):return null
	var current: Object=NATIVE_FIELDS._store
	if current.get("interning")!=false or current.get("file")==null:return null
	# Reopen through the normal original/code key, complete file SHA and index
	# checks. The worker owns this handle; it never seeks the live template.
	var fork: Object=NATIVE_PROJECTION._open_templates()
	if fork==null or fork.get_script()!=current.get_script() or fork.offsets!=current.offsets or fork.file.get_path_absolute()!=current.file.get_path_absolute():return null
	fork.interning=false
	return NATIVE_FIELDS._binding_reader(fork)

func _compile_bound(items: Array, contract: Dictionary, key: String) -> int:
	var projection = _new_projection()
	var started: int = BOOT_LOG.begin("rules_binding",{"items":items.size()})
	var reader: Object=_parallel_binding_reader(items,contract)
	var binding: Dictionary
	var binding_sha: String=""
	var hash_job: BindingHash=null
	var hash_thread: Thread=null
	if reader==null:
		var document: Dictionary=ORIGINAL_PROJECTION.binding_document(items,contract,true,true)
		binding=document.binding;binding_sha=document.sha256
	else:
		binding=ORIGINAL_PROJECTION.binding_projection(items,contract)
		hash_job=BindingHash.new();hash_job.reader=reader;hash_job.items=items;hash_job.contract=contract
		hash_thread=Thread.new()
		if hash_thread.start(hash_job.run)!=OK:
			binding_sha=str(hash_job.run().get("sha256",""));hash_thread=null
			if binding_sha.length()!=64:
				projection.problem="원본 장비 입력 전체 해시를 완료하지 못했습니다."
				hash_job=null;reader=null
				BOOT_LOG.end("rules_binding",started,{"ok":false,"reason":"binding_hash_read_error"})
				return _load_candidate(projection,{},key)
	BOOT_LOG.end("rules_binding",started,{"overlapped":reader!=null})
	started = BOOT_LOG.begin("rules_build")
	var candidate: Dictionary=projection.build_bound(binding,binding_sha)
	binding={}
	BOOT_LOG.end("rules_build",started,{"ok":not candidate.is_empty()})
	if hash_thread!=null:
		started=BOOT_LOG.begin("rules_binding_hash_join")
		var result: Variant=hash_thread.wait_to_finish()
		BOOT_LOG.end("rules_binding_hash_join",started)
		if result is Dictionary and str(result.get("sha256","")).length()==64 and int(result.get("bytes",-1))>=0:binding_sha=result.sha256
		else:
			projection.problem="원본 장비 입력 전체 해시를 완료하지 못했습니다."
			candidate={}
		if not candidate.is_empty():candidate.binding_catalog_sha256=binding_sha
	hash_job=null;hash_thread=null;reader=null
	projection._enable_runtime_reuse(self)
	return _load_candidate(projection,candidate,key)

## Serializes, identifies and accepts a compiled candidate. With `key` (and
## record storage usable) the per-item parts are written to their record
## files while they are serialized, so the accepted model is already in its
## offloaded form and no item's catalog identity or runtime is held twice.
func _load_candidate(projection: Variant, candidate: Dictionary, key: String) -> int:
	# UNVERIFIED: the original ZIP identifies inputs; the actual normalized
	# payload bytes identify this rules model. No private file is generated.
	problem = ""
	if candidate.is_empty():
		problem = projection.problem
		projection.call("release")
		return REJECTED
	var offload: bool = not key.is_empty() and OS.get_environment("TWILIGHT_RULES_RECORDS_RESIDENT") != "1"
	var wanted: bool = offload
	var record_writer: Object = null
	var runtime_writer: Object = null
	if offload:
		# Earlier handles on these files are dropped before they are replaced.
		_records = null
		_runtime = null
		record_writer = BAKE.record_writer(RECORDS_NAME,key)
		runtime_writer = BAKE.record_writer(RUNTIME_NAME,key) if record_writer != null else null
		if runtime_writer == null:
			if record_writer != null: record_writer.abort()
			record_writer = null
			if BAKE.disk_required():
				# Disk-required: no whole-model resident compile on this device.
				store_failure = {"stage":"create","message":"원본523 장비 규칙 기록 파일을 만들 수 없습니다"}
				projection.call("release")
				return STORE_FAILED
			# Storage unusable: documented fallback, everything stays resident.
			offload = false
	var items_part: Variant = candidate.get("items")
	var runtime_part: Variant = candidate.get("equipment_runtime")
	if offload and not (items_part is ORIGINAL_PROJECTION.Part and runtime_part is ORIGINAL_PROJECTION.Part):
		record_writer.abort(); runtime_writer.abort()
		record_writer = null; runtime_writer = null
		offload = false
	if offload:
		# Same records, IDs and order as writing them from the accepted model.
		items_part.take = func(id: String, entry: Variant) -> Variant:
			if entry is Dictionary and (entry as Dictionary).has("catalog_record"):
				record_writer.add(id,entry.catalog_record)
				entry.erase("catalog_record")
				entry[RECORDS_MARK] = true
			return entry
		runtime_part.take = func(id: String, value: Variant) -> Variant:
			runtime_writer.add(id,value)
			return ORIGINAL_PROJECTION.SKIP
		runtime_part.finish = func(_kept: Dictionary) -> Variant:
			return {RUNTIME_MARK: true} if runtime_part.count > 0 else {}
	# The model is identified by, and loaded as, the parse of its JSON bytes;
	# both come from one streamed pass instead of a whole-model text.
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	var size: Array = [0]
	var started: int = BOOT_LOG.begin("rules_round_trip",{"offload":offload})
	var parsed: Variant = ORIGINAL_PROJECTION.stream_round_trip(candidate,hash,3,size)
	var record_count: int = int(items_part.count) if offload else 0
	var runtime_count: int = int(runtime_part.count) if offload else 0
	# The parts' callables hold the compiler and the writers: dropped here.
	for part: Variant in [items_part,runtime_part]:
		if part is ORIGINAL_PROJECTION.Part:
			part.make = Callable(); part.take = Callable(); part.finish = Callable()
	items_part = null
	runtime_part = null
	candidate.clear()
	var stream_problem: String = str(projection.problem)
	projection.call("release")
	BOOT_LOG.end("rules_round_trip",started,{"bytes":int(size[0])})
	if int(size[0]) < 0 or int(size[0]) > MAX_BYTES or (offload and not _valid_model(parsed)):
		if offload: record_writer.abort(); runtime_writer.abort()
		if int(size[0]) < 0: problem = stream_problem
		elif int(size[0]) > MAX_BYTES: problem = "원본523 제작 규칙 파일 크기를 확인하세요"
		return REJECTED
	var sha: String = hash.finish().hex_encode()
	var stored_catalog: BAKE.RecordFile
	var stored_runtime: BAKE.RecordFile
	if offload:
		started = BOOT_LOG.begin("rules_records_commit",{"records":record_count,"runtime":runtime_count})
		var committed: bool = BAKE.finish_records(record_writer)
		if runtime_count == 0: runtime_writer.abort()
		elif committed: committed = BAKE.finish_records(runtime_writer)
		else: runtime_writer.abort()
		record_writer = null
		runtime_writer = null
		# Read back before anything depends on them.
		if committed:
			stored_catalog = BAKE.open_records(RECORDS_NAME,key)
			committed = stored_catalog != null and stored_catalog.offsets.size() == record_count
			if committed and runtime_count > 0:
				stored_runtime = BAKE.open_records(RUNTIME_NAME,key)
				committed = stored_runtime != null and stored_runtime.offsets.size() == runtime_count
		BOOT_LOG.end("rules_records_commit",started,{"ok":committed})
		if not committed:
			store_failure = {"stage":"commit","message":"원본523 장비 규칙 기록 파일을 저장하지 못했습니다"}
			return RESIDENT_RETRY
		_model_key = key
	started = BOOT_LOG.begin("rules_accept")
	var accepted: bool = _accept(parsed,sha,stored_catalog,stored_runtime)
	BOOT_LOG.end("rules_accept",started,{"ok":accepted})
	if not accepted: return REJECTED
	if offload:
		# Every offloaded entry must be readable from the opened files.
		var complete: bool = _records != null and (runtime_count == 0 or (_runtime != null and _runtime_ids.size() == runtime_count))
		if complete:
			for id: Variant in data.items:
				var entry: Variant = data.items[id]
				if entry is Dictionary and (entry as Dictionary).get(RECORDS_MARK) == true and not _records.has(str(id)):
					complete = false
					break
		if not complete:
			data = {}
			recipes = {}
			digest = ""
			store_failure = {"stage":"index","message":"원본523 장비 규칙 기록 파일의 색인이 맞지 않습니다"}
			return RESIDENT_RETRY
		# Baked after acceptance in its offloaded form (catalog identities and
		# runtime live in their record files), so a later start decodes only the
		# light model. Without both record files the bake is never used.
		started = BOOT_LOG.begin("rules_bake_write")
		BAKE.write(BAKE_NAME,key,{"model":data,"sha256":sha,"offloaded":true})
		BOOT_LOG.end("rules_bake_write",started)
	elif wanted:
		# Record storage was unusable from the start: as before, the cold parts
		# may still be offloaded under the same key.
		_cold_key = key
	# The bake keeps the whole model; only then are cold parts released.
	started = BOOT_LOG.begin("rules_cold_release")
	_release_cold()
	BOOT_LOG.end("rules_cold_release",started)
	return COMPILED

func _accept(parsed: Variant, expected_sha256: String, catalog_records: BAKE.RecordFile = null,
		runtime_records: BAKE.RecordFile = null) -> bool:
	if not _valid_model(parsed): return false
	# Rejected replacements never erase the last valid registry.
	data = parsed
	_bonus_ids.clear()
	_bonus_ready = false
	_bonus_packed = false
	_bonus_sorted = PackedInt64Array()
	_cold = null
	_cold_key = ""
	_cold_parts = PackedStringArray()
	_cold_cache.clear()
	_offload_catalog_records(catalog_records, runtime_records)
	# Shared with data.recipes (read-only: material_selection() duplicates a
	# recipe before choosing materials) instead of a second deep copy.
	recipes = data.recipes
	digest = expected_sha256
	return true

## The structure checks of _accept() (sets `problem`); nothing is changed.
func _valid_model(parsed: Variant) -> bool:
	# Bound to the original 523 definitions and the registered records only
	# (no catalog_v19 identity since 2026-12-09; older models are compiled again).
	if not parsed is Dictionary or parsed.get("schema", "") != SCHEMA or parsed.get("snapshot", "") != "patch523" or parsed.has("catalog_sha256") or parsed.get("source_archive_sha256", "") != SOURCE_DEFINITIONS.SOURCE_SHA:
		problem = "원본523 제작 규칙·현재 아이템 DB 불일치"
		return false
	for key: String in ["recipes", "raw_recipes", "items", "bonuses", "bonus_types", "enchantment", "source_files"]:
		if not parsed.get(key) is Dictionary:
			problem = "원본523 제작 규칙 구조 오류"
			return false
	for id: Variant in parsed.recipes:
		var value: Variant = parsed.recipes[id]
		if not value is Dictionary or not str(id).begins_with("patch523:") or value.get("id", "") != id or value.get("source_snapshot", "") != "patch523" or not value.get("result") is Dictionary or not value.get("materials") is Array or int(value.get("adena", -1)) < 0:
			problem = "원본523 제작식 구조 오류"
			return false
		for material: Variant in value.materials:
			if not valid_material(material):
				problem = "원본523 재료 상태 구조 오류"
				return false
		if value.has("outcomes"):
			if not value.outcomes is Array or value.outcomes.size()<2:
				problem="원본 제작 결과 분기 구조 오류"; return false
			var total: int=0
			for outcome: Variant in value.outcomes:
				if not valid_outcome(outcome) or typeof(outcome.get("probability")) not in [TYPE_INT,TYPE_FLOAT] or float(outcome.probability)!=float(int(outcome.probability)) or int(outcome.probability)<1:
					problem="원본 제작 확률 구조 오류"; return false
				total+=int(outcome.probability)
			if total!=1000000:
				problem="원본 제작 확률 합계 오류"; return false
		if value.has("craft_conditions") and not CONDITIONS.valid(value.craft_conditions):
			problem="원본 제작 자격 구조 오류"; return false
		if value.has("bonus_outputs"):
			# TWILIGHT 근사 2026-11-16 (patch523_craft_approx): stack bonuses only.
			if not value.bonus_outputs is Array or value.bonus_outputs.is_empty():
				problem="원본 제작 추가 지급 구조 오류"; return false
			for bonus: Variant in value.bonus_outputs:
				# A random craft only carries the clan share of one outcome row.
				if not valid_material(bonus) or bonus.physical or bonus.get("kind") not in ["payback","clan"] or not CONDITIONS.integer(bonus.get("source_row_id"),1,2147483647) or value.has("outcomes") != (bonus.get("outcome_conditional",false) == true and bonus.kind == "clan"):
					problem="원본 제작 추가 지급 구조 오류"; return false
		if value.has("material_slots"):
			if not value.material_slots is Array:
				problem = "원본523 후보 슬롯 구조 오류"
				return false
			for slot: Variant in value.material_slots:
				if not slot is Dictionary or typeof(slot.get("slot_index")) not in [TYPE_INT,TYPE_FLOAT] or not slot.get("candidates") is Array or slot.candidates.is_empty():
					problem = "원본523 후보 슬롯 구조 오류"
					return false
				for material: Variant in slot.candidates:
					if not valid_material(material) or typeof(material.get("row_id")) not in [TYPE_INT,TYPE_FLOAT] or int(material.row_id)<1:
						problem = "원본523 후보 재료 구조 오류"
						return false
	return true

func recipe_evidence(craft_id: int) -> Dictionary:
	var result: Dictionary = {}
	var tables: Dictionary = {"inputs":"ItemCraftInput","outputs":"ItemCraftOutputView","views":"ItemCraftView","restrictions":"ItemCraftRestriction"}
	var cached_groups: Dictionary = data.get("raw_recipes",{})
	for key: String in tables:
		var cached: Variant = cached_groups.get(key)
		if cached is Dictionary:
			var values: Variant = cached.get(str(craft_id),[])
			result[key] = values.duplicate(true) if values is Array else []
		else:
			result[key] = SOURCE_DEFINITIONS.related(tables[key],"ItemCraftID",craft_id)
	return result

func recipe_definition(craft_id: int) -> Dictionary:
	# UNVERIFIED: complete original-definition lookup for the integration owner.
	# Reading an unadmitted craft never inserts it into the executable registry.
	var result: Dictionary = {
		"kind":"current523_craft_definition","craft_id":craft_id,
		"inputs":[],"outputs":[],"views":[],"restrictions":[],"items":{},
		"available_in_compiled_recipes":recipes.has("patch523:"+str(craft_id)),
		"reference_only":true,"can_execute":false,"source_identity":{},"problem":"",
	}
	if craft_id <= 0:
		result.problem = "제작 원본 ID가 유효하지 않습니다"
		return result
	result.source_identity = SOURCE_DEFINITIONS.identity()
	if result.source_identity.is_empty():
		result.problem = SOURCE_DEFINITIONS.problem()
		return result
	var tables: Dictionary = {"inputs":"ItemCraftInput","outputs":"ItemCraftOutputView","views":"ItemCraftView","restrictions":"ItemCraftRestriction"}
	for key: String in tables:
		result[key] = SOURCE_DEFINITIONS.related(tables[key],"ItemCraftID",craft_id)
	var item_ids: Dictionary = {}
	for original: Dictionary in result.inputs + result.outputs:
		var item_id: Variant = original.get("ItemClassID")
		if not CONDITIONS.integer(item_id,0,2147483647): continue
		# Original ItemClassID=0 remains only on its original output row.
		# It is the declared failure sentinel, never a generated item record.
		if int(item_id) != 0: item_ids[str(int(item_id))] = true
	for item_id: String in item_ids:
		# The shared read contract retains explicit TestItem exclusions and raw
		# source values. It supplies no ownership, quantity, or grant operation.
		result.items[item_id] = SOURCE_ITEMS.describe(int(item_id))
	result.problem = SOURCE_DEFINITIONS.problem()
	return result

func _source_item_allowed(source_id: int) -> bool:
	if RETIRED_ITEMS.item(source_id):return false
	var original: Dictionary = item_class_of(str(source_id))
	if original.is_empty(): original = SOURCE_ITEMS.describe(source_id).get("item_class",{})
	if not SOURCE_DEFINITIONS.declared_exclusion("ItemClass",original).is_empty():return false
	# UNVERIFIED: read the supplied item's explicit flag; retain excluded rows
	# in the source and private pack instead of turning them into active stock.
	return not original.is_empty() and original.get("ID") == source_id and original.get("TestItem") == false

static func _source_item_tuple(projected: Dictionary, original: Dictionary) -> bool:
	for pair: Array in [["source_id","ItemClassID"],["quantity","Amount"],["level","Enchant"],["bless_code","ItemBlessCodeID"]]:
		var value: Variant = original.get(pair[1])
		if not CONDITIONS.integer(value,0,2147483647): return false
		if pair[0] == "source_id":
			if projected.get(pair[0]) != str(int(value)): return false
		elif not CONDITIONS.integer(projected.get(pair[0]),0,2147483647) or int(projected[pair[0]]) != int(value): return false
	return true

func _source_recipe_contract(recipe: Dictionary) -> Dictionary:
	# UNVERIFIED: exact cached source joins are consumed by material_selection,
	# which quote/execute already call. This does not admit additional recipes.
	var craft_id: Variant = recipe.get("source_craft_id")
	if not CONDITIONS.integer(craft_id,1,2147483647) or recipe.get("id") != "patch523:"+str(int(craft_id)):
		return denied("제작 원본 ID 관계가 필요합니다 · 재료 보존")
	var source: Dictionary = recipe_evidence(int(craft_id))
	if source.get("inputs") is Array:
		var allowed: Dictionary=RETIRED_ITEMS.craft_inputs(source.inputs)
		if not allowed.ok:return denied(RETIRED_ITEMS.REASON)
		source=source.duplicate()
		source.inputs=allowed.rows
	for group: String in ["inputs","outputs","views"]:
		for row: Dictionary in source.get(group,[]):
			if RETIRED_ITEMS.item(row.get("ItemClassID")) or RETIRED_ITEMS.item(row.get("ClanItemClassID")):return denied(RETIRED_ITEMS.REASON)
	# TWILIGHT 근사 2026-11-16 (patch523_craft_approx.TEST_ITEM_SUBSTITUTES):
	# the recorded TestItem substitutes are joined again from the const table.
	var recorded: Dictionary = recipe.get("twilight_approx",{}).get("test_item_substitutes",{})
	if not recorded.is_empty():
		var substitutes: Dictionary = APPROX.substitutes_for(source.get("views",[])+source.get("inputs",[])+source.get("outputs",[]),func(id: int) -> Dictionary: return SOURCE_DEFINITIONS.row("ItemClass",id))
		var expected: Dictionary = {}
		for id: int in substitutes: expected[str(id)] = str(substitutes[id])
		if expected != recorded: return denied("TestItem 대체 근사의 원본 관계가 다릅니다 · 재료 보존")
		for key: String in ["inputs","outputs","views"]: source[key] = APPROX.substitute_rows(source.get(key,[]),substitutes)
	var overrides: Dictionary = recipe.get("twilight_approx",{}).get("row_overrides",{})
	if not overrides.is_empty():
		var fixed: Dictionary = APPROX.apply_overrides(source.get("views",[]),source.get("inputs",[]),source.get("outputs",[]),overrides,func(id: int) -> Dictionary: return SOURCE_DEFINITIONS.row("ItemClass",id))
		if fixed.is_empty(): return denied("행 보정 근사의 원본 관계가 다릅니다 · 재료 보존")
		source.views = fixed.views; source.inputs = fixed.ins; source.outputs = fixed.outs
	for key: String in ["inputs","outputs","views","restrictions"]:
		if not source.get(key) is Array: return denied("제작 원본 관계가 없습니다 · 재료 보존")
		if key != "restrictions" and source[key].is_empty(): return denied("제작 원본 관계가 없습니다 · 재료 보존")
		for value: Variant in source[key]:
			if not value is Dictionary or value.get("ItemCraftID") != int(craft_id): return denied("제작 원본 참조가 다릅니다 · 재료 보존")
	for original: Dictionary in source.inputs + source.outputs:
		if not CONDITIONS.integer(original.get("ItemClassID"),0,2147483647): return denied("제작 원본 품목 참조가 필요합니다")
		if int(original.ItemClassID) != 0 and not _source_item_allowed(int(original.ItemClassID)):
			return denied("제작 원본 품목이 미확정 또는 명시적 시험용입니다 · 재료 보존")
		if int(original.get("ItemHoningEpithetID",0)) != 0: return denied("별도 소유자 제작 조건입니다 · 재료 보존")
		if (int(original.get("ClanItemClassID",0)) != 0 or int(original.get("ClanAmount",0)) != 0) and not _bonus_matches(recipe,"clan",original):
			return denied("별도 소유자 제작 조건입니다 · 재료 보존")
	var conditions: Dictionary = CONDITIONS.source_recipe(recipe,source.views,source.restrictions)
	if not conditions.get("ok",false): return conditions
	var primary_found: bool = false
	var view_found: bool = false
	for original: Dictionary in source.outputs:
		if original.get("ItemCraftOutputTypeID") == 1 and _source_item_tuple(recipe.result,original): primary_found = true
	for original: Dictionary in source.views:
		if _source_item_tuple(recipe.result,original): view_found = true
	if not primary_found or not view_found: return denied("제작 결과와 원본 표시·결과 관계가 다릅니다 · 재료 보존")
	if not recipe.has("outcomes"):
		var main_outputs: Array = []
		for original: Dictionary in source.outputs:
			if not _bonus_matches(recipe,"payback",original): main_outputs.append(original)
		var paid: int = 0
		for bonus: Dictionary in recipe.get("bonus_outputs",[]):
			for original: Dictionary in source.outputs:
				if int(original.get("ID",0)) == int(bonus.source_row_id) and _bonus_matches(recipe,str(bonus.kind),original): paid += 1; break
		if paid != recipe.get("bonus_outputs",[]).size(): return denied("제작 추가 지급의 원본 행이 다릅니다 · 재료 보존")
		source = source.duplicate(); source.outputs = main_outputs
		if source.outputs.size() != 1 or source.outputs[0].get("Probability") != 1000000:
			return denied("원본 제작 결과 분기를 확인해야 합니다 · 재료 보존")
		for view: Dictionary in source.views:
			if view.get("AlwaysSuccess") != 1: return denied("원본 제작 성공 조건이 다릅니다 · 재료 보존")
	else:
		var remaining: Array = source.outputs.duplicate()
		for outcome: Dictionary in recipe.outcomes:
			if outcome.get("twilight_missing_failure",false):
				# Keep the existing explicit missing-failure policy separate from
				# source rows. It must never stand in for an omitted real branch.
				if source.outputs.size() != 1 or source.outputs[0].get("ItemCraftOutputTypeID") != 1 or source.views.size() != 1 or source.views[0].get("AlwaysSuccess") != 0 or not outcome.get("empty_result",false) or outcome.get("probability") != 1000000-int(source.outputs[0].get("Probability",0)):
					return denied("원본과 자체 누락 실패 경계가 다릅니다 · 재료 보존")
				continue
			var found: int = -1
			for index: int in range(remaining.size()):
				var original: Dictionary = remaining[index]
				if _source_item_tuple(outcome,original) and outcome.get("probability") == original.get("Probability") and outcome.get("label") == {0:"실패",1:"성공",2:"대성공"}.get(int(original.get("ItemCraftOutputTypeID",-1)),""):
					found = index
					break
			if found < 0: return denied("제작 결과의 원본 행·확률 관계가 다릅니다 · 재료 보존")
			remaining.remove_at(found)
		if not remaining.is_empty(): return denied("원본 제작 결과가 빠져 있습니다 · 재료 보존")
	return {"ok":true,"source":source}

## TWILIGHT 근사 2026-11-16: the recipe's recorded payback / clan-share bonus
## is exactly this original output row (type 12 Probability 0, or its
## ClanItemClassID/ClanAmount/ClanEnchant/ClanItemBlessCodeID).
static func _bonus_matches(recipe: Dictionary, kind: String, original: Dictionary) -> bool:
	for bonus: Variant in recipe.get("bonus_outputs",[]):
		if not bonus is Dictionary or bonus.get("kind") != kind or int(bonus.get("source_row_id",0)) != int(original.get("ID",-1)): continue
		if kind == "payback":
			if int(original.get("ItemCraftOutputTypeID",-1)) == APPROX.PAYBACK_TYPE and int(original.get("Probability",-1)) == 0 and _source_item_tuple(bonus,original): return true
		else:
			var clan: Array = APPROX.clan_rows([original])
			if clan.size() == 1 and int(original.ClanItemClassID) > 0 and int(original.ClanAmount) > 0 and _source_item_tuple(bonus,clan[0]): return true
	return false

static func _source_material_contract(recipe: Dictionary, source: Dictionary) -> Dictionary:
	var slots: Dictionary = {}
	var ids: Dictionary = {}
	for original: Dictionary in source.inputs:
		if not CONDITIONS.integer(original.get("ID"),1,2147483647) or not CONDITIONS.integer(original.get("SlotIndex"),0,2147483647) or ids.has(int(original.ID)):
			return denied("제작 재료 원본 행·슬롯이 모호합니다 · 재료 보존")
		ids[int(original.ID)] = original
		var slot: int = int(original.SlotIndex)
		if not slots.has(slot): slots[slot] = []
		slots[slot].append(original)
	var fee: int = 0
	var selected_slots: Dictionary = {}
	for slot: int in slots:
		var candidates: Array = slots[slot]
		if candidates.size() == 1 and candidates[0].get("ItemClassID") == 26:
			if candidates[0].get("Enchant") != 0 or candidates[0].get("ItemBlessCodeID") != 1 or not CONDITIONS.integer(candidates[0].get("Amount"),1,1000000000):
				return denied("원본 아데나 재료 상태가 다릅니다 · 재료 보존")
			fee += int(candidates[0].Amount)
			selected_slots[slot] = true
	if int(recipe.get("adena",-1)) != fee: return denied("원본 아데나 재료 합계가 다릅니다 · 재료 보존")
	for material: Dictionary in recipe.materials:
		var original: Dictionary = ids.get(int(material.get("row_id",0)),{})
		if original.is_empty() or material.get("slot_index") != original.SlotIndex or selected_slots.has(int(original.SlotIndex)) or not _source_item_tuple(material,original):
			return denied("선택 재료의 원본 행·슬롯·수량·강화·축복이 다릅니다 · 재료 보존")
		selected_slots[int(original.SlotIndex)] = true
	return {"ok":true} if selected_slots.size() == slots.size() else denied("원본 재료 슬롯의 선택이 필요합니다 · 재료 보존")

static func denied(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}

func _offload_catalog_records(catalog_records: BAKE.RecordFile, runtime_records: BAKE.RecordFile) -> void:
	_records = null
	_runtime = null
	_runtime_ids.clear()
	_runtime_cache.clear()
	var key: String = _model_key
	_model_key = ""
	if key.is_empty() or not data.get("items") is Dictionary or OS.get_environment("TWILIGHT_RULES_RECORDS_RESIDENT") == "1": return
	_cold_key = key
	var items: Dictionary = data.items
	var records: BAKE.RecordFile = catalog_records if catalog_records != null else BAKE.open_records(RECORDS_NAME, key)
	if records == null:
		var ids := PackedStringArray()
		var values: Array = []
		for id: Variant in items:
			if items[id] is Dictionary and (items[id] as Dictionary).has("catalog_record"):
				ids.append(str(id)); values.append(items[id].catalog_record)
		if not BAKE.write_records(RECORDS_NAME,key,ids,values): return
		records = BAKE.open_records(RECORDS_NAME,key)
		if records == null: return
	for id: Variant in items:
		var entry: Variant = items[id]
		if entry is Dictionary and (entry as Dictionary).has("catalog_record") and records.has(str(id)):
			entry.erase("catalog_record")
			entry[RECORDS_MARK] = true
	_records = _compact_records(records)
	# Per-item equipment runtime (enchant/extra option tables) likewise.
	var runtime: Variant = data.get("equipment_runtime")
	if not runtime is Dictionary or (runtime as Dictionary).is_empty(): return
	if (runtime as Dictionary).get(RUNTIME_MARK) == true:
		var existing: BAKE.RecordFile = runtime_records if runtime_records != null else BAKE.open_records(RUNTIME_NAME, key)
		if existing == null: return
		_runtime_ids.clear()
		for id: Variant in existing.offsets: _runtime_ids[str(id)] = true
		_runtime = existing
		return
	var stored: Object = BAKE.open_records(RUNTIME_NAME,key)
	if stored == null:
		var ids := PackedStringArray()
		var values: Array = []
		for id: Variant in runtime: ids.append(str(id)); values.append(runtime[id])
		if not BAKE.write_records(RUNTIME_NAME,key,ids,values): return
		stored = BAKE.open_records(RUNTIME_NAME,key)
		if stored == null: return
	for id: Variant in runtime:
		if not stored.has(str(id)): return
	_runtime_ids.clear()
	for id: Variant in runtime: _runtime_ids[str(id)] = true
	_runtime = stored
	data.equipment_runtime = {RUNTIME_MARK: true}

const RUNTIME_NAME := "equipment_rules_runtime"
const RUNTIME_MARK := "twilight_runtime_offloaded"
var _runtime: Object = null
var _runtime_ids: Dictionary = {}
var _runtime_cache: Dictionary = {}

## The compiled equipment runtime of one item ({} when it has none).
func equipment_runtime_of(source_id: String) -> Dictionary:
	var runtime: Dictionary = data.get("equipment_runtime",{})
	if runtime.get(RUNTIME_MARK) != true: return runtime.get(source_id,{})
	if not _runtime_ids.has(source_id) or _runtime == null: return {}
	if not _runtime_cache.has(source_id):
		# Enhancement tables of the worn and carried equipment; a 64-entry
		# cache was cleared on every save of a large bag (Twm diag 2026-11-29:
		# 135 bake reads per save).
		if _runtime_cache.size() >= 512: _runtime_cache.clear()
		var value: Variant = _runtime.read(source_id)
		_runtime_cache[source_id] = value if value is Dictionary else {}
	return _runtime_cache[source_id]

func has_equipment_runtime(source_id: String) -> bool:
	var runtime: Dictionary = data.get("equipment_runtime",{})
	return _runtime_ids.has(source_id) if runtime.get(RUNTIME_MARK) == true else runtime.has(source_id)

func has_any_equipment_runtime() -> bool:
	var runtime: Dictionary = data.get("equipment_runtime",{})
	return not _runtime_ids.is_empty() if runtime.get(RUNTIME_MARK) == true else not runtime.is_empty()

## The compiled catalog record of one item entry (from storage when offloaded).
func catalog_record_of(source_id: String) -> Dictionary:
	var entry: Variant = data.get("items",{}).get(source_id)
	if not entry is Dictionary: return {}
	if (entry as Dictionary).has("catalog_record"): return entry.catalog_record
	if entry.get(RECORDS_MARK) == true and _records != null:
		var value: Variant = _records.read(source_id)
		if value is Dictionary: return value
	return {}

var _bonus_ids: Dictionary = {}
## One selected original Bonus row by ID string ({} when not selected).
func bonus_row(id: String) -> Dictionary:
	var bonuses: Dictionary = data.get("bonuses",{})
	if bonuses.get("twilight_source_lazy") != true: return bonuses.get(id,{})
	if not _bonus_ready: _prepare_bonus_index()
	if not _bonus_member(id) or not id.is_valid_int(): return {}
	var rows: Array[Dictionary] = SOURCE_DEFINITIONS.related("Bonus","ID",int(id))
	return rows[-1] if not rows.is_empty() else {}

## Membership of the lazy Bonus ID list: a sorted PackedInt64Array (~0.7 MB)
## instead of a Dictionary of ~80,000 ID strings (~7 MB). The packed form is
## used only when every listed ID is a canonical integer string, so it answers
## exactly as the string-keyed set did.
var _bonus_ready: bool = false
var _bonus_packed: bool = false
var _bonus_sorted := PackedInt64Array()

func _prepare_bonus_index() -> void:
	_bonus_ids.clear()
	_bonus_sorted = PackedInt64Array()
	var values: Variant = (data.get("bonuses",{}) as Dictionary).get("ids",[])
	_bonus_packed = values is Array
	if _bonus_packed:
		for value: Variant in values:
			var text: String = str(value)
			if not text.is_valid_int() or str(text.to_int()) != text:
				_bonus_packed = false
				break
			_bonus_sorted.append(text.to_int())
	if _bonus_packed: _bonus_sorted.sort()
	else:
		_bonus_sorted = PackedInt64Array()
		for value: Variant in values: _bonus_ids[str(value)] = true
	# An empty list is read again on the next call, as before.
	_bonus_ready = not _bonus_sorted.is_empty() or not _bonus_ids.is_empty()

func _bonus_member(id: String) -> bool:
	if not _bonus_packed: return _bonus_ids.has(id)
	if not id.is_valid_int() or str(id.to_int()) != id: return false
	var value: int = id.to_int()
	var position: int = _bonus_sorted.bsearch(value)
	return position < _bonus_sorted.size() and _bonus_sorted[position] == value

## Cold model parts. After the original-compiled model is accepted (and baked
## whole), the parts no hot path reads by scanning are kept in a record file on
## this device (keyed like the bake: catalog SHA + registered catalog key +
## source SHA + code key) and replaced in `data` by empty placeholders of the
## same type at the same key. Readers: bonus_type(), offloaded_invoke_option(),
## materialized_data(). TWILIGHT_RULES_RECORDS_RESIDENT=1 keeps everything.
const COLD_NAME := "equipment_rules_cold"
const COLD_ENCHANTMENT: Array[String] = ["InvokeOption","InvokeOptionType","ItemEquipSlot","EquipSlotConfig","ItemBlessBonus",
	"Unit","UIUnit","BonusApplicationType","AttackType","ItemBlessCode","ItemEnchantScrollGroup"]
var _cold: Object = null
var _cold_key: String = ""
var _cold_parts := PackedStringArray()
var _cold_cache: Dictionary = {}

func _release_cold() -> void:
	var key: String = _cold_key
	_cold_key = ""
	if key.is_empty() or data.is_empty() or digest.is_empty() or OS.get_environment("TWILIGHT_RULES_RECORDS_RESIDENT") == "1": return
	_share_item_entries()
	var parts: Dictionary = {}
	for name: String in ["recipes","recipe_admission","bonus_types"]:
		if data.get(name) is Dictionary and not (data[name] as Dictionary).is_empty(): parts[name] = data[name]
	var bonuses: Variant = data.get("bonuses")
	if bonuses is Dictionary and bonuses.get("twilight_source_lazy") == true and bonuses.get("ids") is Array and not (bonuses.ids as Array).is_empty():
		_prepare_bonus_index()
		if _bonus_ready: parts["bonus_ids"] = bonuses.ids
	var tables: Variant = data.get("enchantment")
	if tables is Dictionary:
		for name: String in COLD_ENCHANTMENT:
			if tables.get(name) is Array and not (tables[name] as Array).is_empty(): parts["enchantment:"+name] = tables[name]
	if parts.has("enchantment:InvokeOption"):
		for row: Variant in parts["enchantment:InvokeOption"]:
			if not row is Dictionary or typeof(row.get("ID")) not in [TYPE_INT,TYPE_FLOAT]:
				parts.erase("enchantment:InvokeOption")
				break
	if parts.is_empty(): return
	var cold: Object = BAKE.open_records(COLD_NAME,key)
	if not _cold_complete(cold,parts):
		var writer = BAKE.record_writer(COLD_NAME,key)
		if writer == null: return
		writer.add("digest",digest)
		for name: String in parts:
			writer.add(name,parts[name])
			if name == "bonus_types":
				for id: Variant in parts[name]: writer.add("bonus_type:"+str(id),parts[name][id])
			elif name == "enchantment:InvokeOption":
				# Last row per ID, as the enhancement lookup indexed them.
				for row: Dictionary in parts[name]: writer.add("invoke:"+str(int(row.ID)),row)
		if not BAKE.finish_records(writer): return
		cold = BAKE.open_records(COLD_NAME,key)
		if not _cold_complete(cold,parts): return
	_cold = cold
	_cold_cache.clear()
	# Same key, same type, emptied: key order and readers' types are kept.
	for name: String in parts:
		if name.begins_with("enchantment:"): data.enchantment[name.trim_prefix("enchantment:")] = []
		elif name == "bonus_ids": data.bonuses.ids = []
		else: data[name] = {}
	_cold_parts = PackedStringArray(parts.keys())

func _cold_complete(cold: Object, parts: Dictionary) -> bool:
	if cold == null or cold.read("digest") != digest: return false
	for name: String in parts:
		if not cold.has(name): return false
		if name == "bonus_types":
			for id: Variant in parts[name]:
				if not cold.has("bonus_type:"+str(id)): return false
	return true

func _cold_read(record_id: String) -> Variant:
	if _cold_cache.has(record_id): return _cold_cache[record_id]
	if _cold_cache.size() >= 256: _cold_cache.clear()
	var value: Variant = _cold.read(record_id)
	_cold_cache[record_id] = value
	return value

## Identical offloaded item entries (most native items: lazy marker, offloaded
## marker, no use conditions) share one read-only Dictionary. item_entry()
## never returns an offloaded entry itself, so readers see the same values.
func _share_item_entries() -> void:
	var items: Variant = data.get("items")
	if not items is Dictionary: return
	var canonical: Dictionary = {}
	for id: Variant in (items as Dictionary).keys():
		var entry: Variant = items[id]
		if not entry is Dictionary or (entry as Dictionary).get(RECORDS_MARK) != true: continue
		var bytes: PackedByteArray = var_to_bytes(entry)
		var shared: Variant = canonical.get(bytes)
		if shared == null:
			canonical[bytes] = entry
			continue
		if not (shared as Dictionary).is_read_only(): _freeze(shared)
		items[id] = shared

static func _freeze(value: Variant) -> void:
	if value is Dictionary:
		for key: Variant in value: _freeze(value[key])
		(value as Dictionary).make_read_only()
	elif value is Array:
		for item: Variant in value: _freeze(item)
		(value as Array).make_read_only()

## One original BonusType row by ID string ({} when absent).
func bonus_type(id: String) -> Dictionary:
	if _cold == null or not _cold_parts.has("bonus_types"): return data.bonus_types.get(id,{})
	var value: Variant = _cold_read("bonus_type:"+id)
	return value if value is Dictionary else {}

## The InvokeOption row of one ID when that table is on storage ({} when the
## ID has none); null while the table is resident in data.enchantment.
func offloaded_invoke_option(id: String) -> Variant:
	if _cold == null or not _cold_parts.has("enchantment:InvokeOption"): return null
	var value: Variant = _cold_read("invoke:"+id)
	return value if value is Dictionary else {}

## `data` with every cold part read back: the whole compiled model exactly as
## it was accepted (diagnostics and verification only; reads ~9 MB).
func materialized_data() -> Dictionary:
	var result: Dictionary = data.duplicate(true)
	if _cold == null: return result
	for name: String in _cold_parts:
		var value: Variant = _cold.read(name)
		if name.begins_with("enchantment:"): result.enchantment[name.trim_prefix("enchantment:")] = value
		elif name == "bonus_ids": result.bonuses.ids = value
		else: result[name] = value
	return result

## Catalog record file index as sorted packed integers (~0.4 MB) instead of a
## Dictionary of ~27,000 ID strings (~3.9 MB); used only when every ID is a
## canonical integer string, so has()/read() answer exactly as before.
class CompactRecords extends RefCounted:
	var file: FileAccess
	var keys := PackedInt64Array()
	var offsets := PackedInt64Array()
	func _position(id: String) -> int:
		if not id.is_valid_int() or str(id.to_int()) != id: return -1
		var value: int = id.to_int()
		var position: int = keys.bsearch(value)
		return position if position < keys.size() and keys[position] == value else -1
	func has(id: String) -> bool: return _position(id) >= 0
	func read(id: String) -> Variant:
		var position: int = _position(id)
		if position < 0: return null
		file.seek(offsets[position])
		return file.get_var()

static func _compact_records(records: Object) -> Object:
	if records == null or not records.get("offsets") is Dictionary: return records
	var compact := CompactRecords.new()
	for id: Variant in records.offsets:
		var text: String = str(id)
		if not id is String or not text.is_valid_int() or str(text.to_int()) != text: return records
		compact.keys.append(text.to_int())
	compact.keys.sort()
	compact.offsets.resize(compact.keys.size())
	for id: Variant in records.offsets:
		var position: int = compact.keys.bsearch(str(id).to_int())
		# Two spellings can never share a canonical value; guard anyway.
		if position >= compact.keys.size() or compact.keys[position] != str(id).to_int(): return records
		compact.offsets[position] = int(records.offsets[id])
	for position: int in range(1, compact.keys.size()):
		if compact.keys[position] == compact.keys[position - 1]: return records
	compact.file = records.file
	return compact

## One compiled item entry with its original rows. Entries compiled from the
## installed original keep only a lazy marker; their item_class/item_bonuses/
## enchant_effects are read back from the shared original reader.
## item_entry(id).item_class, kept per ID while `data` is the same catalog.
## The crafting window checks every recipe material's original ItemClass row
## when it opens (~10,000 item_entry calls on the real pack, each a catalog
## record read plus merge). Callers only read the returned row.
var _item_class_memo: Dictionary = {}
var _item_class_memo_data: Variant = null

func item_class_of(source_id: String) -> Dictionary:
	if not is_same(_item_class_memo_data, data):
		_item_class_memo_data = data
		_item_class_memo = {}
	if _item_class_memo.has(source_id): return _item_class_memo[source_id]
	var row: Variant = item_entry(source_id).get("item_class", {})
	var result: Dictionary = row if row is Dictionary else {}
	_item_class_memo[source_id] = result
	return result

func item_entry(source_id: String) -> Dictionary:
	var entry: Variant = data.get("items",{}).get(source_id)
	if not entry is Dictionary: return {}
	if (entry as Dictionary).get("twilight_source_lazy") != true and (entry as Dictionary).get(RECORDS_MARK) != true: return entry
	var full: Dictionary = {}
	if (entry as Dictionary).get(RECORDS_MARK) == true: full["catalog_record"] = catalog_record_of(source_id)
	full.merge(entry as Dictionary)
	full.erase(RECORDS_MARK)
	if full.get("twilight_source_lazy") != true: return full
	full.erase("twilight_source_lazy")
	full.merge(ORIGINAL_PROJECTION.source_fields(source_id), true)
	return full

func record(source_id: String, stack_bless: int=1) -> Dictionary:
	# Only catalog/variant/use fields are read; no original rows are needed.
	var item: Dictionary = data.get("items",{}).get(source_id,{})
	var result: Dictionary = (item.get("stack_variants",{}).get(str(stack_bless),{}) if stack_bless!=1 else catalog_record_of(source_id)).duplicate(true)
	if result.get("twilight_binding_slim") == true:
		var live: Variant = live_record.call(str(result.get("sourceId",""))) if live_record.is_valid() else {}
		if live is Dictionary and not (live as Dictionary).is_empty() and (live as Dictionary).get("name") == result.get("name"): result = (live as Dictionary).duplicate(true)
		else: result.erase("twilight_binding_slim")
	if not preload("res://scripts/quests/source_dummy523.gd").record_evidence(result).is_empty():return {}
	var use: Dictionary = item.get("use_conditions",{})
	if not use.is_empty(): result["patch523_item_use"]=use.duplicate(true)
	return result

static func identity(physical: Dictionary) -> String:
	var pinned: Variant = physical.get("record", {})
	if not pinned is Dictionary:
		return ""
	var source_id: String = str(pinned.get("sourceId", ""))
	var stored_id: String = str(physical.get("sourceId",source_id))
	if pinned.get("source")=="inven": return source_id if stored_id==source_id else ""
	var native_id: String = str(int(pinned.get("source_item_class_id",0)))
	if pinned.get("source")=="lineagem_patch523" and pinned.get("source_snapshot")=="patch523" and pinned.get("source_m_native_item",false) and source_id=="m523:item:"+native_id and int(native_id)>0:
		# Old seal boxes wrote the bare ID on the instance and the canonical
		# namespaced ID on its pinned record. Both must describe the same seal.
		if stored_id==source_id or (native_id in ["30671","130551"] and stored_id==native_id): return native_id
	return ""

## A pinned (saved) field equals the catalog's. JSON restores integral
## numbers inside arrays as floats ([2] -> [2.0], e.g. source_equip_group_ids),
## and a Godot Array compares 2.0 != 2, so a reloaded seal stopped matching
## its own catalog entry; array elements compare by numeric value, in order.
## JSON restores every saved number as a float ([2] -> [2.0], {"melee": 2} ->
## {"melee": 2.0}), and Godot compares 2.0 != 2 inside Arrays and Dictionaries,
## so a reloaded seal stopped matching its own catalog entry and its compiled
## enhancement tables (it could not be enhanced after any save/load). Numbers
## compare by value at every depth; keys, sizes, strings and every other
## value compare exactly.
static func _saved_value_matches(saved: Variant, canonical: Variant) -> bool:
	if typeof(saved) in [TYPE_INT,TYPE_FLOAT] and typeof(canonical) in [TYPE_INT,TYPE_FLOAT]:
		return float(saved)==float(canonical)
	if saved is Array and canonical is Array:
		if saved.size()!=canonical.size(): return false
		for index: int in saved.size():
			if not _saved_value_matches(saved[index],canonical[index]): return false
		return true
	if saved is Dictionary and canonical is Dictionary:
		if saved.size()!=canonical.size(): return false
		for key: Variant in canonical:
			if not saved.has(key) or not _saved_value_matches(saved[key],canonical[key]): return false
		return true
	return saved==canonical

static func _source_ids_match(left: Variant, right: Variant, allow_zero: bool=false, ordered: bool=false) -> bool:
	if not left is Array or not right is Array or left.size()!=right.size(): return false
	var a: Array[int]=[]
	var b: Array[int]=[]
	for pair: Array in [[left,a],[right,b]]:
		for value: Variant in pair[0]:
			if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or float(value)!=float(int(value)) or int(value)<(0 if allow_zero else 1): return false
			pair[1].append(int(value))
	if not ordered:
		a.sort()
		b.sort()
	return a==b

## The compiled catalog identity (no live-record substitution).
func compiled_record(source_id: String, stack_bless: int=1) -> Dictionary:
	var item: Dictionary = data.get("items",{}).get(source_id,{})
	var result: Dictionary = (item.get("stack_variants",{}).get(str(stack_bless),{}) if stack_bless!=1 else catalog_record_of(source_id)).duplicate(true)
	if not preload("res://scripts/quests/source_dummy523.gd").record_evidence(result).is_empty():return {}
	return result

## record()'s identity without its deep copy, for read-only branch checks
## over every item (the craft item index): the catalog or live record that
## record() copies, {} where record() is {}.
## Never mutate the result; take record() for anything that is stored.
func record_view(source_id: String) -> Dictionary:
	var result: Dictionary = catalog_record_of(source_id)
	if result.get("twilight_binding_slim") == true:
		# The same live substitution record() makes, without its copy.
		var live: Variant = live_record.call(str(result.get("sourceId",""))) if live_record.is_valid() else {}
		if live is Dictionary and not (live as Dictionary).is_empty() and (live as Dictionary).get("name") == result.get("name"): result = live
	if not preload("res://scripts/quests/source_dummy523.gd").record_evidence(result).is_empty(): return {}
	return result

## compiled_record() without its copy (read only).
func _compiled_view(source_id: String, stack_bless: int=1) -> Dictionary:
	var item: Dictionary = data.get("items",{}).get(source_id,{})
	var result: Dictionary = item.get("stack_variants",{}).get(str(stack_bless),{}) if stack_bless!=1 else catalog_record_of(source_id)
	if not preload("res://scripts/quests/source_dummy523.gd").record_evidence(result).is_empty():return {}
	return result

func catalog_identity_matches(item: Dictionary, source_id: String, stack_bless: int=1) -> bool:
	# Compare against the compiled identity, never the live record itself.
	# Read-only view: this comparison runs for every item of the craft index.
	var canonical: Dictionary=_compiled_view(source_id,stack_bless)
	# TWILIGHT 근사 2026-11-16: records of another owner (patch523_craft_approx).
	var owner: String=str(data.get("items",{}).get(source_id,{}).get("twilight_owner_binding","")) if stack_bless==1 else ""
	if owner=="wallet": return not canonical.is_empty() and str(item.get("name",""))==str(canonical.get("wallet_inventory_key"))
	if canonical.is_empty() or item.get("name")!=canonical.get("name") or item.get("source")!=canonical.get("source") or item.get("sourceId")!=canonical.get("sourceId"): return false
	if owner=="supply": return load("res://scripts/cards/native_awakening_supply.gd").call("exact",item,int(source_id))
	if owner=="owner": return int(item.get("source_item_class_id",0))==PERIOD.canonical(int(source_id)) and item.get("source_m_native_item",false)!=true
	if canonical.get("source")!="lineagem_patch523" or not canonical.get("source_m_native_item",false): return false
	for key: String in ["source_snapshot","source_item_class_id","source_display_name","source_is_stackable","source_test_item","source_level_limit_min","source_level_limit_max","slot"]:
		if NATIVE_FIELDS.field_view(item,key)!=NATIVE_FIELDS.field_view(canonical,key): return false
	# The item entry (a lazy projection) only decides a material's class rule.
	var entry: Dictionary={}
	var entry_loaded: bool=false
	for key: String in ["source_class_ids","source_equip_slot_ids"]:
		var allow_zero: bool=false
		if key=="source_class_ids" and canonical.get("slot")=="material":
			if not entry_loaded:
				entry=item_entry(source_id)
				entry_loaded=true
			var allowed: Dictionary=entry.get("craft_material_only_class_references",{})
			allow_zero=allowed.get("scope")=="source_input_only" and allowed.get("class_ids")==NATIVE_FIELDS.field_view(canonical,key) and entry.get("item_bonuses",[]).is_empty()
		# TWILIGHT 근사 2026-11-16: an item limited only to ClassID 0 is for every class.
		if key=="source_class_ids" and _source_ids_match(NATIVE_FIELDS.field_view(canonical,key),[0],true) and _source_ids_match(NATIVE_FIELDS.field_view(item,key),[0],true): allow_zero=true
		if not _source_ids_match(NATIVE_FIELDS.field_view(item,key),NATIVE_FIELDS.field_view(canonical,key),allow_zero): return false
	var stock_id: String = str(PERIOD.canonical(int(source_id))) if PERIOD.MAP.has(int(source_id)) else source_id
	if stack_bless!=1:return NATIVE_FIELDS.field_view(canonical,"source_is_stackable",false) and int(item.get("source_bless_raw",0))==stack_bless and str(item.sourceId)=="m523:item:"+stock_id+":bless:"+str(stack_bless)
	return identity({"record":item})==stock_id

static func bless_code(physical: Dictionary) -> int:
	var pinned: Dictionary = physical.get("record", {})
	var result: int = 2 if BLESS.is_blessed(physical, pinned) else 1
	if pinned.get("source_m_native_item",false) and int(pinned.get("source_bless_raw",result))!=result: return -1
	return result if int(physical.get("source_bless_code", result)) == result else -1

static func _worn(equipped: Dictionary, id: String) -> bool:
	for value: Variant in equipped.values():
		if value is Dictionary and str(value.get("instance_id", "")) == id:
			return true
	return false

static func _drop_proof_matches(proof: Variant, source_id: String, source_bless: int) -> bool:
	if not proof is Dictionary or proof.get("source_snapshot")!="patch523" or int(proof.get("source_item_class_id",0))!=int(source_id) or int(proof.get("bless_raw",0))!=source_bless or int(proof.get("required_quest_id",-1))!=0 or int(proof.get("source_npc_id",0))<1: return false
	if proof.get("selection_policy")!="host_uniform_distinct_items_then_distinct_variants" or proof.get("quantity_policy")!="host_one" or not proof.get("source_rows") is Array or proof.source_rows.is_empty(): return false
	for row: Variant in proof.source_rows:
		if not row is Dictionary or int(row.get("ItemClassID",0))!=int(source_id) or int(row.get("NpcClassID",0))!=int(proof.source_npc_id) or int(row.get("Bless",0))!=source_bless or int(row.get("RequiredQuestID",-1))!=0: return false
	return true

static func _reward_proof_matches(proof: Variant, source_id: String) -> bool:
	# PR238 f078a465 acquisition evidence describes the initial grant. Current
	# enhancement/blessing are separately checked; legitimate reforging does
	# not rewrite or invalidate the supplier's historical receipt.
	if not proof is Dictionary or proof.get("source_snapshot")!="patch523" or not proof.get("supplier") is Dictionary or proof.supplier.is_empty():return false
	for key: String in ["item_class_id","source_item_class_id","bless","enchant"]:
		var value: Variant=proof.get(key)
		if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value)) or float(value)!=float(int(value)):return false
	return int(proof.item_class_id)==int(source_id) and int(proof.source_item_class_id)==int(source_id) and int(proof.bless) in [1,2,3] and int(proof.enchant)>=0

func _state_matches(physical: Dictionary, material: Dictionary, allow_smelt_loss: bool) -> bool:
	if identity(physical) != str(material.source_id) or int(physical.get("level", -1)) != int(material.level) or bless_code(physical) != int(material.bless_code):
		return false
	if str(physical.get("element", "")) != "" or int(physical.get("element_level", 0)) != 0:
		return false
	var canonical: Dictionary = record(str(material.source_id))
	if canonical.is_empty():
		return false
	# Compare the same verified ItemClass data whether a saved record stores
	# its template fields inline or loads them lazily.
	canonical = NATIVE_FIELDS.full(canonical)
	var annotated: Dictionary = OPTIONS.annotate(canonical)
	var pinned: Dictionary = NATIVE_FIELDS.full(physical.get("record", {}))
	if not catalog_identity_matches(pinned,str(material.source_id)): return false
	if canonical.get("source_m_native_item",false):
		# The catalog can regenerate tooltip copy as display tables become
		# available. It has no bearing on a saved seal's identity or modifiers.
		for key: Variant in canonical:
			if key == "source_enchant_group_ids":
				# JSON restores integral group IDs as floats inside the array.
				if not _source_ids_match(pinned.get(key),canonical[key],false,true): return false
			elif key not in ["desc","bless_state","blessed","source_bless_raw","patch523_item_use","source_class_ids","source_equip_slot_ids"] and not _saved_value_matches(pinned.get(key),canonical[key]): return false
	for key: Variant in pinned:
		if key == "originalSourceOptions":
			if pinned[key] != canonical.get("sourceOptions", []):
				return false
		elif key == "enhancement_options":
			if not _saved_value_matches(pinned[key],canonical.get(key, {})) and not _saved_value_matches(pinned[key],supported_seal_options(str(material.source_id), int(material.bless_code))) and not _saved_value_matches(pinned[key],ENHANCEMENT.prepare(self,canonical,int(material.bless_code)).get(key,{})):
				return false
		elif key in ["enhancement_extra_options","patch523_blessing_bonus","patch523_invoke_options"]:
			if not _saved_value_matches(pinned[key],ENHANCEMENT.prepare(self,canonical,int(material.bless_code)).get(key,{})): return false
		elif key == "patch523_item_use":
			if not _saved_value_matches(pinned[key],canonical.get(key,{})): return false
		elif key == "source_m_drop_proof":
			if not _drop_proof_matches(pinned[key],str(material.source_id),int(material.bless_code)): return false
		elif key == "source_m_item_id":
			if int(pinned[key])!=int(material.source_id): return false
		elif key in ["bless_state", "blessed", "grade_original", "grade_evidence", "patch523_effect_basis", "weaponTypeKey", "attackKind", "attackRangeCells", "ammo", "weaponAttackSpeed"]:
			continue
		elif key == "weight" and not canonical.has(key):
			if int(pinned[key]) != 3:
				return false
		elif not canonical.has(key) and not annotated.has(key):
			return false
		elif key in ["name", "source", "sourceId", "slot", "type", "atk", "def", "hit", "hpFlat", "hpPct", "speed", "attackSpeed", "stat"]:
			if pinned[key] != canonical.get(key) and pinned[key] != annotated.get(key):
				return false
	# Unknown instance options stay protected. A known smelt state can be lost
	# only by a recipe whose original popup explicitly warns about that loss.
	for key: Variant in physical:
		if key not in ["name", "level", "element", "element_level", "record", "sourceId", "source_snapshot", "source_bless_code", "bless_state", "blessed"]:
			if key=="source_m_reward_proof":
				if not canonical.get("source_m_native_item",false) or not _reward_proof_matches(physical[key],str(material.source_id)):return false
				continue
			if key=="source_m_drop_proof":
				if physical[key]!=pinned.get(key) or not _drop_proof_matches(physical[key],str(material.source_id),int(material.bless_code)): return false
				continue
			if key != "source_smelt" or not allow_smelt_loss:
				return false
	return true

static func _stack_has_owned_entities(material: Dictionary, physical: Dictionary, owned_key: String) -> bool:
	# Pending rewards/quest materials have an owner-maintained quantity and
	# receipt. A plain name-keyed debit must never leave that entity unchanged.
	# Until that owner's deduction contract is installed, preserve the stack.
	if _names_depth > 0:
		if not is_same(_names_of, physical):
			_names_of = physical
			_names = {}
			for instance: Variant in physical.values():
				if instance is Dictionary: _names[str(instance.get("name",""))] = true
		return _names.has(owned_key) or _names.has(str(material.item))
	for instance: Variant in physical.values():
		if instance is Dictionary and str(instance.get("name","")) in [owned_key,str(material.item)]:return true
	return false

## While a read-only pass (the 제작 window quoting its rows) holds the bag
## unchanged, the physical names are read once instead of scanning every
## physical item for each material of each quote (~720 entries, several scans
## a quote). Transactions never run inside such a pass.
static var _names_depth: int = 0
static var _names_of: Variant = null
static var _names: Dictionary = {}

static func names_memo_begin() -> void:
	_names_depth += 1

static func names_memo_end() -> void:
	_names_depth = maxi(0, _names_depth - 1)
	if _names_depth == 0:
		_names_of = null
		_names = {}
		_suppliable = {}
		_suppliable_of = null

static var _suppliable: Dictionary = {}
static var _suppliable_of: Variant = null

## can_supply() reads every physical item of the bag; inside a read-only pass
## its answer per output is the same for every quote of that output.
static func _output_suppliable(native_stacks: Script, output: Dictionary, current: Dictionary, inventory: Dictionary, physical: Dictionary) -> bool:
	if _names_depth == 0: return native_stacks.call("can_supply",current,inventory,physical)
	if not is_same(_suppliable_of, physical):
		_suppliable_of = physical
		_suppliable = {}
	var key: String = str(output.source_id) + "|" + str(output.get("bless_code","")) + "|" + str(current.get("name",""))
	if not _suppliable.has(key): _suppliable[key] = native_stacks.call("can_supply",current,inventory,physical)
	return bool(_suppliable[key])

static func _can_add_period_result(output: Dictionary, record: Dictionary, inventory: Dictionary, physical: Dictionary, context: Dictionary) -> bool:
	if not PERIOD.MAP.has(int(output.source_id)):return false
	if record.get("type")!="문양 재료":return load("res://scripts/loot/current523_native_stack.gd").can_supply(record,inventory,physical)
	var world: Variant = context.get("awakening_world")
	if not is_instance_valid(world) or int(output.bless_code)!=1:return false
	var name_value: String = str(record.get("name",""))
	var count: int = 0
	for entry: Variant in physical.values():
		if not entry is Dictionary or entry.get("name")!=name_value:continue
		if not world.growth.source523.material(entry):return false
		count+=1
	return int(inventory.get(name_value,0))>=count

## TWILIGHT 근사 2026-11-17 (docs/PATCH523_CRAFTING_EQUIPMENT.md): a 각성서 held as an
## awakening supply entity (native_awakening_supply: own quantity + receipt) is a craft
## input — its source/legacy receipts are counted and debited entity by entity
## (quest-receipt entities keep their own consumption owner and are not used here).
const AWAKENING_SUPPLY=preload("res://scripts/cards/native_awakening_supply.gd")
static func awakening_pool(material: Dictionary, physical: Dictionary, locks: Dictionary, context: Dictionary, inventory: Dictionary = {}) -> Dictionary:
	var world: Variant=context.get("awakening_world")
	var id: int=int(material.get("source_id",0))
	if bool(material.get("physical",false)) or id not in AWAKENING_SUPPLY.IDS or not world is Node or not is_instance_valid(world) or int(material.get("bless_code",1))!=1 or int(material.get("level",0))!=0:return {}
	var result: Dictionary={}
	# Every same-key entity's quantity (locked ones too): the bag count above
	# it is a plain remainder.
	var held: Dictionary={}
	var unproven: Dictionary={}
	for uid: String in physical:
		var owned: Dictionary=AWAKENING_SUPPLY.proof(world,uid,id)
		if not owned.get("ok",false):
			var entry: Variant=physical[uid]
			if entry is Dictionary:unproven[str(entry.get("name",""))]=true
			continue
		var key: String=str(owned.inventory_key)
		held[key]=int(held.get(key,0))+int(owned.quantity)
		if str(owned.receipt_kind) not in ["source","legacy"]:continue
		if bool(locks.get(key,false)) or bool(locks.get(key+"@@@"+uid,false)):continue
		if not result.has(key):result[key]={"amount":0,"record":owned.record,"awakening_supply":true,"entities":[]}
		result[key].amount=int(result[key].amount)+int(owned.quantity)
		result[key].entities.append(uid)
	# 사용자 보고 2026-12-07 "제작 여전히 대체 재료 우선 선택 안됨 (각성서 조각
	# 등)": a crafted 각성서 is added to the bag as a plain count (execute), so
	# a bag holding crafted and supplied copies counted the supplied entities
	# alone (2 crafted + 3 dropped 영웅 각성서 = 3: 전설 각성서 kept showing the
	# absent 각성서 조각). The plain remainder of the same key counts too and is
	# spent first (execute).
	for key: String in result:
		var counted: Variant=inventory.get(key,0)
		if unproven.has(key) or not (counted is int or counted is float):continue
		var plain: int=int(counted)-int(held.get(key,0))
		if plain<1:continue
		result[key].amount=int(result[key].amount)+plain
		result[key]["plain"]=plain
	return result

## The physical items a transaction stages from: every entry is its own
## shallow copy (an entry field such as a supplied quantity is edited in place,
## _debit_awakening), while a locked record (SAVE_TRIM.lock_records) is shared:
## it can only be replaced, never edited, so the staged save reuses its trimmed
## on-disk form instead of re-trimming a deep copy of the whole bag (제작 저장
## 2026-12-07: ~300 ms a craft on a ~720-item bag).
static func staged_instances(physical: Dictionary) -> Dictionary:
	var staged: Dictionary = {}
	for uid: Variant in physical:
		var entry: Variant = physical[uid]
		if not entry is Dictionary:
			staged[uid] = entry
			continue
		var copy: Dictionary = (entry as Dictionary).duplicate(false)
		for key: Variant in copy:
			var value: Variant = copy[key]
			if value is Dictionary or value is Array:
				if key == "record" and value is Dictionary and (value as Dictionary).is_read_only(): continue
				copy[key] = value.duplicate(true)
		staged[uid] = copy
	return staged

## Debits `quantity` of `key` from the awakening supply entities of `physical`.
static func _debit_awakening(world: Node, physical: Dictionary, key: String, item_id: int, quantity: int) -> bool:
	var remaining: int=quantity
	var ids: Array=physical.keys();ids.sort()
	for uid: Variant in ids:
		if remaining==0:break
		var owned: Dictionary=AWAKENING_SUPPLY.proof(world,str(uid),item_id)
		if not owned.get("ok",false) or str(owned.inventory_key)!=key or str(owned.receipt_kind) not in ["source","legacy"]:continue
		var take: int=mini(remaining,int(owned.quantity));var rest: int=int(owned.quantity)-take
		if rest==0:physical.erase(uid)
		else:physical[uid]["source_card_currency_quantity" if owned.receipt_kind=="legacy" else AWAKENING_SUPPLY.QUANTITY]=rest
		remaining-=take
	return remaining==0

func available_material(material: Dictionary, inventory: Dictionary, items: Dictionary, physical: Dictionary, equipped: Dictionary, locks: Dictionary, allow_smelt_loss: bool, gold: int = -1, context: Dictionary = {}) -> int:
	var item_name: String = str(material.item)
	if bool(material.get("wallet",false)) and str(material.source_id)=="26": return maxi(0,gold)
	if bool(locks.get(item_name, false)) or bool(locks.get(ownership_key(material),false)):
		return 0
	var owned: int = maxi(0, int(inventory.get(ownership_key(material), 0)))
	if not bool(material.physical):
		var item: Dictionary = items.get(item_name, {})
		var total: int=owned if not _stack_has_owned_entities(material,physical,ownership_key(material)) and _stack_identity_matches(item,material) else 0
		for value: Dictionary in wallet_pool(material,item,inventory,locks).values():total+=int(value.amount)
		for value: Dictionary in EXPEDITION_MATERIALS.owned(self,material,inventory,physical,locks,context).values():total+=int(value.amount)
		for value: Dictionary in QUEST_MATERIALS.owned(material,context).values():total+=int(value.row_limit)
		if _stack_has_owned_entities(material,physical,ownership_key(material)):
			for value: Dictionary in awakening_pool(material,physical,locks,context,inventory).values():total+=int(value.amount)
		return total
	# None held: no need to look through the bag. A slot that takes any of 200
	# weapons asked every one of ~1,100 physical items 200 times.
	if owned == 0: return 0
	var eligible: int = 0
	for id: Variant in physical:
		var instance: Variant = physical[id]
		if instance is Dictionary and instance.get("name", "") == item_name and not _worn(equipped, str(id)) and not bool(locks.get(item_name + "@@@" + str(id), false)) and _state_matches(instance, material, allow_smelt_loss):
			eligible += 1
	return mini(owned, eligible)

## 수호석 is kept as a wallet (patch523_item_inventory.COIN_WALLETS); the
## compiled recipe row names its original item and has no wallet binding.
const GUARDIAN_STONE := 147672
static func wallet_pool(material: Dictionary, item: Dictionary, inventory: Dictionary, locks: Dictionary) -> Dictionary:
	if int(material.source_id)!=GUARDIAN_STONE or material.has("inventory_key") or bool(material.physical) or int(material.bless_code)!=1 or int(material.level)!=0 or bool(locks.get("수호석",false)):return {}
	var held: int=maxi(0,int(inventory.get("수호석",0)))
	return {"수호석":{"amount":held,"record":item,"carried_weight":0}} if held>0 else {}

func ownership_key(material: Dictionary) -> String:
	if not material.has("inventory_key"): return str(material.item)
	var key: String=str(material.inventory_key)
	var entry: Dictionary=item_entry(str(material.source_id))
	return key if not key.is_empty() and key==str(entry.get("currency_inventory_key","")) and not bool(material.physical) and int(material.level)==0 and int(material.bless_code)==1 else ""

func _stack_identity_matches(item: Dictionary, material: Dictionary) -> bool:
	if str(data.get("items",{}).get(str(material.source_id),{}).get("twilight_owner_binding",""))=="wallet": return int(material.bless_code)==1 and int(material.level)==0 and ownership_key(material)==str(record(str(material.source_id)).get("wallet_inventory_key","-"))
	if item.get("source","") == "lineagem_patch523": return catalog_identity_matches(item,str(material.source_id),1 if material.physical else int(material.bless_code))
	if str(item.get("sourceId",""))!=str(material.source_id): return false
	var canonical: Dictionary=record(str(material.source_id))
	return item.get("source","")=="twilight_host_binding" and canonical.get("source","")=="twilight_host_binding" and item.get("name")==canonical.get("name") and item.get("host_kind")==canonical.get("host_kind") and item.get("host_amount")==canonical.get("host_amount")

static func recipe_cost(recipe: Dictionary, count: int) -> int:
	var cost: int=int(recipe.adena)*count
	for material: Dictionary in recipe.materials:
		if bool(material.get("wallet",false)) and str(material.source_id)=="26": cost+=int(material.quantity)*count
	return cost

## Source-row contracts are pure functions of the immutable definitions and
## the recipe entry. Every quote of every list row asked them again (제작 창
## 지연 2026-12-06: ~0.2 ms per call, several calls per recipe per build).
## Remembered per recipe content hash and selected rows; a replaced registry
## data object or edited recipe entry is checked afresh.
var _contract_memo: Dictionary = {}
var _contract_memo_data: Variant = null
var _contract_memo_items: int = -1

func _memo_contract(key: String, recipe_hash: int, compute: Callable) -> Dictionary:
	var item_count: int = (data.get("items",{}) as Dictionary).size() if data.get("items") is Dictionary else -1
	if not is_same(_contract_memo_data, data) or item_count != _contract_memo_items:
		_contract_memo = {}
		_contract_memo_data = data
		_contract_memo_items = item_count
	var entry: Variant = _contract_memo.get(key)
	if entry is Array and int(entry[0]) == recipe_hash: return entry[1]
	var result: Dictionary = compute.call()
	_contract_memo[key] = [recipe_hash, result]
	return result

func material_selection(recipe_id: String, choices: Dictionary = {}, show_defaults: bool = false) -> Dictionary:
	if not recipes.has(recipe_id): return denied("원본 제작법이 없습니다")
	var recipe: Dictionary = recipes[recipe_id].duplicate(true)
	var recipe_hash: int = recipe.hash()
	var contract: Dictionary = _memo_contract(recipe_id, recipe_hash, func() -> Dictionary: return _source_recipe_contract(recipe))
	if not contract.get("ok",false): return contract.duplicate(true)
	if not recipe.has("material_slots"):
		var material_contract: Dictionary = _memo_contract(recipe_id+"|fixed", recipe_hash, func() -> Dictionary: return _source_material_contract(recipe,contract.source))
		return {"ok":true,"recipe":recipe} if material_contract.get("ok",false) else material_contract.duplicate(true)
	var selected: Array = []
	var missing: bool = false
	for slot: Dictionary in recipe.material_slots:
		var candidates: Array = slot.candidates
		var chosen: Dictionary = {}
		if candidates.size() == 1:
			chosen = candidates[0]
		else:
			var wanted: int = int(choices.get(str(int(slot.slot_index)), -1))
			for candidate: Dictionary in candidates:
				if int(candidate.row_id) == wanted: chosen = candidate
			if chosen.is_empty() and show_defaults and not candidates.is_empty(): chosen = candidates[0]
		if chosen.is_empty():
			missing = true
			continue
		selected.append(chosen)
	recipe["materials"] = selected
	if not missing:
		var rows: PackedStringArray = []
		for chosen: Dictionary in selected: rows.append(str(chosen.get("row_id","")))
		var material_contract: Dictionary = _memo_contract(recipe_id+"|"+",".join(rows), recipe_hash, func() -> Dictionary: return _source_material_contract(recipe,contract.source))
		if not material_contract.get("ok",false): return material_contract.duplicate(true)
	return {"ok":not missing,"recipe":recipe,"reason":"각 재료 슬롯의 후보를 직접 선택하세요" if missing else ""}

func quote(recipe_id: String, count: int, inventory: Dictionary, gold: int, items: Dictionary, physical: Dictionary, equipped: Dictionary, current_weight: int, capacity: int, locks: Dictionary = {}, choices: Dictionary = {}, context: Dictionary = {}) -> Dictionary:
	var check_choice: Callable = _quote_choice.bind(recipe_id,count,inventory,gold,items,physical,equipped,current_weight,capacity,locks,context)
	var recipe: Dictionary = recipes.get(recipe_id,{})
	# Every original recipe's fixed slots can be paid from issued native stacks
	# (drop, shop and quest grants all carry a physical receipt) with the same
	# exact receipt review and debit used by alternative recipes. This was only
	# the three fixed iron recipes (13/18/19); 사용자 보고 2026-12-05 "재료가
	# 있는데 제작이 안되는게 많음": a receipted stack counted as zero elsewhere.
	var fixed_iron_recipe: bool = recipe.has("material_slots")
	if not context.get("auto_materials",false) or (not recipe.get("requires_material_selection",false) and not fixed_iron_recipe):
		return check_choice.call(choices)
	var preferred: Dictionary = {}
	var manual: Dictionary = {}
	var alternatives: Array[Dictionary] = []
	for slot: Dictionary in recipe.material_slots:
		var candidates: Array = slot.candidates
		if candidates.size() < 2: continue
		var key: String = str(int(slot.slot_index))
		var wanted: int = int(choices.get(key,-1))
		preferred[key] = int(candidates[0].row_id)
		for candidate: Dictionary in candidates:
			if int(candidate.row_id) == wanted:
				preferred[key] = wanted
				manual[key] = wanted
				break
		alternatives.append(slot)
	var first: Dictionary = check_choice.call(preferred)
	var first_ok: bool = first.get("ok",false)
	if first_ok:
		first["material_choices"] = preferred
		if manual.size()==alternatives.size():return first
	# A non-material block (level, limits, 1회씩) still shows the owned
	# alternative in the material cells (사용자 보고 2026-12-06 "보유중인
	# 대체재료가 바로 등록되게"); only recipes without alternatives return here.
	if fixed_iron_recipe and not first.get("material_unavailable",false) and (first_ok or alternatives.is_empty()):return first
	# Qualification, output and other non-material errors still block the
	# transaction. The original material cells can show owned choices anyway.
	var can_retry: bool=first_ok or first.get("material_unavailable",false)
	var craft_world: Variant = context.get("awakening_world")
	var stock_slots: Array[Dictionary] = alternatives.duplicate()
	var automatic_slots: Dictionary = preferred.duplicate()
	# Review the complete original recipe for native stock. Fixed inputs
	# still participate in the debit even though they have no alternate.
	for slot: Dictionary in recipe.material_slots:
		var candidates: Array = slot.candidates
		if candidates.size()!=1:continue
		stock_slots.append(slot)
		automatic_slots[str(int(slot.slot_index))]=int(candidates[0].row_id)
	var stock: Dictionary = QUEST_MATERIALS.automatic_stock(craft_world,stock_slots) if craft_world is Node else {}
	var alternate_context: Dictionary = context.merged({"automatic_native_stock":stock,"automatic_slots":automatic_slots})
	check_choice = _quote_choice.bind(recipe_id,count,inventory,gold,items,physical,equipped,current_weight,capacity,locks,alternate_context)
	var groups: Array[Dictionary] = []
	var display_choices: Dictionary = preferred.duplicate()
	var can_supply_all: bool = true
	var allow_smelt_loss: bool = int(recipe.get("popup_text_id",0)) != 0
	for slot: Dictionary in alternatives:
		var key: String = str(int(slot.slot_index))
		var eligible: Array[int] = []
		# Keep explicit user choices. Otherwise any owned candidate wins,
		# base material first (사용자 지시 2026-12-07 "어떤거든 보유중인거
		# 우선 보유없으면 원재료로표기"); with none owned the base stays shown.
		var candidates: Array = slot.candidates
		for material: Dictionary in candidates:
			var row_id: int = int(material.row_id)
			var backed: int = QUEST_MATERIALS.automatic_units(material,stock,preferred)
			var available: int = available_material(material,inventory,items,physical,equipped,locks,allow_smelt_loss,gold,context)
			if int(material.quantity) * count > available+backed: continue
			eligible.append(row_id)
		# A payable ⇄ choice stays. An unpayable one (stale, or ⇄ stepped
		# onto a row the bag cannot cover) no longer pins the cell at 0/N
		# while another accepted substitute is held (phone report 2026-12-08:
		# 각성서 조각 "기술서 (쇼크 스턴) 0/1" with an owned substitute).
		if manual.has(key) and eligible.has(int(manual[key])):eligible=[int(manual[key])]
		if eligible.is_empty():
			can_supply_all=false
			continue
		display_choices[key]=eligible[0]
		groups.append({"key":key,"rows":eligible})
	if first_ok and display_choices==preferred:return first
	# Most recipes have one alternative slot. When individually viable
	# candidates share a stack or instance, only the complete quote can
	# approve their combined debit. Bound retries in unusually large recipes.
	if can_retry and can_supply_all:
		var attempt: Dictionary = {"left":128}
		var found: Dictionary = _quote_alternatives(check_choice,groups,0,{},attempt)
		if not found.is_empty():return found
		# The full review counted the issued stacks the first one could not:
		# its reason (무게, 결과, 조건) is the real one, not "재료 부족".
		if not first_ok and not str(attempt.get("reason","")).is_empty():first["reason"]=attempt.reason
	if first_ok:return first
	# The panel can still show an owned alternate when another required
	# material or the wallet blocks the whole transaction.
	var preview_stock: Dictionary={}
	for slot: Dictionary in stock_slots:
		var key: String = str(int(slot.slot_index))
		var displayed: int = int(display_choices.get(key,automatic_slots[key]))
		for material: Dictionary in slot.candidates:
			if int(material.row_id)!=displayed:continue
			var amount: int=QUEST_MATERIALS.automatic_units(material,stock,automatic_slots)
			if amount>0:preview_stock[displayed]=amount
			break
	first["material_choices"]=display_choices
	first["preview_native_stock"]=preview_stock
	return first

static func _quote_alternatives(check_choice: Callable, groups: Array[Dictionary], index: int, choices: Dictionary, attempt: Dictionary) -> Dictionary:
	if int(attempt.left) <= 0: return {}
	if index == groups.size():
		attempt.left -= 1
		var quote_result: Dictionary = check_choice.call(choices)
		if quote_result.get("ok",false):
			quote_result["material_choices"] = choices.duplicate()
			return quote_result
		attempt["reason"] = str(quote_result.get("reason",""))
		return {}
	var group: Dictionary = groups[index]
	for row_id: int in group.rows:
		choices[group.key] = row_id
		var result: Dictionary = _quote_alternatives(check_choice,groups,index+1,choices,attempt)
		if not result.is_empty(): return result
		if int(attempt.left) <= 0: break
	return {}

static func _unavailable_material(reason: String) -> Dictionary:
	return denied(reason).merged({"material_unavailable":true})

func _quote_choice(choices: Dictionary, recipe_id: String, count: int, inventory: Dictionary, gold: int, items: Dictionary, physical: Dictionary, equipped: Dictionary, current_weight: int, capacity: int, locks: Dictionary, context: Dictionary) -> Dictionary:
	if not recipes.has(recipe_id) or count < 1 or count > MAX_BATCH or gold < 0 or current_weight < 0 or capacity < 0:
		return denied("원본 제작법·횟수·보관 상태가 유효하지 않습니다")
	if context.has("quest_material_review"):
		var quest_review: Variant=context.quest_material_review
		if not quest_review is Dictionary:return denied("선택 원본 재료 검토 형식 오류")
		if not quest_review.get("ok",false):return denied(str(quest_review.get("reason","선택 원본 재료 확인 필요")))
	var selection: Dictionary = material_selection(recipe_id, choices)
	if not bool(selection.get("ok", false)): return selection
	var recipe: Dictionary = selection.recipe
	var native_review: Dictionary = {}
	var stock: Dictionary = context.get("automatic_native_stock",{})
	if not stock.is_empty():
		var requests: Array = QUEST_MATERIALS.automatic_selections(recipe,count,stock,context.automatic_slots)
		if not requests.is_empty():
			native_review = QUEST_MATERIALS.review(context.awakening_world,self,recipe_id,count,choices,requests)
			if not native_review.get("ok",false): return _unavailable_material(str(native_review.reason))
			context = context.merged({"quest_material_review":native_review},true)
	var qualification: Dictionary=CONDITIONS.stage(recipe,count,context)
	if not bool(qualification.get("ok",false)): return qualification
	if recipe.has("outcomes") and count!=1: return denied("확률 제작은 결과를 확인하며 1회씩 진행합니다")
	var output: Dictionary = recipe.result
	var result_record: Dictionary = record(str(output.source_id),1 if output.physical else int(output.bless_code))
	if ownership_key(output).is_empty(): return denied("원본 결과 재화의 정확한 보유 키가 필요합니다")
	if result_record.is_empty() or str(result_record.get("name", "")) != str(output.item):
		return denied("원본 결과 아이템의 정확한 ID 연결이 필요합니다")
	var wallet_output: bool = bool(output.get("wallet_currency",false)) and str(output.source_id)=="26" and str(result_record.get("source",""))=="lineagem_patch523" and str(output.item)=="아데나" and not bool(output.physical)
	var owner_kind: String=str(data.get("items",{}).get(str(output.source_id),{}).get("twilight_owner_binding",""))
	var current_output: Dictionary = result_record if wallet_output or owner_kind=="wallet" else items.get(str(output.item), {})
	if not wallet_output and not catalog_identity_matches(current_output,str(output.source_id),1 if output.physical else int(output.bless_code)):
		return denied("현재 게임에서 원본 결과 아이템을 사용할 수 없습니다")
	if not output.physical and not wallet_output and owner_kind not in ["wallet","supply"] and _stack_has_owned_entities(output,physical,ownership_key(output)):
		var native_stacks: Script=load("res://scripts/loot/current523_native_stack.gd")
		if not _can_add_period_result(output,current_output,inventory,physical,context) and not _output_suppliable(native_stacks,output,current_output,inventory,physical):return denied("결과 아이템의 기존 개체/영수증 소유자 확인 필요 · 재료 보존")
	var costs: Dictionary = {}
	var selections: Array[String] = []
	var provenance: Dictionary={}
	var material_rows: Array=[]
	# Added up as the bag is: original fractions, rounded once at the end.
	var exact: Object = context.awakening_world if context.has("carried_units") else null
	var scale: int = 1 if exact == null else int(exact.carried_weight.scale)
	var net_weight: int = current_weight if exact == null else int(context.carried_units)
	var cost: int = recipe_cost(recipe,count)
	if gold < cost:
		return _unavailable_material("아데나가 부족합니다")
	for material: Dictionary in recipe.materials:
		if bool(material.get("wallet",false)) and str(material.source_id)=="26": continue
		var item_name: String = str(material.item)
		var owned_key: String=ownership_key(material)
		var required: int = int(material.quantity) * count
		var item: Dictionary = items.get(item_name, {})
		if required < 1 or owned_key.is_empty() or bool(locks.get(item_name, false)) or bool(locks.get(owned_key,false)):
			return _unavailable_material("잠긴 재료 또는 중복 재료는 사용할 수 없습니다")
		if not bool(material.physical):
			var pools: Dictionary={}
			if not _stack_has_owned_entities(material,physical,owned_key) and _stack_identity_matches(item,material):pools[owned_key]={"amount":maxi(0,int(inventory.get(owned_key,0))),"record":item}
			pools.merge(wallet_pool(material,item,inventory,locks))
			pools.merge(EXPEDITION_MATERIALS.owned(self,material,inventory,physical,locks,context))
			pools.merge(QUEST_MATERIALS.owned(material,context))
			if _stack_has_owned_entities(material,physical,owned_key):pools.merge(awakening_pool(material,physical,locks,context,inventory))
			var need: int=required
			var keys: Array=pools.keys();keys.sort()
			# Keep exact native ownership first; the remaining typed key is
			# independently proven, never renamed or promoted into native stock.
			if owned_key in keys:keys.erase(owned_key);keys.push_front(owned_key)
			# Explicit selected quest inputs are spent before automatic canonical
			# or expedition inputs. Their row allocation remains a hard limit.
			var selected_keys: Array=[]
			for key: String in keys:
				if pools[key].get("quest_material",false):selected_keys.append(key)
			for key: String in selected_keys:keys.erase(key)
			keys=selected_keys+keys
			for key: String in keys:
				var take: int=mini(need,maxi(0,int(pools[key].amount)-int(costs.get(key,0))))
				if pools[key].get("quest_material",false):take=mini(take,int(pools[key].row_limit))
				if take<=0:continue
				costs[key]=int(costs.get(key,0))+take
				provenance[key]={"source_id":str(material.source_id),"bless_code":int(material.bless_code),"level":int(material.level),"record":pools[key].record,"expedition":pools[key].has("tuple"),"quest_material":pools[key].get("quest_material",false),"awakening_supply":pools[key].get("awakening_supply",false)}
				if pools[key].has("plain"):provenance[key]["plain"]=int(pools[key].plain)
				material_rows.append({"key":key,"quantity":take,"source_id":str(material.source_id),"material_row_id":int(material.get("row_id",0)),"quest_material":pools[key].get("quest_material",false)})
				net_weight-=_weight_each(exact,key,int(pools[key].get("carried_weight",pools[key].record.get("weight",3))))*take
				need-=take
				if need==0:break
			if need>0:return _unavailable_material(item_name+" 재료가 부족하거나 원본 소지/발급 증명이 일치하지 않습니다")
			continue
		if int(inventory.get(owned_key, 0)) < required + int(costs.get(owned_key, 0)):
			return _unavailable_material(item_name + " 재료가 부족합니다")
		if bool(material.physical):
			var candidates: Array = physical.keys()
			candidates.sort()
			var selected: int = 0
			for raw_id: Variant in candidates:
				var id: String = str(raw_id)
				var instance: Variant = physical[raw_id]
				if not instance is Dictionary or str(instance.get("name", "")) != item_name or id in selections or _worn(equipped, id) or bool(locks.get(item_name + "@@@" + id, false)):
					continue
				if _state_matches(instance, material, int(recipe.get("popup_text_id", 0)) != 0):
					selections.append(id)
					selected += 1
					if selected == required:
						break
			if selected != required:
				return _unavailable_material("재료의 원본 ID·강화·축복·잠금·장착 상태를 확인하세요: " + item_name)
		elif _stack_has_owned_entities(material,physical,owned_key):
			return denied("원본 보상 개체의 수량·제한·영수증 차감 소유자 연결이 필요합니다: "+item_name)
		elif not _stack_identity_matches(item,material):
			return denied("이름만 같은 재료는 사용할 수 없습니다: " + item_name)
		costs[owned_key] = int(costs.get(owned_key, 0)) + required
		net_weight -= _weight_each(exact, owned_key, int(item.get("weight", 3))) * required
	var produced: int = int(output.quantity) * count
	var output_weight: int=_weight_each(exact,ownership_key(output),int(current_output.get("weight",3)))*produced
	for outcome: Dictionary in recipe.get("outcomes",[]):
		if outcome.get("empty_result",false):continue
		if ownership_key(outcome).is_empty(): return denied("확률 결과 재화의 정확한 보유 키가 필요합니다")
		var candidate: Dictionary=items.get(str(outcome.item),{})
		if not outcome.physical and _stack_has_owned_entities(outcome,physical,ownership_key(outcome)):
			# As the fixed result above: held units with an exact receipt simply
			# gain another. Without this a chance recipe was refused for good
			# once its result (or the material a failure returns) was held.
			if not _can_add_period_result(outcome,candidate,inventory,physical,context) and not _output_suppliable(load("res://scripts/loot/current523_native_stack.gd"),outcome,candidate,inventory,physical):
				return denied("확률 결과의 기존 개체 소유자 확인 필요 · 재료 보존")
		if not catalog_identity_matches(candidate,str(outcome.source_id),1 if outcome.physical else int(outcome.bless_code)) or record(str(outcome.source_id),1 if outcome.physical else int(outcome.bless_code)).get("name","")!=outcome.item:
			return denied("모든 확률 결과의 정확한 아이템 ID 연결이 필요합니다")
		output_weight=maxi(output_weight,_weight_each(exact,ownership_key(outcome),int(candidate.get("weight",3)))*int(outcome.quantity))
	for bonus: Dictionary in recipe.get("bonus_outputs",[]):
		if ownership_key(bonus).is_empty(): return denied("추가 지급 재화의 정확한 보유 키가 필요합니다")
		var bonus_item: Dictionary=items.get(str(bonus.item),{})
		if not catalog_identity_matches(bonus_item,str(bonus.source_id),int(bonus.bless_code)) or record(str(bonus.source_id),int(bonus.bless_code)).get("name","")!=bonus.item: return denied("추가 지급(%s)의 정확한 아이템 ID 연결이 필요합니다" % str(bonus.label))
		if _stack_has_owned_entities(bonus,physical,ownership_key(bonus)):
			var native_stacks: Script=load("res://scripts/loot/current523_native_stack.gd")
			if not _can_add_period_result(bonus,bonus_item,inventory,physical,context) and not native_stacks.call("can_supply",bonus_item,inventory,physical):return denied("추가 지급 아이템의 기존 개체 소유자 확인 필요 · 재료 보존")
		output_weight+=_weight_each(exact,ownership_key(bonus),int(bonus_item.get("weight",3)))*int(bonus.quantity)*count
	net_weight += output_weight
	if net_weight < 0 or net_weight > capacity*scale:
		return _unavailable_material("제작 결과를 보관할 무게가 부족합니다")
	qualification.merge({"ok": true, "result_name": str(output.item), "result_quantity": produced, "cost": cost,
		"materials": costs, "material_provenance":provenance, "material_rows":material_rows, "consumed_ids": selections, "new_weight": net_weight if exact == null else exact.carried_weight.points(net_weight)},true)
	var quest_problem: String=QUEST_MATERIALS.quote_problem(qualification,context)
	if not quest_problem.is_empty():return denied(quest_problem)
	if not native_review.is_empty():qualification["auto_native_material_review"]=native_review
	return qualification

## One unit of a bag key: the bag's own weight, or whole points without a World.
static func _weight_each(exact: Object, key: String, points: int) -> int:
	return maxi(0,points) if exact == null else exact.carried_weight.unit(key,exact.item_weight_index)

func execute(recipe_id: String, count: int, inventory: Dictionary, gold: int, items: Dictionary, physical: Dictionary, equipped: Dictionary, current_weight: int, capacity: int, next_id: int, locks: Dictionary = {}, choices: Dictionary = {}, roll: int = -1, context: Dictionary = {}) -> Dictionary:
	var approval: Dictionary = quote(recipe_id, count, inventory, gold, items, physical, equipped, current_weight, capacity, locks, choices,context)
	if not bool(approval.get("ok", false)):
		return approval
	var output: Dictionary = recipes[recipe_id].result
	if recipes[recipe_id].has("outcomes"):
		if roll<0 or roll>=1000000: return denied("확률 제작의 유효한 추첨이 필요합니다")
		var threshold: int=0
		for outcome: Dictionary in recipes[recipe_id].outcomes:
			threshold+=int(outcome.probability)
			if roll<threshold:
				output=outcome
				break
		approval.result_name=output.item
		approval.result_quantity=int(output.quantity)
		approval["outcome_label"]=str(output.label)
	var consume_materials: bool=true
	if output.get("twilight_missing_failure",false):
		var policy: Variant=recipes[recipe_id].get("missing_failure_policy")
		if not policy is Dictionary or not policy.get("consume_materials_on_failure") is bool or not policy.get("consume_fee_on_failure") is bool:return denied("누락 실패의 TWILIGHT 소비 정책 확인 필요")
		consume_materials=policy.consume_materials_on_failure
		# Gold used as an ItemCraftInput is material, while recipe.adena is
		# the fee. Independent failure toggles must preserve that distinction.
		var fee: int=int(recipes[recipe_id].adena)*count
		var wallet_materials: int=int(approval.cost)-fee
		approval.cost=(wallet_materials if consume_materials else 0)+(fee if policy.consume_fee_on_failure else 0)
		if not consume_materials:
			approval["quoted_materials"]=approval.materials.duplicate(true)
			approval.materials={}
			approval.consumed_ids=[]
	var staged_inventory: Dictionary = inventory.duplicate(true)
	var staged_physical: Dictionary = staged_instances(physical)
	for item_name: String in (approval.materials if consume_materials else {}):
		staged_inventory[item_name] = int(staged_inventory.get(item_name, 0)) - int(approval.materials[item_name])
		if int(staged_inventory[item_name]) == 0:
			staged_inventory.erase(item_name)
	for id: String in (approval.consumed_ids if consume_materials else []):
		staged_physical.erase(id)
	for key: String in (approval.materials if consume_materials else {}):
		var proof: Dictionary=approval.material_provenance.get(key,{})
		if not proof.get("awakening_supply",false):continue
		# The plain remainder (a crafted count) is spent first; the rest
		# comes from the supply entities.
		var from_entities: int=int(approval.materials[key])-mini(int(approval.materials[key]),int(proof.get("plain",0)))
		if from_entities>0 and not _debit_awakening(context.get("awakening_world"),staged_physical,key,int(proof.source_id),from_entities):return denied("각성서 공급 개체 차감 확인 필요 · 재료 보존")
	var output_record: Dictionary = record(str(output.source_id),1 if output.physical else int(output.bless_code))
	var output_name: String = str(output.item)
	var wallet_reward: int = int(approval.result_quantity) if bool(output.get("wallet_currency",false)) and str(output.source_id)=="26" else 0
	var output_key: String=ownership_key(output)
	var produced: int=int(approval.result_quantity)
	if str(output.get("label",""))=="실패" and not bool(output.physical):
		# A source failure return of a consumed material keeps the exact issued
		# key and its restriction/provenance record; it is not a new native grant.
		for key: String in approval.materials:
			var proof: Dictionary=approval.material_provenance.get(key,{})
			if not proof.get("expedition",false) or proof.get("source_id")!=str(output.source_id) or proof.get("bless_code")!=int(output.bless_code) or proof.get("level")!=int(output.level):continue
			var returned: int=mini(produced,int(approval.materials[key]))
			staged_inventory[key]=int(staged_inventory.get(key,0))+returned
			produced-=returned
			if produced==0:break
	if wallet_reward==0 and not output.get("empty_result",false) and produced>0: staged_inventory[output_key] = int(staged_inventory.get(output_key, 0)) + produced
	var bonus_outputs: Array=[]
	for bonus: Dictionary in recipes[recipe_id].get("bonus_outputs",[]):
		if bonus.get("outcome_conditional",false) and int(output.get("clan_bonus_row_id",-1))!=int(bonus.source_row_id): continue
		var granted: Dictionary=bonus.duplicate(true); granted.quantity=int(bonus.quantity)*count
		staged_inventory[ownership_key(bonus)]=int(staged_inventory.get(ownership_key(bonus),0))+int(granted.quantity)
		bonus_outputs.append(granted)
	if not bonus_outputs.is_empty(): approval["bonus_outputs"]=bonus_outputs
	var counter: int = maxi(1, next_id)
	if bool(output.physical):
		for _i: int in range(int(approval.result_quantity)):
			var refund_id: String=""
			if str(output.get("label",""))=="실패" and bool(recipes[recipe_id].get("preserve_refund_instance",false)):
				for id: String in approval.consumed_ids:
					if not staged_physical.has(id) and identity(physical[id])==str(output.source_id) and int(physical[id].level)==int(output.level) and bless_code(physical[id])==int(output.bless_code):
						refund_id=id
						break
			if not refund_id.is_empty():
				staged_physical[refund_id]=physical[refund_id].duplicate(true)
				continue
			while staged_physical.has(str(counter)):
				counter += 1
			var pinned: Dictionary = output_record.duplicate(true)
			pinned["bless_state"] = "blessed" if int(output.bless_code) == 2 else "normal"
			if pinned.get("source_m_native_item",false): pinned["source_bless_raw"]=int(output.bless_code)
			var seal_options: Dictionary = supported_seal_options(str(output.source_id), int(output.bless_code))
			if not seal_options.is_empty():
				pinned["enhancement_options"] = seal_options
				pinned["patch523_effect_basis"] = {"sha256":digest, "bless_code":2, "selection":"exact_level_only"}
			pinned=ENHANCEMENT.prepare(self,pinned,int(output.bless_code))
			staged_physical[str(counter)] = {"name": output_name, "level": int(output.level),
				"element": "", "element_level": 0, "sourceId": str(pinned.get("sourceId",output.source_id)),
				"source_snapshot": "patch523", "source_bless_code": int(output.bless_code),
				"bless_state": pinned.bless_state, "record": pinned}
			counter += 1
	# The quote holds the heaviest result; this is the drawn one.
	if context.has("carried_units"):
		var bag: Object = context.awakening_world
		approval["new_weight"] = bag.carried_weight.points(bag.carried_weight.total(staged_inventory,bag.item_weight_index))
	# Return a staged transaction. The actual Main persists this snapshot first.
	approval.merge({"inventory": staged_inventory, "item_instances": staged_physical, "selected_output":output.duplicate(true),
		"gold_after": gold - int(approval.cost) + wallet_reward, "next_instance_id": counter})
	return approval

func supported_seal_options(source_id: String, source_bless: int) -> Dictionary:
	# Exact Blessed2 rows only. Raw0 is never remapped to Normal1 here.
	# Existing host consumers keep their stacking, rounding and caps; source
	# values are selected by exact level and blessing, never cumulatively.
	if source_id not in ["30671", "130551"] or source_bless != 2:
		return {}
	var fields: Dictionary = {
		"MeleeHit":["melee_accuracy","hit",1], "RangeHit":["ranged_accuracy","hit",1],
		"MeleeDamage":["melee_damage","meleeDamage",1], "RangeDamage":["ranged_damage","rangedDamage",1],
		"DamageReduction":["reduction","damage_reduction",1],
		"HPPotionIncreaseStatic":["potion_heal_flat","potionHealFlat",1],
		"HPPotionIncreasePercent":["potion_heal_pct","potionHealPct",10000],
		"ExperienceAdditionPercent":["xp_pct","_unused",10000],
		"EinasadSavingPercent":["ain_saving_pct","blessing_consumption_reduction_pct",10000],
		"PotionConsumeDelayDecreasePercent":["potion_cooldown_pct","potionCooldownPct",10000],
		"SpecialResistance":["stun_resistance","stun_resistance",10000]}
	var base: Dictionary = OPTIONS.annotate(record(source_id))
	var result: Dictionary = {}
	for level_value: int in range(9):
		var exact: Array = effect_evidence(int(source_id), level_value, 2)
		if exact.is_empty():
			continue
		var totals: Dictionary = {}
		for effect: Dictionary in exact:
			var bonus: Dictionary = effect.bonus
			var type_name: String = str(effect.bonus_type.get("Name", ""))
			if not fields.has(type_name): continue
			if type_name == "SpecialResistance":
				if int(bonus.get("BonusApplicationTypeID", -1)) != 2 or int(bonus.get("BonusApplicationTargetID", -1)) != 6: continue
			elif int(bonus.get("BonusApplicationTypeID", -1)) != 0 or int(bonus.get("BonusApplicationTargetID", -1)) != 0: continue
			var definition: Array = fields[type_name]
			if int(bonus.Value) % int(definition[2]) != 0:
				continue
			var key: String = str(definition[0])
			totals[key] = int(totals.get(key, 0)) + int(float(bonus.Value) / float(definition[2]))
		for definition: Array in fields.values():
			var key: String = str(definition[0])
			if totals.has(key):
				# The existing engine adds enchant increments to its catalog +0
				# base, so subtract that actual base once, never lower ranks.
				totals[key] = int(totals[key]) - int(base.get(str(definition[1]), 0))
		if totals.has("xp_pct"): totals.xp_pct = int(totals.xp_pct) - int(round(float(base.get("xp",0.0))*100.0))
		result[str(level_value)] = totals
	return result

func refresh_derived_options(physical: Dictionary) -> bool:
	var source_id: String = identity(physical)
	var current_record: Dictionary=physical.get("record",{})
	var prepared: Dictionary=ENHANCEMENT.prepare(self,current_record,bless_code(physical))
	if prepared!=current_record:
		physical["record"]=prepared
		return true
	if source_id.is_empty() or bless_code(physical) != 2: return false
	var pinned: Dictionary = physical.get("record", {})
	if pinned.get("patch523_effect_basis", {}).get("selection", "") != "exact_level_only": return false
	var current: Variant = pinned.get("enhancement_options", {})
	var complete: Dictionary = supported_seal_options(source_id, 2)
	if not current is Dictionary or current.is_empty() or complete.is_empty(): return false
	# Add newly connected consumers only when every old derived value agrees.
	# Unknown/custom options are never replaced by a catalog refresh.
	for level_key: Variant in current:
		if not current[level_key] is Dictionary or not complete.has(level_key): return false
		for key: Variant in current[level_key]:
			if current[level_key][key] != complete[level_key].get(key): return false
	pinned["enhancement_options"] = complete.duplicate(true)
	pinned["patch523_effect_basis"] = {"sha256":digest,"bless_code":2,"selection":"exact_level_only"}
	return true


func effect_evidence(item_id: int, level: int, raw_bless_code: int) -> Array:
	var result: Array = []
	for row: Dictionary in item_entry(str(item_id)).get("enchant_effects", []):
		if int(row.EnchantLevel) == level and int(row.BlessCode) == raw_bless_code:
			var bonus: Dictionary = bonus_row(str(int(row.BonusID)))
			result.append({"row": row.duplicate(true), "bonus": bonus.duplicate(true),
				"bonus_type": bonus_type(str(int(bonus.get("BonusTypeID", -1)))).duplicate(true)})
	return result

func enhancement_evidence(item_id: int, scroll_id: int, level: int, target_bless: int, scroll_bless: int) -> Dictionary:
	var equip_groups: Array = []
	var scroll_groups: Array = []
	for link: Dictionary in item_entry(str(item_id)).get("item_bonuses", []):
		var bonus: Dictionary = bonus_row(str(int(link.BonusID)))
		if int(bonus.get("BonusTypeID", -1)) == 2032:
			equip_groups.append(int(bonus.Value))
	for link: Dictionary in item_entry(str(scroll_id)).get("item_bonuses", []):
		var bonus: Dictionary = bonus_row(str(int(link.BonusID)))
		var kind: int = int(bonus.get("BonusTypeID", -1))
		if kind == 2022 or (kind == 8352 and int(bonus.get("BonusApplicationTypeID", 0)) == 202 and int(bonus.get("BonusApplicationTargetID", -1)) == scroll_bless):
			scroll_groups.append(int(bonus.Value))
	var equip_probabilities: Array = []
	var matched: Array = []
	for row: Dictionary in data.get("enchantment", {}).get("ItemEnchantEquipGroupMapping", []):
		if int(row.ItemEnchantEquipGroupID) in equip_groups:
			equip_probabilities.append(int(row.ItemEnchantProbabilityGroupID))
	for row: Dictionary in data.get("enchantment", {}).get("ItemEnchantScrollGroupMapping", []):
		var group: int = int(row.ItemEnchantProbabilityGroupID)
		if int(row.ItemEnchantScrollGroupID) in scroll_groups and group in equip_probabilities and group not in matched:
			matched.append(group)
	var result: Dictionary = {"groups": matched, "probabilities": [], "costs": [], "unresolved": ["current_or_result_level_contract", "target_bless_zero_matching", "cost_currency", "zero_consume_amount", "side_effect_amount", "blessed_leap_activation"]}
	for table: String in ["BmItemEnchantProView", "ItemEnchantCostView"]:
		for row: Dictionary in data.get("enchantment", {}).get(table, []):
			# Preserve 0 rows separately; never silently equate 0 with Normal1.
			if int(row.ItemEnchantProbabilityGroupID) in matched and int(row.EnchantLevel) == level and int(row.TargetItemBlessCode) in [0, target_bless]:
				(result["probabilities" if table == "BmItemEnchantProView" else "costs"] as Array).append(row.duplicate(true))
	return result
