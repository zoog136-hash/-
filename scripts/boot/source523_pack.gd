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
## Original lobby Spine pack and guardian glow atlas, pinned by their readers.
const LOBBY := preload("res://scripts/characters/lobby_pack_installer.gd")
const GUARDIAN_INDEX := preload("res://data/growth/guardian_media.json")
const GUARDIAN_PAGE := "UI/UI_Resource/Atlas_Z_Fx_Seet_Skilltree_EnchantActive.png"
## Presentation-only sections: no startup bake reads them.
const PRESENTATION_SECTIONS := ["lobby","guardian523"]
const SECTIONS := {"bank":"manifest.json","images":"manifest.json","maps":"source523.json","tiles":"tilepack523.json","ui":"original_ui.json","ui_icons":"icon-selection.json","world_links":"manifest.json","world_map":"contract.json","equipment_smelt":"smelt.json","equipment523":"rules.json","lobby":"original_ui.json","guardian523":GUARDIAN_PAGE}
## Add-ons extend an installed pack without reinstalling its parts.
const ADDON_SCHEMA := "twilight-client523-resource-addon-v1"
## Incremental add-on for one game pack (tools/pack/make_addon_pack.py).
const ADDON_V2_SCHEMA := "twilight-game-addon-v2"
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
## Game pack (tools/pack/build_game_pack.py): one set of parts carrying the
## originals, add-on sections, cooked actors, the combat feedback files and
## the startup seeds. Nothing is downloaded at run time.
const GAME_SCHEMA := "twilight-game-pack-v1"
const INSTALL_ROWS := "install_rows"
const USER_GC = preload("res://scripts/boot/user_data_gc.gd")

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
## Files the part being extracted made where none was: a part that runs out of
## storage takes them away again.
var _created := PackedStringArray()
## Game pack parts: "path\tbytes\tsha256\n" rows of the verified cooked
## members of the part being extracted (see tools/pack/build_game_pack.py).
var _rows := PackedByteArray()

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
		if section == "lobby" and str(entry.manifest_sha256).to_lower() != LOBBY.MANIFEST_SHA: return {"ok":false,"reason":"source523_pack_lobby_pin"}
		if section == "guardian523" and str(entry.manifest_sha256).to_lower() != str(GUARDIAN_INDEX.data.members[GUARDIAN_PAGE].sha256): return {"ok":false,"reason":"source523_pack_guardian_pin"}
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

## The selected entry of `section`. An add-on section recorded for this exact
## game pack (a v2 add-on, bound by its pack_id) replaces the pack's own one,
## so a later add-on can carry a newer UI for an installed pack. Any other
## add-on entry (v1, or recorded for another pack) only fills a gap.
static func section_of(descriptor: Dictionary, addons: Dictionary, section: String) -> Variant:
	var added: Variant = addons.get(section)
	if added is Dictionary and _sha(descriptor.get("pack_id")) and str(added.get("pack_id", "")) == str(descriptor.pack_id): return added
	return descriptor.get(section, added)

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
	var ui: Variant = section_of(descriptor, addons, "ui")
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
	# Equipment five-systems rules and effects the game pack built from the
	# original tables (scripts/equipment523/pack_store.gd verifies the bytes).
	if descriptor.has("equipment523"): environment["TWILIGHT_EQUIPMENT523_PACK"] = base.path_join(descriptor.equipment523.root)
	# Original lobby Spine (lobby_source_selection.gd reads this pair) and the
	# guardian glow atlas (guardian_media.gd); both readers verify the bytes.
	if descriptor.has("lobby"):
		environment["TWILIGHT_SOURCE_LOBBY"] = base.path_join(descriptor.lobby.root)
		environment["TWILIGHT_SOURCE_LOBBY_SHA256"] = str(descriptor.lobby.manifest_sha256).to_lower()
	if descriptor.has("guardian523"): environment["TWILIGHT_GUARDIAN523_PACK"] = base.path_join(descriptor.guardian523.root)
	var smelt:Variant=section_of(descriptor,addons,SMELT.SECTION)
	if smelt is Dictionary and SMELT.selection_valid(smelt):environment[SMELT.ENV]=base.path_join(smelt.manifest)
	var bank: Dictionary = {"schema":1,"enabled":true,"source_snapshot":"patch523","tables_zip":tables,
		"manifest_path":base.path_join(descriptor.bank.manifest),"manifest_sha256":str(descriptor.bank.manifest_sha256).to_lower()}
	var maps: Dictionary = {"raw_root":base.path_join(descriptor.maps.root),"tile_root":base.path_join(descriptor.tiles.root),
		"source_manifest_sha256":str(descriptor.maps.manifest_sha256).to_lower(),"tile_manifest_sha256":str(descriptor.tiles.manifest_sha256).to_lower()}
	var result: Dictionary = {"environment":environment,"bank":bank,"maps":maps,"start_land_id":int(descriptor.get("start_land_id",4)),"tables":tables}
	var world_map: Variant = section_of(descriptor, addons, "world_map")
	if world_map is Dictionary: result["world_map"] = {"contract_path":base.path_join(world_map.manifest),"contract_sha256":str(world_map.manifest_sha256).to_lower()}
	var links: Variant = section_of(descriptor, addons, "world_links")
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
	# Every start comes here: a file that says the same is not written again.
	var map_text: String = config.encode_to_text()
	if FileAccess.get_file_as_string(MAP_SETTINGS) != map_text and preload("res://scripts/skills/save_file_writer.gd").write_text(MAP_SETTINGS, map_text) != OK: return {"ok":false,"reason":"source523_pack_map_settings_unwritable"}
	if selected.has("world_map"):
		# A world map that cannot be selected leaves the rest of the pack working.
		var written: Dictionary = write_world_map(selected.world_map)
		if not written.ok: push_warning("원작 월드맵을 연결하지 못했습니다: " + str(written.reason))
	if selected.has("definitions"):
		var stored: Dictionary = DEFINITIONS.read()
		if not stored.get("ok", false) or not stored.get("configured", false) or stored.get("directory") != selected.definitions.directory:
			if DEFINITIONS.write(selected.definitions.directory, selected.definitions.manifest_sha256) != OK: return {"ok":false,"reason":"source523_pack_definitions_unwritable"}
	for copy_path: String in TABLE_COPIES:
		if not link_tables(selected.tables, copy_path): return {"ok":false,"reason":"source523_pack_table_copy_failed"}
	return {"ok":true}

## The older fixed-path readers get the installed tables ZIP through a link
## (one 25 MB file instead of four more copies); a copy only where the storage
## cannot link. An existing file of the exact size is kept.
static func link_tables(tables: String, copy_path: String) -> bool:
	var existing := FileAccess.open(copy_path, FileAccess.READ)
	if existing != null and existing.get_length() == TABLES_BYTES:
		existing.close()
		return true
	existing = null
	var target: String = ProjectSettings.globalize_path(copy_path)
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	if FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target): DirAccess.remove_absolute(target)
	var directory := DirAccess.open(target.get_base_dir())
	if directory != null and directory.create_link(ProjectSettings.globalize_path(tables), target) == OK and FileAccess.get_size(target) == TABLES_BYTES:
		return true
	if directory != null and directory.is_link(target): DirAccess.remove_absolute(target)
	return DirAccess.copy_absolute(tables, copy_path) == OK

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
		if section in PRESENTATION_SECTIONS: continue
		var selected: Variant = section_of(descriptor, addons, section)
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
		if STARTUP_CARRY.awaiting_addon: BOOT_LOG.mark("startup_addon_missing", {"carried": carried})
		if not STARTUP_CARRY.rejected_receipt.is_empty(): BOOT_LOG.mark("startup_receipt_rejected", {"tag": STARTUP_CARRY.rejected_receipt})
		if exported_install():
			var keep := PackedStringArray()
			for row: Dictionary in STARTUP_BAKES.build_pins(startup_source_key): keep.append(str(row.get("index_sha256", "")))
			USER_GC.run(root, "boot", keep)
	if needed or addon_needed: _show_installer.call_deferred()
	elif _failed_on_device(): _show_failure.call_deferred()
	elif configured and _requested_root().is_empty(): _start_cooked_feedback.call_deferred()

## The r6 combat feedback files (every weapon's critical effect except Axe,
## DoubleSword and Claw, plus the shared original Critical) come inside the
## game pack. Nothing is downloaded: this only checks the installed files.
## Last check result this run ("" before the first check).
var cooked_feedback_result: String = ""

## Checks the installed feedback files once per run (world.gd asks again when
## a critical effect is missing; the answer does not change within a run).
## The app's own install (not a desktop --source523-pack run or a test).
func exported_install() -> bool:
	return OS.has_feature("template") and _requested_root().is_empty()

func _start_cooked_feedback() -> void:
	if not configured or not cooked_feedback_result.is_empty(): return
	cooked_feedback_result = COOKED_FEEDBACK.admit(root, _configured_bank_sha)

## Kept for world.gd: the feedback files matter on the cooked-only Android path.
func cooked_feedback_eligible_host() -> bool:
	return OS.has_feature("android")

static func cooked_feedback_status_line(result: String) -> String:
	match result:
		"installed", "verified_existing": return "전투 효과 보충 파일: 설치됨 (%s)" % COOKED_FEEDBACK.ARCHIVE_SHA.left(8)
		"": return "전투 효과 보충 파일: 확인 전"
		"missing": return "전투 효과 보충 파일: 없음 → 게임 팩 조각을 다시 선택해 설치"
		"ineligible": return "전투 효과 보충 파일: 사용 안 함 (변환 액터 팩 r6 필요)"
	return "전투 효과 보충 파일: %s" % result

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
		var entry: Variant = section_of(read.descriptor, addons, section) if read.ok else addons.get(section)
		if section==SMELT.SECTION and entry is Dictionary and not _smelt_file_intact(base.path_join(entry.manifest)):
			lines.append("%s: 파일 누락/손상 → %s 다시 설치" % [ADDON_NAMES[section],ADDON_FILES[section]])
		elif entry is Dictionary: lines.append("%s: 설치됨 (%s)" % [ADDON_NAMES[section], str(entry.manifest_sha256).left(8)])
		elif section in OPTIONAL_ADDONS:lines.append("%s: 선택 설치 → %s" % [ADDON_NAMES[section],ADDON_FILES[section]])
		else: lines.append("%s: 없음 → %s 설치 필요" % [ADDON_NAMES[section], ADDON_FILES[section]])
	lines.append(cooked_status_line(cooked_state(root)))
	if cooked_feedback_eligible_host() and configured: lines.append(cooked_feedback_status_line(cooked_feedback_result))
	return lines

## The status lines a player has to know, as a phone shows them: which game data
## is missing or damaged. The status line itself (pack, ZIP and file names) is
## developer text that the release filter drops.
const PROBLEM_WORDS: Array[String] = ["설치 필요", "실패", "손상", "설치 안 됨", ": 없음 → 게임 팩"]
const PROBLEM_NAMES := {"원본 리소스 팩":"게임", "523 맵 이동 정의":"맵 이동", "원작 메인 화면(UI)":"메인 화면", "원작 월드맵":"월드맵", "원본 장비 제련":"장비 제련", "전투 효과 보충 파일":"전투 효과"}
static func problem_lines(lines: PackedStringArray) -> PackedStringArray:
	var result := PackedStringArray()
	for line: String in lines:
		for word: String in PROBLEM_WORDS:
			if not line.contains(word): continue
			result.append("%s 자료가 없거나 손상되었습니다." % PROBLEM_NAMES.get(line.get_slice(":", 0), "일부 게임"))
			break
	return result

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

func _show_installer() -> void:
	get_tree().paused = true
	_layer = CanvasLayer.new()
	_layer.layer = 127
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(_layer)
	var box: VBoxContainer = STYLE.installer_frame(_layer)
	box.add_child(STYLE.label("원본 리소스 팩 설치", 26, STYLE.GOLD))
	_status = STYLE.label("", 20)
	box.add_child(_status)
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
	_resume_interrupted_install.call_deferred()

## Device 2026-12-11 (523.1714/1719): every part recorded but the app closed
## during "설치한 원본 확인 중..." leaves the pending descriptor and no active
## one, and the check only ran again when a part was picked. Opening the
## installer now resumes it; nothing is reinstalled.
func _interrupted_install() -> bool:
	var state: Dictionary = _state()
	var parts: int = int(state.get("parts", 0))
	return parts > 0 and state.get("done", []).size() >= parts and FileAccess.file_exists(root.path_join("source523_pack.pending.json")) \
		and _installed_pack_id() != str(state.get("pack_id", ""))

func _resume_interrupted_install() -> void:
	if _layer == null or is_processing() or _mounted or _copy_source != null or not _queue.is_empty() or not _verify.is_empty() or not _interrupted_install(): return
	_choose.disabled = true
	_later.disabled = true
	_finish_or_wait()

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

func _state() -> Dictionary:
	if not FileAccess.file_exists(root.path_join("installed_parts.json")): return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(root.path_join("installed_parts.json")))
	if not value is Dictionary or not _sha(value.get("pack_id")) or not value.get("done") is Array: return {}
	# JSON numbers come back as floats; part numbers are compared as ints.
	var done: Array = []
	for part: Variant in value.done:
		if (part is int or part is float) and not done.has(int(part)): done.append(int(part))
	return {"pack_id":value.pack_id,"parts":int(value.get("parts",0)),"done":done}

## False when it could not be stored: the parts recorded before stay recorded,
## and the install stops instead of going on without its record.
func _save_state(value: Dictionary) -> bool:
	if preload("res://scripts/skills/save_file_writer.gd").write_text(root.path_join("installed_parts.json"), JSON.stringify(value)) == OK: return true
	_fail_part("설치 기록을 저장하지 못했습니다.\n저장 공간을 비운 뒤 같은 파일을 다시 선택하세요. 이미 설치된 조각은 그대로입니다.")
	return false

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
		return "원본 리소스 팩 설치 중: %d / %d 조각 완료.\n남은 조각(%s)을 선택하세요." % [installed, parts, PART_FILES]
	return "게임을 시작하려면 원본 리소스 팩이 필요합니다.\n%s 조각을 모두 선택하세요.\n(한 번에 여러 개, 또는 하나씩 선택할 수 있습니다)" % PART_FILES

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

## The game pack's part files (tools/pack/build_game_pack.py names them
## twilight523-game-<pack>-<n>of<N>.zip).
const PART_FILES := "twilight523-game-*.zip"

## A member of the part being installed did not match its index: name the
## part (n / N from its own index, and the picked file name) so the player
## downloads that one ZIP again; parts already installed are kept.
func _damaged_part_text(member: String, check: String) -> String:
	var part: int = int(_index.get("part", 0))
	var parts: int = int(_index.get("parts", 0))
	var which: String = ("%d / %d 조각" % [part, parts]) if part > 0 and parts > 0 else "조각"
	if not _copy_name.is_empty(): which += " (%s)" % _copy_name
	return "%s의 파일이 손상되었습니다 (%s): %s\n이 ZIP 파일을 다시 받아 선택하세요. 이미 설치된 조각은 그대로 유지됩니다." % [which, check, member]

## Left free on top of what an install writes.
const SPACE_MARGIN: int = 32 << 20
const FILE_BLOCK: int = 4096
## Tests set a limit here; -1 asks the device.
var space_left_override: int = -1

## Free bytes in the app's storage, -1 when the device does not tell (a full
## one also answers 0: then the check after each write decides).
func _space_left() -> int:
	if space_left_override >= 0: return space_left_override
	var directory := DirAccess.open(root)
	var left: int = directory.get_space_left() if directory != null else 0
	return left if left > 0 else -1

static func _blocks(size: int) -> int:
	return ceili(float(maxi(size, 0)) / FILE_BLOCK) * FILE_BLOCK

## What a part's members (and a game pack part's copies) add to `base`. A file
## that is there already gives its own space back; "" counts every file as new.
static func install_bytes(base: String, index: Dictionary) -> int:
	var total: int = 0
	var sizes: Dictionary = {}
	var copies: Array = index.copies if index.get("copies") is Array else []
	for entry: Variant in index.members:
		if not entry is Array or entry.size() < 2 or not (entry[1] is int or entry[1] is float): continue
		if not copies.is_empty(): sizes[entry[0]] = int(entry[1])
		total += _added_bytes(base, str(entry[0]), int(entry[1]))
	for row: Variant in copies:
		if row is Array and row.size() == 2 and sizes.has(row[1]): total += _added_bytes(base, str(row[0]), sizes[row[1]])
	return total

static func _added_bytes(base: String, member: String, size: int) -> int:
	if base.is_empty() or not _safe_relative(member): return _blocks(size)
	var path: String = base.path_join(member)
	return _blocks(size) - (_blocks(FileAccess.get_size(path)) if FileAccess.file_exists(path) else 0)

static func _size_text(bytes: int) -> String:
	return "%.1f GB" % (ceilf(bytes / 1.0e8) / 10.0) if bytes >= 1_000_000_000 else "%d MB" % ceili(maxi(bytes, 0) / 1.0e6)

func _undo_created() -> void:
	for path: String in _created: DirAccess.remove_absolute(path)
	_created.clear()

func _fail_space(needed_bytes: int) -> void:
	_release_part() # The picked copy gives its space back first.
	var left: int = _space_left()
	if left >= needed_bytes + SPACE_MARGIN:
		_fail_part("앱 저장소에 쓸 수 없습니다: %s\n앱을 다시 실행한 뒤 같은 파일을 선택하세요. 이미 설치된 리소스는 그대로입니다." % _copy_name)
		return
	_fail_part("저장 공간이 부족해 설치하지 못했습니다: %s\n필요한 빈 공간: %s 이상%s\n공간을 비운 뒤 같은 파일을 다시 선택하세요. 이미 설치된 리소스는 그대로입니다." % [
		_copy_name, _size_text(needed_bytes + SPACE_MARGIN), "" if left < 0 else " (지금 남은 공간: %s)" % _size_text(left)])

## True when the whole file is in place. A write that runs out of storage is
## seen only by the size after closing. A file that was there keeps its bytes
## until the new one is complete.
func _store_member(target: String, bytes: PackedByteArray) -> bool:
	var existed: bool = FileAccess.file_exists(target)
	var path: String = target + ".installing" if existed else target
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return false
	if not existed: _created.append(target)
	var stored: bool = bytes.is_empty() or file.store_buffer(bytes)
	file.close()
	if stored and FileAccess.get_size(path) == bytes.size() and (not existed or DirAccess.rename_absolute(path, target) == OK): return true
	if existed: DirAccess.remove_absolute(path)
	return false

func _fail_part(message: String) -> void:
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
	_rows = PackedByteArray()
	_created.clear()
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
	var left: int = _space_left()
	if left >= 0 and left < _copy_total + SPACE_MARGIN:
		_fail_space(_copy_total)
		return
	set_process(true)

func _copy_step() -> void:
	var chunk: PackedByteArray = _copy_source.get_buffer(mini(COPY_CHUNK, _copy_total - _copied))
	_copy_target.store_buffer(chunk)
	_copied += chunk.size()
	_status.text = "조각 가져오는 중 (%s): %d / %d MB" % [_copy_name, _copied >> 20, _copy_total >> 20]
	if not chunk.is_empty() and _copied < _copy_total: return
	var complete: bool = _copied == _copy_total and _copy_target.get_error() == OK
	var received: bool = _copied == _copy_total
	_copy_source = null
	_copy_target.close()
	_copy_target = null
	set_process(false)
	if received and (not complete or FileAccess.get_size(_incoming) != _copy_total):
		_fail_space(_copy_total)
		return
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
		var installed_id: String = _installed_pack_id()
		var addon: Dictionary = read_addon(addon_bytes, index, installed_id)
		if addon.is_empty():
			if installed_id.is_empty() and _interrupted_install():
				_fail_part("")
				_resume_interrupted_install()
				_status.text = ADDON_WAITS_FOR_PACK + "\n" + _status.text
				return
			_fail_part("추가 리소스 정보가 다릅니다: " + _copy_name)
			return
		if addon.has("needs") and not needs_met(root, addon.needs):
			_fail_part("필요한 추가 팩(%s)이 이 기기에 없어 설치하지 않았습니다.\n대신 전체 추가 팩을 받아 설치하세요: %s\n이미 설치된 리소스는 그대로입니다." % [addon.needs.name, addon.needs.full])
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
		if not _save_state(state): return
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
			if not _queue.is_empty():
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
	if _cursor == 0:
		var left: int = _space_left()
		# Looking at every installed file is needed only when it may not fit.
		if left >= 0 and left < install_bytes("", _index) + SPACE_MARGIN:
			var added: int = install_bytes(root, _index)
			if left < added + SPACE_MARGIN:
				_fail_space(added + _copy_total)
				return
	while _cursor < members.size() and Time.get_ticks_msec() - started < FRAME_BUDGET_MSEC:
		var entry: Variant = members[_cursor]
		var game: bool = _index.get("game") == true
		if not entry is Array or entry.size() != (3 if game else 2) or not _safe_relative(entry[0]) or (game and not _sha(entry[2])):
			_fail_part("리소스 팩 조각의 파일 목록이 잘못되었습니다.")
			return
		if _index.get("addon",false) and str(entry[0]).begins_with(SMELT.SECTION+"/"):
			_fail_part("원본 제련 파일은 검증된 전용 추가 리소스로만 설치할 수 있습니다.")
			return
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(MOUNT + str(entry[0]))
		if bytes.size() != int(entry[1]):
			_fail_part(_damaged_part_text(str(entry[0]), "크기"))
			return
		if game:
			var digest := HashingContext.new()
			digest.start(HashingContext.HASH_SHA256)
			# Empty originals exist; update() refuses an empty buffer.
			if not bytes.is_empty(): digest.update(bytes)
			if digest.finish().hex_encode() != str(entry[2]):
				_fail_part(_damaged_part_text(str(entry[0]), "SHA-256"))
				return
			if str(entry[0]).begins_with(COOKED_PINS.COOKED_DIR + "/"): _rows.append_array(("%s\t%d\t%s\n" % [entry[0], int(entry[1]), entry[2]]).to_utf8_buffer())
		var target: String = root.path_join(entry[0])
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		if not _store_member(target, bytes):
			_undo_created()
			_fail_space(install_bytes(root, _index) + _copy_total)
			return
		_cursor += 1
	_status.text = "%d / %d 조각 설치 중: %d / %d 파일" % [int(_index.part), int(_index.parts), _cursor, members.size()]
	if _cursor < members.size(): return
	if _index.get("game") == true and _index.get("copies") != null:
		var copy_problem: String = write_copies(root, _index.get("copies"))
		if not copy_problem.is_empty():
			_fail_part("조각의 사본 파일을 만들지 못했습니다: " + copy_problem)
			return
	if _cooked:
		_finish_cooked()
		return
	if _index.get("addon") == true:
		_finish_addon()
		return
	if _index.get("game") == true and not _write_rows(int(_index.part)):
		_fail_part("앱 저장소에 쓸 수 없습니다.")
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
	if not _save_state(state): return
	_next_part()

## The add-on descriptor when it belongs to `index` and names only known,
## pinned sections; else {}.
static func read_addon(bytes: PackedByteArray, index: Dictionary, installed_pack_id: String = "") -> Dictionary:
	if bytes.is_empty() or bytes.size() > 16 * 1024 * 1024: return {}
	var value: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if value is Dictionary and value.get("schema") == ADDON_V2_SCHEMA: return read_addon_v2(value, index, installed_pack_id)
	if bytes.size() > 256 * 1024: return {}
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

## A v2 add-on: bound to the installed game pack, every member pinned by
## SHA-256 in its descriptor and every part's rows taken from it.
static func read_addon_v2(value: Dictionary, index: Dictionary, installed_pack_id: String) -> Dictionary:
	if value.get("cumulative_version") != 523 or value.get("addon_id") != index.get("pack_id") or index.get("game") != true: return {}
	if not _sha(installed_pack_id) or value.get("requires_pack_id") != installed_pack_id: return {}
	var members: Variant = value.get("members")
	if not members is Array or members.is_empty(): return {}
	var pinned: Dictionary = {}
	for row: Variant in members:
		if not row is Array or row.size() != 3 or not _safe_relative(row[0]) or not (row[1] is int or row[1] is float) or not _sha(row[2]): return {}
		if str(row[0]).begins_with(SMELT.SECTION + "/"): return {}
		pinned[str(row[0])] = [int(row[1]), str(row[2])]
	for row: Variant in index.get("members", []):
		if not row is Array or row.size() != 3 or pinned.get(str(row[0])) != [int(row[1]), str(row[2])]: return {}
	var sections: Variant = value.get("sections", {})
	if not sections is Dictionary: return {}
	for section: Variant in sections:
		var entry: Variant = sections[section]
		if not section in ADDON_SECTIONS or section == SMELT.SECTION or not entry is Dictionary or not _safe_relative(entry.get("root")) or not _sha(entry.get("manifest_sha256")): return {}
		if entry.get("manifest") != str(entry.root) + "/" + str(SECTIONS[section]) or not pinned.has(str(entry.manifest)): return {}
		if section == "world_links" and str(entry.manifest_sha256).to_lower() != world_links_sha: return {}
	if value.has("needs") and not _needs_valid(value.needs): return {}
	var startup: Variant = value.get("startup", [])
	if not startup is Array: return {}
	for item: Variant in startup:
		if not _sha(item): return {}
	var result: Dictionary = value.duplicate()
	result["sections"] = sections
	result["pinned"] = pinned
	return result

## "needs" of a small add-on (tools/pack/make_addon_pack.py --needs): the
## earlier add-on it only adds to and the ZIP that installs without it.
static func _needs_valid(needs: Variant) -> bool:
	return needs is Dictionary and needs.get("name") is String and not str(needs.name).is_empty() and str(needs.name).length() <= 8 \
		and needs.get("full") is String and str(needs.full).is_valid_filename() \
		and needs.get("startup") is Array and not (needs.startup as Array).is_empty() and (needs.startup as Array).all(func(index: Variant) -> bool: return _sha(index))

## True when the add-on `needs` names is installed in full: its seeds are
## recorded only after its last file, and are still there.
static func needs_met(base: String, needs: Dictionary) -> bool:
	var recorded: Variant = JSON.parse_string(FileAccess.get_file_as_string(base.path_join(ADDONS))) if FileAccess.file_exists(base.path_join(ADDONS)) else {}
	var installed: Variant = recorded.get("startup") if recorded is Dictionary else null
	return installed is Array and (needs.startup as Array).all(func(index: Variant) -> bool:
		return (installed as Array).has(index) and FileAccess.file_exists(base.path_join(STARTUP_BAKES.FOLDER).path_join(str(index)).path_join(STARTUP_BAKES.INDEX)))

## Shown when an add-on is picked before the pack's own install check ended.
const ADDON_WAITS_FOR_PACK: String = "원본 리소스 팩 설치 확인이 아직 끝나지 않아 추가 리소스를 설치하지 않았습니다.\n확인을 이어서 진행합니다. \"설치 완료\" 뒤 앱을 다시 실행하고 추가 리소스를 선택하세요."

## The installed pack's id ("" when none is active).
func _installed_pack_id() -> String:
	var read: Dictionary = read_descriptor(root.path_join(DESCRIPTOR_MEMBER), tables_sha)
	return str(read.descriptor.pack_id) if read.ok else ""

## True when every pinned member of a v2 add-on is in place with its size
## (each was SHA-256 checked against its row while being extracted).
static func addon_complete(base: String, pinned: Dictionary) -> bool:
	for name: String in pinned:
		var path: String = base.path_join(name)
		if not FileAccess.file_exists(path) or FileAccess.get_size(path) != int(pinned[name][0]): return false
	return true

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
	if addon.has("pinned") and not addon_complete(root, addon.pinned):
		# More parts of this add-on are still to come (same pick or a later one).
		if not _queue.is_empty():
			_next_part()
			return
		_status.text = "추가 팩의 남은 조각(twilight523-addon-%s-*.zip)을 선택하세요." % str(addon.addon_id).left(8)
		_choose.disabled = false
		_later.disabled = false
		return
	for section: String in addon.sections:
		var entry: Dictionary = addon.sections[section]
		if FileAccess.get_sha256(root.path_join(entry.manifest)) != str(entry.manifest_sha256).to_lower():
			_fail_part("설치한 추가 리소스가 설명과 다릅니다: " + section)
			return
	# A v2 add-on is bound to the installed pack: its sections are recorded
	# with that pack_id and then take precedence over the pack's own.
	var bound: String = str(addon.get("requires_pack_id", "")) if addon.has("pinned") else ""
	if not record_addon_sections(root,addon.sections,addon.get("startup", []),bound):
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

static func record_addon_sections(base:String,sections:Dictionary,startup:Array=[],pack_id:String="")->bool:
	var merged: Dictionary = {}
	var current: Variant = JSON.parse_string(FileAccess.get_file_as_string(base.path_join(ADDONS))) if FileAccess.file_exists(base.path_join(ADDONS)) else {}
	if current is Dictionary: merged = current
	for section: String in sections:
		var entry: Dictionary = (sections[section] as Dictionary).duplicate()
		entry.erase("pack_id")
		if _sha(pack_id): entry["pack_id"] = pack_id
		merged[section] = entry
	# Startup/prebaked seed folders an add-on installed (user_data_gc keeps them).
	var seeds: Array = merged.get("startup", []) if merged.get("startup") is Array else []
	for index: Variant in startup:
		if not seeds.has(index): seeds.append(index)
	if not seeds.is_empty(): merged["startup"] = seeds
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
	var pending: Dictionary = read_descriptor(root.path_join("source523_pack.pending.json"), tables_sha)
	var game: Variant = pending.get("descriptor", {}).get("game_pack")
	if game != null:
		var problem_text: String = finish_game_pack(root, game, int(pending.descriptor.get("parts", 0)))
		if not problem_text.is_empty():
			_fail_part("게임 팩 검증 실패: " + problem_text)
			return
	DirAccess.rename_absolute(root.path_join("source523_pack.pending.json"), root.path_join(DESCRIPTOR_MEMBER))
	USER_GC.run(root, "install")
	_status.text = "원본 리소스 팩 설치 완료.\n앱을 완전히 닫고 다시 실행하세요.\n(설치에 쓴 zip 조각은 지워도 됩니다)"
	_offer_quit()

## --- Game pack ---------------------------------------------------------------

## The digest row of one verified member: "path\0bytes\0sha256\n".
static func member_row(entry: Array) -> PackedByteArray:
	var row: PackedByteArray = str(entry[0]).to_utf8_buffer()
	row.append(0)
	row.append_array(str(int(entry[1])).to_ascii_buffer())
	row.append(0)
	row.append_array(str(entry[2]).to_ascii_buffer())
	row.append(10)
	return row

func _write_rows(part: int) -> bool:
	if DirAccess.make_dir_recursive_absolute(root.path_join(INSTALL_ROWS)) != OK: return false
	var file := FileAccess.open(root.path_join(INSTALL_ROWS).path_join("%d.rows" % part), FileAccess.WRITE)
	if file == null: return false
	file.store_buffer(_rows)
	var ok: bool = file.get_error() == OK
	file.close()
	return ok

## Checks what the game pack carries beyond the originals and records the
## cooked pack as installed. "" when complete, else the reason. The cooked
## rows of every part are sorted by path (a tab sorts below every path
## character, like the NUL of the digest rows) and hashed as the builder's
## group digest: "path\0bytes\0sha256\n" per member.
static func finish_game_pack(base: String, game: Variant, parts: int) -> String:
	if not game is Dictionary or game.get("schema") != GAME_SCHEMA or not game.get("groups") is Dictionary: return "game_pack_schema"
	var groups: Dictionary = game.groups
	var lines := PackedStringArray()
	for part: int in range(1, parts + 1):
		var path: String = base.path_join(INSTALL_ROWS).path_join("%d.rows" % part)
		if not FileAccess.file_exists(path): return "rows_missing:%d" % part
		for line: String in FileAccess.get_file_as_string(path).split("\n", false): lines.append(line)
	lines.sort()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for line: String in lines:
		var row: PackedStringArray = line.split("\t")
		if row.size() != 3: return "rows_format"
		digest.update(member_row([row[0], int(row[1]), row[2]]))
	var cooked_digest: String = digest.finish().hex_encode()
	if groups.has("cooked"):
		var cooked: Variant = game.get("cooked")
		if not cooked is Dictionary or cooked.get("cooked_id") != COOKED_PINS.cooked_id: return "cooked_identity"
		if str(groups.cooked.get("digest")) != COOKED_PINS.members_digest or cooked_digest != COOKED_PINS.members_digest: return "cooked_members_digest"
		var done: Array = []
		for part: int in range(1, COOKED_PINS.parts.size() + 1): done.append(part)
		var state: Dictionary = {"cooked_id":COOKED_PINS.cooked_id,"format":COOKED_FORMAT.FORMAT,"parts":done.size(),"done":done,
			"complete":true,"root":COOKED_PINS.COOKED_DIR.path_join(COOKED_FORMAT.FORMAT_TAG)}
		var file := FileAccess.open(base.path_join(COOKED_STATE), FileAccess.WRITE)
		if file == null: return "cooked_state_unwritable"
		file.store_string(JSON.stringify(state, "\t", true))
		file.close()
	if groups.has("feedback") and not COOKED_FEEDBACK.installed(base): return "feedback_files"
	_remove_rows(base)
	return ""

static func _remove_rows(base: String) -> void:
	var folder: String = base.path_join(INSTALL_ROWS)
	for name: String in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)

## Identical files travel once in a game pack: each [target, source] row of a
## part names a file of this part (already written and SHA-256 checked) that
## is copied to another path. A real copy, not a link (read speed first).
## "" when every copy is in place, else the failing target.
static func write_copies(base: String, rows: Variant) -> String:
	if not rows is Array: return "copies"
	for row: Variant in rows:
		if not row is Array or row.size() != 2 or not _safe_relative(row[0]) or not _safe_relative(row[1]): return "copies"
		var source: String = base.path_join(row[1])
		var target: String = base.path_join(row[0])
		var length: int = FileAccess.get_size(source) if FileAccess.file_exists(source) else -1
		if length < 0: return str(row[0])
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		if DirAccess.copy_absolute(source, target) != OK or FileAccess.get_size(target) != length: return str(row[0])
	return ""
