extends "res://scripts/ui/original_ui/source_main_production_window.gd"
## Use actual list mounting, selection and drag. Only the pack geometry and
## per-item art are replaced. A viewport spans three and a half item rows.
class Geometry extends RefCounted:
	var duplicate_paths: Dictionary={}
	func scene(_member: String) -> Dictionary:
		return {"nodeTree":{"_offset":1,"options":{"widgetOptions":{"size":[160,140]}}}}
	func row_panel(_member: String, _reads: Dictionary={}) -> Dictionary:
		return {"size":[160,40]}
	func scene_of(_member: String,_spec: Dictionary,_out: Dictionary,_reads: Dictionary) -> Dictionary:
		return {"ok":true,"scene":Node2D.new()}
	func add_row(content: Node2D,_member: String,row: Node2D,index: int,_size: Vector2,_gap: float,_reads: Dictionary) -> void:
		content.add_child(row)
		row.position.y=index*40.0

class Host extends Node2D:
	var source_nodes: Dictionary={}

func _picture(_root: Node2D,_out: Dictionary,_suffix: String,_record_data: Dictionary,_title_text: String) -> bool:
	return false

func _item_row(_game: Node,id: String) -> Dictionary:
	return {"member":ROW_ITEM,"spec":{},"favorite":false,"picture":["",{},id]}

func setup(game: Node, parent: Node) -> void:
	_parent=weakref(parent)
	_world=weakref(game)
	_pack=Geometry.new()
	_tree=_pack
	for key: String in ["items","materials","sort"]:
		var list:=ListScroll.new()
		list.on_press=_begin_list_press.bind(key)
		_scrolls[key]=list
	_scrolls.items.on_move=Callable(self,"_sync_item_rows")
	_selected="r0"
	_stage()

func _stage(_quantity_only: bool=false) -> Dictionary:
	var stage:=Host.new()
	var content:=Node2D.new()
	stage.add_child(content)
	stage.source_nodes[1]=content
	content.set_meta("source_list_content",content)
	var area:=Control.new()
	area.size=Vector2(160,140)
	area.gui_input.connect(_scrolls.items.input)
	area.gui_input.connect(_tap)
	stage.add_child(area)
	var ids: Array[String]=[]
	for i: int in 14:ids.append("r"+str(i))
	var out: Dictionary={}
	out["host/"+P_LIST+"Nd_ItemList/ListView"]={"offset":1,"chain":[]}
	var result:=_fill_items(stage,out,ids,{})
	var previous: Node2D=_scene
	_parent.get_ref().add_child(stage)
	_scene=stage
	if is_instance_valid(previous):
		previous.hide()
		previous.queue_free()
	return result

# Stand in for the row button only on stationary taps. A drag on the list
# background must not also synthesize a new button click on release.
var _down: Vector2
func _tap(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:_down=event.position
	if event is InputEventScreenTouch and not event.pressed and not event.canceled and _down==event.position:
		var slot:=floori((event.position.y-_scrolls.items.y)/40.0)
		if _item_rows.has(slot):_select(_item_ids[slot])

func touch(where: Vector2,down: bool) -> void:
	var event:=InputEventScreenTouch.new()
	event.position=where
	event.pressed=down
	_scene.get_viewport().push_input(event,true)

func slide(start: Vector2,dy: float) -> void:
	var event:=InputEventScreenDrag.new()
	event.position=start+Vector2(0,dy)
	event.relative=Vector2(0,dy)
	_scene.get_viewport().push_input(event,true)

func live_row(i: int) -> bool:
	return _item_rows.has(i) and is_instance_valid(_item_rows[i]) and _item_rows[i].get_parent()==_item_content and _item_rows[i].get_meta("recipe_id")==_item_ids[i]
