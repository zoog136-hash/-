extends HBoxContainer
## The five 에스카로스 artifacts at the top centre of the field screen, as the
## original's Set_T_Cen_ArtiFact. That layout is not in the installed UI pack,
## so the row is laid out here from the original slot pictures of Atlas_Hud
## (Hud_Slot_Artifact_*, Hud_Artifact_*): lit once won, with the seconds
## left until the next use. Without the pack the row shows the names.
const UI = preload("res://scripts/ui/renewal_theme.gd")
const NativeButton = preload("res://scripts/ui/native_touch_button.gd")
const ATLAS := "UI_Resource/Atlas_Hud.plist"
const PICTURES := {"BladeOfSilent":"Knife", "CrossOfPilgrim":"Cross", "ShildOfGardian":"Shield", "CryingBell":"Bell", "HolyGrailOfTwilight":"HolyGrail"}
const SLOT := 56.0
const TOP := 104.0
var world: Node
var _pressed: Callable
var _slots: Dictionary = {}

func configure(owner: Node, pressed: Callable) -> void:
	world = owner
	_pressed = pressed
	name = "EscarosArtifacts"
	z_index = 10
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = TOP

func _picture(path: String) -> Texture2D:
	var pack: RefCounted = world.world_interactions.source_pack()
	return pack.texture({"path":path, "plistFile":ATLAS, "resourceType":1}, true) if pack != null else null

func _rect(parent: Control, share: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size = Vector2.ONE * SLOT * share
	rect.position = Vector2.ONE * SLOT * (1.0 - share) * 0.5
	parent.add_child(rect)
	return rect

func _slot(row: Dictionary) -> Dictionary:
	var button := NativeButton.new()
	button.name = "Artifact_%d" % int(row.id)
	button.custom_minimum_size = Vector2.ONE * SLOT
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: _pressed.call(int(row.id)))
	add_child(button)
	var frame: TextureRect = _rect(button, 1.0)
	var icon: TextureRect = _rect(button, 48.0 / 84.0)
	var art: String = str(PICTURES.get(str(row.code), ""))
	var on: Texture2D = _picture("Hud_Slot_Artifact_%s_On.png" % art) if not art.is_empty() else null
	var off: Texture2D = _picture("Hud_Slot_Artifact_Off.png")
	if on != null and off != null:
		for state: String in ["normal", "hover", "pressed", "disabled"]: button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	else:
		button.text = str(row.name).get_slice(" ", 0)
		button.add_theme_font_size_override("font_size", 12)
	var seconds: Label = UI.label("", 18, UI.TEXT)
	seconds.name = "Seconds"
	seconds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seconds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seconds.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seconds.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	seconds.add_theme_constant_override("outline_size", 6)
	seconds.add_theme_color_override("font_outline_color", Color.BLACK)
	button.add_child(seconds)
	return {"button":button, "frame":frame, "icon":icon, "on":on, "off":off, "lit":_picture("Hud_Artifact_%s.png" % art) if on != null else null,
		"dim":_picture("Hud_Artifact_%s_Off.png" % art) if on != null else null, "seconds":seconds}

func present(rows: Array, wait_ms: int) -> void:
	for row: Dictionary in rows:
		var id: int = int(row.id)
		if not _slots.has(id): _slots[id] = _slot(row)
		var slot: Dictionary = _slots[id]
		var won: bool = bool(row.won)
		slot.frame.texture = slot.on if won else slot.off
		slot.icon.texture = slot.lit if won else slot.dim
		var waiting: bool = won and wait_ms > 0
		slot.button.modulate = Color(1, 1, 1, 0.55) if waiting else Color.WHITE
		slot.seconds.text = str(ceili(wait_ms / 1000.0)) if waiting else ""
		if slot.on == null: slot.button.modulate.a = 1.0 if won and not waiting else 0.55
