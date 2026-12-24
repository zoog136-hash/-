extends SceneTree
## User report 2026-12-23 (523.2064) "상아탑은 갑자기 안들어가진다": 상아탑
## 4~8층 share one hour a day (LandTimeLimitGroup 10332). With the hour used up
## the card looked open and only the last confirm refused. Actual Main on the
## original pack: every way into the tower works, and a spent hour is shown on
## the card, explained at the first touch and cured by its charge or the reset.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const MAP=preload("res://scripts/maps/current523_map_teleport.gd")
const GROUP: int=10332
const FLOORS: Array[int]=[75,76,77,280,281,282,283,284]
var world: Node
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("DUNGEON_TIME_SPENT_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else: check(not "--dungeon-time" in OS.get_cmdline_user_args(),"the original pack is required")
	print("DUNGEON_TIME_SPENT_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures},installed,"special dungeon time on actual Main")))
	quit(0 if failures.is_empty() else 1)

func frames(count: int) -> void:
	for _i: int in count:await process_frame

func land() -> int:return int(world.orim_current_land().get("land_id",-1))

func ready_to_move() -> void:
	world.portal_cooldown=0.0
	world.hp=world._effective_max_hp()

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.level=80
	world.gold=10000000
	world.inventory["다이아"]=100
	var service: RefCounted=world.dungeon_play
	# Every way in.
	for row: Array in [[183,280],[193,283]]:
		var entered: Dictionary=await service.begin_loading("special",row[0])
		check(entered.get("ok",false) and land()==row[1],"던전 창 #%d enters Land %d: %s"%[row[0],row[1],entered.get("reason","")])
		check((await service.stop_loading()).get("ok",false) and land()==4,"and leaves it")
		ready_to_move()
	var hadin: Dictionary=await world.current523_map_teleport_loading("m523area:893")
	check(hadin.ok and land()==284,"하딘 8층: "+str(hadin.reason))
	ready_to_move()
	var gate: Dictionary=await world.current523_map_teleport_loading("m523area:74")
	check(gate.ok and land()==4,"상아탑 입구: "+str(gate.reason))
	var controller: Object=world._aden_play_controller()
	var stairs: int=0
	for floor_land: int in [4]+FLOORS:
		for portal: Dictionary in DEF.related("Portal","SourceLandID",floor_land):
			var target: Dictionary=DEF.row("Territories",int(portal.TargetTerritoryID))
			if target.is_empty() or not (floor_land in FLOORS or int(target.LandID) in FLOORS):continue
			var walked: Dictionary=controller.use_walk_in_portal(int(portal.ID))
			stairs+=1
			check(walked.get("ok",false) and land()==int(target.LandID),"stair %d of Land %d leads to Land %d: %s"%[portal.ID,floor_land,target.LandID,walked.get("reason","")])
			await frames(2)
	check(stairs>=40,"every stair of the tower: %d"%stairs)
	ready_to_move()
	await controller.enter_source_land_loading(77,[32764,32838,32768,32846],world.MAP523_ARRIVAL_WAIVE)
	await frames(5)
	for npc: Dictionary in world.field_map.data.get("npc_spawn",[]):
		if int(npc.get("source523_earth_object_class_id",0))!=153:continue
		var at: Vector2=world.field_map.coordinates.to_world(Vector2(npc.source_position[0],npc.source_position[1]))
		world.player.global_position=world.field_map.nearest_clear_point(at,6).position
		world.refresh_map_after_jump()
		await frames(3)
		ready_to_move()
		var carried: Dictionary=await world._use_placed_portal(str(npc.get("id",npc.get("npc_id",""))))
		check(carried.ok and land()==280,"텔레포터 아도니스 leads to 4층: "+str(carried.reason))
		break
	ready_to_move()
	# The tower's hour runs while the player stands in it and stops at the world's
	# next accounting step after leaving (once a second). Always leave with it
	# running, whatever the speed of the machine, and see it stop.
	service.tick(1.0)
	check(service.state.active.get("kind","")=="special","the hour runs inside the tower")
	await world.current523_map_teleport_loading("m523area:74")
	check(land()==4,"back at the tower's entrance")
	var left_at: int=Time.get_ticks_msec()
	while not service.state.active.is_empty() and Time.get_ticks_msec()-left_at<10000:await process_frame
	check(service.state.active.is_empty(),"and stops once the player has left: %s"%service.state.active)
	# The hour is used up.
	check(service.time_block([GROUP]).is_empty(),"there is time before")
	spend(service)
	var why: String=service.time_block([GROUP])
	check(why.begins_with("던전 이용 시간을 모두 사용하여 이동할 수 없습니다") and why.contains("매일 05:00") and why.contains("시간 충전석"),"the reason names the reset and the charge: "+why)
	var gold: int=world.gold
	var refused: Dictionary=await service.begin_loading("special",183)
	check(not refused.ok and refused.reason==why and world.gold==gold and land()==4,"no entry, nothing paid")
	var tomorrow: int=int(Time.get_unix_time_from_system())+86400
	check(service.time_block([GROUP],tomorrow).is_empty(),"the next day it is full again")
	world.hud.open_source_dungeons()
	await frames(10)
	var ui: Variant=world.hud.original_main_ui_controller
	var window: RefCounted=ui.dungeon_window() if is_instance_valid(ui) else null
	if not check(window!=null and window.is_open(),"the original 던전 window opens"):return
	var index: int=window.rows.find_custom(func(entry: Dictionary) -> bool:return int(entry.get("row",{}).get("ID",-1))==183)
	if not check(index>=0,"상아탑 4층 is in the 특수 던전 list"):return
	check(card_text(window,index).has("이용 시간 만료"),"its card says so: %s"%[card_text(window,index)])
	var pressed: Dictionary=window._special_pressed(index)
	await frames(3)
	check(pressed.get("blocked","")==why and window.time_open and window.time_group==GROUP,"a touch says why and opens the charge window")
	check(world.hud.get_node_or_null("Root/TwilightConfirmation")==null,"no confirm that could not succeed")
	window._close_time()
	world.level=71
	pressed=window._special_pressed(index)
	check(pressed.get("blocked","")=="캐릭터 레벨이 낮아 입장할 수 없습니다." and world.hud.get_node_or_null("Root/TwilightConfirmation")==null,"level 71 is refused in the original words before any confirm: %s"%pressed)
	world.level=80
	var idle: Dictionary=service.state
	service.state=idle.duplicate(true)
	service.state.active={"kind":"orim","status":"cleared"}
	pressed=window._special_pressed(index)
	check(str(pressed.get("blocked","")).contains("오림의 흔적"),"an unclaimed 오림 reward names itself: %s"%pressed)
	service.state=idle
	# Charged.
	var next: Dictionary=service.state.duplicate(true)
	next.pools[str(GROUP)].bonus=3600
	check(service.commit(next).ok and service.time_block([GROUP]).is_empty(),"a charge opens it")
	var reopened: Array=card_text(window,index)
	check(not reopened.is_empty() and reopened.has("01시간00분") and not reopened.has("이용 시간 만료"),"and the card is open again: %s"%[reopened])
	window._close_requested()
	ready_to_move()
	check((await service.begin_loading("special",183)).get("ok",false) and land()==280,"and it is entered")
	world.queue_free()
	await process_frame

func spend(service: RefCounted) -> void:
	var next: Dictionary=service.state.duplicate(true)
	next.pools[str(GROUP)].base=0
	next.pools[str(GROUP)].bonus=0
	check(service.commit(next).ok,"the hour is spent")

## The words of one 특수 던전 card as the window builds it now.
func card_text(window: RefCounted,index: int) -> Array:
	var reads: Dictionary={}
	window._prepare_special_cards([index] as Array[int],reads,world)
	var content:=Node2D.new()
	root.add_child(content)
	var built: Dictionary=window._build_special_card(index,reads,content,Vector2(1000,400),world,int(Time.get_unix_time_from_system()))
	var words: Array=[]
	if check(built.get("ok",false),"the card is built: "+str(built.get("reason",""))):
		for node: Node in built.scene.find_children("*","",true,false):
			var label: Variant=node.get_meta("source_text") if node.has_meta("source_text") else null
			if label is Node:words.append(str(label.original_options.get("text","")))
	content.queue_free()
	return words
