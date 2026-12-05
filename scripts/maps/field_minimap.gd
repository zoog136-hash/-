extends Control
class_name FieldMinimap

const COORD = preload("res://scripts/maps/world_coordinates.gd")
const REGION_GEOMETRY = preload("res://scripts/maps/map_region_geometry.gd")
const RASTER_CACHE = preload("res://scripts/maps/minimap_raster_cache.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const RETIRED_MAP_JOBS = preload("res://scripts/maps/current523_retired_map_jobs.gd")
## Local 523 coordinates drive the view as in the client presentation audit.
## The camera scale is local presentation policy, in world units per panel pixel.
const LOCAL_UNITS_PER_PIXEL: float = 10.0
const NATIVE_CROP_PADDING: int = 48
const BOSS_MARKER_COLOR := Color("dd7762")
const BOSS_MARKER_RADIUS: float = 3.0
var source_overview: Texture2D
var _native_overview: Image
var _native_crop_rect := Rect2i()
var _native_view := Rect2()
var _previous_native_crop: Dictionary = {}
var _native_crop_task: int = -1
var _native_crop_job: Dictionary = {}
var _native_crop_current: bool = false
# Two small S32 fallback images keep terrain available for a trip and return.
const RECENT_SOURCE_OVERVIEWS: int = 2
var _recent_source_overviews: Array[Dictionary] = []
## World rectangle of an original map picture (current523 UIMapImageInfo);
## empty when source_overview simply fills the minimap area.
var overview_world_rect := Rect2()
const MAP_IMAGES = preload("res://scripts/maps/current523_map_images.gd")
var boss_region_mesh: MultiMesh
var world: Node
var field: PlayableField
var bounds := Rect2(0,0,1,1)
var overlay_interval_seconds: float = 1.0
var clock: float = 0.0
var area := Rect2(9,27,204,136)
var follow_local_player: bool = true
var _drawn_world_rect := Rect2()
# Full-map geometry is immutable between field changes.
var cached_structure_floor: Array[PackedVector2Array] = []
var cached_structure_zones: Array[Dictionary] = []
var cached_structure_pits: Array[PackedVector2Array] = []
var cached_hunting_polygons: Dictionary = {}
var cached_static_geometry_ready: bool = false
# Static terrain is drawn by this control only when the field or size changes.
# Moving markers live on a child overlay that redraws on its own, so the
# hundreds of polygons/roads/portals are no longer re-submitted every tick.
var overlay: MinimapOverlay
var static_redraws: int = 0
var overlay_redraws: int = 0
# With a real renderer the static layer is rasterized once into a SubViewport
# texture, so each frame submits one textured quad instead of the ~2,000
# separate polygon/dot draw calls the retained canvas commands still cost.
# Headless runs (no renderer) and the brief build window draw directly.
var raster_cache = RASTER_CACHE.new()
var static_cache_enabled: bool = true
var static_only: bool = false
var static_generation: int = 0
var panel_style: StyleBoxFlat

class MinimapOverlay extends Control:
	var minimap: FieldMinimap
	func _draw() -> void:
		minimap._draw_dynamic(self)

func configure(controller: Node, value: PlayableField) -> void:
	# A pending crop can hold the previous field's pixels until it finishes.
	# Keep one job per HUD even if several fields are committed in succession.
	_native_crop_current = false
	world = controller
	field = value
	bounds = field.bounds if field != null else Rect2(Vector2.ZERO,world.world_size)
	overview_world_rect = Rect2()
	source_overview = null
	_native_overview = null
	_native_crop_rect = Rect2i()
	_native_view = Rect2()
	_previous_native_crop.clear()
	var local_world_size: Vector2 = area.size * LOCAL_UNITS_PER_PIXEL if _tracks_local_field() else Vector2.ZERO
	var original_picture: Dictionary = {}
	if field != null and bool(field.get_meta("current523_source_field", false)):
		original_picture = MAP_IMAGES.minimap_image(field, local_world_size)
	if original_picture.get("ok", false):
		source_overview = original_picture.texture
		_native_overview = original_picture.native_image
		overview_world_rect = original_picture.world_rect
		if _native_overview != null and is_instance_valid(world.get("player")):
			_native_view = _display_world_rect()
			var needed: Rect2i = _native_region_for_view(_native_view)
			if needed.has_area():
				var region: Rect2i = _padded_native_region(needed)
				_install_native_crop(region, _native_overview.get_region(region))
	else:
		source_overview = _fallback_overview() if field is OriginalPlayableField else null
	if field is NativePngField: source_overview = field.overview_texture()
	if _tracks_local_field():
		release_static()
		cached_static_geometry_ready = false
	else:
		_prepare_static_geometry()
		_cache_boss_markers()
	_drawn_world_rect = Rect2()
	clock = overlay_interval_seconds
	static_generation += 1
	raster_cache.invalidate()
	queue_redraw()
	if is_instance_valid(overlay): overlay.queue_redraw()
	call_deferred("_prepare_raster")

func _fallback_overview() -> Texture2D:
	if not field.has_method("adopt_fallback_overview"):
		return (field as OriginalPlayableField).overview_texture()
	for index: int in range(_recent_source_overviews.size()):
		var snapshot: Dictionary = _recent_source_overviews[index]
		if not field.call("adopt_fallback_overview", snapshot): continue
		_recent_source_overviews.remove_at(index)
		_recent_source_overviews.push_front(snapshot)
		return (field as OriginalPlayableField).overview_texture()
	var texture: Texture2D = (field as OriginalPlayableField).overview_texture()
	var generated: Dictionary = field.call("fallback_overview_snapshot")
	if not generated.is_empty():
		for index: int in range(_recent_source_overviews.size()):
			if _recent_source_overviews[index].identity != generated.identity: continue
			_recent_source_overviews.remove_at(index)
			break
		_recent_source_overviews.push_front(generated)
		if _recent_source_overviews.size() > RECENT_SOURCE_OVERVIEWS: _recent_source_overviews.pop_back()
	return texture


func set_static_cache_enabled(enabled: bool) -> void:
	static_cache_enabled = enabled
	if enabled: _prepare_raster()
	queue_redraw()

func _prepare_raster() -> void:
	if static_only or _tracks_local_field() or not static_cache_enabled or world == null or not is_inside_tree(): return
	raster_cache.prepare(self)

## Painter side: reuse the owner's prepared geometry for one raster build.
func adopt_static(owner: FieldMinimap) -> void:
	cached_structure_floor = owner.cached_structure_floor
	cached_structure_zones = owner.cached_structure_zones
	cached_structure_pits = owner.cached_structure_pits
	cached_hunting_polygons = owner.cached_hunting_polygons
	cached_static_geometry_ready = owner.cached_static_geometry_ready
	overview_world_rect = owner.overview_world_rect
	boss_region_mesh = owner.boss_region_mesh

func release_static() -> void:
	cached_structure_floor = []
	cached_structure_zones = []
	cached_structure_pits = []
	cached_hunting_polygons = {}
	boss_region_mesh = null

func _ready() -> void:
	if static_only:
		set_process(false)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	overlay = MinimapOverlay.new()
	overlay.name = "MinimapOverlay"
	overlay.minimap = self
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clock = overlay_interval_seconds
	tooltip_text = "클릭: 이동 경로 · 청록: 이동석 · 금색: 마을 · 빨강: 보스"
	resized.connect(_prepare_raster)
	get_viewport().size_changed.connect(_prepare_raster)

## The HUD minimap updates once per second. The local crop reuses its terrain texture.
func _process(delta: float) -> void:
	if _native_crop_task >= 0:
		var pending_current_view: bool = _native_crop_current
		_collect_native_crop()
		if pending_current_view: return
	clock -= delta
	if clock > 0.0: return
	if _native_overview != null and _tracks_local_field():
		var view: Rect2 = _display_world_rect()
		var needed: Rect2i = _native_region_for_view(view)
		if not _reuse_native_crop(needed):
			_request_native_crop(needed)
			return
		_native_view = view
	_redraw_overlay()

func _redraw_overlay() -> void:
	clock = overlay_interval_seconds
	if is_instance_valid(overlay): overlay.queue_redraw()
	else: queue_redraw()

func _exit_tree() -> void:
	_retire_native_crop()

func _point(p: Vector2) -> Vector2:
	return COORD.world_to_minimap(p,bounds,area)

func _tracks_local_field() -> bool:
	return follow_local_player and field != null and bool(field.get_meta("current523_source_field",false))

func _display_world_rect() -> Rect2:
	if not _tracks_local_field(): return bounds
	var extent: Vector2 = area.size * LOCAL_UNITS_PER_PIXEL
	return Rect2(world.player.global_position-extent*0.5,extent)

func _draw() -> void:
	if world == null:
		return
	if static_only:
		_draw_static_layer()
		return
	draw_style_box(_panel(),Rect2(Vector2.ZERO,size))
	# The local overlay draws the terrain crop and its markers together.
	if not _tracks_local_field():
		if static_cache_enabled and raster_cache.ready and raster_cache.texture() != null:
			draw_texture_rect(raster_cache.texture(),Rect2(raster_cache.logical_origin,raster_cache.logical_extent),false)
		else:
			static_redraws += 1
			_draw_static_layer()
			# Never add the SubViewport while drawing; build after this frame.
			if static_cache_enabled and DisplayServer.get_name() != "headless": call_deferred("_prepare_raster")
	var font: Font = get_theme_default_font()
	var heading: String = str(field.data.get("minimap",{}).get("title","ADEN  /  WORLD")) if field != null else "REGION  /  MAP"
	if field is OriginalPlayableField: heading = str(field.data.map_name)
	draw_string(font,Vector2(10,18),heading.to_upper(),HORIZONTAL_ALIGNMENT_LEFT,204,12,Color("decfae"))
	if not is_instance_valid(overlay): _draw_dynamic(self)

## Terrain, roads, markers and boss areas: everything that only changes with
## the field, its bounds or the control size. The heading stays direct text.
func _draw_static_layer() -> void:
	draw_rect(area,Color("202e27"))
	if source_overview != null and overview_world_rect.has_area(): _draw_original_picture()
	elif source_overview != null: draw_texture_rect(source_overview,area,false)
	if field != null:
		_draw_structure_geography()
		for surface: Dictionary in field.data.get("surfaces",[]):
			if field.data.has("hunting_paths") and field.data.has("world_geometry") and not surface.has("polygon"): continue
			if surface.has("polygon"):
				draw_colored_polygon(_map_polygon(surface),Color("56565b"))
				continue
			var a: Array = surface["rect"]
			var top: Vector2 = _point(Vector2(float(a[0]),float(a[1])))
			var end: Vector2 = _point(Vector2(float(a[0])+float(a[2]),float(a[1])+float(a[3])))
			draw_rect(Rect2(top,end-top),Color("56565b"))
		for region: Dictionary in field.data["regions"]:
			if region.has("polygon"):
				var polygon: PackedVector2Array = _map_polygon(region)
				draw_colored_polygon(polygon,Color(str(region.color),.2))
				continue
			var p: Vector2 = _point(COORD.array_vector(region["center"]))
			if field.data.has("hunting_paths"):
				_draw_hunting_region(region)
				continue
			var r: float = float(region["radius"])/bounds.size.x*area.size.x
			var color := Color(str(region["color"]),.3)
			draw_circle(p,r,color)
			draw_arc(p,r,0,TAU,24,Color(color,.5),1,true)
		for water: Dictionary in field.data["water"]:
			var points := PackedVector2Array()
			for p: Array in water["polygon"]:
				points.append(_point(COORD.array_vector(p)))
			draw_colored_polygon(points,Color(str(water.get("shallow_color","4c7e84"))))
		for road: Dictionary in field.data["roads"]:
			var points := PackedVector2Array()
			for p: Array in road["points"]:
				points.append(_point(COORD.array_vector(p)))
			draw_polyline(points,Color("b7a378"),1.7,true)
		for npc: Dictionary in field.data["npc_spawn"]:
			draw_circle(_point(COORD.array_vector(npc["position"])),2.0,Color("e6c16f"))
		for portal: Dictionary in field.data["portal"]:
			draw_circle(_point(COORD.array_vector(portal["position"])),3.0,Color("7fddd1"))
		for region: Dictionary in field.data["regions"]:
			if str(region["type"]) in ["safe","boss"]:
				draw_circle(_point(COORD.array_vector(region["center"])),3.0,Color("e6c16f") if str(region["type"])=="safe" else Color("dd7762"))
		_draw_boss_regions()
		_draw_hunting_obstacles()

## The original picture placed by its own world rectangle, clipped to the area.
func _draw_original_picture() -> void:
	_draw_map_crop(self,bounds,overview_world_rect)

func _draw_map_crop(canvas: CanvasItem, view: Rect2, picture: Rect2) -> void:
	var shown: Rect2 = view.intersection(picture).intersection(bounds)
	if not shown.has_area() or not picture.has_area(): return
	var target := Rect2(COORD.world_to_minimap(shown.position,view,area),shown.size/view.size*area.size)
	var pixel_size: Vector2 = Vector2(_native_overview.get_size()) if _native_overview != null else source_overview.get_size()
	var source: Rect2 = _picture_pixels(shown, picture, pixel_size)
	if _native_overview != null:
		if not _native_crop_rect.encloses(_native_region(source)): return
		source.position -= Vector2(_native_crop_rect.position)
	canvas.draw_texture_rect_region(source_overview,target,source)

static func _picture_pixels(shown: Rect2, picture: Rect2, pixel_size: Vector2) -> Rect2:
	return Rect2((shown.position - picture.position) / picture.size * pixel_size, shown.size / picture.size * pixel_size)

# Keep a gutter for filtering and a margin for movement. Refreshing the HUD
# reuses the same upload until the requested source pixels leave this region.
func _native_region(source: Rect2) -> Rect2i:
	var first := Vector2i(source.position.floor())
	var last := Vector2i(source.end.ceil())
	return Rect2i(first, last - first).grow(1).intersection(Rect2i(Vector2i.ZERO, _native_overview.get_size()))

func _native_region_for_view(view: Rect2) -> Rect2i:
	var shown: Rect2 = view.intersection(overview_world_rect).intersection(bounds)
	if not shown.has_area(): return Rect2i()
	return _native_region(_picture_pixels(shown, overview_world_rect, Vector2(_native_overview.get_size())))

func _padded_native_region(needed: Rect2i) -> Rect2i:
	return needed.grow(NATIVE_CROP_PADDING).intersection(Rect2i(Vector2i.ZERO, _native_overview.get_size()))

func _reuse_native_crop(needed: Rect2i) -> bool:
	if not needed.has_area() or _native_crop_rect.encloses(needed): return true
	if _previous_native_crop.is_empty() or not (_previous_native_crop.rect as Rect2i).encloses(needed): return false
	var previous: Dictionary = _previous_native_crop
	_previous_native_crop = {"rect": _native_crop_rect, "texture": source_overview}
	_native_crop_rect = previous.rect
	source_overview = previous.texture
	FRAME_HITCH.count("hud.minimap_crop_reused")
	return true

func _install_native_crop(region: Rect2i, crop: Image) -> void:
	if _native_crop_rect.has_area():
		_previous_native_crop = {"rect": _native_crop_rect, "texture": source_overview}
	var started: int = FRAME_HITCH.now()
	source_overview = ImageTexture.create_from_image(crop)
	_native_crop_rect = region
	FRAME_HITCH.detail("hud.minimap_crop_upload", started)

func _request_native_crop(needed: Rect2i) -> void:
	if _native_crop_task >= 0 or not RETIRED_MAP_JOBS.accept_new_work(): return
	_native_crop_job = {"source": _native_overview, "rect": _padded_native_region(needed)}
	_native_crop_current = true
	# The worker reads the verified, immutable Image and writes to its own job.
	_native_crop_task = WorkerThreadPool.add_task(_extract_native_crop.bind(_native_crop_job), false, "HUD minimap crop")

static func _extract_native_crop(job: Dictionary) -> void:
	job.crop = (job.source as Image).get_region(job.rect)

func _collect_native_crop() -> void:
	if not WorkerThreadPool.is_task_completed(_native_crop_task): return
	WorkerThreadPool.wait_for_task_completion(_native_crop_task)
	var job: Dictionary = _native_crop_job
	_native_crop_job = {}
	_native_crop_task = -1
	if not _native_crop_current: return
	_native_crop_current = false
	var view: Rect2 = _display_world_rect()
	var needed: Rect2i = _native_region_for_view(view)
	if not _reuse_native_crop(needed):
		# If the player has moved further, let the next tick request that view.
		if not (job.rect as Rect2i).encloses(needed): return
		_install_native_crop(job.rect, job.crop)
	_native_view = view
	_redraw_overlay()

func _retire_native_crop() -> void:
	if _native_crop_task < 0: return
	RETIRED_MAP_JOBS.retire(_native_crop_task, _native_crop_job)
	_native_crop_job = {}
	_native_crop_task = -1
	_native_crop_current = false

func _draw_local_map(canvas: CanvasItem, view: Rect2) -> void:
	canvas.draw_rect(area,Color("202e27"))
	if _native_overview != null or source_overview != null:
		_draw_map_crop(canvas,view,overview_world_rect if overview_world_rect.has_area() else bounds)
	for style: Array in [["npc_spawn",2.0,Color("e6c16f")],["portal",3.0,Color("7fddd1")]]:
		for row: Dictionary in field.data.get(style[0],[]):
			var spot: Vector2 = COORD.world_to_minimap(COORD.array_vector(row.position),view,area)
			if area.grow(-style[1]).has_point(spot): canvas.draw_circle(spot,style[1],style[2])

## Moving markers and the region title, drawn on `canvas` (the overlay).
func _draw_dynamic(canvas: CanvasItem) -> void:
	if world == null:
		return
	var hitch_started: int = FRAME_HITCH.now()
	_drawn_world_rect = _native_view if _native_view.has_area() else _display_world_rect()
	if _tracks_local_field(): _draw_local_map(canvas,_drawn_world_rect)
	_draw_markers(canvas,_drawn_world_rect)
	FRAME_HITCH.detail("hud.minimap_overlay", hitch_started)

func _boss_marker_points(view: Rect2) -> PackedVector2Array:
	var markers := PackedVector2Array()
	var inset: Rect2 = area.grow(-BOSS_MARKER_RADIUS)
	for child: Node in world.monsters_root.get_children():
		var monster := child as TwilightMonster
		if monster == null or monster.dead or not monster.shows_boss_marker() or not view.has_point(monster.global_position): continue
		var spot: Vector2 = COORD.world_to_minimap(monster.global_position,view,area)
		if inset.has_point(spot): markers.append(spot)
	return markers

func _draw_markers(canvas: CanvasItem, view: Rect2) -> void:
	overlay_redraws += 1
	var font: Font = get_theme_default_font()
	var player_position: Vector2 = world.player.global_position
	for spot: Vector2 in _boss_marker_points(view):
		canvas.draw_circle(spot,BOSS_MARKER_RADIUS,BOSS_MARKER_COLOR)
	var camera: Camera2D = world.player.camera
	var extent: Vector2 = get_viewport_rect().size / camera.zoom
	var camera_center: Vector2 = camera.get_screen_center_position()
	var top: Vector2 = COORD.world_to_minimap(camera_center-extent*.5,view,area)
	var bottom: Vector2 = COORD.world_to_minimap(camera_center+extent*.5,view,area)
	# The map projection can flip an axis (bottom above top): a positive rect.
	canvas.draw_rect(Rect2(top,bottom-top).abs().intersection(area.abs()),Color(1,1,1,.18),false,1)
	var p: Vector2 = COORD.world_to_minimap(player_position,view,area)
	var direction: Vector2 = [Vector2.DOWN,Vector2.UP,Vector2.LEFT,Vector2.RIGHT][world.player.facing]
	var side := Vector2(-direction.y,direction.x)
	canvas.draw_circle(p,5,Color("101a18"))
	canvas.draw_colored_polygon(PackedVector2Array([p+direction*6,p-direction*3+side*3,p-direction*3-side*3]),Color("faf0bb"))
	canvas.draw_string(font,Vector2(9,181),_overlay_title(player_position),HORIZONTAL_ALIGNMENT_LEFT,204,12,Color("d7ceba"))

func _overlay_title(player_position: Vector2) -> String:
	# Original fields already render the static short name here. The
	# discarded dynamic lookup can scan native area declarations on redraw.
	if field is OriginalPlayableField: return str(field.data.short_name)
	if field == null: return "지역 지도"
	var region: Dictionary = field.region_at(player_position)
	return str(region["name"]) + (" · 안전" if str(region["type"])=="safe" else " · 사냥터")

func _map_polygon(record: Dictionary, key: String = "polygon") -> PackedVector2Array:
	var points := PackedVector2Array()
	for p: Vector2 in REGION_GEOMETRY.polygon(record,key): points.append(_point(p))
	return points

func _prepare_static_geometry() -> void:
	cached_structure_floor.clear()
	cached_structure_zones.clear()
	cached_structure_pits.clear()
	cached_hunting_polygons.clear()
	cached_static_geometry_ready = false
	if field == null: return
	if field.data.has("world_geometry"):
		var structure: Dictionary = field.data.world_geometry
		for raw: Array in field.data.navigable_polygons:
			cached_structure_floor.append(_map_polygon({"polygon":raw}))
		for zone: Dictionary in structure.terrain_zones:
			var zone_shape: PackedVector2Array = REGION_GEOMETRY.polygon(zone)
			for raw: Array in field.data.navigable_polygons:
				for clipped: PackedVector2Array in Geometry2D.intersect_polygons(zone_shape,REGION_GEOMETRY.polygon({"polygon":raw})):
					var mapped := PackedVector2Array()
					for p: Vector2 in clipped: mapped.append(_point(p))
					cached_structure_zones.append({"points":mapped, "color":Color(str(zone.tint))})
		for shape: Dictionary in field.data.collision:
			if str(shape.kind) == "dungeon_pit":
				cached_structure_pits.append(_map_polygon(shape,"points"))
	if field.data.has("hunting_paths"):
		for region: Dictionary in field.data.regions:
			if str(region.get("type","")) == "safe" or region.has("polygon"): continue
			var outlines: Array[PackedVector2Array] = []
			for spawn: Dictionary in field.data.get("monster_spawn",[]):
				if str(spawn.id) != str(region.id): continue
				var geometry: PackedVector2Array
				if spawn.has("polygon"):
					geometry = REGION_GEOMETRY.polygon(spawn)
				else:
					var a: Array = spawn.rect
					geometry = PackedVector2Array([Vector2(a[0],a[1]), Vector2(a[0]+a[2],a[1]), Vector2(a[0]+a[2],a[1]+a[3]), Vector2(a[0],a[1]+a[3])])
				for floor: PackedVector2Array in field.navigable_polygons:
					for clipped: PackedVector2Array in Geometry2D.intersect_polygons(geometry,floor):
						var outline := PackedVector2Array()
						for p: Vector2 in clipped: outline.append(_point(p))
						outlines.append(outline)
			cached_hunting_polygons[str(region.id)] = outlines
	cached_static_geometry_ready = true

func _draw_structure_geography() -> void:
	if not field.data.has("world_geometry"): return
	var structure: Dictionary = field.data.world_geometry
	draw_rect(area,Color(str(structure.void_color)))
	for outline: PackedVector2Array in cached_structure_floor:
		draw_colored_polygon(outline,Color("64715d") if str(field.data.map_id)=="aden_world" else Color("777578"))
	for entry: Dictionary in cached_structure_zones:
		draw_colored_polygon(entry.points,entry.color)
	for outline: PackedVector2Array in cached_structure_pits:
		draw_colored_polygon(outline,Color("090b10"))

func _cache_boss_markers() -> void:
	boss_region_mesh=null
	if not field is NativePngField or str(field.data.map_id)!="escaros_world":return
	# The same sampled floor dots previously submitted ~2,000 separate draws
	# every displayed frame. Geometry is static for the lifetime of this field.
	var positions:=PackedVector2Array()
	for spawn: Dictionary in field.data.get("monster_spawn",[]):
		if str(spawn.get("mode",""))!="boss" or (not spawn.has("polygon") and not spawn.has("polygons")):continue
		var cells: Array=field.spawn_cells.get(str(spawn.id),[])
		var stride: int=maxi(1,ceili(float(cells.size())/480.0))
		for i: int in range(0,cells.size(),stride):positions.append(_point(field.cell_to_world(cells[i])))
	if positions.is_empty():return
	var vertices:=PackedVector3Array()
	for i: int in range(16):
		var a:=Vector2.from_angle(TAU*i/16.0)*1.1
		var b:=Vector2.from_angle(TAU*(i+1)/16.0)*1.1
		vertices.append(Vector3.ZERO);vertices.append(Vector3(a.x,a.y,0));vertices.append(Vector3(b.x,b.y,0))
	var arrays: Array=[];arrays.resize(Mesh.ARRAY_MAX);arrays[Mesh.ARRAY_VERTEX]=vertices
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	boss_region_mesh=MultiMesh.new();boss_region_mesh.transform_format=MultiMesh.TRANSFORM_2D
	boss_region_mesh.use_colors=true;boss_region_mesh.mesh=mesh;boss_region_mesh.instance_count=positions.size()
	for i: int in range(positions.size()):
		boss_region_mesh.set_instance_transform_2d(i,Transform2D(0,positions[i]))
		boss_region_mesh.set_instance_color(i,Color(.9,.35,.25,.45))

func _draw_boss_regions() -> void:
	if boss_region_mesh!=null:draw_multimesh(boss_region_mesh,null)
	for spawn: Dictionary in field.data.get("monster_spawn",[]):
		if str(spawn.get("mode",""))!="boss": continue
		var raw_polygons: Array=[]
		if spawn.has("polygon"): raw_polygons=[spawn.polygon]
		elif spawn.has("polygons"): raw_polygons=spawn.polygons
		if raw_polygons.is_empty(): continue
		var cells: Array = field.spawn_cells.get(str(spawn.id),[])
		var stride: int = maxi(1,ceili(float(cells.size())/480.0))
		if boss_region_mesh==null:
			for i: int in range(0,cells.size(),stride):
				draw_circle(_point(field.cell_to_world(cells[i])),1.1,Color(.9,.35,.25,.45))
		for raw: Array in raw_polygons:
			if raw.size()<3: continue
			var points: PackedVector2Array=_map_polygon({"polygon":raw})
			points.append(points[0])
			draw_polyline(points,Color(.9,.35,.25,.7),1.0,true)

func _draw_hunting_region(region: Dictionary) -> void:
	if str(region.type)=="safe": return
	for outline: PackedVector2Array in cached_hunting_polygons.get(str(region.id),[]):
		draw_colored_polygon(outline,Color(str(region.color),.16))

func _draw_hunting_obstacles() -> void:
	if not field.data.has("hunting_paths"): return
	# Draw the same physical objects and boundary shapes used by walking.
	for obstacle: Dictionary in field.data.collision:
		if str(obstacle.get("placement_group",""))!="hunting_paths_v1": continue
		if obstacle.shape=="polygon":
			draw_colored_polygon(_map_polygon(obstacle,"points"),Color("30323b"))
		elif obstacle.shape=="circle" and obstacle.has("hunting_lane"):
			var radius: float=maxf(.55,float(obstacle.radius)/bounds.size.x*area.size.x)
			draw_circle(_point(COORD.array_vector(obstacle.center)),radius,Color("30323b"))

func _panel() -> StyleBoxFlat:
	if panel_style != null: return panel_style
	var style := StyleBoxFlat.new()
	panel_style = style
	style.bg_color = Color(.035,.045,.036,.93)
	style.border_color = Color("726448")
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	return style

func _gui_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed)
	if pressed and area.has_point(event.position):
		# 사용자 목록 11: as on the client's HUD, a tap on the minimap opens the
		# original world map (once; the touch's mouse twin finds it open). Without
		# the original map the tap keeps walking there.
		if world.hud.has_method("open_world_map_from_minimap") and bool(world.hud.call("open_world_map_from_minimap")):
			accept_event()
			return
		var view: Rect2 = _drawn_world_rect if _drawn_world_rect.has_area() else _display_world_rect()
		world._set_click_destination(COORD.minimap_to_world(event.position,view,area))
		accept_event()
