extends Control
class_name TwilightVirtualJoystick

signal vector_changed(value: Vector2)
signal center_pressed
signal center_tapped

# The same short/hold boundary as other field detail gestures. Never use
# the two-second item pickup timer to recognize a pad tap.
const TAP_SECONDS: float = preload("res://scripts/ui/reference_layout.gd").DETAIL_HOLD_SECONDS
## Seconds of frames the centre press has lasted; -1 when it cannot be a tap.
## Counted per frame, not by the wall clock: a release that waited behind one
## long frame is handled before that frame's delta is added, so a quick tap
## during a hitch stays a tap (the wall clock read it as a hold and dropped it).
var _center_held: float = -1.0

const ORIGINAL_INPUT = preload("res://scripts/original_client/oc_m84_m87_world_input.gd")
const DEAD_ZONE: float = 0.16
const DIRECTION_STEP: float = PI / 4.0

var active_touch: int = -1
var value: Vector2 = Vector2.ZERO
var mouse_active: bool = false
## False while an original pad scene presents this control; input is unchanged.
var draw_visual: bool = true

func _ready() -> void:
	set_process(false)
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			release_on_focus_loss()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_EXIT_TREE:
			_release_pointer()
		NOTIFICATION_VISIBILITY_CHANGED:
			if not is_visible_in_tree():
				_release_pointer()
		NOTIFICATION_RESIZED:
			_release_pointer()
			queue_redraw()

## M87: the stick is the original mouse button 0 of the focus-loss scan. It is released only
## when its live state is exactly 1 (a finger/mouse holds it or the knob is off centre);
## an idle stick is left untouched. Godot has no sticky mode, so the released state is 0.
func release_on_focus_loss() -> Dictionary:
	var window: Dictionary = ORIGINAL_INPUT.make_window()
	(window.mouse as Array)[0] = 1 if is_held() else 0
	return ORIGINAL_INPUT.focus_changed(window, 0, Callable(), Callable(), _on_focus_mouse_release)

func _on_focus_mouse_release(_window: Dictionary, button: int, action: int, _mods: int) -> void:
	if button == 0 and action == 0:
		_release_pointer()

func is_held() -> bool:
	return active_touch != -1 or mouse_active or value != Vector2.ZERO

func _inside_center(point: Vector2) -> bool:
	var radius: float = minf(size.x, size.y) * 0.38
	return radius > 1.0 and point.distance_to(size * 0.5) < radius * DEAD_ZONE

func _set_center_held(seconds: float) -> void:
	_center_held = seconds
	set_process(seconds >= 0.0)

func _process(delta: float) -> void:
	if _center_held >= 0.0: _center_held += delta

func _begin_pointer(point: Vector2) -> void:
	_set_center_held(-1.0)
	if _inside_center(point):
		_set_center_held(0.0)
		center_pressed.emit()
	_update_value(point)

func _end_pointer(point: Vector2, canceled: bool) -> void:
	var tap := not canceled and _center_held >= 0.0 and _center_held < TAP_SECONDS and _inside_center(point)
	_release_pointer()
	if tap: center_tapped.emit()

func _release_pointer() -> void:
	_set_center_held(-1.0)
	active_touch = -1
	mouse_active = false
	_set_value(Vector2.ZERO)

func _gui_input(event: InputEvent) -> void:
	# GUI dispatch already transforms positions to this Control's local space,
	# including captured drags outside its rect. Never guess the coordinate space
	# from whether the point is inside: that double-transform reverses directions.
	# https://docs.godotengine.org/en/4.7/classes/class_control.html#class-control-private-method-gui-input
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if (touch.canceled or not touch.pressed) and touch.index == active_touch:
			_end_pointer(touch.position, touch.canceled)
		elif touch.pressed and not touch.canceled and active_touch == -1 and not mouse_active:
			active_touch = touch.index
			_begin_pointer(touch.position)
		accept_event()
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == active_touch:
			_update_value(drag.position)
			accept_event()
	elif event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event
		if mouse_button.button_index == MOUSE_BUTTON_LEFT:
			# One pointer owns the stick. Emulated or simultaneous mouse events must
			# not reset a native contact that is still down.
			if active_touch != -1:
				accept_event()
				return
			if mouse_button.pressed and not mouse_button.canceled:
				if not mouse_active:
					mouse_active = true
					_begin_pointer(mouse_button.position)
			elif mouse_active:
				_end_pointer(mouse_button.position, mouse_button.canceled)
			accept_event()
	elif event is InputEventMouseMotion and mouse_active:
		var motion: InputEventMouseMotion = event
		_update_value(motion.position)
		accept_event()

func _update_value(local_pos: Vector2) -> void:
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.38
	if radius <= 1.0:
		return
	var raw: Vector2 = (local_pos - center) / radius
	if raw.length() < DEAD_ZONE:
		_set_value(Vector2.ZERO)
		return

	_set_center_held(-1.0) # a drag back to neutral is never a tap
	# Player movement uses a normalized vector, so snap the stick angle to
	# 45-degree increments. This gives reliable 8-direction movement including
	# all four diagonals on touch and mouse.
	var angle: float = raw.angle()
	var snapped_angle: float = roundf(angle / DIRECTION_STEP) * DIRECTION_STEP
	_set_value(Vector2(cos(snapped_angle), sin(snapped_angle)))

func _set_value(next_value: Vector2) -> void:
	var normalized: Vector2 = next_value.limit_length(1.0)
	var changed: bool = not value.is_equal_approx(normalized)
	value = normalized
	vector_changed.emit(value)
	if changed:
		queue_redraw()

func _draw() -> void:
	if not draw_visual:
		return
	var center: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.38
	draw_circle(center, radius, Color(0.04, 0.04, 0.05, 0.48))
	draw_arc(center, radius, 0.0, TAU, 48, Color(0.72, 0.62, 0.39, 0.85), 3.0)
	var knob: Vector2 = center + value * radius * 0.72
	draw_circle(knob, radius * 0.34, Color(0.70, 0.62, 0.47, 0.78))
	draw_arc(knob, radius * 0.34, 0.0, TAU, 32, Color(0.95, 0.89, 0.72, 0.9), 2.0)
