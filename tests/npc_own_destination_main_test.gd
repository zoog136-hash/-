extends SceneTree
## Actual Main: NPCs whose original function is RequestTeleport (action 19)
## take the player to their own LandTeleport for its own price, walk-in stairs
## are not refused by rules that describe play inside a Land, and a refused
## level reads as the original sentence. Levels and prices still decide.
## Travel to the NPC's own Land is scripted; the NPC function itself, the
## portal and the charge are the game's.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const TOWN=preload("res://scripts/npc/source523_town_npcs.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const ARRIVAL=preload("res://scripts/maps/current523_map_teleport.gd")
## [Land of the NPC, EarthObjectClass, destination Land, price].
const ROUTES: Array=[
	[47323,4423,47313,50000],[47323,4731,47651,50000],[47804,4954,47734,500000],[47804,4904,47814,500000],
	[44624,3601,44544,50000],[4,4892,47742,100000]]
const MORE_ROUTES: Array=[[47954,0,47964,100000],[49373,0,49383,100000],[50842,0,43974,0],[50852,0,44004,0],[48161,0,48171,50000]]
## Portal rows: 켄트 성 던전 1 -> 2, 기란감옥 1 -> 2.
const STAIRS: Array=[[43892,15083,43902],[47742,19552,47752],[61,0,63]]
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Array=[]

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("NPC_OWN_DESTINATION_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	texts()
	var installed: bool=PROFILE.pack_configured()
	if installed: await play()
	else: check(not "--own-destination" in OS.get_cmdline_user_args(),"the original pack is required")
	print("NPC_OWN_DESTINATION_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"NPC and stair travel on actual Main")))
	quit(0 if failures.is_empty() else 1)

func texts() -> void:
	var level: String=ARRIVAL.arrival_refusal("원문 지역 조건 보류: native_definition_conditions_require_policy actor_level_requirement_not_met:MinLevel")
	check(level=="캐릭터 레벨이 낮아 입장할 수 없습니다.","the original level refusal: "+level)
	var held: String=ARRIVAL.arrival_refusal("원문 지역 조건 보류: native_definition_conditions_require_policy native_attribute_requires_policy:PccheckLog")
	check(held=="텔레포트 할 수 없습니다.","no internal code for the player: "+held)
	check(not TOWN.has_own_destination({"source523_sprite_id":8168,"source523_actions":["shop"]}),"only a teleport function travels")

func here() -> int: return int(world.field_map.data.get("source_land_id",-1)) if world.field_map!=null else -1

func go(land: int,box: Array) -> bool:
	if here()==land and box.is_empty(): return true
	var waive: Array=world.MAP523_ARRIVAL_WAIVE+world.DUNGEON523_ENTRY_WAIVE+["OkPVPRevengeTeleport","NoHellKillCount"]
	var moved: Dictionary=world.content523_enter_land(land,box,waive)
	await process_frame
	return check(moved.get("ok",false),"reach Land %d: %s"%[land,moved.get("reason","")])

func spot(class_id: int,land: int,target: int,price: int) -> Dictionary:
	for region: Array in [TOWN.INPUTS.project_regions(land).get(land,[])]:
		for npc: Dictionary in region:
			var id: int=int(npc.get("source523_earth_object_class_id",-1))
			if class_id>0 and id!=class_id: continue
			if not TOWN.has_own_destination(npc) or TOWN.is_placed_portal(npc): continue
			var unit: Array=DEF.related("EarthObjectUnit","EarthObjectClassID",id).filter(func(row: Dictionary) -> bool:return row.UnitID==32)
			var way: Dictionary=TOWN.LAND_TRAVEL.teleport(DEF,int(unit[0].Value))
			if int(way.land_id)==target and int(way.cost)==price: return npc
	return {}

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	world.save_timer=-100000
	if check(QA.enter_game(world),"enter Main"):
		await QA.wait_for_aden_source(self,world)
		world.player.set_auto_enabled(false)
		world.player.set_physics_process(false)
		var full: bool="--full" in OS.get_cmdline_user_args()
		for route: Array in (ROUTES+MORE_ROUTES if full else ROUTES): await by_npc(route)
		for stair: Array in STAIRS: await by_stair(stair)
	world.queue_free();await process_frame

func by_npc(route: Array) -> void:
	world.level=95
	var listed: Dictionary=spot(route[1],route[0],route[2],route[3])
	if not check(not listed.is_empty(),"an NPC of Land %d goes to Land %d"%[route[0],route[2]]): return
	var at: Array=listed.source_position
	if not await go(route[0],[int(at[0])-3,int(at[1])-3,int(at[0])+3,int(at[1])+3]): return
	var npc: Dictionary=TOWN.record(world,str(listed.id))
	if not check(not npc.is_empty() and TOWN.nearby(world,npc),"%s stands within reach"%listed.name): return
	var price: int=route[3]
	if price>0:
		world.gold=price-1
		await world._open_town_npc_function(npc)
		check(here()==int(route[0]) and world.gold==price-1,"%s: one adena short stays and pays nothing"%listed.name)
	world.level=10
	world.gold=price+7
	await world._open_town_npc_function(npc)
	check(here()==int(route[0]) and world.gold==price+7,"%s: a low level stays and pays nothing"%listed.name)
	world.level=95
	world.portal_cooldown=0.0
	await world._open_town_npc_function(npc)
	await process_frame
	evidence.append([listed.name,route[0],here(),price+7-world.gold,str(world._aden_play_controller().get("problem")).left(160)])
	check(here()==int(route[2]) and world.gold==7,"%s: Land %d for %d adena, at Land %d with %d left"%[listed.name,route[2],price,here(),world.gold])

func by_stair(stair: Array) -> void:
	world.level=95
	var portal: Dictionary=DEF.row("Portal",stair[1]) if stair[1]>0 else {}
	if portal.is_empty():
		for row: Dictionary in DEF.related("Portal","SourceLandID",stair[0]):
			if int(DEF.row("Territories",int(row.TargetTerritoryID)).get("LandID",-1))==int(stair[2]): portal=row;break
	if not check(not portal.is_empty(),"a portal from Land %d to %d"%[stair[0],stair[2]]): return
	var x: int=int(portal.SourceX);var y: int=int(portal.SourceY)
	if not await go(stair[0],[x-12,y-12,x+12,y+12]): return
	var controller: RefCounted=world._aden_play_controller()
	if int(stair[2]) in [43902,47752]:
		world.level=10
		var low: Dictionary=controller.use_walk_in_portal(int(portal.ID))
		check(not low.ok and here()==int(stair[0]) and ARRIVAL.arrival_refusal(str(low.reason)).contains("레벨"),"Land %d still asks its level: %s"%[stair[2],str(low.reason).left(200)])
		world.level=95
	var walked: Dictionary=controller.use_walk_in_portal(int(portal.ID))
	await process_frame
	evidence.append(["portal %d"%int(portal.ID),stair[0],here(),str(walked.get("reason","")).left(200)])
	check(walked.ok and here()==int(stair[2]),"the way from Land %d to %d is open: %s"%[stair[0],stair[2],str(walked.get("reason","")).left(200)])
