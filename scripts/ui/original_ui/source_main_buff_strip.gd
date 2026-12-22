extends RefCounted
## The original HUD buff strip: MainScene places Set_T_Cen_BuffLayout, whose
## Btn_BuffOpen opens 버프 정보 and whose ListView_Buff holds one
## Set_T_Cen_Buff_Slot (icon and remaining seconds) per effect. The effects,
## their order and their timers stay in renewal_hud; each slot is its button
## with this record's geometry, so a slot has as many nodes as before.
## Not connected, since the pack does not say how they work: Nd_Amount (+00),
## Btn_ListView, Nd_Indicator, Sprite_New, and the slot's stack count, time
## shade and pause mark. ListView_DBuff stays empty: the HUD publishes no debuff.
const Scene = preload("res://scripts/ui/original_ui/sprite_scene.gd")
const SourceText = preload("res://scripts/ui/original_ui/source_text.gd")
const Records = preload("res://scripts/ui/original_ui/source_selected_scene_records.gd")
const MAIN := "UI/MainScene.csb"
const PROJECT := 21896
const LAYOUT := "UI/Main/Set_T_Cen_BuffLayout.csb"
const SLOT := "UI/Main/Set_T_Cen_Buff_Slot.csb"
const SPANS := {
	LAYOUT:[119553605,22026,"4e30e18e927af8b1b894ee2db83bc03cd079b9ea3fc91f9790e7c6b291b0f85b"],
	SLOT:[119575666,8761,"883300fabcb580e2ff3ef9f63d2cc36d317edd084fa2b812b1577e6453539f06"]}
const LIST := 5868
const OPEN := 1532
const OPEN_ART: Array[int] = [1912,1584]
const SLOT_PANEL := 124
const SLOT_ICON := 172
const SLOT_TIME := 1036
static var NO_FRAME := StyleBoxEmpty.new()
var row: HBoxContainer
var _size: Vector2
var _icon_size: Vector2
var _text_options: Dictionary
var _text_size: Vector2
var _text_position: Vector2
var _text_scale: Vector2
var _text_color: Color
var _font: FontFile

## Mounts the strip under `parent` (the original main coordinates).
func mount(pack: RefCounted, parent: Node2D, open: Callable) -> bool:
	var scoped: RefCounted = Records.selected(pack,SPANS,{})
	if scoped == null: return false
	var place: Dictionary = Scene._node_at_offset(pack.layout_source(MAIN).get("nodeTree",{}),PROJECT)
	if place.get("classname") != "ProjectNode": return false
	if not _read_slot(pack,scoped.scene(SLOT).nodeTree): return false
	var scope: Array[int] = [OPEN]
	scope.append_array(OPEN_ART)
	var scene := Scene.new()
	var built: Dictionary = scene.configure_nodes(scoped,LAYOUT,scope,{OPEN:{"role":"button","activate":open}})
	if not built.get("ok",false):
		scene.free()
		return false
	var at: Array = place.options.nodeOptions.position
	scene.position = Vector2(at[0],-at[1])
	# Only the list's place is used: the HUD shows at most eight slots, which fit
	# its width, so it never scrolls. Cocos y up -> Godot y down, top-left corner.
	var list: Dictionary = Scene._node_at_offset(scoped.scene(LAYOUT).nodeTree,LIST).options
	var box: Dictionary = list.widgetOptions
	row = HBoxContainer.new()
	row.name = "ActiveEffects"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",int(list.itemMargin))
	row.size = Vector2(box.size[0],box.size[1])
	row.scale = Vector2(box.scale[0],box.scale[1])
	row.position = Vector2(box.position[0]-box.anchorPoint[0]*row.size.x*row.scale.x,-box.position[1]-(1.0-box.anchorPoint[1])*row.size.y*row.scale.y)
	scene.add_child(row)
	parent.add_child(scene)
	return true

func _read_slot(pack: RefCounted, tree: Dictionary) -> bool:
	var panel: Dictionary = Scene._node_at_offset(tree,SLOT_PANEL).get("options",{}).get("widgetOptions",{})
	var icon: Dictionary = Scene._node_at_offset(tree,SLOT_ICON).get("options",{}).get("nodeOptions",{})
	_text_options = Scene._node_at_offset(tree,SLOT_TIME).get("options",{}).duplicate(true)
	if panel.is_empty() or icon.is_empty() or _text_options.is_empty(): return false
	_font = pack.font(_text_options.fontResource)
	if _font == null: return false
	var text: Dictionary = _text_options.widgetOptions
	_size = Vector2(panel.size[0],panel.size[1])
	_text_scale = Vector2(icon.scale[0],icon.scale[1])
	_icon_size = Vector2(icon.size[0],icon.size[1])*_text_scale
	_text_size = Vector2(text.size[0],text.size[1])
	# Cocos y up inside the icon -> Godot y down inside the slot button. The
	# text draws from its bottom-left corner.
	var corner := Vector2(text.position[0]-text.anchorPoint[0]*_text_size.x,text.position[1]-text.anchorPoint[1]*_text_size.y)*_text_scale
	_text_position = Vector2(corner.x,_size.y-corner.y)
	_text_color = SourceText.source_color(text.color)
	_text_options.text = ""
	return true

## Gives the effect's button the original slot geometry; returns its time text.
func dress(button: Button, icon: TextureRect) -> Node2D:
	button.custom_minimum_size = _size
	button.clip_contents = true
	for state: String in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
		button.add_theme_stylebox_override(state,NO_FRAME)
	icon.position = Vector2(0,_size.y-_icon_size.y)
	icon.size = _icon_size
	var time := SourceText.new()
	time.configure(_font,_text_options,_text_size)
	time.position = _text_position
	time.scale = _text_scale
	time.modulate = _text_color
	button.add_child(time)
	return time

## Text_1 is one line of digits; the slot's own Text_Overlap sample shows that
## four of them fit. Longer times are in 버프 정보.
static func time_text(seconds: int) -> String:
	return str(seconds) if seconds >= 0 and seconds <= 9999 else ""
