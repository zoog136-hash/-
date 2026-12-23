extends SceneTree
## User decision 2026-12-23: "신념의탑으로 입장 시키지 말라니까 오만과 신념의탑
## 마을로 최초입장 / 그리고 포탈을 통해 오만1층, 신념1층으로 이동 하게 그외층은
## 주문서로". Every way the game has into a tower Land, one by one on the
## original tables and actual Main: nothing leads from outside straight onto a
## floor, the village's portals lead to the two 1층 and nowhere else, and the
## floors' items work in the village or inside only.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const COMPETITION=preload("res://scripts/dungeons/competition_dungeon523.gd")
const DUNGEONS=preload("res://scripts/ui/original_ui/source_main_dungeon_window.gd")
const MAP=preload("res://scripts/maps/current523_map_teleport.gd")
const TOWN=preload("res://scripts/npc/source523_town_npcs.gd")
const EFFECTS=preload("res://scripts/loot/source523_item_effects.gd")
const DROPS=preload("res://scripts/loot/patch523_monster_drops.gd")
const LOADER=preload("res://scripts/boot/dungeon_loading.gd")
const VILLAGE: int=46952
const FIRST: Array[int]=[22792,47914]
const FLOORS: Array[int]=[22792,22802,22812,22822,22832,22842,22852,22862,22872,22882,22901,47914,48274,48774,49324]
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("TOWER_VILLAGE_FIRST_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var installed: bool=PROFILE.pack_configured()
	if installed:
		tables()
		await play()
	else: check(not "--tower-village" in OS.get_cmdline_user_args(),"the original pack is required")
	print("TOWER_VILLAGE_FIRST_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},installed,"every way into the towers on actual Main")))
	quit(0 if failures.is_empty() else 1)

func land_of(territory: int) -> int: return int(DEF.row("Territories",territory).get("LandID",-1)) if territory>0 else -1

func tables() -> void:
	var listed: Array=COMPETITION.entries(COMPETITION.WORLD)+COMPETITION.entries(COMPETITION.MASTER)+COMPETITION.entries(COMPETITION.GLOBAL_MASTER)
	var towers: Array=listed.filter(func(row: Dictionary) -> bool:return int(row.arrival.get("land_id",-1)) in FLOORS+[VILLAGE])
	check(towers.size()==1 and int(towers[0].id)==182 and int(towers[0].arrival.land_id)==VILLAGE,"던전 목록: one tower card, to the village: %s"%[towers.map(func(row: Dictionary) -> Array:return [row.id,row.name,row.arrival.get("land_id")])])
	var places: Array=MAP.destinations().filter(func(place: Dictionary) -> bool:return int(place.land_id) in FLOORS)
	check(places.is_empty(),"월드맵 / 순간이동 / 즐겨찾기: no tower floor: %s"%[places.map(func(place: Dictionary) -> String:return place.name)])
	check(DEF.rows("AutoScheduleLandTeleport").all(func(row: Dictionary) -> bool:return not land_of(int(row.TerritoryID)) in FLOORS),"스케줄 사냥터: the original list has no tower floor")
	var quests: Array=DEF.rows("QuestView").filter(func(row: Dictionary) -> bool:return land_of(int(row.TeleportTerritoriesID)) in FLOORS)
	check(quests.is_empty(),"퀘스트 이동: no original quest points onto a floor: %s"%[quests.map(func(row: Dictionary) -> int:return int(row.ID))])
	check(DEF.rows("Portal").all(func(row: Dictionary) -> bool:return not land_of(int(row.TargetTerritoryID)) in FLOORS),"걷는 포탈: none leads onto a floor")
	# Placed NPCs and portals with a destination of their own.
	var ways: Array=[]
	for spawn: Dictionary in DEF.rows("EarthObjectSpawn"):
		var id: int=int(spawn.EarthObjectClassID)
		var from: int=land_of(int(spawn.TerritoriesID))
		for unit: Dictionary in DEF.related("EarthObjectUnit","EarthObjectClassID",id):
			if int(unit.UnitID)!=32: continue
			var to: int=int(TOWN.LAND_TRAVEL.teleport(DEF,int(unit.Value)).get("land_id",-1))
			if to in FLOORS and to!=from: ways.append([from,to,int(spawn.ID)])
	for from_village: Dictionary in TOWN.INPUTS.project_regions(VILLAGE).get(VILLAGE,[]):
		if not "teleport" in from_village.get("source523_actions",[]): continue
		for unit: Dictionary in DEF.related("EarthObjectUnit","EarthObjectClassID",int(from_village.source523_earth_object_class_id)):
			if int(unit.UnitID)==32: ways.append([VILLAGE,int(TOWN.LAND_TRAVEL.teleport(DEF,int(unit.Value)).get("land_id",-1)),str(from_village.name)])
	evidence["npc_ways"]=ways
	check(ways.all(func(way: Array) -> bool:return not way[1] in FLOORS or (way[0]==VILLAGE and way[1] in FIRST)),"NPC / 포탈: only the village leads in, only to the two 1층: %s"%[ways])
	for floor_land: int in FIRST: check(ways.any(func(way: Array) -> bool:return way[0]==VILLAGE and way[1]==floor_land),"the village has its portal to Land %d"%floor_land)

func here() -> int: return int(world.orim_current_land().get("land_id",-1))

func settle() -> void:
	for frame: int in 3900:
		await process_frame
		if not LOADER.busy(world): break
	for frame: int in 4: await process_frame

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	world.save_timer=-100000
	if check(QA.enter_game(world),"enter Main"):
		await QA.wait_for_aden_source(self,world)
		world.player.set_auto_enabled(false);world.player.set_physics_process(false)
		world.level=95;world.gold=2000000
		if check(world.current523_aden_source_active() and here()==4,"on the mainland"):
			items(false)
			# An old reference to the 신념의 탑 card (an open window) is the village trip.
			var quote: Dictionary=world.competition523_quote(304)
			check(quote.get("ok",false) and int(quote.row.id)==182 and int(quote.row.arrival.land_id)==VILLAGE,"#304 offers the village: %s"%[quote.get("reason","")])
			var gold: int=world.gold
			var entered: Dictionary=await world.competition523_enter_loading(304,quote.ticket)
			await settle()
			check(entered.get("ok",false) and here()==VILLAGE and world.gold==gold-100000,"#304 brings to the village for 100,000: Land %d, %d paid, %s"%[here(),gold-world.gold,entered.get("reason","")])
			items(true)
			for floor_land: int in FIRST: await portal(floor_land)
	world.queue_free();await process_frame

## Every non-test item whose original destination is a floor.
func items(allowed: bool) -> void:
	var categories: Dictionary={}
	for category: Dictionary in DEF.rows("ItemCategory"):
		if str(category.get("Name","")) in ["ScrollTeleport","ScrollTeleportDungeon","TeleportAmulet"]: categories[int(category.ID)]=true
	var seen: Dictionary={};var wrong: Array=[]
	world.portal_cooldown=0.0
	for row: Dictionary in DEF.rows_matching("ItemClass","CategoryID",categories):
		if row.get("TestItem")!=false: continue
		var record: Dictionary=DROPS.variant_item(DROPS.definition_id(str(int(row.ID))).get("native_record",{}),1)
		var contract: Dictionary=EFFECTS.location_teleport(record)
		if contract.is_empty() or not int(contract.land_id) in FLOORS: continue
		seen[int(contract.land_id)]=int(seen.get(int(contract.land_id),0))+1
		var ready: Dictionary=EFFECTS.prepare(world,record,"teleport_location")
		if bool(ready.get("ok",false))!=allowed: wrong.append([int(row.ID),int(contract.land_id),str(ready.get("reason",""))])
	evidence["items_%s"%("village" if allowed else "outside")]=seen
	check(seen.size()==FLOORS.size(),"items for all %d floors: %s"%[FLOORS.size(),seen])
	check(wrong.is_empty(),("in the village every floor item works: %s" if allowed else "outside no floor item works: %s")%[wrong.slice(0,6)])

func portal(floor_land: int) -> void:
	if here()!=VILLAGE:
		var back: Dictionary=world.content523_enter_land(VILLAGE,[32787,32715,32787,32715],world.MAP523_ARRIVAL_WAIVE+world.DUNGEON523_ENTRY_WAIVE)
		if not check(back.get("ok",false),"back to the village: %s"%back.get("reason","")): return
		await process_frame
	for npc: Dictionary in world.field_map.data.get("npc_spawn",[]):
		if not TOWN.is_placed_portal(npc): continue
		var quote_land: int=-1
		for unit: Dictionary in DEF.related("EarthObjectUnit","EarthObjectClassID",int(npc.source523_earth_object_class_id)):
			if int(unit.UnitID)==32: quote_land=int(TOWN.LAND_TRAVEL.teleport(DEF,int(unit.Value)).get("land_id",-1))
		if quote_land!=floor_land: continue
		world.player.global_position=Vector2(npc.position[0],npc.position[1]);world.portal_cooldown=0.0
		await world._open_town_npc_function(npc)
		await settle()
		check(here()==floor_land,"%s -> Land %d (at %d: %s)"%[npc.name,floor_land,here(),world.hud.message_label.text])
		return
	check(false,"the village places a portal to Land %d"%floor_land)
