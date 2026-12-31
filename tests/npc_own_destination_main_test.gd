extends SceneTree
## Actual Main: NPCs whose original function is RequestTeleport (action 19)
## take the player to their own LandTeleport for its own price, walk-in stairs
## are not refused by rules that describe play inside a Land, and a refused
## level reads as the original sentence. Levels and prices still decide.
## Travel to the NPC's own Land is scripted; the NPC function itself, the
## portal and the charge are the game's.
## 시간의 균열: 쿠쿨칸의 제단 and 포세이돈 신전 are entered from the NPC of the Land
## before them at the original level 80, their bosses stand there, the saved
## spot reopens and the player can leave.
const FRESH = preload("res://tests/support/fresh_start.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const TOWN=preload("res://scripts/npc/source523_town_npcs.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const ARRIVAL=preload("res://scripts/maps/current523_map_teleport.gd")
## [Land of the NPC, EarthObjectClass, destination Land, price]. The last is
## 기억의 섬: its world boss raid condition is waived, not its level or price.
const ROUTES: Array=[
	[47323,4423,47313,50000],[47323,4731,47651,50000],[47804,4954,47734,500000],[47804,4904,47814,500000],
	[44624,3601,44544,50000],[4,4892,47742,100000],[51001,9861,50911,50000]]
const MEMORY_ISLAND: int=50911
const MORE_ROUTES: Array=[[47954,0,47964,100000],[49373,0,49383,100000],[50842,0,43974,0],[50852,0,44004,0],[48161,0,48171,50000]]
## [Land of the NPC, EarthObjectClass, boss Land, its original bosses].
const ALTARS: Array=[[44004,4342,44014,[47734,47744]],[48171,5661,48181,[]],[48171,5671,48181,[]],[48171,5681,48181,[]],[48171,5691,48181,[]]]
const ALTAR_LEVEL: int=80
## Portal rows: 켄트 성 던전 1 -> 2, 기란감옥 1 -> 2, 야수 훈련장 -> 마수군왕의
## 집무실 and back.
const STAIRS: Array=[[43892,15083,43902],[47742,19552,47752],[61,0,63],[47583,18373,47513],[47513,18493,47583]]
const DOORS=preload("res://scripts/maps/judgement_hall_doors523.gd")
const SPAWNS=preload("res://scripts/maps/current523_source_spawns.gd")
## Sunday 2026-12-27 12:00 KST.
const SUNDAY_NOON: int=1798340400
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
	# Its trips end in a dungeon: the save it makes there is removed at the
	# end and whatever the profile held before is put back.
	var aside: Dictionary = FRESH.set_aside()
	check(not aside.has("error"), "the profile's earlier save is set aside: %s" % str(aside.get("error", "")))
	texts()
	var installed: bool=PROFILE.pack_configured()
	if installed: await play()
	else: check(not "--own-destination" in OS.get_cmdline_user_args(),"the original pack is required")
	FRESH.restore(aside)
	print("NPC_OWN_DESTINATION_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"NPC and stair travel on actual Main")))
	quit(0 if failures.is_empty() else 1)

## Names shown in the question: the place arrived at, in Korean.
func names() -> void:
	var back: Dictionary=TOWN.LAND_TRAVEL.teleport(DEF,int(DEF.related("EarthObjectUnit","EarthObjectClassID",2524).filter(func(row: Dictionary) -> bool:return row.UnitID==32)[0].Value))
	check(int(back.land_id)==4 and TOWN.destination_name(back,44544)=="잊혀진 섬 선착장","잊혀진 섬 -> the mainland names the pier it arrives at: "+TOWN.destination_name(back,44544))
	var latin: Array=[]
	for unit: Dictionary in DEF.rows("EarthObjectUnit"):
		if int(unit.UnitID)!=32: continue
		var route: Dictionary=TOWN.LAND_TRAVEL.teleport(DEF,int(unit.Value))
		if int(route.get("targets",0))!=1 or str(route.land_name).is_empty(): continue
		var shown: String=TOWN.destination_name(route,-1)
		if not hangul(shown) or shown.contains("Tel") or shown.contains("_"): latin.append([unit.EarthObjectClassID,shown])
	evidence.append({"names_without_korean":latin})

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
		check(world.current523_aden_source_active(),"the original map opens for the new character before its trips")
		world.player.set_auto_enabled(false)
		world.player.set_physics_process(false)
		names()
		await places()
		var full: bool="--full" in OS.get_cmdline_user_args()
		for route: Array in (ROUTES+MORE_ROUTES if full else ROUTES): await by_npc(route)
		for altar: Array in ALTARS: await by_altar(altar)
		for stair: Array in STAIRS: await by_stair(stair)
		await summit()
		for index: int in DOORS.PAIRS.size(): await hall(index)
	world.queue_free();await process_frame

func review() -> Control:
	var dialog: Control=world.hud.get_node_or_null("Root/TwilightConfirmation")
	return dialog if is_instance_valid(dialog) and not dialog.is_queued_for_deletion() else null

func hangul(text: String) -> bool:
	return range(text.length()).any(func(at: int) -> bool:return text.unicode_at(at)>=0xAC00 and text.unicode_at(at)<=0xD7A3)

## The area list no longer opens at these NPCs: every place it offered must
## still be one trip away from anywhere, by its marker on the world picture or
## by a row in the map's 텔레포트 tab.
func places() -> void:
	const WINDOW=preload("res://scripts/ui/original_ui/source_main_teleport_window.gd")
	var marked: Dictionary=WINDOW.marked_areas()
	var listed: Dictionary={}
	world.hud.toggle_map()
	for frame: int in 5: await process_frame
	var opened: Dictionary=world.hud.open_hadin_from_map()
	var window: Object=world.hud.original_main_ui_controller.teleport_window() if is_instance_valid(world.hud.original_main_ui_controller) else null
	if not check(opened.get("handled",false) and window!=null,"the map's 텔레포트 tab opens: %s"%[opened]): return
	for row: Dictionary in window._rows: listed[str(row.id)]=true
	window.close()
	world.hud.original_main_ui_controller.close_world_map()
	var lost: Array=[];var count: int=0
	for place: Dictionary in ARRIVAL.destinations():
		count+=1
		if not listed.has(str(place.id)) and not marked.has(str(place.id)): lost.append(place.name)
	check(count>=130 and lost.is_empty(),"none of the %d places is out of reach: %s"%[count,lost])
	check(listed.has("m523area:11") and listed.has("m523area:133"),"클라우디아 and 하늘정원 are listed")
	evidence.append({"places":count,"map_teleport_tab":listed.size()})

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
		world.level=95
		world.portal_cooldown=0.0
		await world._open_town_npc_function(npc)
		check(world.hud.message_label.text==TOWN.adena_shortage_text(),"%s: the original shortage text: %s"%[listed.name,world.hud.message_label.text])
		check(here()==int(route[0]) and world.gold==price-1,"%s: one adena short stays and pays nothing"%listed.name)
	world.level=84 if int(route[2])==MEMORY_ISLAND else 10
	world.gold=price+7
	world.portal_cooldown=0.0
	await world._open_town_npc_function(npc)
	check(world.hud.message_label.text=="캐릭터 레벨이 낮아 입장할 수 없습니다.","%s: the original level refusal: %s"%[listed.name,world.hud.message_label.text])
	check(here()==int(route[0]) and world.gold==price+7,"%s: a low level stays and pays nothing"%listed.name)
	check(review()==null,"%s: a refused trip asks nothing"%listed.name)
	world.level=95
	world.portal_cooldown=0.0
	await world._open_town_npc_function(npc)
	var offer: Dictionary=TOWN.travel_review(world._npc_travel_quote(str(npc.id)).get("route",{}),here())
	check(here()==int(route[0]) and world.gold==price+7 and review()!=null,"%s: a tap only asks: %s"%[listed.name,offer.body])
	check(offer.body.contains("무료" if price==0 else TOWN._number(price)+" 아데나") and hangul(offer.body.get_slice("\n",0)),"%s: the question names the place and the price: %s"%[listed.name,offer.body])
	if review()!=null: review().dismiss()
	await process_frame
	check(here()==int(route[0]) and world.gold==price+7 and review()==null,"%s: no is no"%listed.name)
	await world._open_town_npc_function(npc)
	if review()!=null: review()._accept()
	for frame: int in 900:
		if here()==int(route[2]): break
		await process_frame
	await process_frame
	evidence.append([listed.name,route[0],here(),price+7-world.gold,str(world._aden_play_controller().get("problem")).left(160)])
	check(here()==int(route[2]) and world.gold==7,"%s: Land %d for %d adena, at Land %d with %d left"%[listed.name,route[2],price,here(),world.gold])
	if int(route[2])==MEMORY_ISLAND and here()==MEMORY_ISLAND: await memory_island()

## Its monsters stand there, one can be beaten, and the player goes home; its
## own level is still asked.
func memory_island() -> void:
	var found: Node=null
	var until: int=Time.get_ticks_msec()+45000
	var regions: Array=world.field_map.data.monster_spawn
	check(not regions.is_empty(),"기억의 섬 places monsters")
	if regions.is_empty(): return
	var near: Dictionary=world.field_map.nearest_clear_point(world.field_map.coordinates.to_world(Vector2((regions[0].source_rect as Rect2i).get_center())))
	if near.ok: world.player.global_position=near.position
	while found==null and Time.get_ticks_msec()<until:
		await process_frame
		for slot: Dictionary in world.field_population.slots:
			if is_instance_valid(slot.monster) and not slot.monster.dead and is_instance_valid(slot.monster.source_m_view): found=slot.monster;break
	if not check(found!=null,"a monster of 기억의 섬 stands with its original body"): return
	var name: String=found.monster_name
	found.hp=1
	found.take_damage(1000000)
	check(found.dead,"%s can be beaten"%name)
	world.portal_cooldown=0.0
	var left: Dictionary=world.return_current523_source_to_aden()
	check(left.get("ok",false) and here()==4,"and the player goes home: %s"%str(left.get("reason","")))
	evidence.append([name,"beaten",here()])

## 대법관의 심판장: walked into from each 군왕 office and back, step by step.
func hall(index: int) -> void:
	var pair: Array=DOORS.PAIRS[index]
	world.level=95
	if not await go(pair[0],box(pair[2])): return
	var controller: RefCounted=world._aden_play_controller()
	world.portal_cooldown=0.0
	world.level=69
	check(not controller.use_walk_in_portal(-(index*2+1)).ok and here()==int(pair[0]),"office %d: level 69 stays out"%pair[0])
	world.level=95
	for way: Array in [[pair[1],DOORS.HALL,"in"],[pair[3],int(pair[0]),"out"]]:
		var field: Object=world.field_map
		var door: Vector2=field.coordinates.to_world(Vector2(int(way[0][0]),int(way[0][1])+1))
		check(field.walkable(door) and not field.path(world.player.global_position,door).is_empty(),"office %d: the door %s can be walked to from the arrival"%[pair[0],way[2]])
		world.portal_cooldown=0.0
		controller.step_source_portal()
		check(here()!=int(way[1]),"office %d: the arrival itself is no door"%pair[0])
		var side: float=1.0 if way[2]=="in" else -1.0
		for x: int in [3,2,1,0]:
			world.player.global_position=field.coordinates.to_world(Vector2(int(way[0][0])-side*x,int(way[0][1])+1))
			world.portal_cooldown=0.0
			controller.step_source_portal()
			if here()==int(way[1]): break
		await process_frame
		check(here()==int(way[1]),"office %d: a walk through the door leads %s: Land %d %s"%[pair[0],way[2],here(),str(controller.last_walk_in_portal.get("reason","")).left(160)])
	evidence.append(["심판장",pair[0],here()])

func box(cells: Array) -> Array: return [cells[0],cells[1],int(cells[0])+int(cells[2])-1,int(cells[1])+int(cells[3])-1]

## 지배의 탑 입구 -> 정상 (user decision 2026-12-24 "지배는 열어"): the lobby's
## portal takes a second 500,000 of its own, and nothing when it refuses.
func summit() -> void:
	var listed: Dictionary={}
	for npc: Dictionary in TOWN.INPUTS.project_regions(47233).get(47233,[]):
		if int(npc.get("source523_earth_object_class_id",-1))==4243: listed=npc
	if not check(not listed.is_empty() and TOWN.is_placed_portal(listed),"the lobby's portal"): return
	var at: Array=listed.source_position
	world.level=95
	if not await go(47233,[int(at[0])-3,int(at[1])-3,int(at[0])+3,int(at[1])+3]): return
	for refusal: Array in [[95,499999,TOWN.adena_shortage_text()],[84,500007,"이 포털은 85레벨부터 이용할 수 있습니다."]]:
		world.level=refusal[0];world.gold=refusal[1];world.portal_cooldown=0.0
		await world._open_town_npc_function(TOWN.record(world,str(listed.id)))
		check(here()==47233 and world.gold==int(refusal[1]) and world.hud.message_label.text==refusal[2],"정상: refused and unpaid: "+world.hud.message_label.text)
	world.level=95;world.portal_cooldown=0.0
	await world._open_town_npc_function(TOWN.record(world,str(listed.id)))
	var said: String=str(review()._body_label.original_options.text) if review()!=null and review().get("_body_label")!=null else ""
	check(here()==47233 and world.gold==500007 and said.contains("500,000") and said.contains("지배의 탑 정상") and not said.contains("이벤트"),"정상: the price is asked first: "+said)
	if review()!=null: review()._accept()
	for frame: int in 900:
		if here()==47223: break
		await process_frame
	await process_frame
	check(here()==47223 and world.gold==7,"지배의 탑 정상 for 500,000: Land %d, %d left: %s"%[here(),world.gold,world.hud.message_label.text])
	var shown: Array=[]
	for label: Node in world.hud.find_children("*","Label",true,false):
		if str(label.text).contains("이벤트"): shown.append(label.text)
	for node: Node in world.hud.find_children("*","",true,false):
		if node.has_meta("source_text") and str(node.get_meta("source_text").original_options.get("text","")).contains("이벤트"): shown.append(str(node.get_meta("source_text").original_options.text))
	check(shown.is_empty(),"no [이벤트] on the screen: %s"%[shown])
	evidence.append(["정상",world.hud.message_label.text])
	world.portal_cooldown=0.0
	var back: Dictionary=await world.return_current523_source_to_aden_loading({},world.DUNGEON523_ENTRY_WAIVE.duplicate())
	check(back.get("ok",false) and here()==4,"and back to the village: %s"%back.get("reason",""))

func by_altar(altar: Array) -> void:
	var listed: Dictionary=spot(altar[1],altar[0],altar[2],0)
	if not check(not listed.is_empty(),"NPC %d of Land %d goes to Land %d"%[altar[1],altar[0],altar[2]]): return
	var at: Array=listed.source_position
	world.level=95
	if not await go(altar[0],[int(at[0])-3,int(at[1])-3,int(at[0])+3,int(at[1])+3]): return
	var npc: Dictionary=TOWN.record(world,str(listed.id))
	if not check(not npc.is_empty(),"%s stands there"%listed.name): return
	world.portal_cooldown=0.0
	world.level=ALTAR_LEVEL-1
	await world._open_town_npc_function(npc)
	check(here()==int(altar[0]) and review()==null and world.hud.message_label.text=="캐릭터 레벨이 낮아 입장할 수 없습니다.","%s: level %d is refused: %s"%[listed.name,ALTAR_LEVEL-1,world.hud.message_label.text])
	world.level=ALTAR_LEVEL
	world.portal_cooldown=0.0
	await world._open_town_npc_function(npc)
	if review()!=null: review()._accept()
	for frame: int in 900:
		if here()==int(altar[2]): break
		await process_frame
	await process_frame
	var controller: RefCounted=world._aden_play_controller()
	if not check(here()==int(altar[2]),"%s: level %d enters Land %d: %s"%[listed.name,ALTAR_LEVEL,altar[2],world.hud.message_label.text]): return
	var bosses: Array=world.field_map.data.monster_spawn.filter(func(region: Dictionary) -> bool:return region.mode=="boss")
	var ids: Array=bosses.map(func(region: Dictionary) -> int:return int(str(region.source_m_key).split(":")[2]))
	ids.sort()
	check(not ids.is_empty() and (altar[3].is_empty() or ids==altar[3]),"Land %d places its bosses: %s"%[altar[2],ids])
	for region: Dictionary in bosses:
		var box: Rect2i=region.source_rect
		var near: Dictionary=world.field_map.nearest_clear_point(world.field_map.coordinates.to_world(Vector2(box.get_center())))
		if not check(near.ok and not world.field_map.path(world.player.global_position,near.position).is_empty(),"boss %s can be walked to from the arrival"%region.boss_id): continue
		var alive: bool=false
		world.player.global_position=near.position
		for frame: int in 900:
			await process_frame
			alive=world.field_population.slots.any(func(slot: Dictionary) -> bool:return slot.region.id==region.id and is_instance_valid(slot.monster) and not slot.monster.dead)
			if alive: break
		check(alive,"boss %s stands in Land %d"%[region.boss_id,altar[2]])
	var cell: Array=world.orim_current_land().cell
	var held: String=controller.entry_refusal(altar[2],[cell[0],cell[1],cell[0],cell[1]],controller.RESUME_WAIVE)
	check(held.is_empty(),"a saved spot in Land %d reopens: %s"%[altar[2],held])
	world.portal_cooldown=0.0
	var left: Dictionary=world.return_current523_source_to_aden()
	await process_frame
	evidence.append([listed.name,altar[0],altar[2],ids,here()])
	check(left.get("ok",false) and here()==4,"the player leaves Land %d for the village: %s"%[altar[2],left.get("reason","")])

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
	if int(stair[2]) in [43902,47752,47513]:
		world.level=10
		var low: Dictionary=controller.use_walk_in_portal(int(portal.ID))
		check(not low.ok and here()==int(stair[0]) and ARRIVAL.arrival_refusal(str(low.reason)).contains("레벨"),"Land %d still asks its level: %s"%[stair[2],str(low.reason).left(200)])
		world.level=95
	var walked: Dictionary=controller.use_walk_in_portal(int(portal.ID))
	await process_frame
	evidence.append(["portal %d"%int(portal.ID),stair[0],here(),str(walked.get("reason","")).left(200)])
	if int(stair[2])==47513:
		# User decision 2026-12-31: these bosses keep the Monday and Thursday of the
		# 월드 던전 (dungeon_boss_rules523) instead of their Sunday hour.
		var bosses: Array=world.field_map.data.monster_spawn.filter(func(region: Dictionary) -> bool:return region.mode=="boss")
		check(bosses.size()>=3 and SPAWNS.boss_hours(bosses,SUNDAY_NOON).is_empty() and bosses.all(func(region: Dictionary) -> bool:return region.has("respawn_moments") and not region.has("source_open_windows")),"its bosses stand at any hour")
		# The original hours of a boss that keeps them.
		var kept: Array=[{"mode":"boss","source_open_windows":[[1,960,60]]}]
		check(SPAWNS.boss_hours(kept,SUNDAY_NOON)=="이곳의 보스는 일요일 16:00~17:00에 나타납니다." and SPAWNS.boss_hours(kept,SUNDAY_NOON+4*3600).is_empty(),"weekly hours in words: "+SPAWNS.boss_hours(kept,SUNDAY_NOON))
	check(walked.ok and here()==int(stair[2]),"the way from Land %d to %d is open: %s"%[stair[0],stair[2],str(walked.get("reason","")).left(200)])
