extends RefCounted
## The frame rows of the original UI atlases, kept as whole numbers.
##
## A frame is {"rect":[4], "source_rect":[4], "source_size":[2], "rotated":bool}.
## The HUD pack has 6,174 of them, each four small Dictionaries and Arrays, read
## only when a picture is cut. Here an atlas keeps "frames" {name: row number}
## and "frame_rows", 11 whole numbers per frame; row() gives the frame back
## with the same keys, order and number types. Names are still asked with
## frames.has(name).
const KEYS: Array = ["rect", "source_rect", "source_size", "rotated"]
const SIZES: Array[int] = [4, 4, 2]
const WIDTH: int = 11

## The same atlases with packed frames. The given ones are left as they are; an
## atlas already packed, or with any frame of another shape, is used unchanged.
static func pack(atlases: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for plist: Variant in atlases: result[plist] = _packed(atlases[plist])
	return result

## The frame `name` of an atlas, packed or not; {} when it has none.
static func row(atlas: Dictionary, name: String) -> Dictionary:
	var value: Variant = atlas.get("frames", {}).get(name)
	if value is Dictionary: return value
	if not value is int or not atlas.get("frame_rows") is PackedInt32Array: return {}
	var rows: PackedInt32Array = atlas.frame_rows
	var at: int = value * WIDTH
	return {
		"rect": [float(rows[at]), float(rows[at + 1]), float(rows[at + 2]), float(rows[at + 3])],
		"source_rect": [float(rows[at + 4]), float(rows[at + 5]), float(rows[at + 6]), float(rows[at + 7])],
		"source_size": [float(rows[at + 8]), float(rows[at + 9])],
		"rotated": rows[at + 10] != 0,
	}

static func _packed(atlas: Variant) -> Variant:
	if not atlas is Dictionary or atlas.has("frame_rows") or not atlas.get("frames") is Dictionary: return atlas
	var frames: Dictionary = {}
	var rows := PackedInt32Array()
	rows.resize((atlas.frames as Dictionary).size() * WIDTH)
	var at: int = 0
	for name: Variant in atlas.frames:
		var frame: Variant = atlas.frames[name]
		if not name is String or not frame is Dictionary or frame.keys() != KEYS or not frame.rotated is bool: return atlas
		frames[name] = frames.size()
		for index: int in SIZES.size():
			var values: Variant = frame[KEYS[index]]
			if not values is Array or values.size() != SIZES[index]: return atlas
			for number: Variant in values:
				# JSON numbers are floats. Only a whole one that fits comes back equal.
				if not number is float or absf(number) > 1048576.0 or number != floorf(number): return atlas
				rows[at] = int(number)
				at += 1
		rows[at] = int(frame.rotated)
		at += 1
	var result: Dictionary = {}
	for key: Variant in atlas: result[key] = frames if key == "frames" else atlas[key]
	result["frame_rows"] = rows
	return result
