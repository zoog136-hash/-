extends Control
## Drag selection and selection-order presentation.
## Only unchanged textures of the installed original 523 UI pack are drawn
## (user rule 2026-11-17: no self-made images). Without the pack the drag
## rectangle, trail and rings stay empty; the selection order numbers are
## plain text in the HUD's (original) theme font.
## TWILIGHT 근사: the 523 tables name no world drag-select effect. The pieces
## are the client's own common effect textures: Fx_OutGlow_Small_01 (glowing
## square edge) and Fx_Glow_Square_01 (soft fill) for the rectangle,
## Fx_Longglow_001 (light streak) for the sweep trail and Fx_Circle_01 (the
## ring of Fx_Attackpad_Click) under each selected target. RGB-on-black
## textures use the original additive blend (blendFunc 770,1).
const EDGE := "Effect/Common_Effect_texture/Fx_OutGlow_Small_01.png"
const FILL := "Effect/Common_Effect_texture/Fx_Glow_Square_01.png"
const TRAIL := "Effect/Common_Effect_texture/Fx_Longglow_001.png"
const RING := "Effect/Common_Effect_texture/Fx_Circle_01.png"
## The visible streak rows of Fx_Longglow_001 (256×256, streak at the middle).
const TRAIL_REGION := Rect2(0, 112, 256, 32)
const TRAIL_WIDTH := 22.0
const RING_SIZE := Vector2(64, 30)
## The original Lineage target markers (source201 sprites 11279/11280) when
## that pack is installed; otherwise the UI pack ring above.
const TARGET_MARKER = preload("res://scripts/input/source201_target_marker.gd")
## On-screen width of the original marker's lit ellipse.
const TARGET_MARKER_WIDTH := 72.0
const NUMBER_SIZE := 22
const NUMBER_COLOR := Color(1.0, 0.86, 0.42)
const PRIMARY_COLOR := Color(1.0, 0.42, 0.28)

var selection_rect: Rect2
var active: bool = false
## Screen points of the current sweep drag (oldest first).
var trail: PackedVector2Array = PackedVector2Array()
## [{"head": Vector2, "foot": Vector2, "order": int, "kind": "monster"|"npc"}] in selection order.
var markers: Array[Dictionary] = []
## Returns the original UI source pack (or null) when asked.
var pack_provider: Callable
var _textures: Dictionary = {}
var _additive: Control

func _ready() -> void:
	_additive = Control.new()
	_additive.name = "AdditiveOriginalFx"
	_additive.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_additive.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_additive.material = blend
	_additive.draw.connect(_draw_additive)
	add_child(_additive)
	# Numbers are drawn above the additive layer.
	_additive.show_behind_parent = true

func refresh() -> void:
	queue_redraw()
	if is_instance_valid(_additive): _additive.queue_redraw()

## Original pack texture for `path`, or null without the pack/member.
func source_texture(path: String) -> Texture2D:
	if _textures.has(path) and _textures[path] != null: return _textures[path]
	var pack: Variant = pack_provider.call() if pack_provider.is_valid() else null
	if not pack is RefCounted or not (pack as RefCounted).has_method("texture"): return null
	var found: Texture2D = (pack as RefCounted).call("texture", {"path": path, "resourceType": 0}, true)
	if found != null: _textures[path] = found
	return found

func drawn_textures() -> Dictionary:
	var result: Dictionary = {}
	for key: String in _textures: result[key] = _textures[key] != null
	return result

static func _nine(texture: Texture2D, margin: float) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = texture
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: box.set_texture_margin(side, margin)
	return box

func _draw() -> void:
	if active and selection_rect.size.x > 1.0 and selection_rect.size.y > 1.0:
		var fill: Texture2D = source_texture(FILL)
		if fill != null:
			var box: StyleBoxTexture = _nine(fill, 30.0)
			box.modulate_color = Color(1, 1, 1, 0.14)
			draw_style_box(box, selection_rect)
	var font: Font = get_theme_font("font", "Label")
	if font == null: font = ThemeDB.fallback_font
	for marker: Dictionary in markers:
		var text: String = str(int(marker.order))
		var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE).x
		var base: Vector2 = (marker.head as Vector2) + Vector2(-width * 0.5, 0)
		var color: Color = PRIMARY_COLOR if int(marker.order) == 1 else NUMBER_COLOR
		draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE, 5, Color(0, 0, 0, 0.9))
		draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE, color)

func _draw_additive() -> void:
	var ring: Texture2D = null
	for marker: Dictionary in markers:
		var original: Dictionary = TARGET_MARKER.marker("red" if str(marker.get("kind", "monster")) == "monster" else "white")
		if original.get("ok", false):
			var region: Rect2 = original.region
			var size := Vector2(TARGET_MARKER_WIDTH, TARGET_MARKER_WIDTH * region.size.y / maxf(1.0, region.size.x))
			_additive.draw_texture_rect_region(original.texture, Rect2((marker.foot as Vector2) - size * 0.5, size), region)
			continue
		if ring == null: ring = source_texture(RING)
		if ring != null:
			var tint: Color = PRIMARY_COLOR if int(marker.order) == 1 else NUMBER_COLOR
			_additive.draw_texture_rect(ring, Rect2((marker.foot as Vector2) - RING_SIZE * 0.5, RING_SIZE), false, tint)
	if active and selection_rect.size.x > 1.0 and selection_rect.size.y > 1.0:
		var edge: Texture2D = source_texture(EDGE)
		if edge != null:
			_additive.draw_style_box(_nine(edge, 26.0), selection_rect.grow(10.0))
	if trail.size() >= 2:
		var streak: Texture2D = source_texture(TRAIL)
		if streak != null:
			for index: int in range(1, trail.size()):
				var a: Vector2 = trail[index - 1]
				var b: Vector2 = trail[index]
				var length: float = a.distance_to(b)
				if length < 0.5: continue
				var fade: float = float(index) / float(trail.size() - 1)
				_additive.draw_set_transform(a, a.angle_to_point(b), Vector2.ONE)
				_additive.draw_texture_rect_region(streak, Rect2(0, -TRAIL_WIDTH * 0.5, length, TRAIL_WIDTH), TRAIL_REGION, Color(1, 1, 1, fade))
			_additive.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
