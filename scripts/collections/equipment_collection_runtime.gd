extends RefCounted
## Authoritative adapter for the existing World. No demo inventory, sidecar saves,
## fuzzy name matching, PvP conversion, or per-frame collection scans.
const Core = preload("res://scripts/collections/equipment_collection_service.gd")
const Stats = preload("res://scripts/collections/equipment_collection_stats.gd")
const SourceRows = preload("res://scripts/resources/current523_definition_rows.gd")
const NativeFields = preload("res://scripts/loot/current523_native_fields.gd")
const NativeProjection = preload("res://scripts/loot/current523_native_item_projection.gd")
const BUILT_IN_DATA = preload("res://scripts/resources/built_in_startup_data.gd")
const CardRules = preload("res://scripts/cards/native_collection_rules.gd")
const PATH: String = "res://data/collections/equipment_collections.json"
const SAVE_KEY: String = "equipment_collections"
var world
var core = Core.new()
var progress: Dictionary = Core.fresh_state()
var totals: Dictionary = {}
var bonus_record: Dictionary = {}
var extra_save_fields: Dictionary = {}
var save_blocked: bool = false
var problem: String = ""
var _rows: Array = []
var _availability: Dictionary = {}
var _sources: Dictionary = {}
var _exact_names: Dictionary = {}
var _normalized_names: Dictionary = {}
var _native_collection_names: Dictionary = {}
var _native_identity: Dictionary = {}
var _native_identity_loaded: bool = false
var _busy: bool = false
var _disk_hash: String = ""
var _disk_path: String = ""
var _last_payload_hash: String = ""
var _last_payload_revision: int = 0
var _last_payload_snapshot: Dictionary = {}
var _last_payload_snapshot_valid: bool = false
var skipped_identical_saves: int = 0
var skipped_revision_saves: int = 0
var payload_json_builds: int = 0
var save_writes: int = 0
## Only used by regression tests; an invalid Callable uses the real atomic writer.
var test_save_writer: Callable

func configure(host: Node) -> bool:
	world = host
	var model: Variant = BUILT_IN_DATA.read_json(PATH)
	if not model is Dictionary:
		problem = "장비 컬렉션 데이터 파일 누락 또는 손상"
		save_blocked = true
		return false
	var catalog: Array = []
	_sources.clear()
	_exact_names.clear()
	_normalized_names.clear()
	_native_collection_names.clear()
	_native_identity.clear()
	_native_identity_loaded = false
	var required_names: Dictionary = {}
	for collection: Variant in model.get("collections", []):
		if not collection is Dictionary: continue
		for requirement: Variant in collection.get("requirements", []):
			if requirement is Dictionary and requirement.get("name") is String:
				required_names[Core.normalize_name(str(requirement.name))] = true
	# Preserve the existing first catalog entry for legacy IDs, but a duplicate
	# native ID cannot establish a new verified collection-name binding.
	var source_counts: Dictionary = {}
	for raw: Variant in world.catalog_db.get("아이템", []):
		if not raw is Dictionary: continue
		var source: String = str(raw.get("sourceId", ""))
		if not source.is_empty(): source_counts[source] = int(source_counts.get(source, 0)) + 1
	for raw: Variant in world.catalog_db.get("아이템",[]):
		if not raw is Dictionary: continue
		var row: Dictionary = raw
		var source: String = str(row.get("sourceId",""))
		if source.is_empty() or _sources.has(source) or world._enhancement_kind_for_record(row).is_empty(): continue
		# The catalog record itself: World keeps catalog_db for the whole session,
		# and this index only reads a name from it or duplicate()s the record it
		# hands out (icon_record). A deep copy of every enhanceable item held
		# ~24 MB of the item catalog a second time.
		_sources[source] = row
		var name_value: String = str(row.get("name",""))
		var canonical: String = Core.normalize_name(name_value)
		if not _exact_names.has(name_value): _exact_names[name_value] = []
		_exact_names[name_value].append(source)
		if not _normalized_names.has(canonical): _normalized_names[canonical] = []
		_normalized_names[canonical].append(source)
		var binding: Dictionary = {"source_id":source,"name":name_value,"kind":"equipment"}
		var collection_name: String = _native_collection_name(row, required_names, source_counts)
		if not collection_name.is_empty():
			binding["collection_name"] = collection_name
			if collection_name != canonical:
				if not _normalized_names.has(collection_name): _normalized_names[collection_name] = []
				_normalized_names[collection_name].append(source)
		catalog.append(binding)
	if not core.configure(model,catalog,Stats.SUPPORTED):
		problem = core.last_error
		save_blocked = true
		return false
	# The service's own rows: nothing writes to them, and definitions() still
	# hands out a deep copy. A copy here held all 447 collections twice (~6 MB).
	_rows = core.rows_view()
	_availability.clear()
	for row: Dictionary in _rows:
		_availability[str(row.id)] = core.availability(str(row.id))
	_rebuild()
	return true

## Pure identity check: inputs must come from the current verified archive and
## its descriptor row. A suffix alone never makes a saved or catalog item native.
static func verified_native_collection_name(record: Dictionary, identity: Dictionary, raw: Dictionary, display_name: String) -> String:
	var expected_identity: Dictionary = {"kind":"twilight.current523.original-definitions.v1", "source_snapshot":"patch523", "source_sha256":SourceRows.SOURCE_SHA, "source_bytes":SourceRows.SOURCE_BYTES}
	if identity != expected_identity or display_name.is_empty(): return ""
	if not record.get("source_m_native_item") is bool or record.source_m_native_item != true: return ""
	if record.get("source") != "lineagem_patch523" or record.get("source_snapshot") != "patch523" or record.get("source_projection") != "current523_original_typed_game_dto_v1": return ""
	if not NativeProjection.integer(record.get("source_item_class_id")) or int(record.source_item_class_id) <= 0: return ""
	var item_id: int = int(record.source_item_class_id)
	if record.get("sourceId") != "m523:item:" + str(item_id) or record.get("source_definition_archive") != identity: return ""
	if not NativeProjection.integer(raw.get("ID")) or int(raw.ID) != item_id or not raw.get("TestItem") is bool or raw.TestItem != false: return ""
	if not record.get("source_original_item") is Dictionary or record.source_original_item != raw: return ""
	if record.get("source_display_name") != display_name or record.get("name") != display_name + " · 원본#" + str(item_id): return ""
	return Core.normalize_name(display_name)

func _native_collection_name(record: Dictionary, required_names: Dictionary, source_counts: Dictionary) -> String:
	var source: String = str(record.get("sourceId", ""))
	if _native_collection_names.has(source): return str(_native_collection_names[source])
	if int(source_counts.get(source, 0)) != 1 or record.get("source_m_native_item") != true: return ""
	if not NativeProjection.integer(record.get("source_item_class_id")) or int(record.source_item_class_id) <= 0 or not record.get("name") is String: return ""
	var item_id: int = int(record.source_item_class_id)
	var suffix: String = " · 원본#" + str(item_id)
	var name_value: String = str(record.name)
	# This is only a cheap candidate filter, never proof. Expand heavy template
	# fields and source rows only for names the existing guide actually requires.
	if not name_value.ends_with(suffix) or not required_names.has(Core.normalize_name(name_value.trim_suffix(suffix))): return ""
	_native_collection_names[source] = ""
	if not _native_identity_loaded:
		_native_identity = SourceRows.identity()
		_native_identity_loaded = true
	if _native_identity.is_empty(): return ""
	var full: Variant = NativeFields.full(record)
	if not full is Dictionary: return ""
	var raw: Dictionary = SourceRows.row("ItemClass", item_id)
	var display_name: String = NativeProjection.label(raw.get("IdentifiedDescID"))
	if display_name.is_empty(): display_name = NativeProjection.label(raw.get("DescID"))
	var canonical: String = verified_native_collection_name(full, _native_identity, raw, display_name)
	if not required_names.has(canonical): return ""
	_native_collection_names[source] = canonical
	return canonical

func definitions() -> Array:
	return _rows.duplicate(true)

func availability(cid: String) -> Dictionary:
	if not problem.is_empty(): return fail("configuration",problem)
	var resolved: Dictionary = core.resolve(cid)
	return _availability.get(str(resolved.get("id","")),fail("unknown_collection","알 수 없는 컬렉션")).duplicate(true)

func bonus(key: String) -> float:
	return float(totals.get(key,0.0))

func catalog_bonus(key: String) -> int:
	if CATALOG_CODES.has(key):
		var total: float = 0.0
		for code: String in CATALOG_CODES[key]: total += float(totals.get(code,0.0))
		return int(total)
	return Stats.catalog_bonus(totals,key)

func stat_record() -> Dictionary:
	return bonus_record # Read-only by World; never insert into real equipment/catalog.

func _rebuild() -> void:
	# Read first: its first use after a load links legacy records and recounts
	# (_rebuild again), so totals must start from zero after it.
	var book: Variant = world.get("item_book523") if world != null else null
	var original: Dictionary = book.effect_totals() if book != null and book.has_method("effect_totals") else {}
	totals = core.bonuses(progress)
	_merge_item_book(original)
	bonus_record = Stats.record(totals)
	bonus_record.merge(CardRules.stat_record_additions(totals),true)
	if totals.has(BLESSING_SAVING): bonus_record["blessing_consumption_reduction_pct"] = totals[BLESSING_SAVING]
	_share_with_card_readers(original.get("totals", {}))

## World catalog keys the item collections add to, beside the ones of
## equipment_collection_stats. A general "대미지 감소" counts in the monster
## total and in its own key (against AI users too).
const CATALOG_CODES: Dictionary = {"pve_damage_reduction_pct":["pve_damage_reduction:percent","damage_reduction:percent"], "damage_reduction_pct":["damage_reduction:percent"],
	"potionHealFlat":["potion_heal:flat"], "potionHealPct":["potion_heal:percent"], "damage_reduction_ignore":["damage_reduction_ignore:flat"],
	"melee_reduction_ignore":["melee_reduction_ignore:flat"], "ranged_reduction_ignore":["ranged_reduction_ignore:flat"], "magic_reduction_ignore":["magic_reduction_ignore:flat"]}
const BLESSING_SAVING: String = "blessing_consumption:percent"
## Codes World reads from this runtime itself (_pvp_stat, the potion cooldown).
const OWN_CODES: Array[String] = ["pvp_damage_amplification:percent", "potion_cooldown:percent", BLESSING_SAVING]

## Hands every other item collection reward to the card collections' readers
## (hit, reduction, block, recovery ...), which know the same codes. A code
## counted here is left out, so nothing counts twice.
func _share_with_card_readers(rewards: Dictionary) -> void:
	var cards: Variant = world.get("card_collections") if world != null else null
	if cards == null or cards.get("item_book_codes") == null: return
	var shared: Dictionary = {}
	for code: String in rewards:
		if Stats.SUPPORTED.has(code) or OWN_CODES.has(code) or CardRules.NATIVE_RECORD_FIELDS.has(code): continue
		if CATALOG_CODES.values().any(func(codes: Array) -> bool: return codes.has(code)): continue
		shared[code] = rewards[code]
	if shared == cards.item_book_codes: return
	cards.item_book_codes = shared
	world.set("equipment_effects_dirty", true)

## Legacy collections whose linked original collection is complete (world.item_book523).
var suppressed_by_item_book: Dictionary = {}

## The original 523 아이템 컬렉션 effects (world.item_book523.effect_totals):
## a complete legacy collection whose linked original collection is complete
## stops counting here, and the original collections' effects are added, so
## one collection never counts twice.
func _merge_item_book(result: Dictionary) -> void:
	suppressed_by_item_book = {}
	# core.bonuses() counts nothing for an invalid state: nothing to take out.
	var counted: bool = core.validate_state(progress).is_empty()
	for raw: Variant in result.get("suppressed_legacy", {}) if counted else {}:
		var cid: String = str(raw)
		if not core.complete(progress, cid): continue
		suppressed_by_item_book[cid] = true
		for effect: Dictionary in core.resolve(cid).get("effects", []):
			var key: String = Core.effect_code(effect)
			totals[key] = float(totals.get(key, 0.0)) - float(effect.value)
	for key: Variant in result.get("totals", {}):
		totals[str(key)] = float(totals.get(str(key), 0.0)) + float(result.totals[key])

## Recounts after the original 아이템 컬렉션 changed (registration, load, links).
func refresh_item_book_totals() -> void:
	if problem.is_empty(): _rebuild()

func export_state() -> Dictionary:
	var out: Dictionary = progress.duplicate(true)
	out["gear"] = {} # World.item_instances is the only authoritative gear storage.
	return out

func _read_state(data: Dictionary) -> Dictionary:
	if not data.has(SAVE_KEY): return Core.fresh_state()
	var saved: Variant = data[SAVE_KEY]
	return saved if saved is Dictionary else {}

func check_load(data: Dictionary) -> String:
	if not problem.is_empty(): return problem
	var state: Dictionary = _read_state(data)
	var error: String = core.validate_state(state)
	if not error.is_empty(): return error
	if not state.gear.is_empty(): return "독립 데모 인벤토리는 실제 게임 저장으로 가져올 수 없습니다"
	if not state.get("favorites",[]) is Array: return "즐겨찾기 저장 형식 오류"
	var live: Variant = data.get("item_instances",{})
	if not live is Dictionary: return "장비 개체 저장 형식 오류"
	for id: String in state.receipts:
		if live.has(id): return "등록 영수증과 현재 장비 ID가 중복됩니다"
	return ""

func accept_load(data: Dictionary) -> bool:
	var error: String = check_load(data)
	if not error.is_empty():
		save_blocked = true
		world.hud.show_message(error)
		return false
	var path: String = world.save_path()
	if not data.has(SAVE_KEY) and FileAccess.file_exists(path) and not FileAccess.file_exists(path+".pre-equipment-collections"):
		if DirAccess.copy_absolute(path,path+".pre-equipment-collections") != OK:
			save_blocked = true
			world.hud.show_message("컬렉션 저장 이전 백업 실패 · 기존 저장 보존")
			return false
	progress = _read_state(data).duplicate(true)
	var extra: Dictionary = data.duplicate(false)
	for key: String in KNOWN_SAVE_KEYS: extra.erase(key)
	extra_save_fields = extra.duplicate(true)
	save_blocked = false
	_disk_path = path
	_disk_hash = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	_disk_stamp = DISK_STAMP.of(path)
	_last_payload_hash = ""
	_last_payload_snapshot.clear()
	_last_payload_snapshot_valid = false
	_rebuild()
	return true

func next_safe_id() -> int:
	var result: int = 1
	for id: String in progress.receipts:
		if id.is_valid_int() and id.length() <= 18: result = maxi(result,int(id)+1)
	return result

const DISK_STAMP = preload("res://scripts/save/disk_stamp.gd")
## [modified time, length] of the save file right after _disk_hash was taken.
var _disk_stamp: Array = []

## The save file's hash: the recorded one while the file is still exactly as
## this process left it (same stamp), otherwise a fresh SHA-256.
func _current_disk_hash(path: String) -> String:
	return DISK_STAMP.current_hash(path, _disk_stamp if path == _disk_path else [], _disk_hash if path == _disk_path else "")

## _current_disk_hash() for other owners that compare the save file before
## and after a transaction (quest_item_provider238.try_use).
func current_disk_hash(path: String) -> String:
	return _current_disk_hash(path)

## Background save (world._save_game background): the same disk-identity
## checks as write_save, on the main thread before the worker writes.
func precheck_write(path: String) -> Error:
	if save_blocked or not problem.is_empty(): return ERR_UNAVAILABLE
	var current_hash: String = _current_disk_hash(path)
	if _disk_path == path and current_hash != _disk_hash:
		save_blocked = true
		world.hud.append_log("외부 저장 변경 감지 · 다시 불러오기 전 저장 차단")
		return ERR_BUSY
	if _disk_path != path and not current_hash.is_empty(): return ERR_BUSY
	return OK

## Background save finished writing `payload_hash` bytes of `data` to path.
## The published file is hashed here, at publication, so bytes another writer
## put there after the worker finished are caught now (even at equal length).
func commit_written(path: String, _data: Dictionary, payload_hash: String) -> Error:
	var actual_hash: String=FileAccess.get_sha256(path)
	if actual_hash != payload_hash:
		save_blocked=true
		world.hud.append_log("저장 완료 전 외부 변경 감지 · 파일 보존 · 다시 불러오기 전 저장 차단")
		return ERR_BUSY
	_disk_path = path
	_disk_hash = actual_hash
	_disk_stamp = DISK_STAMP.of(path)
	_last_payload_hash = payload_hash if _disk_hash==payload_hash else ""
	# No revision can be reused without a typed snapshot (invalid below).
	# Hashing this entire payload on the main thread served no consumer.
	_last_payload_revision = 0
	# No snapshot copy on the main thread: the next save is written in full.
	_last_payload_snapshot = {}
	_last_payload_snapshot_valid = false
	save_writes += 1
	return OK

## Exact payload SHA after write_save/commit_written checked it on disk.
func verified_payload_sha(path: String) -> String:
	return _last_payload_hash if path==_disk_path else ""

## Only the compact account writer passes owns_payload. Its payload is
## detached from the game and stays read-only after this call.
func write_save(path: String, data: Dictionary, retain_typed_snapshot: bool = true, owns_payload: bool = false) -> Error:
	if save_blocked or not problem.is_empty(): return ERR_UNAVAILABLE
	# This path can acknowledge unchanged bytes or write without the worker's
	# final hash guard. A same-second, same-size replacement must still be refused.
	var current_hash: String = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	if _disk_path == path and current_hash != _disk_hash:
		save_blocked = true
		world.hud.append_log("외부 저장 변경 감지 · 다시 불러오기 전 저장 차단")
		return ERR_BUSY
	if _disk_path != path and not current_hash.is_empty(): return ERR_BUSY
	# Content-derived revision is a fast rejection filter; the typed snapshot
	# comparison remains authoritative, including int/float distinctions. The
	# disk hash is checked first so external edits can never be skipped.
	# A changing timer ledger is not a candidate for whole-payload typed reuse.
	# It still gets the exact disk/byte checks and the same atomic writer.
	var payload_revision: int=hash(data) if retain_typed_snapshot else 0
	if retain_typed_snapshot and _last_payload_snapshot_valid and _disk_path==path and not current_hash.is_empty() and current_hash==_last_payload_hash and payload_revision==_last_payload_revision and _same_save_value(data,_last_payload_snapshot):
		skipped_identical_saves+=1
		skipped_revision_saves+=1
		return OK
	# Compare the exact current save payload only after checking disk identity.
	# A transaction whose bytes are already durable can acknowledge immediately;
	# any changed content still uses the existing flushed atomic writer.
	payload_json_builds+=1
	# Keep the serialised text: the writer below stores these exact bytes, so a
	# changed save is stringified once instead of once for the hash and again to write.
	var payload_json: String=preload("res://scripts/save/save_json.gd").stringify(data)
	var payload_hash: String=payload_json.sha256_text()
	if _disk_path==path and not current_hash.is_empty() and payload_hash==_last_payload_hash and current_hash==payload_hash:
		_last_payload_revision=payload_revision
		_last_payload_snapshot=_retained_payload(data, retain_typed_snapshot, owns_payload)
		_last_payload_snapshot_valid=retain_typed_snapshot
		skipped_identical_saves+=1
		return OK
	var error: Error = OK
	if test_save_writer.is_valid():
		error = test_save_writer.call(path,data.duplicate(true))
	else:
		error = preload("res://scripts/skills/save_file_writer.gd").write_text(path,payload_json)
	if error == OK:
		_disk_path = path
		_disk_hash = FileAccess.get_sha256(path)
		_disk_stamp = DISK_STAMP.of(path)
		_last_payload_hash = payload_hash if _disk_hash==payload_hash else ""
		_last_payload_revision=payload_revision
		_last_payload_snapshot_valid=retain_typed_snapshot and not _last_payload_hash.is_empty()
		_last_payload_snapshot=_retained_payload(data, _last_payload_snapshot_valid, owns_payload)
		save_writes+=1
	return error

func _retained_payload(data: Dictionary, retained: bool, owned: bool) -> Dictionary:
	if not retained: return {}
	return data if owned else data.duplicate(true)

func _same_save_value(left: Variant, right: Variant) -> bool:
	if typeof(left)!=typeof(right):return false
	if left is Dictionary:
		if left.size()!=right.size():return false
		for key: Variant in left:
			if not right.has(key) or not _same_save_value(left[key],right[key]):return false
		return true
	if left is Array:
		if left.size()!=right.size():return false
		for index: int in range(left.size()):
			if not _same_save_value(left[index],right[index]):return false
		return true
	return left==right

func _source_for(physical: Dictionary) -> String:
	var name_value: String = str(physical.get("name",""))
	var pinned: Variant = physical.get("record",{})
	if not pinned is Dictionary: return ""
	var direct: String = str(physical.get("sourceId",""))
	var record_id: String = str(pinned.get("sourceId",""))
	if not direct.is_empty() and not record_id.is_empty() and direct != record_id: return ""
	var source: String = direct if not direct.is_empty() else record_id
	if not source.is_empty():
		if not _sources.has(source): return ""
		if Core.normalize_name(name_value) != Core.normalize_name(str(_sources[source].name)): return ""
		if not str(pinned.get("name",name_value)).is_empty() and Core.normalize_name(str(pinned.get("name",name_value))) != Core.normalize_name(name_value): return ""
		return source
	# A name-only legacy item must match exactly ONE original catalog name.
	# Never pick the first source of a same-name multi-variant item.
	var matches: Array = _exact_names.get(name_value,[])
	return str(matches[0]) if matches.size() == 1 else ""

func snapshot() -> Dictionary:
	var out: Dictionary = export_state()
	for raw_id: Variant in world.item_instances:
		var id: String = str(raw_id)
		var raw: Variant = world.item_instances[raw_id]
		if not raw is Dictionary: continue
		var physical: Dictionary = raw
		var name_value: String = str(physical.get("name",""))
		if int(world.inventory.get(name_value,0)) < 1 or not Core._integer(physical.get("level",0)): continue
		out.gear[id] = {"instance_id":id,"name":name_value,"source_id":_source_for(physical),
			"enchant":physical.get("level",0),"quantity":1,
			"equipped":bool(world._is_instance_equipped(id)),
			"locked":bool(world._item_locked(name_value,id)) or bool(world._item_locked(name_value)) or bool(physical.get("locked",false))}
	return out

func candidates(cid: String, sid: String) -> Array:
	return core.candidates(snapshot(),cid,sid)

func completed(cid: String) -> bool:
	return core.complete(progress,cid)

func slot_count(cid: String, sid: String) -> int:
	return progress.progress.get(cid,{}).get(sid,[]).size()

func icon_record(name_value: String) -> Dictionary:
	var exact: Array = _exact_names.get(name_value,[])
	var matches: Array = exact if not exact.is_empty() else _normalized_names.get(name_value,[])
	return _sources.get(str(matches[0]),{}).duplicate(true) if not matches.is_empty() else {}

func request_for(cid: String, sid: String, ids: Array) -> Dictionary:
	return {"collection_id":cid,"slot_id":sid,"instance_ids":ids.duplicate(),
		"expected_revision":int(progress.revision),"request_id":Crypto.new().generate_random_bytes(16).hex_encode()}

func register(request: Dictionary) -> Dictionary:
	if _busy: return fail("busy","이전 등록 처리 중")
	if save_blocked: return fail("save_blocked","저장 보호 중 · 정상 저장을 다시 불러오세요")
	_busy = true
	var snapshot_value: Dictionary = snapshot()
	var result: Dictionary = core.prepare_registration(snapshot_value,request)
	if not bool(result.get("ok",false)) or bool(result.get("already_applied",false)):
		_busy = false
		return result
	var next_inventory: Dictionary = world.inventory.duplicate(true)
	var next_instances: Dictionary = world.item_instances.duplicate(true)
	var requested_counts: Dictionary = {}
	for raw_id: Variant in request.instance_ids:
		var id: String = str(raw_id)
		var name_value: String = str(next_instances[id].name)
		requested_counts[name_value] = int(requested_counts.get(name_value,0))+1
	for name_value: String in requested_counts:
		var live_count: int = 0
		for item: Variant in world.item_instances.values():
			if item is Dictionary and str(item.get("name","")) == name_value: live_count += 1
		if live_count != int(world.inventory.get(name_value,0)):
			_busy = false
			return fail("inventory_mismatch","인벤토리 수량과 개별 장비가 일치하지 않습니다")
	for raw_id: Variant in request.instance_ids:
		var id: String = str(raw_id)
		var name_value: String = str(next_instances[id].name)
		next_instances.erase(id)
		next_inventory[name_value] = int(next_inventory[name_value])-1
		if int(next_inventory[name_value]) == 0: next_inventory.erase(name_value)
	var next: Dictionary = result.state.duplicate(true)
	next.gear = {}
	var override: Dictionary = {"inventory":next_inventory,"item_instances":next_instances,SAVE_KEY:next}
	var error: Error = world._save_game(true,override)
	if error != OK:
		_busy = false
		return fail("save_failed","저장 실패 · 장비와 진행도는 변경하지 않았습니다")
	# Only the durable, atomically committed complete snapshot becomes live.
	world.inventory = next_inventory
	world.item_instances = next_instances
	progress = next
	_rebuild()
	_busy = false
	world._update_hud("equipment_collection_runtime.register")
	world.hud.append_log("장비 컬렉션 등록 · "+str(core.resolve(str(request.collection_id)).name))
	result.erase("state")
	return result

func set_favorite(cid: String, enabled: bool) -> bool:
	if save_blocked or core.resolve(cid).is_empty() or _busy: return false
	var next: Dictionary = export_state()
	if enabled and not next.favorites.has(cid): next.favorites.append(cid)
	if not enabled: next.favorites.erase(cid)
	next.revision = int(next.revision)+1
	if world._save_game(true,{SAVE_KEY:next}) != OK: return false
	progress = next
	return true

func summary() -> Dictionary:
	var available_count: int = 0
	var completed_count: int = 0
	var reasons: Dictionary = {}
	for row: Dictionary in _rows:
		var ready: Dictionary = availability(str(row.id))
		if bool(ready.get("ok",false)): available_count += 1
		else:
			var code: String = str(ready.get("code","unknown"))
			reasons[code] = int(reasons.get(code,0))+1
		if completed(str(row.id)): completed_count += 1
	return {"total":_rows.size(),"available":available_count,"completed":completed_count,"blocked":_rows.size()-available_count,"reasons":reasons}

static func fail(code: String, message: String) -> Dictionary:
	return {"ok":false,"code":code,"message":message}

# Generated from the current World save dictionary; CI asserts exact parity.
const KNOWN_SAVE_KEYS: Array = ["equipment_sets523", "death_recovery523", "map_id", "map_layout_revision", "position", "level", "experience", "exp_need", "experience_progression_version", "hp", "max_hp", "mp", "max_mp", "hp_recovery_elapsed", "mp_recovery_elapsed", "attack", "defense", "str", "dex", "con", "int", "wis", "cha", "stat_points", "gold", "inventory", "ground_drops", "warehouse", "crafting_log", "monster_world", "original_monster_world", "original_position", "class_index", "job_class", "quickslots", "ui_preferences", "self_mode_enabled", "active_skill_buffs", "skill_cooldowns", "skill_global_cooldown", "original_skill_state", "original_combat_state", "active_item_buffs", "item_use_cooldowns", "consumable_state", "ainhasad_state", "equipped_catalog", "card_draw_fusion", "card_option_awakening", "equipped_items", "enhancement_levels", "item_instances", "next_item_instance_id", "native_png_plan_sha256", "native_png_review_sha256", "equipment_collections", "growth"]
