extends SceneTree
## Original 523 map picture/name for current523 fields: the picture's world
## rectangle follows UIMapImageInfo (Ratio/BaseLoc/BasePixel) with the same OWN
## registration as the world-map click owner, the minimap draws it clipped to
## its area instead of the own S32 blocks, and names come from DescData_Korean.
const IMAGES = preload("res://scripts/maps/current523_map_images.gd")
const MINIMAP = preload("res://scripts/maps/field_minimap.gd")
const CLICK = preload("res://scripts/maps/current523_world_map_coordinates.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
var checks: int = 0
var failures: Array[String] = []

class FakeCoordinates extends RefCounted:
	var valid: bool = true
	var basis_x := Vector2(24, 12)
	var basis_y := Vector2(-24, 12)
	func components_to_world(source: Array) -> Vector2:
		var x: float = float(source[0]) - 32000.0
		var y: float = float(source[1]) - 32000.0
		return basis_x * x + basis_y * y
	func components_to_world_checked(source: Array) -> Vector2: return components_to_world(source)

class FakeField extends RefCounted:
	var coordinates := FakeCoordinates.new()
	var data: Dictionary = {"source_land_id": 4}

class CropWorld extends Node2D:
	var player := Node2D.new()
	func _init() -> void: add_child(player)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok and failures.size() < 20: failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var info: Dictionary = {"Ratio": 24.0, "BaseLocX": 33430, "BaseLocY": 32813, "BasePixelX": 1590, "BasePixelY": 790}
	var field := FakeField.new()
	var rect: Rect2 = IMAGES.world_rect(field.coordinates, info, Vector2(3200, 1974))
	var anchor: Vector2 = field.coordinates.components_to_world([33430.5, 32813.5])
	check(rect.size == Vector2(3200, 1974) * 24.0, "picture covers size * Ratio world units")
	check(rect.position + Vector2(1590, 790) * 24.0 == anchor, "BasePixel lands on the BaseLoc cell centre")
	# Same registration as the world-map click owner (pixel -> source cell).
	field.set_meta("current523_source_field", true)
	var pixel: Dictionary = {"native_texture_pixel_registration_complete": true, "pixel_space": "intrinsic_texture_top_left_x_right_y_down",
		"pixel_coordinate_convention": "continuous_edges_before_display_flips", "raw_pixel": Vector2(2000, 1000), "texture_size": Vector2(3200, 1974), "source_image_info": info}
	var projected: Dictionary = CLICK.project(field, pixel)
	var expected: Vector2 = rect.position + Vector2(2000, 1000) * 24.0
	check(projected.get("ok", false) and (projected.world_position as Vector2).distance_to(expected) < 0.01, "minimap picture and world-map click agree")
	check(not IMAGES.world_rect(field.coordinates, {"Ratio": 0.0, "BaseLocX": 1, "BaseLocY": 1, "BasePixelX": 1, "BasePixelY": 1}, Vector2(10, 10)).has_area(), "Ratio 0 has no placement")
	check(not IMAGES.minimap_image(RefCounted.new()).get("ok", true), "only current523 source fields")
	var minimap: String = FileAccess.get_file_as_string("res://scripts/maps/field_minimap.gd")
	check(minimap.contains("MAP_IMAGES.minimap_image(field, local_world_size)") and minimap.contains("canvas.draw_texture_rect_region(source_overview,target,source)") and minimap.contains("view.intersection(picture).intersection(bounds)") and minimap.contains("overview_world_rect = owner.overview_world_rect"), "minimap clips the original picture to its moving view and field rectangle")
	await _check_native_crop()
	var hud: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(hud.contains("_select_current_world_map()") and hud.contains("\"select_offered_world\""), "world map selects the current Land's offered World on open")
	# Map window copy: shrunk storage, original pixel size reported to the window.
	var adapter: String = FileAccess.get_file_as_string("res://scripts/maps/source523_map_image_adapter.gd")
	check(adapter.contains("MAP_IMAGES.window_texture(") and IMAGES.WINDOW_MAX_EDGE <= 2048, "map window uses the shrunk premultiplied copy")
	var small := Image.create_empty(1600, 987, false, Image.FORMAT_RGBA8)
	var copy := ImageTexture.create_from_image(small)
	copy.set_size_override(Vector2i(3200, 1974))
	check(copy.get_width() == 3200 and copy.get_height() == 1974 and copy.get_size() == Vector2(3200, 1974), "size override keeps original pixel geometry")
	check(not hud.contains("original_main_ui_status[\"world_map_selection\"]=view.call("), "HUD status keeps no texture reference")
	var evidence: String = "not_installed"
	if DEF.row_count("UIMapWorld") > 0:
		evidence = "installed"
		check(IMAGES.korean_name(4) == "아덴대륙" and IMAGES.korean_name(0) == "말하는 섬", "original Korean Land names")
		check(int(IMAGES.world_row(4).get("ID", -1)) == 5 and int(IMAGES.world_row(4).get("MapImageInfoID", -1)) == 19, "Aden World 5 -> W_aden image info 19")
		check(str(IMAGES.area_at(4, Vector2i(33465, 32658)).get("name", "")) == "기란 마을", "original zone name at a Giran cell")
		if IMAGES.IMAGES.active() is RefCounted: await _check_prepared_window()
	if OS.get_environment("TWILIGHT_TEST_MINIMAP_ORIGINAL_IMAGE") == "1":
		var extent := Vector2(2040, 1360)
		var original: Dictionary = IMAGES.minimap_image(field, extent)
		check(original.get("ok", false) and original.get("path") == "Image/Map/W_aden.png" and original.get("world_rect") == rect,
			"the authenticated original image pack supplies W_aden with the same world registration: " + str(original.get("reason", "")))
		var native: Image = original.get("native_image")
		check(native != null and native.get_size() == Vector2i(3200, 1974) and original.get("texture") == null,
			"Aden HUD keeps the native dimensions without uploading the whole texture")
		var whole: Dictionary = IMAGES.minimap_image(field)
		var preview: Texture2D = whole.get("texture")
		check(preview != null and preview.get_width() == IMAGES.MINIMAP_MAX_EDGE and whole.get("world_rect") == rect,
			"whole-map caller still gets its bounded preview with the same world registration")
		check(native != null and IMAGES.minimap_image(field, extent).get("native_image") == native and native.get_size() == Vector2i(3200, 1974),
			"building a whole-map preview does not shrink or evict the HUD's native pixels")
	_check_picture_cache()
	if OS.get_environment("TWILIGHT_TEST_MINIMAP_ORIGINAL_IMAGE") == "1":
		# Returning to Aden from another Land reuses the decoded W_aden pixels.
		var extent := Vector2(2040, 1360)
		var aden: Image = IMAGES.minimap_image(field, extent).get("native_image")
		var other := FakeField.new()
		other.set_meta("current523_source_field", true)
		other.data = {"source_land_id": 22802}
		var visited: Dictionary = IMAGES.minimap_image(other, extent)
		check(visited.get("ok", false) and visited.get("path") != "Image/Map/W_aden.png", "another Land has its own original picture: " + str(visited.get("reason", "")))
		check(aden != null and IMAGES.minimap_image(field, extent).get("native_image") == aden, "returning to Aden reuses the decoded picture (no second decode)")
	print("CURRENT523_MAP_IMAGES_RESULT " + JSON.stringify({"checks": checks, "failures": failures, "original": evidence}))
	quit(0 if failures.is_empty() else 1)

## Recently used pictures stay within MINIMAP_CACHE_BYTES (least recently
## used dropped first, the picture in use always kept, other packs dropped).
func _check_picture_cache() -> void:
	var saved: Dictionary = IMAGES._cache.duplicate()
	IMAGES._cache.clear()
	var pack := RefCounted.new()
	var budget: int = IMAGES.MINIMAP_CACHE_BYTES
	var big_side: int = int(sqrt(float(budget) * 0.75 / 4.0))
	var small_side: int = int(sqrt(float(budget) * 0.1 / 4.0))
	IMAGES._cache["old_pack"] = {"pack": RefCounted.new(), "native_image": Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)}
	IMAGES._cache["aden"] = {"pack": pack, "native_image": Image.create_empty(big_side, big_side, false, Image.FORMAT_RGBA8)}
	IMAGES._cache["small_a"] = {"pack": pack, "native_image": Image.create_empty(small_side, small_side, false, Image.FORMAT_RGBA8)}
	IMAGES._trim_cache("small_a", pack)
	check(not IMAGES._cache.has("old_pack"), "another pack's picture is dropped")
	check(IMAGES._cache.has("aden") and IMAGES._cache.has("small_a"), "pictures within the budget are kept (round trip Aden -> other Land -> Aden)")
	IMAGES._cache["small_b"] = {"pack": pack, "native_image": Image.create_empty(small_side, small_side, false, Image.FORMAT_RGBA8)}
	IMAGES._cache["small_c"] = {"pack": pack, "native_image": Image.create_empty(small_side, small_side, false, Image.FORMAT_RGBA8)}
	IMAGES._trim_cache("small_c", pack)
	var total: int = 0
	for key: String in IMAGES._cache: total += IMAGES._picture_bytes(IMAGES._cache[key])
	check(total <= budget, "kept pictures fit the budget (%d <= %d)" % [total, budget])
	check(not IMAGES._cache.has("aden") and IMAGES._cache.has("small_c"), "the least recently used picture goes first, the one in use stays")
	IMAGES._cache.clear()
	IMAGES._cache["huge"] = {"pack": pack, "native_image": Image.create_empty(big_side * 2, big_side * 2, false, Image.FORMAT_RGBA8)}
	IMAGES._trim_cache("huge", pack)
	check(IMAGES._cache.has("huge"), "the picture in use stays even above the budget")
	IMAGES._cache = saved

## The window's picture decoded by a worker is the same as the direct one, and
## nothing of it stays after release_window().
func _check_prepared_window() -> void:
	var info: Dictionary = DEF.row("UIMapImageInfo", 19)
	var asset: Dictionary = DEF.related("AssetView", "AssetId", int(info.ImageID))[0]
	var path: String = str(DEF.row("AssetType", int(asset.AssetTypeId)).Path) + str(asset.FilePath)
	var direct: Dictionary = IMAGES.window_texture(int(info.ImageID), int(asset.AssetTypeId), path)
	var calls: Array = []
	check(IMAGES.prepare_window(5, func() -> void: calls.append(1)) and IMAGES.window_pending() and calls.is_empty(), "the picture is prepared after the call returns")
	for _frame: int in 600:
		if not calls.is_empty(): break
		await process_frame
	check(calls.size() == 1 and not IMAGES.prepare_window(5, Callable()), "a ready picture is told once and needs no second wait")
	var prepared: Dictionary = IMAGES.window_texture(int(info.ImageID), int(asset.AssetTypeId), path)
	check(direct.get("ok", false) and prepared.get("ok", false) and prepared.texture.get_size() == direct.texture.get_size()
		and prepared.texture.get_image().get_data() == direct.texture.get_image().get_data(), "prepared and direct pictures have the same pixels")
	IMAGES.prepare_window(5, func() -> void: calls.append(2))
	IMAGES.release_window()
	for _frame: int in 60: await process_frame
	check(calls.size() == 1 and IMAGES._window_ready.is_empty() and not IMAGES.window_pending(), "a closed window gets no picture and keeps none")

func _check_native_crop() -> void:
	var map := MINIMAP.new()
	var world := CropWorld.new()
	map.world = world
	map.field = PlayableField.new()
	map.field.set_meta("current523_source_field", true)
	var art := Image.create_empty(340, 200, false, Image.FORMAT_RGBA8)
	art.fill(Color("305582"))
	art.set_pixel(100, 80, Color("edc674"))
	art.set_pixel(335, 195, Color("206347"))
	map._native_overview = art
	map.overview_world_rect = Rect2(Vector2.ZERO, Vector2(art.get_size()))
	map.bounds = map.overview_world_rect
	map.area = Rect2(0, 0, 3, 2)
	var window := Rect2(100.25, 80.5, 30, 20)
	world.player.position = window.get_center()
	map._process(0.0)
	await _finish_crop(map)
	var initial: Rect2i = map._native_crop_rect
	var texture: Texture2D = map.source_overview
	check(initial == Rect2i(51, 31, 129, 119) and texture != null and texture.get_size() == Vector2(initial.size),
		"crop uploads only the required native pixels plus a filtering gutter and a movement margin")
	if DisplayServer.get_name() != "headless" and texture != null:
		check(texture.get_image().get_data() == art.get_region(initial).get_data(), "the HUD crop contains the exact decoded pixels")
	world.player.position += Vector2(12, 4)
	map._process(1.0)
	check(map._native_crop_task == -1 and map.source_overview == texture and map._native_crop_rect == initial,
		"movement inside the margin keeps the existing upload without starting a job")
	var prior_view: Rect2 = map._native_view
	world.player.position = Vector2(326.5, 189.2)
	map._process(1.0)
	check(map._native_crop_task >= 0 and map.source_overview == texture and map._native_view == prior_view,
		"crossing a boundary schedules the crop while keeping the last coherent view")
	await _finish_crop(map)
	var edge: Rect2i = map._native_crop_rect
	check(map.source_overview != texture and edge.end == art.get_size() and edge.has_point(Vector2i(335, 195))
		and map._native_view == map._display_world_rect() and map.clock == 1.0,
		"the finished upload and its clipped world view are published together on the scene thread")
	if DisplayServer.get_name() != "headless" and map.source_overview != null:
		check(map.source_overview.get_image().get_data() == art.get_region(edge).get_data(), "an edge crop keeps the same native pixels")
	world.player.position = window.get_center()
	map._process(1.0)
	check(map._native_crop_task == -1 and map.source_overview == texture and map._native_crop_rect == initial,
		"returning to the previous crop reuses its upload")
	world.player.position = Vector2(225, 30)
	map._process(1.0)
	check(map._native_crop_task >= 0, "a third view schedules a new crop")
	world.player.position = window.get_center()
	await _finish_crop(map)
	check(map.source_overview == texture and map._native_view == window, "a late crop does not replace terrain after the view moves back")
	world.player.position = Vector2(225, 30)
	map._process(1.0)
	var pending: int = map._native_crop_task
	map.configure(world, map.field)
	check(pending >= 0 and map._native_crop_task == pending, "reconfiguring keeps at most one pending crop per HUD")
	await _finish_crop(map)
	check(map.source_overview == null and map._native_overview == null, "a crop from the previous field cannot be installed")
	map._retire_native_crop()
	map.free()
	world.free()

func _finish_crop(map: FieldMinimap) -> void:
	var deadline: int = Time.get_ticks_msec() + 3000
	while map._native_crop_task >= 0 and Time.get_ticks_msec() < deadline:
		await process_frame
		map._process(0.0)
	check(map._native_crop_task == -1, "a scheduled crop completes without waiting for a redraw")
