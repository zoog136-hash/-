extends SceneTree
## User report 2026-12-23: "상아탑은 갑자기 안들어가진다". Every original way into
## 상아탑 on actual Main with the original pack: the map teleports (입구, 하딘
## 8층), 던전 창 (4층, 7층) and each stair (Portal rows of Lands 4, 75-77,
## 280-284). 4~8층 share one hour a day (LandTimeLimitGroup 10332) from level 72:
## once it is spent, and below that level, the card says so in the original's
## words before any confirmation, and the next day it opens again.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const FLOORS: Array[int]=[75,76,77,280,281,282,283,284]
const FOURTH: int=183
const SEVENTH: int=193
const TIME_TEXT: String="던전 이용 시간을 모두 사용하여 이동할 수 없습니다."
const LEVEL_TEXT: String="캐릭터 레벨이 낮아 입장할 수 없습니다."
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("IVORY_TOWER_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var installed: bool=PROFILE.pack_configured()
	if installed: await play()
	print("IVORY_TOWER_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},installed,"every way into 상아탑 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func land() -> int:return int(world.orim_current_land().get("land_id",-1))

func settle(frames: int=10) -> void:
	for _i: int in frames: await process_frame

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"): return
	await QA.wait_for_aden_source(self,world)
	await settle(20)
	world.level=85
	world.gold=50000000
	world.inventory["다이아"]=1000
	await teleports()
	await stairs()
	await window()
	world.queue_free()
	await process_frame

func teleports() -> void:
	var gate: Dictionary=world.current523_map_teleport("m523area:74")
	check(gate.get("ok",false) and land()==4,"the map teleport reaches 상아탑 입구: %s"%gate.get("reason",""))
	await settle()
	var eighth: Dictionary=world.current523_map_teleport("m523area:893")
	check(eighth.get("ok",false) and land()==284,"하딘 reaches 8층: %s"%eighth.get("reason",""))
	await settle()

func stairs() -> void:
	var controller: RefCounted=world._aden_play_controller()
	var walked: int=0
	for floor_land: int in [4]+FLOORS:
		for portal: Dictionary in DEF.related("Portal","SourceLandID",floor_land):
			var target: Dictionary=DEF.row("Territories",int(portal.TargetTerritoryID))
			if target.is_empty() or not (floor_land in FLOORS or int(target.LandID) in FLOORS): continue
			var result: Dictionary=controller.use_walk_in_portal(int(portal.ID))
			walked+=1
			check(result.get("ok",false) and land()==int(target.LandID),"stair %d of Land %d leads to Land %d: %s"%[portal.ID,floor_land,target.LandID,result.get("reason","")])
			await settle(2)
	evidence.stairs=walked
	check(walked>=40,"every stair of the tower was tried: %d"%walked)

func press(dungeon: int) -> Dictionary:
	world.hud.open_source_dungeons()
	await settle(20)
	var window: RefCounted=world.hud.original_main_ui_controller.dungeon_window() if is_instance_valid(world.hud.original_main_ui_controller) else null
	if not check(window!=null and window.is_open(),"the original 던전 window opens"): return {}
	for i: int in window.rows.size():
		if int(window.rows[i].row.ID)==dungeon: return window._special_pressed(i)
	check(false,"the window lists dungeon %d"%dungeon)
	return {}

func window() -> void:
	var dungeon: RefCounted=world.dungeon_play
	for id: int in [FOURTH,SEVENTH]:
		var entered: Dictionary=dungeon.begin("special",id)
		check(entered.get("ok",false) and land()==(280 if id==FOURTH else 283),"던전 창 enters dungeon %d: %s"%[id,entered.get("reason","")])
		await settle()
		check(dungeon.stop().get("ok",false) and land()==4,"나가기 returns to the village")
		await settle()
	var pressed: Dictionary=await press(FOURTH)
	check(pressed.has("confirming"),"with time left the card asks to enter: %s"%pressed)
	var review: Node=world.hud.get_node_or_null("Root/TwilightConfirmation")
	if review!=null: review.queue_free()
	await settle()
	world.level=71
	pressed=await press(FOURTH)
	check(str(pressed.get("blocked",""))==LEVEL_TEXT,"level 71 is refused in the original words: %s"%pressed)
	world.level=85
	check(dungeon.begin("special",FOURTH).get("ok",false),"entry for the last seconds")
	var next: Dictionary=dungeon.state.duplicate(true)
	next.pools["10332"].base=1
	next.pools["10332"].bonus=0
	check(dungeon.commit(next).get("ok",false),"one second left")
	var until: int=Time.get_ticks_msec()+15000
	while not dungeon.state.active.is_empty() and Time.get_ticks_msec()<until: await process_frame
	await settle()
	check(dungeon.state.active.is_empty() and land()==4,"the spent hour returns to the village")
	var gold: int=world.gold
	for id: int in [FOURTH,SEVENTH]:
		pressed=await press(id)
		check(str(pressed.get("blocked",""))==TIME_TEXT and world.hud.get_node_or_null("Root/TwilightConfirmation")==null,"dungeon %d says the time is spent, without a confirmation: %s"%[id,pressed])
		check(str(dungeon.begin("special",id).get("reason",""))==TIME_TEXT and world.gold==gold,"entering is refused in the same words, nothing charged")
	var tomorrow: int=int(Time.get_unix_time_from_system())+86400
	check(dungeon.special_refusal(dungeon.rules.special_by_id[FOURTH],tomorrow).is_empty(),"the next day opens it again")
