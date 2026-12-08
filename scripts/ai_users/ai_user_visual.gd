extends Node2D
## AI user presentation state (facing, walk phase, attack, death). Nothing
## is drawn here: the original 523 body (ai_user_source_body.gd) draws the
## character, and without it the AI user is not shown (user rule
## 2026-12-08). The colour/weapon fields are kept as state only.

var body_color: Color = Color(0.55, 0.6, 0.72)
var cape_color: Color = Color(0, 0, 0, 0)
var weapon: String = "sword" # sword | bow | staff | dagger
var facing_left: bool = false
var walk_phase: float = 0.0
var moving: bool = false
var attack_progress: float = -1.0
var hit_flash: float = 0.0
var dead: bool = false
var death_time: float = 0.0
## The original 523 body (ai_user_source_body.gd) draws the figure; only the
## ground shadow stays here.
var figure_hidden: bool = false

func advance(delta: float, motion: TwilightActorMotion, velocity_value: Vector2) -> void:
	moving = velocity_value.length() > 8.0 and not dead
	if moving: walk_phase = fmod(walk_phase + delta * 9.0, TAU)
	if absf(motion.direction.x) > 0.15: facing_left = motion.direction.x < 0.0
	attack_progress = clampf(motion.attack_elapsed / maxf(0.01, motion.attack_duration), 0.0, 1.0) if motion.active else -1.0
	hit_flash = maxf(0.0, hit_flash - delta)
	if dead: death_time += delta
	queue_redraw()

func flash() -> void:
	hit_flash = 0.12

func _draw() -> void:
	# Original 523 only (user rules 2026-11-17 and 2026-12-08): an AI user
	# without its original body (ai_user_source_body.gd) is not drawn at all.
	# The self-made figure (rects, circles, cape, weapon) and its drawn
	# shadow are gone; the slot stays empty.
	return
