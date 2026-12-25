extends SceneTree
## 강화 and 각성 results.
##  - 강화 (단일·다중): the original 강화 결과 screen (Enchant_Result.csb) opens
##    on the committed outcome (Fx_Enchant_Result, Enchant_Popup_Message
##    banner, stat lines) and closes by itself, or at once on a touch (user
##    decision 2026-12-26 "강화확인창 없에라"). The second touch of a double tap
##    rolls nothing.
##  - 각성 (변신·인형·성물 옵션 각성, 스킬 각성: all present through
##    Change_Upgrade_Skill_Awaken.csb): Start / Fx_Loop with Panel_Touch
##    "화면을 터치해 주세요." first; a touch plays Fx_Touch_Active and the
##    committed branch; the next touch closes it.
## Always (no original files): both state machines on opaque player doubles,
## the enchant window's routing.
## With an original UI pack (TWILIGHT_TAP_REVEAL_UI=<main_pack dir>, a pack
## with Enchant_Result such as ui46): actual Main, real enchant transactions
## (single and 다중) and the actual awakening result scene, by real touches.
##   godot --headless --path <repo> --script res://tests/enchant_awakening_tap_reveal_test.gd
const DOUBLE_TAP=preload("res://tests/support/double_tap.gd")
const ENCHANT_WINDOW=preload("res://scripts/ui/original_ui/source_main_enchant_window.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const RESULT_SCREEN=preload("res://scripts/ui/original_ui/source_main_enchant_result_window.gd")
const AWAKEN=preload("res://scripts/ui/original_ui/source_main_awakening_result_window.gd")
const KIT=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

## An opaque stand-in for sprite_scene's playback surface.
class Clips extends Node2D:
	var source_tree: Dictionary={}
	var calls: Array[String]=[]
	var playing: bool=false
	var clip: String=""
	var frame: float=0.0
	var repeat: bool=false
	func _init(clips: Array) -> void:
		var list: Array=[]
		for entry: Array in clips:list.append({"name":entry[0],"startIndex":entry[1],"endIndex":entry[2]})
		source_tree={"animationList":list}
	func play(name: String, loop: bool=false) -> Dictionary:
		for entry: Dictionary in source_tree.animationList:
			if entry.name==name:
				clip=name
				repeat=loop
				playing=true
				frame=float(entry.startIndex)
				calls.append(name+("*" if loop else ""))
				return {"ok":true}
		return {"ok":false}
	func stop() -> void:
		playing=false
		calls.append("stop")
	func seek_frame(at: float) -> void:
		frame=at
		calls.append("seek:%d" % int(at))
	func playback_status() -> Dictionary:
		return {"playing":playing,"clip":clip,"frame":frame,"loop":repeat}
	## The running clip reaches its end (a repeating clip never ends).
	func finish() -> void:
		if not repeat:playing=false

class FakeScreen extends RefCounted:
	signal finished
	var opened: Array=[]
	var open_now: bool=false
	func configure(_pack: RefCounted, _hud: Node) -> Dictionary:return {"ok":true}
	func open(_parent: Node, data: Dictionary, _settings: Dictionary={}) -> Dictionary:
		opened.append(data)
		open_now=true
		return {"ok":true}
	func is_open() -> bool:return open_now
	func close() -> void:open_now=false

class FakeInventory extends RefCounted:
	var inventory: Dictionary={}
	func _find_item_record(_reference: String) -> Dictionary:return {}
	func _item_visual_record(_reference: String, fallback: Dictionary) -> Dictionary:return fallback

class ProofWindow extends "res://scripts/ui/original_ui/source_main_enchant_window.gd":
	var refreshes: int=0
	func _restage() -> Dictionary:
		refreshes+=1
		return {"ok":true,"handled":true}

class FakeHud extends Node:
	signal enhancement_requested(scroll_name: String, target_name: String)
	var lineage_inventory_ui: FakeInventory=FakeInventory.new()
	var asked: Array=[]
	func confirm_action(title: String, body: String, _action: String, _callback: Callable, _maximum: int=0) -> Control:
		asked.append([title,body])
		return null
	func show_message(_text: String) -> void:pass

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ENCHANT_AWAKENING_TAP_REVEAL_FAIL: ",label)
	return ok

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_awakening_flow(false)
	_awakening_flow(true)
	await _screen_flow(false,"success")
	await _screen_flow(false,"destroy")
	await _screen_flow(true,"decrease")
	await _window_routing()
	_sources()
	var ui: String=OS.get_environment("TWILIGHT_TAP_REVEAL_UI")
	if not ui.is_empty():
		var saved: Dictionary={}
		_snapshot("user://",saved)
		await _actual(ui)
		_restore("user://",saved)
	else:
		evidence["actual"]="no original UI pack given: actual Main part skipped"
	print("ENCHANT_AWAKENING_TAP_REVEAL_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not ui.is_empty(), "original enchant/awakening result screens on actual Main", "TWILIGHT_TAP_REVEAL_UI")))
	quit(0 if failures.is_empty() else 1)

## --- Always ----------------------------------------------------------------

const AWAKEN_CLIPS: Array=[["Start",5,50],["Fx_Loop",55,175],["Fx_Touch_Active",180,225],["Fx_Success_Active",230,315],["Fx_Success_Loop",320,480],["Fx_Fail_Active",540,614],["Fx_Fail_Loop",615,702]]

func _awakening_flow(steady: bool) -> void:
	var page=AWAKEN.new()
	var scene:=Clips.new(AWAKEN_CLIPS)
	root.add_child(scene)
	page._scene=scene
	page._succeeded=not steady
	page._steady=steady
	page._waiting=true
	page._held=false
	var tag: String="reduced motion " if steady else ""
	if steady:
		page._settle(AWAKEN.WAIT_LOOP)
		check(scene.frame==175.0 and not scene.playing,tag+"the touch prompt (Fx_Loop) is the first settled frame")
	else:
		scene.play(AWAKEN.WAIT_INTRO,false)
		page._queue.assign([AWAKEN.WAIT_LOOP])
		scene.finish()
		page._after_frame()
		check(scene.clip=="Fx_Loop" and scene.repeat,"after Start the touch prompt loop repeats")
		for i: int in range(500):page._after_frame()
		check(page._waiting and not page._held and scene.clip=="Fx_Loop","no outcome and no close without a touch")
	check(not scene.calls.any(func(c: String) -> bool: return c.begins_with("Fx_Success") or c.begins_with("Fx_Fail")),tag+"the outcome clips do not play before the touch: "+str(scene.calls))
	page.advance_or_dismiss()
	var branch: String="Fx_Success" if not steady else "Fx_Fail"
	if steady:
		check(page._held and scene.frame==702.0,tag+"one touch settles the outcome loop's last frame")
	else:
		check(scene.clip=="Fx_Touch_Active" and not page._held,"the touch plays Fx_Touch_Active first")
		scene.finish();page._after_frame()
		check(scene.clip==branch+"_Active","then the committed branch reveals")
		scene.finish();page._after_frame()
		check(scene.clip==branch+"_Loop","then its outcome loop")
		scene.finish();page._after_frame()
		check(page._held and scene.frame==480.0 and not scene.playing,"the outcome settles on its opaque last frame and stays")
	check(page.is_open(),tag+"the outcome stays until another touch")
	page.advance_or_dismiss()
	check(not page.is_open(),tag+"the second touch closes it")

const SCREEN_CLIPS: Array=[["Fx_Result_EndLoop",300,420],["Fx_Result_Start",5,25],["Fx_Result_EndText",95,125],["Fx_Result_StartLoop",26,90]]

func _screen_flow(steady: bool, outcome: String) -> void:
	var screen=RESULT_SCREEN.new()
	var scene:=Clips.new(SCREEN_CLIPS)
	root.add_child(scene)
	screen._scene=scene
	screen._steady=steady
	screen._tree_ref=weakref(self)
	screen.result={"kind":"success" if outcome=="success" else "fail","outcome":outcome,"text":"t","from":3,"to":4}
	var closed: Dictionary={"n":0}
	screen.finished.connect(func() -> void: closed.n+=1)
	var tag: String=("reduced motion " if steady else "")+outcome+": "
	screen._reveal()
	if not steady:
		check(scene.clip=="Fx_Result_EndText" and not screen.is_held(),tag+"it opens on the outcome: Fx_Result_EndText")
		scene.finish();screen._after_frame()
	check(screen.is_held() and scene.clip==("Fx_Result_EndLoop" if not steady else scene.clip),tag+"the settled outcome")
	for i: int in range(500):screen._after_frame()
	check(screen.is_open() and int(closed.n)==0,tag+"it stays until its time is up")
	screen._time_up(screen._clock-1)
	check(screen.is_open(),tag+"an older timer closes nothing")
	await create_timer(RESULT_SCREEN.SECONDS+0.1).timeout
	check(not screen.is_open() and int(closed.n)==1,tag+"then it closes by itself, once")

## The enchant window hands every committed roll to the 강화 결과 screen
## (single: one outcome; 다중: one line per target) without a confirmation,
## blocks its own buttons meanwhile and ends when the screen closes.
func _window_routing() -> void:
	var hud:=FakeHud.new()
	root.add_child(hud)
	var parent:=Node2D.new()
	root.add_child(parent)
	var window:=ProofWindow.new()
	var screen:=FakeScreen.new()
	window._hud=weakref(hud)
	window._parent=weakref(parent)
	window._scene=Node2D.new()
	parent.add_child(window._scene)
	window._screen=screen
	screen.finished.connect(window._screen_finished)
	window._scroll="갑옷 마법 주문서"
	window._candidates=[{"name":"판금 갑옷 · 원본#20","target_id":"a","level":4,"count":1,"stats_now":{"defense":7.0},"stats_next":{"defense":8.0}}]
	window._selected="a"
	check(window.present_result("success",4,5) and window.is_presenting(),"a committed roll opens the result screen")
	var data: Dictionary=screen.opened[0] if not screen.opened.is_empty() else {}
	check(str(data.get("outcome",""))=="success" and int(data.get("from",-1))==4 and int(data.get("to",-1))==5 and str(data.get("text",""))=="강화에 성공하였습니다.","the screen gets the committed outcome: "+str(data))
	check(not str(data.get("title","")).contains("원본#"),"no developer key in the screen title")
	window.update("갑옷 마법 주문서",[{"name":"판금 갑옷 · 원본#20","target_id":"a","level":5,"count":1,"stats_now":{"defense":8.0}}])
	var rows: Array=(data.get("rows") as Callable).call() if data.get("rows") is Callable else []
	check(rows.size()==2 and rows[0].next=="+5" and rows[1].label=="AC" and rows[1].now=="-7" and str(rows[1].next).begins_with("-8"),"stat lines are the saved before / after rows: "+str(rows))
	var blocker: Control=window._blocker
	var touch:=InputEventScreenTouch.new()
	touch.pressed=true
	if is_instance_valid(blocker):blocker.gui_input.emit(touch)
	check(window.is_presenting(),"a touch under the screen does not end the result (the screen owns touches)")
	check(hud.asked.is_empty(),"no 강화 확인 dialog")
	screen.close()
	screen.finished.emit()
	check(not window.is_presenting() and window._pending_result_refresh.is_empty() and window.refreshes==1,"closing the screen ends the result and applies the refreshed rows once")
	# 다중 강화: one line per target.
	window._presentation={}
	window._candidates=[{"name":"장검","target_id":"x","level":2},{"name":"단검","target_id":"y","level":0}]
	var before: Array=[{"name":"장검","target_id":"x","level":0},{"name":"단검","target_id":"y","level":0},{"name":"활","target_id":"z","level":1}]
	var multi: Dictionary=window._multi_detail(hud,before,{"stop":""})
	check((multi.rows as Array).size()==3 and multi.rows[0].next=="+2" and multi.rows[2].next=="소실" and str(multi.outcome)=="success","다중 강화 lists each target's start and result: "+str(multi.rows))
	check(window.present("fail","다중 강화 중단",multi) and screen.opened.size()==2 and screen.opened[1].get("multi",false),"다중 강화 opens the same result screen")
	window.end_presentation()
	check(not screen.is_open(),"ending the result closes the screen")
	# A pack without the screen keeps the earlier in-window result.
	window._screen=null
	window._presents=false
	check(not window.present("success","x") and not window.is_presenting(),"no screen and no in-window members: the HUD fallback is used")
	window._scene.queue_free()
	parent.queue_free()
	hud.queue_free()
	await process_frame

func _sources() -> void:
	for path: String in ["res://scripts/ui/original_ui/source_main_enchant_result_window.gd","res://scripts/ui/original_ui/source_main_awakening_result_window.gd"]:
		var text: String=FileAccess.get_file_as_string(path)
		check(not text.contains("confirm_action"),"no confirmation in "+path.get_file())
		check(path.contains("enchant") or not text.contains("create_timer"),"no timer in "+path.get_file())
	check(RESULT_SCREEN.new().required_members().has("UI/FloatingUi/Enchant_Result.csb"),"the screen needs the original Enchant_Result scene")

## --- Actual Main with an original UI pack --------------------------------------

func _frames(n: int) -> void:
	for i: int in range(n):await process_frame

func _tap(at: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=0
		event.position=at
		event.pressed=pressed
		root.push_input(event,true)
		await process_frame

## Regression (user report 2026-12-07): Enchant_All's Fx_Enchant_Start light
## streak (Fx_Seet_Enchant, 주문서 slot -> 대상 slot) plays on every roll
## before the 강화 결과 screen; a touch does not skip it.
func _beam(window: Variant, screen: RefCounted, tag: String) -> void:
	var NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
	check(window.is_presenting() and window._presentation.get("beam",false) and window._presentation.get("played",[])==["Fx_Enchant_Start"] and not screen.is_open(),
		tag+"Fx_Enchant_Start plays before the result screen: "+str(window._presentation.get("played",[]))+" "+window.presentation_problem())
	var fx: Dictionary=NamedTree.locate(window._scene,window._last_out,window.P_FX)
	var node: Variant=fx.player.source_nodes.get(fx.offset) if fx.get("ok",false) else null
	check(node is Node2D and (node as Node2D).is_visible_in_tree(),tag+"the streak layer is shown over the window")
	var streak_seen: bool=false
	for i: int in range(30):
		await process_frame
		var beam: Dictionary=NamedTree.locate(window._scene,window._last_out,window.P_FX+"/Fx_Enchant/Fx_Seet_Enchant")
		if beam.get("ok",false) and _visible_node(beam.player.source_nodes.get(beam.offset)):streak_seen=true
		if streak_seen:break
	if not streak_seen:
		for i: int in range(60):
			await process_frame
			var beam: Dictionary=NamedTree.locate(window._scene,window._last_out,window.P_FX+"/Fx_Enchant/Fx_Seet_Enchant")
			if beam.get("ok",false) and _visible_node(beam.player.source_nodes.get(beam.offset)):
				streak_seen=true
				break
	check(streak_seen,tag+"the Fx_Seet_Enchant streak sprite is drawn")
	var blocker: Control=window._blocker
	if is_instance_valid(blocker):await _tap(_center(blocker) if blocker.size.x<4000.0 else Vector2(800,450))
	check(window.is_presenting() and not screen.is_open(),tag+"a touch does not skip the streak")
	for i: int in range(240):
		if screen.is_open():break
		await process_frame
	check(screen.is_open() and not window._presentation.get("beam",false),tag+"the result screen follows the streak")

static func _visible_node(node: Variant) -> bool:
	if not node is Node2D or not (node as Node2D).is_visible_in_tree():return false
	var sprite: Variant=(node as Node2D).get_meta("source_sprite") if (node as Node2D).has_meta("source_sprite") else null
	var color: Color=(node as Node2D).get_meta("source_display_color",Color.WHITE)
	return color.a>0.05 and (sprite==null or (sprite is Sprite2D and (sprite as Sprite2D).texture!=null))

func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas()*(control.size*0.5)

## [text, shown] of the original text node at `suffix` in a kit window.
func _text(window: RefCounted, suffix: String) -> Array:
	var located: Dictionary=KIT._locate(window._scene,window._out,suffix)
	if not located.get("ok",false):return ["",false]
	var node: Node2D=located.player.source_nodes.get(located.offset)
	if not is_instance_valid(node):return ["",false]
	var owner: Variant=node.get_meta("source_text") if node.has_meta("source_text") else null
	var text: String=""
	if owner is Object and owner.get("source_lines")!=null:text="\n".join(owner.get("source_lines"))
	elif owner is Object and owner.get("_options") is Dictionary:text=str(owner.get("_options").get("text",""))
	var color: Color=node.get_meta("source_display_color",Color.WHITE)
	return [text.strip_edges(),node.is_visible_in_tree() and color.a>0.5]

func _shown(window: RefCounted, suffix: String) -> bool:
	var located: Dictionary=KIT._locate(window._scene,window._out,suffix)
	if not located.get("ok",false):return false
	var node: Node2D=located.player.source_nodes.get(located.offset)
	return is_instance_valid(node) and node.is_visible_in_tree() and node.get_meta("source_display_color",Color.WHITE).a>0.05

func _confirmations(hud: Node) -> int:
	var count: int=0
	for node: Node in hud.find_children("TwilightConfirmation","",true,false):
		if node is CanvasItem and (node as CanvasItem).is_visible_in_tree():count+=1
	return count

func _actual(ui: String) -> void:
	var pack=load("res://scripts/ui/original_ui/source_pack.gd").new()
	var opened: Dictionary=pack.open(ui,FileAccess.get_sha256(ui.path_join("original_ui.json")))
	if not check(opened.get("ok",false),"the original UI pack opens: "+str(opened.get("error",""))):return
	if not check(pack.manifest.scenes.has(RESULT_SCREEN.ROOT),"the pack has Enchant_Result"):return
	root.size=Vector2i(1600,900)
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.set_physics_process(false)
	world.field_population.set_process(false)
	world.save_timer=-100000
	if not check(preload("res://tests/qa_class_selection.gd").enter_game(world),"actual Main class entry"):
		world.queue_free()
		return
	var hud: Node=world.hud
	# With the pack installed Main mounts its own controller a few frames later
	# and frees any other one, so that one is used; without it, one is made here.
	for i: int in range(600):
		if is_instance_valid(hud.original_main_ui_controller) or OS.get_environment("TWILIGHT_SOURCE_UI_SHA256").is_empty():break
		await process_frame
	var controller: Node=hud.original_main_ui_controller if is_instance_valid(hud.original_main_ui_controller) else null
	if controller==null:
		controller=load("res://scripts/ui/original_ui/source_main_hud.gd").new()
		hud.add_child(controller)
		controller._pack=pack
		controller._hud=weakref(hud)
		controller._coordinates=Node2D.new()
		hud.get_node("Root").add_child(controller._coordinates)
		hud.original_main_ui_controller=controller
	world.presentation_settings["reduced_motion"]=false
	world.presentation_settings["impact_intensity"]=1.0
	await _enchant(world,hud,controller)
	await _awakening(world,hud,controller,true)
	await _awakening(world,hud,controller,false)
	world.source_save_blocked=true
	world.queue_free()
	await _frames(3)

func _enchant(world: Node, hud: Node, controller: Node) -> void:
	# Original items with their receipts: the older name-only sword and scroll of
	# this fixture are no items of the installed tables, so the window had no target.
	world.inventory={}
	world.item_instances={}
	world.enhancement_levels={}
	world.equipped_items={}
	world.gold=10000000
	world._sync_item_instances()
	if not check(preload("res://scripts/loot/patch523_item_inventory.gd").commit(world,[{"item_class_id":27,"amount":3,"bless_raw":1,"enchant":0},{"item_class_id":137,"amount":30,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"original swords and weapon scrolls issued"):return
	var scroll:=""
	var scroll_ref:=""
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0))==137:
			scroll=str(world.item_instances[uid].name)
			scroll_ref=scroll+"@@@"+uid
	world._update_hud()
	world._on_inventory_item_activated(scroll_ref)
	await _frames(4)
	var window: Variant=controller.enchant_window()
	if not check(window!=null and controller.enchant_window_is_open() and window.result_screen()!=null,"the enchant window opens with the original result screen: "+str(hud.original_main_ui_status.get("enchant_window",{}))):return
	var screen: RefCounted=window.result_screen()
	var chosen: String=window.selected()
	var id: String=str(world._parse_enhancement_target(chosen).get("id",""))
	var level_before: int=int(world.item_instances.get(id,{}).get("level",0))
	var scrolls: int=int(world.inventory.get(scroll,0))
	# 강 화 시 작 by a real touch.
	var start: Dictionary=preload("res://scripts/ui/original_ui/source_main_named_tree.gd").locate(window._scene,window._last_out,"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant")
	var button: Variant=start.player.source_nodes.get(start.offset).get_meta("source_button") if start.get("ok",false) else null
	var area: Variant=button.get("_input_area") if is_instance_valid(button) else null
	if not check(area is Control,"강 화 시 작 is touchable"):return
	# A guaranteed 안전 구간 success (+0) has no result screen, but the
	# streak still plays on the roll.
	var target_row: Dictionary=window._entry()
	evidence["safe_probe"]={"level":level_before,"safe_level":target_row.get("safe_level"),"success":target_row.get("success_chance"),"destroy":target_row.get("destroy_chance")}
	await _tap(_center(area))
	await _frames(4)
	if int(world.item_instances.get(id,{}).get("level",0))>level_before and not screen.is_open():
		check(window.is_presenting() and window._presentation.get("beam_only",false) and window._presentation.get("played",[])==["Fx_Enchant_Start"],"a safe success plays Fx_Enchant_Start: "+window.presentation_problem())
		for i: int in range(240):
			if not window.is_presenting():break
			await process_frame
		check(not window.is_presenting() and not screen.is_open(),"the safe success streak ends by itself without a result screen")
		await _frames(4)
	# Leave the 안전 구간 so the roll presents its result.
	var safe: int=int(target_row.get("safe_level",6))
	world.item_instances[id]["level"]=safe
	world._update_hud()
	world._on_inventory_item_activated(scroll_ref)
	await _frames(4)
	window=controller.enchant_window()
	window.select_target(chosen)
	await _frames(2)
	level_before=int(world.item_instances.get(id,{}).get("level",0))
	scrolls=int(world.inventory.get(scroll,0))
	start=preload("res://scripts/ui/original_ui/source_main_named_tree.gd").locate(window._scene,window._last_out,"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant")
	button=start.player.source_nodes.get(start.offset).get_meta("source_button") if start.get("ok",false) else null
	area=button.get("_input_area") if is_instance_valid(button) else null
	if not check(area is Control,"강 화 시 작 is touchable at +%d" % level_before):return
	await _tap(_center(area))
	await _frames(4)
	check(_confirmations(hud)==0,"강 화 시 작 opens no confirmation")
	var saved: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(int(world.inventory.get(scroll,0))==scrolls-1 and saved is Dictionary and int(saved.inventory.get(scroll,0))==scrolls-1,"the roll is committed and saved before the result shows")
	var level_after: int=int(world.item_instances.get(id,{}).get("level",-1))
	await _beam(window,screen,"single: ")
	if not check(screen.is_open(),"the 강화 결과 screen opens: "+window.presentation_problem()+" "+str(screen.last_result)):return
	var opened: int=Time.get_ticks_msec()
	var asked: Callable=func() -> bool:return ["Fx_Seet_Loop/Label_Confilm","Fx_Seet_Loop/Label_TouchScreen_B","Label_TouchScreen"].any(func(name: String) -> bool:return _shown(screen,name))
	check(not asked.call(),"no 결과 확인 and no 화면을 터치하세요")
	var kind: String="Success" if level_after>level_before else "Fail"
	var input: Control=screen._scene.get_node("EnchantResultScreenTouch")
	for i: int in range(240):
		if screen.is_held():break
		await process_frame
	var banner: Array=_text(screen,"Enchant_Popup_Message/Set/EnChant_"+kind+"/Text_Item")
	var line: Array=_text(screen,"Nd_TextSet/ScrollView/TextSet/Text_List_1_Value")
	check(screen.is_held() and banner[1] and not str(banner[0]).is_empty() and not str(banner[0]).contains("원본#"),"the committed outcome banner shows: "+str(banner))
	check(screen.result.get("problems",[]).is_empty() and _shown(screen,"Fx_Enchant_Result"),"the original outcome effect plays: "+str(screen.result.get("problems",[])))
	check(line[1] and str(line[0])==("소실" if level_after<0 else ("+%d" % level_after if level_after>0 else "+0")),"the stat line shows the saved level: "+str(line)+" level %d->%d" % [level_before,level_after])
	check(not asked.call(),"nor once the outcome is settled")
	evidence["single"]={"level":[level_before,level_after],"banner":banner[0],"rows":screen.result.get("shown_rows",[]).size()}
	var rng: int=world.rng.state
	while screen.is_open() and Time.get_ticks_msec()-opened<5000:await process_frame
	var stood: float=float(Time.get_ticks_msec()-opened)/1000.0
	evidence["single"]["seconds"]=stood
	check(not screen.is_open() and not window.is_presenting() and world.rng.state==rng and stood>1.0,"it closes by itself without a roll: %.2f s" % stood)
	await _unguarded()
	await _double_tap(world,window,screen,scroll,safe,chosen,scroll_ref)
	await _unguarded()
	# 다중 강화 by touches, from the 안전 구간's last level: only then does it
	# end on the result screen (the single roll's own rule).
	for uid: String in world.item_instances:
		if int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0))==27:world.item_instances[uid]["level"]=safe
	world._update_hud()
	world._on_inventory_item_activated(scroll_ref)
	await _frames(4)
	window=controller.enchant_window()
	var NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
	for suffix: String in ["Tab/Nd_Multi/Btn_Multi_Off","ScrollView_Item/Inventory_Slot_Set/Nd_Slot/Slot_1/Btn","ScrollView_Item/Inventory_Slot_Set/Nd_Slot/Slot_2/Btn"]:
		var hit: Dictionary=NamedTree.locate(window._scene,window._last_out,suffix)
		var b: Variant=hit.player.source_nodes.get(hit.offset).get_meta("source_button") if hit.get("ok",false) else null
		if not check(is_instance_valid(b),"다중 강화 control "+suffix):return
		await _tap(_center(b.get("_input_area")))
		await _frames(4)
	var goal: int=0
	for entry: Dictionary in window._candidates:goal=maxi(goal,int(entry.get("level",0)))
	goal=mini(goal+1,10)
	var g: Dictionary=NamedTree.locate(window._scene,window._last_out,"Nd_Progress/Nd_Btn_%02d/Btn_Off" % goal)
	var gb: Variant=g.player.source_nodes.get(g.offset).get_meta("source_button") if g.get("ok",false) else null
	if is_instance_valid(gb):
		await _tap(_center(gb.get("_input_area")))
		await _frames(4)
	if not check(window.multi and window.picked().size()==2 and window.goal()==goal,"다중 강화 targets and goal by touch"):return
	start=NamedTree.locate(window._scene,window._last_out,"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant")
	button=start.player.source_nodes.get(start.offset).get_meta("source_button") if start.get("ok",false) else null
	scrolls=int(world.inventory.get(scroll,0))
	await _tap(_center(button.get("_input_area")))
	await _frames(6)
	check(_confirmations(hud)==0 and window.running(),"다중 강화 시작 starts the rolls at once")
	# One round at a time, each after its gauge; the streak is the single roll's.
	for i: int in range(3600):
		if not window.running():break
		await process_frame
	await _frames(4)
	check(not window.running() and int(world.inventory.get(scroll,0))<scrolls,"다중 강화 rolls to its end and spends scrolls")
	if not check(screen.is_open() and screen.result.get("multi",false),"다중 강화 opens the same screen: "+str(window.last_series).left(300)):return
	input=screen._scene.get_node("EnchantResultScreenTouch")
	for i: int in range(240):
		if screen.is_held():break
		await process_frame
	var rows: Array=screen.result.get("shown_rows",[])
	check(rows.size()==2 and _text(screen,"Nd_TextSet/ScrollView/TextSet/Text_List_1")[1],"one line per 다중 강화 target: "+str(rows))
	evidence["multi"]={"rows":rows,"text":screen.result.get("text","")}
	await _tap(_center(input))
	await _frames(4)
	check(not screen.is_open() and not window.is_presenting(),"one touch closes the 다중 강화 result")
	controller.close_enchant_window()
	await _frames(2)

func _unguarded() -> void:
	for i: int in range(600):
		if root.find_children("TouchGuard*","Node",true,false).is_empty():return
		await process_frame
	check(false,"the guard leaves by itself")

## The next roll succeeds, so the item stays for what follows.
func _lucky(world: Node) -> void:
	for value: int in range(1,100000):
		world.rng.seed=value
		if world.rng.randf_range(0.0,100.0)<1.0:
			world.rng.seed=value
			return

## A quick double tap where 강화 시작 lies under the result screen: the first
## closes the screen, the second one must not roll again.
func _double_tap(world: Node, window: RefCounted, screen: RefCounted, scroll: String, safe: int, chosen: String, scroll_ref: String) -> void:
	var id: String=str(world._parse_enhancement_target(chosen).get("id",""))
	if not world.item_instances.has(id):
		for uid: String in world.item_instances:
			if int(world.item_instances[uid].get("record",{}).get("source_item_class_id",0))==27:id=uid
	world.item_instances[id]["level"]=safe
	world._on_inventory_item_activated(scroll_ref)
	await _frames(4)
	window.select_target(str(world.item_instances[id].name)+"@@@"+id)
	await _frames(2)
	var NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
	var start: Dictionary=NamedTree.locate(window._scene,window._last_out,"Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant")
	var at: Vector2=_center(start.player.source_nodes[start.offset].get_meta("source_button").get("_input_area"))
	_lucky(world)
	await _tap(at)
	for i: int in range(1200):
		if screen.is_open():break
		await process_frame
	if not check(screen.is_open(),"a roll for the double tap opens the screen"):return
	# The stronger item stays selected: without the guard the second tap would roll.
	var scrolls: int=int(world.inventory.get(scroll,0))
	await _tap(at)
	check(not screen.is_open(),"the first tap closes the screen")
	await _tap(at)
	await _frames(6)
	var held: int=int(world.item_instances[id].get("level",0))
	check(int(world.inventory.get(scroll,0))==scrolls and held==safe+1 and not window.is_presenting(),"the second tap of a double tap rolls nothing: %s" % str([scrolls,int(world.inventory.get(scroll,0)),held,window.is_presenting(),window._presentation]))
	await _unguarded()
	check(not window.selected().is_empty(),"the item stays selected")
	_lucky(world)
	await _tap(at)
	check(int(world.inventory.get(scroll,0))==scrolls-1,"after it a tap on 강화 시작 rolls again")
	window.end_presentation()
	await _frames(4)

func _awakening(world: Node, hud: Node, controller: Node, success: bool) -> void:
	var card: Dictionary={"name":"데스나이트","grade":"영웅","category":"변신"}
	var outcome: Dictionary={"ok":true,"success":success,"skill_name":"데스나이트" if not success else "헬파이어 · Lv.1","bonus_lines":["변신 각성 옵션 1"] if success else []}
	var tag: String=("성공 " if success else "실패 ")
	if not check(hud.present_source_awakening_result(card,outcome,world.presentation_settings),tag+"the original awakening result scene opens: "+str(hud.original_main_ui_status.get("awakening_result_window",{}))):return
	var page: RefCounted=controller.feature_window("awakening_result")
	await _frames(60)
	var prompt: Array=_text(page,"Panel_Touch/Label")
	var branch: String="Success" if success else "Fail"
	check(page.phase().waiting and prompt[0]=="화면을 터치해 주세요." and prompt[1],tag+"the original prompt 화면을 터치해 주세요. comes first: "+str(prompt)+" "+str(page.phase()))
	check(not _text(page,branch+"_Text")[1] and not _shown(page,"ListView"),tag+"no outcome text or options before the touch")
	check(not success or _text(page,"Nd_Card/Label_Skill")[0]=="데스나이트",tag+"the card shows the target before the touch")
	await _frames(240)
	check(page.is_open() and page.phase().waiting,tag+"it keeps waiting (no timer)")
	var input: Control=page._scene.get_node("AwakeningResultTouch")
	await _tap(_center(input))
	check(page.phase().revealed and page.phase().clip=="Fx_Touch_Active",tag+"a touch plays Fx_Touch_Active: "+str(page.phase()))
	for i: int in range(600):
		if page._held:break
		await process_frame
	var text: Array=_text(page,branch+"_Text")
	check(page._held and text[1] and text[0]==("각성에 성공 하였습니다." if success else "각성에 실패 하였습니다."),tag+"the outcome text settles: "+str(text))
	check(not success or _text(page,"Nd_Card/Label_Skill")[0]=="헬파이어 · Lv.1",tag+"the new skill shows after the touch")
	await _frames(120)
	check(page.is_open(),tag+"the outcome stays (no auto close)")
	await _tap(_center(input))
	await _frames(3)
	check(not page.is_open(),tag+"the second touch closes it")
	evidence["awakening_"+branch]=true
	await _unguarded()
	if not check(hud.present_source_awakening_result(card,outcome,world.presentation_settings),tag+"it opens again"):return
	await _frames(4)
	var skipped: Dictionary=await DOUBLE_TAP.skip(self,world,page,_center(page._scene.get_node("AwakeningResultTouch")))
	text=_text(page,branch+"_Text")
	check(DOUBLE_TAP.good(skipped) and page._held and text[1],tag+"two quick taps bring the outcome and leave it open: %s %s" % [skipped,text])
	await _unguarded()
	page.close()

## user:// as it was: later suites in the same run read the saved character.
static func _snapshot(dir: String, into: Dictionary) -> void:
	for file: String in DirAccess.get_files_at(dir):into[dir.path_join(file)]=FileAccess.get_file_as_bytes(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):_snapshot(dir.path_join(sub),into)

static func _restore(dir: String, saved: Dictionary) -> void:
	var now: Dictionary={}
	_snapshot(dir,now)
	for path: String in now:
		if not saved.has(path):DirAccess.remove_absolute(path)
	for path: String in saved:
		if not now.has(path) or now[path]!=saved[path]:
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			var file:=FileAccess.open(path,FileAccess.WRITE)
			if file!=null:
				file.store_buffer(saved[path])
				file.close()
