extends "res://tests/orim_source_entry_main_test.gd"
## 오림의 흔적 played by its original rules on actual Main with the original
## pack at 2000x897: entered by touch, moved with the stick. Checks the clock
## that starts on the visible field, the original cell speed, reach, attack time
## and damage, that the character's own hits and real HP stay out of the run, the
## healing sphere (100), the opal box (+2 levels), the priority places of a full
## field, the three ways a run ends, and a run saved by the build before this.
const RUN = preload("res://scripts/orim523/orim523_run.gd")
const WALK = preload("res://scripts/maps/source_walk_speed.gd")
var play: RefCounted
var pack_ran: bool = false

func run() -> void:
	if PRESENCE.definitions():
		root.size=Vector2i(2000,897)
		w=load("res://Main.tscn").instantiate()
		root.add_child(w);current_scene=w
		w.save_timer=-100000
		await frames()
		if ck(QA.enter_game(w),"actual Main enters"):
			await QA.wait_for_aden_source(self,w)
			h=w.hud;play=w.dungeon_play;controller=h.original_main_ui_controller
			w.level=85;w.ain_service.blessing=200
			if ck(w.current523_aden_source_active() and w.source_dungeons.load_configured().get("ok",false),"original field and dungeon data"):
				pack_ran=true
				await session()
		h.close_workspace() if h!=null and h.has_method("close_workspace") else null
		play=null;h=null;controller=null
		w.queue_free();w=null
		for i: int in 8:await process_frame
	print("ORIM523_RULES_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures},pack_ran,"오림의 흔적 played on actual Main")))
	quit(0 if failures.is_empty() else 1)

func run_state() -> Dictionary: return play.state.active

func elapsed() -> int: return int(Time.get_unix_time_from_system())-int(run_state().started)

func role_actors(role: String) -> Array:
	return play.actors.values().filter(func(a: Variant)->bool:return is_instance_valid(a) and not a.dead and a.get_meta("dungeon_play_role","")==role)

## Puts the played clock at `seconds` without playing the waves before it.
func jump(seconds: float) -> void:
	play.orim_played=seconds
	run_state().cursor=play._orim_stage_plan(int(run_state().stage_id)).queue.size();run_state().remaining_count=0

func clear_field() -> void:
	for actor: Variant in play.actors.values():
		if is_instance_valid(actor):actor.free()
	play.actors.clear()

func enter_by_touch() -> bool:
	h._open_source_dungeons("orim",0,"source_dungeons","던전")
	for i: int in 6:await process_frame
	var window: RefCounted=controller.dungeon_window()
	if not ck(window!=null and window.is_open(),"original dungeon window"):return false
	if window.hero<0 and not await choose_hero(window):return false
	return await challenge(window)

func press_screen(at: Vector2, down: bool, index: int = 7) -> void:
	var event:=InputEventScreenTouch.new()
	event.index=index;event.pressed=down;event.position=at
	root.push_input(event,true)

func session() -> void:
	w.player.set_auto_enabled(true)
	if not await enter_by_touch() or not ck(play.hero_run() and w.orim_current_land().get("land_id")==48752,"the stage is entered by touch"):return
	ck(elapsed()<=2 and play.orim_played<2.0,"the clock starts on the visible field: %d s" % elapsed())
	await process_frame
	ck(not w.player.auto_enabled,"AUTO does not fight for the hero")
	await clock()
	await fight()
	await pickups()
	await endings()
	await older_save()
	await thirty_minutes()

func clock() -> void:
	var before: float=play.orim_played
	OS.delay_msec(2500)
	await process_frame;await process_frame
	ck(play.orim_played-before<1.0,"a frame of 2.5 s does not eat the run: %.2f" % (play.orim_played-before))
	paused=true
	var until: int=Time.get_ticks_msec()+1600
	before=play.orim_played
	while Time.get_ticks_msec()<until:await process_frame
	paused=false
	until=Time.get_ticks_msec()+1300
	while Time.get_ticks_msec()<until:await process_frame
	var ran: float=play.orim_played-before
	ck(ran<1.6 and absi(elapsed()-int(play.orim_played))<=1,"a pause does not count and started follows: %.2f, %d/%d" % [ran,elapsed(),int(play.orim_played)])
	ck(play.actors.is_empty(),"no wave before its time")
	play.orim_played=9.6
	until=Time.get_ticks_msec()+20000
	while play.actors.size()<5 and Time.get_ticks_msec()<until:await process_frame
	ck(play.actors.size()==5 and play.orim_played>=10.0 and play.orim_played<13.0,"the first wave of 5 comes at 10 s: %d at %.1f" % [play.actors.size(),play.orim_played])

func fight() -> void:
	var stage: Dictionary=play.orim_model().stages[2]
	var wolf: TwilightMonster=play.actors.values()[0]
	var view: Rect2=w.get_viewport().get_canvas_transform().affine_inverse()*w.get_viewport().get_visible_rect()
	ck(int(stage.npc_damage)==0 and int(play.orim_model().stages[92].npc_damage)==5,"Land NpcBuff damage: none in the 1st stage, +5 in the 10th")
	ck(is_equal_approx(wolf.cell_speed,1.5) and absf(wolf.attack_interval-17.0/24.0)<0.001 and wolf.cell_reach>=1.0 and wolf.cell_reach<2.0,"original body: 1.5 cells/s, 17/24 s, one cell: %s" % str([wolf.cell_speed,wolf.attack_interval,wolf.cell_reach]))
	ck(wolf.max_hp==50 and not wolf._hunt_scaled,"original HP, no hunting-field scale")
	var step: Vector2=wolf.global_position
	wolf.set_physics_process(true)
	var from: float=play.orim_played
	while play.orim_played-from<1.0:await process_frame
	var cells: float=play.cells_between(step,wolf.global_position)
	ck(cells>0.8 and cells<2.0,"it really walks about 1.5 cells in a second: %.2f" % cells)
	# The character's own touch, buttons and hits do nothing to it.
	var hits: int=wolf.hp
	var before: Variant=w.selected_monster
	press_screen(wolf.get_global_transform_with_canvas().origin,true);await process_frame
	press_screen(wolf.get_global_transform_with_canvas().origin,false);await process_frame
	ck(w.selected_monster==before,"a touch does not make it the character's target")
	# The original screen shows no attack, target or AUTO button in the run; what
	# still sends their signals (a key) changes nothing either.
	var combat: Dictionary=controller._combat.ROOTS[controller._combat_scene.source_member]
	ck(controller.orim_run_is_shown() and [combat.attack,combat.auto,24560].all(func(offset: int) -> bool:return not controller._combat_scene.source_nodes[offset].is_visible_in_tree()),"the original run screen has no attack, target or AUTO button")
	h.attack_pressed.emit();h.target_pressed.emit()
	await process_frame
	ck(w.pending_attack.is_empty() and w.selected_monster==before,"attack and target stay without effect")
	wolf.take_damage(9999,false,"melee");wolf.take_damage(9999,false,"skill_counter")
	ck(wolf.hp==hits and not wolf.dead,"no hit of the character hurts it")
	h.auto_pressed.emit()
	for i: int in 20:await process_frame
	ck(not w.player.auto_enabled,"AUTO is put back off")
	ck(is_equal_approx(w.player.walk_speed_multiplier(),1.0),"the hero walks at the original base speed: %.2f" % w.player.walk_speed_multiplier())
	# Hit of the hero: 10, off the hero's HP only.
	var real: int=w.hp;var hero: Dictionary=run_state().orim
	var hp: int=int(hero.hero_hp)
	wolf.player_hit.emit(wolf,99,"melee")
	ck(int(hero.hero_hp)==hp-10 and w.hp==real,"an ordinary monster takes 10 from the hero, nothing from the character: %d" % (hp-int(hero.hero_hp)))
	# Moving with the stick.
	for actor: Variant in play.actors.values():actor.set_physics_process(false)
	var pad: Control=h.joystick
	var at: Vector2=pad.get_global_transform_with_canvas()*(pad.size*0.5)
	var start: Vector2=w.player.global_position
	press_screen(at,true,3)
	var drag:=InputEventScreenDrag.new()
	drag.index=3;drag.position=at+Vector2(70,0);drag.relative=Vector2(70,0)
	root.push_input(drag,true)
	from=play.orim_played
	while play.orim_played-from<1.0:await process_frame
	press_screen(at+Vector2(70,0),false,3)
	var walked: float=play.cells_between(start,w.player.global_position)
	ck(walked>1.2 and walked<3.0,"the stick walks the hero about 2.25 cells/s: %.2f" % walked)
	ck(is_instance_valid(play.orim_hero_view) and play.orim_hero_view.walk_rate>1.0,"the hero's own body walks at his pace")

## A save replaces the state, so the run's record is read again every time.
func hero() -> Dictionary: return run_state().orim

func pickups() -> void:
	clear_field()
	hero().spells={};hero().offer=[];hero().pending=0
	hero().hero_hp=120
	jump(70.2)
	for i: int in 30:await process_frame
	var spheres: Array=role_actors("HealingSphere")
	if ck(spheres.size()==1,"the first healing sphere is there at 70 s: %d" % spheres.size()):
		var sphere: TwilightMonster=spheres[0]
		ck(play.cells_between(sphere.global_position,w.player.global_position)>3.0 and int(hero().hero_hp)==120,"it waits outside")
		hero().spells={"2":0};play.orim_magic.clear(play)
		sphere.global_position=w.player.global_position+Vector2(200,0)
		for i: int in 12:await process_frame
		ck(not sphere.dead,"the automatic magic leaves it alone")
		hero().spells={}
		sphere.global_position=w.player.global_position+Vector2(60,0)
		for i: int in 20:await process_frame
		ck(int(hero().hero_hp)==220 and role_actors("HealingSphere").is_empty(),"walking up to it heals the original 100: %d" % int(hero().hero_hp))
	# A full field still lets the special ones in.
	var row: Dictionary=play._orim_stage_plan(2).queue[0]
	for i: int in play.ORIM_LIVE_CAP:
		if play.actors.size()>=play.ORIM_LIVE_CAP:break
		play.spawn_actor(row,79052,"%d:test%d" % [int(row.ID),i])
	for actor: Variant in play.actors.values():actor.set_physics_process(false)
	jump(220.2)
	for i: int in 40:await process_frame
	ck(role_actors("OpalBox").size()==1 and role_actors("PointBox").size()==1 and role_actors("MiddleBoss").size()==1,"boxes and the middle boss do not wait for a free place")
	for actor: Variant in play.actors.values():actor.set_physics_process(false)
	var point: Array=role_actors("PointBox")
	if not point.is_empty():
		var cell: Vector2i=w.field_map.world_to_cell(point[0].global_position)+w.field_map.coordinates.origin
		ck(cell==Vector2i(32569,33099),"the token box stands on its original cell: "+str(cell))
	var opal: Array=role_actors("OpalBox")
	if not opal.is_empty():
		var level: int=int(hero().level)
		opal[0].take_hero_damage(opal[0].hp)
		ck(int(hero().level)==level+2 and int(hero().pending)==2,"the opal box gives two levels")
		await card_pause()
	# The two cards are drawn at random; one that lowers damage would change the hit.
	hero().spells={};play.orim_magic.clear(play)
	var middle: Array=role_actors("MiddleBoss")
	if not middle.is_empty():
		var hp: int=int(hero().hero_hp)
		middle[0].player_hit.emit(middle[0],1,"melee")
		ck(int(hero().hero_hp)==hp-30 and middle[0].max_hp==3000,"the middle boss: 3000 HP, 30 a hit")
	hero().offer=[];hero().pending=0
	# The 10th stage's box row names another Land; its cell counts.
	var box: Dictionary=SOURCE.row("Territories",225852)
	ck(int(box.get("LandID",0))!=int(play.orim_model().stages[92].land_id) and [int(box.StartX),int(box.StartY)]==[32761,32768],"the original row of the 10th stage's box")

## While a card is open the run stands: clock, monsters and hero. Both cards of
## the box are taken one after the other, then it goes on.
func card_pause() -> void:
	if not ck(not (hero().offer as Array).is_empty(),"a card is offered"):return
	for actor: Variant in play.actors.values():actor.set_physics_process(true)
	await process_frame;await process_frame
	var played: float=play.orim_played;var open: float=play.orim_open;var spot: Vector2=w.player.global_position
	var until: int=Time.get_ticks_msec()+1500
	while Time.get_ticks_msec()<until:await process_frame
	ck(play.orim_played==played and play.orim_open>open+1.0,"choosing a card stops the run, not the 30 minutes: %.2f, %.2f" % [play.orim_played-played,play.orim_open-open])
	ck(not w.player.is_physics_processing() and w.player.global_position==spot and play.actors.values().all(func(a: Variant)->bool:return not a.is_physics_processing()),"hero and monsters stand")
	ck(play.choose_skill(int(hero().offer[0])).get("ok",false) and int(hero().pending)==1,"the first card is taken")
	await process_frame
	ck(not w.player.is_physics_processing(),"the second card still holds the run")
	ck(play.choose_skill(int(hero().offer[0])).get("ok",false) and int(hero().pending)==0,"the second card is taken")
	await process_frame;await process_frame
	ck(w.player.is_physics_processing() and play.actors.values().any(func(a: Variant)->bool:return a.is_physics_processing()),"then everything moves again")
	for actor: Variant in play.actors.values():actor.set_physics_process(false)

func thirty_minutes() -> void:
	play.state.attempts.clear()
	if not await fresh():return
	play.orim_open=1799.8
	await settled("")
	ck(play.state.active.is_empty() and not play.hero_run(),"30 minutes in the run end it without a reward")

func settled(status: String) -> bool:
	var until: int=Time.get_ticks_msec()+40000
	while Time.get_ticks_msec()<until:
		await process_frame
		if not LOADING.busy(w) and play.state.active.get("status","") == status and int(w.orim_current_land().get("land_id",-1))!=48752:return true
	return false

## The original result screen of the run that just ended, closed by touches. Of a
## cleared run that is when its rewards are paid.
func leave_result() -> void:
	var until: int=Time.get_ticks_msec()+60000
	while Time.get_ticks_msec()<until and not controller.orim_result_is_open():await process_frame
	ck(controller.orim_result_is_open(),"the original result screen opens")
	while Time.get_ticks_msec()<until and controller.orim_result_is_open():
		await process_frame
		if not controller._orim_result_window.can_go_on():continue
		press_screen(Vector2(200,600),true)
		await process_frame
		press_screen(Vector2(200,600),false)
		await process_frame;await process_frame
	ck(not controller.orim_result_is_open(),"and closes")

func endings() -> void:
	var bag: String=JSON.stringify(w.inventory)
	run_state().orim.hero_hp=5
	var any: TwilightMonster=role_actors("Monster")[0]
	any.player_hit.emit(any,1,"melee")
	ck(run_state().status=="failed" and run_state().rewards.is_empty() and run_state().success==false,"death fails the run and gives nothing")
	await settled("")
	await leave_result()
	ck(play.state.active.is_empty() and not w.hud==null and JSON.stringify(w.inventory)==bag,"the failed run is closed after the way back")
	ck(int(w.orim_current_land().get("land_id",-1))==4 and not play.hero_run(),"back in the village")
	await refused_return()
	# Surviving: cleared, the clear reward only.
	play.state.attempts.clear()
	if not await fresh():return
	jump(419.7)
	ck(await settled("cleared"),"420 seconds survived clear the stage")
	var base: int=play.rules.stage("orim",2).normal_rewards.size()
	ck(run_state().success==true and run_state().rewards.size()==base,"survival gives the clear reward only: %d of %d" % [run_state().rewards.size(),base])
	await leave_result()
	ck(play.state.active.is_empty() and JSON.stringify(w.inventory)!=bag,"and it is paid")
	# The boss: at once, with what its remaining time earns.
	play.state.attempts.clear()
	if not await fresh():return
	jump(320.2)
	for i: int in 30:await process_frame
	var boss: Array=role_actors("Boss")
	if not ck(boss.size()==1 and boss[0].max_hp==4000 and boss[0].is_boss,"the boss comes at 320 s with its original 4000 HP"):return
	boss[0].take_damage(99999,false,"melee")
	ck(not boss[0].dead,"the character cannot kill the boss")
	boss[0].take_hero_damage(4000)
	ck(run_state().status=="cleared" and run_state().success==true and run_state().rewards.size()>base+1,"the boss killed clears at once with care and lucky rewards: %d" % run_state().rewards.size())
	await settled("cleared")
	bag=JSON.stringify(w.inventory)
	await leave_result()
	ck(play.state.active.is_empty() and JSON.stringify(w.inventory)!=bag,"boss rewards are paid")

## A failed run whose starting point refuses the hero: the village takes him; if
## that is refused too, the run is closed after that one try.
func refused_return() -> void:
	for shut: bool in [false,true]:
		play.state.attempts.clear()
		if not await fresh():return
		run_state().home.land_id=999999
		w.player.movement_locked=shut
		play.finish_orim(false,int(Time.get_unix_time_from_system()))
		var until: int=Time.get_ticks_msec()+40000
		while Time.get_ticks_msec()<until and (LOADING.busy(w) or not play.state.active.is_empty()):await process_frame
		var land: int=int(w.orim_current_land().get("land_id",-1))
		ck(play.state.active.is_empty() and play.check_idle().is_empty(),"a refused way back does not hold the failed run open")
		if not shut:
			ck(land==4 and play.orim_return_note=="마을 귀환","the village takes him instead: %d %s" % [land,play.orim_return_note])
			continue
		ck(land==48752 and play.orim_return_note.begins_with("귀환 실패"),"both refused: he stays, told why: %d %s" % [land,play.orim_return_note])
		var again: int=0
		until=Time.get_ticks_msec()+2500
		while Time.get_ticks_msec()<until:
			await process_frame
			again+=int(LOADING.busy(w))
		ck(again==0,"and it is not tried again and again")
		w.player.movement_locked=false
		ck(w.dungeon523_return_to_village().get("ok",false) and int(w.orim_current_land().get("land_id",-1))==4,"the ordinary return brings him out")

func fresh() -> bool:
	w.portal_cooldown=0.0
	w.ain_service.blessing=200
	var begun: Dictionary=await w.run_map_loading(play.begin_loading.bind("orim",2),"오림")
	if not ck(begun.get("ok",false) and play.hero_run(),"entered again: "+str(begun.get("reason",""))):return false
	await process_frame;await process_frame
	return true

## A run in progress as the build before this saved it: no played time, the
## clock at the wall, the game closed for hours.
func older_save() -> void:
	play.state.attempts.clear()
	if not await fresh():return
	play.orim_played=20.5
	for i: int in 60:await process_frame
	ck(play.actors.size()>=5,"waves are on the field")
	var saved: Dictionary=play.snapshot()
	saved.active.erase("played")
	saved.active.started=int(Time.get_unix_time_from_system())-9000
	saved.active.last=saved.active.started
	saved.settings.live_limit=16
	saved=JSON.parse_string(JSON.stringify(saved))
	var alive: Array=play.actors.keys().filter(func(token: String)->bool:return is_instance_valid(play.actors[token]) and not play.actors[token].dead)
	ck(play.valid(saved).is_empty() and play.restore(saved),"the older save is accepted: "+play.problem)
	for i: int in 40:await process_frame
	ck(play.hero_run() and play.orim_played>=19.0 and play.orim_played<24.0 and absi(elapsed()-int(play.orim_played))<=1,"it goes on from its last wave: %.1f" % play.orim_played)
	# The hero's own magic goes on: a monster is back, or he has killed it since.
	var lost: Array=alive.filter(func(token: String)->bool:return not run_state().events.has(token) and not (play.actors.has(token) and is_instance_valid(play.actors[token])))
	ck(alive.size()>=5 and lost.is_empty(),"with the monsters it had: %d, lost %s" % [alive.size(),str(lost)])
	ck(play._orim_flush().get("ok",false) and int(run_state().get("played",-1))>=19 and play.valid(JSON.parse_string(JSON.stringify(play.snapshot()))).is_empty(),"and is saved with its played time")
	ck(play.stop().get("ok",false) and play.state.active.is_empty(),"leaving gives nothing")
