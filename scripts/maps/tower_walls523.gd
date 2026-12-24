extends RefCounted
## The short walls and fences of 오만의 탑 and 신념의 탑 that s32_edge_walk.gd
## must not leave out as small obstacles (user decision 2026-12-24). A reviewed
## list made by tools/build_tower_walls523.py; read once, on the main thread,
## and used only for the exact chunk bytes it was made from.
const PROPS = preload("res://scripts/maps/aden_small_props523.gd")
const PATH := "res://data/maps/tower_walls523.json"
static var _chunks: Dictionary = {}
static var _read: bool = false

## One corner (y * 65 + x) of each piece of a listed wall in this chunk.
static func corners(member: String, sha256: String) -> PackedInt32Array:
	if not _read:
		_read = true
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if value is Dictionary and value.get("schema") == 1 and value.get("chunks") is Dictionary: _chunks = value.chunks
	return PROPS.decode(_chunks.get(member.trim_prefix("Map/").get_basename()), sha256)
