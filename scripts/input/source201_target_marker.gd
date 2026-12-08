extends RefCounted
## Original Lineage target markers from the user's source201 sprite packs:
## sprite 11279 "target white" and 11280 "target red" (display names of the
## source201 effect catalog, data/skills/source_effects/catalog.json).
## Only the two exact pinned SPR blobs are read (blob SHA-256 + size), from an
## installed pack directory; nothing is copied into this public repository and
## no art is generated. Without the pack the caller keeps its own fallback.
## Pixels are RGB on black: the caller draws them with additive blend.
## TWILIGHT 근사: red marks a selected monster, white a selected NPC/character
## (by the sprite names); the client's exact choice rule is not in the tables.
const DECODER = preload("res://scripts/skills/source_spr_decoder.gd")
const USER_DIR := "user://source201"
const MARKERS := {
	"white": {"sprite_id": 11279, "archive": "source201_next_sprites_011.zip",
		"blob": "sprites/549c29911a03123b33190702ce571c37ecfd31c9ed26c79fe8d70edc3f97ab7a.spr",
		"sha256": "549c29911a03123b33190702ce571c37ecfd31c9ed26c79fe8d70edc3f97ab7a", "size": 2327},
	"red": {"sprite_id": 11280, "archive": "source201_next_sprites_016.zip",
		"blob": "sprites/81e42ecd84c62c70cc840e0b233da2f70006f76f299b2c0c3ec31d15f698fc1d.spr",
		"sha256": "81e42ecd84c62c70cc840e0b233da2f70006f76f299b2c0c3ec31d15f698fc1d", "size": 2263},
}
## Lit pixels are the marker; the black remainder of the canvas is cropped.
const LIT_THRESHOLD := 0.04
static var _cache: Dictionary = {}

## Directories searched for the source201 ZIPs: TWILIGHT_SOURCE201_DIR, then
## user://source201.
static func roots() -> PackedStringArray:
	var result := PackedStringArray()
	var env: String = OS.get_environment("TWILIGHT_SOURCE201_DIR")
	if not env.is_empty(): result.append(env)
	result.append(ProjectSettings.globalize_path(USER_DIR))
	return result

static func reset() -> void:
	_cache.clear()

## {"ok", "texture", "region", "sprite_id"} or {"ok": false, "code"}.
static func marker(kind: String) -> Dictionary:
	if _cache.has(kind): return _cache[kind]
	var result: Dictionary = _load(kind)
	_cache[kind] = result
	return result

static func _load(kind: String) -> Dictionary:
	if not MARKERS.has(kind): return {"ok": false, "code": "source201_marker_unknown"}
	var spec: Dictionary = MARKERS[kind]
	var data := PackedByteArray()
	for root: String in roots():
		var path: String = root.path_join(str(spec.archive))
		if not FileAccess.file_exists(path): continue
		var reader := ZIPReader.new()
		if reader.open(path) != OK: continue
		if reader.file_exists(str(spec.blob)): data = reader.read_file(str(spec.blob))
		reader.close()
		if not data.is_empty(): break
	if data.is_empty(): return {"ok": false, "code": "source201_pack_not_installed"}
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(data)
	if data.size() != int(spec.size) or hashing.finish().hex_encode() != str(spec.sha256):
		return {"ok": false, "code": "source201_marker_identity_mismatch"}
	var decoded: Dictionary = DECODER.decode(data, 0)
	if decoded.is_empty() or not decoded.get("image") is Image: return {"ok": false, "code": "source201_marker_decode_failed"}
	var image: Image = decoded.image
	var low := Vector2i(image.get_width(), image.get_height())
	var high := Vector2i(-1, -1)
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			var color: Color = image.get_pixel(x, y)
			if color.a > 0.0 and color.r + color.g + color.b > LIT_THRESHOLD * 3.0:
				low = Vector2i(mini(low.x, x), mini(low.y, y))
				high = Vector2i(maxi(high.x, x), maxi(high.y, y))
	if high.x < 0: return {"ok": false, "code": "source201_marker_empty"}
	var lit := Rect2(Vector2(low), Vector2(high - low + Vector2i.ONE))
	return {"ok": true, "texture": ImageTexture.create_from_image(image), "region": lit, "sprite_id": int(spec.sprite_id)}
