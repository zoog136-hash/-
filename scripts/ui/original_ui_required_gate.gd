extends Control
## Original UI only (user decision 2026-12-08): without a bound original UI
## pack the TWILIGHT HUD and windows never stand in. The game shows this one
## notice ("원본 UI 팩이 필요합니다 — 다시 받기"), holds the world and opens
## the add-on installer on request. Nothing else is playable.
##
## The only exception is a repository validation run (a res://tests/ script
## launched with --script): the required core CI has no private UI pack and
## exercises the runtime behind this screen. That check can never be true in
## an exported build (legacy_layout_policy.gd validation_script_for).
const LEGACY = preload("res://scripts/maps/legacy_layout_policy.gd")
const TITLE: String = "원본 UI 팩이 필요합니다"
const RETRY: String = "다시 받기"

var reason: String = ""
var retry_button: Button

## True when the world may run without a bound original UI.
static func play_allowed(original_ui_bound: bool, validation_run: bool) -> bool:
	return original_ui_bound or validation_run

func _init(problem: String = "") -> void:
	reason = problem
	name = "OriginalUiRequiredGate"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 1)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 18)
	add_child(column)
	var title := Label.new()
	title.name = "Title"
	title.text = TITLE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	column.add_child(title)
	var detail := Label.new()
	detail.name = "Reason"
	detail.text = reason
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(detail)
	retry_button = Button.new()
	retry_button.name = "Retry"
	retry_button.text = RETRY
	retry_button.custom_minimum_size = Vector2(320, 56)
	retry_button.pressed.connect(_open_installer)
	column.add_child(retry_button)

func _open_installer() -> void:
	var pack: Node = get_tree().root.get_node_or_null("Source523Pack") if is_inside_tree() else null
	if pack != null and pack.has_method("open_addon_installer"): pack.call("open_addon_installer")
