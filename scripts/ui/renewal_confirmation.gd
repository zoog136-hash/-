extends Control

const UI = preload("res://scripts/ui/renewal_theme.gd")
const RELEASE_TEXT = preload("res://scripts/ui/release_text.gd")
var committed: bool = false
var confirm_button: Button
var cancel_button: Button
var quantity: SpinBox
var panel: PanelContainer
var callback: Callable
var previous_focus: Control

func configure(title: String, description: String, action: String, accept: Callable, maximum: int = 0) -> void:
	name = "TwilightConfirmation"
	# Release screens: no developer words in the title or the body lines.
	var shown_title: String = RELEASE_TEXT.line(title)
	title = shown_title if not shown_title.is_empty() else title.replace("TWILIGHT", "").strip_edges()
	description = RELEASE_TEXT.body(description)
	z_index = 400
	var host: Control = get_parent() as Control
	theme = host.theme if host != null and host.theme != null and host.theme.has_stylebox("panel",UI.CONFIRMATION_PANEL) else UI.make_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	callback = accept
	previous_focus = get_viewport().gui_get_focus_owner()
	var shade := ColorRect.new()
	shade.color = Color(0,0,0,.48)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = PanelContainer.new()
	panel.theme_type_variation = UI.CONFIRMATION_PANEL
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",16)
	panel.add_child(col)
	col.add_child(UI.label(title,19,UI.GOLD))
	col.add_child(HSeparator.new())
	var body := UI.label(description,14,UI.TEXT)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(body)
	if maximum > 0:
		quantity = SpinBox.new()
		quantity.name = "ConfirmationQuantity"
		quantity.min_value = 1
		quantity.max_value = maximum
		quantity.step = 1
		quantity.value = 1
		quantity.custom_minimum_size.y = 38
		col.add_child(quantity)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	cancel_button = UI.button("취소",dismiss,Vector2(130,42))
	cancel_button.set_script(preload("res://scripts/ui/native_touch_button.gd"))
	cancel_button.name = "CancelTransaction"
	cancel_button.theme_type_variation = UI.CANCEL_BUTTON
	row.add_child(cancel_button)
	confirm_button = UI.button(action,_accept,Vector2(130,42))
	confirm_button.set_script(preload("res://scripts/ui/native_touch_button.gd"))
	confirm_button.name = "ConfirmTransaction"
	row.add_child(confirm_button)
	get_viewport().size_changed.connect(_fit)
	call_deferred("_fit")
	cancel_button.grab_focus()

## As the original box's relabel: two answers, Escape gives neither.
func relabel(action: String, other: String, refused: Callable) -> void:
	confirm_button.text = action
	cancel_button.text = other
	cancel_button.pressed.connect(refused)

func _fit() -> void:
	panel.size = Vector2(minf(460,size.x-32),0)
	panel.position = (size-panel.size)*.5

func _accept() -> void:
	if committed: return
	committed = true
	confirm_button.disabled = true
	# A screen touch need not move keyboard focus out of the editor.
	if quantity != null and quantity.get_line_edit().has_focus():
		var typed: String=quantity.get_line_edit().text.strip_edges()
		if typed.is_valid_int():
			quantity.value=clampi(int(typed),int(quantity.min_value),int(quantity.max_value))
		else:
			quantity.apply()
	var count: int = int(quantity.value) if quantity != null else 1
	# Hide before the callback can replace the originating shop/warehouse view.
	hide()
	# Release the stable modal name before a quantity step opens its confirmation.
	name = "CompletedConfirmation"
	queue_free()
	if callback.is_valid(): callback.call(count)

func dismiss() -> void:
	if committed: return
	committed = true
	hide()
	name = "CancelledConfirmation"
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree(): previous_focus.grab_focus()
	queue_free()

func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		dismiss()
		get_viewport().set_input_as_handled()
