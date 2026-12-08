extends Node
## Private LineageM 523 resource pack for the Android APK.
##
## Git and the APK carry code only. The user's own client resources are built
## outside the repository and packed into ZIP parts by
## tools/android/build_client523_resource_pack.py. Here the user picks those
## parts once from the phone's storage; their members are extracted unchanged
## into user://source523/. On every launch, before Main loads, the runtime
## readers are pointed at that directory: the same selections the desktop
## flags and the Termux bootstrap make (tables ZIP, image pack, UI pack, CSB
## icon selection, source maps and tiles, SP2 bank). Every reader still checks
## its own pins.
##
## Runs in exported builds, or on desktop only with an explicit
## --source523-pack=<extracted pack directory>.

const ROOT := "user://source523"
const SCHEMA := "twilight-client523-resource-pack-v1"
const PART_SCHEMA := "twilight-client523-resource-pack-part-v1"
const PART_INDEX := "source523_part.json"
const DESCRIPTOR_MEMBER := "source523_pack.json"
## Inside a part every entry sits under this folder; the part index is the
## first entry and the descriptor (part 1) the second, so ZIPReader finds them
## at once. Members are read after mounting the part as a resource pack (one
## indexing pass): a ZIPReader lookup per member is a linear scan, far too slow
## for 60,000 entries.
const PREFIX := "source523/"
const MOUNT := "res://source523/"
## Boot progress record (see boot_progress_log.gd).
const BOOT_LOG := preload("res://scripts/boot/boot_progress_log.gd")
const TABLES_SHA := "d5192c3c735ff95c6b181bf2d4d77448d8b562fdb28dbd43f897fa4eae1f4832"
const TABLES_BYTES: int = 25031173
## Older fixed-path table readers (same list as the Termux bootstrap).
const TABLE_COPIES := ["user://growth96_definitions/source.zip","user://source_rules/death523.zip","user://title523/source.zip","user://source_rules/relic-patch523.zip"]
const BANK_SETTINGS := "user://current523_source_bank.json"
const MAP_SETTINGS := "user://current523_aden_play.cfg"
const GENERIC_MAP := "CURRENT523_GENERIC_S32_OWN_ALLOWLIST_V1"
const SMELT := preload("res://scripts/equipment523/native_smelt_rules.gd")
const SECTIONS := {"bank":"manifest.json","images":"manifest.json","maps":"source523.json","tiles":"tilepack523.json","ui":"original_ui.json","ui_icons":"icon-selection.json","world_links":"manifest.json","world_map":"contract.json","equipment_smelt":"smelt.json"}
## Add-ons extend an installed pack without reinstalling its parts.
const ADDON_SCHEMA := "twilight-client523-resource-addon-v1"
const ADDON_DESCRIPTOR := "source523_addon.json"
const ADDONS := "source523_addons.json"
const ADDON_SECTIONS := ["world_links","ui","world_map","equipment_smelt"]
const OPTIONAL_ADDONS := ["equipment_smelt"]
## The add-on file that carries each section (what the installer asks for).
const ADDON_FILES := {"world_links":"twilight523-addon-world-links.zip","ui":"twilight523-addon-ui.zip","world_map":"twilight523-addon-ui.zip","equipment_smelt":"twilight523-addon-equipment-smelt.zip"}
const ADDON_NAMES := {"world_links":"523 맵 이동 정의","ui":"원작 메인 화면(UI)","world_map":"원작 월드맵","equipment_smelt":"원본 장비 제련"}
## The world map selection the world-map input reads at start.
const WORLD_MAP_SETTINGS := "user://current523_world_map.cfg"
const WORLD_MAP_SCHEMA := "twilight-source523-world-map-v1"
## 523 map travel definitions; 523 play mode needs them to enter a Land.
const WORLD_LINKS_SHA := "2de8cebbcf486e5c2afa3e471ddc0cceeebe20ab8389916291eb24a5739ffa90"
const DEFINITIONS = preload("res://scripts/maps/current523_source_definition_preferences.gd")
## Tests pin a fixture definitions manifest instead of the real one.
static var world_links_sha: String = WORLD_LINKS_SHA
const REQUIRED := ["bank","images","maps","tiles"]
const FRAME_BUDGET_MSEC: int = 30
const COPY_CHUNK: int = 16 * 1024 * 1024
const STYLE = preload("res://scripts/boot/boot_style.gd")
## Cooked actor pack parts (build-time composited actors, private Twm release
## cooked-*). Each part is accepted only when its SHA-256 is pinned in
## cooked_actor_pins.gd; then its members are extracted like a pack part.
const COOKED_PINS = preload("res://scripts/boot/cooked_actor_pins.gd")
const COOKED_FEEDBACK = preload("res://scripts/boot/cooked_feedback_supplement.gd")
const COOKED_FORMAT = preload("res://scripts/resources/cooked_actor_format.gd")
const COOKED_STATE := "cooked_actors.json"
const STARTUP_BAKES := preload("res://scripts/boot/startup_bake_pack.gd")
const STARTUP_CARRY := preload("res://scripts/boot/startup_bake_carry.gd")
const HASH_CHUNK: int = 8 * 1024 * 1024

## Install target; tests use a scratch directory instead of ROOT.
var root: String = ROOT
## The runtime-pinned tables ZIP; tests substitute their fixture's pin.
var tables_sha: String = TABLES_SHA
var configured: bool = false
var _configured_bank_sha: String = ""
var startup_source_key: String = ""
var problem: String = ""
## The pack directory this run connected (requested root or the install root).
var _base: String = ""
var needed: bool = false
## The base pack is installed but an add-on it needs is missing.
var addon_needed: bool = false
var _layer: CanvasLayer
var _status: Label
var _choose: Button
var _later: Button
var _picker: FileDialog
var _queue: Array[String] = []
var _mounted: bool = false
var _copy_source: FileAccess
var _copy_target: FileAccess
var _copy_name: String = ""
var _copy_total: int = 0
var _copied: int = 0
var _incoming: String = ""
var _incoming_serial: int = 0
var _descriptor_bytes := PackedByteArray()
var _addon: Dictionary = {}
var _missing: Array[String] = []
var _index: Dictionary = {}
var _cursor: int = 0
var _verify: Array = []
var _hash_file: FileAccess
var _hash_context: HashingContext
var _hash_index: Dictionary = {}
var _hash_path: String = ""
var _cooked: bool = false
var _startup_install: RefCounted
var _startup_download: HTTPRequest
var _startup_downloads: Array[Dictionary] = []
var _startup_recovery := false

static func _safe_relative(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 1024: return false
	if value.contains("\\") or value.contains(":") or value.begins_with("/"): return false
	for part: String in value.split("/"):
		if part in ["", ".", ".."]: return false
	return true

static func _sha(value: Variant) -> bool:
	return value is String and value.length() == 64 and value.is_valid_hex_number(false)

## Writes the world-map selection for the add-on's 523 contract. Rewritten
## only when the contract changes (its offers are read from the contract).
static func write_world_map(selected: Dictionary, path: String = WORLD_MAP_SETTINGS) -> Dictionary:
	var config := ConfigFile.new()
	if config.load(path) == OK and config.get_value("world_map","contract_sha256","") == selected.contract_sha256 and config.get_value("world_map","contract_path","") == selected.contract_path:
		return {"ok":true}
	var file := FileAccess.open(selected.contract_path, FileAccess.READ)
	if file == null or file.get_length() > 4 * 1024 * 1024: return {"ok":false,"reason":"source523_pack_world_map_contract_missing"}
	var raw: PackedByteArray = file.get_buffer(file.get_length())
	file.close()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(raw)
	if digest.finish().hex_encode() != selected.contract_sha256: return {"ok":false,"reason":"source523_pack_world_map_contract_pin"}
	var contract: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not contract is Dictionary or contract.get("schema") != WORLD_MAP_SCHEMA or not contract.get("offered_worlds") is Dictionary: return {"ok":false,"reason":"source523_pack_world_map_contract_schema"}
	var offers: Dictionary = {}
	for land: Variant in contract.offered_worlds:
		var offer: Variant = contract.offered_worlds[land]
		if not offer is Dictionary or not (offer.get("world_id") is int or offer.get("world_id") is float) or not offer.get("label") is String: return {"ok":false,"reason":"source523_pack_world_map_offer"}
		offers[str(land)] = {"world_id":int(offer.world_id),"label":str(offer.label)}
	config = ConfigFile.new()
	config.set_value("world_map","enabled",true)
	config.set_value("world_map","contract_path",selected.contract_path)
	config.set_value("world_map","contract_sha256",selected.contract_sha256)
	config.set_value("world_map","offered_worlds",offers)
	config.set_value("world_map","coordinate_policy",str(contract.get("coordinate_policy","OWN_SOURCE_CELL_CENTER_FIELD_RATIO_V1")))
	config.set_value("world_map","ratio_scale",float(contract.get("ratio_scale",1.0)))
	config.set_value("world_map","source_anchor_offset",contract.get("source_anchor_offset",[0.5,0.5]))
	if config.save(path) != OK: return {"ok":false,"reason":"source523_pack_world_map_settings_unwritable"}
	return {"ok":true}

## Reads and checks an extracted pack descriptor. No hashing here: readers pin.
static func read_descriptor(path: String, tables_sha: String = TABLES_SHA) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 2 or file.get_length() > 1024 * 1024: return {"ok":false,"reason":"source523_pack_descriptor_missing"}
	var value: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not value is Dictionary or value.get("schema") != SCHEMA or value.get("cumulative_version") != 523: return {"ok":false,"reason":"source523_pack_descriptor_schema"}
	if not _sha(value.get("pack_id")): return {"ok":false,"reason":"source523_pack_id"}
	var tables: Variant = value.get("tables")
	if not tables is Dictionary or not _safe_relative(tables.get("path")) or tables.get("sha256") != tables_sha: return {"ok":false,"reason":"source523_pack_tables"}
	for section: String in SECTIONS:
		if not value.has(section):
			if section in REQUIRED: return {"ok":false,"reason":"source523_pack_section_missing:" + section}
			continue
		var entry: Variant = value[section]
		if not entry is Dictionary or not _safe_relative(entry.get("root")) or not _sha(entry.get("manifest_sha256")): return {"ok":false,"reason":"source523_pack_section:" + section}
		if entry.get("manifest") != str(entry.root) + "/" + str(SECTIONS[section]): return {"ok":false,"reason":"source523_pack_manifest_path:" + section}
		if section == "world_links" and str(entry.manifest_sha256).to_lower() != world_links_sha: return {"ok":false,"reason":"source523_pack_world_links_pin"}
		if section == SMELT.SECTION and not SMELT.selection_valid(entry):return {"ok":false,"reason":"source523_pack_smelt_pin"}
	var land: Variant = value.get("start_land_id", 4)
	if not (land is int or land is float) or float(land) != floorf(float(land)) or land < 0: return {"ok":false,"reason":"source523_pack_start_land"}
	return {"ok":true,"descriptor":value}

## Sections added by installed add-ons, validated like descriptor sections.
static func read_addons(base: String) -> Dictionary:
	var path: String = base.path_join(ADDONS)
	if not FileAccess.file_exists(path) or FileAccess.get_size(path) > 64 * 1024: return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var result: Dictionary = {}
	if not value is Dictionary: return result
	for section: String in ADDON_SECTIONS:
		var entry: Variant = value.get(section)
		if not entry is Dictionary or not _safe_relative(entry.get("root")) or not _sha(entry.get("manifest_sha256")): continue
		if entry.get("manifest") != str(entry.root) + "/" + str(SECTIONS[section]): continue
		if section == "world_links" and str(entry.manifest_sha256).to_lower() != world_links_sha: continue
		if section == SMELT.SECTION and not SMELT.selection_valid(entry):continue
		result[section] = entry
	return result

## True when the pack (with its add-ons) supplies the 523 travel definitions.
static func has_world_links(descriptor: Dictionary, addons: Dictionary) -> bool:
	return descriptor.has("world_links") or addons.has("world_links")

## Add-on sections neither the pack nor its installed add-ons supply.
static func missing_addons(descriptor: Dictionary, addons: Dictionary) -> Array[String]:
	var missing: Array[String] = []
	for section: String in ADDON_SECTIONS:
		if section in OPTIONAL_ADDONS:continue
		if not descriptor.has(section) and not addons.has(section): missing.append(section)
	return missing

## The selections for an extracted pack at absolute directory `base`.
static func selections(base: String, descriptor: Dictionary, addons: Dictionary = {}) -> Dictionary:
	var tables: String = base.path_join(descriptor.tables.path)
	var environment: Dictionary = {"TWILIGHT_PATCH523_CONTENT":tables,
		"TWILIGHT_SOURCE523_IMAGES":base.path_join(descriptor.images.root),
		"TWILIGHT_SOURCE523_IMAGES_SHA256":str(descriptor.images.manifest_sha256).to_lower()}
	# The original main HUD pack: in the pack itself or from the UI add-on.
	var ui: Variant = descriptor.get("ui", addons.get("ui"))
	if ui is Dictionary:
		environment.TWILIGHT_SOURCE_UI = base.path_join(ui.root)
		environment.TWILIGHT_SOURCE_UI_SHA256 = str(ui.manifest_sha256).to_lower()
		# A rebuilt add-on can supply frames for the same previously installed
		# main UI. Never take an optional pin from a different UI selection.
		var frame_section: Dictionary = ui
		var addon_ui: Variant = addons.get("ui")
		if addon_ui is Dictionary and addon_ui.get("root") == ui.root and addon_ui.get("manifest_sha256") == ui.manifest_sha256:
			frame_section = addon_ui
		environment.TWILIGHT_SOURCE_UI_SETTINGS_FRAMES_SHA256 = str(frame_section.get("settings_frames_sha256", "")).to_lower()
	if descriptor.has("ui_icons"):
		# The selection names its CSB icon pack relative to its own folder.
		environment.TWILIGHT_SOURCE523_UI_ICONS = base.path_join(descriptor.ui_icons.manifest)
		environment.TWILIGHT_SOURCE523_UI_ICONS_SHA256 = str(descriptor.ui_icons.manifest_sha256).to_lower()
	var smelt:Variant=descriptor.get(SMELT.SECTION,addons.get(SMELT.SECTION))
	if smelt is Dictionary and SMELT.selection_valid(smelt):environment[SMELT.ENV]=base.path_join(smelt.manifest)
	var bank: Dictionary = {"schema":1,"enabled":true,"source_snapshot":"patch523","tables_zip":tables,
		"manifest_path":base.path_join(descriptor.bank.manifest),"manifest_sha256":str(descriptor.bank.manifest_sha256).to_lower()}
	var maps: Dictionary = {"raw_root":base.path_join(descriptor.maps.root),"tile_root":base.path_join(descriptor.tiles.root),
		"source_manifest_sha256":str(descriptor.maps.manifest_sha256).to_lower(),"tile_manifest_sha256":str(descriptor.tiles.manifest_sha256).to_lower()}
	var result: Dictionary = {"environment":environment,"bank":bank,"maps":maps,"start_land_id":int(descriptor.get("start_land_id",4)),"tables":tables}
	var world_map: Variant = descriptor.get("world_map", addons.get("world_map"))
	if world_map is Dictionary: result["world_map"] = {"contract_path":base.path_join(world_map.manifest),"contract_sha256":str(world_map.manifest_sha256).to_lower()}
	var links: Variant = descriptor.get("world_links", addons.get("world_links"))
	if links is Dictionary: result["definitions"] = {"directory":base.path_join(links.root),"manifest_sha256":str(links.manifest_sha256).to_lower()}
	return result

## Applies selections: process environment, bank JSON, map cfg, table copies.
static func apply(selected: Dictionary) -> Dictionary:
	for key: String in selected.environment:
		OS.set_environment(key, str(selected.environment[key]))
	var bank_text: String = JSON.stringify(selected.bank, "\t", true) + "\n"
	if not FileAccess.file_exists(BANK_SETTINGS) or FileAccess.get_file_as_string(BANK_SETTINGS) != bank_text:
		var bank_file := FileAccess.open(BANK_SETTINGS, FileAccess.WRITE)
		if bank_file == null: return {"ok":false,"reason":"source523_pack_bank_settings_unwritable"}
		bank_file.store_string(bank_text)
		bank_file.close()
	var config := ConfigFile.new()
	var error: Error = config.load(MAP_SETTINGS)
	if error != OK and error != ERR_FILE_NOT_FOUND: config = ConfigFile.new()
	var same_source: bool = config.get_value("play","source_manifest_sha256","") == selected.maps.source_manifest_sha256 and config.get_value("play","tile_manifest_sha256","") == selected.maps.tile_manifest_sha256
	for key: String in selected.maps:
		config.set_value("play", key, selected.maps[key])
	if not same_source:
		# A cursor saved against other source bytes is never adopted.
		config.set_value("play","enabled",true)
		config.set_value("play","navigation_profile",GENERIC_MAP)
		config.set_value("play","native_land_id",selected.start_land_id)
		config.set_value("play","source_position",[])
	if config.save(MAP_SETTINGS) != OK: return {"ok":false,"reason":"source523_pack_map_settings_unwritable"}
	if selected.has("world_map"):
		# A world map that cannot be selected leaves the rest of the pack working.
		var written: Dictionary = write_world_map(selected.world_map)
		if not written.ok: push_warning("원작 월드맵을 연결하지 못했습니다: " + str(written.reason))
	if selected.has("definitions"):
		var stored: Dictionary = DEFINITIONS.read()
		if not stored.get("ok", false) or not stored.get("configured", false) or stored.get("directory") != selected.definitions.directory:
			if DEFINITIONS.write(selected.definitions.directory, selected.definitions.manifest_sha256) != OK: return {"ok":false,"reason":"source523_pack_definitions_unwritable"}
	for copy_path: String in TABLE_COPIES:
		var existing := FileAccess.open(copy_path, FileAccess.READ)
		if existing != null and existing.get_length() == TABLES_BYTES:
			existing.close()
			continue
		existing = null
		DirAccess.make_dir_recursive_absolute(copy_path.get_base_dir())
		if DirAccess.copy_absolute(selected.tables, copy_path) != OK: return {"ok":false,"reason":"source523_pack_table_copy_failed"}
	return {"ok":true}

static func _requested_root() -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--source523-pack="): return argument.trim_prefix("--source523-pack=")
	return ""

func _init() -> void:
	var boot_started: int = BOOT_LOG.begin("autoload_source523_pack")
	_configure_pack()
	BOOT_LOG.end("autoload_source523_pack", boot_started, {"configured": configured, "needed": needed, "addon_needed": addon_needed})

## Use the selected content pins, independent of archive splits or locations.
## The readers keep verifying the actual original inputs as before.
static func _startup_source_key(descriptor: Dictionary, addons: Dictionary) -> String:
	var pins: Dictionary = {"tables": str(descriptor.tables.sha256).to_lower()}
	for section: String in SECTIONS:
		var selected: Variant = descriptor.get(section, addons.get(section))
		if selected is Dictionary: pins[section] = str(selected.manifest_sha256).to_lower()
	return JSON.stringify(pins).sha256_text()

func _configure_pack() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var requested: String = _requested_root()
	var exported: bool = OS.has_feature("template")
	if requested.is_empty() and not exported: return
	var base: String = requested if not requested.is_empty() else ProjectSettings.globalize_path(ROOT)
	_base = base
	var read: Dictionary = read_descriptor(base.path_join("source523_pack.json"))
	if not read.ok:
		needed = exported and requested.is_empty()
		if not requested.is_empty(): problem = read.reason
		return
	var addons: Dictionary = read_addons(base)
	var applied: Dictionary = apply(selections(base, read.descriptor, addons))
	configured = applied.ok
	if configured:
		_configured_bank_sha = str(read.descriptor.bank.manifest_sha256).to_lower()
		startup_source_key = _startup_source_key(read.descriptor, addons)
	addon_needed = configured and exported and requested.is_empty() and not missing_addons(read.descriptor, addons).is_empty()
	_missing = missing_addons(read.descriptor, addons)
	if not configured:
		problem = applied.reason
		push_error("원본 리소스 팩을 연결하지 못했습니다: " + problem)

func _ready() -> void:
	set_process(false)
	if configured:
		var updater := get_node_or_null("/root/Updater")
		var mounted: Variant = updater.get("active") if updater != null else null
		var builtin_apk: bool = mounted is Dictionary and mounted.is_empty()
		STARTUP_BAKES.select(_base, str(STARTUP_BAKES.pin().get("index_sha256", "")), startup_source_key, builtin_apk)
		# An unsealed development OTA has no startup receipt: keep the
		# installed startup data whose producer key is unchanged.
		var carried: int = STARTUP_CARRY.carry(_base)
		if carried > 0: BOOT_LOG.mark("startup_carry", {"entries": carried})
	if needed or addon_needed: _show_installer.call_deferred()
	elif _failed_on_device(): _show_failure.call_deferred()
	elif configured and OS.has_feature("android") and _requested_root().is_empty():
		_start_optional_resources.call_deferred()

func _start_optional_resources() -> void:
	if not _start_startup_recovery(): _start_cooked_feedback()

## The r6 combat feedback sidecar carries the critical effects of every weapon
## except Axe, DoubleSword and Claw, and the shared original Critical the six
## incomplete weapon tracks use. Its first request starts while the game is
## still loading, where one long frame can use the whole download budget, so a
## failed transfer is tried again a little later in the same run.
var cooked_feedback_retry_seconds: float = 45.0
const COOKED_FEEDBACK_ATTEMPTS: int = 3
const COOKED_FEEDBACK_RETRY_RESULTS: Array[String] = ["download_failed","request_failed","storage_unavailable"]
## Last sidecar outcome this run ("" before the first attempt).
var cooked_feedback_result: String = ""
var _cooked_feedback: Node
var _cooked_feedback_attempts: int = 0

func _start_cooked_feedback() -> void:
	if not cooked_feedback_eligible_host() or not configured or not _requested_root().is_empty(): return
	if is_instance_valid(_cooked_feedback) or cooked_feedback_result in ["installed","verified_existing"]: return
	if _cooked_feedback_attempts >= COOKED_FEEDBACK_ATTEMPTS: return
	_cooked_feedback_attempts += 1
	var supplement: Node = _new_cooked_feedback()
	add_child(supplement)
	if not supplement.begin(root,_configured_bank_sha):
		cooked_feedback_result = "ineligible"
		supplement.queue_free()
		return
	_cooked_feedback = supplement
	cooked_feedback_result = "running"
	supplement.finished.connect(_cooked_feedback_finished,CONNECT_ONE_SHOT)

func _cooked_feedback_finished(result: String) -> void:
	_cooked_feedback = null
	cooked_feedback_result = result
	if result in COOKED_FEEDBACK_RETRY_RESULTS and _cooked_feedback_attempts < COOKED_FEEDBACK_ATTEMPTS and is_inside_tree():
		get_tree().create_timer(cooked_feedback_retry_seconds,true,false,true).timeout.connect(_start_cooked_feedback)

## Tests substitute the host check and the delivery node.
func cooked_feedback_eligible_host() -> bool:
	return OS.has_feature("android")

func _new_cooked_feedback() -> Node:
	return COOKED_FEEDBACK.new()

static func cooked_feedback_status_line(result: String) -> String:
	match result:
		"installed", "verified_existing": return "전투 효과 보충 파일: 설치됨 (%s)" % COOKED_FEEDBACK.ARCHIVE_SHA.left(8)
		"running": return "전투 효과 보충 파일: 확인/다운로드 중"
		"": return "전투 효과 보충 파일: 확인 전"
		"ineligible": return "전투 효과 보충 파일: 받을 수 없음 (변환 액터 팩 r6 설치 필요)"
	return "전투 효과 보충 파일: 받지 못함 (%s) · 다음 실행 때 다시 시도" % result

## The pack is installed on the device but could not be connected. Before this
## the game started silently without it (no pictures, no original UI).
func _failed_on_device() -> bool:
	return OS.has_feature("template") and _requested_root().is_empty() and not configured and not problem.is_empty()

func _show_failure() -> void:
	_show_installer()
	_later.text = "닫기"
	_later.visible = true
	_status.text = "원본 리소스 팩을 연결하지 못했습니다.\n이유: %s\n\n리소스 팩 조각을 다시 선택하면 다시 설치합니다." % problem

## One line per state the player can check in settings: pack connection and
## each add-on section with its manifest SHA prefix.
func status_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	if configured: lines.append("원본 리소스 팩: 연결됨")
	elif not problem.is_empty(): lines.append("원본 리소스 팩: 연결 실패 (%s)" % problem)
	elif needed: lines.append("원본 리소스 팩: 설치 안 됨")
	else: lines.append("원본 리소스 팩: 사용 안 함")
	var base: String = _base if not _base.is_empty() else ProjectSettings.globalize_path(root)
	var read: Dictionary = read_descriptor(base.path_join("source523_pack.json"))
	var addons: Dictionary = read_addons(base)
	for section: String in ADDON_SECTIONS:
		var entry: Variant = read.descriptor.get(section, addons.get(section)) if read.ok else addons.get(section)
		if section==SMELT.SECTION and entry is Dictionary and not _smelt_file_intact(base.path_join(entry.manifest)):
			lines.append("%s: 파일 누락/손상 → %s 다시 설치" % [ADDON_NAMES[section],ADDON_FILES[section]])
		elif entry is Dictionary: lines.append("%s: 설치됨 (%s)" % [ADDON_NAMES[section], str(entry.manifest_sha256).left(8)])
		elif section in OPTIONAL_ADDONS:lines.append("%s: 선택 설치 → %s" % [ADDON_NAMES[section],ADDON_FILES[section]])
		else: lines.append("%s: 없음 → %s 설치 필요" % [ADDON_NAMES[section], ADDON_FILES[section]])
	lines.append(cooked_status_line(cooked_state(root)))
	if cooked_feedback_eligible_host() and configured: lines.append(cooked_feedback_status_line(cooked_feedback_result))
	return lines

static func _smelt_file_intact(path:String)->bool:
	return FileAccess.file_exists(path) and FileAccess.get_sha256(path)==SMELT.SHA

## --- Cooked actor pack -----------------------------------------------------

## {ok, reason} for a cooked part whose whole-file SHA-256 is `sha`.
static func cooked_part_accepted(sha: String, index: Dictionary, pins: Dictionary = COOKED_PINS.parts, cooked_id: String = COOKED_PINS.cooked_id) -> Dictionary:
	if cooked_id.is_empty() or pins.is_empty(): return {"ok":false,"reason":"cooked_pack_not_pinned_in_this_build"}
	var pin: Variant = pins.get(sha.to_lower())
	if not pin is Array or pin.size() < 2: return {"ok":false,"reason":"cooked_part_sha256_not_pinned"}
	if index.get("pack_id") != cooked_id or index.get("format") != COOKED_FORMAT.FORMAT: return {"ok":false,"reason":"cooked_part_identity"}
	if int(index.get("part", -1)) != int(pin[0]) or int(index.get("parts", -1)) != int(pin[1]): return {"ok":false,"reason":"cooked_part_number"}
	return {"ok":true}

## Installed cooked parts under `base` (a user:// or absolute pack folder).
static func cooked_state(base: String) -> Dictionary:
	var path: String = base.path_join(COOKED_STATE)
	if not FileAccess.file_exists(path) or FileAccess.get_size(path) > 64 * 1024: return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}

## Records one more installed part; complete when every pinned part is in.
static func record_cooked_part(base: String, index: Dictionary, cooked_id: String = COOKED_PINS.cooked_id) -> Dictionary:
	var state: Dictionary = cooked_state(base)
	if state.get("cooked_id") != cooked_id or state.get("format") != COOKED_FORMAT.FORMAT:
		state = {"cooked_id":cooked_id,"format":COOKED_FORMAT.FORMAT,"parts":int(index.parts),"done":[]}
	var done: Array = []
	for part: Variant in state.get("done", []):
		if (part is int or part is float) and not done.has(int(part)): done.append(int(part))
	if not done.has(int(index.part)): done.append(int(index.part))
	done.sort()
	state["done"] = done
	state["parts"] = int(index.parts)
	state["complete"] = done.size() == int(index.parts)
	state["root"] = COOKED_PINS.COOKED_DIR.path_join(COOKED_FORMAT.FORMAT_TAG)
	var file := FileAccess.open(base.path_join(COOKED_STATE), FileAccess.WRITE)
	if file == null: return {}
	file.store_string(JSON.stringify(state, "\t", true))
	file.close()
	return state

static func cooked_status_line(state: Dictionary) -> String:
	if state.get("cooked_id") == COOKED_PINS.cooked_id and not str(COOKED_PINS.cooked_id).is_empty() and state.get("format") == COOKED_FORMAT.FORMAT:
		if state.get("complete") == true: return "변환 액터 팩: 설치됨 (%s, %d조각)" % [str(state.cooked_id).left(8), int(state.parts)]
		return "변환 액터 팩: 설치 중 %d / %d 조각" % [state.get("done", []).size(), int(state.get("parts", 0))]
	if str(COOKED_PINS.cooked_id).is_empty(): return "변환 액터 팩: 이 빌드에 고정된 팩 없음 (원본 실시간 처리)"
	return "변환 액터 팩: 없음 (원본 실시간 처리) → twilight523-cooked-*.zip 설치 가능"

func _start_pinned_hash(path: String, index: Dictionary) -> void:
	_hash_file = FileAccess.open(path, FileAccess.READ)
	if _hash_file == null:
		_fail_part("변환 액터 팩 조각을 열 수 없습니다: " + _copy_name)
		return
	_hash_context = HashingContext.new()
	_hash_context.start(HashingContext.HASH_SHA256)
	_hash_index = index
	_hash_path = path
	set_process(true)

func _hash_step() -> void:
	var length: int = _hash_file.get_length()
	var chunk: PackedByteArray = _hash_file.get_buffer(mini(HASH_CHUNK, length - _hash_file.get_position()))
	_hash_context.update(chunk)
	_status.text = "설치 파일 확인 중 (%s): %d / %d MB" % [_copy_name, _hash_file.get_position() >> 20, length >> 20]
	if not chunk.is_empty() and _hash_file.get_position() < length: return
	var sha: String = _hash_context.finish().hex_encode()
	_hash_file = null
	_hash_context = null
	if _hash_index.get("startup") == true:
		var expected := STARTUP_BAKES.installation_pin(startup_source_key, length, sha)
		_startup_install = STARTUP_BAKES.new()
		if not _startup_install.begin(_hash_path, root, expected, sha):
			_fail_startup_pack("after_sha", _startup_install.problem, length, sha)
		return
	var accepted: Dictionary = cooked_part_accepted(sha, _hash_index)
	if not accepted.ok:
		_fail_part("변환 액터 팩 조각이 이 빌드에 고정된 SHA-256과 다릅니다 (%s): %s" % [accepted.reason, _copy_name])
		return
	if not ProjectSettings.load_resource_pack(_hash_path, true):
		_fail_part("변환 액터 팩 조각을 읽을 수 없습니다: " + _copy_name)
		return
	_cooked = true
	_mounted = true
	_index = _hash_index
	_cursor = 0

func _actor_pack_needed() -> bool:
	var actor: Node = get_node_or_null("/root/ActorPack")
	return actor != null and bool(actor.get("needed"))

func _show_installer(recovery: bool = false) -> void:
	get_tree().paused = true
	_layer = CanvasLayer.new()
	_layer.layer = 127
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(_layer)
	var box: VBoxContainer = STYLE.installer_frame(_layer)
	box.add_child(STYLE.label("시작 데이터 준비" if recovery else "원본 리소스 팩 설치", 26, STYLE.GOLD))
	_status = STYLE.label("", 20)
	box.add_child(_status)
	if recovery:
		_later = STYLE.button("건너뛰고 시작", false, 52)
		_later.pressed.connect(_finish_startup_recovery.bind("skipped"))
		box.add_child(_later)
		return
	_choose = STYLE.button("리소스 팩(.zip) 선택")
	_choose.pressed.connect(func() -> void: _picker.popup_centered_ratio(0.8))
	box.add_child(_choose)
	_later = STYLE.button("나중에 (추가 리소스 없이 시작)", false, 52)
	_later.pressed.connect(_close_installer)
	# The game has no older pictures to start with: only a missing add-on can
	# be postponed, never the pack itself.
	_later.visible = addon_needed and not needed
	box.add_child(_later)
	_picker = FileDialog.new()
	_picker.title = "TWILIGHT 원본 리소스 팩"
	_picker.access = FileDialog.ACCESS_FILESYSTEM
	_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_picker.use_native_dialog = true
	_picker.filters = PackedStringArray(["*.zip;TWILIGHT 원본 리소스 팩;application/zip"])
	_picker.files_selected.connect(_queue_parts)
	_picker.file_selected.connect(func(path: String) -> void: _queue_parts(PackedStringArray([path])))
	_layer.add_child(_picker)
	_status.text = _waiting_text()

func _start_startup_recovery() -> bool:
	if _layer != null or not configured or _actor_pack_needed(): return false
	_startup_downloads = STARTUP_BAKES.pending_downloads(startup_source_key)
	if _startup_downloads.is_empty() or DirAccess.make_dir_recursive_absolute(root) != OK: return false
	_startup_recovery = true
	_show_installer(true)
	_request_startup_part()
	return true

func _request_startup_part() -> void:
	var part: Dictionary = _startup_downloads.pop_front()
	_copy_name = part.name
	_incoming = root.path_join("startup-recovery-download.zip.part")
	_status.text = "시작 데이터 다운로드 중 · %s (%d MB)" % [_copy_name, ceili(float(part.bytes) / 1_000_000.0)]
	_startup_download = HTTPRequest.new()
	_startup_download.use_threads = true
	_startup_download.timeout = 90.0
	_startup_download.body_size_limit = part.bytes
	_startup_download.download_file = _incoming
	add_child(_startup_download)
	_startup_download.request_completed.connect(_startup_part_downloaded.bind(part.bytes), CONNECT_ONE_SHOT)
	if _startup_download.request(part.url) != OK: _finish_startup_recovery("request_failed")

func _startup_part_downloaded(result: int, status: int, _headers: PackedStringArray, _body: PackedByteArray, length: int) -> void:
	_startup_download.queue_free()
	_startup_download = null
	if result != HTTPRequest.RESULT_SUCCESS or status != 200 or FileAccess.get_size(_incoming) != length:
		_finish_startup_recovery("download_failed")
		return
	_start_pinned_hash(_incoming, {"startup": true})

func _finish_startup_recovery(result: String) -> void:
	if _startup_download != null:
		_startup_download.cancel_request()
		_startup_download.queue_free()
		_startup_download = null
	_release_part()
	STARTUP_BAKES.refresh_published(root)
	_startup_downloads.clear()
	_startup_recovery = false
	BOOT_LOG.mark("startup_recovery", {"result": result})
	_close_installer()
	_start_cooked_feedback()

## Opens the installer from the settings screen so a newer add-on ZIP
## (for example a rebuilt twilight523-addon-ui.zip) can replace the installed
## one. Only possible once the pack itself is installed.
func open_addon_installer() -> bool:
	if _layer != null: return false
	if not configured:
		# Not connected: the same screen installs (or reinstalls) the pack parts.
		_show_installer()
		_later.text = "닫기"
		_later.visible = true
		if not problem.is_empty(): _status.text = "원본 리소스 팩 연결 실패: %s\n\n%s" % [problem, _waiting_text()]
		return true
	_show_installer()
	_later.text = "닫기"
	_later.visible = true
	_status.text = "새 추가 리소스(twilight523-addon-ui.zip 등)를 선택하세요.\n설치한 뒤 앱을 다시 실행하면 적용됩니다."
	return true

## True while the install screen is open (the title screen ignores touches).
func installer_open() -> bool:
	return _layer != null

func _close_installer() -> void:
	if _layer != null: _layer.queue_free()
	_layer = null
	if not _actor_pack_needed(): get_tree().paused = false
	# "나중에" on the add-on prompt starts the game with the pack connected:
	# the optional combat feedback sidecar still applies to it.
	_start_cooked_feedback()

func _state() -> Dictionary:
	if not FileAccess.file_exists(root.path_join("installed_parts.json")): return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(root.path_join("installed_parts.json")))
	if not value is Dictionary or not _sha(value.get("pack_id")) or not value.get("done") is Array: return {}
	# JSON numbers come back as floats; part numbers are compared as ints.
	var done: Array = []
	for part: Variant in value.done:
		if (part is int or part is float) and not done.has(int(part)): done.append(int(part))
	return {"pack_id":value.pack_id,"parts":int(value.get("parts",0)),"done":done}

func _save_state(value: Dictionary) -> void:
	var file := FileAccess.open(root.path_join("installed_parts.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(value))
		file.close()

func _waiting_text() -> String:
	if addon_needed:
		var names: Array[String] = []
		var files: Array[String] = []
		for section: String in _missing:
			names.append(str(ADDON_NAMES[section]))
			if not files.has(str(ADDON_FILES[section])): files.append(str(ADDON_FILES[section]))
		return "원본 리소스 팩은 설치되어 있습니다.\n추가 리소스가 더 필요합니다: %s\n%s 을(를) 선택하세요.\n(조각을 다시 받을 필요는 없습니다)" % [", ".join(names), ", ".join(files)]
	var state: Dictionary = _state()
	var parts := int(state.get("parts", 0))
	var installed: int = state.get("done", []).size()
	if parts > 0:
		if installed >= parts:
			return "원본 리소스 팩 설치 기록: %d / %d 조각 완료." % [installed, parts]
		return "원본 리소스 팩 설치 중: %d / %d 조각 완료.\n남은 조각(twilight523-resources-*.zip)을 선택하세요." % [installed, parts]
	return "게임을 시작하려면 원본 리소스 팩이 필요합니다.\ntwilight523-resources-*.zip 조각을 모두 선택하세요.\n(한 번에 여러 개, 또는 하나씩 선택할 수 있습니다)"

func _queue_parts(paths: PackedStringArray) -> void:
	for path: String in paths: _queue.append(path)
	_choose.disabled = true
	_later.disabled = true
	DirAccess.make_dir_recursive_absolute(root)
	_next_part()

## Include only reproducible installer facts, never the selected SAF URI.
func _fail_startup_pack(stage: String, reason: String, length: int, sha: String = "") -> void:
	var descriptions := {
		"source_unconfigured": "원본 리소스가 연결되지 않았습니다.",
		"source_mismatch": "선택한 원본 리소스와 준비팩의 원본 구성이 다릅니다.",
		"receipt_unavailable": "현재 실행 빌드에서 이 원본 구성의 준비팩 승인 목록을 찾지 못했습니다.",
		"archive_size_mismatch": "선택한 ZIP의 크기가 승인 목록과 다릅니다.",
		"archive_sha_mismatch": "선택한 ZIP의 SHA-256이 승인 목록과 다릅니다.",
		"archive_open_failed": "검증한 ZIP을 다시 열 수 없습니다.",
		"archive_index_invalid": "ZIP 안의 시작 데이터 목록을 검증하지 못했습니다.",
		"install_directory_failed": "시작 데이터 설치 폴더를 만들지 못했습니다."
	}
	var updater := get_node_or_null("/root/Updater")
	var base_version := str(updater.builtin.get("version_name", "?")) if updater != null else "?"
	var active_version := str(updater.version_name()) if updater != null else "?"
	var source := startup_source_key.left(8) if not startup_source_key.is_empty() else "-"
	var detail := "APK %s / 실행 %s · 원본 %s · %d bytes · %s/%s" % [
		base_version, active_version, source, length, stage, reason]
	print("STARTUP_PACK_REJECT ", JSON.stringify({"apk":base_version,"active":active_version,
		"source":source,"bytes":length,"hash_prefix":sha.left(12),"stage":stage,"reason":reason}))
	_fail_part(str(descriptions.get(reason, "시작 데이터 팩을 설치할 수 없습니다.")) + "\n" + detail)

func _fail_part(message: String) -> void:
	if _startup_recovery:
		_finish_startup_recovery("archive_failed")
		return
	_release_part()
	_queue.clear()
	set_process(false)
	_status.text = message + "\n\n" + _waiting_text()
	_choose.disabled = false
	_later.disabled = false

## A mounted pack stays mapped until restart; later parts replace its names.
## Its local copy is no longer read and is removed.
func _release_part() -> void:
	_mounted = false
	_cooked = false
	if _startup_install != null: _startup_install.close()
	_startup_install = null
	_hash_file = null
	_hash_context = null
	_copy_source = null
	if _copy_target != null: _copy_target.close()
	_copy_target = null
	set_process(false)
	if not _incoming.is_empty() and FileAccess.file_exists(_incoming): DirAccess.remove_absolute(_incoming)
	_incoming = ""

func _next_part() -> void:
	if _queue.is_empty():
		_finish_or_wait()
		return
	# Like ActorPack, the picked file (often a content URI) is first copied into
	# app storage; the ZIP is then read and mounted from a plain local file.
	var picked: String = _queue.pop_front()
	_copy_source = FileAccess.open(picked, FileAccess.READ)
	if _copy_source == null:
		_fail_part("파일을 열 수 없습니다 (%s): %s" % [error_string(FileAccess.get_open_error()), picked.get_file()])
		return
	_copy_name = picked.get_file()
	_incoming_serial += 1
	_incoming = root.path_join("incoming-%d.zip" % _incoming_serial)
	_copy_target = FileAccess.open(_incoming, FileAccess.WRITE)
	if _copy_target == null:
		_copy_source = null
		_fail_part("앱 저장소에 쓸 수 없습니다 (저장 공간을 확인하세요).")
		return
	_copy_total = int(_copy_source.get_length())
	_copied = 0
	set_process(true)

func _copy_step() -> void:
	var chunk: PackedByteArray = _copy_source.get_buffer(mini(COPY_CHUNK, _copy_total - _copied))
	_copy_target.store_buffer(chunk)
	_copied += chunk.size()
	_status.text = "조각 가져오는 중 (%s): %d / %d MB" % [_copy_name, _copied >> 20, _copy_total >> 20]
	if not chunk.is_empty() and _copied < _copy_total: return
	var complete: bool = _copied == _copy_total and _copy_target.get_error() == OK
	_copy_source = null
	_copy_target.close()
	_copy_target = null
	set_process(false)
	if not complete:
		_fail_part("조각을 가져오지 못했습니다. 저장 공간을 확인하세요: " + _copy_name)
		return
	_open_part(_incoming)

func _open_part(path: String) -> void:
	var reader := ZIPReader.new()
	if reader.open(path) != OK:
		_fail_part("ZIP을 열 수 없습니다: " + _copy_name)
		return
	if reader.file_exists(STARTUP_BAKES.INDEX):
		reader.close()
		var length := FileAccess.get_size(path)
		if STARTUP_BAKES.installation_pin(startup_source_key, length).is_empty():
			_fail_startup_pack("before_sha", STARTUP_BAKES.installation_preflight_issue(startup_source_key), length)
			return
		_start_pinned_hash(path, {"startup":true})
		return
	if not reader.file_exists(PREFIX + PART_INDEX):
		reader.close()
		_fail_part("TWILIGHT 리소스 팩 조각이 아닙니다: " + _copy_name)
		return
	var index: Variant = JSON.parse_string(reader.read_file(PREFIX + PART_INDEX).get_string_from_utf8())
	_descriptor_bytes = reader.read_file(PREFIX + DESCRIPTOR_MEMBER) if reader.file_exists(PREFIX + DESCRIPTOR_MEMBER) else PackedByteArray()
	var addon_bytes: PackedByteArray = reader.read_file(PREFIX + ADDON_DESCRIPTOR) if reader.file_exists(PREFIX + ADDON_DESCRIPTOR) else PackedByteArray()
	reader.close()
	if not index is Dictionary or index.get("schema") != PART_SCHEMA or not _sha(index.get("pack_id")) or not index.get("members") is Array \
			or not (index.get("part") is float or index.get("part") is int) or not (index.get("parts") is float or index.get("parts") is int) \
			or int(index.part) < 1 or int(index.part) > int(index.parts):
		_fail_part("리소스 팩 조각 정보가 다릅니다: " + _copy_name)
		return
	if index.get("cooked") == true:
		# Never part of the original pack's state; pinned SHA-256 first.
		_start_pinned_hash(path, index)
		return
	if index.get("addon") == true:
		# An add-on never touches the installed pack's parts or descriptor.
		var addon: Dictionary = read_addon(addon_bytes, index)
		if addon.is_empty():
			_fail_part("추가 리소스 정보가 다릅니다: " + _copy_name)
			return
		if addon.sections.has(SMELT.SECTION):
			if not install_smelt_sidecar(path,root):
				_fail_part("원본 제련 추가 리소스가 손상되었습니다. 기존 데이터는 보존합니다.")
				return
			_addon=addon
			_finish_addon()
			return
		if not ProjectSettings.load_resource_pack(path, true):
			_fail_part("추가 리소스를 읽을 수 없습니다: " + _copy_name)
			return
		_addon = addon
		_mounted = true
		_index = index
		_cursor = 0
		set_process(true)
		return
	var state: Dictionary = _state()
	if state.get("pack_id") != index.pack_id:
		# A different pack replaces the active one; its descriptor goes first.
		if FileAccess.file_exists(root.path_join(DESCRIPTOR_MEMBER)): DirAccess.remove_absolute(root.path_join(DESCRIPTOR_MEMBER))
		state = {"pack_id":index.pack_id,"parts":int(index.parts),"done":[]}
		_save_state(state)
	if state.done.has(int(index.part)):
		_release_part()
		_next_part()
		return
	# Names are unique across one pack's parts; the folder exists only in parts.
	if not ProjectSettings.load_resource_pack(path, true):
		_fail_part("조각을 읽을 수 없습니다: " + _copy_name)
		return
	_mounted = true
	_index = index
	_cursor = 0
	set_process(true)

func _process(_delta: float) -> void:
	if _copy_source != null:
		_copy_step()
		return
	if _hash_file != null:
		_hash_step()
		return
	if _startup_install != null:
		_startup_install.advance()
		if not _startup_install.problem.is_empty():
			_fail_part("시작 데이터 팩을 설치하지 못했습니다: " + _startup_install.problem)
		elif _startup_install.done:
			_release_part()
			if _startup_recovery:
				if _startup_downloads.is_empty(): _finish_startup_recovery("complete")
				else: _request_startup_part()
			elif not _queue.is_empty():
				_next_part()
			else:
				_status.text = "시작 데이터 팩 설치 완료.\n앱을 완전히 닫고 다시 실행하세요."
				_offer_quit()
		else:
			_status.text = _startup_install.progress_text()
		return
	if not _verify.is_empty():
		_verify_step()
		return
	if not _mounted: return
	var started: int = Time.get_ticks_msec()
	var members: Array = _index.members
	while _cursor < members.size() and Time.get_ticks_msec() - started < FRAME_BUDGET_MSEC:
		var entry: Variant = members[_cursor]
		if not entry is Array or entry.size() != 2 or not _safe_relative(entry[0]):
			_fail_part("리소스 팩 조각의 파일 목록이 잘못되었습니다.")
			return
		if _index.get("addon",false) and str(entry[0]).begins_with(SMELT.SECTION+"/"):
			_fail_part("원본 제련 파일은 검증된 전용 추가 리소스로만 설치할 수 있습니다.")
			return
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(MOUNT + str(entry[0]))
		if bytes.size() != int(entry[1]):
			_fail_part("조각의 파일이 손상되었습니다: " + str(entry[0]))
			return
		var target: String = root.path_join(entry[0])
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null:
			_fail_part("앱 저장소에 쓸 수 없습니다 (저장 공간을 확인하세요).")
			return
		file.store_buffer(bytes)
		file.close()
		_cursor += 1
	_status.text = "%d / %d 조각 설치 중: %d / %d 파일" % [int(_index.part), int(_index.parts), _cursor, members.size()]
	if _cursor < members.size(): return
	if _cooked:
		_finish_cooked()
		return
	if _index.get("addon") == true:
		_finish_addon()
		return
	if int(_index.part) == 1:
		if _descriptor_bytes.is_empty():
			_fail_part("1번 조각에 팩 설명 파일이 없습니다.")
			return
		var pending := FileAccess.open(root.path_join("source523_pack.pending.json"), FileAccess.WRITE)
		if pending == null:
			_fail_part("앱 저장소에 쓸 수 없습니다.")
			return
		pending.store_buffer(_descriptor_bytes)
		pending.close()
	_release_part()
	var state: Dictionary = _state()
	state.done.append(int(_index.part))
	_save_state(state)
	_next_part()

## The add-on descriptor when it belongs to `index` and names only known,
## pinned sections; else {}.
static func read_addon(bytes: PackedByteArray, index: Dictionary) -> Dictionary:
	if bytes.is_empty() or bytes.size() > 256 * 1024: return {}
	var value: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not value is Dictionary or value.get("schema") != ADDON_SCHEMA or value.get("cumulative_version") != 523 or value.get("addon_id") != index.get("pack_id"): return {}
	if not value.get("sections") is Dictionary or value.sections.is_empty(): return {}
	for section: Variant in value.sections:
		var entry: Variant = value.sections[section]
		if not section in ADDON_SECTIONS or not entry is Dictionary or not _safe_relative(entry.get("root")) or not _sha(entry.get("manifest_sha256")): return {}
		if entry.get("manifest") != str(entry.root) + "/" + str(SECTIONS[section]): return {}
		if section == "world_links" and str(entry.manifest_sha256).to_lower() != world_links_sha: return {}
		if section == SMELT.SECTION:
			var members:Variant=index.get("members")
			if not SMELT.selection_valid(entry) or value.sections.size()!=1 or not members is Array or members.size()!=1:return {}
			var item:Variant=members[0]
			if not item is Array or item.size()!=2 or item[0]!=SMELT.SECTION+"/"+SMELT.MEMBER or item[1]!=SMELT.BYTES:return {}
	return value

## This small, byte-pinned sidecar is installed without mounting its ZIP as
## a resource pack; no code, extra entry or failed candidate reaches the app.
static func install_smelt_sidecar(path:String,base:String)->bool:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()!=SMELT.ADDON_BYTES:return false
	file.close()
	if FileAccess.get_sha256(path)!=SMELT.ADDON_SHA:return false
	var member:String=PREFIX+SMELT.SECTION+"/"+SMELT.MEMBER
	var zip:=ZIPReader.new()
	if zip.open(path)!=OK:return false
	var files:=zip.get_files()
	if files.size()!=3 or not files.has(PREFIX+PART_INDEX) or not files.has(PREFIX+ADDON_DESCRIPTOR) or not files.has(member):
		zip.close();return false
	# The exact whole ZIP pin above fixes both the stored member and its size.
	var bytes:PackedByteArray=zip.read_file(member)
	zip.close()
	if not SMELT.verifies(bytes):return false
	var target:String=base.path_join(SMELT.SECTION).path_join(SMELT.MEMBER)
	if DirAccess.make_dir_recursive_absolute(target.get_base_dir())!=OK:return false
	var pending:String=target+".pending"
	var output:=FileAccess.open(pending,FileAccess.WRITE)
	if output==null:return false
	output.store_buffer(bytes);output.flush()
	var status:Error=output.get_error()
	output.close()
	return status==OK and DirAccess.rename_absolute(pending,target)==OK

func _finish_addon() -> void:
	var addon: Dictionary = _addon
	_addon = {}
	_release_part()
	for section: String in addon.sections:
		var entry: Dictionary = addon.sections[section]
		if FileAccess.get_sha256(root.path_join(entry.manifest)) != str(entry.manifest_sha256).to_lower():
			_fail_part("설치한 추가 리소스가 설명과 다릅니다: " + section)
			return
	if not record_addon_sections(root,addon.sections):
		_fail_part("추가 리소스 기록을 저장하지 못했습니다.")
		return
	for section: String in addon.sections: _missing.erase(section)
	addon_needed = not _missing.is_empty()
	if not _queue.is_empty():
		_next_part()
		return
	if addon_needed:
		# Another add-on is still missing: ask for it now; restart after it.
		_status.text = "추가 리소스 설치 완료.\n\n" + _waiting_text()
		_choose.disabled = false
		# What was just installed takes effect after a restart.
		_later.text = "앱 닫기 (나머지는 나중에)"
		_later.disabled = false
		for connection: Dictionary in _later.pressed.get_connections():
			_later.pressed.disconnect(connection.callable)
		_later.pressed.connect(func() -> void: get_tree().quit())
		return
	_status.text = "추가 리소스 설치 완료.\n앱을 완전히 닫고 다시 실행하세요.\n(설치에 쓴 zip은 지워도 됩니다)"
	_offer_quit()

static func record_addon_sections(base:String,sections:Dictionary)->bool:
	var merged: Dictionary = {}
	var current: Variant = JSON.parse_string(FileAccess.get_file_as_string(base.path_join(ADDONS))) if FileAccess.file_exists(base.path_join(ADDONS)) else {}
	if current is Dictionary: merged = current
	for section: String in sections: merged[section] = sections[section]
	var pending_path:String=base.path_join(ADDONS+".pending")
	var pending:=FileAccess.open(pending_path,FileAccess.WRITE)
	if pending==null:return false
	pending.store_string(JSON.stringify(merged, "\t", true))
	pending.flush()
	var status:Error=pending.get_error()
	pending.close()
	return status==OK and DirAccess.rename_absolute(pending_path,base.path_join(ADDONS))==OK

func _finish_cooked() -> void:
	var index: Dictionary = _index
	_release_part()
	var state: Dictionary = record_cooked_part(root, index)
	if state.is_empty():
		_fail_part("변환 액터 팩 기록을 저장하지 못했습니다.")
		return
	if not _queue.is_empty():
		_next_part()
		return
	if state.get("complete") != true:
		_status.text = "변환 액터 팩 %d / %d 조각 설치됨.\n남은 twilight523-cooked-*.zip 조각을 선택하세요." % [state.done.size(), int(state.parts)]
		_choose.disabled = false
		_later.disabled = false
		return
	_status.text = "변환 액터 팩 설치 완료.\n앱을 완전히 닫고 다시 실행하세요.\n(설치에 쓴 zip은 지워도 됩니다)"
	_offer_quit()

func _offer_quit() -> void:
	_choose.text = "앱 닫기"
	_choose.disabled = false
	_later.visible = false
	for connection: Dictionary in _choose.pressed.get_connections():
		_choose.pressed.disconnect(connection.callable)
	_choose.pressed.connect(func() -> void: get_tree().quit())

func _finish_or_wait() -> void:
	var state: Dictionary = _state()
	if state.get("done", []).size() < int(state.get("parts", 0)) or not FileAccess.file_exists(root.path_join("source523_pack.pending.json")):
		_status.text = _waiting_text()
		_choose.disabled = false
		_later.disabled = false
		return
	var read: Dictionary = read_descriptor(root.path_join("source523_pack.pending.json"), tables_sha)
	if not read.ok or read.descriptor.pack_id != state.pack_id:
		_fail_part("팩 설명 파일이 조각과 맞지 않습니다.")
		return
	_verify = [["tables", read.descriptor.tables.path, tables_sha]]
	for section: String in SECTIONS:
		if read.descriptor.has(section):
			_verify.append([section, read.descriptor[section].manifest, read.descriptor[section].manifest_sha256])
	_status.text = "설치한 원본 확인 중..."
	set_process(true)

func _verify_step() -> void:
	var item: Array = _verify.pop_front()
	if FileAccess.get_sha256(root.path_join(item[1])) != str(item[2]).to_lower():
		_verify.clear()
		set_process(false)
		_fail_part("설치한 원본이 팩 설명과 다릅니다: " + str(item[0]))
		return
	if not _verify.is_empty(): return
	set_process(false)
	DirAccess.rename_absolute(root.path_join("source523_pack.pending.json"), root.path_join(DESCRIPTOR_MEMBER))
	_status.text = "원본 리소스 팩 설치 완료.\n앱을 완전히 닫고 다시 실행하세요.\n(설치에 쓴 zip 조각은 지워도 됩니다)"
	_offer_quit()
