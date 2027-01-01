extends SceneTree
const LOADER_PATH = "res://scripts/boot/loading_screen.gd"
## Feature windows whose first opening builds device bakes (Twm diag bag sweep).
const PREPARED_WINDOWS: Array[String] = ["inventory","equipment_collections","card_collections","monsterbook523","map","skills","status_board","quests","crafting","growth96","titles","guardians"]
## Original definition stores read first after boot by a feature, not by a
## window opening above (half elixir, appellation titles, the stores device
## reports found converted on the phone): data/config/startup_seed_definitions.json,
## also read by tests/startup_seed_device_missed_tables_test.gd (core stage).
const SEED_DEFINITIONS_PATH := "res://data/config/startup_seed_definitions.json"
static var SEED_DEFINITION_TABLES: Array[String] = _seed_tables()
## Relation indexes (definitions_index_<table>_<key>) built on the phone.
static var SEED_RELATIONS: Array = _seed_relations()
static func _seed_document() -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(SEED_DEFINITIONS_PATH))
	return value if value is Dictionary and value.get("schema") == "twilight.startup-seed-definitions.v1" else {}
static func _seed_tables() -> Array[String]:
	var out: Array[String] = []
	for group: Variant in _seed_document().get("tables", []):
		for table: Variant in (group as Dictionary).get("tables", []): out.append(str(table))
	return out
static func _seed_relations() -> Array:
	var out: Array = []
	for group: Variant in _seed_document().get("relations", []):
		for relation: Variant in (group as Dictionary).get("relations", []): out.append([str(relation[0]), str(relation[1])])
	return out
var PROFILE: Script
var OPTIONS: Script
var failures: Array[String] = []
var phases: Dictionary = {}
var bag_probe: Dictionary = {}
var samples: Array = []
var started: int
var done: bool = false
var pass_done: bool = false
var pass_ok: bool = false
var last_percent: float = -1
var phase: String = ""
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, label: String) -> bool:
	if not ok: failures.append(label);printerr("FULLSTARTUP_FAIL ",label)
	return ok
func _progress(value: Dictionary) -> void:
	var percent: float = float(value.get("percent",0))
	_check(percent >= last_percent,"monotonic_"+phase)
	last_percent=percent
	samples.append({"phase":phase,"us":Time.get_ticks_usec()-started,"snapshot":value.duplicate(true)})
func _finished(ok: bool) -> void:
	pass_done=true;pass_ok=ok
func _attach(loader: Node, label: String) -> void:
	phase=label;pass_done=false;pass_ok=false;last_percent=-1
	loader.progress_changed.connect(_progress)
	loader.finished.connect(_finished)
func _wait_pass() -> bool:
	var begin: int=Time.get_ticks_msec()
	while not pass_done:
		if Time.get_ticks_msec()-begin>1200000:failures.append("loading_timeout_"+phase);return false
		await process_frame
	return _check(pass_ok and last_percent==100,"finished_"+phase)
func _run() -> void:
	started=Time.get_ticks_usec()
	var expected_ota := OS.get_environment("TWILIGHT_EXPECT_STARTUP_OTA_SHA")
	if not expected_ota.is_empty():
		var updater := root.get_node_or_null("Updater")
		if not _check(updater != null and updater.active.get("sha256") == expected_ota,"verified_startup_ota_mounted"): _write();return
	var expected_source := OS.get_environment("TWILIGHT_EXPECT_STARTUP_SOURCE")
	if not expected_source.is_empty():
		var source_pack := root.get_node_or_null("Source523Pack")
		if not _check(source_pack != null and source_pack.get("startup_source_key") == expected_source,"same_verified_source_for_ota"): _write();return
	# Resolve the code only after the existing autoload has mounted the OTA.
	PROFILE = load("res://scripts/characters/save_profile.gd")
	OPTIONS = load("res://scripts/maps/current523_aden_play_options.gd")
	if not _check(PROFILE.allows_roster(),"production_roster_gate"): _write();return
	var value: Variant=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("TWILIGHT_ENTRY_OPTIONS")))
	if not _check(value is Dictionary and OPTIONS.write(value)==OK,"production_options"): _write();return
	# Real Loading.tscn; only the explicitly requested headless route/title hooks differ.
	var loading: PackedScene=load("res://scenes/boot/Loading.tscn")
	var loader: Control=loading.instantiate()
	loader.destination="res://scenes/boot/Characters.tscn"
	loader.title_in_headless=true
	_attach(loader,"initial")
	root.add_child(loader);current_scene=loader
	if not await _wait_pass(): _write();return
	phases.initial_finished_us=Time.get_ticks_usec()-started
	while is_instance_valid(loader) and not loader.is_awaiting_title(): await process_frame
	if not _check(is_instance_valid(loader) and loader.is_awaiting_title(),"actual_title_shown"): _write();return
	var title_started: int=Time.get_ticks_usec()
	var event:=InputEventKey.new();event.pressed=true;event.keycode=KEY_ENTER
	loader._input(event)
	while get_first_node_in_group("twilight_loading")!=null:await process_frame
	phases.title_automatic_dispatch_us=Time.get_ticks_usec()-title_started
	phases.user_input_wait_us=0
	var lobby: Node=current_scene
	if not _check(lobby!=null and lobby.get_script().resource_path=="res://scripts/characters/character_lobby.gd" and not paused,"actual_lobby_unpaused"): _write();return
	if not _check(lobby._roster_ready() and str(lobby.catalog.problem).is_empty(),"actual_store_and_class_definitions"): _write();return
	phases.lobby_ready_us=Time.get_ticks_usec()-started
	var setup_started: int=Time.get_ticks_usec()
	var characters: Array=lobby.snapshot.get("characters",[])
	var id: String=""
	if characters.is_empty():
		if not _check(OS.get_environment("TWILIGHT_FULLSTARTUP_CONDITION")=="first","next_character_exists"): _write();return
		var created: Dictionary=lobby.store.create_character("시작측정기사",1,1,lobby.catalog)
		if not _check(created.get("ok",false),"official_character_creation"): _write();return
		id=str(created.id);lobby._show_roster()
	else: id=str(characters[0].id)
	phases.character_creation_setup_us=Time.get_ticks_usec()-setup_started
	var select: Button=lobby.find_child("Character_"+id,true,false)
	var enter: Button=lobby.find_child("EnterCharacter",true,false)
	if not _check(select!=null and enter!=null,"real_lobby_buttons"): _write();return
	var selection_started: int=Time.get_ticks_usec()
	select.pressed.emit()
	if not _check(lobby.selected_id==id and not enter.disabled,"official_selection"): _write();return
	enter.pressed.emit()
	while get_first_node_in_group("twilight_loading")==null:
		if Time.get_ticks_usec()-selection_started>10000000:failures.append("main_overlay_not_opened");_write();return
		await process_frame
	loader=get_first_node_in_group("twilight_loading")
	if not _check(loader.destination=="res://Main.tscn" and not loader.title_after_loading,"official_main_loading_route"): _write();return
	phases.selection_store_and_dispatch_us=Time.get_ticks_usec()-selection_started
	_attach(loader,"main")
	if not await _wait_pass():_write();return
	var world: Node=current_scene
	var readiness: Dictionary=world.loading_readiness() if world!=null and world.has_method("loading_readiness") else {}
	if not _check(readiness.get("ready",false) and not readiness.get("failed",true),"actual_main_readiness"): _write();return
	_check(world.current523_aden_play_active and not world.source_save_blocked and not world.map_bootstrap_blocked,"source_world_active_unblocked")
	phases.main_ready_us=Time.get_ticks_usec()-started
	if OS.get_environment("TWILIGHT_FULLSTARTUP_MOVEMENT_PROBE")=="1":await _probe_movement(world)
	if OS.get_environment("TWILIGHT_BUILD_PREPARED_STARTUP")=="1":
		var begin: int=Time.get_ticks_usec()
		# Optional producers must resolve from the mounted PCK. Preloading
		# here also loads their dependencies before the Updater autoload.
		var market := load("res://scripts/exchange/trade523_market.gd") as Script
		if not _check(market != null, "mounted_market_producer_available"): _write();return
		while not world.skill_cards523.build_index_step(12000): await process_frame
		while not market.build_index_step(world, 12000): await process_frame
		_check(world.skill_cards523.index_ready() and market.index_ready(),"prepared_skill_and_market_indexes")
		phases.build_static_indexes_us=Time.get_ticks_usec()-begin
		# First openings of the original feature windows read their tables and
		# build their projections (e.g. 장비 컬렉션 1.5 s on PC, ~6 s on a phone).
		# Open each once here so those device bakes are produced by the build
		# and shipped in the seed (user decision 2026-12-04: move first-use work
		# into the build). Only the windows' own data producers run; nothing is
		# saved from this pass.
		var windows_begin: int=Time.get_ticks_usec()
		var hud: Node=world.get("hud")
		var opened: Array=[]
		if hud!=null and hud.has_method("_navigate") and hud.has_method("_close_workspace"):
			for section: String in PREPARED_WINDOWS:
				hud.call("_navigate",section)
				for _frame: int in 4: await process_frame
				hud.call("_close_workspace")
				await process_frame
				opened.append(section)
		_check(stored_icon_scene_packs(),"prepared_icon_scene_packs")
		phases.build_window_bakes_us=Time.get_ticks_usec()-windows_begin
		_check(opened.size()==PREPARED_WINDOWS.size(),"prepared_feature_windows")
		# The boot loading indicator reads only its small scope and never the
		# full original UI bake. The world HUD writes it after 15 s of play;
		# write it here from the HUD's own verified pack so the seed has it.
		var ui_sha: String=OS.get_environment("TWILIGHT_SOURCE_UI_SHA256")
		if ui_sha.length()==64:
			var controller: Variant=hud.get("original_main_ui_controller") if hud!=null else null
			var ui_pack: Variant=controller.get("_pack") if is_instance_valid(controller) else null
			var scope: Script=load("res://scripts/ui/original_ui/source_loading_scope.gd")
			var written: Dictionary=scope.rebuild_from(ui_pack) if ui_pack!=null else {"ok":false,"reason":"original_ui_not_bound"}
			_check(bool(written.get("ok",false)) and scope.present(ui_sha),"prepared_loading_scope "+JSON.stringify(written))
			# The account lobby's original screens read their own small scope.
			var lobby_scope: Script=load("res://scripts/ui/original_ui/source_lobby_scope.gd")
			if ui_pack!=null and ui_pack.manifest.get("scenes",{}).has("UI/CharacterSelectScene.csb"):
				var lobby_written: Dictionary=lobby_scope.rebuild_from(ui_pack)
				_check(bool(lobby_written.get("ok",false)) and lobby_scope.present(ui_sha),"prepared_lobby_scope "+JSON.stringify(lobby_written))
	phases.first_character_save_setup_us=0
	if OS.get_environment("TWILIGHT_FULLSTARTUP_CONDITION")=="first":
		var save_started: int=Time.get_ticks_usec()
		_check(world._save_game(true)==OK,"official_initial_character_save")
		phases.first_character_save_setup_us=Time.get_ticks_usec()-save_started
	if OS.get_environment("TWILIGHT_FULLSTARTUP_BAG_PROBE")=="1":await _probe_bag(world)
	if OS.get_environment("TWILIGHT_BUILD_PREPARED_STARTUP")=="1":
		var begin: int = Time.get_ticks_usec()
		var town_npcs := load("res://scripts/npc/source523_town_npc_inputs.gd") as Script
		if not _check(town_npcs != null, "mounted_town_npc_producer_available"): _write();return
		var regions: Dictionary = town_npcs.prepare()
		phases.build_town_npc_regions_us = Time.get_ticks_usec() - begin
		_check(regions.ok, "prepared_town_npc_regions:" + str(regions.get("reason", "")))
		# The item acquisition window (아이템 획득처) maps a monster to its shown
		# places through two whole-table relation indexes. Their first lookup
		# sorts each table, so build both here and ship them in the seed.
		var acquisition_begin: int = Time.get_ticks_usec()
		var rows := load("res://scripts/resources/current523_definition_rows.gd") as Script
		if not _check(rows != null, "mounted_definition_rows_available"): _write();return
		for relation: Array in [["NpcSpawnPackNpcClassView", "NpcClassID"], ["NpcSpawnPackTerritory", "NpcSpawnPackID"]]:
			rows.related(relation[0], relation[1], 0)
			_check(rows._relations.has(relation[0] + ":" + relation[1]), "prepared_acquisition_index:" + relation[0] + "." + relation[1] + " " + str(rows.problem()))
		phases.build_acquisition_indexes_us = Time.get_ticks_usec() - acquisition_begin
		# Tables read only after a feature is first used (하프 엘릭서,
		# 호칭 아이템) were converted on the phone's loading screen after every
		# update (523.1690 diag: 7 missing bakes). Store them here so the seed
		# ships them.
		var seed_tables_begin: int = Time.get_ticks_usec()
		for table: String in SEED_DEFINITION_TABLES:
			rows.prepare_table(table)
			_check(rows.stored_current(table), "prepared_seed_definition_table:" + table + " " + str(rows.problem()))
		for relation: Array in SEED_RELATIONS:
			rows.related(relation[0], relation[1], 0)
			_check(rows._relations.has(relation[0] + ":" + relation[1]), "prepared_seed_relation:" + relation[0] + "." + relation[1] + " " + str(rows.problem()))
		phases.build_seed_definition_tables_us = Time.get_ticks_usec() - seed_tables_begin
		# The lucky bag substitute index. ensure() stores it only when it builds
		# it itself, so drop an index some earlier bag read left in memory.
		var bag_begin: int = Time.get_ticks_usec()
		var bag_index := load("res://scripts/loot/bag_substitute_index.gd") as Script
		if not _check(bag_index != null, "mounted_bag_substitute_index_available"): _write();return
		_check(store_bag_index(bag_index), "prepared_bag_substitute_index")
		phases.build_bag_substitute_index_us = Time.get_ticks_usec() - bag_begin
		# A product whose write failed is used from memory and would only be
		# missing from the seed: name it here with the reason.
		var unstored: Dictionary = (load("res://scripts/resources/current523_bake_cache.gd") as Script).store_failures
		_check(unstored.is_empty(), "prepared_products_stored " + JSON.stringify(unstored))
	_write()

## Opens the packs of the moving icons, which the game opens at the first such
## icon on the screen. True when each one is stored, or none is selected. One
## seal of 2027-01-01 lacked the 10.7 MB pack for a reason not found; the same
## build had it the next time.
static func stored_icon_scene_packs() -> bool:
	var assets := load("res://scripts/ui/source523_image_assets.gd") as Script
	var packs := load("res://scripts/ui/original_ui/source_pack.gd") as Script
	if assets == null or packs == null: return false
	assets._ensure_original_ui_selection()
	var status: Dictionary = assets.original_ui_selection_status()
	if not status.selected: return true
	if not status.registered or not str(status.error).is_empty(): return false
	for manifest_sha: String in assets.ORIGINAL_UI_ICONS.packs_by_manifest:
		if not packs.BAKE.present(packs.bake_name_for(manifest_sha), packs.bake_key_for(manifest_sha)): return false
	return not assets.ORIGINAL_UI_ICONS.packs_by_manifest.is_empty()

## Leaves the current index in the bake store; true only when it is there.
static func store_bag_index(index: Script) -> bool:
	var key: String = index._key(str(index.SOURCE.identity().get("source_sha256", "")))
	if key.is_empty(): return false
	if not index.BAKE.present(index.NAME, key):
		index.OWNER._substitutes = {}
		index.OWNER._substitutes_identity = ""
		if not index.ensure(): return false
	return index.BAKE.present(index.NAME, key)

func _probe_movement(world: Node) -> void:
	var before: Vector2 = world.player.global_position
	var begin := Time.get_ticks_usec()
	var moved := false
	for action: String in ["move_right", "move_down", "move_left", "move_up"]:
		Input.action_press(action)
		for tick: int in range(8): await physics_frame
		Input.action_release(action)
		if world.player.global_position.distance_to(before) > 0.1:
			moved = true
			break
	phases.first_movement_us = Time.get_ticks_usec() - begin
	phases.first_movement_engine_us = Time.get_ticks_usec()
	_check(moved, "first_player_movement")

func _probe_bag(world: Node) -> void:
	var before: PackedByteArray=var_to_bytes([world.inventory,world.item_instances,world.equipped_items])
	var save_path: String=world.save_path()
	var save_sha: String=FileAccess.get_sha256(save_path) if FileAccess.file_exists(save_path) else ""
	var was_processing: bool=world.is_processing()
	var was_physics: bool=world.player.is_physics_processing()
	world.set_process(false);world.player.set_physics_process(false)
	var begin: int=Time.get_ticks_usec()
	world.hud.toggle_inventory()
	phases.bag_open_call_us=Time.get_ticks_usec()-begin
	await process_frame
	await process_frame
	phases.bag_two_frames_us=Time.get_ticks_usec()-begin
	var original: bool=world.hud.original_inventory_is_open()
	var fallback: bool=world.hud.lineage_inventory_ui.is_visible_in_tree()
	_check(original or fallback,"actual_bag_visible_after_two_frames")
	bag_probe={"original_inventory_route":original,"fallback_inventory_visible":fallback,"owned_inventory_entries":world.inventory.size(),"gpu_presented_frame_measured":false,"native_record_hydration_only":true,"native_record_hydration_measured":false}
	var fields: Script=load("res://scripts/loot/current523_native_fields.gd")
	for item: Variant in world.catalog_db.get("아이템",[]):
		if not item is Dictionary or item.get("source_m_native_item")!=true:continue
		begin=Time.get_ticks_usec()
		var hydrated: Variant=fields.call("full",item)
		phases.first_native_record_hydration_us=Time.get_ticks_usec()-begin
		_check(hydrated is Dictionary and hydrated.get("source_item_class_id")==item.source_item_class_id,"native_record_hydration_identity")
		bag_probe.native_record_hydration_measured=true
		bag_probe.native_item_class_id=item.source_item_class_id
		break
	_check(bag_probe.native_record_hydration_measured,"native_catalog_record_found")
	_check(before==var_to_bytes([world.inventory,world.item_instances,world.equipped_items]),"bag_and_detail_read_preserve_ownership")
	_check(save_sha==(FileAccess.get_sha256(save_path) if FileAccess.file_exists(save_path) else ""),"bag_and_detail_read_preserve_save_bytes")
	world.set_process(was_processing);world.player.set_physics_process(was_physics)

func _write() -> void:
	if done:return
	done=true
	var record: Dictionary={"ok":failures.is_empty(),"failures":failures,"phases_us":phases,"bag_probe":bag_probe,"samples":samples,"total_us":Time.get_ticks_usec()-started,"scope":"Actual Loading.tscn, zero-wait title input, production Characters store/buttons and Loading.open(Main) readiness. Existing locally selected source inputs; no download/install/GPU/Android claim."}
	var selected := root.get_node_or_null("Source523Pack")
	if selected != null and selected.get("configured") == true:
		record.startup_source_key = str(selected.get("startup_source_key"))
	var version := Engine.get_version_info()
	record.startup_engine = str(version.get("string", "")) + "|" + str(version.get("hash", ""))
	var file:=FileAccess.open(OS.get_environment("TWILIGHT_ENTRY_RESULT"),FileAccess.WRITE)
	if file==null:printerr("FULLSTARTUP_FAIL result_write");quit(2);return
	file.store_string(JSON.stringify(record,"  "));file.close()
	print("FULLSTARTUP_RESULT ",JSON.stringify({"ok":record.ok,"failures":failures,"phases_us":phases}))
	await process_frame
	quit(0 if failures.is_empty() else 1)
