#!/usr/bin/env python3
"""Run the actual Production.ListScroll and GUI adapter with no private assets."""
from pathlib import Path
import re
import shutil
import subprocess
import sys

# No art, game data, phone, profile or user input is required.
root = Path(sys.argv[1])
root.mkdir()
ui = Path("scripts/ui/original_ui")
source = (ui / "source_main_production_window.gd").read_text()
scroll = re.search(r"^class ListScroll extends RefCounted:.*?(?=^\S)", source, re.M | re.S)[0]
shutil.copy(ui / "source_scroll.gd", root / "source_scroll.gd")
(root / "project.godot").write_text('''config_version=5

[application]
config/name="Production drag probe"
run/main_scene="res://probe.tscn"

[input_devices]
pointing/emulate_mouse_from_touch=false
pointing/emulate_touch_from_mouse=true

[rendering]
renderer/rendering_method="gl_compatibility"
''')
(root / "export_presets.cfg").write_text('''[preset.0]
name="Linux"
platform="Linux"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter=""
script_export_mode=2
[preset.0.options]
binary_format/architecture="x86_64"
''')
(root / "probe.tscn").write_text('''[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://probe.gd" id="1"]
[node name="Probe" type="Node"]
script = ExtResource("1")
''')
# Exercise the same production bodies in isolation. The harness provides
# geometry but doesn't copy a second implementation of the list algorithm.
def body(text, name):
    return re.search(r"^(?:static )?func " + name + r"\(.*?(?=^\S|\Z)", text, re.M | re.S)[0]


named = (ui / "source_main_named_tree.gd").read_text()
parts = ["extends RefCounted\n", scroll, '''
class NamedTree:
    static func list_size(_out: Dictionary,pack: RefCounted,member: String,_suffix: String,_reads: Dictionary={}) -> Vector2:
        var size: Array=pack.scene(member).nodeTree.options.widgetOptions.size
        return Vector2(size[0],size[1])
'''.replace("    ", "\t")]
parts.append("\n".join("\t" + line for line in body(named, "locate").splitlines()))
for line in source.splitlines():
    if re.match(r"^(?:const (?:ROW_ITEM|P_LIST|TAB_LIST|ITEM_WINDOW_OVERSCAN)|var _(?:scene|world|parent|tree|pack|scrolls|item_ids|item_rows|item_content|item_size|count|selected|detail_choices_for|reusable|reuse_by_state|reuse_except))\b", line):
        parts.append(line)
for name in ("_fill_items", "_item_height", "_sync_item_rows", "_begin_list_press", "_moved",
             "_select", "_fresh_detail_choices", "_fail"):
    parts.append(body(source, name))
parts.append('''func _stage(_quantity_only: bool=false) -> Dictionary:return {}
func _picture(_root: Node2D,_out: Dictionary,_suffix: String,_record_data: Dictionary,_title_text: String) -> bool:return false
func _item_row(_world_node: Node,_id: String) -> Dictionary:return {}
func _craftable(_world_node: Node,_id: String) -> bool:return false
static func _favorites(_world_node: Node) -> Dictionary:return {}
''')
(root / "production.gd").write_text("\n".join(parts))
(root / "probe_window.gd").write_text('''extends "res://production.gd"
## Use actual list mounting, selection and drag. Only the pack geometry and
## per-item art are replaced. A viewport spans three and a half item rows.
class Geometry extends RefCounted:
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
''')
(root / "probe.gd").write_text('''extends Node
var patch523_material_choices: Dictionary={}
func _ready() -> void:
	print("ENGINE_ROWS ",Engine.get_version_info().string," debug=",OS.is_debug_build())
	var view:=preload("res://probe_window.gd").new()
	view.setup(self,self)
	await get_tree().process_frame
	if not view.live_row(1) or not view.live_row(2):
		printerr("Missing initial rows")
		get_tree().quit(1)
		return
	var old: WeakRef=weakref(view._item_rows[1])
	var shared: WeakRef=weakref(view._item_rows[2])
	view.touch(Vector2(50,130),true)
	view.touch(Vector2(50,130),false)
	await get_tree().process_frame
	await get_tree().process_frame
	printerr("MOUNT selected=",view._selected," y=",view._scrolls.items.y," released=",old.get_ref()==null," retained=",shared.get_ref()==view._item_rows[2])
	if view._selected!="r3" or view._scrolls.items.y!=-120.0 or old.get_ref()!=null or shared.get_ref()!=view._item_rows[2]:
		get_tree().quit(2)
		return
	var pos:=Vector2(50,50)
	view.touch(pos,true)
	printerr("RETURN_DRAG begin")
	view.slide(pos,40.0)
	printerr("RETURN_DRAG row=",view.live_row(1)," selection=",view._selected)
	view.touch(pos+Vector2(0,40),false)
	await get_tree().process_frame
	if not view.live_row(1) or view._selected!="r3":
		printerr("Returning item row or selection invalid ", view.live_row(1), " ", view._selected)
		get_tree().quit(3)
		return
	print("ENGINE_ROWS_OK ",view._item_rows.keys())
	get_tree().quit()
''')
editor = sys.argv[2]
for args in [["--import"], ["--export-pack", "Linux", str(root.parent / "probe.pck")]]:
    subprocess.run([editor, "--headless", "--path", root, *args], check=True, timeout=90)
release = root.parent / "probe.x86_64"
shutil.copy(sys.argv[3], release)
status = []
for command in [[editor, "--headless", "--main-pack", root.parent / "probe.pck"],
                [release, "--headless"]]:
    run = subprocess.run(command, timeout=30, capture_output=True, text=True)
    print(run.stdout, run.stderr)
    ok = "ENGINE_ROWS_OK" in run.stdout and "SCRIPT ERROR" not in run.stderr
    status.append(run.returncode or (0 if ok else 1))
print("Editor and release exit codes", status)
if any(status):
    raise SystemExit(1)
