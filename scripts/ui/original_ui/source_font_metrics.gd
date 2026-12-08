extends RefCounted
## Cocos2d-x 3.x TTF label metrics for an original FontFile.
##
## The 523 client draws ui::Text through FontFreeType + FontAtlas: the font is
## sized with FT_Set_Char_Size(size*64, 72 dpi) and every number the layout
## uses is an integer pixel value taken with `>> 6`:
##   line height  = size->metrics.height     (FT_PIX_ROUND of hhea a-d+gap)
##   ascender     = size->metrics.ascender   (FT_PIX_CEIL)
##   glyph advance= glyph->metrics.horiAdvance (hinted, whole pixels)
## Godot's FontFile reports ascent+descent as the line height and unhinted
## fractional advances, so its strings are wider (font_B 14px "가" 12.59 vs
## 13 / 4.2 vs 4 for a space) and its lines one pixel taller at most sizes.
## Checked against the 523 UI pack (font_B.ttf, every glyph x size pair the
## CSB Text nodes use, 15,960 pairs): the original advance is exactly
## round(unhinted advance), and the Cocos Studio stored size of every
## auto-sized (isCustomSize=0) Text is sum(advances) wide and n*metrics.height
## (+2*outline) tall. No metric is invented: they are read from the font's own
## head/hhea tables and FontFile advances.

## font instance id -> {"upem":int,"asc":int,"desc":int,"gap":int} (font units)
static var _tables: Dictionary = {}
## font instance id -> {size: {codepoint: whole-pixel advance}}
static var _advances: Dictionary = {}

static func _u16(data: PackedByteArray, at: int) -> int:
	return (data[at] << 8) | data[at + 1]

static func _s16(data: PackedByteArray, at: int) -> int:
	var value: int = _u16(data, at)
	return value - 65536 if value >= 32768 else value

## head.unitsPerEm and hhea ascender/descender/lineGap (FreeType's face
## ascender/descender/height source for TrueType/OpenType fonts).
static func _font_table(font: FontFile) -> Dictionary:
	var key: int = font.get_instance_id()
	if _tables.has(key): return _tables[key]
	var found: Dictionary = {}
	var data: PackedByteArray = font.data
	if data.size() >= 12:
		var count: int = _u16(data, 4)
		var head: int = -1
		var hhea: int = -1
		for index: int in count:
			var record: int = 12 + index * 16
			if record + 16 > data.size(): break
			var tag: String = data.slice(record, record + 4).get_string_from_ascii()
			var offset: int = (data[record + 8] << 24) | (data[record + 9] << 16) | (data[record + 10] << 8) | data[record + 11]
			if tag == "head": head = offset
			elif tag == "hhea": hhea = offset
		if head >= 0 and hhea >= 0 and head + 20 <= data.size() and hhea + 10 <= data.size():
			var upem: int = _u16(data, head + 18)
			var asc: int = _s16(data, hhea + 4)
			var desc: int = _s16(data, hhea + 6)
			var gap: int = _s16(data, hhea + 8)
			if upem > 0 and asc > 0: found = {"upem": upem, "asc": asc, "desc": desc, "gap": gap}
	_tables[key] = found
	return found

## FT_MulFix(units, FT_DivFix(size*64, upem)) in 26.6 pixels.
static func _scaled(units: int, size: int, upem: int) -> int:
	var scale: int = int(round(float(size * 64 * 65536) / float(upem)))
	var product: int = units * scale
	var magnitude: int = (absi(product) + 32768) >> 16
	return magnitude if product >= 0 else -magnitude

## Cocos FontAtlas line height (no outline): size->metrics.height >> 6.
static func line_height(font: FontFile, size: int) -> float:
	var table: Dictionary = _font_table(font)
	if table.is_empty(): return font.get_height(size)
	var height: int = _scaled(table.asc - table.desc + table.gap, size, table.upem)
	return float((height + 32) >> 6)

## Cocos FontAtlas ascender: size->metrics.ascender >> 6 (FT_PIX_CEIL).
static func ascent(font: FontFile, size: int) -> float:
	var table: Dictionary = _font_table(font)
	if table.is_empty(): return font.get_ascent(size)
	return float((_scaled(table.asc, size, table.upem) + 63) >> 6)

## The whole-pixel advance table of one font size (filled on demand):
## callers that walk a string fetch it once and use advance_in().
static func advances(font: FontFile, size: int) -> Dictionary:
	var sizes: Dictionary = _advances.get(font.get_instance_id(), {})
	if sizes.is_empty(): _advances[font.get_instance_id()] = sizes
	var table: Dictionary = sizes.get(size, {})
	if table.is_empty(): sizes[size] = table
	return table

## One glyph's whole-pixel advance (glyph->metrics.horiAdvance >> 6).
static func advance_in(table: Dictionary, font: FontFile, codepoint: int, size: int) -> int:
	var value: int = table.get(codepoint, -1)
	if value < 0:
		value = int(round(font.get_char_size(codepoint, size).x))
		table[codepoint] = value
	return value

static func advance(font: FontFile, codepoint: int, size: int) -> int:
	return advance_in(advances(font, size), font, codepoint, size)

## Cocos label line width: the sum of whole-pixel advances (the font has no
## kerning table the label would apply; FT_Get_Kerning is 0 for font_B).
static func width(font: FontFile, text: String, size: int) -> float:
	var table: Dictionary = advances(font, size)
	var total: int = 0
	for index: int in text.length():
		var codepoint: int = text.unicode_at(index)
		var value: int = table.get(codepoint, -1)
		total += value if value >= 0 else advance_in(table, font, codepoint, size)
	return float(total)

## font instance id -> {codepoint: glyph index} of the font's first data RID
## (the original FontFile has no fallbacks: allow_system_fallback=false).
static var _glyphs: Dictionary = {}

static func glyphs(font: FontFile) -> Dictionary:
	var table: Dictionary = _glyphs.get(font.get_instance_id(), {})
	if table.is_empty(): _glyphs[font.get_instance_id()] = table
	return table

## TextServer glyph index of `codepoint` (what CanvasItem.draw_char draws).
static func glyph_in(table: Dictionary, server: TextServer, rid: RID, codepoint: int, size: int) -> int:
	var value: int = table.get(codepoint, -1)
	if value < 0:
		value = server.font_get_glyph_index(rid, size, codepoint, 0)
		table[codepoint] = value
	return value
