extends RefCounted
## The original HUD buff strip: MainScene places Set_T_Cen_BuffLayout, whose
## Btn_BuffOpen opens 버프 정보 and whose ListView_Buff holds one
## Set_T_Cen_Buff_Slot (icon and remaining seconds) per effect. The effects,
## their order and their timers stay in renewal_hud; each slot is its button
## with this record's geometry, so a slot has as many nodes as before.
## Not connected, since the pack does not say how they work: Nd_Amount (+00),
## Btn_ListView, Nd_Indicator, Sprite_New, and the slot's stack count, time
## shade and pause mark. ListView_DBuff, the list under it, holds the debuffs on
## the player the same way (player_debuffs523.gd).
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
const DEBUFF_LIST := 5420
const OPEN := 1532
const OPEN_ART: Array[int] = [1912,1584]
const SLOT_PANEL := 124
const SLOT_ICON := 172
const SLOT_TIME := 1036
static var NO_FRAME := StyleBoxEmpty.new()

## The slot's number drawn in whole layers (shadow, outline, fill), so a
## number costs three draws instead of three per digit. The glyphs, places and
## colours are SourceText's.
class SlotTime extends "res://scripts/ui/original_ui/source_text.gd":
	func _draw() -> void:
		if original_font == null: return
		var font_size: int = int(original_options.fontSize)
		var server: TextServer = TextServerManager.get_primary_interface()
		var rid: RID = original_font.get_rids()[0]
		var advances: Dictionary = METRICS.advances(original_font,font_size)
		var glyphs: Dictionary = METRICS.glyphs(original_font)
		var layers: Array = [[Vector2.ZERO,Color.WHITE,0]]
		if _outline() > 0: layers.push_front([Vector2.ZERO,source_color(original_options.outlineColor),_outline()])
		if bool(original_options.shadowEnabled): layers.push_front([Vector2(float(original_options.shadowOffsetX),-float(original_options.shadowOffsetY)),source_color(original_options.shadowColor),0])
		for layer: Array in layers:
			for placement: Dictionary in line_placements():
				var pen: Vector2 = Vector2(placement.x,placement.y)+layer[0]
				for index: int in placement.text.length():
					var codepoint: int = placement.text.unicode_at(index)
					var glyph: int = METRICS.glyph_in(glyphs,server,rid,codepoint,font_size)
					if layer[2] > 0: server.font_draw_glyph_outline(rid,get_canvas_item(),font_size,layer[2],pen,glyph,layer[1])
					else: server.font_draw_glyph(rid,get_canvas_item(),font_size,pen,glyph,layer[1])
					pen.x += METRICS.advance_in(advances,original_font,codepoint,font_size)

var row: HBoxContainer
var debuff_row: HBoxContainer
## Slots that fit ListView_DBuff, which never scrolls either.
var debuff_slots: int = 0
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
	# Only a list's place is used: the HUD shows at most eight effects and as many
	# debuffs as fit, so no list scrolls.
	var tree: Dictionary = scoped.scene(LAYOUT).nodeTree
	row = _list(tree,LIST,"ActiveEffects")
	debuff_row = _list(tree,DEBUFF_LIST,"ActiveDebuffs")
	debuff_slots = int(debuff_row.size.x/_size.x)
	scene.add_child(row)
	scene.add_child(debuff_row)
	parent.add_child(scene)
	return true

## A list record's place. Cocos y up -> Godot y down, top-left corner.
static func _list(tree: Dictionary, offset: int, name: String) -> HBoxContainer:
	var list: Dictionary = Scene._node_at_offset(tree,offset).options
	var box: Dictionary = list.widgetOptions
	var made := HBoxContainer.new()
	made.name = name
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_constant_override("separation",int(list.itemMargin))
	made.size = Vector2(box.size[0],box.size[1])
	made.scale = Vector2(box.scale[0],box.scale[1])
	made.position = Vector2(box.position[0]-box.anchorPoint[0]*made.size.x*made.scale.x,-box.position[1]-(1.0-box.anchorPoint[1])*made.size.y*made.scale.y)
	return made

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
	var time := SlotTime.new()
	time.configure(_font,_text_options,_text_size)
	time.position = _text_position
	time.scale = _text_scale
	time.modulate = _text_color
	button.add_child(time)
	return time

## Text_1's own sample is a two-digit "88": the number shows for the last 99
## seconds only, and the icon stands alone before (TWILIGHT choice; the pack
## does not say when the client shows it). The full time is in 버프 정보.
static func time_text(seconds: int) -> String:
	return str(seconds) if seconds >= 0 and seconds <= 99 else ""
