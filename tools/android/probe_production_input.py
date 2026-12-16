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
(root / "probe.gd").write_text("extends Node\n" + scroll + '''
var moves:=0
var presses:=0
func moved() -> void:moves+=1
func pressed() -> void:presses+=1

func touch(down: bool) -> void:
    var e:=InputEventScreenTouch.new()
    e.position=Vector2(64,64)
    e.pressed=down
    get_viewport().push_input(e,true)

func slide(direction: int) -> void:
    var e:=InputEventScreenDrag.new()
    e.position=Vector2(64,64-10*direction)
    e.relative=Vector2(0,-10*direction)
    get_viewport().push_input(e,true)

func _ready() -> void:
    print("ENGINE_DRAG ",Engine.get_version_info().string," debug=",OS.is_debug_build())
    var handler:=ListScroll.new()
    handler.on_move=moved
    handler.on_press=pressed
    for i in range(32):
        var box:=preload("res://source_scroll.gd").new()
        add_child(box)
        var direction:=1 if i%2 else -1
        box.position.y=180 if direction==1 else 0
        box.scale=Vector2(1,direction)
        box.configure({"innerSize":[180,500]},Vector2(180,180))
        handler.y=0
        handler.bind(box.content,180,500)
        box.bind_input(Callable(handler,"input"))
        await get_tree().process_frame
        touch(true)
        slide(direction)
        touch(false)
        if handler.y!=-10.0 or moves!=i+1 or presses!=i+1:
            printerr("GUI dispatch failed ",i," ",handler.y," ",moves," ",presses)
            get_tree().quit(1)
            return
        box.hide()
        box.queue_free()
        await get_tree().process_frame
    print("ENGINE_DRAG_OK ",moves)
    get_tree().quit()
'''.replace("    ", "\t"))
editor = sys.argv[2]
for args in [["--import"], ["--export-pack", "Linux", str(root.parent / "probe.pck")]]:
    subprocess.run([editor, "--headless", "--path", root, *args], check=True, timeout=90)
for engine in (editor, sys.argv[3]):
    subprocess.run([engine, "--headless", "--main-pack", root.parent / "probe.pck"],
                   check=True, timeout=45)
