extends Control
## The bodies of a running 오림의 흔적 on the field minimap, with the pictures of
## OrimsTrailNpcType.AssetID (UI/CsbFile/Map/Map_Orim_*.csb: one Panel_Dot with
## one sprite each) in OrimsTrailNpcType.Order. The boss outside the shown part
## stands at its edge with the authored direction arrow (Panel_Arrow).
## Draws again only when the minimap's own overlay does (once a second).
## TWILIGHT 근사: the glow of the healing sphere's mark is left out, and "the
## edge" is the minimap's own picture area.
const COORD=preload("res://scripts/maps/world_coordinates.gd")
const MATERIAL=preload("res://scripts/ui/original_ui/source_material.gd")
const ATLAS="UI_Resource/Atlas_Common2.plist"
## role -> [picture, authored scale], in Order.
const MARKS: Dictionary={
	"Monster":["Com_Icn_OrimMonster.png",0.4],
	"PointBox":["Com_Icn_OrimTokenBox.png",0.7],
	"OpalBox":["Com_Icn_OrimOpalBox.png",0.7],
	"HealingSphere":["Com_Icn_OrimHealingSPhere.png",0.5],
	"MiddleBoss":["Com_Icn_Overhead_Lv0_R.png",0.8],
	"Boss":["Com_Icn_Overhead_Lv2_R.png",0.8]}
## LastHealingSphere and LastOpalBox name no picture (AssetID 0).
const ARROW: Array=["Com_Icn_OrimBossDirection.png",0.9,23.4]
var play: RefCounted
var minimap: Control
## Pixels of this control per unit of the original 1200x675 screen.
var unit: float=1.0
var pictures: Dictionary={}
## [role, position, size] of the last drawing, for the checks.
var drawn: Array=[]

func configure(pack: RefCounted, service: RefCounted) -> bool:
	name="OrimMapMarks"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	play=service
	for role: String in MARKS:
		var picture: Texture2D=pack.texture({"plistFile":ATLAS,"path":MARKS[role][0],"resourceType":1},true)
		if picture!=null:pictures[role]=picture
	pictures["arrow"]=pack.texture({"plistFile":ATLAS,"path":ARROW[0],"resourceType":1},true)
	if not pictures.has("Monster"):return false
	# Every picture is a frame of the one atlas: one material.
	material=MATERIAL.original_default(pictures.Monster)
	return true

## The field's minimap is made anew with every map.
func attach(shown: Control, scale_of_design: float) -> void:
	unit=scale_of_design
	if minimap==shown and get_parent()==shown.overlay:return
	leave()
	minimap=shown
	shown.overlay.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shown.overlay.draw.connect(queue_redraw)

func leave() -> void:
	if is_instance_valid(minimap) and is_instance_valid(minimap.overlay) and minimap.overlay.draw.is_connected(queue_redraw):minimap.overlay.draw.disconnect(queue_redraw)
	minimap=null
	if get_parent()!=null:get_parent().remove_child(self)

func _draw() -> void:
	drawn.clear()
	if play==null or not is_instance_valid(minimap) or not play.hero_run():return
	var by_role: Dictionary={}
	for actor: Variant in play.actors.values():
		if not is_instance_valid(actor) or actor.dead:continue
		var role: String=str(actor.get_meta("dungeon_play_role",""))
		if pictures.get(role)!=null and MARKS.has(role):by_role.get_or_add(role,[]).append(actor.global_position)
	var view: Rect2=minimap._drawn_world_rect
	var area: Rect2=minimap.area
	for role: String in MARKS:
		for place: Vector2 in by_role.get(role,[]):
			var spot: Vector2=COORD.world_to_minimap(place,view,area)
			var size_of: Vector2=pictures[role].get_size()*float(MARKS[role][1])*unit
			var inside: Rect2=area.grow(-minf(size_of.x,size_of.y)*0.5)
			if not area.has_point(spot):
				if role!="Boss":continue
				spot=spot.clamp(inside.position,inside.end)
				if pictures.arrow!=null:
					var arrow: Vector2=pictures.arrow.get_size()*float(ARROW[1])*unit
					draw_set_transform(spot,(COORD.world_to_minimap(place,view,area)-spot).angle(),Vector2.ONE)
					draw_texture_rect(pictures.arrow,Rect2(Vector2(float(ARROW[2])*unit-arrow.x,-arrow.y*0.5),arrow),false)
					draw_set_transform(Vector2.ZERO)
			draw_texture_rect(pictures[role],Rect2(spot-size_of*0.5,size_of),false)
			drawn.append([role,spot,size_of])
