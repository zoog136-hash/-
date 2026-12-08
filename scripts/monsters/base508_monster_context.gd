extends RefCounted
## Exact base508 identity/context joins. This file never guesses a legacy name,
## legacy NPC ID, MonsterBookLevel, LandID/AssetPath equality, loot rate or map transform.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const BASE = preload("res://scripts/lineagem_base508.gd")
const PATH = "res://data/lineagem_base508/monster_contexts.bin"
static var _data: Dictionary = {}
static var _indexes: Dictionary = {}
static var _attacks_by_npc: Dictionary = {}
static var _attributes_by_npc: Dictionary = {}
static var _schedules_by_pack: Dictionary = {}

static func ensure_loaded() -> void:
	# Source rows are read by the shared PR271 loader. No old monster-model
	# file is admitted as current input or missing-source fallback.
	_data={"source_snapshot":"patch523","source_definition_archive":SOURCE.identity(),"sprites":{},"counts":{}}

static func _row(table_name: String, id: int) -> Dictionary:
	return SOURCE.row(table_name,id)

## Read-only rows shared by every record that names the same source row. Each
## of the 1,355 Aden spawn records kept its own deep copy of its NpcClass row
## (twice: context.npc and source_m_original), attacks, attributes, category,
## Territory and Land: 35.6 MB, 26.9 KB per record. The values are the same
## copies as before, frozen (make_read_only) so no record can change another;
## readers that need to edit already duplicate the record. Reset when the
## verified original archive changes.
static var _shared_rows: Dictionary = {}
static var _shared_archive: String = ""

static func shared_copy(key: String, value: Variant) -> Variant:
	var archive: String = str(SOURCE.identity().get("source_sha256", ""))
	if archive != _shared_archive:
		_shared_rows = {}
		_shared_archive = archive
	if archive.is_empty(): return value.duplicate(true)
	if not _shared_rows.has(key):
		var copy: Variant = value.duplicate(true)
		_freeze(copy)
		_shared_rows[key] = copy
	return _shared_rows[key]

## The frozen shared row already made for `key` under the current archive, or
## null. Callers check it first so a cached row is not looked up and copied
## again only to be discarded (1,355 Aden spawn contexts name 224 NPCs:
## each context re-ran the attack/attribute/schedule scans and row copies).
static func shared_cached(key: String) -> Variant:
	var archive: String = str(SOURCE.identity().get("source_sha256", ""))
	if archive.is_empty() or archive != _shared_archive: return null
	return _shared_rows.get(key)

static func _freeze(value: Variant) -> void:
	if value is Dictionary:
		for item: Variant in (value as Dictionary).values(): _freeze(item)
		(value as Dictionary).make_read_only()
	elif value is Array:
		for item: Variant in value as Array: _freeze(item)
		(value as Array).make_read_only()

static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
static func activation_flag(value: Variant) -> String:
	if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value)): return "unsupported"
	if float(value)==0.0: return "inactive"
	if float(value)==1.0: return "active"
	return "unsupported"

static func explicitly_inactive(npc_id: int, spawn_view_id: int, territory_link_id: int) -> bool:
	var spawn: Dictionary=_row("NpcSpawnPackNpcClassView",spawn_view_id)
	var link: Dictionary=_row("NpcSpawnPackTerritory",territory_link_id)
	var flag: Variant=spawn.get("IsSpawn")
	return not spawn.is_empty() and not link.is_empty() and int(spawn.get("NpcClassID",-1))==npc_id and activation_flag(flag)=="inactive" and int(link.get("NpcSpawnPackID",-1))==int(spawn.get("NpcSpawnPackID",-2))

static func context(npc_id: int, spawn_view_id: int, territory_link_id: int, allowed_limit_sets: Array = [0]) -> Dictionary:
	var npc: Dictionary = BASE.npc(npc_id)
	if npc.is_empty(): return _failure("npc_id_missing")
	var spawn: Dictionary = _row("NpcSpawnPackNpcClassView", spawn_view_id)
	if spawn.is_empty(): return _failure("spawn_view_id_missing")
	if int(spawn.NpcClassID) != npc_id: return _failure("spawn_view_npc_mismatch")
	var activation: String=activation_flag(spawn.get("IsSpawn"))
	if activation=="inactive": return _failure("source_spawn_inactive")
	if activation!="active": return _failure("source_spawn_flag_unsupported")
	if not allowed_limit_sets.has(int(spawn.ServerLimitSetID)): return _failure("server_limit_set_context_required")
	if int(spawn.NpcLevel) <= 0: return _failure("source_spawn_level_not_positive")
	if npc.get("TestNPC")!=false or not SOURCE.declared_exclusion("NpcClass",SOURCE.row("NpcClass",npc_id)).is_empty(): return _failure("source_test_or_dummy_npc")
	var link: Dictionary = _row("NpcSpawnPackTerritory", territory_link_id)
	if link.is_empty(): return _failure("territory_link_id_missing")
	if int(link.NpcSpawnPackID) != int(spawn.NpcSpawnPackID): return _failure("territory_link_pack_mismatch")
	var territory: Dictionary = _row("Territories", int(link.TerritoriesID))
	if territory.is_empty(): return _failure("territory_id_missing")
	var land: Dictionary = _row("Land", int(territory.LandID))
	if land.is_empty(): return _failure("land_id_missing")
	# Same shared rows as shared_copy(key, <lookup>); the lookup runs only when
	# the row is not shared yet.
	var category_key: String = "NpcCategory:%d" % int(npc.Category)
	var category: Variant = shared_cached(category_key)
	if category == null: category = shared_copy(category_key, _row("NpcCategory", int(npc.Category)))
	var attacks_key: String = "NpcAttack:%d" % npc_id
	var attacks: Variant = shared_cached(attacks_key)
	if attacks == null: attacks = shared_copy(attacks_key, SOURCE.related("NpcAttack","NpcClassID",npc_id))
	var attributes_key: String = "NpcAttribute:%d" % npc_id
	var attributes: Variant = shared_cached(attributes_key)
	if attributes == null: attributes = shared_copy(attributes_key, SOURCE.related("NpcAttribute","NpcClassID",npc_id))
	var schedules_key: String = "NpcSpawnPackSchedulePeriod:%d" % int(spawn.NpcSpawnPackID)
	var schedules: Variant = shared_cached(schedules_key)
	if schedules == null: schedules = shared_copy(schedules_key, SOURCE.related("NpcSpawnPackSchedulePeriod","NpcSpawnPackID",int(spawn.NpcSpawnPackID)))
	return {"ok": true, "npc": shared_copy("npc:%d" % npc_id, npc), "spawn_view": spawn.duplicate(true),
		"territory_link": link.duplicate(true), "territory": shared_copy("Territories:%d" % int(link.TerritoriesID), territory), "land": shared_copy("Land:%d" % int(territory.LandID), land),
		"sprite": _data.get("sprites", {}).get(str(int(npc.Sprite)), {}).duplicate(true),
		"category": category,
		"native_attacks": attacks,
		"native_attributes": attributes,
		"native_schedules": schedules,
		"world_activation": "not_authorized_by_join; schedule/limit/coordinate and pixel readiness still required"}

static func record(npc_id: int, spawn_view_id: int, territory_link_id: int, compatibility: Dictionary = {}, allowed_limit_sets: Array = [0]) -> Dictionary:
	var joined: Dictionary = context(npc_id, spawn_view_id, territory_link_id, allowed_limit_sets)
	if not bool(joined.ok): return {}
	var local: Dictionary = compatibility.duplicate(true)
	# Existing source3 identity/animation/loot fields must not accidentally address
	# a different game's NPC or reuse its generated silhouette for this source ID.
	for key: String in ["sourceId", "source_id", "source_npc_id", "source_m_original", "source_m_previous_application", "source_m_spawn_npc_level", "visual", "image_path", "animation_profile", "animation_id", "drop", "gold"]:
		local.erase(key)
	var compatibility_keys: Array = local.keys()
	local["source_m_spawn_npc_level"] = int(joined.spawn_view.NpcLevel)
	var result: Dictionary = BASE.npc_record(npc_id, local)
	result.erase("source_m_previous_application")
	# Same NpcClass row as the context's (BASE.npc), shared read-only.
	if result.get("source_m_original") is Dictionary and result.source_m_original == joined.npc: result["source_m_original"] = joined.npc
	result["source"] = "lineagem_base508"
	result["sourceId"] = "lineagem_base508:npc:%d:spawn:%d:territory:%d" % [npc_id, spawn_view_id, territory_link_id]
	result["source_m_sprite_id"] = int(joined.npc.Sprite)
	result["source_m_spawn_view_id"] = spawn_view_id
	result["source_m_territory_link_id"] = territory_link_id
	result["source_m_context"] = joined
	result["source_m_motion_status"] = joined.sprite.get("status", "source_declaration_missing")
	result["source_m_pixel_status"] = "current523_source_bank_selection_and_actual_pixels_required"
	result["source_m_definition_snapshot"]="patch523"
	result["source_m_definition_archive_sha256"]=SOURCE.SOURCE_SHA
	result["source_m_current523_final"]=true
	result["source_m_local_compatibility_keys"] = compatibility_keys
	result["source_m_combat_contract"] = "HP/MP/AC/MR/Exp and context level are native; other combat parameters remain explicit host compatibility."
	result["source_m_drop_contract"] = "No source drop probability or quantity supplied; no native loot schedule inferred."
	result["catalog_only"] = true
	result["drop"] = []
	result["gold"] = 0
	return result

static func motion(sprite_id: int) -> Dictionary:
	ensure_loaded()
	return _data.get("sprites", {}).get(str(sprite_id), {}).duplicate(true)

static func counts() -> Dictionary:
	ensure_loaded()
	return _data.get("counts", {}).duplicate(true)

static func map_bindings() -> Array:
	ensure_loaded()
	return _data.get("map_bindings", []).duplicate(true)
