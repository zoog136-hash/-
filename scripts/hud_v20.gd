extends "res://scripts/hud.gd"

signal ain_item_requested(item_name: String)

const LineageSideUI = preload("res://scripts/ui/lineage_side_ui.gd")
const LineageInventoryUI = preload("res://scripts/ui/lineage_inventory_ui.gd")
const SourceClassImages = preload("res://scripts/ui/source523_class_images.gd")

# V20 gameplay HUD overlay inspired by classic mobile MMORPG layouts.
# Keeps the V19 catalog/inventory/map panels and replaces only the always-visible combat HUD.

var v20_layer: Control
var v20_portrait: TextureRect
var _source_class_portrait_key: Dictionary = {}
var _source_class_portrait_ready: bool = false
var v20_level_badge: Label
var v20_hp_text: Label
var v20_mp_text: Label
var v20_stat_text: Label
var v20_map_name: Label
var v20_potion_count: Label
var v20_potion_button: Button
var _potion_long_pressed: bool = false
var _potion_press_serial: int = 0
var _v20_potion_item_class: int = 0
var _v20_potion_icon_shown: int = -1
var hud_potion_choice: PopupPanel
var _v20_potion_icon_revision: int = -1
var v20_leaf_count: Label
var v20_leaf_button: Button
var v20_ain_panel: PanelContainer
## The leaf's information is open: the original balloon reads it; the panel
## above shows only while no original balloon is mounted.
var v20_ain_open: bool = false
var v20_ain_status: Label
var v20_ain_info: Label
var v20_ain_item_buttons: Dictionary = {}
var v20_ain_state: Dictionary = {}
var v20_quick_item_buttons: Dictionary = {}
var v20_auto_button: Button
var v20_target_name: Label
var v20_target_hp: ProgressBar
var v20_target_panel: PanelContainer
var v20_status_name: Label
var v20_skill_container: HBoxContainer
var v20_self_button: Button
var v20_quickslot_buttons: Array[Button] = []
var lineage_side_ui: TwilightSideUI
var lineage_inventory_ui: TwilightInventoryUI

const V20_CLASS_SHEETS: Array[String] = [
	"",
	"",
	"",
	""
]

func _ready() -> void:
	super._ready()
	_build_v20_gameplay_hud()

func _build_v20_gameplay_hud() -> void:
	# Hide only the old always-visible HUD. The modal panels remain intact.
	$Root/TopLeft.visible = false
	$Root/TopRight.visible = false
	$Root/MapLabel.visible = false
	$Root/TargetPanel.visible = false
	$Root/RightControls.visible = false
	$Root/ExpBar.visible = false
	$Root/MessageLabel.visible = false
	$Root/LogPanel.visible = false

	# Joystick is still the real input control, just moved to match the reference layout.
	joystick.offset_left = 30.0
	joystick.offset_top = -198.0
	joystick.offset_right = 198.0
	joystick.offset_bottom = -30.0
	joystick.z_index = 40
	inventory_panel.z_index = 120
	map_panel.z_index = 120
	menu_panel.z_index = 120

	v20_layer = Control.new()
	v20_layer.name = "V20GameplayHUD"
	v20_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	v20_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v20_layer.z_index = 35
	$Root.add_child(v20_layer)
	$Root.move_child(v20_layer, 0)

	_build_v20_status()
	_build_ain_window()
	_build_v20_buffs()
	_build_v20_top_menu()
	_build_v20_target()
	_build_v20_right_controls()
	_build_v20_bottom_bar()
	_build_v20_message_and_log()
	_build_lineage_side_ui()
	_build_lineage_inventory_ui()

	_update_v20_portrait(0)
	set_quick_items({})

func _build_lineage_side_ui() -> void:
	lineage_side_ui = LineageSideUI.new() as TwilightSideUI
	lineage_side_ui.name = "LineageSideUI"
	lineage_side_ui.action_requested.connect(_on_lineage_side_action)
	lineage_side_ui.stat_increase_requested.connect(func(stat_name: String) -> void: stat_increase_requested.emit(stat_name))
	$Root.add_child(lineage_side_ui)
	lineage_side_ui.set_character_state(character_state)

func _build_lineage_inventory_ui() -> void:
	lineage_inventory_ui = LineageInventoryUI.new() as TwilightInventoryUI
	lineage_inventory_ui.name = "LineageInventoryUI"
	lineage_inventory_ui.item_activate_requested.connect(func(item_name: String) -> void: inventory_item_activated.emit(item_name))
	lineage_inventory_ui.quickslot_requested.connect(_register_inventory_quickslot)
	$Root.add_child(lineage_inventory_ui)
	lineage_inventory_ui.set_catalog_data(catalog_data, item_image_index)
	lineage_inventory_ui.set_character_state(character_state)

func _register_inventory_quickslot(reference: String) -> void:
	_open_quickslot_picker("item", reference, preload("res://scripts/ui/source523_item_identity.gd").plain_text(reference))

func toggle_inventory() -> void:
	var target: bool = true
	if lineage_inventory_ui != null and lineage_inventory_ui.inventory_panel != null:
		target = not lineage_inventory_ui.inventory_panel.visible
	_hide_aux_panels()
	if lineage_side_ui != null:
		lineage_side_ui.hide_all()
	if lineage_inventory_ui != null:
		if target:
			lineage_inventory_ui.show_inventory()
		else:
			lineage_inventory_ui.hide_inventory()

func refresh_inventory(inventory_value: Dictionary) -> void:
	# The base list lives in the v1 InventoryPanel, which this HUD never shows
	# (toggle_inventory below opens the lineage bag). Rebuilding it anyway
	# created a row, buttons and an icon load per item on every bag open:
	# ~100 ms with 250 items. Keep it current only if it is actually visible.
	if inventory_panel.visible:
		super.refresh_inventory(inventory_value)
	if lineage_inventory_ui != null:
		lineage_inventory_ui.set_inventory(inventory_value)

func set_catalog_data(value: Dictionary, image_index: Dictionary) -> void:
	super.set_catalog_data(value, image_index)
	if lineage_inventory_ui != null:
		lineage_inventory_ui.set_catalog_data(value, image_index)

func toggle_menu() -> void:
	if lineage_inventory_ui != null:
		lineage_inventory_ui.hide_inventory()
	_hide_aux_panels()
	if lineage_side_ui != null:
		lineage_side_ui.toggle_menu()

func open_character() -> void:
	if lineage_inventory_ui != null:
		lineage_inventory_ui.hide_inventory()
	_hide_aux_panels()
	if lineage_side_ui != null:
		lineage_side_ui.show_character(character_state)

func _on_lineage_side_action(action_id: String) -> void:
	if lineage_side_ui != null and action_id != "character":
		lineage_side_ui.hide_all()
	match action_id:
		"shop":
			open_shop()
		"inventory":
			inventory_pressed.emit()
		"skills":
			open_skills()
		"character":
			open_character()
		"transform":
			open_catalog("변신")
		"doll":
			open_catalog("마법인형")
		"relic":
			open_catalog("성물")
		"itemdb":
			open_catalog("아이템")
		"map":
			map_pressed.emit()
		"craft":
			_open_utility_panel("제작")
			_utility_add_text("[font_size=20][b]제작[/b][/font_size]\n제작 시스템 연결을 위한 메뉴 자리입니다. 기존 게임 데이터와 연결하기 전까지 UI만 활성화합니다.")
		"macro":
			open_macro_info()
		"save":
			save_pressed.emit()
		"load":
			load_pressed.emit()
		"settings":
			open_settings_info()
		_:
			pass

func _panel_style(alpha: float = 0.88, radius: int = 6, border: Color = Color(0.52, 0.40, 0.22, 0.95)) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.025, 0.022, alpha)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = border
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	return style

func _button_style(alpha: float = 0.84, radius: int = 7) -> StyleBoxFlat:
	var style: StyleBoxFlat = _panel_style(alpha, radius, Color(0.45, 0.36, 0.22, 0.9))
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style

func _round_button_style(alpha: float, radius: int, border: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.025, 0.025, alpha)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = border
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	return style

func _bar_background() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.035, 0.035, 0.92)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.12, 0.12, 0.12, 1.0)
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	return style

func _bar_fill(color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_left = 2
	style.corner_radius_bottom_right = 2
	return style

func _place(control: Control, left: float, top: float, right: float, bottom: float) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom

func _load_texture(path: String) -> Texture2D:
	# Retired res://assets/ pictures are never read, even if an older install has them.
	if path != "" and preload("res://scripts/resources/retired_assets.gd").usable(path):
		return load(path) as Texture2D
	return null

func _make_icon_button(parent: Control, path: String, text_value: String, rect: Rect2, font_size: int = 13) -> Button:
	var button: Button = Button.new()
	button.text = text_value
	button.icon = _load_texture(path)
	button.expand_icon = true
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color(0.94, 0.87, 0.72, 1.0))
	button.add_theme_stylebox_override("normal", _button_style())
	button.add_theme_stylebox_override("hover", _button_style(0.96))
	button.add_theme_stylebox_override("pressed", _button_style(1.0))
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	_place(button, rect.position.x, rect.position.y, rect.end.x, rect.end.y)
	parent.add_child(button)
	return button

func _build_v20_status() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "StatusPanel"
	panel.add_theme_stylebox_override("panel", _panel_style(0.91, 5))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(panel, 10.0, 8.0, 370.0, 114.0)
	v20_layer.add_child(panel)

	var content: Control = Control.new()
	content.custom_minimum_size = Vector2(360.0, 106.0)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(content)

	var portrait_frame: PanelContainer = PanelContainer.new()
	portrait_frame.add_theme_stylebox_override("panel", _round_button_style(0.96, 42, Color(0.62, 0.48, 0.24, 1.0)))
	portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(portrait_frame, 6.0, 5.0, 92.0, 99.0)
	content.add_child(portrait_frame)

	v20_portrait = TextureRect.new()
	v20_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	v20_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	v20_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_frame.add_child(v20_portrait)

	v20_level_badge = Label.new()
	v20_level_badge.text = "35"
	v20_level_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v20_level_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v20_level_badge.add_theme_font_size_override("font_size", 15)
	v20_level_badge.add_theme_color_override("font_color", Color(1.0, 0.90, 0.68, 1.0))
	v20_level_badge.add_theme_color_override("font_outline_color", Color.BLACK)
	v20_level_badge.add_theme_constant_override("outline_size", 3)
	_place(v20_level_badge, 66.0, 72.0, 96.0, 100.0)
	content.add_child(v20_level_badge)

	v20_status_name = Label.new()
	v20_status_name.text = "황혼의 기사"
	v20_status_name.add_theme_font_size_override("font_size", 18)
	v20_status_name.add_theme_color_override("font_color", Color(0.96, 0.91, 0.80, 1.0))
	v20_status_name.add_theme_color_override("font_outline_color", Color.BLACK)
	v20_status_name.add_theme_constant_override("outline_size", 3)
	_place(v20_status_name, 101.0, 7.0, 349.0, 31.0)
	content.add_child(v20_status_name)
	player_label = v20_status_name

	var hp: ProgressBar = ProgressBar.new()
	hp.show_percentage = false
	hp.add_theme_stylebox_override("background", _bar_background())
	hp.add_theme_stylebox_override("fill", _bar_fill(Color(0.72, 0.04, 0.035, 1.0)))
	_place(hp, 101.0, 33.0, 347.0, 51.0)
	content.add_child(hp)
	hp_bar = hp

	v20_hp_text = Label.new()
	v20_hp_text.text = "1832 / 1832"
	v20_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v20_hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v20_hp_text.add_theme_font_size_override("font_size", 13)
	v20_hp_text.add_theme_color_override("font_color", Color.WHITE)
	v20_hp_text.add_theme_color_override("font_outline_color", Color.BLACK)
	v20_hp_text.add_theme_constant_override("outline_size", 2)
	_place(v20_hp_text, 101.0, 32.0, 347.0, 52.0)
	content.add_child(v20_hp_text)

	var mp: ProgressBar = ProgressBar.new()
	mp.show_percentage = false
	mp.add_theme_stylebox_override("background", _bar_background())
	mp.add_theme_stylebox_override("fill", _bar_fill(Color(0.04, 0.26, 0.72, 1.0)))
	_place(mp, 101.0, 55.0, 347.0, 72.0)
	content.add_child(mp)
	mp_bar = mp

	v20_mp_text = Label.new()
	v20_mp_text.text = "315 / 375"
	v20_mp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v20_mp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v20_mp_text.add_theme_font_size_override("font_size", 12)
	v20_mp_text.add_theme_color_override("font_color", Color.WHITE)
	v20_mp_text.add_theme_color_override("font_outline_color", Color.BLACK)
	v20_mp_text.add_theme_constant_override("outline_size", 2)
	_place(v20_mp_text, 101.0, 54.0, 347.0, 73.0)
	content.add_child(v20_mp_text)

	v20_stat_text = Label.new()
	v20_stat_text.text = "⚔ 42    ◈ 19    ✦ 24    ⚡ 5"
	v20_stat_text.add_theme_font_size_override("font_size", 14)
	v20_stat_text.add_theme_color_override("font_color", Color(0.90, 0.83, 0.67, 1.0))
	_place(v20_stat_text, 101.0, 78.0, 349.0, 100.0)
	content.add_child(v20_stat_text)

	# The portrait itself is the character/status shortcut.
	var portrait_button: Button = Button.new()
	portrait_button.name = "CharacterShortcut"
	portrait_button.flat = true
	portrait_button.tooltip_text = "캐릭터 / 장비 / 스탯"
	portrait_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_place(portrait_button, 6.0, 5.0, 92.0, 99.0)
	portrait_button.pressed.connect(open_character)
	content.add_child(portrait_button)

	gold_label = Label.new()
	gold_label.visible = false
	content.add_child(gold_label)

	# Two immediate-use item slots next to the status block.
	var red: Button = _make_icon_button(v20_layer, "", "", Rect2(380.0, 15.0, 58.0, 66.0), 12)
	red.pressed.connect(func() -> void:
		if _potion_long_pressed: _potion_long_pressed = false; return
		potion_pressed.emit())
	# 길게 누르기: 슬롯에 넣을 체력 회복 물약 선택 (원본 HUD 물약 슬롯).
	red.button_down.connect(func() -> void:
		_potion_press_serial += 1
		var serial: int = _potion_press_serial
		get_tree().create_timer(0.45).timeout.connect(func() -> void:
			if serial == _potion_press_serial and is_instance_valid(red) and red.button_pressed:
				_potion_long_pressed = true
				open_hud_potion_choice()))
	red.button_up.connect(func() -> void: _potion_press_serial += 1)
	v20_potion_button = red
	v20_potion_count = Label.new()
	v20_potion_count.text = "100"
	v20_potion_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v20_potion_count.add_theme_font_size_override("font_size", 14)
	v20_potion_count.add_theme_color_override("font_color", Color(0.98, 0.90, 0.72, 1.0))
	v20_potion_count.add_theme_color_override("font_outline_color", Color.BLACK)
	v20_potion_count.add_theme_constant_override("outline_size", 3)
	_place(v20_potion_count, 380.0, 61.0, 436.0, 82.0)
	v20_layer.add_child(v20_potion_count)

	var leaf: Button = _make_icon_button(v20_layer, "", "", Rect2(442.0, 15.0, 58.0, 66.0), 12)
	v20_leaf_button = leaf
	leaf.name = "AinhasadLeaf"
	leaf.tooltip_text = "아인하사드의 축복 · 눌러서 상세 정보와 충전 아이템 보기"
	leaf.pressed.connect(_toggle_ain_window)
	v20_leaf_count = Label.new()
	v20_leaf_count.text = "200"
	v20_leaf_count.name = "AinhasadCount"
	v20_leaf_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v20_leaf_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v20_leaf_count.add_theme_font_size_override("font_size", 14)
	v20_leaf_count.add_theme_color_override("font_color", Color(0.98, 0.90, 0.72, 1.0))
	v20_leaf_count.add_theme_color_override("font_outline_color", Color.BLACK)
	v20_leaf_count.add_theme_constant_override("outline_size", 3)
	_place(v20_leaf_count, 442.0, 61.0, 498.0, 82.0)
	v20_layer.add_child(v20_leaf_count)

func _build_ain_window() -> void:
	v20_ain_panel = PanelContainer.new()
	v20_ain_panel.name = "AinhasadDetail"
	v20_ain_panel.add_theme_stylebox_override("panel", _panel_style(0.98, 6, Color(0.71, 0.56, 0.25, 1.0)))
	_place(v20_ain_panel, 442.0, 88.0, 810.0, 569.0)
	v20_ain_panel.z_index = 160
	v20_ain_panel.visible = false
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	v20_ain_panel.add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)
	var title: Label = Label.new()
	title.text = "아인하사드의 축복"
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color("eace87"))
	column.add_child(title)
	v20_ain_status = Label.new()
	v20_ain_status.name = "AinhasadStage"
	v20_ain_status.add_theme_font_size_override("font_size", 16)
	column.add_child(v20_ain_status)
	v20_ain_info = Label.new()
	v20_ain_info.name = "AinhasadEffects"
	v20_ain_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v20_ain_info.custom_minimum_size = Vector2(325.0, 80.0)
	v20_ain_info.add_theme_font_size_override("font_size", 13)
	column.add_child(v20_ain_info)
	var section: Label = Label.new()
	section.text = "보유 충전 아이템  ·  누르면 사용"
	section.add_theme_font_size_override("font_size", 13)
	column.add_child(section)
	for item_name: String in ["드래곤의 용옥"]:
		var item_button: Button = Button.new()
		item_button.name = "Use_" + item_name
		item_button.text = item_name
		item_button.custom_minimum_size = Vector2(320.0, 27.0)
		item_button.add_theme_font_size_override("font_size", 12)
		item_button.pressed.connect(func() -> void: ain_item_requested.emit(item_name))
		column.add_child(item_button)
		v20_ain_item_buttons[item_name] = item_button
	var close: Button = Button.new()
	close.text = "닫기"
	close.pressed.connect(_toggle_ain_window)
	column.add_child(close)
	$Root.add_child(v20_ain_panel)

func _toggle_ain_window() -> void:
	if v20_ain_panel == null:
		return
	v20_ain_open = not v20_ain_open
	var original: Variant = get("original_main_ui_controller")
	v20_ain_panel.visible = v20_ain_open and not (is_instance_valid(original) and original.has_method("source_blessing_balloon_ready") and original.source_blessing_balloon_ready())

func set_ain_state(value: Dictionary, inventory: Dictionary) -> void:
	v20_ain_state = value.duplicate(true)
	var owner_level: Variant = get_parent().get("level") if get_parent() != null else null
	if owner_level is int: v20_ain_state["item_charge_bonus_pct"] = TwilightAinhasadService.charge_multiplier_percent(owner_level) - 100
	var remaining: int = maxi(0, int(value.get("blessing", 200)))
	# Benefit stage from the owner (original EinasadLevel when installed).
	var stage: int = int(value.get("stage", 2 if remaining > 200 else (1 if remaining > 0 else 0)))
	var stage_color: Color = Color("d9ad45") if stage >= 2 else (Color("68d77b") if stage == 1 else Color("a1a6a8"))
	if v20_leaf_count != null:
		v20_leaf_count.text = str(remaining)
		v20_leaf_count.add_theme_color_override("font_color", stage_color)
	if v20_leaf_button != null:
		v20_leaf_button.modulate = stage_color
		v20_leaf_button.tooltip_text = "축복 %d · 경험치 %d%% · 아데나 %d%%" % [
			remaining, int(float(value.get("exp_rate", 1.0)) * 100.0), int(float(value.get("adena_rate", 1.0)) * 100.0)]
	if v20_ain_status == null:
		return
	var phase: String = "황금 축복" if stage >= 2 else ("녹색 축복" if stage == 1 else "축복 없음")
	v20_ain_status.text = "%s · %d" % [phase, remaining]
	v20_ain_status.add_theme_color_override("font_color", stage_color)
	var remaining_orb: int = maxi(0, int(value.get("dragon_orb_remaining", 0)))
	var orb_text: String = "%d일 %d시간" % [int(remaining_orb / 86400), int((remaining_orb % 86400) / 3600)] if remaining_orb > 0 else "비활성"
	var regen_text: String = "200 미만 자연회복 · %d초 후 +1" % int(value.get("next_regen_seconds", 0)) if remaining < 200 else "자연회복 상한 200"
	# The tuning note is for debug/dev builds only (release: no developer words).
	v20_ain_info.text = "경험치 획득 %d%%  |  아데나 획득 %d%%\n축복 소모량 감소 %.1f%%\n드래곤의 보호: %s\n%s%s" % [
		int(float(value.get("exp_rate", 1.0)) * 100.0), int(float(value.get("adena_rate", 1.0)) * 100.0),
		float(value.get("blessing_reduction_pct", 0.0)), orb_text, regen_text,
		"\n※ 기본 축복 소모량은 TWILIGHT 조정값" if preload("res://scripts/boot/build_flags.gd").developer_ui() else ""]
	for item_name: String in v20_ain_item_buttons:
		var button: Button = v20_ain_item_buttons[item_name] as Button
		var held: int = int(inventory.get(str(value.get("orb_item_key", "")), 0)) if not str(value.get("orb_item_key", "")).is_empty() else 0
		button.text = "%s · 보유 %d" % [item_name, held]
		button.disabled = held <= 0 or (item_name == "드래곤의 용옥" and remaining_orb > 0)

func _build_v20_buffs() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(0.80, 4))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(panel, 10.0, 121.0, 305.0, 166.0)
	v20_layer.add_child(panel)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	panel.add_child(row)
	var title: Label = Label.new()
	title.text = "Buff"
	title.custom_minimum_size = Vector2(52.0, 38.0)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.84, 0.80, 0.70, 1.0))
	row.add_child(title)
	for path: String in ["", "", "", ""]:
		var slot: TextureRect = TextureRect.new()
		slot.custom_minimum_size = Vector2(48.0, 38.0)
		slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot.texture = _load_texture(path)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(slot)

func _build_v20_top_menu() -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(0.89, 5))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(panel, 826.0, 8.0, 1272.0, 90.0)
	v20_layer.add_child(panel)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	panel.add_child(row)
	var shop: Button = _top_menu_button("", "상점")
	shop.pressed.connect(open_shop)
	row.add_child(shop)
	var bag: Button = _top_menu_button("", "가방")
	bag.pressed.connect(func() -> void: inventory_pressed.emit())
	row.add_child(bag)
	var skill: Button = _top_menu_button("", "스킬")
	skill.pressed.connect(open_skills)
	row.add_child(skill)
	var menu: Button = _top_menu_button("", "메뉴")
	menu.pressed.connect(func() -> void: menu_pressed.emit())
	row.add_child(menu)

func _top_menu_button(path: String, label_text: String) -> Button:
	var button: Button = Button.new()
	button.custom_minimum_size = Vector2(82.0, 72.0)
	button.text = label_text
	button.icon = _load_texture(path)
	button.expand_icon = true
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", Color(0.92, 0.84, 0.69, 1.0))
	button.add_theme_stylebox_override("normal", _button_style(0.25, 3))
	button.add_theme_stylebox_override("hover", _button_style(0.55, 3))
	button.add_theme_stylebox_override("pressed", _button_style(0.75, 3))
	return button

func _build_v20_target() -> void:
	v20_target_panel = PanelContainer.new()
	v20_target_panel.add_theme_stylebox_override("panel", _panel_style(0.84, 4, Color(0.55, 0.28, 0.19, 0.95)))
	v20_target_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(v20_target_panel, 468.0, 58.0, 812.0, 108.0)
	v20_layer.add_child(v20_target_panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	v20_target_panel.add_child(box)
	v20_target_name = Label.new()
	v20_target_name.text = "대상"
	v20_target_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v20_target_name.add_theme_font_size_override("font_size", 15)
	v20_target_name.add_theme_color_override("font_color", Color(0.96, 0.86, 0.72, 1.0))
	box.add_child(v20_target_name)
	v20_target_hp = ProgressBar.new()
	v20_target_hp.custom_minimum_size = Vector2(330.0, 12.0)
	v20_target_hp.show_percentage = false
	v20_target_hp.add_theme_stylebox_override("background", _bar_background())
	v20_target_hp.add_theme_stylebox_override("fill", _bar_fill(Color(0.70, 0.05, 0.04, 1.0)))
	box.add_child(v20_target_hp)
	v20_target_panel.visible = false
	target_panel = v20_target_panel
	target_label = v20_target_name
	target_hp = v20_target_hp

	var map_panel_small: PanelContainer = PanelContainer.new()
	map_panel_small.add_theme_stylebox_override("panel", _panel_style(0.68, 4))
	map_panel_small.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(map_panel_small, 510.0, 10.0, 770.0, 44.0)
	v20_layer.add_child(map_panel_small)
	v20_map_name = Label.new()
	v20_map_name.text = "아덴 월드"
	v20_map_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v20_map_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v20_map_name.add_theme_font_size_override("font_size", 15)
	v20_map_name.add_theme_color_override("font_color", Color(0.94, 0.87, 0.72, 1.0))
	map_panel_small.add_child(v20_map_name)

func _build_v20_right_controls() -> void:
	v20_self_button = Button.new()
	v20_self_button.text = "SELF"
	v20_self_button.toggle_mode = true
	v20_self_button.button_pressed = false
	v20_self_button.tooltip_text = "ON: 수동 SELF 모드 / OFF: 퀵슬롯 버프 자동 재사용"
	v20_self_button.add_theme_font_size_override("font_size", 16)
	v20_self_button.add_theme_color_override("font_color", Color(0.94, 0.90, 0.82, 1.0))
	v20_self_button.add_theme_stylebox_override("normal", _round_button_style(0.68, 38, Color(0.75, 0.72, 0.61, 0.9)))
	v20_self_button.add_theme_stylebox_override("pressed", _round_button_style(0.92, 38, Color(0.96, 0.82, 0.45, 1.0)))
	_place(v20_self_button, 1035.0, 367.0, 1109.0, 441.0)
	v20_self_button.mouse_filter = Control.MOUSE_FILTER_STOP
	v20_self_button.pressed.connect(_toggle_self_mode)
	v20_layer.add_child(v20_self_button)

	var target_button: Button = Button.new()
	target_button.text = "대상"
	target_button.icon = _load_texture("")
	target_button.expand_icon = true
	target_button.add_theme_font_size_override("font_size", 13)
	target_button.add_theme_color_override("font_color", Color(0.94, 0.90, 0.82, 1.0))
	target_button.add_theme_stylebox_override("normal", _round_button_style(0.68, 38, Color(0.75, 0.72, 0.61, 0.9)))
	target_button.add_theme_stylebox_override("pressed", _round_button_style(0.92, 38, Color(0.96, 0.82, 0.45, 1.0)))
	_place(target_button, 1148.0, 390.0, 1222.0, 464.0)
	target_button.mouse_filter = Control.MOUSE_FILTER_STOP
	target_button.pressed.connect(func() -> void: target_pressed.emit())
	v20_layer.add_child(target_button)

	v20_auto_button = Button.new()
	v20_auto_button.text = "AUTO"
	v20_auto_button.add_theme_font_size_override("font_size", 16)
	v20_auto_button.add_theme_color_override("font_color", Color(0.95, 0.88, 0.70, 1.0))
	v20_auto_button.add_theme_stylebox_override("normal", _round_button_style(0.70, 43, Color(0.65, 0.58, 0.42, 0.95)))
	v20_auto_button.add_theme_stylebox_override("pressed", _round_button_style(0.96, 43, Color(0.95, 0.76, 0.29, 1.0)))
	_place(v20_auto_button, 1012.0, 492.0, 1098.0, 578.0)
	v20_auto_button.mouse_filter = Control.MOUSE_FILTER_STOP
	v20_auto_button.pressed.connect(func() -> void: auto_pressed.emit())
	v20_layer.add_child(v20_auto_button)
	auto_button = v20_auto_button

	var attack: Button = Button.new()
	attack.text = "공격"
	attack.icon = _load_texture("")
	attack.expand_icon = true
	attack.add_theme_font_size_override("font_size", 15)
	attack.add_theme_color_override("font_color", Color(1.0, 0.91, 0.76, 1.0))
	attack.add_theme_stylebox_override("normal", _round_button_style(0.76, 55, Color(0.72, 0.62, 0.45, 0.98)))
	attack.add_theme_stylebox_override("pressed", _round_button_style(1.0, 55, Color(1.0, 0.74, 0.26, 1.0)))
	_place(attack, 1112.0, 485.0, 1224.0, 597.0)
	attack.mouse_filter = Control.MOUSE_FILTER_STOP
	attack.pressed.connect(func() -> void: attack_pressed.emit())
	v20_layer.add_child(attack)

func _toggle_self_mode() -> void:
	if v20_self_button == null:
		return
	var enabled: bool = v20_self_button.button_pressed
	v20_self_button.text = "SELF\nON" if enabled else "SELF"
	self_mode_changed.emit(enabled)
	if enabled:
		show_message("SELF ON · 버프 자동 재사용 OFF")
	else:
		show_message("SELF OFF · 버프 자동 재사용 ON")

func _build_v20_bottom_bar() -> void:
	# EXP panel bottom-left.
	var exp_panel: PanelContainer = PanelContainer.new()
	exp_panel.add_theme_stylebox_override("panel", _panel_style(0.82, 6))
	exp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(exp_panel, 8.0, 676.0, 248.0, 718.0)
	v20_layer.add_child(exp_panel)
	var exp_box: VBoxContainer = VBoxContainer.new()
	exp_box.add_theme_constant_override("separation", 1)
	exp_panel.add_child(exp_box)
	var exp_title: Label = Label.new()
	exp_title.text = "EXP"
	exp_title.add_theme_font_size_override("font_size", 13)
	exp_title.add_theme_color_override("font_color", Color(0.90, 0.84, 0.71, 1.0))
	exp_box.add_child(exp_title)
	var experience_bar: ProgressBar = ProgressBar.new()
	experience_bar.custom_minimum_size = Vector2(226.0, 11.0)
	experience_bar.show_percentage = false
	experience_bar.add_theme_stylebox_override("background", _bar_background())
	experience_bar.add_theme_stylebox_override("fill", _bar_fill(Color(0.95, 0.60, 0.12, 1.0)))
	exp_box.add_child(experience_bar)
	exp_bar = experience_bar

	# System buttons.
	var sys_panel: PanelContainer = PanelContainer.new()
	sys_panel.add_theme_stylebox_override("panel", _panel_style(0.82, 5))
	sys_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(sys_panel, 257.0, 654.0, 430.0, 718.0)
	v20_layer.add_child(sys_panel)
	var sys: HBoxContainer = HBoxContainer.new()
	sys.add_theme_constant_override("separation", 4)
	sys_panel.add_child(sys)
	for data: Array in [
		["", "매크로"],
		["", "설정"]
	]:
		var button: Button = Button.new()
		button.custom_minimum_size = Vector2(52.0, 58.0)
		button.text = str(data[1])
		button.icon = _load_texture(str(data[0]))
		button.expand_icon = true
		button.add_theme_font_size_override("font_size", 10)
		button.add_theme_stylebox_override("normal", _button_style(0.20, 3))
		button.add_theme_stylebox_override("pressed", _button_style(0.65, 3))
		button.pressed.connect(_show_named_system_message.bind(str(data[1])))
		sys.add_child(button)

	# Unified 8-slot bar for both skills and consumables.
	var quick_panel: PanelContainer = PanelContainer.new()
	quick_panel.add_theme_stylebox_override("panel", _panel_style(0.86, 5))
	quick_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Lowered slightly compared with the previous bar.
	_place(quick_panel, 446.0, 648.0, 1268.0, 718.0)
	v20_layer.add_child(quick_panel)
	v20_skill_container = HBoxContainer.new()
	v20_skill_container.add_theme_constant_override("separation", 4)
	quick_panel.add_child(v20_skill_container)
	v20_quickslot_buttons.clear()
	for index: int in range(8):
		var slot: Button = Button.new()
		slot.custom_minimum_size = Vector2(98.0, 64.0)
		slot.text = str(index + 1)
		slot.tooltip_text = "%d번 퀵슬롯 · 스킬/소모품 등록 가능" % (index + 1)
		slot.add_theme_font_size_override("font_size", 9)
		slot.add_theme_stylebox_override("normal", _button_style(0.92, 4))
		slot.add_theme_stylebox_override("pressed", _button_style(1.0, 4))
		slot.pressed.connect(_emit_quickslot.bind(index))
		v20_skill_container.add_child(slot)
		v20_quickslot_buttons.append(slot)

func _emit_quickslot(slot_index: int) -> void:
	quickslot_pressed.emit(slot_index)

func _build_v20_message_and_log() -> void:
	var message: Label = Label.new()
	message.text = ""
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_font_size_override("font_size", 18)
	message.add_theme_color_override("font_color", Color(1.0, 0.88, 0.58, 1.0))
	message.add_theme_color_override("font_outline_color", Color.BLACK)
	message.add_theme_constant_override("outline_size", 4)
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(message, 330.0, 552.0, 930.0, 582.0)
	v20_layer.add_child(message)
	message_label = message

	var log_panel_new: PanelContainer = PanelContainer.new()
	log_panel_new.add_theme_stylebox_override("panel", _panel_style(0.54, 3, Color(0.20, 0.18, 0.14, 0.62)))
	log_panel_new.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(log_panel_new, 350.0, 585.0, 690.0, 635.0)
	v20_layer.add_child(log_panel_new)
	var log_new: RichTextLabel = RichTextLabel.new()
	log_new.bbcode_enabled = true
	log_new.scroll_active = false
	log_new.fit_content = true
	log_new.add_theme_font_size_override("normal_font_size", 11)
	log_new.add_theme_color_override("default_color", Color(0.94, 0.92, 0.85, 0.92))
	log_panel_new.add_child(log_new)
	log_label = log_new

func _show_named_system_message(label_text: String) -> void:
	match label_text:
		"매크로":
			open_macro_info()
		"설정":
			open_settings_info()
		_:
			show_message("%s 기능" % label_text)

func set_job_skillbar(skills_value: Array) -> void:
	# Backward-compatible fallback. World now owns the configurable quickslots.
	if quickslot_entries.is_empty() and not skills_value.is_empty():
		var seeded: Array = []
		for index: int in range(mini(8, skills_value.size())):
			var skill: Dictionary = skills_value[index] as Dictionary
			seeded.append({"kind":"skill", "id":str(skill.get("name", ""))})
		set_quickslot_entries(seeded)

func set_quickslot_entries(entries: Array) -> void:
	super.set_quickslot_entries(entries)
	_render_quickslots({}, {})

func set_quickslot_state(entries: Array, inventory: Dictionary, active_buffs: Dictionary, self_enabled: bool) -> void:
	super.set_quickslot_entries(entries)
	if v20_self_button != null:
		v20_self_button.button_pressed = self_enabled
		v20_self_button.text = "SELF\nON" if self_enabled else "SELF"
	_render_quickslots(inventory, active_buffs)

func _render_quickslots(inventory: Dictionary, active_buffs: Dictionary) -> void:
	if v20_quickslot_buttons.is_empty():
		return
	for index: int in range(v20_quickslot_buttons.size()):
		var button: Button = v20_quickslot_buttons[index]
		button.icon = null
		button.text = str(index + 1)
		button.tooltip_text = "%d번 퀵슬롯 · 비어 있음" % (index + 1)
		if index >= quickslot_entries.size() or not (quickslot_entries[index] is Dictionary):
			continue
		var entry: Dictionary = quickslot_entries[index] as Dictionary
		if entry.is_empty():
			continue
		var kind: String = str(entry.get("kind", ""))
		var entry_id: String = str(entry.get("id", ""))
		if kind == "skill":
			var skill: Dictionary = _job_skill_by_name(entry_id)
			if skill.is_empty():
				button.text = entry_id.left(5)
				button.tooltip_text = "현재 직업에서 사용할 수 없는 스킬"
				continue
			var is_buff: bool = str(skill.get("effect", "")).find("Buff") >= 0
			var active_text: String = " · ACTIVE" if active_buffs.has(entry_id) else ""
			button.text = entry_id.left(5) + ("\nAUTO" if bool(entry.get("auto", false)) else "")
			button.icon = null
			button.expand_icon = true
			button.tooltip_text = "%s · %s · MP %d%s" % [
				entry_id, str(skill.get("type", "")), int(skill.get("mp", 0)),
				(" · SELF OFF시 자동 재사용" if is_buff else "") + (" · AUTO사냥 자동사용" if bool(entry.get("auto", false)) else "") + active_text
			]
		elif kind == "item":
			var count: int = int(inventory.get(entry_id, 0))
			button.text = "%s\nx%d" % [entry_id.left(4), count]
			var images: Dictionary = item_image_index.get("아이템", {}) as Dictionary
			var path: String = str(images.get(entry_id, ""))
			if path != "" and preload("res://scripts/resources/retired_assets.gd").usable(path):
				button.icon = load(path) as Texture2D
				button.expand_icon = true
			var item_active_text: String = ""
			if active_buffs.has(entry_id):
				var buff_value: Variant = active_buffs.get(entry_id, {})
				if buff_value is Dictionary:
					var remaining: int = maxi(0, int(ceil(float((buff_value as Dictionary).get("remaining", 0.0)))))
					item_active_text = " · ACTIVE %d:%02d" % [remaining / 60, remaining % 60]
			button.tooltip_text = "%s · 보유 %d%s" % [entry_id, count, item_active_text]

func _job_skill_by_name(skill_name: String) -> Dictionary:
	for value: Variant in job_skills:
		if value is Dictionary:
			var skill: Dictionary = value as Dictionary
			if str(skill.get("name", "")) == skill_name:
				return skill
	return {}

## No self-made or old assets/ui skill pictures: an unconnected skill stays empty.
func _skill_icon(_effect: String, _type_text: String) -> Texture2D:
	return null

func _emit_combat_skill(skill_id: String) -> void:
	combat_skill_pressed.emit(skill_id)

func _emit_quick_item(item_name: String) -> void:
	quick_item_pressed.emit(item_name)

func update_player(level: int, hp: int, max_hp: int, mp: int, max_mp: int, experience_value: int, exp_need: int, gold: int) -> void:
	super.update_player(level, hp, max_hp, mp, max_mp, experience_value, exp_need, gold)
	if (_player_fields & PlayerField.LEVEL) and v20_level_badge != null:
		v20_level_badge.text = str(level)
	if (_player_fields & PlayerField.HP) and v20_hp_text != null:
		v20_hp_text.text = "%d / %d" % [hp, max_hp]
	if (_player_fields & PlayerField.MP) and v20_mp_text != null:
		v20_mp_text.text = "%d / %d" % [mp, max_mp]

func set_map_name(value: String) -> void:
	super.set_map_name(value)
	if v20_map_name != null:
		v20_map_name.text = value

func set_auto(enabled: bool) -> void:
	super.set_auto(enabled)
	if v20_auto_button != null:
		v20_auto_button.text = "AUTO ON" if enabled else "AUTO"
		v20_auto_button.add_theme_color_override("font_color", Color(1.0, 0.73, 0.25, 1.0) if enabled else Color(0.95, 0.88, 0.70, 1.0))

func show_target(monster_name: String, hp: int, max_hp: int) -> void:
	super.show_target(monster_name, hp, max_hp)
	if v20_target_panel != null:
		v20_target_panel.visible = true

func clear_target() -> void:
	super.clear_target()
	if v20_target_panel != null:
		v20_target_panel.visible = false

func set_character_state(value: Dictionary) -> void:
	super.set_character_state(value)
	if is_instance_valid(lineage_side_ui):
		if is_instance_valid(lineage_side_ui.character_panel) and lineage_side_ui.character_panel.is_visible_in_tree():
			lineage_side_ui.set_character_state(value)
		else:
			# Vitals update the top-level fields separately. Opening the panel
			# supplies the current full state and rebuilds the visible controls.
			lineage_side_ui.character_state=value.duplicate()
	if is_instance_valid(lineage_inventory_ui):
		lineage_inventory_ui.set_character_state(value)
	var job_image_path: String = str(value.get("job_image_path", ""))
	var source_portrait: bool = SourceClassImages.selected()
	if not source_portrait:
		_source_class_portrait_key.clear()
		_source_class_portrait_ready = false
		if v20_portrait != null and v20_portrait.has_meta("source523_class_image"):
			v20_portrait.remove_meta("source523_class_image")
	if source_portrait:
		_update_source_class_portrait()
	elif job_image_path != "" and preload("res://scripts/resources/retired_assets.gd").usable(job_image_path):
		var job_texture: Texture2D = load(job_image_path) as Texture2D
		if job_texture != null and v20_portrait != null:
			v20_portrait.texture = job_texture
	else:
		var class_index_value: int = clampi(int(value.get("class_index", 0)), 0, 3)
		_update_v20_portrait(class_index_value)
	if v20_status_name != null:
		v20_status_name.text = "황혼의 %s" % str(value.get("job_class", "기사"))
	if v20_stat_text != null:
		var stat_points_value: int = maxi(0, int(value.get("stat_points", 0)))
		var ranged: bool = value.get("weapon_attack_kind") == "ranged"
		v20_stat_text.text = "%s %d   ◎ %d   AC %d   MR %d%s" % [
			"원거리" if ranged else "근거리",
			int(value.get("ranged_damage", 0) if ranged else value.get("melee_damage", value.get("attack", 0))),
			int(value.get("ranged_accuracy" if ranged else "melee_accuracy", 0)),
			int(value.get("ac", -int(value.get("defense", 0)))),
			int(value.get("mr", 0)),
			("   SP %d" % stat_points_value) if stat_points_value > 0 else ""
		]

func _update_v20_portrait(class_index_value: int) -> void:
	if v20_portrait == null:
		return
	if SourceClassImages.selected():
		v20_portrait.texture = null
		_source_class_portrait_key.clear()
		_source_class_portrait_ready = false
		if v20_portrait.has_meta("source523_class_image"): v20_portrait.remove_meta("source523_class_image")
		return
	var path: String = V20_CLASS_SHEETS[clampi(class_index_value, 0, V20_CLASS_SHEETS.size() - 1)]
	if not preload("res://scripts/resources/retired_assets.gd").usable(path):
		return
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		return
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(0.0, 0.0, 148.0, 116.0)
	v20_portrait.texture = atlas

func _update_source_class_portrait() -> void:
	if v20_portrait == null: return
	var world: Node = get_parent()
	var context: Dictionary = {}
	if is_instance_valid(world) and world.has_method("_source_visual_context"):
		var supplied: Variant = world.call("_source_visual_context")
		if supplied is Dictionary: context = supplied
	var reader: RefCounted = SourceClassImages.IMAGES.active()
	var key: Dictionary = {"class_id":context.get("class_id"),"gender_id":context.get("gender_id"),
		"pack_instance":reader.get_instance_id() if reader != null else -1,
		"selection":SourceClassImages.IMAGES.selection_status()}
	if _source_class_portrait_ready and key == _source_class_portrait_key and v20_portrait.texture != null: return
	var image: Dictionary = SourceClassImages.resolve(context,"MainHUDPortraitID")
	v20_portrait.texture = image.get("texture") as Texture2D
	v20_portrait.set_meta("source523_class_image",SourceClassImages.evidence(image))
	_source_class_portrait_key = key
	_source_class_portrait_ready = image.get("status") == "original_linked"

## The top-bar HP potion button uses the item world._use_potion uses
## (current523_starter_kit.QUICKSLOT_ITEMS, ItemClass #233). Its pre-November
## art was removed, so with the original pack it showed only a black square and
## the count. Draw that item's own original ItemClass.IconID image through the
## existing image owner; without it (or for a CSB icon) the icon stays empty.
func _bind_v20_potion_icon() -> void:
	if v20_potion_button == null: return
	var images: Script = preload("res://scripts/ui/source523_image_assets.gd")
	if not images.selected():
		_v20_potion_icon_revision = -1
		return
	var pack: RefCounted = images.active()
	var revision: int = pack.get_instance_id() if pack != null else 0
	var ids: Array[int] = preload("res://scripts/loot/current523_starter_kit.gd").QUICKSLOT_ITEMS
	var shown: int = _v20_potion_item_class if _v20_potion_item_class > 0 else (ids[0] if not ids.is_empty() else 0)
	if revision == _v20_potion_icon_revision and shown == _v20_potion_icon_shown: return
	_v20_potion_icon_revision = revision
	_v20_potion_icon_shown = shown
	var info: Dictionary = images.describe_item_class(shown) if shown > 0 else {}
	var linked: bool = info.get("status") == "original_linked" and info.get("texture") is Texture2D
	v20_potion_button.icon = info.texture if linked else null
	var evidence: Dictionary = info.duplicate(true)
	evidence.erase("texture")
	v20_potion_button.set_meta("source523_item_image", evidence)

func set_quick_items(inventory: Dictionary) -> void:
	if v20_potion_count != null:
		# The potion the slot drinks (chosen by a long press), else the
		# original 523 HP potion (체력 회복제 (각인) · 원본#233).
		var chosen: String = str(get_parent().call("hud_potion_name")) if get_parent() != null and get_parent().has_method("hud_potion_name") else ""
		var potions: int = int(inventory.get(chosen, 0)) if not chosen.is_empty() else 0
		if chosen.is_empty():
			for key: Variant in inventory:
				if str(key).ends_with("· 원본#233"): potions += int(inventory[key])
		v20_potion_count.text = str(potions)
		var record: Dictionary = get_parent().call("_find_catalog_item_record", chosen) if not chosen.is_empty() else {}
		_v20_potion_item_class = int(record.get("source_item_class_id", 0)) if not record.is_empty() else 0
	_bind_v20_potion_icon()
	for item_name: String in v20_quick_item_buttons:
		var button: Button = v20_quick_item_buttons[item_name] as Button
		if button != null:
			button.text = str(int(inventory.get(item_name, 0)))


## HUD 물약 슬롯 선택: the owned HP-restoring potions; one that its original
## level/class rule refuses is shown greyed with that rule.
func open_hud_potion_choice() -> void:
	var host: Node = get_parent()
	if host == null or not host.has_method("hud_potion_candidates"): return
	if is_instance_valid(hud_potion_choice): hud_potion_choice.queue_free()
	var rows: Array = host.call("hud_potion_candidates")
	if rows.is_empty():
		show_message("보유한 체력 회복 물약이 없습니다")
		return
	var popup := PopupPanel.new()
	popup.name = "HudPotionChoice"
	var box := VBoxContainer.new()
	popup.add_child(box)
	var title := Label.new()
	title.text = "물약 선택"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var chosen: String = str(host.call("hud_potion_name"))
	for row: Dictionary in rows:
		var button := Button.new()
		var display: String = preload("res://scripts/ui/source523_item_identity.gd").screen_text(str(row.name))
		button.text = "%s ×%d%s" % [display, int(row.count), "  ✓" if row.name == chosen else ""]
		button.custom_minimum_size = Vector2(320, 44)
		button.disabled = not str(row.reason).is_empty()
		if button.disabled: button.tooltip_text = str(row.reason)
		var item_name: String = str(row.name)
		button.pressed.connect(func() -> void:
			if bool(host.call("select_hud_potion", item_name)): popup.hide()
			)
		box.add_child(button)
		if button.disabled:
			var why := Label.new()
			why.text = str(row.reason)
			why.add_theme_font_size_override("font_size", 12)
			why.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
			box.add_child(why)
	popup.popup_hide.connect(func() -> void: popup.queue_free())
	hud_potion_choice = popup
	add_child(popup)
	popup.popup_centered()
