extends "res://tests/orim_run_hud_main_test.gd"
## The original result of an ended 오림의 흔적 run (source_main_orim_result_window)
## and the chapters that open one after another, on actual Main with the original
## pack at 2000x897, by touch: boss (box, then both reward lists), survival,
## death, leaving, the 30-minute limit, a reload and a refused save before the
## payment, an amount the bag cannot hold, a double tap and a held finger; a
## chapter opened by either mode, saves from before the lock.
## Without the pack: the rules of opening and of an old save.
## -- --capture-dir=<dir> saves screenshots (never commit them).
const DOUBLE_TAP=preload("res://tests/support/double_tap.gd")
const RESULT=preload("res://scripts/ui/original_ui/source_main_orim_result_window.gd")
const PLAY=preload("res://scripts/dungeons/dungeon_play_service.gd")
const ENTRY=preload("res://scripts/orim523/orim523_entry.gd")
const PAGE=preload("res://scripts/ui/original_ui/source_main_dungeon_window.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const CHALLENGE: String=PAGE.P_ORIM+"Nd_OrimInfo_All/Nd_Challenge/Btn_Challenge"
const HARD: String=PAGE.P_ORIM+"Nd_OrimInfo_All/Nd_Challenge_Hard/Btn_Challenge_Hard"
## Beside every slot and every other touch area of the screens.
const FREE:=Vector2(200,600)

class RuleData extends RefCounted:
	var data: Dictionary={}
	func stage(_kind: String, id: int) -> Dictionary:
		return {"stage":{"ID":id,"StageIndex":id%100,"IsHard":id>100},"place":{}} if id>0 else {}

class RuleWorld extends Node:
	const DUNGEON_RUNS=preload("res://scripts/dungeons/dungeon_run_service.gd")
	var level: int=85

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	root.size=Vector2i(2000,897)
	rules()
	if PRESENCE.definitions():
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.save_timer=-100000
		await frames()
		if ck(QA.enter_game(w),"actual Main enters"):
			h=w.hud;play=w.dungeon_play
			await QA.wait_for_aden_source(self,w)
			controller=h.original_main_ui_controller
			w.level=85;w.gold=5000000;w.inventory["다이아"]=100000
			if ck(w.current523_aden_source_active() and w.source_dungeons.load_configured().get("ok",false),"original field and dungeon data"):
				pack_ran=true
				await session()
		play=null;h=null;controller=null
		w.queue_free();w=null
		for i: int in 8:await process_frame
		ORIM.release()
	print("ORIM_RESULT_MAIN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},pack_ran,"the result of 오림의 흔적 on actual Main")))
	quit(0 if failures.is_empty() else 1)

## --- Pack-free --------------------------------------------------------------------

func rules() -> void:
	var service:=PLAY.new()
	var host:=RuleWorld.new()
	service.world=host
	service.rules=RuleData.new()
	ck(service.orim_open_chapter()==1 and service.orim_entry_status(1).reason.is_empty() and service.orim_entry_status(101).reason.is_empty(),"a new game: chapter 1 in both modes")
	var shut: String=ENTRY.text(44854)
	ck(shut=="이전 스테이지를 클리어해야 합니다." and service.orim_entry_status(2).reason==shut and service.orim_entry_status(102).reason==shut,"and nothing further, in the client's words")
	service.state.orim_opened=4
	ck(range(1,11).all(func(chapter: int) -> bool:return [chapter,100+chapter].all(func(id: int) -> bool:return service.orim_entry_status(id).reason.is_empty()==(chapter<=4))),"every chapter up to the open one, normal and hard")
	var fresh_state: Dictionary=PLAY.empty_state()
	ck(service.valid(fresh_state).is_empty(),"the new key is valid: "+service.valid(fresh_state))
	for wrong: Variant in [0,11,"3",2.5]:
		fresh_state.orim_opened=wrong
		ck(not service.valid(fresh_state).is_empty(),"no such chapter: "+str(wrong))
	var old: Dictionary=PLAY.empty_state()
	old.erase("orim_opened")
	ck(service.valid(old).is_empty() and PLAY.orim_opened_before(old)==1,"an old save that never entered starts with chapter 1")
	for trace: Dictionary in [{"attempts":{"normal:20800":1}},{"attempts":{"hard:20800":1}},{"attempts":{"orim:20800":1}},{"synergy_granted":{"4":true}},{"active":{"kind":"orim","stage_id":72}},{"receipts":{"orim:3":{"rows":[]}}}]:
		ck(PLAY.orim_opened_before(old.merged(trace,true))==10,"an old save with a run in it keeps every chapter: "+str(trace))
	ck(PLAY.orim_opened_before(old.merged({"attempts":{"orim_extra:20800":1},"active":{"kind":"special"}},true))==1,"a 특수 던전 is no such trace")
	host.free()

## --- Helpers ----------------------------------------------------------------------

func result_window() -> RefCounted:return controller._orim_result_window

func shown_result() -> bool:return controller.orim_result_is_open()

func message() -> String:return str(h.message_label.text)

## Until the way home is over and the screen is there.
func result_opens(what: String) -> bool:
	var until: int=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<until and not shown_result():await process_frame
	return ck(shown_result(),what+": the original result opens: "+str(controller._window_problems.get("orim_result_window")))

func until_touchable() -> void:
	for i: int in 1200:
		if not shown_result() or result_window().can_go_on():break
		await process_frame

func tap_at(point: Vector2) -> void:
	press_screen(point,true)
	await process_frame
	press_screen(point,false)
	await frames()

## Closes the screen as a player does.
func close_result() -> void:
	for i: int in 3:
		if not shown_result():break
		await until_touchable()
		await tap_at(FREE)
	ck(not shown_result(),"touches close it")

func part(suffix: String) -> Node2D:
	var window: RefCounted=result_window()
	return node_in(window._scene,window._out,suffix)

## [picture, amount] of every slot under `node`, left to right.
func slots(node: Node) -> Array:
	var found: Array=[]
	if node==null:return found
	for child: Node in node.find_children("*","Node2D",true,false):
		if child.get("source_member")!=RESULT.SLOT:continue
		found.append([pictured(child.source_nodes[15012]),words(child.source_nodes[6880]) if child.source_nodes[6880].visible else "1",child])
	found.sort_custom(func(a: Array, b: Array) -> bool:return a[2].global_position.x<b[2].global_position.x)
	return found

## Whether `node` shows exactly these frozen rows.
func shows(node: Node, rows: Array, note: String) -> void:
	var seen_rows: Array=slots(node).map(func(slot: Array) -> Array:return slot.slice(0,2))
	var wanted: Array=RESULT.items(rows).map(func(row: Dictionary) -> Array:return [true,RUN_HUD.thousands(int(row.row.Amount))])
	ck(not wanted.is_empty() and seen_rows==wanted,"%s: %s, wanted %s" % [note,seen_rows,wanted])

func carried() -> Dictionary:return w.inventory.duplicate(true)

## Everything the bag gained since `before`, by amount.
func gained(before: Dictionary) -> int:
	var sum: int=0
	for name: String in w.inventory:sum+=int(w.inventory[name])-int(before.get(name,0))
	return sum

## What a reward plan gives: a retired item is neither shown nor given.
static func total(rows: Array) -> int:
	return RESULT.items(rows).reduce(func(sum: int, row: Dictionary) -> int:return sum+int(row.row.Amount),0)

func saved_play() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(w.save_path())).source_dungeon_play

func enter(stage: int=2) -> bool:
	play.state.attempts.clear()
	w.portal_cooldown=0.0
	w.ain_service.blessing=200
	var begun: Dictionary=await w.run_map_loading(play.begin_loading.bind("orim",stage),"오림")
	if not ck(begun.get("ok",false) and play.hero_run(),"entered stage %d: %s" % [stage,str(begun.get("reason",""))]):return false
	# The run's own clock has started: a jump holds from here.
	while play.orim_clock_id!=str(play.state.active.id):await process_frame
	return ck(not shown_result(),"no result over a new run")

## Kills the boss 100 seconds before the end: the shortest way to all rewards.
func kill_boss() -> bool:
	clear_field()
	jump(320.2)
	var until: int=Time.get_ticks_msec()+30000
	while Time.get_ticks_msec()<until and role_actors("Boss").is_empty():await process_frame
	if not ck(role_actors("Boss").size()==1,"the boss is there: "+str([play.state.active.get("status"),play.orim_played,hero().get("offer"),hero().get("hero_hp"),play.actors.size(),play.pending.size(),LOADING.busy(w)])):return false
	role_actors("Boss")[0].take_hero_damage(999999)
	return ck(play.state.active.get("status","")=="cleared","the boss falls")

## --- The runs ---------------------------------------------------------------------

func session() -> void:
	await locked_page()
	await boss_run()
	await survived()
	await failures_without_reward()
	await reload_before_claim()
	await refused_save()
	await too_many()
	await either_mode()
	await old_saves()
	await without_scenes()

func page_open() -> RefCounted:
	h._open_source_dungeons("orim",0,"source_dungeons","던전")
	for i: int in 6:await process_frame
	return controller.dungeon_window()

func page_node(suffix: String) -> Node2D:
	var page: RefCounted=controller.dungeon_window()
	return node_in(page._scene,page.node_keys(),suffix)

func locked_page() -> void:
	var page: RefCounted=await page_open()
	if not ck(page!=null and page.is_open(),"the entry page"):return
	page.hero=0
	page.refresh()
	ck(seen(page_node(CHALLENGE+"/Nd_Normal")) and words(page_node(PAGE.P_ORIM+"Nd_OrimInfo_All/Text_Reason")).is_empty(),"chapter 1 can be entered")
	page._step(1)
	for button: String in [CHALLENGE,HARD]:
		if button==HARD:
			page._toggle_hard()
			ck(seen(page_node(HARD+"/Nd_Normal")),"하드 chapter 1 can be entered")
			page._step(1)
		ck(page._chapter()==2 and seen(page_node(button+"/Nd_Disable")) and not seen(page_node(button+"/Nd_Normal")) and words(page_node(button+"/Nd_Disable/Text_Dis"))=="도전 불가","chapter 2 is locked with the authored disabled button")
		ck(words(page_node(PAGE.P_ORIM+"Nd_OrimInfo_All/Text_Reason"))=="이전 스테이지를 클리어해야 합니다.","and says why: "+words(page_node(PAGE.P_ORIM+"Nd_OrimInfo_All/Text_Reason")))
		for i: int in 40:await process_frame
		await capture("lock_"+("hard" if button==HARD else "normal"))
	ck(not bool(play.orim_chapter_story(2).unlocked) and bool(play.orim_chapter_story(1).unlocked),"its story stays closed too")
	var before: String=JSON.stringify([w.gold,w.ain_service.blessing,w.inventory,play.state])
	page.prepared=[71672] as Array[int]
	await touch_at(area(page_node(HARD)).get_global_transform_with_canvas()*(area(page_node(HARD)).size*0.5))
	await frames()
	ck(h.get_node("Root").get_node_or_null("TwilightConfirmation")==null and not play.hero_run(),"a touch asks nothing and enters nothing")
	for stage: int in [12,121,201]:
		var refused: Dictionary=play.begin("orim",stage,-1,2,[71672])
		ck(not refused.ok and refused.reason=="이전 스테이지를 클리어해야 합니다.","begin refuses stage %d itself: %s" % [stage,refused.reason])
	ck(JSON.stringify([w.gold,w.ain_service.blessing,w.inventory,play.state])==before,"before any cost and without using a try")
	h._close_workspace()
	await frames()

func boss_run() -> void:
	if not await enter():return
	message_clear()
	run_state().seed=drawing_seed()
	var started: int=Time.get_ticks_usec()
	ck(controller._orim_result_window==null and controller.orim_result_ready(),"the two scenes are installed")
	evidence["read_scenes_ms"]=snappedf((Time.get_ticks_usec()-started)/1000.0,0.1)
	# A finger that lies on the screen when the boss falls.
	press_screen(FREE,true,5)
	if not await kill_boss():return
	ck(int(play.state.orim_opened)==2 and int(saved_play().orim_opened)==2,"clearing chapter 1 opens chapter 2 in the same save")
	var rows: Array=play.state.active.rewards.duplicate(true)
	var stage: Dictionary=play.rules.stage("orim",2)
	var base: int=stage.normal_rewards.size()
	var lucky: Array=rows.slice(base).filter(func(row: Dictionary) -> bool:return row.link.has("Weight"))
	ck(rows.size()==base+6 and lucky.size()==5,"clear 4, care 1, lucky 5: %d %d" % [rows.size(),lucky.size()])
	var before: Dictionary=carried()
	var instances: int=w.item_instances.size()
	if not await result_opens("boss"):return
	ck(not message().contains("던전 창"),"the own words about the dungeon window are gone: "+message())
	var window: RefCounted=result_window()
	if not ck(window.member==RESULT.BOX and words(part("Text_Title"))=="행운 보상 획득","행운 보상 획득 first: "+str(window.box_problem).left(600)):
		await close_result()
		return
	window._scene.set_process(false)
	press_screen(FREE,false,5)
	await tap_at(FREE)
	window._scene.set_process(true)
	ck(shown_result() and window.member==RESULT.BOX,"neither the held finger nor an early touch passes it")
	var backdrop: Node2D=part(RESULT.STAGE)
	ck(pictured(backdrop) and str(backdrop.get_meta("source523_original_asset","")).contains("Img_Orim_Chapter01.png"),"chapter 1's background: "+str(backdrop.get_meta("source523_original_asset","")).left(120))
	shows(part("Panel_Mask/Nd_Box"),lucky,"the lucky rewards")
	evidence["build_ms"]=[_build_ms(window)]
	await until_touchable()
	var tool_button: Node=root.find_child("BossSkillsButton",true,false)
	ck(tool_button==null or not tool_button.visible,"보스 기술 is not drawn over it")
	await capture("box")
	for i: int in 200:await process_frame
	ck(window.member==RESULT.BOX and window._scene.playback_status().clip=="Fx_Loop" and window._scene.playback_status().playing,"it waits in its loop")
	await tap_at(FREE)
	await tap_at(FREE)
	ck(window.member==RESULT.RESULT and window._scene.playback_status().clip==RESULT.CLEAR and shown_result(),"a double tap goes on to Mission Clear and no further")
	ck(w.inventory==before and play.state.active.status=="cleared","nothing is paid while it is open")
	evidence.build_ms.append(_build_ms(window))
	for frame: int in [20,40,80]:
		while window._scene.playback_status().playing and window._scene.playback_status().frame<frame:await process_frame
		await capture("clear_%03d" % frame)
	await until_touchable()
	ck(seen(part("Nd_Title/Sp_MissionClear")) and words(part("Nd_Reward/Label_Title"))=="던전 성공 보상" and words(part("Nd_Reward_OrimBoss/Label_Title"))=="보스 처치 보상" and seen(part("Nd_Reward_OrimBoss")),"Mission Clear with both sections")
	shows(part("Nd_Reward/ListView"),rows.slice(0,base),"던전 성공 보상")
	shows(part("Nd_Reward_OrimBoss/ListView"),rows.slice(base),"보스 처치 보상")
	await capture("clear_boss")
	await scroll_and_ask(rows[base])
	for i: int in 200:await process_frame
	await capture("clear_end")
	# Two fingers at once, and one more after them.
	press_screen(FREE,true,1);press_screen(FREE+Vector2(60,0),true,2)
	press_screen(FREE,false,1);press_screen(FREE+Vector2(60,0),false,2)
	await tap_at(FREE)
	await frames()
	ck(not shown_result() and play.state.active.is_empty() and play.orim_result.is_empty(),"the touch closes it and the run")
	ck(gained(before)==total(rows),"exactly the frozen plan is paid once: %d of %d" % [gained(before),total(rows)])
	var after: Dictionary=carried()
	ck(not play.claim().ok and w.inventory==after,"and never again")
	ck(saved_play().active.is_empty() and JSON.parse_string(FileAccess.get_file_as_string(w.save_path())).inventory.size()==w.inventory.size(),"it is saved")
	evidence["paid"]={"bag":gained(before),"instances":w.item_instances.size()-instances}

## Building the shown scene once more, from the pack.
func _build_ms(window: RefCounted) -> float:
	var started: int=Time.get_ticks_usec()
	window._stage()
	return snappedf((Time.get_ticks_usec()-started)/1000.0,0.1)

## A seed whose five lucky rewards are all items the game still has (the first
## four rows of the stage, 320 of its weight of 390).
## With `kept` false: at least one that it has not.
func drawing_seed(kept: bool=true) -> int:
	var rng:=RandomNumberGenerator.new()
	for wanted: int in range(1,10000):
		rng.seed=wanted
		rng.randi_range(5,5)
		if range(5).all(func(_draw: int) -> bool:return rng.randi_range(1,390)<=320)==kept:return wanted
	return 0

func message_clear() -> void:h.message_label.text=""

## The six boss rewards are wider than their list.
func scroll_and_ask(first: Dictionary) -> void:
	var window: RefCounted=result_window()
	var found: Array=slots(part("Nd_Reward_OrimBoss/ListView"))
	var at: Vector2=found[2][2].get_global_transform_with_canvas().origin
	var x: float=found[0][2].global_position.x
	press_screen(at,true)
	for i: int in 10:
		var drag:=InputEventScreenDrag.new()
		drag.index=7;drag.position=at-Vector2(20.0*(i+1),0);drag.relative=Vector2(-20,0)
		root.push_input(drag,true)
		await process_frame
	press_screen(at-Vector2(200,0),false)
	await frames()
	ck(shown_result() and found[0][2].global_position.x<x-50.0 and not controller.item_tooltip_is_open(),"a drag shows the rest of the row: %.0f" % (found[0][2].global_position.x-x))
	await capture("clear_scrolled")
	press_screen(at,true)
	var back:=InputEventScreenDrag.new()
	back.index=7;back.position=at+Vector2(300,0);back.relative=Vector2(300,0)
	root.push_input(back,true)
	await process_frame
	press_screen(at+Vector2(300,0),false)
	await frames()
	await tap_at(found[0][2].get_global_transform_with_canvas().origin)
	ck(shown_result() and controller.item_tooltip_is_open(),"a touch on an item opens its information")
	for i: int in 10:await process_frame
	await capture("clear_item")
	evidence["asked"]=[str(first.item.name),str(controller.item_tooltip().get("reference"))]
	await tap_at(FREE)
	ck(shown_result() and not controller.item_tooltip_is_open() and window.member==RESULT.RESULT,"the next touch closes only that: "+str([shown_result(),controller.item_tooltip_is_open(),controller.item_tooltip()._closer.panel_rect() if controller.item_tooltip_is_open() else null,root.get_visible_rect(),is_instance_valid(controller.item_tooltip()._closer) and controller.item_tooltip()._closer.can_process()]))

func survived() -> void:
	if not await enter():return
	jump(419.8)
	var before: Dictionary=carried()
	if not await result_opens("survived"):return
	var rows: Array=play.state.active.rewards.duplicate(true)
	ck(result_window().member==RESULT.RESULT and result_window()._scene.playback_status().clip==RESULT.CLEAR and part("Nd_Reward_OrimBoss")==null,"Mission Clear at once, no box and no boss section")
	await until_touchable()
	shows(part("Nd_Reward/ListView"),rows,"the clear reward")
	await capture("clear_time")
	# The back key goes on like a touch.
	preload("res://scripts/ui/back_key.gd").press_escape(root)
	await frames()
	ck(not shown_result() and gained(before)==total(rows) and play.state.active.is_empty(),"the back key closes and pays: %d of %d" % [gained(before),total(rows)])

func failed_screen(how: String, before: Dictionary, picture: String) -> void:
	if not await result_opens(how):return
	var window: RefCounted=result_window()
	ck(window.member==RESULT.RESULT and window._scene.playback_status().clip==RESULT.FAIL and part("Nd_Reward")==null and part("Nd_Reward_OrimBoss")==null,how+": Mission Failed without a reward")
	ck(int(w.orim_current_land().get("land_id",-1))!=48752,how+": he is home")
	if picture=="fail":
		# Its clip stands still for the touch: a busy computer may reach the
		# frame that lets go within a few drawn frames.
		window._scene.set_process(false)
		ck(not window.can_go_on(),"a failed run's screen holds at first")
		await tap_at(FREE)
		ck(shown_result(),"an early touch does not close it")
		# The game itself saves the closed run under the screen: wait for that,
		# so that a changed save below could only come from the taps.
		var closed: int=Time.get_ticks_msec()+20000
		while Time.get_ticks_msec()<closed and not play.state.active.is_empty():await process_frame
		if shown_result():window._scene.set_process(true)
		await preload("res://tests/support/touch_calm.gd").wait(self)
		if ck(not window.can_go_on(),"its clip still plays"):
			var skipped: Dictionary=await DOUBLE_TAP.skip(self,w,window,FREE,true)
			ck(DOUBLE_TAP.good(skipped) and shown_result(),"two quick taps end its clip and do not close it: "+str(skipped))
			await preload("res://tests/support/touch_calm.gd").wait(self)
	await until_touchable()
	ck(seen(part("Nd_Title/Sp_MissionFailed")) and not seen(part("Nd_Title/Sp_MissionClear")),how+": the failed title")
	if not picture.is_empty():await capture(picture)
	var until: int=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<until and not play.state.active.is_empty():await process_frame
	ck(play.state.active.is_empty() and shown_result(),how+": the run is closed under it")
	await close_result()
	ck(w.inventory==before and play.check_idle().is_empty(),how+": nothing given, the next try is free")

func failures_without_reward() -> void:
	var opened: int=play.orim_open_chapter()
	if not await enter():return
	var before: Dictionary=carried()
	hero().hero_hp=0
	play.finish_orim(false,int(Time.get_unix_time_from_system()))
	await failed_screen("death",before,"fail")
	if not await enter():return
	await play.stop_loading()
	await failed_screen("도전 종료",before,"")
	if not await enter():return
	ck(w.dungeon523_return_to_village().get("ok",false),"he walks out")
	await failed_screen("walking out",before,"")
	if not await enter():return
	play.orim_open=float(PLAY.ORIM_OPEN_SECONDS)-0.5
	await failed_screen("30 minutes",before,"")
	ck(play.orim_open_chapter()==opened,"a lost run opens nothing")
	# A new run or a loaded save never finds an old screen.
	if not await enter():return
	play.stop()
	ck(not play.orim_result.is_empty(),"left again")
	await result_opens("left")
	if not await enter():return
	ck(play.orim_result.is_empty(),"a new run takes the old screen away")
	play.stop()
	await result_opens("left once more")
	ck(play.restore(JSON.parse_string(JSON.stringify(play.snapshot()))) and not shown_result() and play.orim_result.is_empty(),"so does a loaded save")

func reload_before_claim() -> void:
	if not await enter() or not await kill_boss():return
	var before: Dictionary=carried()
	if not await result_opens("before a reload"):return
	var saved: Dictionary=saved_play()
	ck(saved.active.status=="cleared" and saved.active.rewards.size()==play.state.active.rewards.size(),"the save holds the unpaid run")
	var rows: Array=play.state.active.rewards.duplicate(true)
	ck(play.restore(saved),"loaded")
	for i: int in 60:await process_frame
	ck(not shown_result() and w.inventory==before,"nothing pays itself after a reload")
	var page: RefCounted=await page_open()
	ck(words(page_node(CHALLENGE+"/Nd_Normal/Text_Challenge"))=="보상 받기","the dungeon window still has it")
	await touch_at(area(page_node(CHALLENGE)).get_global_transform_with_canvas()*(area(page_node(CHALLENGE)).size*0.5))
	for i: int in 10:await process_frame
	ck(play.state.active.is_empty() and gained(before)==total(rows),"and pays it once: %d of %d" % [gained(before),total(rows)])
	if page.is_open():h._close_workspace()
	await frames()

func refused_save() -> void:
	if not await enter() or not await kill_boss():return
	var before: Dictionary=carried()
	if not await result_opens("before a refused save"):return
	var rows: Array=play.state.active.rewards.duplicate(true)
	var file: String=FileAccess.get_sha256(w.save_path())
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary) -> Error:return ERR_CANT_CREATE
	await close_result()
	w.equipment_collections.test_save_writer=Callable()
	ck(play.state.active.get("status","")=="cleared" and w.inventory==before and FileAccess.get_sha256(w.save_path())==file and message().contains("던전 창"),"a refused save pays nothing and says where it waits: "+message())
	ck(play.claim().get("ok",false) and gained(before)==total(rows) and not play.claim().ok,"then it is paid once: %d of %d" % [gained(before),total(rows)])

## The bag has neither places nor a weight that refuse a reward. A retired item of
## the draw is not shown, and named when the rest is paid.
func too_many() -> void:
	if not await enter():return
	run_state().seed=drawing_seed(false)
	if not await kill_boss() or not await result_opens("before a full bag"):return
	var rows: Array=play.state.active.rewards.duplicate(true)
	ck(RESULT.items(rows).size()<rows.size(),"a retired item was drawn")
	for i: int in 400:w.inventory["시험 짐 %d" % i]=100000
	var before: Dictionary=carried()
	message_clear()
	await close_result()
	ck(play.state.active.is_empty() and gained(before)==total(rows) and message().begins_with("미지급 "),"a bag of 400 more kinds takes all of it: %d of %d, %s" % [gained(before),total(rows),message()])
	evidence["withheld"]=message()
	for i: int in 400:w.inventory.erase("시험 짐 %d" % i)

func either_mode() -> void:
	# 하드 chapter 2 opens chapter 3 in both modes; replaying opens nothing more.
	ck(play.orim_open_chapter()==2,"chapter 2 is the last open one: %d" % play.orim_open_chapter())
	if not await enter(121):return
	jump(419.8)
	if not await result_opens("하드"):return
	ck(result_window().result.hard and result_window().result.chapter==2 and play.orim_open_chapter()==3,"a hard clear opens the next chapter")
	await close_result()
	for stage: int in [22,131]:ck(play.orim_entry_status(stage).reason.is_empty(),"stage %d is open" % stage)
	for stage: int in [32,141]:ck(play.orim_entry_status(stage).reason==ENTRY.text(44854),"stage %d is not" % stage)
	if not await enter(2):return
	jump(419.8)
	if not await result_opens("chapter 1 again"):return
	await close_result()
	ck(play.orim_open_chapter()==3 and play.orim_entry_status(22).reason.is_empty(),"replaying an open chapter keeps the line")

func old_saves() -> void:
	var now: Dictionary=JSON.parse_string(JSON.stringify(play.snapshot()))
	var old: Dictionary=now.duplicate(true)
	old.erase("orim_opened")
	old.attempts={"normal:20800":1}
	ck(play.restore(old) and play.orim_open_chapter()==10 and play.orim_entry_status(201).reason.is_empty(),"a save with runs from before the lock keeps every chapter")
	ck(play.commit(play.state.duplicate(true)).ok and int(saved_play().orim_opened)==10,"and the next save says so")
	old.attempts={}
	ck(play.restore(old) and play.orim_open_chapter()==1,"one without any starts at chapter 1")
	ck(play.restore(now) and play.orim_open_chapter()==3,"back")

## An install without the two scenes: the messages, and the dungeon window.
func without_scenes() -> void:
	var pack: RefCounted=controller._pack
	var window: RefCounted=controller._orim_result_window
	controller._orim_result_window=null
	if not await enter():return
	jump(419.8)
	# Another UI pack than the one the complete manifest belongs to.
	var sha: String=pack.manifest_sha256
	pack.manifest_sha256="another"
	message_clear()
	var until: int=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<until and play.hero_run():await process_frame
	ck(message().contains("던전 창에서 보상을 받을 수 있습니다") and play.orim_result.is_empty(),"without the scenes the message stays: "+message())
	pack.manifest_sha256=sha
	controller._orim_result_window=window
	while LOADING.busy(w):await process_frame
	for i: int in 60:await process_frame
	var rows: Array=play.state.active.rewards.duplicate(true)
	ck(not shown_result() and play.claim().ok,"and the dungeon window pays")
	# A chapter whose picture the pack lacks: only the background is missing.
	ck(controller.show_orim_result({"id":"x","success":true,"chapter":99,"hard":false,"clear":rows,"boss":rows,"lucky":rows},Callable()).ok and window.member==RESULT.BOX and not pictured(part(RESULT.STAGE)),"the box opens without its background")
	shows(part("Panel_Mask/Nd_Box"),rows,"with its items")
	await close_result()
