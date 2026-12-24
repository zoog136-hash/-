extends RefCounted
## Ordered routing to actual existing source buttons only. Root supplies the
## context/candidate order and excludes PointerTransfer-owned slot controls.
## No global input, hit geometry, mouse emulation or gesture policy lives here.
## A button inside an original list/scroll names its list's input handler in
## its `source_drag_forward` meta (as a cocos ListView child button passes a
## drag to its ListView): the captured finger's press, drags and release reach
## that handler too, and a drag past DRAG_SLOP disarms the button, so the
## release scrolls the list instead of activating the row.
const BUTTON_SCRIPT_PATH="res://scripts/ui/original_ui/source_button.gd"
const CHECKBOX_SCRIPT_PATH:="res://scripts/ui/original_ui/source_checkbox.gd"
const DRAG_META="source_drag_forward"
const DRAG_SLOP: float=12.0
const GUI_LIST_META="source_gui_list_input"
var _captured: WeakRef
var _touch_index: int=-1
var _forward: Callable=Callable()
var _dragged: float=0.0

## Hands `control`'s own gui_input to a list's input handler in viewport
## coordinates, like the drags this router forwards. A gui_input event is
## already in the control's space; the handlers divide a finger's travel by the
## list's screen scale, so without this the rows moved less than the finger.
static func connect_list_input(control: Control, input: Callable) -> void:
	if control.has_meta(GUI_LIST_META) and control.get_meta(GUI_LIST_META)==input:return
	control.set_meta(GUI_LIST_META,input)
	control.gui_input.connect(func(event: InputEvent) -> void:
		if input.is_valid():input.call(viewport_event(event,control)))

static func viewport_event(event: InputEvent, control: Control) -> InputEvent:
	return event.xformed_by(control.get_global_transform_with_canvas())

## A full-screen Btn_Close authored behind the window's ListViews (출석체크,
## 던전) closes on a tap only. A finger that drags scrolls the list it went
## down on, as the ListView above the button takes the touch in the original.
static func close_behind_lists(close: Node, scene: Node) -> void:
	var list: Array[Callable]=[Callable()]
	close.set_meta(DRAG_META,func(event: InputEvent) -> void:
		if event is InputEventScreenTouch and event.pressed:list[0]=_list_input_at(scene,event.position) if is_instance_valid(scene) else Callable()
		if list[0].is_valid():list[0].call(event))

## The input of the topmost visible ListView under a viewport point.
static func _list_input_at(node: Node, point: Vector2) -> Callable:
	if node is CanvasItem and not node.visible:return Callable()
	var found: Callable=Callable()
	if node is Control and node.has_meta(GUI_LIST_META) and node.name=="OriginalSourceInput" and Rect2(Vector2.ZERO,node.size).has_point(node.get_global_transform_with_canvas().affine_inverse()*point):found=node.get_meta(GUI_LIST_META)
	for child: Node in node.get_children():
		var above: Callable=_list_input_at(child,point)
		if above.is_valid():found=above
	return found

func is_capturing() -> bool:
	return _touch_index>=0

func captured_button(touch_index: int) -> Node2D:
	return _captured.get_ref() if _captured!=null and _touch_index==touch_index else null

func route(event: InputEvent, viewport_point: Vector2, candidates: Array) -> Dictionary:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):return {"handled":false,"activated":false}
	if _touch_index>=0:
		var button: Object=_captured.get_ref() if _captured!=null else null
		if not _available(button):
			# This gesture was already owned. Do not pass its invalidated
			# release/drag through to the world or retarget it to another button.
			cancel()
			return {"handled":true,"activated":false,"capture_released":true}
		if event.index!=_touch_index:return {"handled":true,"activated":false,"capture_preserved":true}
		if event is InputEventScreenDrag and _forward.is_valid():
			_forward.call(event)
			_dragged+=event.relative.length()
			if _dragged>DRAG_SLOP:button.call("cancel_native_touch")
			return {"handled":true,"activated":false,"drag_forwarded":true}
		var result: Dictionary=button.call("handle_native_touch",event,viewport_point)
		var finished: bool=event is InputEventScreenTouch and (not event.pressed or event.canceled)
		if finished and _forward.is_valid():_forward.call(event)
		if finished or not _available(button):cancel()
		# Retain ownership even if the button disarmed itself after hiding or
		# becoming disabled; it never licenses a second target for this event.
		result["handled"]=true
		return result
	if not viewport_point.is_finite() or not event is InputEventScreenTouch or not event.pressed or event.canceled or event.index<0:return {"handled":false,"activated":false}
	for candidate: Variant in candidates:
		if not _available(candidate):continue
		var result: Dictionary=candidate.call("handle_native_touch",event,viewport_point)
		if not result.get("handled",false):continue
		# A callback normally cannot run on a press, but a source button may
		# invalidate during delivery. Capture only a still-live original.
		if _available(candidate):
			_captured=weakref(candidate)
			_touch_index=event.index
			var forward: Variant=candidate.get_meta(DRAG_META) if candidate.has_meta(DRAG_META) else null
			_forward=forward if forward is Callable and (forward as Callable).is_valid() else Callable()
			_dragged=0.0
			if _forward.is_valid():_forward.call(event)
		else:
			if _actual_button(candidate):candidate.call("cancel_native_touch")
		return result
	return {"handled":false,"activated":false}

func cancel() -> void:
	var button: Object=_captured.get_ref() if _captured!=null else null
	# Clear router ownership before invoking the existing button API.
	_captured=null
	_touch_index=-1
	_forward=Callable()
	_dragged=0.0
	if _actual_button(button):button.call("cancel_native_touch")

static func _actual_button(value: Variant) -> bool:
	if not value is Node2D or not is_instance_valid(value) or value.is_queued_for_deletion():return false
	var script: Script=value.get_script()
	# An original CheckBox (source_checkbox extends source_button) is a button too.
	return script!=null and script.resource_path in [BUTTON_SCRIPT_PATH,CHECKBOX_SCRIPT_PATH] and value.has_method("handle_native_touch") and value.has_method("cancel_native_touch")

static func _available(value: Variant) -> bool:
	# The disabled state is a look (Cocos setBright): the button's own
	# _input_available decides (touchEnabled, callback, visibility).
	return _actual_button(value) and value.is_visible_in_tree() and value.call("_input_available")
