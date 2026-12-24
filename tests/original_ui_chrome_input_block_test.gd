extends SceneTree
## A press on a covering panel cannot reach the HUD below. Exposed points of
## the same button, original windows and workspace controls keep their input.
const HUD_SCRIPT=preload("res://scripts/ui/original_ui/source_main_hud.gd")
const BUTTON=preload("res://scripts/ui/original_ui/source_button.gd")
var checks: int=0
var failures: Array[String]=[]

class FakeHud extends Node:
	var workspace: Control
	var detail_window: Control
	var companion_window: Control

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_UI_CHROME_INPUT_BLOCK_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _button(parent: Node2D, rect: Rect2) -> Control:
	var holder:=Node2D.new()
	parent.add_child(holder)
	var button=BUTTON.new()
	holder.add_child(button)
	holder.set_meta("source_button",button)
	var area:=Control.new()
	area.position=rect.position
	area.size=rect.size
	area.mouse_filter=Control.MOUSE_FILTER_STOP
	holder.add_child(area)
	button.set("_input_area",area)
	return area

func _run() -> void:
	var canvas:=Control.new()
	canvas.size=Vector2(1280,720)
	root.add_child(canvas)
	var hud:=FakeHud.new()
	root.add_child(hud)
	hud.workspace=Control.new()
	hud.workspace.position=Vector2(1095,80)
	hud.workspace.size=Vector2(460,600)
	canvas.add_child(hud.workspace)
	var controller=HUD_SCRIPT.new()
	var coordinates:=Node2D.new()
	canvas.add_child(coordinates)
	controller.set("_coordinates",coordinates)
	controller.set("_hud",weakref(hud))
	var chrome:=Node2D.new()
	coordinates.add_child(chrome)
	var auto_area: Control=_button(chrome,Rect2(1045,469,101,101))
	var menu_area: Control=_button(chrome,Rect2(1204,0,78,78))
	var window:=Node2D.new()
	window.z_index=150
	coordinates.add_child(window)
	var window_area: Control=_button(window,Rect2(900,300,100,40))
	var attached:=Node2D.new()
	attached.z_as_relative=false
	attached.z_index=1
	coordinates.add_child(attached)
	var attached_area: Control=_button(attached,Rect2(1095,469,51,101))
	var covered := Vector2(1120,510)
	var exposed := Vector2(1060,510)
	controller.call("_sync_chrome_input_block",hud,covered)
	check(auto_area.mouse_filter==Control.MOUSE_FILTER_IGNORE,"the covered half of AUTO cannot take this press")
	check(menu_area.mouse_filter==Control.MOUSE_FILTER_STOP,"the uncovered menu button keeps its input")
	check(window_area.mouse_filter==Control.MOUSE_FILTER_STOP,"an original window above the workspace keeps its input")
	check(attached_area.mouse_filter==Control.MOUSE_FILTER_STOP,"a workspace-attached original control keeps its input")
	controller.call("_sync_chrome_input_block",hud,exposed)
	check(auto_area.mouse_filter==Control.MOUSE_FILTER_STOP,"the exposed half of AUTO receives the next press while the workspace stays open")
	controller.call("_sync_chrome_input_block",hud,covered)
	await process_frame
	check(auto_area.mouse_filter==Control.MOUSE_FILTER_STOP,"the temporary filter is restored after input delivery")
	hud.workspace.hide()
	controller.call("_sync_chrome_input_block",hud,covered)
	check(auto_area.mouse_filter==Control.MOUSE_FILTER_STOP,"after the workspace closes its former covered point receives input")
	# An open original window's panel covers the chrome button beneath it
	# (the button router walks the chrome too); closing it restores the button.
	var clip := Control.new()
	clip.position=Vector2(1095,440)
	clip.size=Vector2(120,200)
	clip.scale=Vector2(1.25,0.8)
	clip.clip_contents=true
	clip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	window.add_child(clip)
	var panel := Control.new()
	panel.position=Vector2(-70,0)
	panel.size=Vector2(180,200)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	clip.add_child(panel)
	controller.call("_sync_chrome_input_block",hud,covered)
	check(auto_area.mouse_filter==Control.MOUSE_FILTER_IGNORE and menu_area.mouse_filter==Control.MOUSE_FILTER_STOP,"the transformed original panel covers points inside its clip")
	check(window_area.mouse_filter==Control.MOUSE_FILTER_STOP,"the window's own button keeps its input")
	controller.call("_sync_chrome_input_block",hud,exposed)
	check(auto_area.mouse_filter==Control.MOUSE_FILTER_STOP,"the part of the panel outside its clip does not block input")
	window.hide()
	controller.call("_sync_chrome_input_block",hud,covered)
	check(auto_area.mouse_filter==Control.MOUSE_FILTER_STOP,"closing the original window restores the AUTO button")
	# A full-screen window declares no touch area on its background picture.
	window.show()
	clip.queue_free()
	controller.set("_design_size",Vector2(1200,675))
	var background := Node2D.new()
	var picture := Control.new()
	picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	background.add_child(picture)
	background.set_meta("source_image",picture)
	window.add_child(background)
	picture.size=Vector2(1000,675)
	check(not controller.call("window_covers_point",Vector2(500,400)),"a picture smaller than the screen leaves the HUD beside its controls usable")
	picture.size=Vector2(1600,675)
	check(controller.call("window_covers_point",Vector2(500,400)),"a full-screen background covers the HUD and the field")
	controller.call("_sync_chrome_input_block",hud,covered)
	check(auto_area.mouse_filter==Control.MOUSE_FILTER_IGNORE,"the HUD button below a full-screen background takes no press")
	window.hide()
	check(not controller.call("window_covers_point",Vector2(500,400)),"a hidden window covers nothing")
	var text: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_hud.gd")
	check(text.contains("class ChromeInputSync") and text.contains("_coordinates.add_child(input_sync)"),"every press syncs the block before the GUI delivers it")
	controller.free()
	print("ORIGINAL_UI_CHROME_INPUT_BLOCK_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
