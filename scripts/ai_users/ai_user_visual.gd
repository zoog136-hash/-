extends Node2D
## TWILIGHT AI 유저 임시 외형(절차적 도형). 원본 캐릭터 그림이 아닙니다.
## 원본 523 캐릭터 팩을 AI 유저에 입히는 작업은 docs/ai_users.md 의 미완료
## 항목입니다. 직업 색·혈맹 망토 색·무기 모양으로만 구분합니다.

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
	var lay: float = clampf(death_time / 0.35, 0.0, 1.0) if dead else 0.0
	var alpha: float = 1.0 - clampf((death_time - 1.0) / 0.8, 0.0, 1.0) if dead else 1.0
	var side: float = -1.0 if facing_left else 1.0
	draw_set_transform(Vector2(0, 1), 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, 15.0, Color(0, 0, 0, 0.3 * alpha))
	if figure_hidden:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	draw_set_transform(Vector2(0, -2), lay * PI * 0.5 * side, Vector2.ONE)
	var swing: float = sin(walk_phase) * 5.0 if moving else 0.0
	var body: Color = body_color.lerp(Color.WHITE, hit_flash * 5.0)
	body.a = alpha
	var dark: Color = body.darkened(0.45)
	# legs
	draw_line(Vector2(-4, -14), Vector2(-4 + swing, 0), dark, 4.0)
	draw_line(Vector2(4, -14), Vector2(4 - swing, 0), dark, 4.0)
	# cape (clan colour)
	if cape_color.a > 0.0:
		var cape: Color = cape_color; cape.a *= alpha
		draw_colored_polygon(PackedVector2Array([Vector2(-9, -38), Vector2(9, -38), Vector2(11 - side * 3, -12), Vector2(-11 - side * 3, -12)]), cape)
	# torso + head
	draw_rect(Rect2(-8, -40, 16, 26), body)
	draw_circle(Vector2(0, -47), 7.5, Color(0.95, 0.82, 0.68, alpha))
	draw_rect(Rect2(-8, -55, 16, 5), dark)
	# weapon with attack swing
	var swing_angle: float = 0.0
	if attack_progress >= 0.0: swing_angle = lerpf(-1.4, 0.9, attack_progress)
	var hand := Vector2(9 * side, -30)
	var metal := Color(0.85, 0.87, 0.92, alpha)
	match weapon:
		"bow":
			draw_arc(hand + Vector2(4 * side, 0), 13.0, -1.2 + (PI if side < 0 else 0.0), 1.2 + (PI if side < 0 else 0.0), 10, Color(0.55, 0.38, 0.2, alpha), 2.5)
		"staff":
			var tip: Vector2 = hand + Vector2(0, -26).rotated(swing_angle * side * 0.6)
			draw_line(hand + Vector2(0, 10), tip, Color(0.5, 0.35, 0.2, alpha), 3.0)
			draw_circle(tip, 4.0, Color(0.6, 0.8, 1.0, alpha))
		"dagger":
			draw_line(hand, hand + Vector2(14 * side, -6).rotated(swing_angle * side), metal, 3.0)
		_:
			draw_line(hand, hand + Vector2(4 * side, -26).rotated(swing_angle * side), metal, 3.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
