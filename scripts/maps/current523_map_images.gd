extends RefCounted
## Original 523 map picture and Korean name of a current523 Land.
## UIMapWorld (LandID, DescID, MapImageInfoID) -> UIMapImageInfo (ImageID,
## Ratio, BaseLoc, BasePixel) -> AssetView/AssetType (the original
## "Image/Map/W_*.png" bytes from the installed image pack). Nothing is drawn,
## generated or substituted: without the picture the caller keeps its own view.
## Placement uses the same OWN registration as the world-map click owner
## (current523_world_map_coordinates.gd): Ratio is field canvas units per image
## pixel along the field canvas axes and BaseLoc names a cell centre, so the
## whole picture covers world Rect2(W(BaseLoc) - BasePixel*Ratio, size*Ratio).
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const IMAGES = preload("res://scripts/ui/source523_image_assets.gd")
const POLICY: String = "OWN_SOURCE_CELL_CENTER_FIELD_RATIO_V1"
## Whole-map copies stay small. The HUD can instead hold one decoded original
## on the CPU and upload a small region at the original pixel resolution.
const MINIMAP_MAX_EDGE: int = 1024
const MINIMAP_NATIVE_VIEW_EDGE: float = 512.0
const MINIMAP_NATIVE_MAX_PIXELS: int = 8 * 1024 * 1024
const EXCLUDED_NAME_TAGS: Array[String] = ["[테스트]"]
## Decoded pictures by key, least recently used first. A single entry made
## every return to Aden decode W_aden.png (3200x1974, 25 MB) again after any
## other Land (PC 155 ms per arrival; phone 523.1316 land.minimap 282 ms).
## Recently used pictures are kept up to MINIMAP_CACHE_BYTES; the picture in
## use is always kept, whatever its size.
static var _cache: Dictionary = {}
const MINIMAP_CACHE_BYTES: int = 32 * 1024 * 1024

static func _integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value))

## The Land's UIMapWorld row that carries a picture (lowest ID), or {}.
static func world_row(land_id: int) -> Dictionary:
	if land_id < 0 or DEF.row_count("UIMapWorld") <= 0: return {}
	var best: Dictionary = {}
	for row: Dictionary in DEF.related("UIMapWorld", "LandID", land_id):
		var name: String = str(row.get("Name", ""))
		var tagged: bool = false
		for tag: String in EXCLUDED_NAME_TAGS: tagged = tagged or name.contains(tag)
		if tagged or not _integer(row.get("MapImageInfoID")) or int(row.MapImageInfoID) <= 0: continue
		var info: Dictionary = DEF.row("UIMapImageInfo", int(row.MapImageInfoID))
		if info.is_empty() or not _integer(info.get("ImageID")) or int(info.ImageID) <= 0 or float(info.get("Ratio", 0.0)) <= 0.0: continue
		if best.is_empty() or int(row.ID) < int(best.ID): best = row
	return best

## Original Korean name of the Land (UIMapWorld.DescID -> DescData_Korean), or "".
static func korean_name(land_id: int) -> String:
	if land_id < 0 or DEF.row_count("UIMapWorld") <= 0: return ""
	var rows: Array[Dictionary] = DEF.related("UIMapWorld", "LandID", land_id)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.ID) < int(b.ID))
	for row: Dictionary in rows:
		if not _integer(row.get("DescID")) or int(row.DescID) <= 0: continue
		var text: String = str(DEF.row("DescData_Korean", int(row.DescID)).get("Description", "")).strip_edges()
		var tagged: bool = false
		for tag: String in EXCLUDED_NAME_TAGS: tagged = tagged or text.contains(tag) or str(row.get("Name", "")).contains(tag)
		if not text.is_empty() and not tagged: return text
	return ""

## World rectangle covered by an image of `size` pixels for this field.
static func world_rect(coordinates: Object, info: Dictionary, size: Vector2) -> Rect2:
	if coordinates == null or not coordinates.get("valid") or size.x <= 0 or size.y <= 0: return Rect2()
	for key: String in ["Ratio", "BaseLocX", "BaseLocY", "BasePixelX", "BasePixelY"]:
		if not (info.get(key) is int or info.get(key) is float): return Rect2()
	var ratio: float = float(info.Ratio)
	if ratio <= 0.0: return Rect2()
	var anchor: Vector2 = coordinates.components_to_world([float(info.BaseLocX) + 0.5, float(info.BaseLocY) + 0.5])
	if not anchor.is_finite(): return Rect2()
	return Rect2(anchor - Vector2(float(info.BasePixelX), float(info.BasePixelY)) * ratio, size * ratio)

## Original image pixel of a world point for a UIMapWorld row (same OWN
## registration as world_rect), or Vector2.INF.
static func image_pixel(coordinates: Object, world_id: int, point: Vector2) -> Vector2:
	var world: Dictionary = DEF.row("UIMapWorld", world_id) if DEF.row_count("UIMapWorld") > 0 else {}
	if world.is_empty() or not _integer(world.get("MapImageInfoID")): return Vector2.INF
	var info: Dictionary = DEF.row("UIMapImageInfo", int(world.MapImageInfoID))
	var rect: Rect2 = world_rect(coordinates, info, Vector2.ONE)
	if not rect.has_area() or not point.is_finite(): return Vector2.INF
	return (point - rect.position) / float(info.Ratio)

## A bounded HUD view can use native_image. Whole-map callers get a small
## display texture. Both are registered against the original image size.
static func minimap_image(field: Object, local_world_size: Vector2 = Vector2.ZERO) -> Dictionary:
	if field == null or not bool(field.get_meta("current523_source_field", false)) or not field.get("data") is Dictionary:
		return {"ok": false, "reason": "current523_source_field_required"}
	var land_id: int = int(field.data.get("source_land_id", -1))
	var world: Dictionary = world_row(land_id)
	if world.is_empty(): return {"ok": false, "reason": "original_map_picture_not_declared", "land_id": land_id}
	var info: Dictionary = DEF.row("UIMapImageInfo", int(world.MapImageInfoID))
	var assets: Array[Dictionary] = DEF.related("AssetView", "AssetId", int(info.ImageID)) if DEF.row_count("AssetView") > 0 else ([] as Array[Dictionary])
	var asset: Dictionary = assets[0] if assets.size() == 1 else {}
	var type: Dictionary = DEF.row("AssetType", int(asset.get("AssetTypeId", -1))) if not asset.is_empty() else {}
	var path: String = str(type.get("Path", "")) + str(asset.get("FilePath", ""))
	if asset.is_empty() or type.is_empty(): return {"ok": false, "reason": "original_map_asset_row_missing", "image_id": int(info.ImageID)}
	var key: String = "%d:%d:%s" % [int(world.ID), int(info.ID), path]
	var pack: RefCounted = IMAGES.active()
	var picture: Dictionary = _cache.get(key, {})
	if picture.get("pack") != pack:
		picture = {}
	elif _cache.has(key):
		# Most recently used last.
		_cache.erase(key)
		_cache[key] = picture
	var source_size: Vector2i = picture.get("source_size", Vector2i.ZERO)
	var bounded_local_view: bool = local_world_size.x > 0 and local_world_size.y > 0 \
		and maxf(local_world_size.x, local_world_size.y) / float(info.Ratio) <= MINIMAP_NATIVE_VIEW_EDGE
	var use_native: bool = bounded_local_view and (source_size == Vector2i.ZERO or _can_keep_native_minimap(source_size))
	var wanted: String = "native_image" if use_native else "texture"
	if not is_instance_valid(picture.get(wanted)):
		var image: Image = picture.get("native_image")
		if image == null:
			var decoded: Dictionary = _decode_original(int(info.ImageID), int(asset.AssetTypeId), path)
			if not decoded.get("ok", false):
				return {"ok": false, "reason": "original_map_picture_unavailable:" + str(decoded.get("reason", "")), "path": path}
			image = decoded.image
		source_size = image.get_size()
		use_native = bounded_local_view and _can_keep_native_minimap(source_size)
		if use_native:
			picture.native_image = image
		else:
			var longest: int = maxi(source_size.x, source_size.y)
			if longest > MINIMAP_MAX_EDGE:
				if picture.has("native_image"): image = image.duplicate()
				var scale: float = float(MINIMAP_MAX_EDGE) / longest
				image.resize(maxi(1, roundi(source_size.x * scale)), maxi(1, roundi(source_size.y * scale)), Image.INTERPOLATE_BILINEAR)
			picture.texture = ImageTexture.create_from_image(image)
		picture.source_size = source_size
		picture.pack = pack
		_cache.erase(key)
		_cache[key] = picture
		_trim_cache(key, pack)
	var rect: Rect2 = world_rect(field.get("coordinates"), info, Vector2(source_size))
	if not rect.has_area(): return {"ok": false, "reason": "original_map_registration_invalid"}
	return {"ok": true, "texture": null if use_native else picture.texture,
		"native_image": picture.native_image if use_native else null, "world_rect": rect, "world_id": int(world.ID),
		"image_info_id": int(info.ID), "path": path, "source_size": Vector2(source_size), "coordinate_policy": POLICY,
		"native_image_info_formula_confirmed": false}

static func _picture_bytes(picture: Dictionary) -> int:
	var total: int = 0
	var image: Variant = picture.get("native_image")
	if image is Image: total += (image as Image).get_data_size()
	var texture: Variant = picture.get("texture")
	if texture is Texture2D: total += (texture as Texture2D).get_width() * (texture as Texture2D).get_height() * 4
	return total

## Drops other packs' pictures, then the least recently used ones until the
## kept pictures fit MINIMAP_CACHE_BYTES (`keep` itself always stays).
static func _trim_cache(keep: String, pack: Variant) -> void:
	var total: int = 0
	for key: String in _cache.keys():
		if _cache[key].get("pack") != pack: _cache.erase(key)
		else: total += _picture_bytes(_cache[key])
	for key: String in _cache.keys():
		if total <= MINIMAP_CACHE_BYTES: break
		if key == keep: continue
		total -= _picture_bytes(_cache[key])
		_cache.erase(key)

static func _can_keep_native_minimap(size: Vector2i) -> bool:
	return maxi(size.x, size.y) > MINIMAP_MAX_EDGE and size.x * size.y <= MINIMAP_NATIVE_MAX_PIXELS

## Verified original bytes of one map asset decoded for the minimap copy only.
## The pack's own checks (typed AssetView row, verified status, declared path,
## member size/SHA) run first; the full-size picture is not admitted to the
## shared icon texture cache (it would take most of its 32 MB budget).
static func _decode_original(asset_id: int, asset_type: int, path: String) -> Dictionary:
	var original: Dictionary = _original_member(asset_id, asset_type, path)
	return _decode(IMAGES.active(), original.member) if original.get("ok", false) else original

static func _original_member(asset_id: int, asset_type: int, path: String) -> Dictionary:
	var pack: Variant = IMAGES.active()
	if not pack is RefCounted: return {"ok": false, "reason": "source523_image_pack_not_selected"}
	for method: String in ["_has_asset", "_asset", "_has_member", "_member", "_bytes"]:
		if not pack.has_method(method): return {"ok": false, "reason": "image_pack_reader_api_missing"}
	if not pack.call("_has_asset", asset_id): return {"ok": false, "reason": "missing_asset_key"}
	var row: Dictionary = pack.call("_asset", asset_id)
	if int(row.get("asset_type_id", -1)) != asset_type or str(row.get("path", "")) != path or str(row.get("status", "")) != "verified_original":
		return {"ok": false, "reason": "asset_not_verified_original"}
	var dummies: Variant = pack.get("_dummy_assets")
	if dummies is Dictionary and dummies.has(asset_id): return {"ok": false, "reason": "source_dummy_excluded"}
	if not pack.call("_has_member", path): return {"ok": false, "reason": "missing_current_member"}
	return {"ok": true, "member": pack.call("_member", path)}

## Reads, verifies and decodes one member. A worker may run it: the pack's
## _bytes only opens the file under its fixed root and hashes it.
static func _decode(pack: RefCounted, member: Dictionary) -> Dictionary:
	var checked: Dictionary = pack.call("_bytes", {"path": member.get("file", ""), "bytes": member.get("plain_bytes", -1), "sha256": member.get("sha256", "")})
	if not checked.get("ok", false): return {"ok": false, "reason": str(checked.get("status", "original_bytes_unverified"))}
	var bytes: PackedByteArray = checked.bytes
	var image := Image.new()
	var error: Error = ERR_FILE_UNRECOGNIZED
	match str(member.get("format", "")):
		"PNG": error = image.load_png_from_buffer(bytes)
		"JPEG": error = image.load_jpg_from_buffer(bytes)
		"BMP": error = image.load_bmp_from_buffer(bytes)
	if error != OK or image.is_empty() or image.get_width() != int(member.get("width", -1)) or image.get_height() != int(member.get("height", -1)):
		return {"ok": false, "reason": "original_image_decode_failed"}
	return {"ok": true, "image": image, "member": member}

## The original map window's picture (UIMapWorld image) for phones: the
## verified original bytes are decoded once, shrunk so the longest side is at
## most WINDOW_MAX_EDGE, premultiplied the same way as the Cocos upload
## (cocos_premultiply_pixels) and returned as one ImageTexture whose size
## override keeps the original pixel size. The window therefore lays out,
## scrolls and registers clicks in original pixels exactly as before, but holds
## about 10 MB instead of a 25 MB original plus a 25 MB premultiplied copy, and
## nothing stays in the shared icon/PMA caches after the window closes.
const WINDOW_MAX_EDGE: int = 2048
const PMA_PIXELS = preload("res://scripts/ui/original_ui/cocos_premultiply_pixels.gd")

static func window_texture(asset_id: int, asset_type: int, path: String) -> Dictionary:
	var decoded: Dictionary = _window_ready if _window_ready.get("key") == _window_key(asset_id, asset_type, path) else {}
	_window_ready = {}
	if decoded.is_empty():
		decoded = _decode_original(asset_id, asset_type, path)
		if not decoded.get("ok", false): return decoded
		_window_pixels(decoded)
	if not decoded.get("ok", false): return decoded
	var original_size: Vector2i = decoded.original_size
	var texture := ImageTexture.create_from_image(decoded.image)
	if Vector2i(texture.get_width(), texture.get_height()) != original_size: texture.set_size_override(original_size)
	texture.set_meta("cocos_premultiplied", true)
	texture.set_meta("source523_display_copy", {"original_size": original_size, "stored_size": decoded.image.get_size(), "policy": "TWILIGHT_MAP_WINDOW_SHRUNK_COPY_V1"})
	var pack: Variant = IMAGES.active()
	var provenance: Dictionary = (pack.call("_asset", asset_id) as Dictionary).duplicate(true)
	provenance.merge({"asset_id": asset_id, "source_version": 523, "manifest_sha256": str(pack.get("_manifest_sha")), "member": decoded.member.duplicate(true)}, true)
	return {"ok": true, "status": "verified_original_texture", "status_type": "verified_original_texture", "texture": texture,
		"provenance": provenance, "original_bytes_unchanged": true, "actual_game_consumption_observed": false,
		"display_copy": {"original_size": original_size, "stored_size": decoded.image.get_size()}}

## Replaces a decoded original by the window's shrunk, premultiplied pixels.
static func _window_pixels(decoded: Dictionary) -> void:
	var image: Image = decoded.image
	var size: Vector2i = image.get_size()
	var longest: int = maxi(size.x, size.y)
	if image.get_format() != Image.FORMAT_RGBA8: image.convert(Image.FORMAT_RGBA8)
	if longest > WINDOW_MAX_EDGE:
		var scale: float = float(WINDOW_MAX_EDGE) / float(longest)
		image.resize(maxi(1, roundi(size.x * scale)), maxi(1, roundi(size.y * scale)), Image.INTERPOLATE_BILINEAR)
	decoded.original_size = size
	decoded.image = PMA_PIXELS.convert(image)

## The next window_texture() of a World's picture, prepared by a worker while
## the window is already on screen (one picture: about 240 ms on the PC). Only
## one picture is prepared or kept at a time and release_window() drops it.
static var _window_ready: Dictionary = {}
static var _window_job: Dictionary = {}

static func _window_key(asset_id: int, asset_type: int, path: String) -> String:
	return "%d:%d:%s" % [asset_id, asset_type, path]

## True: `done` is called on the main thread when window_texture() can give the
## picture at once. False: nothing to wait for (it is ready, or the picture
## cannot be read, which window_texture() then reports).
static func prepare_window(world_id: int, done: Callable) -> bool:
	var world: Dictionary = DEF.row("UIMapWorld", world_id) if DEF.row_count("UIMapWorld") > 0 else {}
	var info: Dictionary = DEF.row("UIMapImageInfo", int(world.get("MapImageInfoID", 0))) if not world.is_empty() else {}
	var assets: Array = DEF.related("AssetView", "AssetId", int(info.get("ImageID", 0))) if not info.is_empty() else []
	var type: Dictionary = DEF.row("AssetType", int(assets[0].get("AssetTypeId", -1))) if assets.size() == 1 else {}
	if type.is_empty(): return false
	var asset_id: int = int(info.ImageID)
	var path: String = str(type.get("Path", "")) + str(assets[0].get("FilePath", ""))
	var key: String = _window_key(asset_id, int(type.ID), path)
	if _window_ready.get("key") == key: return false
	if _window_job.get("key") == key:
		_window_job.done = done
		return true
	var original: Dictionary = _original_member(asset_id, int(type.ID), path)
	if not original.get("ok", false): return false
	release_window()
	var job: Dictionary = {"key": key, "done": done, "pack": IMAGES.active(), "member": original.member, "result": {}}
	# The minimap may hold this very picture verified and decoded already.
	var minimap: Dictionary = _cache.get("%d:%d:%s" % [world_id, int(info.ID), path], {})
	if minimap.get("pack") == job.pack and minimap.get("native_image") is Image: job.held = minimap.native_image
	_window_job = job
	job.task = WorkerThreadPool.add_task(_window_work.bind(job), false, "Original map window picture")
	return true

static func _window_work(job: Dictionary) -> void:
	var decoded: Dictionary
	if job.has("held"):
		var copy := Image.new()
		copy.copy_from(job.held)
		decoded = {"ok": true, "image": copy, "member": job.member}
	else: decoded = _decode(job.pack, job.member)
	if decoded.get("ok", false): _window_pixels(decoded)
	job.result = decoded
	_window_finished.bind(job).call_deferred()

static func _window_finished(job: Dictionary) -> void:
	WorkerThreadPool.wait_for_task_completion(job.task)
	if not is_same(_window_job, job): return
	_window_job = {}
	_window_ready = (job.result as Dictionary).merged({"key": job.key}, true)
	if (job.done as Callable).is_valid(): (job.done as Callable).call()

## The window closed: nothing of its picture stays (a running decode ends alone).
static func release_window() -> void:
	_window_ready = {}
	_window_job = {}

static func window_pending() -> bool:
	return not _window_job.is_empty()

## Original UIMapArea zones of the Land (village/dungeon/field/spot names from
## DescData_Korean over their Territories rectangle), smallest first.
static var _areas: Dictionary = {}

static func areas(land_id: int) -> Array:
	if _areas.has(land_id): return _areas[land_id]
	var result: Array = []
	var world: Dictionary = world_row(land_id)
	if not world.is_empty() and DEF.row_count("UIMapArea") > 0:
		for row: Dictionary in DEF.related("UIMapArea", "WorldID", int(world.ID)):
			if row.get("IsHide") == true or not _integer(row.get("TerritoryID")) or not _integer(row.get("DescID")): continue
			var territory: Dictionary = DEF.row("Territories", int(row.TerritoryID))
			if territory.is_empty() or int(territory.get("LandID", -1)) != land_id: continue
			var text: String = str(DEF.row("DescData_Korean", int(row.DescID)).get("Description", "")).strip_edges()
			if text.is_empty(): continue
			var box := Rect2i(int(territory.StartX), int(territory.StartY), int(territory.EndX) - int(territory.StartX) + 1, int(territory.EndY) - int(territory.StartY) + 1)
			if box.size.x < 1 or box.size.y < 1: continue
			result.append({"rect": box, "name": text, "area_id": int(row.ID), "type_id": int(row.get("TypeID", 0))})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.rect.get_area() < b.rect.get_area())
	_areas[land_id] = result
	return result

## Smallest original zone {rect, name, area_id, type_id} at a source cell, or {}.
static func area_at(land_id: int, cell: Vector2i) -> Dictionary:
	for area: Dictionary in areas(land_id):
		if (area.rect as Rect2i).has_point(cell): return area
	return {}

static func clear_cache() -> void:
	release_window()
	_cache.clear()
	_areas.clear()
