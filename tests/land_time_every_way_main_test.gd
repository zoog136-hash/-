extends SceneTree
## User decision 2026-12-24: a 특수 던전's hours belong to its Lands, so they run
## and refuse whichever way the player comes (던전 창, 하딘, 아도니스, stairs, an
## AUTO schedule's return). Actual Main on the original pack, with 상아탑
## (Lands 280-284, pool 10332) and the always open 오만의 탑 beside it.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const POOL: String="10332"
var world: Node
var play_service: RefCounted
var now: int=0
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("LAND_TIME_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else: check(not "--land-time" in OS.get_cmdline_user_args(),"the original pack is required")
	print("LAND_TIME_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures},installed,"special dungeon hours on actual Main")))
	quit(0 if failures.is_empty() else 1)

class Told extends RefCounted:
	var seen: Array
	var paused: bool=false
	var status: String=""
	func _init(list: Array) -> void: seen=list
	func user_stopped(_schedule: Dictionary) -> void: pass
	func start_buy(_schedule: Dictionary) -> void: pass
	func on_death(_schedule: Dictionary,hunting: bool,record: Dictionary) -> bool:
		seen.append([hunting,record])
		return false

func land() -> int:return int(world.orim_current_land().get("land_id",-1))
func left() -> int:
	var pool: Dictionary=play_service.pool(int(POOL),now)
	return int(pool.base)+int(pool.bonus)

## `seconds` of the game's own half second steps.
func pass_time(seconds: int) -> void:
	for _i: int in seconds:
		now+=1
		play_service.tick(1.0,now)

func set_time(base: int,bonus: int=0) -> void:
	var next: Dictionary=play_service.state.duplicate(true)
	next.pools[POOL]={"period":play_service.pool(int(POOL),now).period,"base":base,"bonus":bonus}
	check(play_service.commit(next).ok,"%d + %d seconds are set"%[base,bonus])

func ready_to_move() -> void:
	world.portal_cooldown=0.0
	world.hp=world._effective_max_hp()

func village() -> void:
	world.content523_enter_land(4,[33424,32808,33434,32818],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE)
	pass_time(2)
	ready_to_move()

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.set_process(false)
	world.level=85
	world.gold=10000000
	world.inventory["다이아"]=1000
	play_service=world.dungeon_play
	now=int(Time.get_unix_time_from_system())
	var controller: Object=world._aden_play_controller()
	# Which Lands have hours.
	for id: int in [280,281,282,283,284]:check(play_service.timed_land(id).get("groups",[])==[10332],"상아탑 Land %d has the shared hour"%id)
	for id: int in [4,75,76,77,22792,22901,47914,44544,30]:check(play_service.timed_land(id).is_empty(),"Land %d has none"%id)
	# 하딘 to 8층, then up and down the stairs: one hour, counted once.
	check(world.current523_map_teleport("m523area:893").ok and land()==284,"하딘 leads to 8층")
	var start: int=left()
	pass_time(60)
	check(play_service.state.active.get("kind","")=="special" and start-left()<=61 and start-left()>=49,"its hour runs: %d s of 60"%(start-left()))
	ready_to_move()
	check(controller.use_walk_in_portal(513).ok and land()==283,"down to 7층")
	pass_time(60)
	check(start-left()<=121 and start-left()>=109 and int(play_service.state.active.land)==283,"and runs on there, not twice: %d s of 120"%(start-left()))
	village()
	var after: int=left()
	check(play_service.state.active.is_empty() and start-after<=123,"it stops outside: %d s"%(start-after))
	pass_time(120)
	check(left()==after,"nothing is counted in the village")
	# A stair from the free 3층, and a schedule's return.
	check(controller.enter_source_land(280,[32899,32762,32903,32766],world.MAP523_ARRIVAL_WAIVE),"the way of 아도니스 leads to 4층")
	pass_time(30)
	check(after-left()>=19,"its hour runs: %d"%(after-left()))
	village()
	after=left()
	var spot: Dictionary={"kind":"source","land_id":281,"cell":[32800,32850]}
	check(world.auto_schedule_reenter(spot).ok and land()==281,"a schedule returns to 5층")
	pass_time(30)
	check(after-left()>=19,"its hour runs as well: %d"%(after-left()))
	check(world.ai_users.hunting_field(),"AI users and clan raids still see a hunting field there")
	# A charge while the hour runs.
	var stone: int=0
	for id: int in play_service.rules.recharge_by_item:
		if int(play_service.rules.recharge_by_item[id].group_id)==10332 and not play_service.rules.recharge_by_item[id].item.row.TestItem:stone=id;break
	var uncharged: int=left()
	var charged: Dictionary=play_service.recharge(stone,now,false)
	check(charged.ok and left()==uncharged+3600,"an hour is charged inside: %s"%charged.get("reason",""))
	set_time(1800)
	# Death on AUTO: the schedule still learns that it was hunting.
	var schedule: Object=world.inventory_automation.maintenance
	var told: Array=[]
	var machine: Object=schedule.schedule_machine
	schedule.schedule_machine=Told.new(told)
	world.player.set_auto_enabled(true)
	world.hp=0
	world._respawn_player("시험")
	schedule.schedule_machine=machine
	check(told.size()==1 and told[0][0]==true and int(told[0][1].get("land_id",-1))==281,"a death there is told to the schedule as a hunting one: %s"%[told])
	check(play_service.state.active.is_empty(),"and ends the hour")
	world.death_recovery.state.dead_id=""
	world.player.set_auto_enabled(false)
	ready_to_move()
	if land()!=281:check(world.auto_schedule_reenter(spot).ok,"back in 5층")
	pass_time(3)
	# Over the save.
	var saved: Dictionary=JSON.parse_string(JSON.stringify(play_service.snapshot()))
	check(play_service.valid(saved).is_empty() and play_service.restore(saved),"the running hour is a valid save")
	var kept: int=left()
	pass_time(20)
	check(kept-left()<=21 and play_service.state.active.get("kind","")=="special","and goes on after a restart: %d"%(kept-left()))
	# The end inside, with a charge used after the base.
	set_time(5,20)
	pass_time(12)
	check(land()==281 and left()<=20,"the charged time follows the daily one: %d"%left())
	pass_time(30)
	check(left()==0 and land()==4 and play_service.state.active.is_empty(),"spent inside: back to the village")
	# No way in.
	ready_to_move()
	var gold: int=world.gold
	var gems: int=int(world.inventory["다이아"])
	var hadin: Dictionary=world.current523_map_teleport("m523area:893")
	check(not hadin.ok and hadin.reason==play_service.time_block([10332],now) and int(world.inventory["다이아"])==gems,"하딘 refuses with the same words, nothing paid: %s"%hadin.reason)
	await process_frame
	await process_frame
	var ui: Variant=world.hud.original_main_ui_controller
	var window: RefCounted=ui.dungeon_window() if is_instance_valid(ui) else null
	check(window!=null and window.is_open() and window.time_open and window.time_group==10332,"and opens the charge window")
	if window!=null and window.is_open():window._close_requested()
	check(not controller.enter_source_land(280,[32899,32762,32903,32766],world.MAP523_ARRIVAL_WAIVE) and world.CURRENT523_MAP_TELEPORT.arrival_refusal(controller.problem)==hadin.reason,"a portal refuses")
	var again: Dictionary=world.auto_schedule_reenter(spot)
	check(not again.ok and str(again.reason).contains("이용 시간") and land()==4,"a schedule is refused with the reason: %s"%again.reason)
	check(not play_service.begin("special",183,now).ok and world.gold==gold,"so is the 던전 창")
	check(world.content523_enter_land(22792,[32800,32800,32860,32860],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE).ok and land()==22792,"오만의 탑 stays open")
	village()
	# A character saved inside with nothing left.
	now+=86400
	check(play_service.land_refusal(280,now).is_empty() and left()==3600,"the next day it is open, with the full hour")
	set_time(3600)
	check(controller.enter_source_land(280,[32899,32762,32903,32766],world.MAP523_ARRIVAL_WAIVE),"inside again")
	pass_time(2)
	check(play_service.stop(now,false).ok,"the session ends in place")
	set_time(0)
	pass_time(3)
	check(land()==4,"standing inside without time leads to the village")
	world.queue_free()
	await process_frame
