extends SceneTree
## 작위 심사 결과 on the actual Main with the original pack: a donation review
## through the 작위 window opens the original letter, a touch opens it, the
## result stands, a touch closes only that screen, and what was saved is what
## it showed. Needs an empty profile.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const RESULT=preload("res://scripts/ui/original_ui/source_main_title_result.gd")
const MARKER="TITLE_RESULT_ORIGINAL_RESULT"
var checks: int=0
var failures: Array[String]=[]
var world: Node
var window: RefCounted

func _initialize() -> void:
	if PRESENCE.absent(self,MARKER,"the original 작위 result letter on actual Main"):return
	if RESULT._light_picture().is_empty():
		print(MARKER," ",JSON.stringify(PRESENCE.skipped({"checks":0,"failures":[]},false,"CharSelectEffect_LightBall of add-on a9")))
		quit(0)
		return
	_run.call_deferred()

func check(ok: bool, what: String) -> bool:
	checks+=1
	if not ok:
		failures.append(what)
		printerr("TITLE_RESULT_FAIL ",what)
	return ok

func frames(count: int) -> void:
	for i: int in count:await process_frame

func touch(at: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.position=at
		event.pressed=pressed
		root.push_input(event,true)
		await process_frame
	await frames(3)

func until(clip: String) -> bool:
	for i: int in 3000:
		if window._result_screen.current_clip()==clip:return true
		await process_frame
	return false

func seen(_name: String) -> void:
	pass

func _run() -> void:
	root.size=Vector2i(2000,897)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-100000
	if check(not FileAccess.file_exists(world.save_path()) and QA.enter_game(world),"empty profile"):
		await frames(20)
		world.field_population.set_process(false)
		world._clear_monsters()
		await exercise()
	print(MARKER," ",JSON.stringify({"checks":checks,"failures":failures}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func exercise() -> void:
	var titles: RefCounted=world.titles
	if not check(titles.source.problem.is_empty(),"title definitions"):return
	world.level=90
	world.inventory[titles.source.powder_record.name]=1000000
	var hud: Node=world.hud
	var opened: Dictionary=hud.original_main_ui_controller.try_open_feature_window("titles")
	window=hud.original_main_ui_controller.feature_window("titles")
	if not check(window!=null and window.is_open(),"작위 window: "+str(opened)):return
	await frames(5)
	# Real donation reviews, one with each result (the fixture sets only the odds).
	for success: bool in [false,true]:
		var stage: Dictionary=titles.next_stage()
		stage.probability_raw=int(titles.policy.donation_denominator) if success else 0
		var before: int=titles.state.achieved.size()
		window._review("donation")
		await frames(3)
		var dialog: Node=hud.find_child("TwilightConfirmation",true,false)
		if not check(dialog!=null,"review dialog"):return
		dialog._accept()
		await frames(2)
		var screen: RefCounted=window._result_screen
		if not check(screen!=null and screen.is_open(),"the original letter opens: "+str(hud.message_label.text)):return
		check(titles.state.last_result.success==success,"the fixture's result")
		check(not window._scene.visible,"the covered window is not drawn")
		check(screen.shown.success==success and titles.state.achieved.size()==before+int(success),"it shows the saved result")
		check(str(stage.name) in screen.shown.result and world.character_display_name in screen.shown.letter,"its own title and character: "+str(screen.shown))
		check(await until("Fx_Loop"),"the closed letter waits for a touch")
		await frames(20)
		await seen("wait_%s" % success)
		await touch(root.get_visible_rect().size*0.5)
		check(screen.current_clip()=="Fx_Open_Down","a touch opens it: "+screen.current_clip())
		await frames(20)
		await seen("open_%s" % success)
		if success:
			var lines: Array=screen._scene.find_children("*","Node2D",true,false).filter(func(n: Node) -> bool:return n.has_meta("source_text")) \
				.map(func(n: Node) -> String:return str(n.get_meta("source_text").original_options.text))
			var gained: Array[String]=window._stage_lines(titles,stage)
			check(not gained.is_empty() and gained.all(func(t: String) -> bool:return t in lines),"every gained option has its line: "+str(lines))
			check(screen.shown.badge.get("ok",false) and str(screen.shown.flag).begins_with("Icn_Symbol_"),"the stage's own badge and flag")
		check(await until("Fx_SuccessLoop" if success else "Fx_FailLoop"),"the result stands")
		await frames(20)
		await seen("result_%s" % success)
		if success:root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		else:await touch(root.get_visible_rect().size*0.5)
		await frames(5)
		check(not screen.is_open() and window.is_open() and window._scene.visible,("the back key" if success else "a touch")+" closes only the letter")
	var unknown: Dictionary=RESULT.pictures({"id":-1,"main":-1})
	check(unknown.flag=="" and not unknown.badge.get("ok",false),"a title without table rows has no flag and no badge: "+str(unknown))
