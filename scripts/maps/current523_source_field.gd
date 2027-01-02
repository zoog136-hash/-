extends "res://scripts/maps/current523_aden_source_field.gd"
## Common terrain field for a selected native M Land, with an explicit own rule.
## Logical identity is never inferred from a numeric physical folder name.
const FISHING = preload("res://scripts/content523/angling_removed523.gd")
const GEOGRAPHIC_CONTRACT="CURRENT523_S32_OWN_SOURCE_FIELD_V1"
const SOURCE_PACK = preload("res://scripts/maps/current523_source_pack.gd")
const PACKED_SOURCE = preload("res://scripts/maps/current523_source_pack_packed.gd")
const CHECKED_BYTES = preload("res://scripts/resources/checked_resource_bytes.gd")
const MAP_IMAGES = preload("res://scripts/maps/current523_map_images.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const MAP_BACKGROUND = preload("res://scripts/maps/current523_map_background.gd")
var native_land: Dictionary = {}
var source_asset: String = ""
var catalog_root: String = ""
var catalog_sha256: String = ""
var availability: Dictionary = {}
var unavailable_sources: Dictionary = {}

func configure_current523(_raw_root: String, _interpretation: Dictionary = {}) -> bool:
	return _fail("공통 필드는 명시된 카탈로그 SHA와 논리 Land ID가 필요합니다.")

## New reader for every configured or closed field. Never reuse a path
## between two admissions, even when the Land and manifest pin look equal.
func static_pursuit_epoch() -> int:
	return _raw.get_instance_id() if loaded and has_meta("current523_generic_field") and not catalog_sha256.is_empty() else 0

func _new_path_navigator() -> OriginalSourceNavigation:
	if static_pursuit_epoch() == 0 or policy.get("attribute_rule") != CLIENT_RULE:
		return super._new_path_navigator()
	var navigator := Verified523Search.new()
	navigator.source = self
	navigator.grid_size = Vector2i(width,height)
	navigator.origin_offset = coordinates.origin
	return navigator

func configure_catalog(directory: String, expected_manifest_sha256: String, land_id: int, interpretation: Dictionary = {}) -> bool:
	var originals = SOURCE_PACK.new()
	if not originals.load_catalog(directory,expected_manifest_sha256): return _fail(originals.problem)
	return configure_verified_catalog(originals,expected_manifest_sha256,land_id,interpretation)

## Each admission selects its own verified reader. The renderer uses its
## read-only job API and keeps a reference even when the field is retired.
func selected_source_reader(root: String, manifest_sha256: String) -> RefCounted:
	if not loaded or not _raw is SOURCE_PACK or root != catalog_root or manifest_sha256 != catalog_sha256:
		return null
	return _raw

func configure_verified_catalog(catalog: RefCounted, expected_manifest_sha256: String, land_id: int, interpretation: Dictionary = {}) -> bool:
	close()
	problem = ""
	if not _configure_policy(interpretation): return false
	if not catalog is SOURCE_PACK or not SOURCE_PACK.S32_FORMAT._sha(expected_manifest_sha256) or catalog.catalog_identity().get("manifest_sha256")!=expected_manifest_sha256: return _fail("검증된 동일 SHA 카탈로그가 필요합니다.")
	var originals: RefCounted=PACKED_SOURCE.of(catalog)
	if originals==null: return _fail("검증된 카탈로그 복사에 실패했습니다.")
	var directory: String=originals.catalog_directory()
	var record: Dictionary = originals.land_record(land_id)
	if record.is_empty(): return _fail("선택한 논리 Land 선언이 없습니다.")
	if record.policy_status!="classified" or not record.excluded_content.is_empty() or FISHING.land(land_id): return _fail("제외되었거나 범위가 미확인인 콘텐츠는 열지 않습니다.")
	var declaration: Dictionary = record.declaration
	if not originals.select_asset(str(declaration.AssetPath)): return _fail(originals.problem)
	_raw = originals
	native_land = declaration.duplicate(true)
	source_asset = str(declaration.AssetPath)
	catalog_root = directory
	catalog_sha256 = expected_manifest_sha256
	availability = originals.read_metadata().asset
	var minimum := Vector2i(2147483647,2147483647)
	var maximum := Vector2i(-2147483647,-2147483647)
	var supported: Dictionary = {}
	for member: String in originals.supported_s32_members(): supported[member]=true
	for member: String in originals.source_members():
		var ready: bool = supported.has(member)
		var origin: Variant = SOURCE_PACK.candidate_origin(member)
		if origin == null and ready: origin = _inferred_origin(member, originals.source_metadata(member))
		if origin==null:
			if ready: unplaced_members.append(member)
			else: unavailable_sources[member]=str(originals.source_metadata(member).get("status","unsupported"))
			continue
		# Missing expected chunks contribute only to declared extent, never floor.
		minimum = minimum.min(origin)
		maximum = maximum.max(origin+Vector2i(64,64))
		if not ready: unavailable_sources[member]=str(originals.source_metadata(member).get("status","unavailable")); continue
		if _source_chunks.has(origin): return _fail("서로 다른 원문이 같은 후보 청크에 대응합니다.")
		source_origins[member]=origin
		_source_chunks[origin]=member
	if source_origins.is_empty(): return _fail("이 Land에는 검증된 배치 가능 S32 원문이 없습니다.")
	source_bounds=Rect2i(minimum,maximum-minimum)
	if not coordinates.configure([minimum.x,minimum.y],[source_bounds.size.x,source_bounds.size.y],policy.coordinate_mapping): return _fail("선택한 원문의 후보 좌표 범위가 지원되지 않습니다.")
	width=source_bounds.size.x; height=source_bounds.size.y
	bounds=coordinates.canvas_bounds()
	astar=AStarGrid2D.new(); astar.region=Rect2i(0,0,1,1); astar.update()
	definition={"map_id":"m523_land_"+str(land_id),"source_map_id":land_id,"source_land_id":land_id,"source_asset_path":source_asset,"geographic_contract":GEOGRAPHIC_CONTRACT,"source_sha256":str(availability.source_inventory_sha256),"source_manifest_sha256":catalog_sha256,"origin":[minimum.x,minimum.y],"dimensions":[width,height],"layout_revision":5230001,"navigation":{"profile":OWN_PROFILE},"native_m_rules_verified":false}
	# The original Land name only; development tags are not shown in the game.
	# Korean original name (UIMapWorld.DescID -> DescData_Korean) when declared.
	var title: String = MAP_IMAGES.korean_name(land_id)
	if title.is_empty(): title = str(native_land.Name)
	data={"map_id":definition.map_id,"source_land_id":land_id,"map_name":title,"short_name":title,"source_land_name":str(native_land.Name),"layout_revision":5230001,"navigation_profile":str(policy.get("profile",OWN_PROFILE)),"spawn_position":[],"bounds":[bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y],"collision":[],"regions":[],"water":[],"roads":[],"surfaces":[],"npc_spawn":[],"monster_spawn":[],"portal":[],"navigation":{"profile":OWN_PROFILE},"camera":{"zoom":1.0,"offset":[0,-32],"follow_speed":8.0},"streaming":{"monster_sleep_distance":1600},"native_m_rules_verified":false}
	loaded=true
	if interpretation.has("spawn_source"):
		var entry: Variant=interpretation.spawn_source
		if not _integer_pair(entry): return _fail("원문 입장 좌표가 올바르지 않습니다.")
		var position: Vector2=coordinates.to_world(Vector2(entry[0],entry[1]))
		if not point_clear(position,4): return _fail("입장 셀을 자체 통행에서 확인하지 못했습니다.")
		data.spawn_position=[position.x,position.y]
	set_meta("current523_source_field",true)
	set_meta("current523_generic_field",true)
	return true

## On-demand diagnostic, not a background draw or a terrain admission gate.
func source_background_binding() -> Dictionary:
	if not loaded or not has_meta("current523_generic_field"):
		return {"ok": false, "reason": "background_requires_current523_field", "draw_ready": false}
	return MAP_BACKGROUND.describe(int(native_land.get("ID", -1)))

## The minimap may retain this small display copy after the field is closed.
## No live field, navigation cache, or previous verdict is retained.
func fallback_overview_snapshot() -> Dictionary:
	if not loaded or overview == null or not _raw_failures.is_empty(): return {}
	return {"identity": _fallback_overview_identity().duplicate(true), "texture": overview}

func _fallback_overview_identity() -> Array:
	return [catalog_root, catalog_sha256, source_asset, source_bounds, policy, source_origins]

func adopt_fallback_overview(snapshot: Dictionary) -> bool:
	if not loaded or not snapshot.get("texture") is ImageTexture or snapshot.get("identity") != _fallback_overview_identity(): return false
	# Confirm the same stored bytes without decoding/validating the sections a
	# second time for display. Navigation still verifies its own reads.
	var asset_root: String = SOURCE_PACK._asset_root(source_asset).trim_suffix("/")
	if asset_root.is_empty(): return false
	var source_directory: String = catalog_root.path_join("originals").path_join(asset_root)
	if not SOURCE_PACK._no_links(source_directory): return false
	var directory := DirAccess.open(source_directory)
	if directory == null: return false
	for member: String in source_origins:
		var metadata: Dictionary = _raw.source_metadata(member)
		var storage: Dictionary = SOURCE_PACK._storage(metadata)
		if storage.is_empty() or metadata.get("path") != storage.path: return false
		var path: String = catalog_root.path_join(storage.path)
		if path.get_base_dir() != source_directory or directory.is_link(path.get_file()): return false
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() != int(storage.bytes): return false
		if CHECKED_BYTES.read(file, int(storage.bytes), storage.sha256).is_empty(): return false
	overview = snapshot.texture
	return true


func region_at(point: Vector2) -> Dictionary:
	# Original UIMapArea zone name (e.g. 기란 마을) when the player stands in
	# one. The type is "safe" inside an original village (is_safe:
	# TerritoriesVillage, the rule player damage and PvP already use).
	var id: String = "m523_land_"+str(native_land.get("ID",-1))
	var name: String = str(data.get("map_name","원문 필드"))
	if loaded and coordinates.valid and point.is_finite():
		var source: Vector2 = coordinates.to_source(point)
		if source.is_finite():
			var zone: Dictionary = MAP_IMAGES.area_at(int(native_land.get("ID",-1)),Vector2i(floori(source.x),floori(source.y)))
			if not zone.is_empty():
				name = str(zone.name)
				id += ":area:"+str(zone.area_id)
	var safe: bool = point.is_finite() and is_safe(point)
	return {"id":id,"name":name,"type":"safe" if safe else "neutral","color":"738e81","native_m_rules_verified":safe}

# Worker publications never modify the active navigation LRU. A small mailbox
# only holds floor/attribute sections until a real collision lookup needs one.
const RENDER_COLLISION_LIMIT: int=8
var _render_collision: Dictionary={}
var _render_collision_hits: int=0
var _nav_to_render_hits: int=0

func _same_chunk_source(member: String, root: String, pin: String, asset: String) -> bool:
	return loaded and has_meta("current523_generic_field") and not pin.is_empty() \
		and root==catalog_root and pin==catalog_sha256 and asset==source_asset and source_origins.has(member)

## Called on the main thread after the renderer worker has finished validating
## the exact manifest member. Do not publish worker failures or replace an
## existing navigation verdict (including an already rejected read).
func offer_renderer_collision(member: String, root: String, pin: String, asset: String, candidate: Dictionary) -> bool:
	if not _same_chunk_source(member,root,pin,asset) or _raw_cache.has(member) or _raw_failures.has(member): return false
	var meta: Dictionary = _raw.source_metadata(member)
	if meta.is_empty() or candidate.get("member")!=member or candidate.get("source_sha256")!=meta.get("sha256") or candidate.get("asset_path")!=asset: return false
	var sections: Variant = candidate.get("sections",{})
	if not sections is Dictionary: return false
	var floor_bytes: Variant = sections.get("floor")
	var attributes: Variant = sections.get("attributes")
	if not floor_bytes is PackedByteArray or floor_bytes.size()!=32768 or not attributes is PackedByteArray or attributes.size()!=16384: return false
	_render_collision.erase(member)
	while _render_collision.size()>=RENDER_COLLISION_LIMIT: _render_collision.erase(_render_collision.keys()[0])
	_render_collision[member]={"source_sha256":candidate.source_sha256,"sections":{"floor":floor_bytes,"attributes":attributes}}
	# The worker's small-obstacle result; _small_obstacle_navigation uses it
	# only when its key still names exactly these bytes and this rule.
	var job: Variant = candidate.get("small_obstacle_job")
	if job is Dictionary and (job as Dictionary).get("cells") is PackedInt32Array:
		_render_collision[member]["small_obstacle_job"] = job
	return true

func _take_renderer_collision(member: String) -> Dictionary:
	var verified: Dictionary = _render_collision.get(member,{})
	if not verified.is_empty():
		_render_collision.erase(member)
		_render_collision_hits+=1
		FRAME_HITCH.count("map.s32_renderer_to_nav")
	return verified

## A synchronous collision miss might have won the race. A full navigation
## read already validated all original sections, so pass those read-only
## bytes to the renderer worker rather than reopen and rehash the same file.
func verified_navigation_chunk_for_renderer(member: String, root: String, pin: String, asset: String) -> Dictionary:
	if not _same_chunk_source(member,root,pin,asset): return {}
	var row: Dictionary = _raw_cache.get(member,{})
	if row.get("asset_path")!=asset or not row.get("sections",{}).has("tail"): return {}
	_nav_to_render_hits+=1
	FRAME_HITCH.count("map.s32_nav_to_renderer")
	# Return separate wrappers; packed bytes share storage until written.
	var result: Dictionary=row.duplicate()
	result.sections=(row.sections as Dictionary).duplicate()
	return result

func shared_chunk_metrics() -> Dictionary:
	return {"renderer_to_nav":_render_collision_hits,"nav_to_renderer":_nav_to_render_hits,
		"renderer_collision_waiting":_render_collision.size(),"renderer_collision_limit":RENDER_COLLISION_LIMIT}

func scope_metrics() -> Dictionary:
	# Asset selection already verified this count against the pinned inventory,
	# including unavailable members. A diagnostic does not need a sorted listing.
	var expected: int = 0
	if loaded:
		expected = int(availability.source_count) if availability.has("source_count") else _raw.source_members().size()
	return {"loaded":loaded,"native_land_id":native_land.get("ID",-1),"native_asset_path":source_asset,"source_manifest_sha256":catalog_sha256,"expected_sources":expected,"ready_placed_sources":source_origins.size(),"unplaced_sources":unplaced_members.size(),"inferred_placements":inferred_placements.duplicate(true),"unavailable_sources":unavailable_sources.duplicate(),"asset_status":availability.get("status","unavailable"),"native_m_rules_verified":false}

func _fail(message: String) -> bool:
	close()
	problem = message
	return false

func close() -> void:
	super.close()
	_render_collision.clear()
	_render_collision_hits=0
	_nav_to_render_hits=0
	native_land.clear(); source_asset=""; catalog_root=""; catalog_sha256=""
	availability.clear(); unavailable_sources.clear()
	if has_meta("current523_generic_field"): remove_meta("current523_generic_field")

func source_geographic_contract() -> Dictionary:
	if not loaded or not has_meta("current523_generic_field"): return {}
	return {"schema":1,"geographic_contract":GEOGRAPHIC_CONTRACT,"native_land_id":int(native_land.ID),"native_land":native_land.duplicate(true),"native_asset_path":source_asset,"source_snapshot":523,"source_manifest_sha256":catalog_sha256,"source_inventory_sha256":definition.get("source_sha256",""),"native_land_table_sha256":SOURCE_PACK.LAND_SHA256,"coordinate_profile":"OWN_8HEX_64CELL_24X12_V1","collision_profile":OWN_PROFILE,"own_policy":policy.duplicate(true),"manifest_identity_verified":true,"source_bytes_verified_on_read":true,"native_m_rules_verified":false,"scope":scope_metrics()}

func choose_source_landing(declared_bounds: Array, selection_policy: String = "EXACT_POINT_ONLY", search_budget: int = 4096) -> Dictionary:
	var result: Dictionary={"ok":false,"reason":"invalid_bounds","selection_policy":selection_policy,"native_landing_rule_verified":false}
	if not loaded: result.reason="source_field_unavailable"; return result
	if declared_bounds.size()!=4 or search_budget<1 or search_budget>65536: return result
	for value: Variant in declared_bounds:
		if not SOURCE_PACK.S32_FORMAT._uint(value,65535): return result
	var minimum:=Vector2i(int(declared_bounds[0]),int(declared_bounds[1]))
	var maximum:=Vector2i(int(declared_bounds[2]),int(declared_bounds[3]))
	if minimum.x>maximum.x or minimum.y>maximum.y: result.reason="inverted_bounds"; return result
	if selection_policy not in ["EXACT_POINT_ONLY","OWN_FIRST_CLEAR_IN_DECLARED_REGION_V1"]: result.reason="unknown_landing_policy"; return result
	if minimum!=maximum and selection_policy=="EXACT_POINT_ONLY": result.reason="area_target_requires_explicit_own_policy"; return result
	var rows: Dictionary = _landing_chunk_rows(_source_origin(minimum), _source_origin(maximum))
	var row_origins: Array = rows.keys()
	row_origins.sort()
	var inspected: int=0
	for row_y: int in row_origins:
		var columns: Array = rows[row_y]
		columns.sort()
		for y: int in range(maxi(minimum.y, row_y), mini(maximum.y, row_y + 63) + 1):
			for column_x: int in columns:
				for x: int in range(maxi(minimum.x, column_x), mini(maximum.x, column_x + 63) + 1):
					if inspected>=search_budget: result.reason="search_budget_exhausted"; result.inspected_cells=inspected; return result
					inspected+=1
					var cell:=Vector2i(x,y)
					var info: Dictionary=source_cell_info(cell)
					if info.status=="source_integrity_failure": result.reason="source_integrity_failure"; return result
					if not info.walkable: continue
					var position: Vector2=coordinates.to_world(Vector2(cell))
					if not point_clear(position,4.0): continue
					result.merge({"ok":true,"reason":"","source_cell":cell,"source_components":[x+0.5,y+0.5],"world_position":position,"source_info":info.duplicate(true),"inspected_cells":inspected,"declared_bounds":declared_bounds.duplicate(),"geographic_contract":source_geographic_contract()},true)
					return result
	result.reason="no_confirmed_clear_cell"; result.inspected_cells=inspected
	return result

## An uninstalled chunk cannot supply a landing cell. Keep row-major order
## within the installed chunks without spending the search budget on holes.
func _landing_chunk_rows(first: Vector2i, last: Vector2i) -> Dictionary:
	if first == last:
		return {first.y:[first.x]} if _source_chunks.has(first) else {}
	var rows: Dictionary = {}
	for origin: Vector2i in _source_chunks:
		if origin.x < first.x or origin.x > last.x or origin.y < first.y or origin.y > last.y: continue
		var columns: Array = rows.get_or_add(origin.y, [])
		columns.append(origin.x)
	return rows
