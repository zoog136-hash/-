extends SceneTree
## 작위 심사 결과 on the actual Main with the original pack: a donation review
## through the 작위 window opens the original letter, a touch opens it, the
## result stands, a touch closes only that screen, and what was saved is what
## it showed. Needs an empty profile.
const DOUBLE_TAP=preload("res://tests/support/double_tap.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const RESULT=preload("res://scripts/ui/original_ui/source_main_title_result.gd")
const WINDOW=preload("res://scripts/ui/original_ui/source_main_title_window.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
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

static func picture(scene: Node2D, out: Dictionary, suffix: String) -> String:
	var at: Dictionary=WINDOW._locate(scene,out,suffix)
	var node: Variant=at.player.source_nodes.get(at.offset) if at.get("ok",false) else null
	return str(node.get_meta("source523_original_asset").provenance.member.path).get_file() if node is Node2D and node.visible and node.has_meta("source523_original_asset") else ""

func button_at(scene: Node2D, out: Dictionary, suffix: String) -> Vector2:
	var at: Dictionary=WINDOW._locate(scene,out,suffix)
	if not check(at.get("ok",false),"button "+suffix):return Vector2.ZERO
	var area: Control=at.player.source_nodes[at.offset].get_meta("source_button")._input_area
	return area.get_global_transform_with_canvas()*(area.size*0.5)

## The window's own pictures per stage and the upgrade popup, by touches.
func window_pictures(titles: RefCounted) -> void:
	for entry: Array in [WINDOW.LOCKED_TEXT,WINDOW.CHALLENGE_TEXT,WINDOW.ASK_TEXT]:
		check(str(SOURCE.row(entry[0],entry[1]).get("Description","")).strip_edges()==entry[2],"original sentence %d" % entry[1])
	var held: Array=titles.state.achieved.duplicate()
	var seen_grades: Dictionary={}
	for count: int in [0,1,4,9,13,18,25]:
		titles.state.achieved.clear()
		for stage: Dictionary in titles.source.stages.slice(0,count):titles.state.achieved.append(int(stage.id))
		window.refresh()
		var current: Dictionary=titles.source.stages[maxi(0,count-1)]
		var main: Dictionary=SOURCE.row("MainTitle",int(current.main))
		var file: Callable=func(asset: int) -> String:return str(SOURCE.related("AssetView","AssetId",asset)[0].FilePath).get_file()
		check(WINDOW.ICON_ASSETS.get(int(main.IconID))==int(SOURCE.row("Icon",int(main.IconID)).AssetID),"icon asset of MainTitle %d" % int(current.main))
		check(picture(window._scene,window._out,"Title_List_Symbol/Nd_Symbol/Sp_Symbol_01")==file.call(int(main.SymbolID)),"%d titles: the current title's flag stands in front" % count)
		var icon: Dictionary=WINDOW._locate(window._scene,window._out,"Nd_Symbol/Nd_Icon/Icon")
		check(str(icon.player._resolved_assets.get(icon.offset,{}).get("provenance",{}).get("member",{}).get("path","")).get_file()==file.call(int(WINDOW.ICON_ASSETS[int(main.IconID)])),"%d titles: its own icon" % count)
		check(int(window.last_result.filled.flags)==mini(3,6-[8,18,28,38,48,62].find(int(current.main))),"%d titles: the next titles' flags behind it: %d" % [count,int(window.last_result.filled.flags)])
		var built: Dictionary=window._badge_row(maxi(0,count-1),"",Vector2.ZERO)
		check(int(built.get("pictures",0))==1,"%d titles: the stage's own numeral" % count)
		seen_grades[int(main.GradeID)]=built.scene.find_children("*","Node2D",true,false).filter(func(n: Node) -> bool:return n.has_meta("original_ui_source") and int(n.get_meta("original_ui_source").node_offset) in [8760,8320,7924,7528,7136,6744]).map(func(n: Node) -> int:return int(n.get_meta("original_ui_source").node_offset))
		built.scene.free()
	check(seen_grades=={1:[8760],2:[8320],3:[7924],4:[7528],5:[7136]},"each grade has its own row background: "+str(seen_grades))
	window._popup=true
	window.refresh()
	check(not window._popup and window._popup_scene==null,"after the last title no empty 승급 심사 opens")
	titles.state.achieved.assign(held)
	window.refresh()
	await frames(3)
	var scene: Node2D=window._scene
	var rows: Dictionary=window._scrolls["/Nd_Badge/ListView"].mounted
	check(rows.size()<=8 and int(window.last_result.filled.stages)==25,"only the stages in view are mounted: %d" % rows.size())
	await touch(rows[held.size()].get_global_transform_with_canvas().origin)
	if not check(window._popup and is_instance_valid(window._popup_scene) and window._scene==scene,"the next stage opens the popup over the same window"):return
	check(window._quest_rows.size()==titles.next_stage().quests.size(),"every quest of the stage")
	for row: Dictionary in window._quest_rows:
		check(row.spec["Nd_Probability/Label_20%"].text=="10%" and row.spec["Nd_Probability/Label_100%"].has("exclude") and float(titles.policy.quest_success_percent)==10.0,"the odds are the game's own")
	var other: Dictionary=window._quest_rows[1]
	await touch(button_at(other.scene,other.out,"Nd_CheckBox/Btn_Normal"))
	check(window._popup and window._quest==int(titles.next_stage().quests[1]) and other==window._quest_rows[1] and other.spec["Nd_CheckBox/Btn_Pressed"].visible,"a checkbox chooses its quest in place")
	await touch(at(window._quest_rows[0],"Nd_Normal/Label"))
	check(window._popup and window._quest==int(titles.next_stage().quests[0]),"a press on a quest's name chooses it too")
	var box: Dictionary=WINDOW._locate(window._popup_scene,window._popup_out,"Nd_Donation/Label_Notice")
	await touch(box.player.source_nodes[box.offset].get_global_transform_with_canvas().origin)
	check(window._popup,"a press inside the box keeps the popup")
	var tried: String="오늘 일반 심사 %d / %d" % [WINDOW._used_today(titles),int(titles.source.daily_limit)]
	check(tried in window._main_lines(titles),"the day's tries can be read before a quest is accepted")
	var labels: Array=window._popup_scene.find_children("*","Node2D",true,false).filter(func(n: Node) -> bool:return n.has_meta("source_text") and n.is_visible_in_tree()).map(func(n: Node) -> String:return str(n.get_meta("source_text").original_options.text))
	check("상급 축복의 가루" in labels and not labels.any(func(t: String) -> bool:return "#" in t or "원본" in t),"the donated item by its original name")
	# ? and X lie under the popup: a touch there closes only the popup.
	for suffix: String in ["Btn_Help","Nd_TopMenu/Btn_Close"]:
		var place: Vector2=button_at(window._scene,window._out,suffix)
		await touch(place)
		check(not window._popup and window.is_open() and (window._help_box==null or not window._help_box.is_open()),suffix+" under the popup opens nothing")
		window._stage_pressed(held.size())
		await frames(3)
	window._close_popup()
	world.hud.message_label.text=""
	await frames(3)
	await touch(button_at(window._scene,window._out,"Btn_Help"))
	check(window._help_box.is_open() and str(world.hud.message_label.text).is_empty(),"the help opens without a message over it: "+str(world.hud.message_label.text))
	window._help_box.close()
	await touch(rows[held.size()+1].get_global_transform_with_canvas().origin)
	check(not window._popup and str(world.hud.message_label.text)==WINDOW.LOCKED_TEXT[2],"a later stage says why it is closed")

func at(row: Dictionary, suffix: String) -> Vector2:
	var located: Dictionary=WINDOW._locate(row.scene,row.out,suffix)
	return located.player.source_nodes[located.offset].get_global_transform_with_canvas().origin+Vector2(12,0)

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
	await window_pictures(titles)
	# Real donation reviews, one with each result (the fixture sets only the odds).
	for success: bool in [false,true]:
		var stage: Dictionary=titles.next_stage()
		stage.probability_raw=int(titles.policy.donation_denominator) if success else 0
		var before: int=titles.state.achieved.size()
		window._review("donation")
		await frames(3)
		var dialog: Node=hud.find_child("TwilightConfirmation",true,false)
		if not check(dialog!=null,"review dialog"):return
		var asked: String=dialog._pages[0]
		check(asked.begins_with(WINDOW.ASK_TEXT[2]) and asked.contains("%s개" % WINDOW._number(int(stage.cost))) and asked.contains("성공 확률 %s" % ("100%" if success else "0%")) and asked.contains("사라집니다"),
			"the review names the price, the real odds and the loss: "+asked)
		dialog._accept()
		await frames(2)
		var screen: RefCounted=window._result_screen
		if not check(screen!=null and screen.is_open(),"the original letter opens: "+str(hud.message_label.text)):return
		check(titles.state.last_result.success==success,"the fixture's result")
		check(not window._scene.visible,"the covered window is not drawn")
		check(screen.shown.success==success and titles.state.achieved.size()==before+int(success),"it shows the saved result")
		check(str(stage.name) in screen.shown.result and world.character_display_name in screen.shown.letter,"its own title and character: "+str(screen.shown))
		if not success:
			# The same saved result once more, skipped from its first frame. The
			# World runs meanwhile and draws random numbers of its own.
			var skipped: Dictionary=await DOUBLE_TAP.skip(self,world,window,root.get_visible_rect().size*0.5,true)
			check(DOUBLE_TAP.good(skipped) and screen.is_open() and screen.current_clip()=="Fx_FailLoop","two quick taps open the letter down to its result: %s %s" % [skipped,screen.current_clip()])
			await preload("res://tests/support/touch_calm.gd").wait(self)
			var shown: Dictionary=screen.shown
			screen.close()
			window._show_result(titles,stage)
			screen=window._result_screen
			check(screen.is_open() and screen.shown.result==shown.result,"the letter opens again")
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
