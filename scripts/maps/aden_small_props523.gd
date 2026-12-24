extends RefCounted
## The props of Aden that s32_edge_walk.gd leaves out although they have more
## than MAX_GROUP_EDGES edges (user decision "맵에 작은 장애물들은 충돌 무시하자").
## A reviewed list made by tools/build_aden_small_props523.py; read once, on the
## main thread, and used only for the exact chunk bytes it was made from.
const PATH := "res://data/maps/aden_small_props523.json"
const ASSET := "Map/Aden/"
static var _chunks: Dictionary = {}
static var _read: bool = false

## One corner (y * 65 + x) of each piece of a listed prop in this chunk.
static func corners(member: String, sha256: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	if not member.begins_with(ASSET): return out
	if not _read:
		_read = true
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if value is Dictionary and value.get("schema") == 1 and value.get("asset") == ASSET and value.get("chunks") is Dictionary: _chunks = value.chunks
	return decode(_chunks.get(member.get_file().get_basename()), sha256)

## The corners of one chunk row [start of its SHA-256, base64 of 16 bit values].
static func decode(row: Variant, sha256: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	if not row is Array or row.size() != 2 or sha256.is_empty() or not sha256.begins_with(str(row[0])): return out
	var bytes: PackedByteArray = Marshalls.base64_to_raw(str(row[1]))
	for i: int in bytes.size() / 2: out.append(bytes.decode_u16(i * 2))
	return out
