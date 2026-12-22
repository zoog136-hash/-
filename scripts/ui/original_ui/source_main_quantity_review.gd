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
##    caller's title and the chosen count: `counted(count)` (the caller's
##    sentence with the count, no "select an amount" instruction), or the
##    caller's body with the original count line under it. Its 확인 calls
##    `accept(count)` once with the count the box shows; 취소, the keypad's
##    취 소 and Esc call nothing. This follows the existing original popups:
##    after their keypad they ask again in a box that names item and count
##    (source_main_drop_popup: drop, deposit, withdraw, delete).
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
var _counted_text: Callable
## The box text of the chosen count (the review's last body).
var shown_body: String=""
var _chosen: bool=false
var _done: bool=false

## The original count line UITextData_Korean 12021 "{0} {1}개" (item, count).
const COUNT_DESC: int=12021
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")

static func count_line(item: String, count: int) -> String:
	var text: String=str(DEF.row("UITextData_Korean",COUNT_DESC).get("Description","")).strip_edges()
	if text.is_empty() or not text.contains("{1}"):text="{0} {1}개"
	return text.replace("{0}",item).replace("{1}",str(count)).strip_edges()

## The box body for `count`: the caller's counted text, else its body with
## the count line.
static func counted_body(body: String, counted: Callable, count: int) -> String:
	if counted.is_valid():return str(counted.call(count))
	return body+"\n"+count_line("",count)

func open(hud: Node, title: String, body: String, maximum: int, accept: Callable, counted: Callable=Callable()) -> Dictionary:
	name="TwilightConfirmation"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud=hud
	_controller=hud.get("original_main_ui_controller")
	_title=title
	_body=body
	_accept=accept
	_counted_text=counted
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
	shown_body=counted_body(_body,_counted_text,count)
	# Release the modal name before the review takes it.
	_finish("CompletedConfirmation")
	review=_hud.call("original_review",_title,shown_body,func(_confirmed: int) -> void:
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
	_counted_text=Callable()
	hide()
	name=final_name
	queue_free()

func _input(event: InputEvent) -> void:
	if keypad_open() and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		dismiss()
		get_viewport().set_input_as_handled()
