extends SceneTree
## Device report 2026-12-06 (신념의 탑 1층): opaque white/pink and blood-red
## patches, no device log. Tapping the coordinate readout toggles an on-screen
## TI2 block inspector: labels tile/frame/flag/rule of the baked blocks near
## the player (red = uninterpreted bits 8/128), and CURRENT523_TI2_DISPLAY then
## logs every baked ref. Off it adds no node and no per-frame work.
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

func _initialize() -> void:
	DECODER.clear_display_flags()
	RENDERER.tile_inspector_requested = false
	var decoder := DECODER.new()
	# Tile 7101 (span blocks): frame 0 plain 0x02, 1 brightness 0x12, 2 unknown 0x82, 3 unknown 0x0A.
	var flagged: Dictionary = _fixture(7101, PackedByteArray([0x02, 0x12, 0x82, 0x0A]))
	var plain: Dictionary = _fixture(7102, PackedByteArray([0x02, 0x02]))
	decoder.decode_raw_rgba(flagged.raw, flagged.row, true)
	decoder.decode_raw_rgba(plain.raw, plain.row, true)
	check(DECODER.block_flags(7101) == PackedByteArray([0x02, 0x12, 0x82, 0x0A]), "flagged tile flags readable")
	check(DECODER.block_flags(7102) == PackedByteArray([0x02, 0x02]), "plain tile flags kept for the inspector")
	check(DECODER.display_flags_for(7102).is_empty() and DECODER.display_flags_known(7102), "existing plain-tile diagnostics unchanged")
	check(DECODER.block_flags(7199).is_empty(), "undecoded tile has no flags")

	var renderer: Node = RENDERER.new()
	# Off: no overlay node, nothing logged through the inspector path.
	check(not renderer.call("tile_inspector_enabled") and renderer.get_child_count() == 0, "inspector off by default, no node")
	var floor_lane := PackedInt64Array([100, 100, (7102 << 8) | 0, 124, 100, (7101 << 8) | 1, 2000, 2000, (7102 << 8) | 1])
	var object_lane := PackedInt64Array([100, 124, (7101 << 8) | 2, 124, 124, (7102 << 8) | 1, 148, 124, (7199 << 8) | 0, 100, 148, (7101 << 8) | 3])
	var commands: Dictionary = {-2: floor_lane, 5: object_lane}
	renderer.get("_blocks")[Vector2i(0, 0)] = {"commands": commands}
	renderer.call("_log_display_alpha_tiles", commands, [7101, 7102, 7199])
	check((renderer.get("inspector_log") as Array).is_empty(), "inspector log stays empty while off")
	var default_lines: int = (renderer.get("display_alpha_log") as Array).size()
	check(default_lines == 3, "default diagnostics still log flagged refs only: " + str(renderer.get("display_alpha_log")))

	var entries: Array = renderer.call("inspector_entries", Vector2(124, 124))
	var by_key: Dictionary = {}
	for entry: Dictionary in entries: by_key["%d:%d/%d" % [int(entry.layer), int(entry.tile), int(entry.frame)]] = entry
	check(entries.size() == 6, "far record excluded, 6 near records: " + str(by_key.keys()))
	check(by_key.has("-2:7102/0") and str(by_key["-2:7102/0"].text).is_empty(), "plain floor block outlined without a label")
	check(by_key.has("-2:7101/1") and by_key["-2:7101/1"].text == "7101/1\n12 bri" and by_key["-2:7101/1"].color == Color(1.0, 0.9, 0.2), "alpha-rule floor block labelled yellow")
	check(by_key.has("5:7101/2") and by_key["5:7101/2"].text == "7101/2\n82 op" and by_key["5:7101/2"].color == Color(1.0, 0.2, 0.2), "bit-128 block labelled red")
	check(by_key.has("5:7101/3") and by_key["5:7101/3"].text == "7101/3\n0A op" and by_key["5:7101/3"].color == Color(1.0, 0.2, 0.2), "bit-8 block labelled red")
	check(by_key.has("5:7102/1") and by_key["5:7102/1"].text == "7102/1\n02 op" and by_key["5:7102/1"].color == Color(0.35, 0.9, 1.0), "plain object block labelled cyan")
	check(by_key.has("5:7199/0") and by_key["5:7199/0"].text == "7199/0\n?? ?", "unknown flags marked ??")

	# On: overlay node, every baked ref logged once with inspector=1.
	check(renderer.call("toggle_tile_inspector") == true and RENDERER.tile_inspector_requested, "toggle turns it on and remembers the choice")
	check(renderer.call("tile_inspector_enabled") and renderer.get_node_or_null("Current523TileInspector") != null, "overlay node created")
	var lines: Array = renderer.get("inspector_log")
	check(lines.size() == 7, "all 7 refs logged on enable: " + str(lines.size()))
	check(lines.has("CURRENT523_TI2_DISPLAY tile=7102 frame=0 flag=0x02 rule=opaque unknown_bits=0x00 layer=-2 world=100,100 inspector=1"), "plain floor ref logged")
	check(lines.has("CURRENT523_TI2_DISPLAY tile=7101 frame=2 flag=0x82 rule=opaque unknown_bits=0x80 layer=5 world=100,124 inspector=1"), "unknown-bit ref logged")
	check(lines.has("CURRENT523_TI2_DISPLAY tile=7199 frame=0 flag=unknown rule=unknown unknown_bits=0x00 layer=5 world=148,124 inspector=1"), "unrecorded ref logged")
	renderer.call("_log_display_alpha_tiles", commands, [7101, 7102, 7199])
	check((renderer.get("inspector_log") as Array).size() == 7 and (renderer.get("display_alpha_log") as Array).size() == default_lines, "bake logging goes through the inspector once per ref")
	check(renderer.call("toggle_tile_inspector") == false and not RENDERER.tile_inspector_requested and not renderer.call("tile_inspector_enabled"), "toggle turns it off")
	renderer.free()
	RENDERER.tile_inspector_requested = false
	DECODER.clear_display_flags()
	print("CURRENT523_TI2_INSPECTOR_RESULT " + JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
