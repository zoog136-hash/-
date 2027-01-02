extends "res://scripts/maps/source_map_runtime_renderer.gd"
## Stored-pixel display for source fields and the retained legacy overlay.
## The selected field owns movement; rendering never infers native collision.
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
signal safe_return_requested(reason: String)
## The actor stood on a blocked or unsupported cell and was moved back onto
## the map (nearest own-clear cell, else the owner's village fallback).
signal actor_position_recovered(detail: Dictionary)

const RETIRED_MAP_JOBS = preload("res://scripts/maps/current523_retired_map_jobs.gd")
const RAW = preload("res://scripts/maps/current523_aden_pack.gd")
const GENERIC_RAW = preload("res://scripts/maps/current523_source_pack.gd")
const PACKED_RAW = preload("res://scripts/maps/current523_source_pack_packed.gd")
const GENERIC_TILES = preload("res://scripts/maps/current523_tile_pack.gd")
const TILES = preload("res://scripts/maps/current523_tile_review_pack.gd")
const REVIEW = preload("res://scripts/maps/current523_aden_review.gd")
const STATIC_SPR = preload("res://scripts/maps/current523_static_spr.gd")
const BANK_OBJECTS = preload("res://scripts/maps/current523_bank_objects.gd")
const USAGE=preload("res://scripts/maps/current523_map_usage.gd")
const MAP_BACKGROUND=preload("res://scripts/maps/current523_map_background.gd")
const DREAM_SHADER=preload("res://scripts/maps/current523_dream_background.gdshader")
const GRID_SHA256: String = "30229ce7fd95656519ff73a47515ac2ac277983022ebc262b084c134a2b80d53"
const GRID_ORIGIN: Vector2i = Vector2i(32448, 32064)
const GRID_SIZE: Vector2i = Vector2i(1856, 1536)
# Group projected chunk bounds into coarse buckets. An exact intersection
# still decides coverage; small maps and exceptional spans use the linear scan.
const CHUNK_BUCKET_PX: int = 2048
const CHUNK_INDEX_MIN: int = 64
const CHUNK_BUCKET_SPAN_LIMIT: int = 64
const CHUNK_INDEX_ENTRY_LIMIT: int = 65536
const RAW_CHUNK_LIMIT: int = 48
const VISIBLE_CHUNK_LIMIT: int = 48
const VISIBLE_ATLAS_LIMIT: int = 256
const DRAW_COMMAND_LIMIT: int = 65536
const DELTA_LIMIT: float = 48.0
## Ground baking: the tile layers are drawn once per BLOCK x BLOCK world-pixel
## block into its own render target, and the screen draws the visible block
## images. Before, every refresh outside the built margin re-walked every
## record of every visible chunk (8,192 floor words each, plus covers and
## objects) and re-issued every 24 px tile draw (tens of thousands per frame
## build): the phone's map_renderer 130-150 ms/s and a stall per walk step.
## Each block holds every record whose 24 px rect meets it, in the original
## order (layer, then sorted member, then record), clipped to the block, so the
## block images side by side are the same picture as the direct layer pass.
const BLOCK: int = 512
const BLOCK_SHIFT: int = 9 # BLOCK == 1 << BLOCK_SHIFT
const TILE_PX: int = 24
## Baked blocks kept, 2 MiB each: 1 MiB of colour and, for every viewport of the
## engine even without 3D, 1 MiB of depth. 32 MiB at most; a phone screen with
## the build margin uses 9-12 (measured 2027-01-02, 2000x897). Older blocks are freed and rebaked when seen
## again (523.637 ran with only 178 MB of device memory free, so this stays
## close to one screen and its margin).
const BLOCK_CACHE_LIMIT: int = 16
## Maximum new margin block images per refresh (also subject to the budget).
const MARGIN_BAKES_PER_REFRESH: int = 6
## Longest a new on-screen block waits for worker decodes before decoding the
## rest on the main thread (it shows nothing meanwhile). 250 ms was too short
## on the phone: after a teleport three blocks then decoded their atlases on
## the main thread in one frame (523.699: map.block_commands 2066 ms x3, a
## 2.1 s freeze). Workers finish well within this; it is only a safety net.
const ON_SCREEN_WAIT_MSEC: int = 3000
## On-screen blocks past the wait that may decode on the main thread in one
## refresh; the rest wait for the next refresh (0.05 s later).
const LATE_BAKES_PER_REFRESH: int = 1
## Decoded atlases kept for blocks still waiting to bake (~0.6 MB each).
const HELD_ATLAS_LIMIT: int = 128
## The built frame covers this much beyond the screen, so standing still or
## small moves reuse it instead of re-walking every visible chunk record.
const BUILD_MARGIN: float = 192.0
# Start the next window before the camera reaches its edge. Keep the same
# number of blocks in a window, so anticipation does not raise GPU residency.
const LOOK_AHEAD_SECONDS: float = 0.35
const MAX_LOOK_AHEAD: float = BUILD_MARGIN * 0.5
## Read-ahead (user 2026-12-02: "맵쪽도 개선해봐 케릭속도를 못따라와"): the
## blocks the actor is heading into, past the built margin, get their chunk
## reads and atlas decodes queued on workers this far ahead. Nothing is baked
## or held on the GPU for them; when the view reaches them their inputs are
## ready, instead of the screen waiting for the decode (phone: ~60 ms per
## atlas, several per block).
const READ_AHEAD_SECONDS: float = 1.2
const READ_AHEAD_MAX: float = 768.0
const READ_AHEAD_BLOCKS_PER_PASS: int = 3
const READ_AHEAD_INTERVAL: float = 0.15
## Read-ahead starts no decode while this many are already running.
const READ_AHEAD_DECODE_SLOTS: int = 4
var _read_ahead_clock: float = 0.0
## Frame spread (user report 2026-11-20, phone recording: running diagonally
## into new ground stalled about every 0.25 s). A frame build that left margin
## blocks unbaked used to clear the built view, so every 0.25 s refresh
## re-walked the whole screen, re-requested every block's atlases and re-laid
## out the map objects until the last margin block was baked (Linux, 1.8x run
## into new ground: map.build_frame 22 times in 4 s). Now the built view stays
## and only the blocks still missing bake, a few per frame within this budget
## (on-screen blocks first). Measured on the device itself.
const PENDING_BAKE_BUDGET_USEC: int = 4000
## Worker-capable frame builds stop starting blocks at this much work; the
## rest join the pending blocks. A single operation cannot be preempted.
const BUILD_BAKE_BUDGET_USEC: int = 4000
## A pending block whose atlases are still decoding is asked again after this.
const PENDING_RETRY_MSEC: int = 50
## Name labels of NPCs and portals (within 1400 px) are refreshed when the
## actor moved this far since the last refresh, not on every 0.25 s tick.
const MARKER_REFRESH_DISTANCE: float = 96.0
## Position problems (scope / entry) the owner can repair by moving the actor.
const POSITION_SCOPE_PROBLEM: String = "원문 자체 통행의 지원 영역 밖이므로 복귀합니다."
const POSITION_ENTRY_PROBLEM: String = "기존 통행 API에서 현재 위치를 확인하지 못했습니다."
## Own search radius (source cells) for putting the actor back on the map.
const RECOVERY_RADIUS_CELLS: int = 24

class TileGround extends Node2D:
	var renderer: Node
	func _draw() -> void:
		if is_instance_valid(renderer): renderer.call("_draw_tiles", self)

var problem: String = ""
var include_objects: bool = true
var _raw_sources: RefCounted
var _tile_pack: RefCounted
var _visual_delta := Vector2.ZERO
var _tile_ground: Node2D
var _static_spr: Node2D
## Why the 523 bank could not draw this map's objects ("" when it does).
var map_objects_problem: String = ""
var _static_tails: Dictionary = {}
var _configured: bool = false
var _return_pending: bool = false
var _member_origins: Dictionary = {}
var _overlap: Dictionary = {}
var _legacy_origins: Dictionary = {}
var _chunk_rects: Dictionary = {}
var _indexed_members: Array[String] = []
var _chunk_buckets: Dictionary = {}
## member -> {layer: PackedInt32Array(x, y, tile reference, ...)}. A reference is
## an unsigned 32-bit number: read it with & RECORD_REF (4294967295 = no tile).
const RECORD_REF: int = 0xFFFFFFFF
var _raw_chunks: Dictionary = {}
var _raw_recent: Array[String] = []
var _frame_commands: Dictionary = {}
var _built_view := Rect2() # World rect the current frame commands cover.
var prioritize_arrival_atlases: bool = false
var _arrival_view := Rect2()
const ARRIVAL_TILES = preload("res://scripts/maps/current523_arrival_tiles.gd")
var _arrival_tiles: RefCounted
var _arrival_keep: Array[Vector2i] = []
var _arrival_problem: String = ""
var _frame_atlases: Dictionary = {}
## Block cell -> {viewport, canvas, commands {layer: PackedInt64Array},
## atlases {tile_id: Texture2D}, count (records owned), draws, raw_ff, unresolved}.
var _blocks: Dictionary = {}
var _block_recent: Array[Vector2i] = []
var _blocks_include_objects: bool = true
var _visible_blocks: Array[Vector2i] = []
## Blocks of the built view not baked yet (atlas decode pending, or past the
## build's bake budget), baked by _bake_pending within the frame budget.
var _pending_blocks: Array[Vector2i] = []
## Pending block cell -> earliest msec to ask its atlases again.
var _pending_retry: Dictionary = {}
## Pending block cell -> its atlas IDs (PackedInt32Array), see _pending_tiles_ready.
var _pending_tiles: Dictionary = {}
# Partial block -> member -> unique atlas IDs. An installed member's records
# are immutable for this pack; retrying an adjacent read need not walk them.
var _pending_tile_members: Dictionary = {}
var _markers_at := Vector2.INF
var _collision_cell := Vector2i(-2147483648, -2147483648)
## On-screen block cell -> msec it started waiting for atlas decodes.
var _screen_wait: Dictionary = {}
var _background_atlases: bool = false
var _dream_background: Dictionary = {}
## Chunk member -> block cell -> {layer: record indexes}; dropped with the chunk.
var _chunk_bins: Dictionary = {}
## Resident S32 member -> (block x, block y, object policy) -> atlas IDs.
## Keep dense request lists across viewport eviction without retaining textures.
var _chunk_atlas_ids: Dictionary = {}
const MIN_ATLAS_CACHE_RECORDS: int = 64
const MAX_ATLAS_LISTS_PER_CHUNK: int = 64
## Chunk member -> worker read job (see _prefetch_chunk).
var _chunk_jobs: Dictionary = {}
## Task ids of _chunk_jobs / _block_jobs, kept apart from the job dictionaries:
## a worker fills its job (merge = resize) while it runs, so the main thread
## must not write or read that dictionary until the task finished (writing
## job["task"] after add_task raced the worker: "Invalid access to 'task'").
var _chunk_tasks: Dictionary = {}
## S32 chunk reads in flight at once.
const MAX_CHUNK_JOBS: int = 4
var _metrics: Dictionary = {}
var _last_actor_cell := Vector2i(-2147483648, -2147483648)
var _refresh_clock: float = 0.0
var _scope_clipped_records: int = 0
var _off_floor_decoration_records: int = 0
var _draw_generation: int=0
var _usage_generation: int=-1
var _visible_members: Array[String]=[]
## The object layer and visible chunk list its records were last built from.
## A periodic rebuild (the screen left the built margin) with the same chunks
## hands the objects the same records: re-laying out every holder there was
## pure cost (map.object_refresh while walking). refresh_visible() and a new
## object layer still refresh.
var _objects_built_for: Array=[]
var _force_objects_refresh: bool=true
## Owner-supplied fallback point (village return) when no clear cell is near.
var recovery_fallback: Callable = Callable()
var position_recoveries: int = 0
var last_position_recovery: Dictionary = {}
## Tile references the installed pack does not resolve: drawn as holes and
## counted instead of closing the 523 session (logged once per tile).
var unresolved_tile_refs: int = 0
var _unresolved_logged: Dictionary = {}
var _unreadable_chunks: Dictionary = {}


static func valid_delta(value: Vector2) -> bool:
	return value.is_finite() and absf(value.x) <= DELTA_LIMIT and absf(value.y) <= DELTA_LIMIT


static func project_storage(coordinates: RefCounted, origin: Vector2i, half_x: int, row_y: int) -> Vector2:
	# This is the existing display convention, not proof of a native M foot point.
	return coordinates.half_tile_position(origin, half_x, row_y)


static func profile_problem(value: PlayableField) -> String:
	if value != null and bool(value.get_meta("current523_source_field",false)):
		return "" if bool(value.get("loaded")) else "M 원문 필드를 확인하지 못했습니다."
	if value == null or not value is RemakePlayableField or not bool(value.get_meta("source_map84", false)):
		return "기존 아덴 통행 필드가 필요합니다."
	if value.definition.get("map_id") != "aden_world" or value.definition.get("source_map_id") != 4 or value.definition.get("source_sha256") != GRID_SHA256:
		return "이 실험에서 지원하는 아덴 통행 프로필이 아닙니다."
	var coordinates: RefCounted = value.coordinates
	if not coordinates.valid or coordinates.origin != GRID_ORIGIN or coordinates.dimensions != GRID_SIZE or coordinates.basis_x != Vector2(24, -12) or coordinates.basis_y != Vector2(24, 12) or coordinates.translation != Vector2(0, 768):
		return "기존 아덴 좌표 표시 기준이 변경되었습니다."
	var runtime: Variant = value.get("runtime_record")
	if not runtime is Dictionary or runtime.get("source_map_id") != 4 or runtime.get("target_map_id") != "aden_world" or not runtime.get("chunks") is Array:
		return "기존 아덴 원본 영역 선언이 없습니다."
	var grid: Variant = value.get("raw_grid")
	if not grid is RefCounted or grid.get("source_id") != 4 or grid.get("origin") != GRID_ORIGIN or grid.get("width") != GRID_SIZE.x or grid.get("height") != GRID_SIZE.y:
		return "기존 아덴 통행 격자가 변경되었습니다."
	var bytes: Variant = grid.get("bytes")
	if not bytes is PackedByteArray or bytes.size() != GRID_SIZE.x * GRID_SIZE.y or RAW._hash(bytes) != GRID_SHA256:
		return "기존 아덴 통행 데이터의 SHA256이 다릅니다."
	return ""


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_process(false)


func try_configure(value: PlayableField, actor: Node2D, raw_root: String, tile_root: String, visual_delta: Vector2, tile_manifest_sha256: String = "", verified_catalog: RefCounted = null, verified_tiles: RefCounted = null, prepare_arrival: bool = false) -> bool:
	if _configured:
		return false
	problem = ""
	failure = ""
	_return_pending = false
	var rejected: String = profile_problem(value)
	if not rejected.is_empty(): return _fail(rejected)
	if not is_instance_valid(actor) or not actor.is_inside_tree() or not actor.global_position.is_finite():
		return _fail("현재 플레이어 위치를 확인할 수 없습니다.")
	if not valid_delta(visual_delta): return _fail("표시 오프셋은 각 축 -48~48픽셀이어야 합니다.")
	var generic: bool=bool(value.get_meta("current523_generic_field",false))
	var originals: RefCounted
	var tiles: RefCounted
	if generic:
		if verified_catalog!=null:
			if verified_catalog.get_script()!=GENERIC_RAW or verified_catalog.catalog_directory()!=raw_root or verified_catalog.catalog_identity().get("manifest_sha256")!=str(value.get("catalog_sha256")): return _fail("표시 카탈로그의 원문 identity가 다릅니다.")
			if value.has_method("selected_source_reader"):
				originals = value.selected_source_reader(raw_root, str(value.get("catalog_sha256")))
			if originals == null:
				originals = PACKED_RAW.of(verified_catalog)
				if not originals.select_asset(str(value.get("source_asset"))): return _fail(originals.problem)
		else:
			originals=PACKED_RAW.new()
			if not originals.load_pack(raw_root,str(value.get("catalog_sha256")),str(value.get("source_asset"))): return _fail(originals.problem)
		if verified_tiles!=null:
			if verified_tiles.get_script()!=GENERIC_TILES or verified_tiles.verified_identity()!={"root":tile_root,"manifest_sha256":tile_manifest_sha256}: return _fail("표시 타일팩의 원문 identity가 다릅니다.")
			tiles=verified_tiles
		else:
			tiles=GENERIC_TILES.new()
			if not tiles.load_pack(tile_root,tile_manifest_sha256): return _fail(tiles.problem)
	else:
		originals=RAW.new()
		if not originals.load_pack(raw_root): return _fail(originals.problem)
		tiles=TILES.new()
		if not tiles.load_pack(tile_root): return _fail(tiles.problem)
	field = value
	source = value as OriginalPlayableField
	player = actor
	_dream_background = {}
	if generic and int(value.definition.get("source_land_id",-1)) == MAP_BACKGROUND.DREAM_LAND:
		_dream_background = MAP_BACKGROUND.dream_layers(MAP_BACKGROUND.DREAM_LAND,str(value.get("source_asset")))
		print("CURRENT523_DREAM_BACKGROUND ready=",not _dream_background.is_empty())
	var source_owned: bool = bool(value.get_meta("current523_source_field",false))
	if source_owned:
		record = {"chunks":[]}
		for origin: Vector2i in value.source_chunk_origins().values():
			record.chunks.append({"world_bounds":[origin.x,origin.y,origin.x+63,origin.y+63]})
	else: record = value.get("runtime_record")
	_raw_sources = originals
	_tile_pack = tiles
	# Atlases are only read to bake ground blocks (see compress_for_gpu).
	if "compress_for_gpu" in tiles: tiles.set("compress_for_gpu", false)
	# Decoded atlases stay until the blocks waiting for them have baked.
	if "hold_published" in tiles: tiles.set("hold_published", true)
	_background_atlases = "background_only" in tiles
	if _background_atlases: tiles.set("background_only", true)
	# Draw lists on workers with the real pack (its tile table is read-only).
	block_jobs_enabled = "hold_published" in tiles
	_visual_delta = visual_delta
	_member_origins.clear(); _legacy_origins.clear(); _chunk_rects.clear()
	_chunk_buckets.clear(); _indexed_members.clear()
	# Old workers may still own the previous immutable overlap table.
	_overlap = {}
	_drop_chunk_jobs()
	_raw_chunks.clear(); _raw_recent.clear(); _frame_commands.clear(); _frame_atlases.clear()
	_chunk_bins.clear(); _chunk_atlas_ids.clear(); _clear_blocks()
	_scope_clipped_records = 0
	_off_floor_decoration_records = 0
	for row: Variant in record.chunks:
		var bounds: Variant = row.get("world_bounds") if row is Dictionary else null
		if not bounds is Array or bounds.size() != 4:
			return _fail("기존 아덴 그림 영역이 유효하지 않습니다.")
		for component: Variant in bounds:
			if not RAW._uint(component, 65535): return _fail("기존 아덴 그림 영역 좌표가 유효하지 않습니다.")
		var origin := Vector2i(int(bounds[0]), int(bounds[1]))
		if int(bounds[2]) - origin.x != 63 or int(bounds[3]) - origin.y != 63 or origin.x % 64 != 0 or origin.y % 64 != 0:
			return _fail("기존 아덴 그림 청크의 범위가 다릅니다.")
		_legacy_origins[origin] = true
	var members: Array = originals.supported_s32_members() if generic else originals.source_members()
	var source_origins: Dictionary=value.source_chunk_origins() if source_owned else {}
	for member: String in members:
		# Source navigation and pixels must consume the SAME explicit placement.
		# The legacy overlay still has no inferred member or native coordinate rule.
		var origin: Variant = source_origins.get(member) if source_owned else REVIEW.candidate_origin(member)
		if origin == null: continue
		_member_origins[member] = origin
		if _legacy_origins.has(origin):
			if _overlap.has(origin): return _fail("표시 원문의 배치가 기존 청크와 겹칩니다.")
			_overlap[origin] = member
			_chunk_rects[member] = _candidate_rect(origin)
	if _overlap.is_empty(): return _fail("기존 아덴 그림과 M 표시 후보의 공통 영역이 없습니다.")
	_index_chunk_rects()
	var scope: String = _scope_problem()
	if not scope.is_empty(): return _fail(scope)
	if not field.point_clear(player.global_position, 4.0):
		return _fail(POSITION_ENTRY_PROBLEM)
	_ensure_ground()
	var spr_options: Dictionary = STATIC_SPR.read_options()
	if spr_options.enabled:
		if not source_owned: return _fail("정적 SPR 자체 표시는 원문 통행 필드에서만 지원합니다.")
		_static_spr=STATIC_SPR.new()
		_static_spr.name="Current523SourceStaticSPR"
		if not _static_spr.configure(spr_options,field.coordinates):
			var detail: String=_static_spr.problem
			_static_spr.free();_static_spr=null
			return _fail(detail)
		add_child(_static_spr)
		_static_spr.position=_visual_delta
	elif source_owned and not BANK_OBJECTS.bank_selection().is_empty():
		# Without the separate static SPR selection, the installed 523 SP2 bank
		# draws the map's objects. A failure leaves the terrain shown as before.
		var objects: Node2D=BANK_OBJECTS.new()
		objects.name="Current523BankMapObjects"
		objects.sprite_load_budget_usec=objects.FRAME_SPRITE_LOAD_BUDGET_USEC
		if objects.configure(BANK_OBJECTS.bank_selection(),field.coordinates):
			_static_spr=objects
			add_child(_static_spr)
			_static_spr.position=_visual_delta
		else:
			map_objects_problem=objects.problem
			objects.free()
	_force_objects_refresh = true
	# The controller is still validating the hidden field. Limit its first
	# build to the arrival view while the old renderer is needed for rollback.
	if prepare_arrival:
		_arrival_view = _view_rect()
		if generic and block_jobs_enabled and tiles.get_script() == GENERIC_TILES:
			_arrival_tiles = ARRIVAL_TILES.new()
	if not _build_frame(): return false
	_configured = true
	y_sort_enabled = true
	_last_actor_cell = field.world_to_cell(player.global_position)
	if not prepare_arrival:
		_refresh_markers()
		_refresh_collision()
	set_process(true)
	return true


func configure(value: PlayableField, actor: Node2D) -> void:
	# The controller supplies verified inputs through try_configure first.
	if not _configured or value != field or actor != player:
		_fail("M 표시 실험은 명시적인 팩과 통행 프로필 설정이 필요합니다.")
		return
	_built_view = Rect2()
	refresh_visible()


func _ensure_ground() -> void:
	if not is_instance_valid(_tile_ground):
		var node := TileGround.new()
		node.renderer = self
		node.name = "Current523ExperimentalTiles"
		node.z_index = -4096
		node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# Block images hold colour already multiplied by alpha (mix blending
		# onto a transparent target), so they are laid down premultiplied.
		var blend := CanvasItemMaterial.new()
		blend.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
		node.material = blend
		add_child(node)
		_tile_ground = node
	_tile_ground.position = _visual_delta


func set_visual_delta(value: Vector2) -> bool:
	if not valid_delta(value): return false
	_visual_delta = value
	if is_instance_valid(_tile_ground): _tile_ground.position = value
	if is_instance_valid(_static_spr): _static_spr.position = value
	if is_instance_valid(_inspector): _inspector.position = value
	_built_view = Rect2()
	if _configured: refresh_visible()
	return _configured


## The static SPR layer's metrics are read only here, fresh: they are not
## copied into _metrics on every object refresh (that copy was never read).
func frame_metrics() -> Dictionary:
	var result: Dictionary=_metrics.duplicate(true)
	if is_instance_valid(_static_spr): result["static_spr"]=_static_spr.metrics()
	return result


func prepare_static_spr_options(value: Dictionary) -> Dictionary:
	# Runtime input for the existing settings button, not an inspection render.
	# Leave the current consumer and field untouched until settings are saved.
	if not _configured or field==null:return {"ok":false,"problem":"현재 지도 표시가 준비되지 않았습니다."}
	var checked: Dictionary=STATIC_SPR.validate(value)
	if checked.is_empty():return {"ok":false,"problem":"정적 SPR 설정을 읽을 수 없습니다."}
	var candidate: Node2D=null
	if checked.enabled:
		if not bool(field.get_meta("current523_source_field",false)):
			return {"ok":false,"problem":"정적 SPR은 원문 이동 필드에서 연결해 주세요."}
		candidate=STATIC_SPR.new()
		candidate.name="Current523SourceStaticSPR"
		if not candidate.configure(checked,field.coordinates):
			var detail: String=candidate.problem
			candidate.free()
			return {"ok":false,"problem":detail}
		candidate.position=_visual_delta
		var records: Dictionary=_visible_static_records()
		candidate.refresh(records.records,int(records.malformed))
	return {"ok":true,"candidate":candidate,"options":checked,"renderer_id":get_instance_id()}


func commit_static_spr_options(prepared: Dictionary) -> void:
	# Called synchronously by the owning controller after its atomic config save.
	# No field, movement, collision, portal, camera or map-time state is replaced.
	var prior: Node2D=_static_spr
	_static_spr=prepared.candidate
	if is_instance_valid(prior):
		prior.hide();prior.set_process(false)
		remove_child(prior);prior.queue_free()
	_metrics.erase("static_spr")
	if is_instance_valid(_static_spr):
		add_child(_static_spr)
		_static_spr.position=_visual_delta
		_static_spr.show();_static_spr.queue_redraw()


func _visible_static_records() -> Dictionary:
	var records: Array[Dictionary]=[]
	var malformed: int=0
	for member: String in _visible_members:
		var tail: Dictionary=_static_tails.get(member,{})
		if not tail.get("ok",false):malformed+=1;continue
		records.append_array(tail.records)
	return {"records":records,"malformed":malformed}


func _scope_problem() -> String:
	if field == null or not is_instance_valid(player): return "기존 아덴 필드가 없습니다."
	if bool(field.get_meta("current523_source_field",false)):
		if not bool(field.get("loaded")) or not str(field.get("problem")).is_empty(): return "M 원문 이동 필드에 오류가 있어 복귀합니다."
		if not actor_point_ok(player.global_position):
			# Runtime only (never during try_configure): move the actor back onto
			# the map rather than closing the session and dropping to the old map.
			if _recover_actor_position(): return ""
			return POSITION_SCOPE_PROBLEM
		return ""
	if field.definition.get("source_map_id") != 4 or field.definition.get("map_id") != "aden_world" or field.definition.get("source_sha256") != GRID_SHA256:
		return "기존 아덴 필드가 변경되어 표시 실험을 종료합니다."
	var grid: Variant = field.get("raw_grid")
	if not grid is RefCounted or not grid.get("bytes") is PackedByteArray or grid.bytes.size() != GRID_SIZE.x * GRID_SIZE.y:
		return "기존 아덴 통행 데이터가 더 이상 열려 있지 않습니다."
	if not player.global_position.is_finite(): return "플레이어 위치가 유효하지 않습니다."
	if not support_world_point(player.global_position):
		return "M 표시와 기존 아덴 통행의 공통 영역 밖이므로 기존 화면으로 돌아갑니다."
	return ""


## A point the 523 source session can keep the actor on.
func actor_point_ok(point: Vector2) -> bool:
	return field != null and point.is_finite() and support_world_point(point) and field.point_clear(point,4)


func _recover_actor_position() -> bool:
	if not _configured or not is_instance_valid(player) or field == null or not field.has_method("nearest_clear_point"): return false
	var from: Vector2 = player.global_position
	var found: Dictionary = field.call("nearest_clear_point",from,RECOVERY_RADIUS_CELLS,support_world_point) if from.is_finite() else {"ok":false,"reason":"non_finite_position"}
	var kind: String = "nearest_clear_cell"
	if not found.get("ok",false) and recovery_fallback.is_valid():
		var fallback: Variant = recovery_fallback.call()
		if fallback is Vector2 and actor_point_ok(fallback): found = {"ok":true,"position":fallback}; kind = "village_return"
	if not found.get("ok",false): return false
	player.global_position = found.position
	if player.has_method("clear_click_path"): player.call("clear_click_path")
	if player.has_method("set_touch_vector"): player.call("set_touch_vector",Vector2.ZERO)
	if player is CharacterBody2D: (player as CharacterBody2D).velocity = Vector2.ZERO
	var camera: Variant = player.get("camera")
	if camera is Camera2D: (camera as Camera2D).reset_smoothing(); (camera as Camera2D).force_update_scroll()
	_built_view = Rect2()
	position_recoveries += 1
	var from_cell: Vector2i = field.world_to_cell(from)+field.coordinates.origin if from.is_finite() else Vector2i(-1,-1)
	last_position_recovery = {"kind":kind,"from":[from.x,from.y],"from_source_cell":[from_cell.x,from_cell.y],"to":[found.position.x,found.position.y],"ring":int(found.get("ring",-1)),"count":position_recoveries}
	print("CURRENT523_POSITION_RECOVERED ", JSON.stringify(last_position_recovery))
	actor_position_recovered.emit(last_position_recovery.duplicate(true))
	return true


func support_world_point(point: Vector2) -> bool:
	if field == null or not point.is_finite(): return false
	var legacy: Vector2i = field.world_to_cell(point) + field.coordinates.origin
	var painted: Vector2i = field.coordinates.world_to_cell(point - _visual_delta) + field.coordinates.origin
	var legacy_origin := Vector2i(floori(float(legacy.x) / 64.0) * 64, floori(float(legacy.y) / 64.0) * 64)
	var painted_origin := Vector2i(floori(float(painted.x) / 64.0) * 64, floori(float(painted.y) / 64.0) * 64)
	return _legacy_origins.has(legacy_origin) and _overlap.has(painted_origin)


func _candidate_rect(origin: Vector2i) -> Rect2:
	var bounds := Rect2(project_storage(field.coordinates, origin, 0, 0), Vector2.ONE)
	for x: int in [0, 255]:
		for y: int in [0, 255]: bounds = bounds.expand(project_storage(field.coordinates, origin, x, y))
	return bounds.grow(24.0)


static func _bucket_span(rect: Rect2) -> Rect2i:
	if not rect.has_area() or not rect.is_finite(): return Rect2i()
	var first := Vector2i((rect.position / CHUNK_BUCKET_PX).floor())
	var last := Vector2i((rect.end / CHUNK_BUCKET_PX).floor())
	var size: Vector2i = last - first + Vector2i.ONE
	if size.x <= 0 or size.y <= 0 or size.x > CHUNK_BUCKET_SPAN_LIMIT or size.y > CHUNK_BUCKET_SPAN_LIMIT:
		return Rect2i()
	if size.x * size.y > CHUNK_BUCKET_SPAN_LIMIT: return Rect2i()
	return Rect2i(first,size)


func _index_chunk_rects() -> void:
	_indexed_members.clear()
	_chunk_buckets.clear()
	if _chunk_rects.size() < CHUNK_INDEX_MIN: return
	var entries: int = 0
	for member: String in _chunk_rects:
		var span: Rect2i = _bucket_span(_chunk_rects[member])
		entries += span.size.x * span.size.y
		if not span.has_area() or entries > CHUNK_INDEX_ENTRY_LIMIT:
			# An unusual pack still receives the original exact scan.
			_indexed_members.clear()
			_chunk_buckets.clear()
			return
		var ordinal: int = _indexed_members.size()
		_indexed_members.append(member)
		for x: int in range(span.position.x,span.end.x):
			for y: int in range(span.position.y,span.end.y):
				var cell := Vector2i(x,y)
				if not _chunk_buckets.has(cell): _chunk_buckets[cell] = []
				(_chunk_buckets[cell] as Array).append(ordinal)


## Return the same members in original catalog order for atlas prefetch.
## Draw callers still sort by member name before assembling a block.
func _members_in(rect: Rect2) -> Array[String]:
	var out: Array[String] = []
	var span: Rect2i = _bucket_span(rect) if not _chunk_buckets.is_empty() else Rect2i()
	if not span.has_area():
		for member: String in _chunk_rects:
			if (_chunk_rects[member] as Rect2).intersects(rect): out.append(member)
		return out
	var candidates: Dictionary = {}
	for x: int in range(span.position.x,span.end.x):
		for y: int in range(span.position.y,span.end.y):
			var ids: Variant = _chunk_buckets.get(Vector2i(x,y))
			if ids == null: continue
			for ordinal: int in ids: candidates[ordinal] = true
	var ordinals: Array = candidates.keys()
	ordinals.sort()
	for ordinal: int in ordinals:
		var member: String = _indexed_members[ordinal]
		if (_chunk_rects[member] as Rect2).intersects(rect): out.append(member)
	return out


func _view_rect() -> Rect2:
	if _arrival_view.has_area(): return _arrival_view
	var viewport: Rect2 = player.get_viewport_rect()
	var inverse: Transform2D = player.get_canvas_transform().affine_inverse()
	var view := Rect2(inverse * viewport.position, Vector2.ZERO)
	for point: Vector2 in [Vector2(viewport.end.x, viewport.position.y), viewport.end, Vector2(viewport.position.x, viewport.end.y)]:
		view = view.expand(inverse * point)
	view.position -= _visual_delta
	return view.grow(64.0)

## Match the next build's block coverage, including its prefetch margin.
## A hidden arrival renderer remains a consumer while driven by the cover.
func atlas_request_bounds() -> Rect2i:
	if not _configured or not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(player):
		return Rect2i()
	var screen: Rect2 = _view_rect()
	var view: Rect2 = screen
	# A trimmed departure still owns the visible blocks until a move commits.
	# If the move is refused, the first visible request can publish before the
	# renderer has rebuilt its wider view.
	if not _arrival_view.has_area() and _built_view.has_area():
		view = _built_view if _built_view.encloses(_motion_coverage(screen)) else screen.grow(BUILD_MARGIN)
		# Decodes queued by _read_ahead() stay wanted while they are on the path.
		view = view.merge(_read_ahead_path(screen))
	var first := Vector2i(floori(view.position.x / BLOCK), floori(view.position.y / BLOCK))
	var last := Vector2i(floori(view.end.x / BLOCK), floori(view.end.y / BLOCK))
	return Rect2i(first, last - first + Vector2i.ONE)


func _read_chunk(member: String) -> Dictionary:
	if _raw_chunks.has(member):
		_raw_recent.erase(member); _raw_recent.append(member)
		return _raw_chunks[member]
	if _unreadable_chunks.has(member): return {}
	var job: Dictionary = _chunk_jobs.get(member, {}) if _chunk_jobs.has(member) else {}
	if _chunk_jobs.has(member):
		# Never join an unfinished read from the active foreground path.
		if not WorkerThreadPool.is_task_completed(int(_chunk_tasks[member])): return {}
		WorkerThreadPool.wait_for_task_completion(int(_chunk_tasks[member]))
		_chunk_jobs.erase(member)
		_chunk_tasks.erase(member)
		return _install_chunk(member, job)
	if not _raw_sources.has_method("read_member_job"):
		# Packs without a worker-safe reader (tests, Aden review pack).
		var decoded: Dictionary = _raw_sources.read_member(member)
		if decoded.is_empty():
			return _install_chunk(member, {"problem": str(_raw_sources.problem)})
		return _install_chunk(member, _decode_chunk(_chunk_params(member), decoded))
	_prefetch_chunk(member)
	return {}

## Starts reading, checking and projecting `member` on a worker; true when it
## is already loaded. S32 reading, its SHA-256 checks and the record projection
## (~20 ms per chunk on a PC) used to run on the main thread while walking.
func _prefetch_chunk(member: String) -> bool:
	if _raw_chunks.has(member) or _unreadable_chunks.has(member): return true
	if _chunk_jobs.has(member) or _chunk_jobs.size() >= MAX_CHUNK_JOBS: return false
	if _raw_sources == null or not _raw_sources.has_method("read_member_job"): return true
	if not RETIRED_MAP_JOBS.accept_new_work(): return false
	var job: Dictionary = _chunk_params(member)
	if job.generic and _raw_sources is GENERIC_RAW and field.has_method("verified_navigation_chunk_for_renderer"):
		job["catalog_root"] = _raw_sources.catalog_directory()
		job["catalog_pin"] = _raw_sources.catalog_identity().get("manifest_sha256","")
		job["asset_path"] = str(_raw_sources.source_asset)
		job["field_id"] = field.get_instance_id()
		var cached: Dictionary = field.verified_navigation_chunk_for_renderer(member,job.catalog_root,job.catalog_pin,job.asset_path)
		if not cached.is_empty(): job["verified_navigation"] = cached
		elif field.has_method("small_obstacle_inputs"):
			# Run the small-obstacle rule on the worker too (main thread: 0).
			var inputs: Dictionary = field.small_obstacle_inputs(member)
			if not inputs.is_empty(): job["small_obstacle_inputs"] = inputs
	_chunk_tasks[member] = WorkerThreadPool.add_task(_chunk_job.bind(job), false, "S32 chunk read")
	_chunk_jobs[member] = job
	return false

## Installs finished worker reads (main thread).
func _pump_chunk_jobs() -> void:
	for member: String in _chunk_jobs.keys():
		var task: int = int(_chunk_tasks[member])
		if not WorkerThreadPool.is_task_completed(task): continue
		WorkerThreadPool.wait_for_task_completion(task)
		var job: Dictionary = _chunk_jobs[member]
		_chunk_jobs.erase(member)
		_chunk_tasks.erase(member)
		_install_chunk(member, job)
		_wake_blocks_for_chunk(member)

func _drop_chunk_jobs(retire: bool = false) -> void:
	for member: String in _chunk_jobs:
		if retire: RETIRED_MAP_JOBS.retire(int(_chunk_tasks[member]), _chunk_jobs[member])
		else: WorkerThreadPool.wait_for_task_completion(int(_chunk_tasks[member]))
	_chunk_jobs.clear()
	_chunk_tasks.clear()

## Everything a chunk read needs, copied for a worker (the pack, field
## coordinates and overlap set are not changed while the map is configured).
func _chunk_params(member: String) -> Dictionary:
	var coordinates: RefCounted = field.coordinates
	return {"member": member, "sources": _raw_sources, "origin": _member_origins[member],
		"core_end": int(_raw_sources.source_metadata(member).get("core_end", 0)),
		"valid": bool(coordinates.valid), "basis_x": coordinates.basis_x, "basis_y": coordinates.basis_y,
		"shift": coordinates.translation, "grid_origin": coordinates.origin, "overlap": _overlap,
		"generic": bool(field.get_meta("current523_generic_field", false))}

static func _chunk_job(job: Dictionary) -> void:
	var decoded: Dictionary = job.get("verified_navigation",{})
	if decoded.is_empty():
		decoded = (job.sources as Object).call("read_member_job", str(job.member))
	if decoded.has("_problem"):
		job["problem"] = str(decoded._problem)
		return
	if job.has("field_id") and not job.has("verified_navigation"):
		job["verified_collision"] = {"member":decoded.member,"asset_path":decoded.asset_path,"source_sha256":decoded.source_sha256,
			"sections":{"floor":decoded.sections.floor,"attributes":decoded.sections.attributes}}
		if job.has("small_obstacle_inputs"):
			job.verified_collision["small_obstacle_job"] = Current523AdenSourceField.small_obstacle_job(job.sources, decoded.sections, job.small_obstacle_inputs)
	job.merge(_decode_chunk(job, decoded), true)
	job.erase("verified_navigation")

## S32 sections -> static tail, projected lanes, block bins and clip counts.
static func _decode_chunk(params: Dictionary, decoded: Dictionary) -> Dictionary:
	if not bool(params.valid):
		return _decode_chunk_with_floor(params, decoded, false)
	var origin: Vector2i = params.origin
	return _decode_chunk_with_floor(params, decoded, origin.x % 64 == 0 and origin.y % 64 == 0)

static func _decode_chunk_with_floor(params: Dictionary, decoded: Dictionary, direct_floor: bool) -> Dictionary:
	var out: Dictionary = {}
	var tail: Dictionary = STATIC_SPR.parse_tail(decoded.sections.tail, int(params.core_end))
	if tail.ok:
		for row: Dictionary in tail.records:
			row["source_member"] = str(params.member)
			row["source_sha256"] = decoded.source_sha256
			row["source_bytes"] = decoded.source_bytes
	out["tail"] = tail
	# Records in file order (floor, covers, objects), then projected in one pass.
	var halves := PackedInt32Array(); var rows := PackedInt32Array(); var kinds := PackedInt32Array(); var refs := PackedInt64Array()
	var floor_bytes: PackedByteArray = decoded.sections.floor
	# Aligned S32 chunks always have 64x64 source cells, two consecutive
	# halves per cell. Do not materialize four deterministic 8192-entry
	# arrays just to look the positions up again in the generic projector.
	if not direct_floor:
		halves.resize(8192); rows.resize(8192); kinds.resize(8192); refs.resize(8192)
		for index: int in range(8192):
			halves[index] = index & 127; rows[index] = index >> 7; kinds[index] = -2; refs[index] = floor_bytes.decode_u32(index * 4)
	var covers: PackedByteArray = decoded.sections.covers
	for index: int in range(covers.decode_u16(0)):
		var offset: int = 2 + index * 6
		halves.append(covers[offset]); rows.append(covers[offset + 1]); kinds.append(-1); refs.append(covers.decode_u32(offset + 2))
	var objects: PackedByteArray = decoded.sections.objects
	var cursor: int = 4
	for _group: int in range(objects.decode_u32(0)):
		var count: int = objects.decode_u16(cursor + 2)
		cursor += 4
		for _part: int in range(count):
			halves.append(objects[cursor]); rows.append(objects[cursor + 1]); kinds.append(objects[cursor + 2]); refs.append(objects.decode_u32(cursor + 3))
			cursor += 7
	if not direct_floor:
		out["halves"] = halves; out["rows"] = rows; out["kinds"] = kinds; out["refs"] = refs
	if bool(params.valid):
		var projected: Dictionary = _project_static(params, halves, rows, kinds, refs)
		var lanes: Dictionary={}
		if direct_floor:
			if (params.overlap as Dictionary).has(params.origin):
				lanes[-2] = _project_s32_floor(params, floor_bytes)
			else:
				projected.clipped += 8192
		lanes.merge(projected.packed)
		out["packed"] = lanes
		out["clipped"] = projected.clipped
		out["off_floor"] = projected.off_floor
		out["bins"] = _bin_chunk(lanes)
	return out

## Same basis and operation order as _project_static. Both halves share the
## float32 cell anchor; apply the half-column offset only to the second.
static func _project_s32_floor(params: Dictionary, source: PackedByteArray) -> PackedInt32Array:
	var origin: Vector2i=params.origin;var grid: Vector2i=params.grid_origin
	var bx: Vector2=params.basis_x;var by: Vector2=params.basis_y;var shift: Vector2=params.shift
	var odd: Vector2=(bx+by)*0.5
	var lane:=PackedInt32Array();lane.resize(8192*3)
	var pos:=0;var byte_at:=0
	for y: int in 64:
		var gy: float=float(origin.y+y)-grid.y+0.5
		for x: int in 64:
			var gx: float=float(origin.x+x)-grid.x+0.5
			var center:=Vector2(bx.x*gx+by.x*gy+shift.x,bx.y*gx+by.y*gy+shift.y)
			var first: Vector2=center-by;var second: Vector2=first+odd
			lane[pos]=int(first.x);lane[pos+1]=int(first.y);lane[pos+2]=source.decode_u32(byte_at)
			lane[pos+3]=int(second.x);lane[pos+4]=int(second.y);lane[pos+5]=source.decode_u32(byte_at+4)
			pos+=6;byte_at+=8
	return lane

func _install_chunk(member: String, job: Dictionary) -> Dictionary:
	if job.has("problem") or not job.has("tail"):
		# One unreadable S32 member is a hole in the picture (its cells are
		# already non-walkable for the source field), not a session close.
		_unreadable_chunks[member] = str(job.get("problem", "unread"))
		print("CURRENT523_CHUNK_UNREADABLE ", JSON.stringify({"member":member,"problem":_unreadable_chunks[member]}))
		return {}
	if job.has("verified_collision") and is_instance_valid(field) and field.get_instance_id()==job.field_id \
		and field.has_method("offer_renderer_collision"):
		field.offer_renderer_collision(member,job.catalog_root,job.catalog_pin,job.asset_path,job.verified_collision)
	# Retain the same currently loaded S32 tail even while SPR display is off.
	_static_tails[member] = job.tail
	_mark_visible_static_tail_changed(member)
	var packed: Dictionary
	if job.has("packed"):
		packed = job.packed
		_scope_clipped_records += int(job.clipped)
		_off_floor_decoration_records += int(job.off_floor)
		_chunk_bins[member] = job.bins
	else:
		packed = _project_records(_member_origins[member], job.halves, job.rows, job.kinds, job.refs)
		_chunk_bins[member] = _bin_chunk(packed)
	_chunk_atlas_ids.erase(member)
	_raw_chunks[member] = packed
	_raw_recent.append(member)
	while _raw_recent.size() > RAW_CHUNK_LIMIT:
		var oldest: String=_raw_recent.pop_front()
		_raw_chunks.erase(oldest);_static_tails.erase(oldest);_chunk_bins.erase(oldest)
		_chunk_atlas_ids.erase(oldest)
		_mark_visible_static_tail_changed(oldest)
	return packed


## The same result as _append for every record in order (scope check,
## off-floor decorations, projection, per-layer lanes), in one loop: the
## per-record path made five script calls per record (~20,000 per chunk) and
## was the largest map cost while moving (837,955 projections in 40 s).
func _project_records(origin: Vector2i, halves: PackedInt32Array, rows: PackedInt32Array, kinds: PackedInt32Array, refs: PackedInt64Array) -> Dictionary:
	var coordinates: RefCounted = field.coordinates
	if not bool(coordinates.valid):
		var slow: Dictionary = {}
		for index: int in halves.size(): _append(slow, origin, halves[index], rows[index], refs[index], kinds[index])
		var lanes: Dictionary = {}
		for layer: int in slow: lanes[layer] = PackedInt32Array(slow[layer])
		return lanes
	var params: Dictionary = {"origin": origin, "overlap": _overlap, "generic": bool(field.get_meta("current523_generic_field",false)),
		"basis_x": coordinates.basis_x, "basis_y": coordinates.basis_y, "shift": coordinates.translation, "grid_origin": coordinates.origin}
	var projected: Dictionary = _project_static(params, halves, rows, kinds, refs)
	_scope_clipped_records += int(projected.clipped)
	_off_floor_decoration_records += int(projected.off_floor)
	return projected.packed


## Worker-safe projection (valid coordinates only): lanes plus clip counts.
static func _project_static(params: Dictionary, halves: PackedInt32Array, rows: PackedInt32Array, kinds: PackedInt32Array, refs: PackedInt64Array) -> Dictionary:
	var lanes: Dictionary = {}
	var origin: Vector2i = params.origin
	var overlap: Dictionary = params.overlap
	var generic: bool = bool(params.generic)
	var bx: Vector2 = params.basis_x
	var by: Vector2 = params.basis_y
	var shift: Vector2 = params.shift
	var grid_origin: Vector2i = params.grid_origin
	var clipped: int = 0
	var off_floor: int = 0
	var odd: Vector2 = (bx + by) * 0.5
	var last_cover := Vector2i(-2147483647, -2147483647)
	var last_inside: bool = false
	for index: int in halves.size():
		var half_x: int = halves[index]
		var row_y: int = rows[index]
		var layer: int = kinds[index]
		var sx: int = origin.x + floori(float(half_x) / 2.0)
		var sy: int = origin.y + row_y
		var cover := Vector2i(floori(float(sx) / 64.0) * 64, floori(float(sy) / 64.0) * 64)
		if cover != last_cover:
			last_cover = cover
			last_inside = overlap.has(cover)
		if not last_inside:
			if layer == -2 or not generic:
				clipped += 1
				continue
			off_floor += 1
		# source_coordinates.half_tile_position -> to_world -> grid_to_world,
		# same operations in the same order (Vector2 float32 results).
		var gx: float = float(float(sx) - grid_origin.x + 0.5)
		var gy: float = float(float(sy) - grid_origin.y + 0.5)
		var world := Vector2(bx.x * gx + by.x * gy + shift.x, bx.y * gx + by.y * gy + shift.y)
		var point: Vector2 = world - by + float(half_x & 1) * odd
		# Arrays are shared references; a packed array taken from the
		# dictionary would be copied on every append.
		var lane: Variant = lanes.get(layer)
		if lane == null:
			lane = []
			lanes[layer] = lane
		var items: Array = lane
		items.append(int(point.x)); items.append(int(point.y)); items.append(refs[index])
	var packed: Dictionary = {}
	for layer: int in lanes: packed[layer] = PackedInt32Array(lanes[layer])
	return {"packed": packed, "clipped": clipped, "off_floor": off_floor}


func _append(layers: Dictionary, origin: Vector2i, half_x: int, row_y: int, raw_ref: int, layer: int) -> void:
	var source_point := Vector2i(origin.x + floori(float(half_x) / 2.0), origin.y + row_y)
	var coverage := Vector2i(floori(float(source_point.x) / 64.0) * 64, floori(float(source_point.y) / 64.0) * 64)
	if not _overlap.has(coverage):
		# A source packet's decorations can extend beyond its floor chunks.
		# Keep that original art at its own projected coordinate. It adds no
		# walkable floor. The old host-overlay intersection remains unchanged.
		if layer==-2 or not bool(field.get_meta("current523_generic_field",false)):
			_scope_clipped_records += 1
			return
		_off_floor_decoration_records += 1
	var point: Vector2 = project_storage(field.coordinates, origin, half_x, row_y)
	if not layers.has(layer): layers[layer] = []
	var lane: Array = layers[layer]
	lane.append(int(point.x)); lane.append(int(point.y)); lane.append(raw_ref)


## Record positions of one chunk by the blocks their 24 px rect meets:
## block cell -> {layer: PackedInt32Array(record index)}.
static func _bin_chunk(packed: Dictionary) -> Dictionary:
	var bins: Dictionary = {}
	for layer: int in packed:
		var records: PackedInt32Array = packed[layer]
		if records.is_empty(): continue
		# Shifts floor-divide negative coordinates too. Adjacent records
		# often belong to the same 512 px block.
		var lanes: Dictionary = {}
		var previous_cell := Vector2i(records[0] >> BLOCK_SHIFT, records[1] >> BLOCK_SHIFT)
		var lane: Array[int] = _bin_lane(lanes, previous_cell)
		for index: int in range(0, records.size(), 3):
			var x: int = records[index]
			var y: int = records[index + 1]
			var x0: int = x >> BLOCK_SHIFT
			var y0: int = y >> BLOCK_SHIFT
			var x1: int = (x + TILE_PX - 1) >> BLOCK_SHIFT
			var y1: int = (y + TILE_PX - 1) >> BLOCK_SHIFT
			var cell := Vector2i(x0, y0)
			if cell != previous_cell:
				lane = _bin_lane(lanes, cell)
				previous_cell = cell
			lane.append(index)
			if x1 != x0 or y1 != y0:
				for bx: int in range(x0, x1 + 1):
					for by: int in range(y0, y1 + 1):
						if bx == x0 and by == y0: continue
						_bin_lane(lanes, Vector2i(bx, by)).append(index)
		for cell: Vector2i in lanes:
			if not bins.has(cell): bins[cell] = {}
			(bins[cell] as Dictionary)[layer] = PackedInt32Array(lanes[cell])
	return bins


## Avoid copying the packed buffer on each append while it is stored in the
## dictionary. Pack each completed lane once before publishing the chunk.
static func _bin_lane(lanes: Dictionary, cell: Vector2i) -> Array[int]:
	if not lanes.has(cell):
		var lane: Array[int] = []
		lanes[cell] = lane
	return lanes[cell]


static func _block_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell * BLOCK), Vector2(BLOCK, BLOCK))


## Draw records of one block (all layers, original order) or a problem text.
## A block always takes the chunks near it (not the screen's chunk set at bake
## time), so the cached image does not depend on where the player came from.
func _block_commands(cell: Vector2i) -> Dictionary:
	var rect: Rect2 = _block_rect(cell)
	var near: Rect2 = rect.grow(BUILD_MARGIN)
	var members: Array[String] = _members_in(near)
	members.sort()
	# A pending member is not an empty chunk: never cache a partial picture.
	var chunks_ready: bool = true
	for member: String in members:
		if not _prefetch_chunk(member): chunks_ready = false
	if not chunks_ready: return {}
	var by_layer: Dictionary = {}
	var atlases: Dictionary = {}
	# Validity is fixed for this synchronous build. Retry failed texture
	# loads as before, and revalidate all references on the next build.
	var valid_refs: Dictionary = {}
	var has_subimage: bool = _tile_pack.has_method("has_subimage")
	var draws: int = 0
	# Metrics count a record once, in the block holding its top-left corner.
	var count: int = 0
	var raw_ff: int = 0
	var unresolved: int = 0
	for member: String in members:
		var layers: Dictionary = _read_chunk(member)
		if not problem.is_empty(): return {"problem": problem}
		if not _chunk_bins.has(member): _chunk_bins[member] = _bin_chunk(layers)
		var bins: Dictionary = (_chunk_bins[member] as Dictionary).get(cell, {})
		for layer: int in bins:
			if not include_objects and layer >= 0: continue
			var records: PackedInt32Array = layers[layer]
			for index: int in (bins[layer] as PackedInt32Array):
				var ref: int = records[index + 2] & RECORD_REF
				var owned: bool = floori(float(records[index]) / BLOCK) == cell.x and floori(float(records[index + 1]) / BLOCK) == cell.y
				if ref == 4294967295:
					if owned: raw_ff += 1
					continue
				var tile_id: int = ref >> 8
				if not valid_refs.has(ref):
					var valid: bool = _tile_pack.has_tile(tile_id)
					if not valid:
						_unresolved_tile(tile_id, "해결되지 않은 M 타일 원문: " + str(tile_id))
					elif has_subimage and not _tile_pack.call("has_subimage", tile_id, ref & 255):
						_unresolved_tile(tile_id, "원문에 없는 하위 타일 번호: %d/%d" % [tile_id, ref & 255])
						valid = false
					valid_refs[ref] = valid
				if not valid_refs[ref]:
					unresolved += int(owned)
					continue
				if draws >= DRAW_COMMAND_LIMIT or (not atlases.has(tile_id) and atlases.size() >= VISIBLE_ATLAS_LIMIT):
					return {"problem": "M 표시 실험의 타일 또는 아틀라스 예산을 초과했습니다."}
				if not atlases.has(tile_id):
					var texture: Texture2D = _frame_atlases.get(tile_id)
					if texture == null:
						var atlas_started: int = FRAME_HITCH.now()
						texture = _tile_pack.texture_for(tile_id)
						FRAME_HITCH.detail("map.block_atlas_acquire", atlas_started)
					if texture == null: _unresolved_tile(tile_id, "M 타일 아틀라스를 읽지 못함: %d %s" % [tile_id, str(_tile_pack.problem)]); unresolved += int(owned); continue
					atlases[tile_id] = texture
				var lane: Variant = by_layer.get(layer)
				if lane == null:
					lane = []
					by_layer[layer] = lane
				var target: Array = lane
				target.append(records[index])
				target.append(records[index + 1])
				target.append(ref)
				draws += 1
				count += int(owned)
	var commands: Dictionary = {}
	for layer: int in by_layer: commands[layer] = PackedInt64Array(by_layer[layer])
	return {"commands": commands, "atlases": atlases, "count": count, "draws": draws, "raw_ff": raw_ff, "unresolved": unresolved}


## Block draw lists built on worker threads (523.704: map.block_commands
## ~106 ms/s on the phone while walking: one GDScript pass over every record
## of a block). The pass only reads installed chunk lanes/bins and the tile
## pack's immutable tile table; atlases are taken on the main thread.
const MAX_BLOCK_JOBS: int = 4
var block_jobs_enabled: bool = false
var _block_jobs: Dictionary = {}
## In-flight block tasks (see _chunk_tasks); a cell without one has finished.
var _block_tasks: Dictionary = {}

## Starts the worker pass for `cell` when its chunks are installed.
## On-screen blocks start regardless of MAX_BLOCK_JOBS (it bounds margin work).
func _start_block_job(cell: Vector2i, on_screen: bool, resident_only: bool = false) -> bool:
	if _block_jobs.has(cell): return true
	if not RETIRED_MAP_JOBS.accept_new_work(): return false
	if not on_screen and _block_jobs.size() >= MAX_BLOCK_JOBS: return false
	var members: Array[String] = _block_members(cell)
	var inputs: Array = []
	for member: String in members:
		if _unreadable_chunks.has(member): continue
		if not _raw_chunks.has(member): return false
		var layers: Dictionary = _raw_chunks[member]
		if not _chunk_bins.has(member):
			if resident_only: return false
			_chunk_bins[member] = _bin_chunk(layers)
		inputs.append([layers, (_chunk_bins[member] as Dictionary).get(cell, {})])
	if resident_only and inputs.is_empty(): return false
	var job: Dictionary = {"cell": cell, "inputs": inputs, "include_objects": include_objects, "tiles": _tile_pack,
		"has_subimage": _tile_pack.has_method("has_subimage"),"arrival":_arrival_tiles != null}
	_block_tasks[cell] = WorkerThreadPool.add_task(_block_job.bind(job), false, "Current523 block draw list")
	_block_jobs[cell] = job
	return true

## Worker: _block_commands without the atlas lookups and logging.
static func _block_job(job: Dictionary) -> void:
	var cell: Vector2i = job.cell
	var tiles: Object = job.tiles
	var has_subimage: bool = job.has_subimage
	var commands: Dictionary = {}
	var tile_ids: Dictionary = {}
	var valid_refs: Dictionary = {}
	var invalid: Array = []
	var draws: int = 0
	var count: int = 0
	var raw_ff: int = 0
	var unresolved: int = 0
	for input: Array in job.inputs:
		var layers: Dictionary = input[0]
		var bins: Dictionary = input[1]
		for layer: int in bins:
			if not job.include_objects and layer >= 0: continue
			var records: PackedInt32Array = layers[layer]
			# Append to the final layer buffer in the existing member/record order.
			var target: PackedInt64Array = commands.get(layer, PackedInt64Array())
			for index: int in (bins[layer] as PackedInt32Array):
				var ref: int = records[index + 2] & RECORD_REF
				var x: int = records[index]
				var y: int = records[index + 1]
				var owned: bool = (x >> BLOCK_SHIFT) == cell.x and (y >> BLOCK_SHIFT) == cell.y
				if ref == 4294967295:
					if owned: raw_ff += 1
					continue
				var tile_id: int = ref >> 8
				if not valid_refs.has(ref):
					var valid: bool = tiles.call("has_tile", tile_id)
					if not valid:
						invalid.append([tile_id, "해결되지 않은 M 타일 원문: " + str(tile_id)])
					elif has_subimage and not tiles.call("has_subimage", tile_id, ref & 255):
						invalid.append([tile_id, "원문에 없는 하위 타일 번호: %d/%d" % [tile_id, ref & 255]])
						valid = false
					valid_refs[ref] = valid
				if not valid_refs[ref]:
					unresolved += int(owned)
					continue
				if draws >= DRAW_COMMAND_LIMIT or (not tile_ids.has(tile_id) and tile_ids.size() >= VISIBLE_ATLAS_LIMIT):
					job["problem"] = "M 표시 실험의 타일 또는 아틀라스 예산을 초과했습니다."
					return
				tile_ids[tile_id] = true
				target.append(x)
				target.append(y)
				target.append(ref)
				draws += 1
				count += int(owned)
			if not target.is_empty(): commands[layer] = target
	job["result"] = {"commands": commands, "tile_ids": tile_ids.keys(), "invalid": invalid, "count": count, "draws": draws, "raw_ff": raw_ff, "unresolved": unresolved}
	if job.get("arrival", false): job.result.references = PackedInt64Array(valid_refs.keys())

## Chunks whose records may draw into `cell`, sorted.
func _block_members(cell: Vector2i) -> Array[String]:
	var near: Rect2 = _block_rect(cell).grow(BUILD_MARGIN)
	var members: Array[String] = _members_in(near)
	members.sort()
	return members

## Main thread: a finished job -> the dictionary _block_commands returns,
## or {} when it is not finished (or an atlas could not be taken).
func _take_block_job(cell: Vector2i) -> Dictionary:
	if not _block_jobs.has(cell): return {}
	if _block_tasks.has(cell):
		if not WorkerThreadPool.is_task_completed(int(_block_tasks[cell])): return {}
		WorkerThreadPool.wait_for_task_completion(int(_block_tasks[cell]))
		_block_tasks.erase(cell)
	var job: Dictionary = _block_jobs[cell]
	if bool(job.include_objects) != include_objects:
		_block_jobs.erase(cell)
		return {}
	if job.has("problem"):
		_block_jobs.erase(cell)
		return {"problem": job.problem}
	var result: Dictionary = job.result
	if _background_atlases:
		# Held atlases can be released between readiness and acquisition. Keep
		# the completed command list until all requests finish; do not rebuild.
		var ready: bool = true
		for tile_id: int in result.tile_ids:
			if not _frame_atlases.has(tile_id) and not _prefetch_atlas(tile_id, cell): ready = false
		if not ready: return {}
	_block_jobs.erase(cell)
	for entry: Array in result.invalid: _unresolved_tile(int(entry[0]), str(entry[1]))
	var atlases: Dictionary = {}
	var failed: Dictionary = {}
	for tile_id: int in result.tile_ids:
		var texture: Texture2D = _frame_atlases.get(tile_id)
		if texture == null:
			var atlas_started: int = FRAME_HITCH.now()
			texture = _tile_pack.texture_for(tile_id)
			FRAME_HITCH.detail("map.block_atlas_acquire", atlas_started)
		if texture == null:
			if not _background_atlases: return {"sync": true}
			# prefetch reports terminal failures as ready. Keep the same hole
			# and diagnostic as the synchronous assembler, without rewalking chunks.
			_unresolved_tile(tile_id, "M 타일 아틀라스를 읽지 못함: %d %s" % [tile_id, str(_tile_pack.problem)])
			failed[tile_id] = true
			continue
		atlases[tile_id] = texture
	if not failed.is_empty(): result = _without_failed_atlases(cell, result, failed)
	FRAME_HITCH.count("map.block_commands_worker")
	return {"commands": result.commands, "atlases": atlases, "count": result.count, "draws": result.draws, "raw_ff": result.raw_ff, "unresolved": result.unresolved}

## Filter only terminal atlas failures, retaining layer/record order and the
## top-left ownership accounting used by the synchronous assembler.
static func _without_failed_atlases(cell: Vector2i, result: Dictionary, failed: Dictionary) -> Dictionary:
	var out: Dictionary = result.duplicate()
	var commands: Dictionary = {}
	for layer: int in result.commands:
		var lane: PackedInt64Array = result.commands[layer]
		var kept := PackedInt64Array()
		for index: int in range(0, lane.size(), 3):
			if failed.has(lane[index + 2] >> 8):
				var owned: int = int(Vector2i(lane[index] >> BLOCK_SHIFT, lane[index + 1] >> BLOCK_SHIFT) == cell)
				out.draws -= 1
				out.count -= owned
				out.unresolved += owned
			else:
				kept.append(lane[index]); kept.append(lane[index + 1]); kept.append(lane[index + 2])
		if not kept.is_empty(): commands[layer] = kept
	out.commands = commands
	return out


## Both fresh and pending blocks consume completed jobs without waiting.
## A verified failed atlas is filtered by the existing block assembler.
func _ready_block_commands(cell: Vector2i, on_screen: bool, force_sync: bool) -> Dictionary:
	var built: Dictionary = {}
	if _block_jobs.has(cell) or (block_jobs_enabled and (_background_atlases or not force_sync) and not _block_members(cell).is_empty()):
		built = _take_block_job(cell)
		if built.is_empty():
			_start_block_job(cell, on_screen)
			return {}
	if built.is_empty() or built.has("sync"):
		var started: int = FRAME_HITCH.now()
		built = _block_commands(cell)
		FRAME_HITCH.detail("map.block_commands", started)
	return built


func _drop_block_jobs(retire: bool = false) -> void:
	for cell: Vector2i in _block_tasks:
		if retire: RETIRED_MAP_JOBS.retire(int(_block_tasks[cell]), _block_jobs[cell])
		else: WorkerThreadPool.wait_for_task_completion(int(_block_tasks[cell]))
	_block_jobs.clear()
	_block_tasks.clear()

func _prefetch_atlas(tile_id: int, cell: Vector2i) -> bool:
	if _background_atlases and _tile_pack.has_method("prefetch_for_block"):
		return _tile_pack.prefetch_for_block(tile_id, self, cell, prioritize_arrival_atlases and _arrival_view.has_area())
	return _tile_pack.call("prefetch", tile_id)


## Asks the tile pack to decode, on workers, every atlas the block draws;
## true when all of them are ready (or the pack decodes only on demand).
## `collected` (optional) receives {"tiles": the block's atlas IDs,
## "complete": every chunk near it was read}, so a pending block can later ask
## only those atlases again instead of walking its records.
func _request_block_tiles(cell: Vector2i, collected: Variant = null) -> bool:
	var prefetch_atlases: bool = _tile_pack.has_method("prefetch")
	var prioritize: bool = _tile_pack.has_method("prioritize") and _block_rect(cell).intersects(_view_rect())
	var near: Rect2 = _block_rect(cell).grow(BUILD_MARGIN)
	var ready: bool = true
	var asked: Dictionary = {}
	var tiles := PackedInt32Array()
	var complete: bool = true
	var member_tiles: Dictionary = _pending_tile_members.get(cell,{}) if collected is Dictionary else {}
	for member: String in _members_in(near):
		# A missing member might arrive after the others. Do not turn it into
		# an empty chunk, or rediscover atlas IDs from earlier members.
		if not _prefetch_chunk(member):
			ready = false
			complete = false
			continue
		var layers: Dictionary = _read_chunk(member)
		if layers.is_empty() or not prefetch_atlases: continue
		if not member_tiles.has(member): member_tiles[member] = _member_block_tiles(member,cell,layers)
		for tile_id: int in (member_tiles[member] as PackedInt32Array):
			if asked.has(tile_id): continue
			asked[tile_id] = true
			tiles.append(tile_id)
			if prioritize: _tile_pack.call("prioritize", tile_id)
			if not _prefetch_atlas(tile_id, cell): ready = false
	if collected is Dictionary:
		collected["tiles"] = tiles
		collected["complete"] = complete
		if complete: _pending_tile_members.erase(cell)
		elif not member_tiles.is_empty(): _pending_tile_members[cell] = member_tiles
	return ready


func _member_block_tiles(member: String, cell: Vector2i, layers: Dictionary) -> PackedInt32Array:
	if not _chunk_bins.has(member):
		_chunk_bins[member] = _bin_chunk(layers)
		_chunk_atlas_ids.erase(member)
	var lists: Dictionary = _chunk_atlas_ids.get(member,{})
	var key := Vector3i(cell.x,cell.y,int(include_objects))
	var cached: Variant = lists.get(key)
	if cached != null: return _available_atlases(cached)
	var bins: Dictionary = (_chunk_bins[member] as Dictionary).get(cell,{})
	var asked: Dictionary = {}
	var record_count: int = 0
	for layer: int in bins:
		if not include_objects and layer >= 0: continue
		var records: PackedInt32Array = layers[layer]
		var indices: PackedInt32Array = bins[layer]
		record_count += indices.size()
		for index: int in indices:
			var ref: int = records[index+2] & RECORD_REF
			if ref != 4294967295: asked[ref >> 8] = true
	# The first request already collected these IDs in source order. Keep only
	# compact lists; misses, sparse bins and overflow use the same discovery.
	if record_count >= MIN_ATLAS_CACHE_RECORDS and asked.size() <= mini(record_count >> 2, VISIBLE_ATLAS_LIMIT) \
		and lists.size() < MAX_ATLAS_LISTS_PER_CHUNK and _raw_chunks.has(member):
		lists[key] = PackedInt32Array(asked.keys())
		_chunk_atlas_ids[member] = lists
	return _available_atlases(asked)


## First discovery supplies ordered dictionary keys; revisits use packed IDs.
func _available_atlases(ids: Variant) -> PackedInt32Array:
	var tiles := PackedInt32Array()
	for tile_id: int in ids:
		if _tile_pack.has_tile(tile_id): tiles.append(tile_id)
	return tiles


# Start CPU draw-list assembly while the atlases decode. Both jobs use the
# same installed chunk data; none of this publishes texture work early.
func _start_waiting_block_job(cell: Vector2i, urgent: bool) -> void:
	if _background_atlases and block_jobs_enabled and _pending_tiles.has(cell) and not _block_jobs.has(cell):
		_start_block_job(cell,urgent)


## A pending block retries recorded atlas IDs. While chunks are missing,
## the ready members' atlas lists are reused and extended as reads finish.
func _pending_tiles_ready(cell: Vector2i) -> bool:
	var tiles: Variant = _pending_tiles.get(cell)
	if tiles is PackedInt32Array:
		var prioritize: bool = _tile_pack.has_method("prioritize") and _block_rect(cell).intersects(_view_rect())
		var ready: bool = true
		# A miss means "not ready yet", but the call can queue that atlas.
		# Keep offering the remaining IDs so the decode slots can fill.
		for tile_id: int in (tiles as PackedInt32Array):
			if prioritize: _tile_pack.call("prioritize", tile_id)
			if not _prefetch_atlas(tile_id, cell): ready = false
		return ready
	var collected: Dictionary = {}
	var ready: bool = _request_block_tiles(cell, collected)
	if bool(collected.get("complete", false)): _pending_tiles[cell] = collected.tiles
	return ready


## One block's render target, drawn once (UPDATE_ONCE) from its commands.
func _bake_block(cell: Vector2i, built: Dictionary) -> Dictionary:
	FRAME_HITCH.count("map.block_baked")
	# A transparent viewport with no draw commands is an identity operation
	# in the ground layer. Keep the completed block and its diagnostics, but
	# skip both scene objects and the empty GPU render target.
	if int(built.draws) == 0 and built.commands.is_empty() and built.atlases.is_empty():
		FRAME_HITCH.count("map.empty_block_viewport_skipped")
		return {"presented": true, "commands": built.commands, "atlas_ids": [],
			"count": int(built.count), "draws": 0, "raw_ff": int(built.raw_ff), "unresolved": int(built.unresolved)}
	var viewport := SubViewport.new()
	viewport.name = "Current523GroundBlock_%d_%d" % [cell.x, cell.y]
	viewport.size = Vector2i(BLOCK, BLOCK)
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := Node2D.new()
	canvas.name = "Tiles"
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var block: Dictionary = {"viewport": viewport, "commands": built.commands, "atlases": built.atlases, "atlas_ids": (built.atlases as Dictionary).keys(),
		"count": int(built.count), "draws": int(built.draws), "raw_ff": int(built.raw_ff), "unresolved": int(built.unresolved)}
	if built.has("compact"):
		block.compact = built.compact
		block.atlas_ids = built.tile_ids
	_log_display_alpha_tiles(built.commands, block.atlas_ids)
	_bake_serial += 1
	var background: Node2D = null
	if not _dream_background.is_empty() and built.commands.has(-2):
		var flags: PackedInt64Array = _dream_floor_rects(built.commands[-2])
		if not flags.is_empty():
			background = Node2D.new()
			background.name = "DreamIslandOriginalBackground"
			var material := ShaderMaterial.new()
			material.shader = DREAM_SHADER
			material.set_shader_parameter("sky_image",_dream_background.sky)
			material.set_shader_parameter("cloud_image",_dream_background.cloud)
			material.set_shader_parameter("block_origin",Vector2(cell*BLOCK))
			background.material = material
			var runs: PackedInt64Array = _dream_floor_runs(flags)
			background.draw.connect(_draw_dream_floor.bind(background,cell,runs))
			block["dream_draw_runs"] = runs.size()/3
			viewport.add_child(background)
			block["dream_floor_replaced"] = flags.size()/2
	canvas.draw.connect(_draw_block.bind(canvas, cell, block))
	viewport.add_child(canvas)
	add_child(viewport)
	# After the frame that drew it the block is only its image: let go of the
	# atlases (the tile cache may free them) and the drawing node.
	# One connection for all blocks baked this frame (bound callables of the
	# same method count as one connection).
	_unreleased.append([block, canvas])
	if is_instance_valid(background): _unreleased.append([block,background])
	# A headless display never draws, so frame_post_draw never comes: every
	# arrival waited for presented blocks until its timeout (original-pack CI
	# run 48417219584). The next process frame is that display's "after the
	# draw", as in dungeon_loading._wait_for_draw.
	# The main loop, not get_tree(): a renderer baked before (or without)
	# entering the tree has none (current523_map_streaming_work_test).
	var main_loop: SceneTree = Engine.get_main_loop() as SceneTree
	if DisplayServer.get_name() == "headless" and main_loop != null:
		if not main_loop.process_frame.is_connected(_release_baked):
			main_loop.process_frame.connect(_release_baked, CONNECT_ONE_SHOT)
	elif not RenderingServer.frame_post_draw.is_connected(_release_baked):
		RenderingServer.frame_post_draw.connect(_release_baked, CONNECT_ONE_SHOT)
	return block


## Diagnostics for translucent TI2 blocks (device report 2026-12-06, 신념의
## 탑 1층: opaque white/pink patches cut along tile edges). The first time a
## baked block draws a tile whose decoded block flags select a display-alpha
## rule or carry a bit the decoder does not interpret, print one line per
## (tile, frame, flag) with the first world position, so a device log can be
## matched to the private pack. Only the block's tile list is scanned unless
## an unlogged flagged tile is present. Bounded per renderer.
const TI2_DECODER = preload("res://scripts/maps/current523_ti2_decoder.gd")
const DISPLAY_ALPHA_LOG_LIMIT: int = 256
var _display_alpha_logged_tiles: Dictionary = {}
var _display_alpha_lines: int = 0
var display_alpha_log: Array[String] = [] # same lines, for tests/diagnostics

func _log_display_alpha_tiles(commands: Dictionary, tile_ids: Array) -> void:
	# With the tile inspector on, every baked ref is logged (superset).
	if _inspector != null:
		_log_inspector_refs(commands)
		return
	if _display_alpha_lines >= DISPLAY_ALPHA_LOG_LIMIT: return
	var pending: Dictionary = {}
	for tile_id: int in tile_ids:
		if _display_alpha_logged_tiles.has(tile_id): continue
		var flags: PackedByteArray = TI2_DECODER.display_flags_for(tile_id)
		# Unflagged tiles are remembered too, so each tile is checked once.
		if flags.is_empty():
			if TI2_DECODER.display_flags_known(tile_id): _display_alpha_logged_tiles[tile_id] = true
			continue
		pending[tile_id] = flags
	if pending.is_empty(): return
	var seen: Dictionary = {}
	for layer: int in commands:
		var lane: PackedInt64Array = commands[layer]
		for index: int in range(0, lane.size(), 3):
			var ref: int = lane[index + 2]
			var tile_id: int = ref >> 8
			if not pending.has(tile_id) or seen.has(ref): continue
			seen[ref] = true
			var flags: PackedByteArray = pending[tile_id]
			var frame: int = ref & 255
			if frame >= flags.size(): continue
			var flag: int = flags[frame]
			if (flag & (TI2_DECODER.DIAG_FLAG_BITS | TI2_DECODER.DIAG_UNKNOWN_BITS)) == 0: continue
			var line: String = "CURRENT523_TI2_DISPLAY tile=%d frame=%d flag=0x%02x rule=%s unknown_bits=0x%02x layer=%d world=%d,%d" % [
				tile_id, frame, flag, TI2_DECODER.rule_name(flag), flag & TI2_DECODER.DIAG_UNKNOWN_BITS, layer, lane[index], lane[index + 1]]
			print(line)
			display_alpha_log.append(line)
			FRAME_HITCH.count("map.ti2_display_alpha_refs")
			_display_alpha_lines += 1
			if _display_alpha_lines >= DISPLAY_ALPHA_LOG_LIMIT: return
	for tile_id: int in pending: _display_alpha_logged_tiles[tile_id] = true

var _unreleased: Array = [] # [block, canvas] drawn in the coming frame

## On-screen TI2 block inspector (device report 2026-12-06, 신념의 탑 1층:
## opaque white/pink and blood-red patches; no device log is available). The
## user toggles it by tapping the coordinate readout under the minimap. When on,
## every baked TI2 block near the player gets a label "tile/frame" and
## "flag(hex) rule", so a screenshot of a broken spot names the exact block:
## red = bits the decoder does not interpret (8/128), yellow = a display-alpha
## rule (4/16/32), cyan = plain cover/object block, grey = flags not recorded.
## Plain floor blocks are outlined only (labels would cover the screen).
## Off: no node and nothing per frame (one null check). On: rebuilt only when
## the player's 24 px cell changes or a block was baked.
const INSPECTOR_RADIUS_PX: float = 160.0 # about 6 source cells
const INSPECTOR_ENTRY_LIMIT: int = 600
const INSPECTOR_LOG_LIMIT: int = 4096
const INSPECTOR_SPECIAL_BITS: int = 4 | 8 | 16 | 32 | 128
var _inspector: Node2D = null
## The user's choice, kept for the next map's renderer this run.
static var tile_inspector_requested: bool = false
var _inspector_key := Vector3i(-2147483647, 0, 0)
var _inspector_logged: Dictionary = {}
var _bake_serial: int = 0
var inspector_log: Array[String] = [] # inspector log lines, for tests

class TileInspector extends Node2D:
	var entries: Array = []
	func _draw() -> void:
		var font: Font = ThemeDB.fallback_font
		for entry: Dictionary in entries:
			var rect: Rect2 = entry.rect
			var color: Color = entry.color
			draw_rect(rect, color, false, 1.0)
			if str(entry.text).is_empty(): continue
			var lines: PackedStringArray = str(entry.text).split("\n")
			draw_rect(Rect2(rect.position + Vector2(1, 1), Vector2(30, 15)), Color(0, 0, 0, 0.72))
			for line: int in lines.size():
				draw_string(font, rect.position + Vector2(2, 8 + line * 7), lines[line], HORIZONTAL_ALIGNMENT_LEFT, -1, 7, color)

func tile_inspector_enabled() -> bool:
	return _inspector != null

func toggle_tile_inspector() -> bool:
	tile_inspector_requested = _inspector == null
	set_tile_inspector(tile_inspector_requested)
	return _inspector != null

func set_tile_inspector(on: bool) -> void:
	if on == (_inspector != null): return
	if not on:
		if is_instance_valid(_inspector): _inspector.queue_free()
		_inspector = null
		return
	var overlay := TileInspector.new()
	overlay.name = "Current523TileInspector"
	overlay.z_as_relative = false
	overlay.z_index = 4000
	overlay.position = _visual_delta
	add_child(overlay)
	_inspector = overlay
	_inspector_key = Vector3i(-2147483647, 0, 0)
	print("CURRENT523_TI2_INSPECTOR on")
	# Blocks already on screen are logged now (later bakes log as they bake).
	for cell: Vector2i in _blocks: _log_inspector_refs((_blocks[cell] as Dictionary).get("commands", {}))
	_inspector_tick()

## Ground-space point of the player (the block lanes' coordinates).
func _inspector_center() -> Vector2:
	if not is_instance_valid(player) or not player.is_inside_tree() or not is_inside_tree(): return Vector2.INF
	return to_local(player.global_position) - _visual_delta

func _inspector_tick() -> void:
	var center: Vector2 = _inspector_center()
	if not center.is_finite(): return
	var key := Vector3i(floori(center.x / TILE_PX), floori(center.y / TILE_PX), _bake_serial)
	if key == _inspector_key: return
	_inspector_key = key
	var overlay: TileInspector = _inspector as TileInspector
	overlay.position = _visual_delta
	overlay.entries = inspector_entries(center)
	overlay.queue_redraw()

static func inspector_rule(flag: int) -> String:
	if flag < 0: return "?"
	return ["op", "half", "bri", "dark"][TI2_DECODER.display_rule(flag)]

## Labels for the baked blocks within INSPECTOR_RADIUS_PX of `center`.
func inspector_entries(center: Vector2) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	var low := Vector2i(floori(center.x - INSPECTOR_RADIUS_PX - TILE_PX) >> BLOCK_SHIFT, floori(center.y - INSPECTOR_RADIUS_PX - TILE_PX) >> BLOCK_SHIFT)
	var high := Vector2i(floori(center.x + INSPECTOR_RADIUS_PX) >> BLOCK_SHIFT, floori(center.y + INSPECTOR_RADIUS_PX) >> BLOCK_SHIFT)
	var radius2: float = INSPECTOR_RADIUS_PX * INSPECTOR_RADIUS_PX
	for bx: int in range(low.x, high.x + 1):
		for by: int in range(low.y, high.y + 1):
			var commands: Dictionary = (_blocks.get(Vector2i(bx, by), {}) as Dictionary).get("commands", {})
			var layers: Array = commands.keys()
			layers.sort()
			for layer: int in layers:
				var lane: PackedInt64Array = commands[layer]
				for index: int in range(0, lane.size(), 3):
					var position := Vector2(lane[index], lane[index + 1])
					if (position + Vector2(TILE_PX, TILE_PX) * 0.5).distance_squared_to(center) > radius2: continue
					var ref: int = lane[index + 2]
					var key: String = "%d,%d,%d,%d" % [layer, lane[index], lane[index + 1], ref]
					if seen.has(key): continue
					seen[key] = true
					var tile_id: int = ref >> 8
					var frame: int = ref & 255
					var flags: PackedByteArray = TI2_DECODER.block_flags(tile_id)
					var flag: int = flags[frame] if frame < flags.size() else -1
					var color: Color
					var labelled: bool = true
					if flag < 0: color = Color(0.75, 0.75, 0.75)
					elif TI2_DECODER.unknown_bits(flag) != 0: color = Color(1.0, 0.2, 0.2)
					elif (flag & INSPECTOR_SPECIAL_BITS) != 0: color = Color(1.0, 0.9, 0.2)
					elif layer == -2:
						color = Color(1, 1, 1, 0.18); labelled = false
					else: color = Color(0.35, 0.9, 1.0)
					var text: String = ("%d/%d\n%s %s" % [tile_id, frame, ("%02X" % flag) if flag >= 0 else "??", inspector_rule(flag)]) if labelled else ""
					out.append({"rect":Rect2(position, Vector2(TILE_PX, TILE_PX)), "color":color, "text":text, "tile":tile_id, "frame":frame, "flag":flag, "layer":layer})
					if out.size() >= INSPECTOR_ENTRY_LIMIT: return out
	return out

## CURRENT523_TI2_DISPLAY for every ref (also plain ones) while the inspector
## is on: once per (layer, ref), bounded per renderer.
func _log_inspector_refs(commands: Dictionary) -> void:
	for layer: int in commands:
		var lane: PackedInt64Array = commands[layer]
		for index: int in range(0, lane.size(), 3):
			if _inspector_logged.size() >= INSPECTOR_LOG_LIMIT: return
			var ref: int = lane[index + 2]
			var key := Vector2i(layer, ref)
			if _inspector_logged.has(key): continue
			_inspector_logged[key] = true
			var flags: PackedByteArray = TI2_DECODER.block_flags(ref >> 8)
			var frame: int = ref & 255
			var flag: int = flags[frame] if frame < flags.size() else -1
			var line: String = "CURRENT523_TI2_DISPLAY tile=%d frame=%d flag=%s rule=%s unknown_bits=0x%02x layer=%d world=%d,%d inspector=1" % [
				ref >> 8, frame, ("0x%02x" % flag) if flag >= 0 else "unknown", TI2_DECODER.rule_name(flag) if flag >= 0 else "unknown", TI2_DECODER.unknown_bits(maxi(flag, 0)), layer, lane[index], lane[index + 1]]
			print(line)
			inspector_log.append(line)

func _release_baked() -> void:
	for pair: Array in _unreleased:
		(pair[0] as Dictionary)["presented"] = true
		(pair[0] as Dictionary).erase("atlases")
		(pair[0] as Dictionary).erase("compact")
		if is_instance_valid(pair[1]): (pair[1] as Node).queue_free()
	_unreleased.clear()
	# The presented viewports own their pixels. Neither the frame nor the
	# next map needs to keep the uploaded atlases in addition to the tile LRU.
	_frame_atlases.clear()


func _draw_block(canvas: Node2D, cell: Vector2i, block: Dictionary) -> void:
	var origin := Vector2(cell * BLOCK)
	var commands: Dictionary = block.commands
	var layers: Array = commands.keys()
	layers.sort()
	if block.has("compact"):
		var pages: Array = block.compact.textures
		var locations: Dictionary = block.compact.placements
		for layer: int in layers:
			var lane: PackedInt64Array = commands[layer]
			for index: int in range(0, lane.size(), 3):
				var ref: int = lane[index + 2]
				if block.has("dream_floor_replaced") and MAP_BACKGROUND.dream_floor_background(layer, ref): continue
				var location: Vector3i = locations[ref]
				canvas.draw_texture_rect_region(pages[location.z], Rect2(Vector2(lane[index], lane[index + 1]) - origin, Vector2(TILE_PX, TILE_PX)), Rect2(location.x, location.y, TILE_PX, TILE_PX))
		return
	var atlases: Dictionary = block.get("atlases", {})
	if atlases.is_empty(): return
	for layer: int in layers:
		var lane: PackedInt64Array = commands[layer]
		for index: int in range(0, lane.size(), 3):
			var ref: int = lane[index + 2]
			if block.has("dream_floor_replaced") and MAP_BACKGROUND.dream_floor_background(layer,ref): continue
			canvas.draw_texture_rect_region(atlases[ref >> 8], Rect2(Vector2(lane[index], lane[index + 1]) - origin, Vector2(TILE_PX, TILE_PX)), TILES.source_rect(ref & 255))

static func _dream_floor_rects(floor_lane: PackedInt64Array) -> PackedInt64Array:
	var flags := PackedInt64Array()
	for index: int in range(0,floor_lane.size(),3):
		if MAP_BACKGROUND.dream_floor_background(-2,floor_lane[index+2]):
			flags.append(floor_lane[index]); flags.append(floor_lane[index+1])
	return flags

## Background rectangles all have the same terrain-space shader and opacity.
## Coalesce only overlapping/touching spans on the same y; never bridge a
## missing tile or move an ordinary terrain/cover/object command.
static func _dream_floor_runs(flags: PackedInt64Array) -> PackedInt64Array:
	var rows: Dictionary = {}
	for i: int in range(0,flags.size(),2):
		var y: int = flags[i+1]
		if not rows.has(y): rows[y] = []
		(rows[y] as Array).append(flags[i])
	var runs := PackedInt64Array()
	for y: int in rows:
		var xs: Array = rows[y]
		xs.sort()
		var left: int = xs[0]
		var right: int = left+TILE_PX
		for i: int in range(1,xs.size()):
			var x: int = xs[i]
			if x<=right:
				right=maxi(right,x+TILE_PX)
			else:
				runs.append(left); runs.append(y); runs.append(right-left)
				left=x; right=x+TILE_PX
		runs.append(left); runs.append(y); runs.append(right-left)
	return runs

static func _draw_dream_floor(canvas: Node2D, cell: Vector2i, runs: PackedInt64Array) -> void:
	var origin: Vector2 = Vector2(cell*BLOCK)
	for i: int in range(0,runs.size(),3):
		canvas.draw_rect(Rect2(Vector2(runs[i],runs[i+1])-origin,Vector2(runs[i+2],TILE_PX)),Color.WHITE)


## Keep corners only for refs still outside the first view of this block.
static func _first_draw_usage(commands: Dictionary, view: Rect2, observed: Dictionary) -> Dictionary:
	var by_ref: Dictionary = {}
	for layer: int in commands:
		var lane: PackedInt64Array = commands[layer]
		for index: int in range(0, lane.size(), 3):
			var ref: int = lane[index + 2]
			var corners: Variant = by_ref.get(ref)
			if corners is bool: continue # Another copy of this ref is already visible.
			if Rect2(lane[index], lane[index + 1], TILE_PX, TILE_PX).intersects(view):
				by_ref[ref] = true
			else:
				if corners == null:
					corners = []
					by_ref[ref] = corners
				corners.append(lane[index])
				corners.append(lane[index + 1])
	# First command order determines admission when the ledger reaches its limit,
	# including when a later copy of the same ref was the one inside the view.
	var pending: Dictionary = {}
	for ref: int in by_ref:
		if by_ref[ref] is bool: observed[ref] = true
		else: pending[ref] = PackedInt64Array(by_ref[ref])
	return pending


static func _reveal_usage(pending: Dictionary, view: Rect2, observed: Dictionary) -> void:
	for ref: int in pending.keys():
		var corners: PackedInt64Array = pending[ref]
		for index: int in range(0, corners.size(), 2):
			if Rect2(corners[index], corners[index + 1], TILE_PX, TILE_PX).intersects(view):
				observed[ref] = true
				pending.erase(ref)
				break


func _free_block(cell: Vector2i) -> void:
	var block: Dictionary = _blocks.get(cell, {})
	_blocks.erase(cell)
	_block_recent.erase(cell)
	var viewport: Variant = block.get("viewport")
	if is_instance_valid(viewport): (viewport as Node).queue_free()


func _clear_blocks(retire: bool = false) -> void:
	_drop_block_jobs(retire)
	for cell: Vector2i in _blocks.keys(): _free_block(cell)
	_block_recent.clear()
	_visible_blocks.clear()
	_clear_pending_blocks()


func _clear_pending_blocks() -> void:
	_drop_arrival_tiles()
	_screen_wait.clear()
	_pending_blocks.clear()
	_pending_retry.clear()
	_pending_tiles.clear()
	_pending_tile_members.clear()

func _drop_arrival_tiles() -> void:
	if _arrival_tiles == null: return
	_arrival_tiles.cancel()
	_arrival_tiles = null


## The source view stays visible while the destination is prepared. Keep its
## screen targets for a refused move, and let the paused renderer stop holding
## work and textures for margins it no longer needs.
func trim_departure_cache() -> void:
	var screen: Rect2 = _view_rect()
	for cell: Vector2i in _blocks.keys():
		if _block_rect(cell).intersects(screen): continue
		_free_block(cell)
		_visible_blocks.erase(cell)
		_frame_commands.erase(cell)
	_drop_chunk_jobs(true)
	_drop_block_jobs(true)
	_clear_pending_blocks()
	_frame_atlases.clear()
	if _tile_pack != null and _tile_pack.has_method("release_held"): _tile_pack.release_held()
	_built_view = Rect2()
	_refresh_clock = 0.0
	if is_instance_valid(_tile_ground): _tile_ground.queue_redraw()


# The camera follows the actor with smoothing. Prefer where movement is
# taking it, but keep a margin on all sides for turns and reversal.
func _motion_coverage(screen: Rect2) -> Rect2:
	if _arrival_view.has_area() or not player is CharacterBody2D: return screen
	var motion: Vector2 = (player as CharacterBody2D).get_real_velocity()
	var lead: Vector2 = (motion * LOOK_AHEAD_SECONDS).limit_length(MAX_LOOK_AHEAD)
	return screen.merge(Rect2(screen.position + lead, screen.size))


func _trim_block_cache(needed: Array[Vector2i]) -> void:
	if _block_recent.size() <= BLOCK_CACHE_LIMIT: return
	for cell: Vector2i in _block_recent.duplicate():
		if _block_recent.size() <= BLOCK_CACHE_LIMIT: break
		if not needed.has(cell) and not _arrival_keep.has(cell): _free_block(cell)


func _build_frame() -> bool:
	var screen: Rect2 = _view_rect()
	var view: Rect2 = screen if _arrival_view.has_area() else screen.grow(BUILD_MARGIN)
	var ahead: Rect2 = _motion_coverage(screen)
	for cell: Vector2i in _block_jobs.keys():
		if _view_has_cell(view, cell): continue
		if _block_tasks.has(cell):
			var task: int = int(_block_tasks[cell])
			if not WorkerThreadPool.is_task_completed(task): continue
			WorkerThreadPool.wait_for_task_completion(task)
			_block_tasks.erase(cell)
		_block_jobs.erase(cell)
	var visible: Array[String] = _members_in(view)
	if visible.is_empty(): return _fail("현재 화면에 표시할 공통 원문 영역이 없습니다.")
	if visible.size() > VISIBLE_CHUNK_LIMIT: return _fail("M 표시 실험의 동시 청크 예산을 초과했습니다.")
	visible.sort()
	if _blocks_include_objects != include_objects:
		_clear_blocks()
		_blocks_include_objects = include_objects
	var first := Vector2i(floori(view.position.x / BLOCK), floori(view.position.y / BLOCK))
	var last := Vector2i(floori(view.end.x / BLOCK), floori(view.end.y / BLOCK))
	var cells: Array[Vector2i] = []
	var margin_bakes: int = 0
	var screen_waiting: bool = false
	var late_bakes: int = 0
	var now_msec: int = Time.get_ticks_msec()
	var build_started: int = Time.get_ticks_usec()
	var pending: Array[Vector2i] = []
	var order: Array[Vector2i] = []
	var approaching: Array[Vector2i] = []
	var margin: Array[Vector2i] = []
	for bx: int in range(first.x, last.x + 1):
		for by: int in range(first.y, last.y + 1):
			var wanted := Vector2i(bx, by)
			if _block_rect(wanted).intersects(screen): order.append(wanted)
			elif _block_rect(wanted).intersects(ahead): approaching.append(wanted)
			else: margin.append(wanted)
	order.append_array(approaching)
	order.append_array(margin)
	var sliced: bool = _background_atlases or block_jobs_enabled or (_raw_sources != null and _raw_sources.has_method("read_member_job"))
	var draws: int = 0
	var fresh_atlases: Dictionary = {}
	var partial: bool = false
	var count: int = 0
	var raw_ff: int = 0
	var unresolved: int = 0
	var atlases: Dictionary = {}
	for cell: Vector2i in order:
		if not _blocks.has(cell):
			var on_screen: bool = _block_rect(cell).intersects(screen)
			if _arrival_tiles != null:
				partial = true
				screen_waiting = true
				pending.append(cell)
				continue
			if (sliced and Time.get_ticks_usec() - build_started >= BUILD_BAKE_BUDGET_USEC) or (not on_screen and margin_bakes >= MARGIN_BAKES_PER_REFRESH):
				partial = true
				screen_waiting = screen_waiting or on_screen
				pending.append(cell)
				continue
			var ready: bool = _pending_tiles_ready(cell)
			if not ready: _start_waiting_block_job(cell,on_screen)
			if not on_screen and not ready:
				partial = true
				pending.append(cell)
				continue
			# A new block on screen waits up to ON_SCREEN_WAIT_MSEC for its
			# atlases to decode on workers instead of decoding them here (on
			# the phone ~60 ms each, several per teleport or fast walk).
			if on_screen and not ready:
				var since: int = int(_screen_wait.get(cell, now_msec))
				_screen_wait[cell] = since
				if _background_atlases or now_msec - since < ON_SCREEN_WAIT_MSEC or late_bakes >= LATE_BAKES_PER_REFRESH:
					partial = true
					screen_waiting = true
					pending.append(cell)
					continue
				late_bakes += 1
			_screen_wait.erase(cell)
			var built: Dictionary = _ready_block_commands(cell, on_screen, on_screen and not ready)
			if built.is_empty():
				partial = true
				if on_screen: screen_waiting = true
				pending.append(cell)
				continue
			if built.has("problem"):
				if problem.is_empty(): return _fail(str(built.problem))
				return false
			if not on_screen: margin_bakes += 1
			_blocks[cell] = _bake_block(cell, built)
		_block_recent.erase(cell); _block_recent.append(cell)
		var block: Dictionary = _blocks[cell]
		cells.append(cell)
		count += int(block.count)
		draws += int(block.draws)
		raw_ff += int(block.raw_ff)
		unresolved += int(block.unresolved)
		for tile_id: int in block.atlas_ids: atlases[tile_id] = true
		for tile_id: int in block.get("atlases", {}): fresh_atlases[tile_id] = block.atlases[tile_id]
	if draws == 0 and unresolved == 0 and not screen_waiting: return _fail("현재 화면의 M 원문 타일을 표시하지 못했습니다.")
	# Blocks still missing bake a few per frame (_bake_pending); the frame
	# itself stays built for this view.
	_pending_blocks = pending
	for cell: Vector2i in _pending_retry.keys():
		if not pending.has(cell): _pending_retry.erase(cell)
	for cell: Vector2i in _pending_tiles.keys():
		if not pending.has(cell): _pending_tiles.erase(cell)
	for cell: Vector2i in _pending_tile_members.keys():
		if not pending.has(cell): _pending_tile_members.erase(cell)
	for cell: Vector2i in _screen_wait.keys():
		if not pending.has(cell): _screen_wait.erase(cell)
	_trim_block_cache(cells)
	unresolved_tile_refs = unresolved
	_frame_commands.clear()
	_draw_generation+=1
	for cell: Vector2i in cells: _frame_commands[cell] = (_blocks[cell] as Dictionary).commands
	_visible_blocks = cells
	# Only atlases of blocks still waiting their first draw are held here.
	_frame_atlases = fresh_atlases
	# Blocks still missing are pending; the built view stays (no full rebuild
	# on every refresh until the last margin block is baked).
	_built_view = view
	# Every block here is baked (blocks keep their own atlases until drawn):
	# let go of the decoded atlases held for them. Bounded while blocks wait.
	if _tile_pack != null and _tile_pack.has_method("release_held") and (not partial or int(_tile_pack.call("held_size")) > HELD_ATLAS_LIMIT):
		_tile_pack.call("release_held")
	else: _release_baked_atlases()
	var source_owned: bool = bool(field.get_meta("current523_source_field",false))
	var scope_metrics: Dictionary = field.scope_metrics() if bool(field.get_meta("current523_generic_field",false)) else {}
	var registered: int = 0
	if scope_metrics.has("expected_sources"): registered = int(scope_metrics.expected_sources)
	elif _raw_sources != null: registered = _raw_sources.source_members().size()
	_metrics = {"display_profile": "CURRENT523_S32_SOURCE_FIELD_OWN_INTERPRETATION" if source_owned else "M_DISPLAY_WITH_TWILIGHT_SOURCE360_NAVIGATION_ASSUMPTION",
		"registered_sources": registered, "candidate_placed_sources": _member_origins.size(), "unplaced_sources": field.unplaced_members.size() if source_owned else maxi(0,registered-_member_origins.size()),
		"overlap_chunks": _overlap.size(), "visible_chunks": visible.size(), "cached_chunks": _raw_chunks.size(),
		"visible_atlases": atlases.size(), "cached_atlases": _tile_pack.cache_size(), "draw_commands": count, "block_draw_commands": draws,
		"visible_blocks": cells.size(), "cached_blocks": _blocks.size(), "block_size": BLOCK,
		"uninterpreted_ffffffff_words": raw_ff, "unresolved_refs": unresolved, "unreadable_chunks": _unreadable_chunks.size(), "budget_skips": 0, "skipped_chunks": 0,
		"visual_delta": [_visual_delta.x, _visual_delta.y], "M_attributes_used": source_owned,
		"scope_clipped_records": _scope_clipped_records,
		"off_floor_decoration_records":_off_floor_decoration_records,
		"native_M_rules_verified": false, "navigation_owner": "CURRENT523_S32_OWN_ALLOWLIST" if source_owned else "EXISTING_TWILIGHT_FIELD"}
	_visible_members=visible.duplicate()
	if not _arrival_view.has_area(): _refresh_static_objects()
	if not scope_metrics.is_empty(): _metrics.merge(scope_metrics,true)
	elif source_owned: _metrics["inferred_placements"]=field.inferred_placements.duplicate(true)
	if is_instance_valid(_tile_ground): _tile_ground.queue_redraw()
	queue_redraw()  # Existing door labels depend on the live player distance.
	return true


## Worker arrivals can change the static records without a camera/view change.
## Coalesce changes until the proper visible list and all completed jobs for
## this step are known. No new IO or collision refresh is needed.
func _mark_visible_static_tail_changed(member: String) -> void:
	if is_instance_valid(_static_spr) and member in _visible_members:
		_force_objects_refresh = true


func _refresh_static_objects() -> void:
	if is_instance_valid(_static_spr):
		var built_for: Array = [_static_spr.get_instance_id(), _visible_members]
		if _force_objects_refresh or built_for != _objects_built_for:
			var objects_started: int = FRAME_HITCH.now()
			var static_records: Dictionary = _visible_static_records()
			_static_spr.refresh(static_records.records, int(static_records.malformed))
			FRAME_HITCH.detail("map.objects_refresh", objects_started)
			_objects_built_for = built_for
		else:
			FRAME_HITCH.count("map.object_refresh_skipped")
	_force_objects_refresh = false


## Callers outside the periodic refresh change what is shown: always rebuild.
## Arrival readiness is visible ground, not margin prefetch or NPC counts.
## A baked viewport is ready only after its first actual render submission.
func arrival_readiness() -> Dictionary:
	if not _arrival_problem.is_empty(): return {"ready":false,"failed":true,"reason":_arrival_problem}
	return _ground_readiness(_view_rect())


## Called once the prepared field owns the player and its collision body.
func publish_prepared_arrival() -> void:
	_arrival_view = Rect2()
	_drop_arrival_tiles()
	prioritize_arrival_atlases = false
	_refresh_clock = 0.0
	_refresh_markers_if_moved(true)


func _ground_readiness(screen: Rect2) -> Dictionary:
	if not problem.is_empty(): return {"ready":false,"failed":true,"reason":problem}
	if not _configured or field == null or not is_instance_valid(player): return {"ready":false,"failed":true,"reason":"도착 화면의 연결이 사라졌습니다."}
	for member: String in _unreadable_chunks:
		if (_chunk_rects.get(member,Rect2()) as Rect2).intersects(screen):
			return {"ready":false,"failed":true,"reason":"도착 지역 원문 청크를 읽지 못했습니다: "+member}
	var pending: int = 0
	for x: int in range(floori(screen.position.x/BLOCK), floori(screen.end.x/BLOCK)+1):
		for y: int in range(floori(screen.position.y/BLOCK), floori(screen.end.y/BLOCK)+1):
			var cell := Vector2i(x,y)
			if not _block_rect(cell).intersects(screen): continue
			var block: Dictionary = _blocks.get(cell,{})
			if block.is_empty() or not bool(block.get("presented",false)): pending += 1
	return {"ready":pending==0,"failed":false,"pending_visible_blocks":pending,"reason":""}

## Use the real camera projection (zoom, smoothing reset and map limits).
## No provisional actor position is published while the destination streams.
func destination_view(destination: Vector2, camera: Camera2D) -> Rect2:
	var camera_position: Vector2 = camera.global_position
	camera.global_position += destination - player.global_position
	camera.reset_smoothing()
	camera.force_update_scroll()
	var screen: Rect2 = _view_rect()
	camera.global_position = camera_position
	camera.reset_smoothing()
	camera.force_update_scroll()
	return screen


func is_ground_ready(screen: Rect2) -> bool:
	return _ground_readiness(screen).get("ready",false)


## Keep the departing frame visible and pin its blocks while the bounded
## pump services the destination, with no provisional player move.
func begin_arrival_view(screen: Rect2) -> void:
	var source_screen: Rect2 = _view_rect()
	for cell: Vector2i in _visible_blocks:
		if _block_rect(cell).intersects(source_screen): _arrival_keep.append(cell)
	_arrival_view = screen
	_arrival_problem = ""
	_built_view = Rect2()
	_refresh_clock = 0.0
	# Workers can assemble the destination's draw lists before the next pump
	# when the original lanes and bins are already resident.
	if not screen.has_area() or not _background_atlases or not block_jobs_enabled: return
	if _chunk_bins.is_empty() or _blocks_include_objects != include_objects: return
	var attempts: int = MAX_BLOCK_JOBS - _block_jobs.size()
	for x: int in range(floori(screen.position.x / BLOCK), ceili(screen.end.x / BLOCK)):
		for y: int in range(floori(screen.position.y / BLOCK), ceili(screen.end.y / BLOCK)):
			if attempts <= 0: return
			var cell := Vector2i(x,y)
			if _blocks.has(cell) or _block_jobs.has(cell): continue
			_start_block_job(cell, true, true)
			attempts -= 1


func end_arrival_view() -> void:
	for cell: Vector2i in _visible_blocks:
		if _block_rect(cell).intersects(_arrival_view) and not _arrival_keep.has(cell):
			_arrival_keep.append(cell)
	_arrival_view = Rect2()
	_arrival_problem = ""
	# Restore the old viewport first. A successful caller then moves and
	# refreshes against the already-baked destination from the same cache.
	refresh_visible()
	_arrival_keep.clear()


func refresh_visible() -> void:
	_built_view = Rect2()
	_force_objects_refresh = true
	_refresh_view()
	if _configured: _refresh_markers_if_moved(true)


func _refresh_view() -> void:
	if not _configured: return
	if not _arrival_view.has_area():
		var scope: String = _scope_problem()
		if not scope.is_empty(): _fail(scope); return
	# Rebuild only when the screen leaves the area the frame was built for.
	if not _built_view.encloses(_motion_coverage(_view_rect())):
		var build_started: int = FRAME_HITCH.now()
		var built_ok: bool = _build_frame()
		FRAME_HITCH.detail("map.build_frame", build_started)
		if not built_ok: return
	if not _arrival_view.has_area(): _refresh_markers_if_moved(false)


## Name labels within 1400 px and the collision stream follow the actor: the
## labels after MARKER_REFRESH_DISTANCE of movement, the collision stream when
## the actor's cell changed (it keeps its own chunk early-out). Forced by
## refresh_visible() and configuration.
func _refresh_markers_if_moved(force: bool) -> void:
	if not is_instance_valid(player): return
	var at: Vector2 = player.global_position
	if force or not _markers_at.is_finite() or at.distance_to(_markers_at) >= MARKER_REFRESH_DISTANCE:
		_markers_at = at
		var markers_started: int = FRAME_HITCH.now()
		_refresh_markers()
		FRAME_HITCH.detail("map.markers", markers_started)
	var cell: Vector2i = field.world_to_cell(at) if field != null else Vector2i.ZERO
	if force or cell != _collision_cell:
		_collision_cell = cell
		var collision_started: int = FRAME_HITCH.now()
		_refresh_collision()
		FRAME_HITCH.detail("map.collision", collision_started)


## True when `cell` is one of the blocks a frame build of `view` walks.
static func _view_has_cell(view: Rect2, cell: Vector2i) -> bool:
	return cell.x >= floori(view.position.x / BLOCK) and cell.x <= floori(view.end.x / BLOCK) and cell.y >= floori(view.position.y / BLOCK) and cell.y <= floori(view.end.y / BLOCK)

func _prepare_arrival_tiles(deadline_usec: int) -> bool:
	if not _arrival_tiles.started:
		var ready: bool = true
		for cell: Vector2i in _pending_blocks:
			if Time.get_ticks_usec() >= deadline_usec: return false
			if not _block_jobs.has(cell):
				for member: String in _block_members(cell): _prefetch_chunk(member)
				if not _start_block_job(cell, true):
					ready = false
					continue
			if _block_tasks.has(cell):
				if not WorkerThreadPool.is_task_completed(int(_block_tasks[cell])):
					ready = false
					continue
				WorkerThreadPool.wait_for_task_completion(int(_block_tasks[cell]))
				_block_tasks.erase(cell)
		if not ready: return false
		if not _arrival_tiles.begin(_tile_pack, _block_jobs):
			_drop_arrival_tiles()
			return false
	if _arrival_tiles.pump(_tile_pack): return true
	if _arrival_tiles.failed: _drop_arrival_tiles()
	return false


## Bakes pending blocks of the built view, on-screen ones first, until
## `budget_usec` of work is spent (< 0 = all ready; 0 = no new work).
## Check before each block, including readiness attempts that bake nothing.
## One operation may overrun; the next block is deferred.
## A block whose atlases are still decoding is asked again PENDING_RETRY_MSEC
## later; only legacy packs may fall back after ON_SCREEN_WAIT_MSEC.
## Returns the number of blocks baked.
func _bake_pending(budget_usec: int) -> int:
	if _pending_blocks.is_empty(): return 0
	var started: int = Time.get_ticks_usec()
	var compact: Dictionary = {}
	if _arrival_tiles != null:
		var deadline: int = started + budget_usec if budget_usec >= 0 else 9223372036854775807
		if not _prepare_arrival_tiles(deadline): return 0
		compact = _arrival_tiles.view()
	var now_msec: int = Time.get_ticks_msec()
	var screen: Rect2 = _view_rect()
	var keep: Rect2 = _built_view
	var ahead: Rect2 = _motion_coverage(screen)
	var baked: int = 0
	var late_bakes: int = 0
	var order: Array[Vector2i] = []
	var approaching: Array[Vector2i] = []
	var later: Array[Vector2i] = []
	for cell: Vector2i in _pending_blocks:
		var rect: Rect2 = _block_rect(cell)
		if rect.intersects(screen): order.append(cell)
		elif rect.intersects(ahead): approaching.append(cell)
		else: later.append(cell)
	order.append_array(approaching)
	order.append_array(later)
	var remaining: Array[Vector2i] = []
	for index: int in order.size():
		var cell: Vector2i = order[index]
		if _blocks.has(cell): continue
		# A block outside the current built view is no longer wanted.
		if keep.has_area() and not _view_has_cell(keep, cell):
			_pending_retry.erase(cell)
			_pending_tiles.erase(cell)
			_pending_tile_members.erase(cell)
			continue
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			remaining.append_array(order.slice(index))
			break
		if now_msec < int(_pending_retry.get(cell, 0)):
			remaining.append(cell)
			continue
		var on_screen: bool = _block_rect(cell).intersects(screen)
		var force_sync: bool = compact.is_empty() and not _pending_tiles_ready(cell)
		if force_sync:
			_start_waiting_block_job(cell,on_screen)
			var waited: bool = false
			if on_screen and not _background_atlases:
				var since: int = int(_screen_wait.get(cell, now_msec))
				_screen_wait[cell] = since
				waited = now_msec - since >= ON_SCREEN_WAIT_MSEC and late_bakes < LATE_BAKES_PER_REFRESH
			if not waited:
				_pending_retry[cell] = now_msec + PENDING_RETRY_MSEC
				remaining.append(cell)
				continue
		var built: Dictionary
		if compact.is_empty():
			built = _ready_block_commands(cell, on_screen, force_sync)
		else:
			built = _block_jobs[cell].result
			_block_jobs.erase(cell)
			built.atlases = {}
			built.compact = compact
		if built.is_empty():
			remaining.append(cell)
			continue
		late_bakes += int(force_sync)
		_screen_wait.erase(cell)
		_pending_retry.erase(cell)
		_pending_tiles.erase(cell)
		if built.has("problem"):
			if problem.is_empty(): _fail(str(built.problem))
			return baked
		_blocks[cell] = _bake_block(cell, built)
		_block_recent.erase(cell); _block_recent.append(cell)
		if not _visible_blocks.has(cell): _visible_blocks.append(cell)
		_frame_commands[cell] = (_blocks[cell] as Dictionary).commands
		for tile_id: int in built.get("atlases", {}): _frame_atlases[tile_id] = built.atlases[tile_id]
		baked += 1
	_pending_blocks = remaining
	if _pending_blocks.is_empty(): _drop_arrival_tiles()
	if baked > 0:
		FRAME_HITCH.count("map.pending_blocks_baked", baked)
		_trim_block_cache(_visible_blocks)
		_metrics["visible_blocks"] = _visible_blocks.size()
		_metrics["cached_blocks"] = _blocks.size()
		_draw_generation += 1
		if is_instance_valid(_tile_ground): _tile_ground.queue_redraw()
	if _pending_blocks.is_empty() and _tile_pack != null and _tile_pack.has_method("release_held"):
		_tile_pack.call("release_held")
	elif baked > 0: _release_baked_atlases()
	return baked


## The blocks still waiting keep the atlases they asked for; those of the blocks
## just baked go.
func _release_baked_atlases() -> void:
	if _tile_pack != null and _tile_pack.has_method("release_baked"): _tile_pack.release_baked(self, _pending_blocks)


# Leave the retry timer in place for idle, unrelated or still pending
# work. A completed dependency can make progress in this same budget slice.
func _wake_blocks_for_chunk(member: String) -> void:
	var bounds: Rect2 = _chunk_rects.get(member,Rect2())
	if not bounds.has_area(): return
	for cell: Vector2i in _pending_retry.keys():
		if _block_rect(cell).grow(BUILD_MARGIN).intersects(bounds): _pending_retry.erase(cell)


func _wake_blocks_for_atlases(completed: PackedInt32Array, ahead: Rect2) -> void:
	if completed.is_empty(): return
	for cell: Vector2i in _pending_retry.keys():
		if not _block_rect(cell).intersects(ahead): continue
		var tiles: PackedInt32Array = _pending_tiles.get(cell,PackedInt32Array())
		for tile_id: int in completed:
			if tiles.has(tile_id):
				_pending_retry.erase(cell)
				break


func _refresh_collision() -> void:
	var stream: Variant = field.get("collision_stream") if field != null else null
	if is_instance_valid(stream): stream.refresh()


func _process(delta: float) -> void:
	var hitch_started: int = FRAME_HITCH.now()
	var hitch_nested: int = FRAME_HITCH.nested()
	_process_step(delta)
	FRAME_HITCH.add_self("map_renderer", hitch_started, hitch_nested)

func _process_step(delta: float) -> void:
	if not _configured: return
	if _inspector != null: _inspector_tick()
	elif tile_inspector_requested: set_tile_inspector(true)
	if _tile_pack != null and _tile_pack.has_method("prioritize"):
		# Refresh cheap cached hints before publication, even during the 50 ms
		# readiness retry interval. No chunk/record walk or texture acquisition.
		var ahead: Rect2 = _motion_coverage(_view_rect())
		for pending: Vector2i in _pending_blocks:
			if not _block_rect(pending).intersects(ahead): continue
			for tile_id: int in _pending_tiles.get(pending, PackedInt32Array()):
				_tile_pack.call("prioritize", tile_id)
	if _tile_pack != null and _tile_pack.has_method("pump_gpu"):
		_tile_pack.pump_gpu()
		if not _pending_retry.is_empty() and _tile_pack.has_method("completed_atlases_this_frame"):
			var completed: PackedInt32Array = _tile_pack.call("completed_atlases_this_frame")
			if not completed.is_empty(): _wake_blocks_for_atlases(completed,_motion_coverage(_view_rect()))
	if not _chunk_jobs.is_empty():
		var chunks_started: int = FRAME_HITCH.now()
		_pump_chunk_jobs()
		FRAME_HITCH.detail("map.chunk_install", chunks_started)
	var scope_started: int = FRAME_HITCH.now()
	var scope: String = "" if _arrival_view.has_area() else _scope_problem()
	FRAME_HITCH.detail("map.scope", scope_started)
	if not scope.is_empty(): _fail(scope); return
	var cell: Vector2i = field.world_to_cell(player.global_position)
	# The tile ground only draws _frame_commands, which change only in
	# _build_frame() (that queues its own redraw). Re-issuing every visible tile
	# draw on each 24 px step of the player was wasted work.
	if cell != _last_actor_cell:
		_last_actor_cell = cell
	_refresh_clock -= delta
	var budget: int = PENDING_BAKE_BUDGET_USEC
	var view_needed: bool = not _built_view.encloses(_motion_coverage(_view_rect()))
	if (_built_view.has_area() and view_needed) or _refresh_clock <= 0.0:
		_refresh_clock = 0.25
		var refresh_started: int = Time.get_ticks_usec()
		_refresh_view()
		if view_needed: budget -= Time.get_ticks_usec() - refresh_started
	if _configured and not _pending_blocks.is_empty() and budget > 0:
		var pending_started: int = FRAME_HITCH.now()
		_bake_pending(budget)
		FRAME_HITCH.detail("map.pending_bake", pending_started)
	_read_ahead_clock -= delta
	if _configured and _read_ahead_clock <= 0.0 and not _arrival_view.has_area():
		_read_ahead_clock = READ_AHEAD_INTERVAL
		var ahead_started: int = FRAME_HITCH.now()
		_read_ahead()
		FRAME_HITCH.detail("map.read_ahead", ahead_started)
	if _configured and _force_objects_refresh and not _arrival_view.has_area(): _refresh_static_objects()


## The screen and where it will be READ_AHEAD_SECONDS from now (the screen
## alone while standing).
func _read_ahead_path(screen: Rect2) -> Rect2:
	if not player is CharacterBody2D: return screen
	return read_ahead_rect(screen, (player as CharacterBody2D).get_real_velocity())

## `screen` merged with itself moved READ_AHEAD_SECONDS along `motion`
## (at most READ_AHEAD_MAX): the ground the actor reaches next.
static func read_ahead_rect(screen: Rect2, motion: Vector2) -> Rect2:
	if motion.length() < 1.0: return screen
	var lead: Vector2 = (motion * READ_AHEAD_SECONDS).limit_length(READ_AHEAD_MAX)
	return screen.merge(Rect2(screen.position + lead, screen.size))

## Queues worker reads for up to READ_AHEAD_BLOCKS_PER_PASS blocks on the
## actor's path beyond the built view (nearest first). Only chunk reads and
## atlas decodes: no bake and no pending state.
func _read_ahead() -> int:
	if _tile_pack == null or not player is CharacterBody2D: return 0
	var screen: Rect2 = _view_rect()
	# Blocks the screen is waiting for come first: no read-ahead meanwhile,
	# and leave at least half of the decode slots free.
	for pending: Vector2i in _pending_blocks:
		if _block_rect(pending).intersects(screen): return 0
	var jobs: Variant = _tile_pack.get("_jobs")
	if jobs is Dictionary and (jobs as Dictionary).size() >= READ_AHEAD_DECODE_SLOTS: return 0
	if _chunk_jobs.size() >= MAX_CHUNK_JOBS / 2: return 0
	var path: Rect2 = _read_ahead_path(screen)
	if path == screen: return 0
	var view: Rect2 = _built_view if _built_view.has_area() else screen.grow(BUILD_MARGIN)
	var first := Vector2i(floori(path.position.x / BLOCK), floori(path.position.y / BLOCK))
	var last := Vector2i(floori(path.end.x / BLOCK), floori(path.end.y / BLOCK))
	var center: Vector2 = screen.get_center()
	var cells: Array[Vector2i] = []
	for bx: int in range(first.x, last.x + 1):
		for by: int in range(first.y, last.y + 1):
			var cell := Vector2i(bx, by)
			if _blocks.has(cell) or _view_has_cell(view, cell): continue
			cells.append(cell)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _block_rect(a).get_center().distance_squared_to(center) < _block_rect(b).get_center().distance_squared_to(center))
	var asked: int = 0
	for cell: Vector2i in cells:
		if asked >= READ_AHEAD_BLOCKS_PER_PASS: break
		_request_block_tiles(cell)
		asked += 1
	return asked


func _draw_tiles(canvas: Node2D) -> void:
	if not _configured: return
	var observe: bool = _usage_generation != _draw_generation and not _arrival_view.has_area() and USAGE.actual_main(self)
	var view: Rect2=_view_rect().grow(-64.0) if observe else Rect2()
	var observed_refs: Dictionary={}
	var draw_blocks: Array[Vector2i] = _arrival_keep if _arrival_view.has_area() else _visible_blocks
	for cell: Vector2i in draw_blocks:
		var block: Dictionary = _blocks.get(cell, {})
		var viewport: Variant = block.get("viewport")
		if not is_instance_valid(viewport): continue
		canvas.draw_texture((viewport as SubViewport).get_texture(), Vector2(cell * BLOCK))
		if observe and _block_rect(cell).intersects(view):
			if block.has("usage_pending"):
				_reveal_usage(block.usage_pending, view, observed_refs)
			else:
				block["usage_pending"] = _first_draw_usage(block.commands, view, observed_refs)
	if observe:
		USAGE.observe_ground_refs(self, _tile_pack, observed_refs)
		_usage_generation = _draw_generation
		USAGE.flush()


func _draw() -> void:
	if _configured and not bool(field.get_meta("current523_source_field",false)): super._draw()


func _unhandled_input(event: InputEvent) -> void:
	# set_process(false) alone does not disable the inherited door input hook.
	if not _configured or _return_pending or not is_inside_tree() or not is_visible_in_tree() or field == null or not is_instance_valid(player): return
	if bool(field.get_meta("current523_source_field",false)): return
	super._unhandled_input(event)


func set_visual_mode(_mode: String) -> void:
	pass  # Preserve original candidate RGBA values rather than tinting the pack.


func _unresolved_tile(tile_id: int, detail: String) -> void:
	if _unresolved_logged.has(tile_id) or _unresolved_logged.size() >= 64: return
	_unresolved_logged[tile_id] = detail
	print("CURRENT523_TILE_UNRESOLVED ", detail)


func _fail(reason: String) -> bool:
	if _arrival_view.has_area():
		_arrival_problem = reason
		return false
	problem = reason
	failure = reason
	var active: bool = _configured and is_inside_tree() and is_visible_in_tree()
	_configured = false
	_frame_commands.clear(); _frame_atlases.clear(); _clear_blocks()
	if is_instance_valid(_tile_ground): _tile_ground.queue_redraw()
	set_process(false)
	if active and not _return_pending:
		_return_pending = true
		call_deferred("_emit_safe_return", reason)
	return false


func _emit_safe_return(reason: String) -> void:
	if is_inside_tree() and not is_queued_for_deletion(): safe_return_requested.emit(reason)


func _notification(what: int) -> void:
	# A render target may come back empty after the app returns; rebake.
	if what == NOTIFICATION_APPLICATION_RESUMED and _configured:
		_clear_blocks()
		_built_view = Rect2()
		_refresh_clock = 0.0


## A map the player has left puts down a part of what it holds with each call;
## true when only the node itself is left (left_land_release.gd).
var _left_files: Dictionary = {}
func retire_step() -> bool:
	if _configured:
		_configured = false
		set_process(false)
		_drop_chunk_jobs(true); _drop_block_jobs(true); _clear_pending_blocks()
		_frame_commands.clear(); _frame_atlases.clear(); _visible_blocks.clear()
		return false
	if not _blocks.is_empty():
		_free_block(_blocks.keys()[0])
		return false
	if not _raw_recent.is_empty():
		var member: String = _raw_recent.pop_back()
		_raw_chunks.erase(member); _static_tails.erase(member); _chunk_bins.erase(member); _chunk_atlas_ids.erase(member)
		return false
	if is_instance_valid(_static_spr):
		_static_spr.free()
		return false
	if _raw_sources != null:
		# The rows of this map's files are most of it: they go from a list of our
		# own, since a discarded read or another map may still use the pack's.
		if "_members" in _raw_sources: _left_files = (_raw_sources.get("_members") as Dictionary).duplicate(false)
		_raw_sources = null
		return false
	if not _left_files.is_empty():
		for member: Variant in _left_files.keys().slice(0, 100): _left_files.erase(member)
		return false
	if not _member_origins.is_empty():
		_member_origins.clear(); _chunk_rects.clear(); _chunk_buckets.clear(); _indexed_members.clear()
		return false
	return true


func _exit_tree() -> void:
	_configured = false
	var started: int = FRAME_HITCH.now()
	# No scene operations in either worker. Discard their outputs, but keep
	# their source and draw-list inputs alive until the map pump reaps them.
	_drop_chunk_jobs(true)
	_frame_commands.clear(); _frame_atlases.clear(); _raw_chunks.clear(); _raw_recent.clear(); _clear_blocks(true); _chunk_bins.clear()
	_chunk_atlas_ids.clear()
	_raw_sources = null; _tile_pack = null
	super._exit_tree()
	FRAME_HITCH.detail("map.renderer_retire", started)
