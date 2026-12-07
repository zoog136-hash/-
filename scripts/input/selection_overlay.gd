extends Control
## Drag selection and selection-order presentation, drawn in code (no image
## files; user-approved self-drawn effect, 2026-12-07 "드래그도").
## TWILIGHT 근사: the Lineage M drag-select effect is not in the installed
## tables or packs. Drawn here: a glowing marquee (soft fill, layered edge
## glow, bright corner brackets with a slow pulse), a tapered light ribbon
## along the sweep drag with a bright head, and a ground-perspective ring
## under each selected target. Glow layers use additive blend.
## The original Lineage target markers (source201 sprites 11279/11280) are
## drawn under targets instead of the ring when that pack is installed.
const TARGET_MARKER = preload("res://scripts/input/source201_target_marker.gd")
## On-screen width of the original marker's lit ellipse.
const TARGET_MARKER_WIDTH := 72.0
const RING_RADIUS := 30.0
const RING_SQUASH := 0.46
const RING_SEGMENTS := 40
const CORNER := 18.0
const TRAIL_WIDTH := 14.0
const GLOW := Color(1.0, 0.66, 0.26)
const CORE := Color(1.0, 0.94, 0.74)
const NUMBER_SIZE := 22
const NUMBER_COLOR := Color(1.0, 0.86, 0.42)
const PRIMARY_COLOR := Color(1.0, 0.42, 0.28)

var selection_rect: Rect2
var active: bool = false
## Screen points of the current sweep drag (oldest first).
var trail: PackedVector2Array = PackedVector2Array()
## [{"head": Vector2, "foot": Vector2, "order": int, "kind": "monster"|"npc"}] in selection order.
var markers: Array[Dictionary] = []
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

func _process(_delta: float) -> void:
	# Corner pulse while the marquee is up.
	if active: refresh()

static func _with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, alpha)

static func ground_ellipse(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index: int in range(RING_SEGMENTS + 1):
		var angle: float = TAU * float(index) / float(RING_SEGMENTS)
		points.append(center + Vector2(cos(angle) * radius, sin(angle) * radius * RING_SQUASH))
	return points

func _draw() -> void:
	if active and selection_rect.size.x > 1.0 and selection_rect.size.y > 1.0:
		draw_rect(selection_rect, _with_alpha(GLOW, 0.07))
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
	for marker: Dictionary in markers:
		var foot: Vector2 = marker.foot
		var original: Dictionary = TARGET_MARKER.marker("red" if str(marker.get("kind", "monster")) == "monster" else "white")
		if original.get("ok", false):
			var region: Rect2 = original.region
			var size := Vector2(TARGET_MARKER_WIDTH, TARGET_MARKER_WIDTH * region.size.y / maxf(1.0, region.size.x))
			_additive.draw_texture_rect_region(original.texture, Rect2(foot - size * 0.5, size), region)
			continue
		var tint: Color = PRIMARY_COLOR if int(marker.order) == 1 else NUMBER_COLOR
		_additive.draw_colored_polygon(ground_ellipse(foot, RING_RADIUS * 0.8), _with_alpha(tint, 0.10))
		_additive.draw_polyline(ground_ellipse(foot, RING_RADIUS), _with_alpha(tint, 0.30), 6.0, true)
		_additive.draw_polyline(ground_ellipse(foot, RING_RADIUS), _with_alpha(tint.lerp(Color.WHITE, 0.4), 0.85), 2.0, true)
	if active and selection_rect.size.x > 1.0 and selection_rect.size.y > 1.0:
		_draw_marquee(selection_rect)
	if trail.size() >= 2:
		_draw_trail()

func _draw_marquee(rect: Rect2) -> void:
	# Layered edge glow: wide and faint outside, thin and bright on the line.
	for layer: Array in [[10.0, 0.08], [6.0, 0.14], [3.0, 0.28]]:
		_additive.draw_rect(rect, _with_alpha(GLOW, layer[1]), false, layer[0])
	_additive.draw_rect(rect, _with_alpha(CORE, 0.75), false, 1.2)
	var pulse: float = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.008)
	var arm: float = minf(CORNER, minf(rect.size.x, rect.size.y) * 0.5)
	var corners: Array = [[rect.position, Vector2(1, 1)], [Vector2(rect.end.x, rect.position.y), Vector2(-1, 1)],
		[rect.end, Vector2(-1, -1)], [Vector2(rect.position.x, rect.end.y), Vector2(1, -1)]]
	for corner: Array in corners:
		var at: Vector2 = corner[0]
		var dir: Vector2 = corner[1]
		for pass_width: Array in [[7.0, 0.30], [3.0, 1.0]]:
			var color: Color = _with_alpha(CORE, pass_width[1] * pulse)
			_additive.draw_polyline(PackedVector2Array([at + Vector2(dir.x * arm, 0), at, at + Vector2(0, dir.y * arm)]), color, pass_width[0], true)

## Catmull-Rom through the drag points, so the ribbon bends smoothly.
static func smooth_path(points: PackedVector2Array, steps: int = 4) -> PackedVector2Array:
	if points.size() < 3: return points
	var result := PackedVector2Array()
	var last: int = points.size() - 1
	for index: int in range(last):
		var p0: Vector2 = points[maxi(index - 1, 0)]
		var p1: Vector2 = points[index]
		var p2: Vector2 = points[index + 1]
		var p3: Vector2 = points[mini(index + 2, last)]
		for step: int in range(steps):
			var t: float = float(step) / float(steps)
			var t2: float = t * t
			result.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t2 * t))
	result.append(points[last])
	return result

## One continuous strip per glow layer: every vertex is shared with the next
## segment, so nothing overlaps at the joints (no bright beads). Across the
## strip the alpha falls to zero at both edges for a soft rim.
func _draw_trail() -> void:
	var path: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in smooth_path(trail):
		if path.is_empty() or path[path.size() - 1].distance_to(point) >= 0.75: path.append(point)
	var count: int = path.size()
	if count < 2: return
	var normals := PackedVector2Array()
	var fades := PackedFloat32Array()
	for index: int in range(count):
		var tangent: Vector2 = path[mini(index + 1, count - 1)] - path[maxi(index - 1, 0)]
		normals.append(tangent.normalized().orthogonal() if tangent.length() > 0.0 else Vector2.UP)
		fades.append(float(index) / float(count - 1))
	# [half width scale, alpha, colour]: wide soft halo, then the bright core.
	for layer: Array in [[1.6, 0.30, GLOW], [0.7, 0.55, GLOW], [0.22, 1.0, CORE]]:
		for index: int in range(1, count):
			var quad_a: Array = _strip_edge(path[index - 1], normals[index - 1], fades[index - 1], layer)
			var quad_b: Array = _strip_edge(path[index], normals[index], fades[index], layer)
			for side: int in [0, 1]:
				_additive.draw_polygon(
					PackedVector2Array([quad_a[0], quad_a[side + 1], quad_b[side + 1], quad_b[0]]),
					PackedColorArray([quad_a[3], quad_a[4], quad_b[4], quad_b[3]]))
	var tip: Vector2 = path[count - 1]
	for layer: Array in [[TRAIL_WIDTH * 1.0, 0.10], [TRAIL_WIDTH * 0.6, 0.20], [TRAIL_WIDTH * 0.3, 0.6]]:
		_additive.draw_circle(tip, layer[0], _with_alpha(CORE, layer[1]), true, -1.0, true)

## [centre, left, right, centre colour, rim colour] of the strip at a point.
func _strip_edge(point: Vector2, normal: Vector2, fade: float, layer: Array) -> Array:
	var half: float = TRAIL_WIDTH * (0.25 + 0.75 * fade) * float(layer[0])
	var color: Color = layer[2]
	return [point, point + normal * half, point - normal * half,
		_with_alpha(color, float(layer[1]) * fade), _with_alpha(color, 0.0)]
