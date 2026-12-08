extends SceneTree
## Device report 2026-12-06 (신념의 탑 1층): opaque white/pink patches cut
## along tile diamond edges. The cause can only be confirmed against the
## private pack, so the map renderer logs every TI2 tile/frame it bakes whose
## decoded block flag selects a display-alpha rule (bits 4/16/32) or carries a
## bit the decoder does not interpret (8/128), with the first world position.
## This checks that the decoder records verified flags only, that the pixels
## are unchanged, and that the renderer log is exact, once per ref, bounded.
const DECODER = preload("res://scripts/maps/current523_ti2_decoder.gd")
const RENDERER = preload("res://scripts/maps/current523_aden_play_renderer.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _sha(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty(): context.update(bytes)
	return context.finish().hex_encode()

func _expand(word: int) -> int:
	var red: int = word >> 11
	var green: int = (word >> 5) & 63
	var blue: int = word & 31
	return ((red << 3) | (red >> 2)) | (((green << 2) | (green >> 4)) << 8) | (((blue << 3) | (blue >> 2)) << 16) | (255 << 24)

## A synthetic TI2 (not original evidence): every block is a spans block
## writing two pixels at its top-left, palette red/green/pale pink.
func _fixture(tile_id: int, flags: PackedByteArray) -> Dictionary:
	var palette_words: Array[int] = [0xF800, 0x07E0, 0xFE79]
	var header := PackedByteArray(); header.resize(4); header.encode_u32(0, flags.size() | 4096)
	var palette := PackedByteArray([palette_words.size()])
	var palette_u16 := PackedByteArray()
	for word: int in palette_words:
		var pair := PackedByteArray(); pair.resize(2); pair.encode_u16(0, word)
		palette_u16.append_array(pair)
	palette.append_array(palette_u16)
	var descriptors := PackedByteArray()
	var indices := PackedByteArray()
	var coverage := PackedInt32Array(); coverage.resize(384 * 384); coverage.fill(0)
	for frame: int in flags.size():
		descriptors.append_array(PackedByteArray([0, 0, 1, 2 << 5, 0]))
		var first: int = frame % 3
		var second: int = (frame + 2) % 3
		indices.append_array(PackedByteArray([first, second]))
		var at: int = (frame >> 4) * 24 * 384 + (frame % 16) * 24
		coverage[at] = _expand(palette_words[first])
		coverage[at + 1] = _expand(palette_words[second])
	var decoded := PackedByteArray()
	var sections: Dictionary = {}
	for pair: Array in [["header", header], ["palette", palette], ["flags", flags], ["descriptors", descriptors], ["indices", indices]]:
		sections[pair[0]] = {"offset": decoded.size(), "bytes": (pair[1] as PackedByteArray).size(), "sha256": _sha(pair[1])}
		decoded.append_array(pair[1])
	var row: Dictionary = {"tile_id": tile_id, "decoded_bytes": decoded.size(), "decoded_sha256": _sha(decoded),
		"raw_header_u32": flags.size() | 4096, "blocks": flags.size(), "raw_decoded_roundtrip": true, "atlas_size": [384, 384],
		"palette_colors": palette_words.size(), "stored_pixels": indices.size(), "palette_u16le_sha256": _sha(palette_u16),
		"atlas_rgba_sha256": _sha(coverage.to_byte_array()), "raw_sections": sections}
	return {"raw": decoded, "row": row}

func _alpha(rgba: PackedByteArray, frame: int, x: int) -> int:
	return rgba[(((frame >> 4) * 24) * 384 + (frame % 16) * 24 + x) * 4 + 3]

func _initialize() -> void:
	DECODER.clear_display_flags()
	var decoder := DECODER.new()
	# Tile 7001: frame 0 plain (2), 1 brightness (18), 2 darkness (34), 3 unknown bit 128 (130).
	var flagged: Dictionary = _fixture(7001, PackedByteArray([2, 18, 34, 130]))
	var plain: Dictionary = _fixture(7002, PackedByteArray([2, 2]))
	var bad: Dictionary = _fixture(7003, PackedByteArray([18]))
	(bad.row as Dictionary).atlas_rgba_sha256 = "0".repeat(64)
	var shown: PackedByteArray = decoder.decode_raw_rgba(flagged.raw, flagged.row, true)
	check(shown.size() == 384 * 384 * 4 and decoder.problem.is_empty(), "synthetic flagged TI2 decodes: " + decoder.problem)
	check(DECODER.display_flags_for(7001) == PackedByteArray([2, 18, 34, 130]), "verified flags of a display-alpha tile are recorded")
	# Pixels keep the existing display rule: red in a brightness block is opaque,
	# pale pink (31,51,25 -> 0xFE79) in a darkness block is nearly transparent.
	check(shown.size() == 384 * 384 * 4 and _alpha(shown, 0, 0) == 255 and _alpha(shown, 1, 0) == DECODER.display_alpha_of(0, 252, 0, 2), "brightness/plain pixels unchanged by the diagnostics")
	check(shown.size() == 384 * 384 * 4 and _alpha(shown, 2, 0) == DECODER.display_alpha_of(255, 207, 206, 3), "darkness pixel unchanged by the diagnostics")
	decoder.decode_raw_rgba(plain.raw, plain.row, true)
	check(DECODER.display_flags_for(7002).is_empty() and DECODER.display_flags_known(7002), "a plain tile is known and has no flags")
	var rejected: PackedByteArray = decoder.decode_raw_rgba(bad.raw, bad.row, true)
	check(rejected.is_empty() and DECODER.display_flags_for(7003).is_empty() and not DECODER.display_flags_known(7003), "a tile failing its coverage pin records nothing")
	var coverage_only: Dictionary = _fixture(7004, PackedByteArray([18]))
	decoder.decode_raw_rgba(coverage_only.raw, coverage_only.row, false)
	check(DECODER.display_flags_for(7004).is_empty(), "coverage-only decodes (tools) do not record")

	var renderer: Node = RENDERER.new()
	var lane := PackedInt64Array([
		100, 200, (7001 << 8) | 0,
		124, 200, (7001 << 8) | 1,
		148, 212, (7001 << 8) | 1,
		172, 224, (7001 << 8) | 3,
		196, 236, (7002 << 8) | 0,
		220, 248, (7001 << 8) | 9])
	var commands: Dictionary = {-1: PackedInt64Array([0, 0, (7002 << 8) | 1]), 3: lane}
	renderer.call("_log_display_alpha_tiles", commands, [7002, 7001])
	var lines: Array[String] = renderer.get("display_alpha_log")
	check(lines == ["CURRENT523_TI2_DISPLAY tile=7001 frame=1 flag=0x12 rule=brightness unknown_bits=0x00 layer=3 world=124,200",
		"CURRENT523_TI2_DISPLAY tile=7001 frame=3 flag=0x82 rule=opaque unknown_bits=0x80 layer=3 world=172,224"], "one exact line per flagged ref, first position: " + str(lines))
	renderer.call("_log_display_alpha_tiles", commands, [7002, 7001])
	check((renderer.get("display_alpha_log") as Array).size() == 2, "a tile is reported once per renderer")
	renderer.free()
	DECODER.clear_display_flags()
	print("CURRENT523_TI2_DISPLAY_DIAG_RESULT " + JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
