extends RefCounted
## Optional latest-definition gate for existing explicit source-M host encounters.
## This never creates a location, count, clock, host binding or native pixel claim.
const LINKS = preload("res://scripts/maps/patch523_world_links.gd")
const BINDINGS = preload("res://scripts/monsters/base508_monster_bindings.gd")
const ORIGINAL = preload("res://scripts/monsters/base508_monster_context.gd")
const DEFINITIONS = preload("res://scripts/resources/current523_definition_rows.gd")
const DEFINITION_PREFERENCES = preload("res://scripts/maps/current523_source_definition_preferences.gd")
const FORMS = preload("res://scripts/monsters/npc_second_form523.gd")
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
static var catalogs: Dictionary = {}
static var catalog_errors: Dictionary = {}

## The deterministic build of the pinned cumulative523 source zip.
const PINNED_PACK_SHA256: String = "2de8cebbcf486e5c2afa3e471ddc0cceeebe20ab8389916291eb24a5739ffa90"
## Installed locations checked when no launch argument is given (Android editor
## runs have no user arguments). Only the pinned manifest hash is accepted here.
const INSTALLED_ROOTS: Array[String] = ["user://patch523-world-links", "res://private_packs/patch523-world-links"]

## One spawn asks settings() about seven times (resolved admission, port,
## population admit, actor setup, boss hold). Each call read the selection file
## and hashed the 220 KB world-links manifest (FileAccess.get_sha256): ~1 ms per
## call on PC, 6-7 ms of every spawn, many times that on a phone (2026-11-29
## 용의 계곡 삼거리: 29 actors of 13 kinds spawning on arrival). Inside
## begin_settings_scope()/end_settings_scope() (one spawn) the first result is
## reused; outside a scope every call reads and verifies as before. Nothing
## installs or selects a definition pack during one spawn.
static var _settings_scope: int = 0
static var _settings_memo: Dictionary = {}
# One immutable pack join for the current synchronous spawn. The hold check,
# population and actor each still validate their own input and server limits.
static var _conditions_owner: RefCounted
static var _conditions_pack: int = -1
static var _conditions: Dictionary = {}
## Number of uncached settings() evaluations (tests read it).
static var settings_reads: int = 0

static func begin_settings_scope() -> void:
	_settings_scope += 1

static func end_settings_scope() -> void:
	_settings_scope = maxi(0, _settings_scope - 1)
	if _settings_scope == 0:
		_settings_memo.clear()
		_conditions_owner = null
		_conditions_pack = -1
		_conditions = {}

static func _pack_conditions(catalog: RefCounted, pack_id: int) -> Dictionary:
	if _settings_scope == 0: return catalog.pack_conditions(pack_id)
	if _conditions_owner != catalog or _conditions_pack != pack_id:
		_conditions = catalog.pack_conditions(pack_id)
		_conditions_owner = catalog
		_conditions_pack = pack_id
	return _conditions

static func settings() -> Dictionary:
	if _settings_scope > 0 and not _settings_memo.is_empty(): return _settings_memo.duplicate()
	var result: Dictionary = _settings_uncached()
	if _settings_scope > 0: _settings_memo = result.duplicate()
	return result

## The installed world-link manifest is checked against its pin once per
## process and again only when its size or modified time changes
## (patch523_world_links._pinned); this ran for every spawn decision outside a
## settings scope and re-hashed the 220 KB file each time (~35 MB read per
## boot + 30 s hunt).
static func _settings_uncached() -> Dictionary:
	settings_reads += 1
	var result: Dictionary = {"enabled": false, "root": "", "sha": ""}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--patch523-world-links="):
			result.enabled = true; result.root = arg.trim_prefix("--patch523-world-links=")
		if arg.begins_with("--patch523-world-links-sha256="):
			result.enabled = true; result.sha = arg.trim_prefix("--patch523-world-links-sha256=")
	if result.enabled: return result
	# The 523 resource pack installer records where it put the world links
	# (the same selection 523 play mode binds); without this the installed
	# definitions never reached monster spawning on 523 maps.
	var selected: Dictionary = DEFINITION_PREFERENCES.read()
	if selected.get("ok", false) and selected.get("configured", false):
		var selected_manifest: String = str(selected.directory).path_join("manifest.json")
		if LINKS._pinned(selected_manifest, PINNED_PACK_SHA256):
			return {"enabled": true, "root": str(selected.directory), "sha": PINNED_PACK_SHA256, "installed": true}
	for candidate: String in INSTALLED_ROOTS:
		var manifest: String = candidate.path_join("manifest.json")
		if LINKS._pinned(manifest, PINNED_PACK_SHA256):
			return {"enabled": true, "root": candidate, "sha": PINNED_PACK_SHA256, "installed": true}
	return result

static func marked(record: Dictionary) -> bool:
	if record.get("source") == "lineagem_base508" or str(record.get("sourceId", "")).begins_with("lineagem_base508:npc:"): return true
	for key: Variant in record:
		if str(key).begins_with("source_m_"): return true
	return false

## `rows`: the ServerLimit rows of the pack's sets (pack_conditions).
static func _local_server_set(rows: Array, set_id: int) -> bool:
	if set_id == 0 or set_id in preload("res://scripts/monsters/spawn_server_sets523.gd").OPENED: return true
	var local: Dictionary = preload("res://scripts/maps/current523_map_runtime_context.gd").OFFLINE_PROFILE
	for row: Variant in rows:
		if row is Dictionary and int(row.get("ServerLimitSetID", -1)) == set_id and str(row.get("ServiceRegionCode", "")) == str(local.ServiceRegionCode) and LINKS._integer(row.get("WorldNo")) and int(row.WorldNo) == int(local.WorldNo): return true
	return false

## The class this spawn view places, or a later form of it.
static func _spawns(view: Dictionary, npc_id: int) -> bool:
	var placed: Variant = view.get("NpcClassID")
	return placed == npc_id or (LINKS._integer(placed) and FORMS.follows(int(placed), npc_id))

static func hold(reason: String) -> Dictionary:
	return {"ok": false, "applied": true, "reason": reason, "record": {}}

static func row_with_id(rows: Array, id: int) -> Dictionary:
	if rows.size() >= ROW_INDEX_MIN:
		var indexed: Variant = _indexed_row(rows, id)
		if indexed is Dictionary: return indexed
	return _row_with_id_scan(rows, id)

static func _row_with_id_scan(rows: Array, id: int) -> Dictionary:
	var result: Dictionary = {}
	for row: Dictionary in rows:
		if row.get("ID") != id: continue
		if not result.is_empty(): return {} # Repeated IDs do not choose an arbitrary variant.
		result = row
	return result

## Every admit() looked up its spawn view (3,105 Aden rows) and territory link
## (1,343 rows) by scanning, ~0.6 ms per admit and five admits per spawn. The
## same shard arrays are indexed once (by identity and size); a row is still
## returned only for exactly one matching ID, as the scan does, and an ID the
## index does not know is scanned.
const ROW_INDEX_MIN: int = 64
const ROW_INDEX_KEEP: int = 8
static var _row_indexes: Array = [] # [rows, size, {id: row or null when repeated}]

static func _row_key(value: Variant) -> Variant:
	if value is float and is_finite(value) and value == floorf(value): return int(value)
	return value

## The indexed row, {} when the ID is repeated, or null to fall back to the
## scan (an ID the index does not hold, or a row whose ID was edited in place
## after indexing). Loaded shard rows are read-only in play.
static func _indexed_row(rows: Array, id: int) -> Variant:
	var index: Dictionary = {}
	var found: bool = false
	for entry: Array in _row_indexes:
		if is_same(entry[0], rows) and int(entry[1]) == rows.size():
			index = entry[2]
			found = true
			break
	if not found:
		for row: Variant in rows:
			if not row is Dictionary: return null
			var key: Variant = _row_key((row as Dictionary).get("ID"))
			index[key] = null if index.has(key) else row
		_row_indexes.append([rows, rows.size(), index])
		while _row_indexes.size() > ROW_INDEX_KEEP: _row_indexes.pop_front()
	if not index.has(id): return null # rare (a held admission): scan as before
	var row: Variant = index[id]
	if row == null: return {}
	if (row as Dictionary).get("ID") != id: return null
	return row

static func admit(record: Dictionary, host_map_id: String, explicit_catalog: RefCounted = null) -> Dictionary:
	var options: Dictionary = settings()
	if not marked(record) or (not options.enabled and explicit_catalog == null):
		return {"ok": true, "applied": false, "reason": "existing_game_policy", "record": record}
	if record.get("source") != "lineagem_base508": return hold("partial_source_identity")
	for key: String in ["source_m_npc_id", "source_m_sprite_id", "source_m_spawn_view_id", "source_m_territory_link_id"]:
		if not LINKS._integer(record.get(key)) or int(record[key]) < (0 if key == "source_m_sprite_id" else 1): return hold("invalid_source_identity")
	var npc_id: int = int(record.source_m_npc_id)
	var view_id: int = int(record.source_m_spawn_view_id)
	var link_id: int = int(record.source_m_territory_link_id)
	var expected_key: String = "lineagem_base508:npc:%d:spawn:%d:territory:%d" % [npc_id, view_id, link_id]
	if record.get("sourceId") != expected_key: return hold("source_key_mismatch")
	if bool(record.get("catalog_only", false)) or str(record.get("source_m_host_placement", "")).is_empty() or host_map_id.is_empty(): return hold("existing_host_placement_contract_required")
	if record.has("source_m_bound_legacy_slot"):
		var authorized: bool = false
		for binding: Dictionary in BINDINGS.data().get("bindings", []) + BINDINGS.extension_bindings():
			if binding.get("npc_id") == npc_id and binding.get("spawn_view_id") == view_id and binding.get("territory_link_id") == link_id and binding.get("legacy_game_db_index") == record.source_m_bound_legacy_slot and binding.get("host_map_id") == host_map_id: authorized = true
		if not authorized: return hold("existing_host_binding_mismatch")
	elif record.get("source_m_catalog_key") != expected_key or record.get("source_m_runtime_host_map") != host_map_id:
		return hold("existing_host_region_contract_required")
	var prior: Variant = record.get("source_m_context")
	if not prior is Dictionary: return hold("source_context_required")
	for key: String in ["land", "territory", "territory_link", "spawn_view", "npc"]:
		if not prior.get(key) is Dictionary: return hold("incomplete_source_context")
	if not LINKS._integer(prior.land.get("ID")) or not prior.land.get("AssetPath") is String: return hold("invalid_source_land")
	if prior.npc.get("ID") != npc_id or prior.spawn_view.get("ID") != view_id or not _spawns(prior.spawn_view, npc_id) or prior.territory_link.get("ID") != link_id:
		return hold("record_context_identity_mismatch")
	if prior.npc.get("Sprite") != record.source_m_sprite_id or prior.spawn_view.get("NpcSpawnPackID") != prior.territory_link.get("NpcSpawnPackID") or prior.territory_link.get("TerritoriesID") != prior.territory.get("ID") or prior.territory.get("LandID") != prior.land.ID:
		return hold("record_context_identity_mismatch")
	var catalog: RefCounted = explicit_catalog
	if catalog == null:
		var cache_key: String = "%s|%s|%d|%s" % [options.root, options.sha, int(prior.land.ID), prior.land.AssetPath]
		if catalog_errors.has(cache_key): return hold(str(catalog_errors[cache_key]))
		if not catalogs.has(cache_key):
			var candidate: RefCounted = LINKS.shared_land(str(options.root), int(prior.land.ID), str(prior.land.AssetPath), str(options.sha))
			if candidate == null:
				catalog_errors[cache_key] = "patch523_pack_rejected: " + LINKS.shared_problem
				return hold(str(catalog_errors[cache_key]))
			catalogs[cache_key] = candidate
		catalog = catalogs[cache_key]
	if not catalog.loaded or catalog.land.get("ID") != prior.land.ID or catalog.land.get("AssetPath") != prior.land.AssetPath: return hold("patch523_land_context_mismatch")
	var view: Dictionary = row_with_id(catalog.shard.spawn_views, view_id)
	var relation: Dictionary = row_with_id(catalog.shard.spawn_relations, link_id)
	if view.is_empty() or relation.is_empty(): return hold("patch523_explicit_link_unresolved")
	if not _spawns(view, npc_id) or view.get("NpcSpawnPackID") != relation.get("NpcSpawnPackID") or relation.get("NpcSpawnPackID") != prior.territory_link.get("NpcSpawnPackID") or relation.get("TerritoriesID") != prior.territory_link.get("TerritoriesID"):
		return hold("patch523_pack_identity_changed")
	# A later form is not among the Land's spawned classes: its own row counts.
	var later: bool = int(view.NpcClassID) != npc_id
	var latest_npc: Dictionary = catalog.npcs.get(npc_id, {}) if not later else DEFINITIONS.row("NpcClass", npc_id)
	var territory: Dictionary = catalog.territories.get(int(relation.TerritoriesID), {})
	if latest_npc.is_empty() or territory.is_empty(): return hold("patch523_class_or_territory_unresolved")
	var state: String = LINKS.definition_state(view)
	if state == "EXPLICIT_IS_SPAWN_0": return hold("patch523_is_spawn_0")
	if state != "DEFINED_IS_SPAWN_1_ACTIVATION_UNKNOWN": return hold("patch523_conditional_or_unknown_is_spawn")
	# Same server and schedule rules as the field's spawn regions
	# (current523_source_spawns): a server set that names the offline KR
	# world 1 profile, and a pack held only by a weekly open window or only by
	# day/night (always open).
	var conditions: Dictionary = _pack_conditions(catalog, int(view.NpcSpawnPackID)) if explicit_catalog == null else catalog.pack_conditions(int(view.NpcSpawnPackID))
	if not LINKS._integer(view.get("ServerLimitSetID")) or not _local_server_set(conditions.get("server_limits", []), int(view.ServerLimitSetID)): return hold("patch523_server_context_required")
	var weekly: bool = not load("res://scripts/maps/current523_source_spawns.gd").weekly_schedule_from_conditions(conditions).is_empty()
	for key: String in ["NpcSpawnPackSchedulePeriod", "DaynightSpawnPack", "WorldBossRaidView"]:
		if not conditions.get(key, []).is_empty() and not weekly: return hold("patch523_schedule_context_required")
	var sets: Array = [0, int(view.ServerLimitSetID)]
	var baseline: Dictionary = ORIGINAL.context(npc_id, view_id, link_id, sets) if not later else load("res://scripts/monsters/base508_source_roster.gd").later_form_context(int(view.NpcClassID), npc_id, view_id, link_id, sets)
	if not baseline.get("ok", false): return hold("authoritative_base508_context_required")
	if baseline.land.ID != prior.land.ID or baseline.land.AssetPath != prior.land.AssetPath or baseline.territory_link.NpcSpawnPackID != relation.NpcSpawnPackID or baseline.territory_link.TerritoriesID != relation.TerritoriesID:
		return hold("authoritative_source_context_mismatch")
	if latest_npc.get("Sprite") != record.source_m_sprite_id: return hold("patch523_sprite_changed")
	if SELECTION.bodiless_spawn_held(int(record.source_m_sprite_id)): return hold("patch523_original_body_absent_in_bank")
	if view.get("NpcLevel") != baseline.spawn_view.NpcLevel or view.get("NpcLevel") != prior.spawn_view.get("NpcLevel") or record.get("source_m_spawn_npc_level") != load("res://scripts/monsters/npc_second_form523.gd").spawn_level(npc_id, int(view.NpcLevel)): return hold("patch523_spawn_level_changed")
	for key: String in ["ID", "LandID", "StartX", "StartY", "EndX", "EndY"]:
		if territory.get(key) != baseline.territory.get(key) or prior.territory.get(key) != baseline.territory.get(key): return hold("patch523_territory_changed")
	# The current renderer/combat contract is base508. Changes need their own
	# explicit adapter; do not silently label old stats or occupancy as latest.
	for key: String in ["Sprite", "HP", "MP", "AC", "MR", "Exp", "Category", "IsOccupyLandTile", "TestNPC"]:
		if latest_npc.get(key) != baseline.npc.get(key) or prior.npc.get(key) != baseline.npc.get(key): return hold("patch523_npc_contract_changed")
	if not catalog.has_method("context_rows"): return hold("patch523_target_category_required")
	var category: Dictionary = row_with_id(catalog.context_rows("NpcCategory"), int(latest_npc.Category))
	if not category.get("IsAutoSelectable") is bool or not category.get("IsSelectable") is bool:
		return hold("patch523_target_category_required")
	var result: Dictionary = record.duplicate(true)
	# Consume current selection flags separately; preserve the508 source context.
	result.source_m_targeting = {"snapshot":"patch523", "category_id":category.ID,
		"IsAutoSelectable":category.IsAutoSelectable, "IsSelectable":category.IsSelectable}
	result.source_m_patch523_admission = {"snapshot": "patch523", "manifest_sha256": catalog.manifest_sha256,
		"npc_id": npc_id, "spawn_view_id": view_id, "territory_link_id": link_id,
		"is_spawn": view.IsSpawn, "server_limit_set_id": view.ServerLimitSetID,
		"host_map_id": host_map_id, "placement_policy": "EXISTING_HOST_POSITION_COUNT_RESPAWN_RETAINED",
		"activation_scope": "LATEST_EXPLICIT_DEFINITION_GATE; NOT_NATIVE_SERVER_ACTIVATION_PROOF"}
	return {"ok": true, "applied": true, "reason": "existing_host_contract_passes_patch523", "record": result}
