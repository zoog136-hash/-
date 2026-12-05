extends RefCounted
## Optional, verified render input for the measured Hadin landing.
## The original S32 and TI2 readers still own terrain coverage and fallback.
const BYTES := preload("res://scripts/io/verified_source_bytes.gd")
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
const SECTION := "map_arrival"
const FOLDER := "tiles/arrival523"
const MEMBER := "pages.bin"
const PACKAGE := "twilight523-addon-map-arrival.zip"
const PACKAGE_BYTES: int = 656991
const PACKAGE_SHA256 := "3fae2b0364a1b4a960cc3879f55f4695cb8bbabdca492c65974edb2d6b635a2f"
const PAYLOAD_BYTES: int = 656007
const PAYLOAD_SHA256 := "d3d8c30f0f52a845d06b0f46dad6e637965dd26ff80f0f45d4d781a78a3ab71e"
const HEADER_SHA256 := "7847d6040c31ba6b9ecc3948959b28c774c85551f57deeec44bbd9cf00591ea5"
const MAP_SHA256 := "36775dcc2e4d22a771f226512148eda1ef7e5935127ed84c3f013f3e5ad7bad3"
const TILES_SHA256 := "f81e3227d72861ee899d2baf97c3295c7b717e0a8802ba1746a4a5300cbab357"
const HADIN_LAND: int = 4
const HADIN_CELL := Vector2i(33381, 32354)
const IDENTIFIER := "current523-arrival-page-eval-v1"
const PRODUCERS := ["res://scripts/maps/current523_ti2_decoder.gd", "res://scripts/maps/current523_tile_pack.gd"]
# Editor-source and pinned Godot 4.7.2 export forms of the tested decoders.
const PRODUCER_KEYS := [
	"5015af2f6b5beadaef76aa561bab1065f0bde0b1b7618ee7ece7380f6b57c944",
	"e355fbfd42ce108f322958379e0a96b9c863efb08eef8ddb1c5e1d40d2ff7afe",
]
const MAGIC: int = 0x31415754 # TWA1, little endian.
const SIZE: int = 384
const FRAME: int = 24
const SLOTS: int = 256
const PAGE_BYTES: int = SIZE * SIZE * 4
const COMPRESSED_LIMIT: int = PAGE_BYTES + 4096

static func matches_sources(map_sha: String, tile_sha: String) -> bool:
	return map_sha == MAP_SHA256 and tile_sha == TILES_SHA256

static func selection_valid(entry: Dictionary) -> bool:
	return entry.get("root") == FOLDER and entry.get("manifest") == FOLDER.path_join(MEMBER) \
		and entry.get("manifest_sha256") == PAYLOAD_SHA256

static func open_hadin(tile_root: String, map_sha: String, tile_sha: String, land_id: int, cell: Vector2i) -> Dictionary:
	if land_id != HADIN_LAND or cell != HADIN_CELL or not matches_sources(map_sha, tile_sha): return {}
	var path: String = tile_root.path_join("arrival523").path_join(MEMBER)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != PAYLOAD_BYTES or file.get_32() != MAGIC: return {}
	if BAKE.code_key(PRODUCERS) not in PRODUCER_KEYS: return {}
	var size: int = file.get_32()
	if size < 2 or size > 8192: return {}
	var header: PackedByteArray = file.get_buffer(size)
	if header.size() != size or BYTES.sha256(header) != HEADER_SHA256: return {}
	var decoded: Variant = JSON.parse_string(header.get_string_from_utf8())
	if not decoded is Dictionary or decoded.get("schema") != "twilight-current523-prepared-arrival-v1": return {}
	if not matches_sources(str(decoded.get("map_sha256", "")), str(decoded.get("tile_sha256", ""))): return {}
	var batches: Variant = decoded.get("batches")
	if not batches is Dictionary: return {}
	return {"path":path, "base":file.get_position(), "batches":batches}

static func plan_key(refs: PackedInt64Array) -> String:
	return BYTES.sha256(var_to_bytes([IDENTIFIER, TILES_SHA256, refs]))

## The worker uses only its own inputs and a read-only description of the
## admitted artifact. The main thread retains and publishes textures.
static func prepare_batch(cooked: Dictionary, inputs: Array, resident: Dictionary) -> Dictionary:
	var references := PackedInt64Array()
	for input: Array in inputs:
		for reference: int in input[1]: references.append(reference)
	var key: String = plan_key(references)
	var row: Array = cooked.batches.get(key, [])
	if row.size() != 3: return {}
	var offset: int = int(cooked.base) + int(row[0])
	var size: int = int(row[1])
	var pages: int = (references.size() + SLOTS - 1) >> 8
	if size <= 4 or size > pages * (COMPRESSED_LIMIT + 4) + 4 or offset < int(cooked.base): return {}
	var needed: Dictionary = {}
	var count: int = 0
	for i: int in references.size():
		if resident.has(references[i] >> 8): continue
		needed[i >> 8] = true
		count += 1
	# A few scattered misses may use more prepared pages than a fresh pack.
	if count <= 0 or needed.size() > ((count + SLOTS - 1) >> 8): return {}
	var file := FileAccess.open(str(cooked.path), FileAccess.READ)
	if file == null or file.get_length() != PAYLOAD_BYTES or offset + size > file.get_length(): return {}
	file.seek(offset)
	var data: PackedByteArray = file.get_buffer(size)
	if data.size() != size or BYTES.sha256(data) != row[2]: return {}
	return decode_pages(data, references, resident, needed, pages)

static func decode_pages(bytes: PackedByteArray, refs: PackedInt64Array, resident: Dictionary, needed: Dictionary, pages: int) -> Dictionary:
	var reader := StreamPeerBuffer.new()
	reader.data_array = bytes
	if reader.get_available_bytes() < 4 or reader.get_u32() != pages: return {}
	var images: Array[Image] = []
	var page_slots: Dictionary = {}
	for page: int in pages:
		if reader.get_available_bytes() < 4: return {}
		var length: int = reader.get_u32()
		if length <= 0 or length > COMPRESSED_LIMIT or length > reader.get_available_bytes(): return {}
		if not needed.has(page):
			reader.seek(reader.get_position() + length)
			continue
		var compressed: Array = reader.get_data(length)
		if compressed[0] != OK: return {}
		var pixels: PackedByteArray = (compressed[1] as PackedByteArray).decompress(PAGE_BYTES, FileAccess.COMPRESSION_ZSTD)
		if pixels.size() != PAGE_BYTES: return {}
		page_slots[page] = images.size()
		images.append(Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, pixels))
	if reader.get_available_bytes() != 0: return {}
	var placements: Dictionary = {}
	for i: int in refs.size():
		if resident.has(refs[i] >> 8): continue
		placements[refs[i]] = Vector3i((i & 15) * FRAME, ((i & 255) >> 4) * FRAME, page_slots[i >> 8])
	return {"pages":images, "placements":placements, "prepared":true}
