extends LineEdit
## Android runs with emulate_mouse_from_touch off (native touch buttons), so a
## plain LineEdit never sees a click and cannot be focused by a tap. A short tap
## on the field focuses it, starts editing and raises the on-screen keyboard.
var finger: int = -1
var touch_origin: Vector2

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventScreenTouch or event.device == InputEvent.DEVICE_ID_EMULATION: return
	if event.pressed and not event.canceled:
		if finger == -1:
			finger = event.index
			touch_origin = event.position
	elif event.index == finger:
		var tap: bool = not event.canceled and event.position.distance_to(touch_origin) <= 16.0
		finger = -1
		if tap and editable and not is_editing():
			grab_focus()
			edit()
			accept_event()
		if tap and editable: _show_keyboard()

## Phone report 2026-12-10 (523.1565): the name field took no input. Focus and
## edit() alone left the Android soft keyboard hidden there; raise it
## explicitly whenever the field is tapped (no-op without a virtual keyboard).
func _show_keyboard() -> void:
	if not virtual_keyboard_enabled or not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): return
	DisplayServer.virtual_keyboard_show(text, get_global_rect(), int(virtual_keyboard_type) as DisplayServer.VirtualKeyboardType, max_length, caret_column, caret_column)
