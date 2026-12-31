extends RefCounted
## The original 523 "아이템 획득처" panel (UI/FloatingUi/ItemDropInfo_All.csb) of
## the bag's item detail. ToolTipScene places it beside the detail
## (ItemDropInfo_All_Layout at 666, Inventory_ToolTip_Layout at 1008), so it
## stands in the detail's own scene and leaves with it.
## Rows (ItemDropInfo_List.csb) come from item_acquisition523.sources(): the
## monster drops and the other sources together. The executable pack has no
## row scene; its exact record of the complete pack supplies it.
## Not in the original data, so TWILIGHT choices: one row for each monster and
## place (sources that would read the same stand once), a monster without a
## shown place by its name alone, drops before the other sources, the authored
## field icon for every monster drop, and the map button only on rows that open a window here (the
## shop, the dungeon list).
## An item that is only crafted keeps the recipe list (this panel has no row
## for a recipe): open() answers handled=false.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Order=preload("res://scripts/ui/original_ui/source_store_order.gd")
const Tooltip=preload("res://scripts/ui/original_ui/source_main_item_tooltip.gd")
const Acquisition=preload("res://scripts/acquisition523/item_acquisition523.gd")
const RETIRED=preload("res://scripts/loot/retired_runtime_items523.gd")
const ROOT="UI/FloatingUi/ItemDropInfo_All.csb"
const ROW="UI/FloatingUi/ItemDropInfo_List.csb"
const RECORDS={
	ROOT:[95920773,27720,"61bf723beb85b22b53851992f83f1dba7aada7b66c0942b265be65de1d4656eb"],
	ROW:[95948532,28949,"ccec9b159bf820502bb18525d802a64a8554f171d3b735866b7fac3e775f8770"],
}
const PLACE=Vector2(665.989990234375-1008.0,0.0)
## ListView itemMargin and the row's authored height.
const GAP: float=5.0
const ROW_HEIGHT: float=56.0
const ICONS: Dictionary={"drop":"Sp_Icn_Field","market":"Sp_Icn_Market","special_dungeon":"Sp_Icn_Dungeon"}
const DESTINATIONS: Dictionary={"shop":"open_shop","source_dungeons":"open_source_dungeons"}
var data: Dictionary={}
var rows: Array[Dictionary]=[]
var built: int=0
var last_result: Dictionary={}
var last_navigation: Dictionary={}
var _scene: Node2D
var _content: Node2D
var _clip: Control
var _panel: Node2D
var _tree: RefCounted
var _reads: Dictionary={}
var _hud: WeakRef
var _size: Vector2
var _scroll: float=0.0

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

## One line per source: {icon, area, detail, destination}.
static func rows_of(found: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for drop: Dictionary in found.get("drops",[]):
		var place: String=str(drop.location)
		result.append({"icon":ICONS.drop,"area":place if not place.is_empty() else str(drop.npc),"detail":str(drop.npc) if not place.is_empty() else "","destination":""})
	for source: Dictionary in found.get("acquirements",[]):
		# "상점 · 이벤트", "던전 · 상아탑 7층": the kind, then its name.
		var kind: String=str(source.kind)
		var parts: PackedStringArray=str(source.text).split(" · ",true,1)
		var row: Dictionary={"icon":ICONS.get(kind,""),"area":str(source.text),"detail":"","destination":str(source.get("destination",""))}
		if parts.size()==2:
			row.area=parts[1] if kind=="special_dungeon" else parts[0]
			row.detail=parts[0] if kind=="special_dungeon" else parts[1]
		if not result.has(row):result.append(row)
	return result

func open(tip: RefCounted, item_class_id: int, hud: Node) -> Dictionary:
	if not tip.is_open() or tip.member!=Tooltip.DETAIL_MEMBER or not is_instance_valid(hud) or RETIRED.item(item_class_id):return _fail("source_item_drop_info_host_unavailable")
	data=Acquisition.sources(item_class_id,hud.has_method("open_trial_dungeon"))
	if not data.get("ok",false):return _fail("source_acquisition_rows_unavailable")
	rows=rows_of(data)
	var recipes: Dictionary=hud.get_parent().crafting.recipes
	if rows.is_empty() and data.crafts.any(func(craft: Dictionary) -> bool:return recipes.has(craft.recipe_id)):return _fail("source_item_drop_info_craft_only")
	var selection: String=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	var records: Dictionary=Order.read_records(selection.get_base_dir().path_join("complete_pack/original_ui.json"),RECORDS) if not selection.is_empty() else {}
	if records.is_empty():return _fail("source_item_drop_info_records_unavailable")
	_hud=weakref(hud)
	_tree=NamedTree.new(tip._pack,{},true)
	_reads={}
	for scene_member: String in records:_reads["scene|"+str(tip._pack.get_instance_id())+"|"+scene_member]=records[scene_member]
	var out: Dictionary={}
	var staged: Dictionary=_tree.scene_of(ROOT,{
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		"Btn_Close":{"activate":Callable(self,"close")},
		"Label_Empty":{"visible":rows.is_empty()},
		"ListView":{"role":"source_list","row_offsets":[],"input":Callable(self,"_ignore_input")},
	},out,_reads)
	if not staged.get("ok",false):
		last_result=staged
		return staged
	var next: Node2D=staged.scene
	var list: Dictionary=NamedTree.locate(next,out,"ListView")
	var node: Node=list.player.source_nodes.get(list.offset) if list.get("ok",false) else null
	var content: Variant=node.get_meta("source_list_content") if node!=null and node.has_meta("source_list_content") else null
	var ground: Dictionary=NamedTree.locate(next,out,"Inven_Base/Bg")
	if not content is Node2D or not ground.get("ok",false):
		next.free()
		return _fail("source_item_drop_info_list_missing")
	_scene=next
	_content=content
	_panel=ground.player.source_nodes.get(ground.offset)
	_clip=node.find_child("SourceClipRect",true,false)
	_size=NamedTree.list_size(out,tip._pack,ROOT,"ListView",_reads)
	next.position=PLACE
	tip._scene.add_child(next)
	tip._scene.move_child(next,0)
	built=0
	_scroll=0.0
	scroll_to(0.0)
	var drag:=Tooltip.ListDrag.new()
	drag.name="ItemDropInfoListDrag"
	drag.popup=weakref(self)
	next.add_child(drag)
	if is_instance_valid(tip._closer):tip._closer.beside=Callable(self,"blocks_point")
	last_result={"ok":true,"handled":true,"member":ROOT,"item_class_id":item_class_id,"rows":rows.size(),"built":built}
	return last_result

func close() -> Dictionary:
	if is_open():
		_scene.hide()
		_scene.queue_free()
	_scene=null
	_reads={}
	return {"ok":true,"closed":true}

func blocks_point(point: Vector2) -> bool:
	return is_open() and Tooltip.OutsideCloser.node_rect(_panel).has_point(point)

func list_has_point(point: Vector2) -> bool:
	return is_open() and _clip!=null and Rect2(Vector2.ZERO,_clip.size).has_point(_clip.get_global_transform_with_canvas().affine_inverse()*point)

func drag_list(delta: float) -> void:
	if not is_open():return
	var scale: float=absf(_content.get_global_transform_with_canvas().get_scale().y)
	if scale>0.0:scroll_to(_scroll-delta/scale)

## Rows are built when they come near; the list ends at its last row.
func scroll_to(value: float) -> void:
	var step: float=ROW_HEIGHT+GAP
	_scroll=clampf(value,0.0,maxf(0.0,step*float(rows.size())-GAP-_size.y))
	while built<mini(rows.size(),ceili((_scroll+_size.y)/step)+1):
		var row: Dictionary=rows[built]
		var spec: Dictionary={
			"Label_Area":{"role":"source_text","text":row.area},
			"Label_Monster":{"role":"source_text","text":row.detail},
			"Btn_OpenMap":{"activate":Callable(self,"_navigate").bind(row.destination)} if DESTINATIONS.has(row.destination) else {"exclude":true},
		}
		for icon: String in ICONS.values():spec["Nd_Icon_Group/"+icon]={"visible":icon==row.icon}
		var line: Dictionary=_tree.scene_of(ROW,spec,{},_reads)
		if not line.get("ok",false):
			last_result["rows_problem"]=str(line.get("error",line.get("code","")))+str(line.get("details",""))
			return
		_tree.add_row(_content,ROW,line.scene,built,_size,GAP,_reads)
		# add_row leaves the gap under a row; the first one starts at the top.
		line.scene.position.y-=GAP
		built+=1
	_content.position.y=-_scroll

func _navigate(destination: String) -> Dictionary:
	var hud: Node=_hud.get_ref()
	if hud==null or not hud.has_method(DESTINATIONS[destination]):return _fail("source_acquisition_destination_unavailable")
	hud.lineage_inventory_ui.close_item_info()
	hud.call(DESTINATIONS[destination])
	last_navigation={"destination":destination}
	return {"ok":true,"destination":destination}

func _ignore_input(_event: InputEvent) -> void:
	pass

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
