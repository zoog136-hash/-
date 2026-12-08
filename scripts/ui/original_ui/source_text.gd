extends Node2D
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const FLAGS=preload("res://scripts/boot/build_flags.gd")
const RELEASE=preload("res://scripts/ui/release_text.gd")
const METRICS=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
## Draw only the supplied font and serialized text. Explicit caller opt-in connects
## constrained source word wrapping; source placeholder strings are not game rules.
var original_font: FontFile
var original_options: Dictionary={}
var original_size: Vector2
var source_lines: PackedStringArray
## Release and playtest builds (2026-11-29): TWILIGHT's provenance wording
## ("TWILIGHT 근사", "추정", "원본#", "@@@") handed to an original text node is
## not drawn; options.text keeps the caller's text (same-text fast path).
static func shown_text(text: String) -> String:
	if not RELEASE.needs_filter(text) or FLAGS.developer_ui(): return text
	return RELEASE.body(text, false)

func configure(font: FontFile, options: Dictionary, size_value: Vector2) -> Dictionary:
	if font==null:return {"ok":false,"error":"original_font_unavailable"}
	var value: String=shown_text(str(options.text))
	for index: int in range(value.length()):
		if not value[index].strip_edges().is_empty() and not font.has_char(value.unicode_at(index)):return {"ok":false,"error":"original_font_glyph_missing"}
	var next_lines: PackedStringArray=value.split("\n",true)
	if bool(options.get("_cocos_wrap",false)):
		if options.get("_type")!="TextOptions" or not bool(options.get("isCustomSize",false)) or bool(options.widgetOptions.get("ignoreSize",false)):return {"ok":false,"error":"original_constrained_custom_text_required_for_wrap"}
		var wrapped: Dictionary=preload("res://scripts/ui/original_ui/source_text_wrap.gd").lines(font,value,int(options.fontSize),size_value.x)
		if not wrapped.get("ok",false):return wrapped
		next_lines=wrapped.lines
		# The actual caller has no established original continuation/page
		# control for overflowing body text. Preserve its complete old owner.
		if next_lines.size()*METRICS.line_height(font,int(options.fontSize))>size_value.y:return {"ok":false,"error":"original_dialogue_text_continuation_required"}
	# Only a custom-size (constrained) Text can overflow its area: a Text with
	# isCustomSize off adapts its content size to the text (Cocos TextReader
	# ignoreContentAdaptWithSize(!IsCustomSize)), so its editor-measured size
	# is no width limit (HelpBox_Change_Dispatch Label_Message).
	elif next_lines.size()>1 and not bool(options.widgetOptions.get("ignoreSize",false)) and bool(options.get("isCustomSize",true)):
		var font_size: int=int(options.fontSize)
		for line: String in next_lines:
			if METRICS.width(font,line,font_size)>size_value.x:return {"ok":false,"error":"original_multiline_requires_word_wrap"}
	# Commit display data only after the original-font/layout guards succeed.
	original_font=font
	original_options=options.duplicate(true)
	original_size=size_value
	source_lines=next_lines
	queue_redraw()
	return {"ok":true}

func set_source_text(value: String) -> Dictionary:
	# Only the top-level text changes. configure reads nested options and
	# commits its own deep snapshot after every font/layout guard succeeds.
	var started: int=FRAME_HITCH.now()
	# Unchanged text: configure() already accepted exactly this text with
	# this font, options and size, so the state (and the drawing) is the same.
	# The HUD sets its labels every frame (Twm diag 2026-11-19: ~120 calls/s,
	# each re-checking every glyph, deep-copying options and redrawing).
	if original_font!=null and original_options.get("text")==value:
		FRAME_HITCH.detail("ui.text_same",started)
		return {"ok":true}
	var next: Dictionary=original_options.duplicate()
	next.text=value
	var result: Dictionary=configure(original_font,next,original_size)
	FRAME_HITCH.detail("ui.text_update",started)
	return result

## Cocos ui::Text line pitch: FontAtlas line height (+2*outline when the
## TTF outline is enabled; the Cocos Studio stored height of every auto-sized
## outlined Text is fontSize+2*outline).
func source_line_height() -> float:
	_refresh_metrics()
	return _line_height+2.0*_outline()

func _outline() -> int:
	return int(original_options.get("outlineSize",0)) if bool(original_options.get("outlineEnabled",false)) else 0

## Font metrics of the committed font/size, read once per font and size
## (redraws and text updates reuse them).
var _metrics_font: FontFile
var _metrics_size: int=-1
var _line_height: float
var _ascent: float
func _refresh_metrics() -> void:
	var font_size: int=int(original_options.fontSize)
	if _metrics_font==original_font and _metrics_size==font_size:return
	_metrics_font=original_font
	_metrics_size=font_size
	_line_height=METRICS.line_height(original_font,font_size)
	_ascent=METRICS.ascent(original_font,font_size)

## The drawn text block in this node's local space (the source rect is
## (0,-original_size.y)..(original_size.x,0)). A Text with isCustomSize off
## adapts its content size to its text (TextReader
## ignoreContentAdaptWithSize(!IsCustomSize)): the label is as wide as its
## longest line and n line heights tall, placed by the widget anchor, so a
## bound value stays on the authored anchor (a right-anchored number column
## stays right-aligned, a centred name stays centred). Horizontal alignment
## then only aligns lines inside that block and vertical alignment is unused
## (Label dimensions 0). Button titles and custom-size Text keep the stored
## size with h/v alignment inside it.
func source_block() -> Rect2:
	var spacing: float=float(original_options.get("_line_spacing",0.0))
	var pitch: float=source_line_height()
	var height: float=pitch*source_lines.size()+spacing*maxf(0.0,float(source_lines.size()-1))
	if not _adapts_to_text():return Rect2(0.0,-original_size.y,original_size.x,original_size.y)
	var outline: int=_outline()
	var widest: float=0.0
	for line: String in source_lines:widest=maxf(widest,METRICS.width(original_font,line,int(original_options.fontSize)))
	widest+=2.0*outline
	var anchor: Array=original_options.widgetOptions.get("anchorPoint",[0.0,0.0])
	var left: float=float(anchor[0])*(original_size.x-widest)
	var top: float=-original_size.y+(1.0-float(anchor[1]))*(original_size.y-height)
	return Rect2(left,top,widest,height)

func _adapts_to_text() -> bool:
	return str(original_options.get("_type",""))=="TextOptions" and not bool(original_options.get("isCustomSize",true)) and not bool(original_options.widgetOptions.get("ignoreSize",false))

## Where each drawn line starts: [{"text", "x" (pen start), "y" (baseline),
## "width" (whole-pixel advance sum, -1 when left-aligned and so unmeasured)}]
## in this node's local space. _draw uses
## exactly these placements; the text alignment audit reads them.
func line_placements() -> Array[Dictionary]:
	var placements: Array[Dictionary]=[]
	if original_font==null:return placements
	var font_size: int=int(original_options.fontSize)
	var outline: int=_outline()
	# Cocos FontAtlas metrics (whole pixels): see source_font_metrics.gd.
	var line_height: float=source_line_height()
	var ascent: float=_ascent
	# Korean-client line spacing (customProperty "linespacing"), 0 otherwise.
	var spacing: float=float(original_options.get("_line_spacing",0.0))
	var block: Rect2=source_block()
	var adapted: bool=_adapts_to_text()
	var height: float=line_height*source_lines.size()+spacing*maxf(0.0,float(source_lines.size()-1))
	# An outlined glyph keeps its pen position; the outline widens each line
	# box by one outline on every side (baseline at ascender+outline).
	var y: float=block.position.y+ascent+outline
	var constrained: bool=str(original_options.get("_type",""))=="TextOptions" and not bool(original_options.widgetOptions.get("ignoreSize",false)) and original_size.y>0.0 and not adapted
	if constrained and height>original_size.y:
		# LabelTextFormatter::createStringSprites truncates the available
		# height to whole source-font lines before vertical alignment.
		height=floorf(original_size.y/line_height)*line_height
	if not adapted:
		if int(original_options.vAlignment)==1:y+=(original_size.y-height)/2.0
		elif int(original_options.vAlignment)==2:y+=original_size.y-height
	# Height left below the first line's top (old: ascent-y with y relative to
	# the stored rect), used by the constrained newline stop.
	var next_source_y: float=original_size.y-(y-(block.position.y+ascent+outline))
	var alignment: int=int(original_options.hAlignment)
	for text_value: String in source_lines:
		var x: float=block.position.x+outline
		var width: float=-1.0
		# Left-aligned text starts at the block edge; its width is unused.
		if alignment==1 or alignment==2:
			width=METRICS.width(original_font,text_value,font_size)
			x+=(block.size.x-width-2.0*outline)/2.0 if alignment==1 else block.size.x-width-2.0*outline
		placements.append({"text":text_value,"x":x,"y":y,"width":width})
		y+=line_height+spacing
		next_source_y-=line_height+spacing
		# The original formatter stops at a newline when the following line
		# would start below one common line height. It does not draw a new
		# substitute string or create a generic rectangular clipping rule.
		if constrained and next_source_y<line_height:break
	return placements

func _draw() -> void:
	if original_font==null:return
	var hitch_started: int=FRAME_HITCH.now()
	var hitch_nested: int=FRAME_HITCH.nested()
	var font_size: int=int(original_options.fontSize)
	var outline: int=_outline()
	var shadow: bool=bool(original_options.shadowEnabled)
	var shadow_offset:=Vector2(float(original_options.get("shadowOffsetX",0.0)),-float(original_options.get("shadowOffsetY",0.0))) if shadow else Vector2.ZERO
	var shadow_color: Color=source_color(original_options.shadowColor) if shadow else Color.WHITE
	var outline_color: Color=source_color(original_options.outlineColor) if outline>0 else Color.WHITE
	var advances: Dictionary=METRICS.advances(original_font,font_size)
	# Glyphs go straight to the TextServer (what draw_char does after its
	# per-call font/fallback lookups; pixel-identical at 1x and 2x).
	var server: TextServer=TextServerManager.get_primary_interface()
	var rid: RID=original_font.get_rids()[0]
	var glyphs: Dictionary=METRICS.glyphs(original_font)
	var canvas: RID=get_canvas_item()
	for placement: Dictionary in line_placements():
		var text_value: String=placement.text
		# Cocos advances each glyph by its hinted whole-pixel advance;
		# Godot's draw_string would use the wider fractional advances.
		var pen: float=placement.x
		var baseline: float=placement.y
		for index: int in text_value.length():
			var codepoint: int=text_value.unicode_at(index)
			var step: int=advances.get(codepoint,-1)
			if step<0:step=METRICS.advance_in(advances,original_font,codepoint,font_size)
			# Spaces (ASCII, no-break, ideographic) draw nothing.
			if codepoint>32 and codepoint!=160 and codepoint!=12288:
				var glyph: int=glyphs.get(codepoint,-1)
				if glyph<0:glyph=METRICS.glyph_in(glyphs,server,rid,codepoint,font_size)
				var pos:=Vector2(pen,baseline)
				if shadow:server.font_draw_glyph(rid,canvas,font_size,pos+shadow_offset,glyph,shadow_color)
				if outline>0:server.font_draw_glyph_outline(rid,canvas,font_size,outline,pos,glyph,outline_color)
				server.font_draw_glyph(rid,canvas,font_size,pos,glyph,Color.WHITE)
			pen+=step
	FRAME_HITCH.detail("ui.text_draw",hitch_started)
	FRAME_HITCH.add_self("ui_text_draw",hitch_started,hitch_nested)

static func source_color(value: Array) -> Color:
	return Color(float(value[1])/255.0,float(value[2])/255.0,float(value[3])/255.0,float(value[0])/255.0)
