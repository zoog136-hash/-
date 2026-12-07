extends Node2D
## Ground tap marker, drawn in code (no image files).
## TWILIGHT 근사 (user-approved self-drawn effect, 2026-12-07): the Lineage M
## touch-move marker is not in the installed tables or sprite packs. This
## draws a matching ground-plane mark: an ellipse in ground perspective
## that grows and fades, a second ring that closes in on the point, a soft
## centre glow and four short inward ticks, all with additive blend.
const LIFETIME := 0.75
## Ground-plane ellipse: width : height.
const SQUASH := 0.5
const OUTER_START := 10.0
const OUTER_END := 46.0
const INNER_START := 34.0
const INNER_END := 6.0
const CORE := Color(1.0, 0.93, 0.68)
const GLOW := Color(1.0, 0.62, 0.22)
const SEGMENTS := 48

var age: float = 0.0

func _ready() -> void:
	var blend := CanvasItemMaterial.new()
	blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = blend

func _process(delta: float) -> void:
	age += delta
	if age >= LIFETIME:
		queue_free()
		return
	queue_redraw()

func progress() -> float:
	return clampf(age / LIFETIME, 0.0, 1.0)

static func _ellipse(radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index: int in range(SEGMENTS + 1):
		var angle: float = TAU * float(index) / float(SEGMENTS)
		points.append(Vector2(cos(angle) * radius, sin(angle) * radius * SQUASH))
	return points

func _draw() -> void:
	var t: float = progress()
	var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
	var fade: float = 1.0 - t
	# Centre glow: a few stacked soft ellipses.
	for layer: int in range(4):
		var r: float = 14.0 - layer * 3.0
		var c := GLOW.lerp(CORE, layer / 3.0)
		c.a = 0.16 * fade * (1.0 if t < 0.5 else (1.0 - t) * 2.0)
		draw_colored_polygon(_ellipse(r), c)
	# Expanding outer ring: wide faint halo under a thin bright line.
	var outer: float = lerpf(OUTER_START, OUTER_END, ease_out)
	var halo := GLOW
	halo.a = 0.35 * fade
	draw_polyline(_ellipse(outer), halo, 6.0, true)
	var line := CORE
	line.a = 0.9 * fade
	draw_polyline(_ellipse(outer), line, 2.0, true)
	# Closing inner ring, gone by mid-life.
	var closing: float = clampf(t / 0.55, 0.0, 1.0)
	if closing < 1.0:
		var inner: float = lerpf(INNER_START, INNER_END, 1.0 - pow(1.0 - closing, 2.0))
		var ring := CORE
		ring.a = 0.75 * (1.0 - closing)
		draw_polyline(_ellipse(inner), ring, 1.5, true)
	# Four ticks pointing at the tapped point, moving in with the inner ring.
	var tick := CORE
	tick.a = 0.85 * fade
	var reach: float = lerpf(30.0, 12.0, ease_out)
	for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var scale_dir := Vector2(direction.x, direction.y * SQUASH)
		draw_line(scale_dir * (reach + 8.0), scale_dir * reach, tick, 2.0, true)
