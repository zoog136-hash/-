extends RefCounted
## Local PvE entry choices. ElfForestDefenseGrade -> SpecialDungeon ->
## EntranceAssetID is the same join as the native special dungeon list.
## Do not mount the separate ElfDefense team matchmaking controls.
const Dungeon=preload("res://scripts/ui/original_ui/source_main_dungeon_window.gd")
const Tree523=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Rows=preload("res://scripts/resources/current523_definition_rows.gd")

static func build(controller: Node, grades: Array, wins: int, level: int, enter: Callable) -> HFlowContainer:
	if not is_instance_valid(controller) or controller._pack==null or grades.is_empty():return null
	var tree:=Tree523.new(controller._pack,{},true)
	var reads: Dictionary={}
	var panel:=tree.row_panel(Dungeon.SPECIAL_ROW,reads)
	var size:=Vector2(panel.size[0],panel.size[1])
	if size.x<=0 or size.y<=0:return null
	var origin:=Vector2(panel.position[0],panel.position[1])-size*Vector2(panel.anchor[0],panel.anchor[1])
	var list:=HFlowContainer.new()
	list.name="ElfForest523Cards"
	list.alignment=FlowContainer.ALIGNMENT_CENTER
	list.add_theme_constant_override("h_separation",8) # Button is 8px wider than Panel.
	for grade: Dictionary in grades:
		var row:=_card(tree,reads,grade,wins,level,enter)
		if row==null:
			list.free()
			return null
		var cell:=Control.new()
		cell.name="ElfForest523Enter_%d"%int(grade.id)
		cell.custom_minimum_size=size
		cell.mouse_filter=Control.MOUSE_FILTER_IGNORE
		row.position=Vector2(-origin.x,size.y+origin.y)
		cell.add_child(row)
		list.add_child(cell)
	return list

static func _card(tree: RefCounted, reads: Dictionary, grade: Dictionary, wins: int, level: int, enter: Callable) -> Node2D:
	var dungeon:=Rows.row("SpecialDungeon",int(grade.special_dungeon))
	if dungeon.is_empty() or int(dungeon.SpecialDungeonTypeID)!=int(grade.special_type):return null
	var picture:=Dungeon.special_picture_spec({"row":dungeon})
	if picture.get("role")!="source_asset":return null
	var route: Dictionary=grade.route
	if int(route.currency)!=1 or str(grade.title).strip_edges().is_empty():return null
	var rank:=int(grade.grade_no)
	var locked:=wins<rank or level<int(route.min_level)
	var spec: Dictionary={
		"Panel/Img_Special":picture,
		"Panel/Button":{"activate":enter.bind(int(grade.id))},
		"Panel/Label_Dungeon":{"role":"source_text","text":str(grade.title)},
		"Panel/Label_Charge":{"role":"source_text","text":Dungeon.number_text(int(route.cost))},
		"Panel/Sp_Adena":{"visible":true},
		"Panel/Nd_Lock":{"exclude":not locked,"visible":true},
		"Panel/Nd_Lock/Label_Condition":{"role":"source_text","text":"%d승 필요"%rank if wins<rank else "Lv %d"%int(route.min_level)}
	}
	for part: String in ["Btn_Fix","Btn_Item","Btn_Notice","Btn_Share","Btn_HelpBox","Nd_Penalty","Nd_Round","Nd_Closed","Nd_Timebar","Nd_Timebar_Share","Nd_Time","Sp_New","Sp_Event","Label_Retry"]:
		spec["Panel/"+part]={"exclude":true}
	var out: Dictionary={}
	var built: Dictionary=tree.scene_of(Dungeon.SPECIAL_ROW,spec,out,reads)
	if not built.get("ok",false):return null
	var row: Node2D=built.scene
	var image:=_node(row,out,"Panel/Img_Special")
	var pixels: Variant=image.get_meta("source_image",null) if is_instance_valid(image) and image.has_meta("source_image") else null
	var target:=_node(row,out,"Panel/Button")
	var button: Variant=target.get_meta("source_button",null) if is_instance_valid(target) and target.has_meta("source_button") else null
	if not (pixels is TextureRect and pixels.texture!=null and image.visible and is_instance_valid(button) and button._input_area is Control):
		row.free()
		return null
	row.set_meta("entrance",button._input_area)
	return row

static func _node(row: Node2D, out: Dictionary, path: String) -> Node:
	var hit:=Tree523.locate(row,out,path)
	return hit.player.source_nodes.get(hit.offset) if hit.get("ok",false) else null
