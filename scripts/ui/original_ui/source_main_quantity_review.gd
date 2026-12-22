extends Control
## Quantity confirmation of RenewalHUD.confirm_action (a maximum above 1) in
## the original 523 scenes, replacing the TWILIGHT dialog of
## renewal_confirmation.gd (SpinBox, 취소 / action button) while the original
## UI is in use:
## 1. the HUD's checked original keypad UI/CommonUi/Common_Calculator.csb
##    (source_main_drop_popup quantity mode, the same keypad the sell and card
##    fusion counts open through try_open_quantity): 0-9, MAX, ←, -/+,
##    취 소 / 확 인; the count stays between 1 and the caller's maximum, as the
##    SpinBox's min/max did;
## 2. then the HUD's checked UI/CommonUi/Common_MessageBox.csb review (the
##    plain confirmation's owner, source_main_awakening_review) with the
##    caller's title and body. Its 확인 calls `accept(count)` once; 취소, the
##    keypad's 취 소 and Esc call nothing.
## This node only holds the modal name "TwilightConfirmation" while the keypad
## is open; it draws nothing and takes no touches (the keypad carries its own
## full-screen DropModalArea).
var confirm_button: Control
var cancel_button: Control
var review: Control
var last_result: Dictionary={}
var _hud: Node
var _controller: Object
var _popup: RefCounted
var _accept: Callable
var _title: String=""
var _body: String=""
var _chosen: bool=false
var _done: bool=false

func open(hud: Node, title: String, body: String, maximum: int, accept: Callable) -> Dictionary:
	name="TwilightConfirmation"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud=hud
	_controller=hud.get("original_main_ui_controller")
	_title=title
	_body=body
	_accept=accept
	if not is_instance_valid(_controller) or not _controller.has_method("try_open_quantity"):
		last_result={"ok":false,"handled":false,"code":"source_quantity_review_unavailable"}
		return last_result
	if maximum<2:
		last_result={"ok":false,"handled":false,"code":"source_quantity_review_input_invalid"}
		return last_result
	# An open keypad belongs to another flow; never take it over.
	if _controller.drop_confirm_is_open():
		last_result={"ok":false,"handled":false,"code":"source_quantity_popup_busy"}
		return last_result
	last_result=_controller.try_open_quantity(maximum,Callable(self,"_counted"))
	if not last_result.get("handled",false) or not _controller.drop_confirm_is_open():
		if last_result.get("handled",false):last_result={"ok":false,"handled":false,"code":"source_quantity_popup_not_open"}
		return last_result
	_popup=_controller.drop_confirm_popup()
	_popup.closed.connect(_keypad_closed,CONNECT_ONE_SHOT)
	return last_result

## True while the keypad of this confirmation is on screen.
func keypad_open() -> bool:
	return not _done and not _chosen and _popup!=null and _popup.is_open()

func _keypad_closed() -> void:
	# 확 인 closes the keypad before it reports the count.
	call_deferred("_after_keypad")

func _after_keypad() -> void:
	if not _chosen:dismiss()

func _counted(count: int) -> void:
	if _done:return
	_chosen=true
	var apply: Callable=_accept
	# Release the modal name before the review takes it.
	_finish("CompletedConfirmation")
	review=_hud.call("original_review",_title,_body,func(_confirmed: int) -> void:
		if apply.is_valid():apply.call(count))
	if review==null and _hud.has_method("_report_original_window_unavailable"):
		_hud.call("_report_original_window_unavailable",_title,{"ok":false,"code":"source_action_review_unavailable"})

func dismiss() -> void:
	if _done:return
	if not _chosen and _popup!=null and _popup.is_open():_controller.close_drop_confirm()
	_finish("CancelledConfirmation")

func _finish(final_name: String) -> void:
	_done=true
	_accept=Callable()
	hide()
	name=final_name
	queue_free()

func _input(event: InputEvent) -> void:
	if keypad_open() and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		dismiss()
		get_viewport().set_input_as_handled()
