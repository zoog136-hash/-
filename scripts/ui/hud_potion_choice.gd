extends Control
## The HUD potion slot's choice (long press): the owned HP potions, the one in
## the slot marked; one its original level or class rule refuses is grey with
## that rule. A touch outside, 뒤로 or a choice closes it. The client's own
## list is not proven, so this is TWILIGHT's panel in the game's colours.
## The name puts it behind the HUD's usual modal guards.
const UI=preload("res://scripts/ui/renewal_theme.gd")
const TouchButton=preload("res://scripts/ui/native_touch_button.gd")
const IDENTITY=preload("res://scripts/ui/source523_item_identity.gd")
const ROW:=Vector2(340,50)
const MOST_HEIGHT:=330.0
var panel: PanelContainer

func open(world: Node, rows: Array, chosen: String) -> void:
	name="TwilightConfirmation"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index=250
	mouse_filter=Control.MOUSE_FILTER_STOP
	var host: Control=get_parent() as Control
	theme=host.theme if host!=null and host.theme!=null and host.theme.has_stylebox("panel",UI.CONFIRMATION_PANEL) else UI.make_theme()
	panel=PanelContainer.new()
	panel.theme_type_variation=UI.CONFIRMATION_PANEL
	panel.minimum_size_changed.connect(panel.reset_size)
	add_child(panel)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",6)
	panel.add_child(column)
	column.add_child(UI.section("물약 선택",18))
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var list:=VBoxContainer.new()
	list.add_theme_constant_override("separation",4)
	scroll.add_child(list)
	for row: Dictionary in rows:
		var refused: String=str(row.reason)
		var button: Button=UI.button("",Callable(),ROW)
		button.set_script(TouchButton)
		button.text="%s ×%d" % [IDENTITY.screen_text(str(row.name)),int(row.count)]
		if row.name==chosen:button.text+=" · 사용 중"
		if not refused.is_empty():button.text+="\n"+refused
		button.disabled=not refused.is_empty()
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text=true
		button.add_theme_constant_override("icon_max_width",36)
		button.icon=preload("res://scripts/ui/source523_image_assets.gd").describe_item_class(int(row.item_class_id)).get("texture") as Texture2D
		button.set_meta("potion",str(row.name))
		button.pressed.connect(func() -> void:
			if bool(world.call("select_hud_potion",str(row.name))):dismiss())
		list.add_child(button)
	var frame: Vector2=scroll.get_theme_stylebox("panel").get_minimum_size()
	scroll.custom_minimum_size=Vector2(ROW.x,minf(list.get_combined_minimum_size().y,MOST_HEIGHT))+frame

## Under the slot (the HUD's top left, so the panel stays on the screen).
func place(slot: Rect2) -> void:
	panel.position=Vector2(slot.position.x,slot.end.y+6.0)

func dismiss() -> void:
	hide()
	# Release the modal name at once (renewal_confirmation does the same).
	name="CompletedConfirmation"
	queue_free()

func _gui_input(event: InputEvent) -> void:
	if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
		accept_event()
		dismiss()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		dismiss()
		get_viewport().set_input_as_handled()
