extends "res://tests/enchant_screen_rule_main_test.gd"
## Two quick taps skip what is left of a result's presentation (user decision
## 2026-12-26), scripts/ui/presentation_skip.gd.
## Always: the detector on window doubles. With the original pack, actual Main and
## real touches: 강화 streak, 다중 강화 (fast to its end, 강화 중지 alive), 합성 and 뽑기 of 11
## cards, 제작 결과; what lies under the second tap is never pressed and the saved
## state does not change.
const SKIP=preload("res://scripts/ui/presentation_skip.gd")
const CALM=preload("res://tests/support/touch_calm.gd")
const START="Nd_Enchant_Btn/Nd_Enchant/Btn_Enchant"
const NAMED=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")

class Playing extends RefCounted:
	var _scene: Node
	var left: int=0
	var once: bool=false
	var steps: int=0
	func skippable() -> bool:return left>0
	func skip_presentation() -> bool:
		left-=1
		steps+=1
		return not once

func run() -> void:
	await detector()
	if PRESENCE.definitions() and not OS.get_environment("TWILIGHT_SOURCE_UI").is_empty():await original()
	print("DOUBLE_TAP_SKIP_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"original presentations on actual Main")))
	quit(0 if failures.is_empty() else 1)

func event(at: Vector2, pressed: bool, index: int=0) -> InputEventScreenTouch:
	var made:=InputEventScreenTouch.new()
	made.position=at
	made.pressed=pressed
	made.index=index
	return made

func pause() -> void:
	var until: int=Time.get_ticks_msec()+400
	while Time.get_ticks_msec()<until:await process_frame

func detector() -> void:
	var window:=Playing.new()
	var drawn:=Node2D.new()
	root.add_child(drawn)
	window._scene=drawn
	var covered: Array=[]
	var taps: RefCounted=SKIP.new(func() -> Array:return [null,window],func(_scene: Node, _point: Vector2) -> bool:return covered.is_empty())
	var both: Callable=func(a: Vector2, b: Vector2) -> bool:
		taps.tap(event(a,true),root)
		taps.tap(event(a,false),root)
		var used: bool=taps.tap(event(b,true),root)
		taps.tap(event(b,false),root)
		return used
	check(not both.call(Vector2.ZERO,Vector2.ZERO),"nothing plays: a double tap is two taps")
	# 강화 시작 itself: its first tap starts the presentation.
	taps.tap(event(Vector2.ZERO,true),root)
	taps.tap(event(Vector2.ZERO,false),root)
	window.left=5
	check(not taps.tap(event(Vector2.ZERO,true),root),"the second tap of the double tap that starts it skips nothing")
	taps.tap(event(Vector2.ZERO,false),root)
	await pause()
	check(not both.call(Vector2.ZERO,Vector2(600,0)),"two taps far apart are no double tap")
	await pause()
	var next:=Node2D.new()
	root.add_child(next)
	# The first tap closed the result, or opened the next pack's.
	for other: bool in [false,true]:
		window.steps=0
		window.left=5
		taps.tap(event(Vector2.ZERO,true),root)
		window.left=5 if other else 0
		if other:window._scene=next
		taps.tap(event(Vector2.ZERO,false),root)
		check(taps.tap(event(Vector2.ZERO,true),root),"the second tap is used up")
		taps.tap(event(Vector2.ZERO,false),root)
		await CALM.wait(self)
		check(window.steps==0,"and skips nothing new")
	window._scene=drawn
	next.free()
	# A keypad or question over the result: its touches are its own.
	window.left=5
	window.steps=0
	covered.append(true)
	check(not both.call(Vector2.ZERO,Vector2.ZERO),"two taps on a window over the result are that window's")
	await pause()
	covered.clear()
	taps.tap(event(Vector2.ZERO,true),root)
	covered.append(true)
	taps.tap(event(Vector2.ZERO,false),root)
	check(not taps.tap(event(Vector2.ZERO,true),root),"a window the first tap opened over it takes the second one")
	taps.tap(event(Vector2.ZERO,false),root)
	covered.clear()
	await pause()
	drawn.hide()
	check(not both.call(Vector2.ZERO,Vector2.ZERO),"a hidden result takes no taps")
	drawn.show()
	await CALM.wait(self)
	check(window.steps==0,"none of them skipped anything")
	window.left=5
	taps.tap(event(Vector2.ZERO,true),root)
	check(not taps.tap(event(Vector2.ZERO,true,1),root),"two fingers at once are no double tap")
	taps.tap(event(Vector2.ZERO,false),root)
	await pause()
	check(both.call(Vector2.ZERO,Vector2(20,0)),"two quick taps skip")
	check(window.steps==0,"not within the touch itself")
	await CALM.wait(self)
	check(window.steps==5 and window.left==0,"one step a frame to the end: %d" % window.steps)
	window.left=5
	window.steps=0
	window.once=true
	both.call(Vector2.ZERO,Vector2.ZERO)
	await CALM.wait(self)
	check(window.steps==1,"a window can take a single step: %d" % window.steps)
	drawn.queue_free()

func original() -> void:
	root.size=Vector2i(2000,897)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	check(QA.enter_game(world),"Main class selection")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	quiet()
	world.player.set_physics_process(false)
	world.gold=90000000
	if not check(SUPPLY.commit(world,[{"item_class_id":RING,"amount":4,"bless_raw":1,"enchant":4},{"item_class_id":RING,"amount":6,"bless_raw":1,"enchant":2},
			{"item_class_id":SCROLL,"amount":60,"bless_raw":1,"enchant":0}],{"kind":"qa_double_tap"}),"supply"):return
	for uid: String in world.item_instances:
		var proof: Dictionary=STACK.proof(world,uid)
		if int(proof.get("record",{}).get("source_item_class_id",0))==SCROLL:names[SCROLL]=[str(proof.record.name),uid]
	pack_ran=true
	await use(SCROLL)
	window=world.hud.original_main_ui_controller.enchant_window()
	if not check(window!=null and window.is_open(),"the 강화 window"):return
	await streak()
	await rounds()
	world.hud.original_main_ui_controller.close_enchant_window()
	await CALM.wait(self)
	await cards(true)
	await cards(false)
	await craft()
	world.queue_free()
	await frames()

func touch_at(at: Vector2) -> void:
	for pressed: bool in [true,false]:
		root.push_input(event(at,pressed),true)
		await process_frame

## Within one frame: a slow test machine must not spread the two taps.
func double_tap(at: Vector2) -> void:
	for pressed: bool in [true,false,true,false]:root.push_input(event(at,pressed),true)
	await process_frame

func start_point() -> Vector2:
	var found: Dictionary=NAMED.locate(window._scene,window._last_out,START)
	var area: Control=found.player.source_nodes[found.offset].get_meta("source_button")._input_area
	return area.get_global_transform_with_canvas()*(area.size*0.5)

func streak() -> void:
	window.select_target(at(4)[0])
	await frames()
	world.rng.seed=_seed(1.0)
	var left: int=int(world.inventory[scroll])
	var point: Vector2=start_point()
	await touch_at(point)
	check(window._presentation.get("beam",false),"강화 시작 plays the streak")
	await CALM.wait(self)
	if not check(window._presentation.get("beam",false),"the streak still plays"):return
	await double_tap(point)
	await frames(8)
	var screen: RefCounted=window.result_screen()
	check(screen.is_open() and screen.is_held(),"강화: two taps bring the settled 강화 결과")
	await shot("dt_enchant")
	for i: int in 4:await touch_at(point)
	check(int(world.inventory[scroll])==left-1,"강화: more taps at 강화 시작 roll nothing (%d of %d)" % [left-int(world.inventory[scroll]),1])
	window.end_presentation()
	await CALM.wait(self)

## A round of two items with this seed raises both by one level at any chance.
func steady_wins() -> int:
	var rng:=RandomNumberGenerator.new()
	for value: int in range(1,2000000):
		rng.seed=value
		if rng.randf_range(0.0,100.0)<2.0 and rng.randi_range(0,999999)>800000 and rng.randf_range(0.0,100.0)<2.0 and rng.randi_range(0,999999)>800000:return value
	return 1

func rounds() -> void:
	window._set_multi(true)
	window._reset_multi()
	for id: String in at(2).slice(0,2):window._toggle_pick(id)
	window._set_goal(7)
	await frames(4)
	var point: Vector2=start_point()
	# 강화 중지 stands at 강화 시작's place: a press that lasts over fast rounds.
	var wins: int=steady_wins()
	await touch_at(point)
	if not check(window.running(),"다중 강화 runs"):return
	for i: int in 300:
		if window._waits_for_round():break
		await process_frame
	var stopped: RefCounted=window._series
	window._run["fast"]=true
	world.rng.seed=wins
	window._roll_round(int(window._run.token))
	var from: int=stopped.rolls
	world.rng.seed=wins
	root.push_input(event(point,true),true)
	for i: int in 200:
		if window._series==null or stopped.rolls>from:break
		await process_frame
	root.push_input(event(point,false),true)
	check(stopped.rolls>from and not window.running() and str(window.last_series.stop)=="cancel","강화 중지 works between the fast rounds: %s after %d rolls" % [str(window.last_series.get("stop")),stopped.rolls])
	var left: int=int(world.inventory[scroll])
	await double_tap(point)
	check(not window.running() and int(world.inventory[scroll])==left,"the taps after it start no other series")
	window.end_presentation()
	await CALM.wait(self)
	# Two taps: to the end by itself.
	window._reset_multi()
	for id: String in at(2).slice(0,2):window._toggle_pick(id)
	window._set_goal(7)
	await frames(4)
	var saves: Array=[]
	await touch_at(point)
	if not check(window.running(),"다중 강화 runs again"):return
	for i: int in 300:
		if window._waits_for_round():break
		await process_frame
	var series: RefCounted=window._series
	var middle: Vector2=root.get_visible_rect().size*Vector2(0.3,0.5)
	world.rng.seed=wins
	await double_tap(middle)
	world.rng.seed=wins
	await process_frame
	world.rng.seed=wins
	await process_frame
	check(window._run.get("fast",false),"two taps make the rounds follow at once")
	check(root.find_children("TouchGuard*","Node",true,false).is_empty(),"강화 중지 can be touched at once")
	var most: int=0
	var seen: int=series.rolls
	for i: int in 1200:
		if not window.running():break
		world.rng.seed=wins
		await process_frame
		most=maxi(most,series.rolls-seen)
		if series.rolls>seen:saves.append(FileAccess.get_sha256(world.save_path()))
		seen=series.rolls
	var last: Dictionary=window.last_series
	check(not window.running() and most<=2 and str(last.stop)=="" and int(last.reached)+int(last.failed)==2,"two taps bring the series to its end, one round a time: %s" % str(last).left(300))
	var unique: Dictionary={}
	for sha: String in saves:unique[sha]=true
	check(saves.size()>0 and unique.size()==saves.size(),"every round is its own save (%d)" % saves.size())
	evidence["다중"]={"rounds":saves.size(),"steps":last.steps.size()}
	window.end_presentation()
	await CALM.wait(self)
	# One item that fails and stays below the goal, below the screen's level: the
	# series ends by itself under a tap meant for 강화 중지.
	window._reset_multi()
	var item: String=at(2)[0] if not at(2).is_empty() else ""
	if check(not item.is_empty(),"a +2 item is left"):
		window._toggle_pick(item)
		window._set_goal(7)
		await frames(4)
		var fails: int=seed_for([item],["held"])
		await touch_at(point)
		var one: RefCounted=window._series
		for i: int in 600:
			if not window.running():break
			world.rng.seed=fails
			await process_frame
		check(one!=null and one.failed==1 and not window.running(),"the failure ends it")
		left=int(world.inventory[scroll])
		await double_tap(point)
		check(not window.running() and int(world.inventory[scroll])==left,"taps right after the end start no other series")
		window.end_presentation()
		await CALM.wait(self)
	window._set_multi(false)

func cards(fusion: bool) -> void:
	var label: String="합성" if fusion else "뽑기"
	var rows: Array=[]
	for record: Dictionary in world.catalog_db.get("성물",[]):
		rows.append({"id":preload("res://scripts/card_draw_fusion.gd").card_id(record),"name":str(record.get("name","")),"grade":str(record.get("grade",""))})
		if rows.size()>=11:break
	var key: String="fusion_result" if fusion else "card_gacha_result"
	world.hud.present_card_reveal("성물",{"ok":true,"success":true,"batch":true,"category":"성물","results":rows,"count":rows.size(),"message":label},fusion)
	await frames(30)
	var shown: RefCounted=world.hud.original_main_ui_controller.feature_window(key)
	if not check(shown!=null and shown.is_open(),label+": the original result opens"):return
	var state: int=world.rng.state
	var file: String=FileAccess.get_sha256(world.save_path())
	# A question over the closed cards: two quick taps answer it, the cards stay.
	var answers: Array=[]
	var dialog: Control=world.hud.confirm_source_action("","확인?","확인",func(_count: int) -> void:answers.append(true),true)
	await frames(2)
	if check(is_instance_valid(dialog),label+": a question opens over it"):
		var yes: Vector2=dialog.confirm_button.get_global_transform_with_canvas()*(dialog.confirm_button.size*0.5)
		await touch_at(root.get_visible_rect().size*Vector2(0.02,0.02))
		check(shown.skippable() and world.hud.original_main_ui_controller._double_tap.presenting()==null,label+": it is not on top now")
		await touch_at(yes)
		await frames(2)
		check(answers==[true] and root.find_children("TouchGuard*","Node",true,false).is_empty(),label+": 확인 right after another tap is not swallowed: "+str(answers))
		await pause()
	var began: int=Engine.get_process_frames()
	if not fusion:
		# While the reels turn: no single tap may close them unseen.
		await touch_at(root.get_visible_rect().size*Vector2(0.5,0.12))
		await CALM.wait(self)
		check(not shown._pending_faces.is_empty(),"뽑기: the reels turn")
	await double_tap(root.get_visible_rect().size*Vector2(0.5,0.12))
	for i: int in 90:
		if not shown.is_open() or not shown.skippable():break
		await process_frame
	evidence[label]={"frames":Engine.get_process_frames()-began}
	check(shown.is_open() and not shown.skippable(),label+": two taps settle every card of the page")
	await frames(3)
	check(not SKIP.running(shown._scene),label+": nothing is left to play")
	await shot("dt_fusion" if fusion else "dt_draw")
	await touch_at(root.get_visible_rect().size*Vector2(0.5,0.12))
	check(shown.is_open(),label+": a third quick tap does not close the result unseen")
	check(world.rng.state==state and FileAccess.get_sha256(world.save_path())==file,label+": nothing is rolled or saved")
	shown.close()
	await CALM.wait(self)

func craft() -> void:
	var controller: Node=world.hud.original_main_ui_controller
	controller.try_open_feature_window("craft_result",[{"name":"체력 회복제","quantity":3,"batch":3,"label":"","item_class_id":233}])
	await frames(2)
	var shown: RefCounted=controller.feature_window("craft_result")
	if not check(shown!=null and shown.is_open() and shown.skippable(),"제작 결과 plays"):return
	await double_tap(root.get_visible_rect().size*Vector2(0.15,0.5))
	await frames(8)
	check(shown.is_open() and not shown.skippable() and shown.info_clips.has("Fx_Loop"),"제작 결과: two taps show the counts: "+str(shown.info_clips))
	await shot("dt_craft")
	controller.close_feature_windows("")
	await frames(3)
