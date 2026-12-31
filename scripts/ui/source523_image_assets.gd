extends RefCounted
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
## Explicit, read-only image selection. Separate from actor/card pack settings.
const PACK = preload("res://scripts/resources/source523_image_pack.gd")
const ORIGINAL_UI_ICONS = preload("res://scripts/ui/source523_original_ui_icons.gd")
const MONSTERBOOK_ITEMS = preload("res://scripts/monsterbook/monsterbook523_items.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const ORIGINAL_UI_SELECTION_SCHEMA = "source523-original-ui-icon-selection-v1"
const ORIGINAL_UI_SELECTION_MAX_BYTES: int = 2 * 1024 * 1024
static var _pack: RefCounted
static var _selected: bool = false
static var _selection_checked: bool = false
static var _error: String = ""
static var _original_ui_selection_checked: bool = false
static var _original_ui_selected: bool = false
static var _original_ui_selection_error: String = ""
static var _original_ui_selection_registered: bool = false
static var _original_ui_selection_pin: String = ""
static var _original_ui_estimate_missing_repeat: bool = false
static var _original_ui_selection_bindings: Dictionary = {}
static var _original_ui_revision: int = 0

static func configure(root: String, manifest_sha256: String) -> Dictionary:
	_selection_checked = true
	_selected = true
	var result: Dictionary = PACK.open(root,manifest_sha256)
	if not bool(result.get("ok",false)):
		_error = str(result.get("status",result.get("error","source523_image_pack_unavailable")))
		result["previous_pack_preserved"] = _pack != null
		return result
	_pack = result.pack
	_error = ""
	return result

static func clear_selection() -> void:
	_pack = null
	_selected = false
	_selection_checked = true
	_error = ""

static func configure_original_ui(document: Dictionary, root: String, manifest_sha256: String) -> Dictionary:
	# The UI owner supplies the original scene closure and explicit clip/loop
	# bindings. Image selection alone does not authorize inferred playback.
	var scenes: Variant = document.get("source_icon_scenes")
	if not scenes is Dictionary or scenes.get("schema") != "patch523-original-ui-icon-scenes-v1" or not scenes.get("icons") is Dictionary:
		return {"ok":false,"error":"source_scene_bindings_required"}
	var result: Dictionary = ORIGINAL_UI_ICONS.open_pack(root,manifest_sha256)
	if bool(result.get("ok",false)):
		ORIGINAL_UI_ICONS.configure(document)
		_original_ui_manual_override(document,true)
	return result

static func register_original_ui(document: Dictionary, root: String, manifest_sha256: String) -> Dictionary:
	# Explicit registration can retain multiple independently pinned original
	# subsets. Each icon still selects only the manifest named by its caller.
	var contract: Dictionary = ORIGINAL_UI_ICONS.registration_contract(document)
	if not contract.get("ok",false): return contract
	var opened: Dictionary = ORIGINAL_UI_ICONS.open_pack(root,manifest_sha256)
	if not opened.get("ok",false): return opened
	var registered: Dictionary = ORIGINAL_UI_ICONS.register(document)
	if not registered.get("ok",false): return registered
	_original_ui_manual_override(document,false)
	return opened # pack/registration readiness is not rendered/gameplay use

static func _original_ui_manual_override(document: Dictionary, replace: bool) -> void:
	# Manual calls remain explicit. They never inherit a file selection's
	# estimated host policy merely because another subset was registered.
	if replace:
		_original_ui_selection_bindings.clear()
	else:
		for icon: Variant in document.get("source_icon_scenes",{}).get("icons",{}):
			_original_ui_selection_bindings.erase(icon)
	_original_ui_selection_error = ""
	_original_ui_revision += 1
	if _original_ui_selection_bindings.is_empty():
		_original_ui_selection_registered = false
		_original_ui_selected = false
		_original_ui_selection_pin = ""
		_original_ui_estimate_missing_repeat = false

static func _original_ui_unavailable(reason: String, details: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {"ok":false,"status":"unavailable","error":reason,"inspection_only":false}
	if not details.is_empty(): result["details"] = details.duplicate(true)
	return result

static func _original_ui_selection_failure(reason: String, details: Dictionary = {}) -> Dictionary:
	_original_ui_selection_checked = true
	_original_ui_selected = true
	_original_ui_selection_error = reason
	var result: Dictionary = _original_ui_unavailable(reason,details)
	result["previous_selection_preserved"] = true
	return result

static func _original_ui_sha256(value: Variant) -> bool:
	if not value is String or value.length() != 64: return false
	for offset: int in range(value.length()):
		if not "0123456789abcdef".contains(value.substr(offset,1)): return false
	return true

static func original_ui_selection(arguments: PackedStringArray, environment_path: String = "", environment_sha256: String = "") -> Dictionary:
	var requested_path: String = ""
	var requested_pin: String = ""
	var cli_selected: bool = false
	var seen: Dictionary = {}
	for argument: String in arguments:
		var key: String = "path" if argument.begins_with("--source523-ui-icons=") else "sha256" if argument.begins_with("--source523-ui-icons-sha256=") else ""
		if key.is_empty(): continue
		cli_selected = true
		var value: String = argument.substr(argument.find("=")+1)
		if seen.has(key) and seen[key] != value:
			return {"selected":true,"error":"conflicting_source523_ui_icon_selection"}
		seen[key] = value
		if key == "path": requested_path = value
		else: requested_pin = value
	var environment_selected: bool = not environment_path.is_empty() or not environment_sha256.is_empty()
	if cli_selected and (requested_path.is_empty() or requested_pin.is_empty()):
		return {"selected":true,"error":"incomplete_source523_ui_icon_selection"}
	if environment_selected and (environment_path.is_empty() or environment_sha256.is_empty()):
		return {"selected":true,"error":"incomplete_source523_ui_icon_selection"}
	if cli_selected and environment_selected and (requested_path != environment_path or requested_pin != environment_sha256):
		return {"selected":true,"error":"conflicting_source523_ui_icon_selection"}
	if not cli_selected and not environment_selected: return {"selected":false}
	if not cli_selected:
		requested_path = environment_path
		requested_pin = environment_sha256
	return {"selected":true,"path":requested_path,"sha256":requested_pin}

static func configure_original_ui_selection(path: String, pin: String) -> Dictionary:
	_original_ui_selection_checked = true
	_original_ui_selected = true
	if path.is_empty() or not _original_ui_sha256(pin):
		return _original_ui_selection_failure("source_scene_selection_pin_required")
	var absolute: String = ProjectSettings.globalize_path(path)
	if not absolute.is_absolute_path():
		return _original_ui_selection_failure("source_scene_selection_path_required")
	var file := FileAccess.open(absolute,FileAccess.READ)
	if file == null:
		return _original_ui_selection_failure("source_scene_selection_file_unavailable")
	var byte_count: int = file.get_length()
	if byte_count <= 0 or byte_count > ORIGINAL_UI_SELECTION_MAX_BYTES:
		file.close()
		return _original_ui_selection_failure("source_scene_selection_size_invalid")
	var bytes: PackedByteArray = file.get_buffer(byte_count)
	var unchanged_length: bool = file.get_length() == byte_count
	file.close()
	if bytes.size() != byte_count or not unchanged_length:
		return _original_ui_selection_failure("source_scene_selection_bytes_changed")
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK:
		return _original_ui_selection_failure("source_scene_selection_hash_unavailable")
	hash.update(bytes)
	if hash.finish().hex_encode() != pin:
		return _original_ui_selection_failure("source_scene_selection_sha_mismatch")
	var text: String = bytes.get_string_from_utf8()
	if text.to_utf8_buffer() != bytes:
		return _original_ui_selection_failure("source_scene_selection_utf8_invalid")
	var selection_document: Variant = JSON.parse_string(text.trim_prefix(String.chr(0xfeff)))
	if not selection_document is Dictionary or selection_document.get("schema") != ORIGINAL_UI_SELECTION_SCHEMA:
		return _original_ui_selection_failure("source_scene_selection_schema_invalid")
	var estimate: Variant = selection_document.get("estimate_missing_repeat",false)
	if not estimate is bool:
		return _original_ui_selection_failure("source_scene_selection_estimate_policy_invalid")
	var requests: Variant = selection_document.get("packs")
	var document: Variant = selection_document.get("document")
	if not requests is Array or requests.is_empty() or not document is Dictionary:
		return _original_ui_selection_failure("source_scene_selection_inputs_required")
	var contract: Dictionary = ORIGINAL_UI_ICONS.registration_contract(document)
	if not contract.get("ok",false):
		return _original_ui_selection_failure(str(contract.get("error","source_scene_bindings_unavailable")),contract)
	var icons: Variant = document.get("source_icon_scenes",{}).get("icons")
	if not icons is Dictionary or icons.is_empty():
		return _original_ui_selection_failure("source_scene_bindings_unavailable")
	var prepared: Array = []
	var prepared_pins: Dictionary = {}
	for request: Variant in requests:
		if not request is Dictionary or not request.get("root") is String or request.root.is_empty() or not _original_ui_sha256(request.get("manifest_sha256")):
			return _original_ui_selection_failure("source_scene_pack_selection_invalid")
		var manifest_pin: String = request.manifest_sha256
		if prepared_pins.has(manifest_pin):
			return _original_ui_selection_failure("duplicate_source_scene_pack_selection")
		var pack_root: String = request.root
		# A relative root is an explicit path relative to this config file,
		# never a directory search or a guessed original-resource location.
		if pack_root.begins_with("res://") or pack_root.begins_with("user://"):
			pack_root = ProjectSettings.globalize_path(pack_root)
		elif not pack_root.is_absolute_path():
			pack_root = absolute.get_base_dir().path_join(pack_root)
		pack_root = pack_root.simplify_path()
		var candidate: Dictionary = ORIGINAL_UI_ICONS.prepare_pack(pack_root,manifest_pin)
		if not candidate.get("ok",false):
			return _original_ui_selection_failure(str(candidate.get("error","source_scene_pack_unavailable")),candidate)
		prepared.append(candidate)
		prepared_pins[manifest_pin] = true
	for icon: Variant in icons:
		var spec: Variant = icons[icon]
		if not spec is Dictionary or not prepared_pins.has(spec.get("reviewed_current523_manifest_sha256")):
			return _original_ui_selection_failure("source_scene_binding_pack_selection_missing")
	var committed: Dictionary = ORIGINAL_UI_ICONS.commit_selection(prepared,document)
	if not committed.get("ok",false):
		return _original_ui_selection_failure(str(committed.get("error","source_scene_selection_unavailable")),committed)
	_original_ui_selection_error = ""
	_original_ui_selection_registered = true
	_original_ui_selection_pin = pin
	_original_ui_estimate_missing_repeat = estimate
	_original_ui_selection_bindings = icons.duplicate(true)
	_original_ui_revision += 1
	return {"ok":true,"status":"source_scene_selection_registered","manifest_sha256":pin,
		"pack_count":prepared.size(),"icon_count":icons.size(),"estimate_missing_repeat":estimate,"rendered":false}

static func _ensure_original_ui_selection() -> void:
	if _original_ui_selection_checked: return
	_original_ui_selection_checked = true
	var request: Dictionary = original_ui_selection(OS.get_cmdline_user_args(),OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS"),OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS_SHA256"))
	if not request.get("selected",false): return # keep explicit manual registration
	_original_ui_selected = true
	if request.has("error"):
		_original_ui_selection_error = str(request.error)
		return
	# Once a session, at the first moving icon (bag, quick slot or skill).
	var started: int = FRAME_HITCH.now()
	configure_original_ui_selection(str(request.path),str(request.sha256))
	FRAME_HITCH.detail("ui.icon_scenes_open", started)

static func original_ui_selection_status() -> Dictionary:
	# Status does not open a selection file. Original CSB requests are the
	# only automatic entry point for the lazy private metadata read.
	return {"selected":_original_ui_selected,"selection_checked":_original_ui_selection_checked,
		"registered":_original_ui_selection_registered,"error":_original_ui_selection_error,
		"manifest_sha256":_original_ui_selection_pin,"estimate_missing_repeat":_original_ui_estimate_missing_repeat,
		"registered_pack_count":ORIGINAL_UI_ICONS.packs_by_manifest.size(),
		"registered_icon_count":ORIGINAL_UI_ICONS.bindings.size(),"rendered":false}

static func original_ui_revision() -> int:
	return _original_ui_revision

static func bind_native_original_icon_scenes(hud: Node) -> Dictionary:
	# UI267 owns native nodes, staging, reuse and disposal. Register only this
	# image owner's provider; no native renderer or secondary host is installed.
	if not is_instance_valid(hud) or not hud.has_method("bind_original_icon_scene_provider"):
		return _original_ui_unavailable("source_native_icon_scene_consumer_not_installed")
	var provider: Callable = native_original_icon_scene
	var result: Variant = hud.call("bind_original_icon_scene_provider",provider)
	return result if result is Dictionary else _original_ui_unavailable("source_native_icon_scene_consumer_contract_required")

static func native_original_icon_scene(info: Dictionary, context: Dictionary) -> Dictionary:
	if info.get("route") != "source523_images" or info.get("source_snapshot") != "patch523" or info.get("reason") != "unsupported_csb":
		return _original_ui_unavailable("source_scene_identity_mismatch")
	_ensure_original_ui_selection()
	if not _original_ui_selection_error.is_empty():
		return _original_ui_unavailable(_original_ui_selection_error)
	# The native Sprite contract has no host single-pass policy. Its exact
	# source registration/playback declarations come from the per-icon binding.
	return ORIGINAL_UI_ICONS.native_scene_descriptor(info,context)

static func attach_original_icon(view: TextureRect, info: Dictionary, bindings: Dictionary = {}, context: Dictionary = {}) -> Dictionary:
	if info.get("route") != "source523_images" or info.get("source_snapshot") != "patch523" or info.get("reason") != "unsupported_csb":
		return _original_ui_unavailable("source_scene_identity_mismatch")
	_ensure_original_ui_selection()
	if not _original_ui_selection_error.is_empty():
		ORIGINAL_UI_ICONS.detach(view)
		return _original_ui_unavailable(_original_ui_selection_error)
	var caller_context: Dictionary = context.duplicate(true)
	var provenance: Variant = info.get("provenance")
	if provenance is Dictionary and PACK._integer(provenance.get("icon_id")):
		var icon_key: String = str(int(provenance.icon_id))
		if _original_ui_selection_bindings.has(icon_key):
			caller_context["allow_estimated_single_pass"] = _original_ui_estimate_missing_repeat
	return ORIGINAL_UI_ICONS.attach(view,info,bindings,caller_context)

static func selection(arguments: PackedStringArray, environment_root: String = "", environment_sha256: String = "") -> Dictionary:
	var root: String = ""
	var sha256: String = ""
	var explicit: bool = false
	var seen: Dictionary = {}
	for argument: String in arguments:
		var key: String = "root" if argument.begins_with("--source523-images=") else "sha256" if argument.begins_with("--source523-images-sha256=") else ""
		if key.is_empty(): continue
		explicit = true
		var value: String = argument.substr(argument.find("=")+1)
		if seen.has(key) and seen[key] != value:
			return {"selected":true,"error":"conflicting_source523_image_selection"}
		seen[key] = value
		if key == "root": root = value
		else: sha256 = value
	if not explicit:
		root = environment_root
		sha256 = environment_sha256
		explicit = not root.is_empty() or not sha256.is_empty()
	if not explicit: return {"selected":false}
	if root.is_empty() or sha256.is_empty(): return {"selected":true,"error":"incomplete_source523_image_selection"}
	return {"selected":true,"root":root,"sha256":sha256}

static func _ensure_selection() -> void:
	if _selection_checked: return
	_selection_checked = true
	var request: Dictionary = selection(OS.get_cmdline_user_args(),OS.get_environment("TWILIGHT_SOURCE523_IMAGES"),OS.get_environment("TWILIGHT_SOURCE523_IMAGES_SHA256"))
	_selected = bool(request.selected)
	if not _selected: return
	if request.has("error"):
		_error = str(request.error)
		return
	configure(str(request.root),str(request.sha256))

static func selected() -> bool:
	_ensure_selection()
	return _selected

static func active() -> RefCounted:
	_ensure_selection()
	return _pack

static func selection_status() -> Dictionary:
	_ensure_selection()
	return {"selected":_selected,"ready":_pack != null,"error":_error}

static func _missing(reason: String) -> Dictionary:
	return {"ok":false,"status":reason,"status_type":reason,"error":reason,"texture":null,"provenance":{}}

static func resolve_consumer(table: String, id: int, field: String) -> Dictionary:
	var reader: RefCounted = active()
	if reader == null: return _missing(_error if not _error.is_empty() else "source523_image_pack_not_selected")
	return reader.resolve_consumer(table,id,field)

static func resolve_asset(asset_id: int, expected_type: int = -1, declared_path: String = "") -> Dictionary:
	var reader: RefCounted = active()
	if reader == null: return _missing(_error if not _error.is_empty() else "source523_image_pack_not_selected")
	return reader.resolve_asset(asset_id,expected_type,declared_path)

static func resolve_asset_value(value: Variant, expected_type: int = -1, declared_path: String = "") -> Dictionary:
	if not (value is int or value is float) or not is_finite(float(value)) or float(value) != floor(float(value)) or float(value) < 0:
		return _missing("source_asset_identity_required")
	return resolve_asset(int(value),expected_type,declared_path)

static func resolve_path(declared_path: String, expected_type: int = -1) -> Dictionary:
	var reader: RefCounted = active()
	if reader == null: return _missing(_error if not _error.is_empty() else "source523_image_pack_not_selected")
	return reader.resolve_path(declared_path,expected_type)

static func item_class_id(record: Dictionary) -> int:
	var value: Variant = record.get("source_item_class_id")
	if not (value is int or value is float) or not is_finite(float(value)) or float(value) != floor(float(value)) or float(value) <= 0:
		return -1
	return int(value)

static func recognized_item(record: Dictionary) -> bool:
	return record.get("source_snapshot","") == "patch523" and record.get("source_m_native_item") is bool and record.source_m_native_item and item_class_id(record) > 0

static func _original_reward_item(record: Dictionary) -> bool:
	# Keep each supplier's existing record contract for display only. The full
	# original row must still equal the selected pack's canonical ItemClass row.
	if MONSTERBOOK_ITEMS.valid_record(str(record.get("name","")),record): return true
	# growth96_source.item_record declares this exact source, ItemClass key and
	# preserved raw row. Neither the record nor its absent snapshot is rewritten.
	if record.get("source") != "lineagem_patch523_growth" or not record.get("source_original") is Dictionary: return false
	var id: Variant = record.get("growth96_item_id")
	if not PACK._integer(id) or int(id) <= 0: return false
	return record.get("sourceId") == "m523:item:" + str(int(id)) and record.source_original.get("ID") == id

static func _original_quest_item(record: Dictionary) -> bool:
	# source_quest523 preserves an original pending-use item without granting
	# native execution. This predicate admits only its existing display shape.
	if record.get("source") != "lineagem_patch523" or record.get("source_snapshot") != "patch523": return false
	if not record.get("source_pending_use") is bool or not record.source_pending_use or not record.get("quest_item") is bool or not record.quest_item: return false
	if not NATIVE_FIELDS.full(record).get("source_original_item") is Dictionary: return false
	var id: Variant = record.get("source_item_class_id")
	if not PACK._integer(id) or int(id) <= 0: return false
	return record.get("sourceId") == "m523:item:" + str(int(id)) and NATIVE_FIELDS.full(record).source_original_item.get("ID") == id

static func _shop_item_class_id(record: Dictionary) -> int:
	# Existing shop installers explicitly declare these fields as ItemClass.ID.
	# Their host record does not become a native gameplay record for an image.
	if record.get("source") == "twilight-shop523-ticket":
		var ticket_id: Variant = record.get("source_item_class_id")
		var extension: Variant = record.get("source_ticket_extension_sha")
		if record.get("source_snapshot") != "patch523" or not PACK._integer(ticket_id) or int(ticket_id) <= 0 or not extension is String or not PACK._sha_valid(extension): return -1
		return int(ticket_id)
	if record.get("source") not in ["twilight-shop523-consumable","twilight-shop523-ammo","twilight-shop523-restoration","twilight-shop523-wisdom","twilight-shop523-book"]: return -1
	var id: Variant = record.get("source523_shop_item_id")
	if not PACK._integer(id) or int(id) <= 0 or not record.get("source523_shop_use_origin") is String or record.source523_shop_use_origin.is_empty(): return -1
	if record.source != "twilight-shop523-consumable" and record.get("source_item_class_id") != id: return -1
	return int(id)

static func _original_symbol_item(record: Dictionary) -> bool:
	# symbol_source523.item_record preserves this exact supplier shape. Its
	# original ItemClass row is required again by describe_item_class_row.
	if record.get("source") != "lineagem_patch523" or record.get("source_snapshot") != "patch523" or record.get("type") != "문양 재료": return false
	var row: Variant = NATIVE_FIELDS.full(record).get("source_original_item")
	var id: Variant = record.get("source_item_class_id")
	if not row is Dictionary or not PACK._integer(id) or int(id) <= 0: return false
	return record.get("sourceId") == "m523:item:" + str(int(id)) and row.get("ID") == id and record.get("source_grade_id") == row.get("GradeID")

static func _original_expedition_item(record: Dictionary) -> bool:
	# local_runtime.install_inventory_definitions preserves this original row
	# and the exact issued ItemClass/bless/enchant key. This is display identity,
	# independent of the receipt, ownership or native-consumer admission.
	if record.get("source") != "lineagem_patch523" or record.get("source_snapshot") != "patch523" or record.get("slot") != "material" or record.get("type") != "탐험 보상": return false
	var row: Variant = record.get("source_item")
	var id: Variant = record.get("source_item_class_id")
	var key: Variant = record.get("expedition_key")
	if not row is Dictionary or not PACK._integer(id) or int(id) <= 0 or row.get("ID") != id or not key is String: return false
	var parts: PackedStringArray = key.split(":")
	if parts.size() != 3: return false
	for part: String in parts:
		if not part.is_valid_int() or str(int(part)) != part or int(part) < 0: return false
	return parts[0] == str(int(id)) and record.get("sourceId") == "m523:expedition:" + key

static func _original_card_skill_material(record: Dictionary) -> bool:
	# The existing skill-awakening book producer preserves its original ItemClass
	# row and m508 item identity. Only complete equality with the selected current
	# pack admits its image; its gameplay snapshot and material state stay intact.
	if record.get("source") != "lineagem_base508" or record.get("source_snapshot") != "base508" or record.get("slot") != "material" or record.get("type") != "재료": return false
	var row: Variant = record.get("source_item")
	var id: Variant = record.get("source_item_class_id")
	if not row is Dictionary or not PACK._integer(id) or int(id) <= 0: return false
	return row.get("ID") == id and record.get("sourceId") == "m508:item:" + str(int(id))

static func _declared_current_item(record: Dictionary) -> bool:
	# Current material consumers can preserve a full original row without a
	# native execution flag. Admit only the explicit ItemClass namespace here;
	# describe_item_class_row still requires complete current canonical equality.
	if record.get("source") != "lineagem_patch523" or record.get("source_snapshot") != "patch523": return false
	var row: Variant = NATIVE_FIELDS.full(record).get("source_original_item")
	var id: Variant = record.get("source_item_class_id")
	if not row is Dictionary or not PACK._integer(id) or int(id) <= 0: return false
	return row.get("ID") == id and record.get("sourceId") == "m523:item:" + str(int(id))

static func handles_item(record: Dictionary, ground: bool = false, fallback_name: String = "") -> bool:
	if ground or not selected(): return false
	# Only a name-only caller can introduce the fallback identity. An explicit
	# record must not accidentally claim another item's IconID.
	var item_name := fallback_name if record.is_empty() else ""
	return declares_item(record, item_name) or IDENTITY.item_class_id(record, item_name) > 0 or _exact_icon_identity(record, item_name)

## An exact icon identity (the entry's own original item). TWILIGHT 근사
## pairings never admit an entry.
static func _exact_icon_identity(record: Dictionary, item_name: String) -> bool:
	var mapped: Dictionary = IDENTITY.icon_identity(record, item_name)
	return not mapped.is_empty() and mapped.get("approximation", false) != true

## The part of handles_item that is the record's own declared original
## identity: a supplier predicate, an original coin wallet, or an explicit
## ItemClass field (source_item_class_id / "m523:item:N" sourceId). It leaves
## out the presentation-only fallbacks added for empty bag slots (#726 exact
## Korean name or inven sourceId, #736 item_icon_identity "exact"/"approx"
## icon map): those choose a picture only and do not make a legacy record an
## original item (legacy_item_migration523.is_legacy).
static func declares_item(record: Dictionary, item_name: String = "") -> bool:
	if not selected(): return false
	if recognized_item(record) or _original_reward_item(record) or _original_quest_item(record) or _original_symbol_item(record) or _original_expedition_item(record) or _original_card_skill_material(record) or _declared_current_item(record) or _shop_item_class_id(record) > 0 or _wallet_item_class_id(record, item_name) > 0: return true
	var value: Variant = record.get("source_item_class_id")
	if PACK._integer(value) and int(value) > 0: return true
	for id_value: Variant in [record.get("sourceId", ""), record.get("source_id", "")]:
		var text: String = str(id_value)
		if text.begins_with("m523:item:") and text.trim_prefix("m523:item:").is_valid_int() and int(text.trim_prefix("m523:item:")) > 0: return true
	return false

## Entries no supplier above declares (legacy name-catalog rows such as
## "각인 장비 상자", held "[원본 보상]" keys, " · 원본#N" keys) still name one
## original ItemClass: its own original icon is shown (presentation only).
static func _identity_fallback(record: Dictionary, fallback_name: String, info: Dictionary) -> Dictionary:
	var id: int = IDENTITY.item_class_id(record, fallback_name)
	if id <= 0:
		var mapped: Dictionary = IDENTITY.icon_identity(record, fallback_name)
		# TWILIGHT 근사 pairings (another item's original icon) are not shown
		# (user rule: original or empty).
		if mapped.is_empty() or mapped.get("approximation", false) == true: return info
		var mapped_image: Dictionary = describe_icon_identity(mapped, IDENTITY.display_name(record, fallback_name))
		# An exact alias carries useful source identity even when its original
		# member is missing. Never replace a stronger supplier or promote an
		# unverified approximation.
		if mapped_image.get("status") != "original_linked" and mapped_image.get("reason") != "unsupported_csb":
			if mapped.get("approximation",false) or info.get("reason") != "source523_item_identity_required": return info
		mapped_image["source_id"] = str(record.get("sourceId", ""))
		mapped_image["source_record_kind"] = "item_icon_identity"
		return mapped_image
	var image: Dictionary = describe_item_class(id, IDENTITY.display_name(record, fallback_name))
	# An animated original icon (CSB scene) is that item's own picture too.
	if image.get("status") != "original_linked" and image.get("reason") != "unsupported_csb" and info.get("reason") != "source523_item_identity_required": return info
	image["source_id"] = str(record.get("sourceId", ""))
	image["source_record_kind"] = "original_item_identity"
	image.provenance["caller_item_identity_field"] = "source523_item_identity"
	return image

static func _item_presentation_info(id: int, title: String, source_id: String = "") -> Dictionary:
	return {"source_id":source_id,"name":title,
		"source_snapshot":"patch523","item_class_id":id,"family":"","path":"",
		"route":"source523_images","status":"original_icon_not_installed","reason":"source523_item_identity_required",
		"texture":null,"provenance":{},"original_bytes_unchanged":false,"actual_game_consumption_observed":false}

## Original coin wallets (patch523_item_inventory.COIN_WALLETS: 명예 코인,
## 변신/마법인형/성물 제작 코인) are name-keyed bag stacks without a physical
## record, so their bag/quickslot row carried no ItemClass identity and drew no
## picture. The wallet's own original ItemClass row (validated by coin_wallet:
## category 122, grade 1, exact untagged name) supplies its original icon.
static func _wallet_item_class_id(record: Dictionary, fallback_name: String) -> int:
	var name: String = str(record.get("name", fallback_name))
	var inventory: Script = load("res://scripts/loot/patch523_item_inventory.gd")
	var wallets: Dictionary = inventory.get("COIN_WALLETS")
	for id: Variant in wallets:
		if str(wallets[id]) == name and str(inventory.call("coin_wallet", int(id))) == name: return int(id)
	return -1

## A held record (bag, store bag, quickslot, detail) always shows its own
## original picture. 523 retired some rows as TestItem while TWILIGHT still
## issues them (cash packages such as 빛나는 무기·갑옷 마법 주문서 상자, the
## arc transform cards, " · 원본#N" keys): their own IconID is read here,
## presentation only. ID lists (rewards, NPC goods, item book) keep the
## exclusion of describe_item_class.
static func describe_item(record: Dictionary, fallback_name: String = "") -> Dictionary:
	return prepare_item(record,fallback_name,null)

static func prepare_item(record: Dictionary, fallback_name: String, pending: Variant) -> Dictionary:
	return _own_icon(_describe_owned_item(record, fallback_name,pending))

## An ItemClass.ID the game really gives (an expedition's loot): the picture
## the item has in the bag, for a TestItem its own.
static func describe_granted_item(id: int, title: String = "") -> Dictionary:
	return _own_icon(describe_item_class(id,title))

static func _own_icon(info: Dictionary) -> Dictionary:
	if info.get("reason") != "source_test_item_excluded" or not PACK._integer(info.get("item_class_id")) or int(info.item_class_id) <= 0: return info
	info["source_test_item_own_icon"] = true
	return _resolve_icon(info)

static func _describe_owned_item(record: Dictionary, fallback_name: String = "", pending: Variant=null) -> Dictionary:
	if recognized_item(record):
		# These records already have the exact inventory consumer namespace.
		# Alternate supplier predicates cannot change the decision and some
		# expand the full on-disk native template just to reject this route.
		var native: Dictionary = _item_presentation_info(item_class_id(record),str(record.get("name",fallback_name)),str(record.get("sourceId","")))
		if record.get("source_test_item",false) == true:
			native.reason = "source_test_item_excluded"
			return native
		var reader: RefCounted = active()
		var identity: Dictionary = reader.source_consumer_row("ItemClass",native.item_class_id) if reader != null else {}
		return _resolve_item_presentation(native,identity,pending)
	var wallet_id: int = _wallet_item_class_id(record, fallback_name)
	if wallet_id > 0:
		var wallet_image: Dictionary = describe_item_class(wallet_id, str(record.get("name", fallback_name)))
		wallet_image["source_id"] = str(record.get("sourceId", ""))
		wallet_image["source_record_kind"] = "original_coin_wallet"
		wallet_image.provenance["caller_item_identity_field"] = "patch523_item_inventory.COIN_WALLETS"
		return wallet_image
	var shop_item_id: int = _shop_item_class_id(record)
	if shop_item_id > 0:
		var shop_image: Dictionary = describe_item_class(shop_item_id,str(record.get("name",fallback_name)))
		shop_image["source_id"] = str(record.get("sourceId",""))
		shop_image["source_record_snapshot"] = str(record.get("source_snapshot",""))
		shop_image["source_record_kind"] = str(record.source)
		shop_image.provenance["caller_item_identity_field"] = "source_item_class_id" if record.source == "twilight-shop523-ticket" else "source523_shop_item_id"
		return shop_image
	var quest_record: bool = _original_quest_item(record)
	var symbol_record: bool = _original_symbol_item(record)
	var expedition_record: bool = _original_expedition_item(record)
	var card_skill_material: bool = _original_card_skill_material(record)
	var declared_item: bool = _declared_current_item(record)
	if _original_reward_item(record) or quest_record or symbol_record or expedition_record or card_skill_material or declared_item:
		var original_row: Dictionary = NATIVE_FIELDS.full(record).source_original_item if quest_record or symbol_record or declared_item else record.source_item if expedition_record or card_skill_material else record.source_original
		var supplied: Dictionary = describe_item_class_row(original_row,str(record.get("name",fallback_name)))
		supplied["source_id"] = str(record.get("sourceId",""))
		supplied["source_record_snapshot"] = str(record.get("source_snapshot",""))
		supplied["source_record_kind"] = "quest_pending_reward" if quest_record else "symbol_material" if symbol_record else "expedition_issued_item" if expedition_record else "card_skill_material" if card_skill_material else "declared_current_item" if declared_item else "monsterbook_source_item" if record.get("monsterbook_source_item",false) == true else "growth96_item"
		if expedition_record: supplied["source_expedition_issued_key"] = record.expedition_key
		return supplied if supplied.get("status") == "original_linked" else _identity_fallback(record,fallback_name,supplied)
	var info: Dictionary = _item_presentation_info(item_class_id(record),str(record.get("name",fallback_name)),str(record.get("sourceId","")))
	return _identity_fallback(record,fallback_name,info)

static func describe_item_class(id: int, title: String = "") -> Dictionary:
	# The caller supplies an explicit ItemClass.ID namespace. This is an image
	# presentation route, never a game record or an ownership/activation grant.
	var info: Dictionary = _item_presentation_info(id,title)
	info["presentation_only"] = true
	info["item_class_namespace"] = "ItemClass.ID"
	if id <= 0:
		info.reason = "zero_sentinel" if id == 0 else "source_item_class_identity_required"
		info["source_status"] = info.reason
		return info
	var reader: RefCounted = active()
	if reader == null:
		info.reason = _error if not _error.is_empty() else "source523_image_pack_not_selected"
		info["source_status"] = info.reason
		return info
	var identity: Dictionary = reader.source_consumer_row("ItemClass",id)
	info.provenance = identity.get("provenance",{}).duplicate(true)
	if not identity.get("ok",false):
		info.reason = str(identity.get("status","missing_consumer_key"))
		info["source_status"] = info.reason
		return info
	var canonical: Variant = identity.get("row")
	if not canonical is Dictionary or canonical.get("ID") != id:
		info.reason = "source_item_class_identity_required"
		info["source_status"] = info.reason
		return info
	if title.is_empty(): info.name = str(canonical.get("Name",""))
	return _resolve_item_presentation(info,identity)

## Original icon of a mapped ItemClass (IDENTITY.icon_identity). The row may
## be a 523 TestItem (retired legacy item): only its own IconID picture is
## read, and only when the icon file is the one the map was built from.
## "twilight_approximation" marks TWILIGHT 근사 pairings (evidence/tooltip only).
static func describe_icon_identity(entry: Dictionary, title: String = "") -> Dictionary:
	var id: int = int(entry.get("item_class_id", -1))
	var info: Dictionary = _item_presentation_info(id,title)
	info["presentation_only"] = true
	info["item_class_namespace"] = "ItemClass.ID"
	info["icon_identity_basis"] = str(entry.get("basis",""))
	info["declared_icon_file"] = str(entry.get("icon_file",""))
	info["twilight_approximation"] = entry.get("approximation",false) == true
	if id <= 0:
		info.reason = "source_item_class_identity_required"
		return info
	if active() == null:
		info.reason = _error if not _error.is_empty() else "source523_image_pack_not_selected"
		info["source_status"] = info.reason
		return info
	var result: Dictionary = resolve_consumer("ItemClass",id,"IconID")
	info.provenance = result.get("provenance",{}).duplicate(true)
	info.provenance["caller_item_identity_field"] = "data/ui/item_icon_identity.json"
	info["source_status"] = str(result.get("status","source523_image_unavailable"))
	info["reason"] = info.source_status
	info["path"] = str(info.provenance.get("path",""))
	# No declared path means admission failed before reaching AssetView,
	# not that the known filename differs.
	if not str(info.path).is_empty() and str(info.path).get_file().to_lower() != str(entry.get("icon_file","")).to_lower():
		info.reason = "item_icon_identity_file_differs"
		info["source_status"] = info.reason
		return info
	if bool(result.get("ok",false)) and result.get("texture") is Texture2D:
		info.status = "original_linked"
		info.texture = result.texture
		info.original_bytes_unchanged = true
	return info

static func describe_item_class_row(source_row: Dictionary, title: String = "") -> Dictionary:
	# Read-only suppliers can present an exact original ItemClass row without
	# manufacturing a native gameplay record or changing its snapshot marker.
	var value: Variant = source_row.get("ID")
	var id: int = int(value) if PACK._integer(value) else -1
	var info: Dictionary = _item_presentation_info(id,title)
	info["presentation_only"] = true
	info["item_class_namespace"] = "ItemClass.ID"
	if id <= 0:
		info.reason = "zero_sentinel" if id == 0 else "source_item_class_identity_required"
		info["source_status"] = info.reason
		return info
	var reader: RefCounted = active()
	var identity: Dictionary = reader.source_consumer_row("ItemClass",id) if reader != null else {}
	info.provenance = identity.get("provenance",{}).duplicate(true)
	if not identity.get("ok",false) or not identity.get("row") is Dictionary:
		info.reason = str(identity.get("status",_error if not _error.is_empty() else "source523_image_pack_not_selected"))
		info["source_status"] = info.reason
		return info
	if identity.row != source_row or info.provenance.get("source_table") != "ItemClass" or info.provenance.get("source_id") != id:
		info.reason = "source_item_class_row_mismatch"
		info["source_status"] = info.reason
		return info
	info.provenance["identity_basis"] = "complete_canonical_source_item_row"
	if title.is_empty(): info.name = str(source_row.get("Name",""))
	return _resolve_item_presentation(info,identity)

static func _reference_source_identity(value: Variant) -> Dictionary:
	# Keep only scalar identity data; callbacks and nested relationship trees
	# never become presentation metadata.
	var identity: Dictionary = {}
	if not value is Dictionary: return identity
	for key: Variant in value:
		if not key is String: continue
		var entry: Variant = value[key]
		if entry is String or entry is bool or entry is int or entry is float and is_finite(entry):
			identity[key] = entry
	return identity

static func describe_item_reference(data_reference: Dictionary, title: String = "") -> Dictionary:
	var info: Dictionary = _item_presentation_info(-1,title)
	info["data_reference_kind"] = data_reference.get("kind","") if data_reference.get("kind") is String else ""
	info["data_reference_source"] = _reference_source_identity(data_reference.get("source"))
	for flag: String in ["reference_only","can_activate","ownership_authorized"]:
		info[flag] = data_reference.get(flag) if data_reference.get(flag) is bool else null
	if data_reference.has("excluded"):
		info["data_reference_excluded"] = data_reference.excluded if data_reference.excluded is bool else null
	info.reason = "source_item_reference_contract_required"
	if info.data_reference_kind != "twilight.current523.item-data.v1" or info.reference_only != true or info.can_activate != false or info.ownership_authorized != false:
		return info
	if data_reference.has("excluded") and not data_reference.excluded is bool:
		info.reason = "source_item_reference_exclusion_invalid"
		return info
	var value: Variant = data_reference.get("item_class_id")
	info.reason = "source_item_reference_identity_required"
	if not PACK._integer(value) or float(value) <= 0: return info
	var id: int = int(value)
	var supplied: Variant = data_reference.get("item_class")
	if not supplied is Dictionary or not PACK._integer(supplied.get("ID")) or int(supplied.ID) != id: return info
	info.item_class_id = id
	var reader: RefCounted = active()
	if reader == null:
		info.reason = _error if not _error.is_empty() else "source523_image_pack_not_selected"
		info["source_status"] = info.reason
		return info
	var identity: Dictionary = reader.source_consumer_row("ItemClass",id)
	if not identity.get("ok",false):
		info.reason = str(identity.get("status","source_item_reference_canonical_row_unavailable"))
		info["source_status"] = info.reason
		info.provenance = identity.get("provenance",{}).duplicate(true)
		return info
	var canonical: Variant = identity.get("row")
	var canonical_provenance: Dictionary = identity.get("provenance",{})
	var expected_sha: String = str(canonical_provenance.get("source_row_canonical_sha256",""))
	var supplied_sha: String = PACK._canonical_row_sha(supplied)
	info.reason = "source_item_reference_row_mismatch"
	if not canonical is Dictionary or canonical.get("ID") != id or expected_sha.is_empty() or supplied_sha.is_empty() or supplied_sha != expected_sha or PACK._canonical_row_sha(canonical) != expected_sha:
		return info
	info.provenance = canonical_provenance.duplicate(true)
	info["item_class_row_canonical_sha256"] = supplied_sha
	if title.is_empty(): info.name = str(canonical.get("Name",""))
	# reference.ok may describe an unfinished Bonus relation. Image identity
	# depends on the complete canonical ItemClass row, never that service result.
	return _resolve_item_presentation(info,identity)

static func _resolve_item_presentation(info: Dictionary, identity: Dictionary, pending: Variant=null) -> Dictionary:
	if identity.get("ok",false):
		info.provenance.merge(identity.get("provenance",{}),true)
		if identity.get("row",{}).get("TestItem",false) == true:
			info.reason = "source_test_item_excluded"
			info["source_status"] = info.reason
			return info
	if info.get("data_reference_excluded",false) == true:
		info.reason = "source_reference_excluded"
		info["source_status"] = info.reason
		return info
	return _resolve_icon(info,pending)

static func _resolve_icon(info: Dictionary, pending: Variant=null) -> Dictionary:
	var reader: RefCounted = active() if pending!=null else null
	var result: Dictionary = reader.prepare_item_icon(info.item_class_id,pending) if reader is Source523ImagePack else resolve_consumer("ItemClass",info.item_class_id,"IconID")
	return _apply_icon(info,result)

static func _apply_icon(info: Dictionary, result: Dictionary) -> Dictionary:
	info["source_status"] = str(result.get("status","source523_image_unavailable"))
	info["reason"] = info.source_status
	info.provenance.merge(result.get("provenance",{}),true)
	info["path"] = str(info.provenance.get("path",""))
	if info.source_status == "source_dummy_excluded":
		# Exclude only the reader's explicitly declared image asset. Keep the
		# existing missing-image label route and preserve the item record.
		info["source_image_dummy_excluded"] = true
		info["source_error"] = str(result.get("error",info.source_status))
		info["texture"] = null
		return info
	if bool(result.get("ok",false)) and result.get("texture") is Texture2D:
		info.status = "original_linked"
		info.texture = result.texture
		info.original_bytes_unchanged = true
	return info

static func missing_label(info: Dictionary) -> String:
	match str(info.get("reason","")):
		"source_reference_excluded": return "원문 참조 제외"
		"source_dummy_excluded": return "원본 더미 제외"
		"unsupported_csb": return "효과 미연결"
		"missing_current_member": return "팩에 없음"
		"manifest_sha_mismatch", "invalid_manifest_pin", "file_sha_mismatch", "file_bytes_mismatch": return "원본 확인 불가"
		"source_test_item_excluded": return "원본 제외"
		"missing_consumer_key", "missing_icon_key", "zero_sentinel": return "정체 미확인"
	return "원본 미설치"

static func bind_metadata(view: TextureRect, info: Dictionary) -> void:
	if info.get("route","") != "source523_images":
		for key: String in ["source523_image","source523_image_provenance","source523_image_status"]:
			if view.has_meta(key): view.remove_meta(key)
		return
	var evidence: Dictionary = info.duplicate(true)
	evidence.erase("texture")
	view.set_meta("source523_image",evidence)
	view.set_meta("source523_image_provenance",info.get("provenance",{}).duplicate(true))
	view.set_meta("source523_image_status",str(info.get("source_status",info.get("reason",""))))
