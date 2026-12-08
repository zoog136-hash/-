extends Node2D
## Ground tap marker, drawn in code (no image files).
## TWILIGHT 근사 (user-approved self-drawn effect, 2026-12-07): the Lineage M
## touch-move marker is not in the installed tables or sprite packs. This
## draws a matching ground-plane mark: an ellipse in ground perspective
## that grows and fades, a second ring that closes in on the point, a soft
## centre glow and four short inward ticks.
## The light is additive (child "Glow"); a dark under-stroke in normal blend
## keeps it readable on bright ground, where additive gold alone washes out
## to white (phone 523.1290: "안보이는데").
const LIFETIME := 1.0
## Ground-plane ellipse: width : height.
const SQUASH := 0.5
const OUTER_START := 12.0
const OUTER_END := 64.0
const INNER_START := 44.0
const INNER_END := 8.0
const CORE := Color(1.0, 0.93, 0.68)
const GLOW := Color(1.0, 0.62, 0.22)
const SHADE := Color(0.0, 0.0, 0.0)
const SEGMENTS := 48

var age: float = 0.0
var _glow: Node2D

func _ready() -> void:
	_glow = Node2D.new()
	_glow.name = "Glow"
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = blend
	_glow.draw.connect(_draw_glow)
	add_child(_glow)

func _process(delta: float) -> void:
	age += delta
	if age >= LIFETIME:
		queue_free()
		return
	queue_redraw()
	if is_instance_valid(_glow): _glow.queue_redraw()

func progress() -> float:
	return clampf(age / LIFETIME, 0.0, 1.0)

static func _ellipse(radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index: int in range(SEGMENTS + 1):
		var angle: float = TAU * float(index) / float(SEGMENTS)
		points.append(Vector2(cos(angle) * radius, sin(angle) * radius * SQUASH))
	return points

func _outer() -> float:
	return lerpf(OUTER_START, OUTER_END, 1.0 - pow(1.0 - progress(), 3.0))

func _inner() -> float:
	var closing: float = clampf(progress() / 0.55, 0.0, 1.0)
	return lerpf(INNER_START, INNER_END, 1.0 - pow(1.0 - closing, 2.0))

func _ticks(reach: float, inset: float, color: Color, width: float, target: CanvasItem) -> void:
	for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var scale_dir := Vector2(direction.x, direction.y * SQUASH)
		target.draw_line(scale_dir * (reach + inset), scale_dir * reach, color, width, true)

## Dark under-stroke (normal blend), drawn below the glow.
func _draw() -> void:
	var t: float = progress()
	var fade: float = 1.0 - t
	var shade := SHADE
	shade.a = 0.55 * fade
	draw_polyline(_ellipse(_outer()), shade, 7.0, true)
	if t < 0.55:
		shade.a = 0.45 * (1.0 - t / 0.55)
		draw_polyline(_ellipse(_inner()), shade, 5.0, true)
	shade.a = 0.5 * fade
	_ticks(lerpf(40.0, 16.0, 1.0 - pow(1.0 - t, 3.0)), 12.0, shade, 6.0, self)
	shade.a = 0.25 * fade
	draw_colored_polygon(_ellipse(16.0), shade)

func _draw_glow() -> void:
	var t: float = progress()
	var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
	var fade: float = 1.0 - t
	# Centre glow: a few stacked soft ellipses.
	for layer: int in range(4):
		var r: float = 18.0 - layer * 4.0
		var c := GLOW.lerp(CORE, layer / 3.0)
		c.a = 0.22 * fade * (1.0 if t < 0.5 else (1.0 - t) * 2.0)
		_glow.draw_colored_polygon(_ellipse(r), c)
	# Expanding outer ring: wide halo under a bright line.
	var halo := GLOW
	halo.a = 0.45 * fade
	_glow.draw_polyline(_ellipse(_outer()), halo, 9.0, true)
	var line := CORE
	line.a = 1.0 * fade
	_glow.draw_polyline(_ellipse(_outer()), line, 3.0, true)
	# Closing inner ring, gone by mid-life.
	var closing: float = clampf(t / 0.55, 0.0, 1.0)
	if closing < 1.0:
		var ring := CORE
		ring.a = 0.9 * (1.0 - closing)
		_glow.draw_polyline(_ellipse(_inner()), ring, 2.5, true)
	# Four ticks pointing at the tapped point, moving in with the inner ring.
	var tick := CORE
	tick.a = 1.0 * fade
	_ticks(lerpf(40.0, 16.0, ease_out), 12.0, tick, 3.0, _glow)
