extends SceneTree
## A looping original UI animation that is not visible (closed window, hidden
## parent) keeps its authored clock but applies no frame; it applies its
## current frame at once when shown again. One-shot clips keep the full path
## while hidden so they still finish.
var SCENE: GDScript
var checks: int=0
var failures: Array[String]=[]
func check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:failures.append(message);printerr("UI_HIDDEN_LOOP_PAUSE_FAIL ",message)
func _initialize() -> void:run.call_deferred()
func applied() -> int:
	return int(Engine.get_meta(&"ui_hidden_loop_applied",0))
func instrumented() -> GDScript:
	# Count every frame application (_seek_frame) of the actual renderer.
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/sprite_scene.gd")
	var at: int=source.find("func _seek_frame(")
	var body: int=source.find("\n",at)+1
	source=source.left(body)+"\tEngine.set_meta(&\"ui_hidden_loop_applied\",int(Engine.get_meta(&\"ui_hidden_loop_applied\",0))+1)\n"+source.substr(body)
	var script:=GDScript.new();script.source_code=source
	check(at>=0 and script.reload()==OK,"instrumented renderer")
	return script
func player(end: int=600) -> Node2D:
	var p: Node2D=SCENE.new()
	p.source_tree={"animationList":[{"name":"move","startIndex":0,"endIndex":end}],"action":{"duration":end,"timeLines":[]}}
	return p
func frames(count: int) -> void:
	for i: int in count:await process_frame
func run() -> void:
	SCENE=instrumented()
	var holder:=Node2D.new();root.add_child(holder)
	var looping: Node2D=player();holder.add_child(looping)
	check(bool(looping.play("move",true).ok),"loop plays")
	var before: int=applied()
	await frames(3)
	check(float(looping._frame)>0.0 and applied()>before,"visible loop advances and applies frames")
	holder.hide()
	await frames(1)
	var held: float=float(looping._frame)
	before=applied()
	await frames(5)
	check(float(looping._frame)>held,"hidden loop keeps the authored clock")
	check(applied()==before,"hidden loop applies no frame: %d"%(applied()-before))
	check(bool(looping._hidden_clock),"hidden loop marks a pending refresh")
	holder.show()
	check(not bool(looping._hidden_clock) and applied()>before,"shown loop applies its current frame at once")
	var shown_at: float=float(looping._frame)
	await frames(3)
	check(float(looping._frame)>shown_at,"shown loop keeps advancing")
	# Entering the tree under a hidden parent.
	holder.hide()
	var late: Node2D=player()
	late.play("move",true)
	holder.add_child(late)
	await frames(1)
	before=applied()
	await frames(2)
	check(applied()==before and bool(late._hidden_clock),"loop under a hidden parent applies nothing")
	# Hidden loop wraps like the full path.
	var short: Node2D=player(4)
	holder.add_child(short)
	short.play("move",true)
	await frames(10)
	check(float(short._frame)<4.0 and bool(short._playing),"hidden loop wraps to its start: %s"%short._frame)
	# One-shot clips still run (and finish) while hidden.
	var once: Node2D=player(3)
	holder.add_child(once)
	var finished: Array=[]
	once.clip_finished.connect(func(n: String): finished.append(n))
	once.play("move",false)
	await frames(20)
	check(finished==["move"] and not bool(once._playing),"hidden one-shot finishes: %s"%[finished])
	holder.show()
	await frames(1)
	looping.stop()
	check(not looping.is_processing(),"stopped scene has no callback")
	holder.queue_free()
	print("UI_HIDDEN_LOOP_PAUSE_RESULT "+JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
