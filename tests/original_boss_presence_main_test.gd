extends SceneTree
## User report 2026-12-23: "오만 층별 보스는 없나? 월드던전 마스터 던전 보스들
## 확인 해봐". A boss whose original spawn view names a server set that includes
## the offline world had its region built and then no slot, so it never
## appeared. Table part: every such boss of every Land has a roster now. Main
## part: the ten floors of 오만의 탑, 신념의 탑 2층, 에스카로스, 화염던전 2층,
## 상아탑 7·8층, 나그바스의 예배당, 지배의 탑 정상 and 아덴 on the original pack; each boss is spawned and marked.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const SPAWNS=preload("res://scripts/maps/current523_source_spawns.gd")
const ROSTER=preload("res://scripts/monsters/base508_source_roster.gd")
const POPULATION=preload("res://scripts/maps/source_population.gd")
const LOOT=preload("res://scripts/loot_drop.gd")
## Land -> the bosses the original places there for this server.
const EXPECTED: Dictionary={
	22792:[17152],22802:[17162],22812:[17172],22822:[18221],22832:[18311],22842:[18371],22852:[28751],22862:[40114],22872:[50164],22882:[53703],
	48274:[74764],48482:[76782,76792,76802,76812,76822,76992],47223:[64613],47964:[71774,71784,71794,71804,71814],46411:[60963],283:[18582],284:[60643]}
const ADEN: Array[int]=[714,50562]
## Ordinary monsters that a boss territory's label used to turn into bosses.
const ORDINARY: Dictionary={283:18603,284:18613}
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

class FlatField extends OriginalPlayableField:
	var open: Array=[]
	func walkable(p: Vector2) -> bool:return Vector2i(p) in open
	func is_safe(_p: Vector2) -> bool:return false
class StagedField extends RefCounted:
	var data: Dictionary={}
	var source_bounds: Rect2i=Rect2i()
	var source_asset: String=""
class Flat extends OriginalMapCoordinates:
	func to_source(p: Vector2) -> Vector2:return p
	func to_world(p: Vector2,_center: bool=true) -> Vector2:return p

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_BOSS_PRESENCE_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	blocked_place()
	check(not SPAWNS.spawn_boss({"ID":-7,"Name":"rn it pasazu"},{"Name":"[필드보스][상아탑] 감시자데몬 7층"}),"a boss territory's label makes no boss of an ordinary kind")
	check(SPAWNS.spawn_boss({"ID":-7,"Name":"[필드보스][아덴] x"},{}),"the kind's own label does")
	var installed: bool=PROFILE.pack_configured()
	if installed:
		tables()
		await play()
	else: check(not "--original-bosses" in OS.get_cmdline_user_args(),"the original pack is required")
	print("ORIGINAL_BOSS_PRESENCE_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},installed,"original bosses on actual Main")))
	quit(0 if failures.is_empty() else 1)

## A boss cell without open ground: she stands beside it; other kinds do not.
func blocked_place() -> void:
	var field:=FlatField.new()
	field.coordinates=Flat.new()
	field.open=[Vector2i(92,100),Vector2i(80,100)]
	var place: Callable=func(box: Rect2i,reach: float=INF) -> Vector2:return POPULATION.beside_blocked_boss(field,{"mode":"boss","source_rect":box},Vector2(95,100),reach)
	var cell:=Rect2i(100,100,1,1)
	check(place.call(cell)==Vector2(92,100),"a closed boss cell uses the nearest open cell")
	check(not place.call(cell,1.0).is_finite(),"only within the spawn distance")
	check(not place.call(Rect2i(100,100,30,30)).is_finite(),"a wide boss area is left as it is")
	field.open=[Vector2i(100,100),Vector2i(99,100)]
	check(place.call(cell)==Vector2(100,100),"an open boss cell is used itself")

func tables() -> void:
	var links: Dictionary={}
	for link: Dictionary in DEF.rows("NpcSpawnPackTerritory"):
		var pack: int=int(link.NpcSpawnPackID)
		if not links.has(pack):links[pack]=[]
		links[pack].append(link)
	var lost: Array=[]
	var found: int=0
	var foreign: int=0
	for view: Dictionary in DEF.rows("NpcSpawnPackNpcClassView"):
		var set_id: int=int(view.get("ServerLimitSetID",0))
		var npc: int=int(view.NpcClassID)
		if set_id==0 or int(view.get("IsSpawn",0))!=1 or not SPAWNS.ui_boss(npc) or not links.has(int(view.NpcSpawnPackID)):continue
		var row: Dictionary=DEF.row("NpcClass",npc)
		if row.is_empty() or row.TestNPC!=false or int(view.get("NpcLevel",0))<1:continue
		var here: bool=DEF.related("ServerLimit","ServerLimitSetID",set_id).any(func(limit: Dictionary) -> bool:return str(limit.ServiceRegionCode)=="KR" and int(limit.WorldNo)==1)
		for link: Dictionary in links[int(view.NpcSpawnPackID)]:
			var looked: Dictionary=ROSTER.for_spawn_lookup(SPAWNS.context_key(npc,int(view.ID),int(link.ID)),"m523_land_x")
			if here:
				found+=1
				if looked.record.is_empty():lost.append([npc,link.ID,looked.reason])
			elif not looked.record.is_empty() or looked.reason!="server_limit_set_context_required":lost.append(["foreign",npc,looked.reason])
			else:foreign+=1
	# The laboratories of 알비노 분지: three 암흑룡 and the three bosses that wait for
	# them, one of each; no control device, bonus boss or other world's copy.
	for land: int in SPAWNS.ALBINO_LAB.DRAGONS:
		var ground:=StagedField.new()
		ground.data={"source_land_id":land}
		var catalog: RefCounted=SPAWNS.LINKS.shared_land(str(SPAWNS.POLICY.settings().root),land,str(DEF.row("Land",land).AssetPath),str(SPAWNS.POLICY.settings().sha))
		if not check(catalog!=null,"Land %d: its spawn tables open"%land):continue
		var summary: Dictionary=SPAWNS.apply(ground,catalog)
		var kinds: Array=ground.data.monster_spawn.map(func(region: Dictionary) -> Array:return [int(str(region.source_m_key).split(":")[2]),region.max_count,region.lab_stage,region.source_npc_level])
		kinds.sort()
		var wanted: Array=SPAWNS.ALBINO_LAB.DRAGONS[land].map(func(npc: int) -> Array:return [npc,1,1,88])+SPAWNS.ALBINO_LAB.FINALS[land].map(func(npc: int) -> Array:return [npc,1,2,90])
		check(kinds==wanted,"Land %d: its two stages only: %s, %s"%[land,kinds,summary.skipped])
	evidence.table={"here":found,"foreign":foreign}
	check(found>=30 and foreign>0 and lost.is_empty(),"every boss of this server has its roster, no other server's has: %s %s"%[evidence.table,lost])

func boss_rows() -> Dictionary:
	var rows: Dictionary={}
	for slot: Dictionary in world.field_population.slots:
		if str(slot.region.get("mode","normal"))!="boss":continue
		var npc: int=int(str(slot.region.source_m_key).split(":")[2])
		if not rows.has(npc):rows[npc]=slot
	return rows

func appears(slot: Dictionary) -> String:
	var population: Node=world.field_population
	var field: Object=world.field_map
	var box: Rect2i=slot.region.source_rect
	var landing: Dictionary=field.nearest_clear_point(field.coordinates.to_world(Vector2(box.get_center())),32,func(p: Vector2) -> bool:return not field.is_safe(p))
	if not landing.get("ok",false) or not await world.prepare_map_point(landing.position):return "no ground near its area"
	world.player.global_position=landing.position
	world.refresh_map_after_jump()
	for _i: int in 30:await process_frame
	population.set_process(false)
	# One life for all places of a boss (제사장 나그바스 has five rooms).
	for other: Dictionary in population.slots:
		if other.region.get("boss_id")!=slot.region.get("boss_id") or not is_instance_valid(other.monster):continue
		other.monster.dead=true
		other.monster.free()
		other.monster=null
		other.remaining=INF
	slot.monster=null
	population.boss_director.states.clear()
	population.boss_director.state_for(str(field.data.map_id),slot.region).ready_at=0.0
	slot.erase("patch523_spawn_hold")
	# The first read of a large body (53571: 46 MB) can take over 20 s here.
	var until: int=Time.get_ticks_msec()+120000
	while not is_instance_valid(slot.monster) and not slot.has("patch523_spawn_hold") and Time.get_ticks_msec()<until:
		slot.remaining=0.0
		population._spawn_slot(slot)
		await process_frame
	population.set_process(true)
	if not is_instance_valid(slot.monster):return "hold=%s port=%s search_failed=%s"%[slot.get("patch523_spawn_hold",""),population.SOURCE_M_PORT.problem,slot.get("search_failed",false)]
	var boss: TwilightMonster=slot.monster
	if not boss.shows_boss_marker() or boss.max_hp<1 or not field.walkable(boss.global_position):return "no mark, HP or ground"
	if not is_instance_valid(boss.source_m_view):return "no original body"
	if boss.loot_source_identity.get("current_source_admitted")!=true:return "no original drops"
	evidence["%s"%boss.source_m_npc_id]=[boss.monster_name,boss.monster_level,boss.max_hp,Vector2i(field.coordinates.to_source(boss.global_position))]
	return ""

## Every kind placed on this Land: only a slot of a boss may have boss drops and
## a boss mark. A shown name alone never makes one (흑장로, 2026-12-23).
func by_name(where: String) -> int:
	var kinds: Dictionary={}
	var wrong: Array=[]
	for slot: Dictionary in world.field_population.slots:
		var key: String=str(slot.region.get("source_m_key",""))
		if not key.contains(":npc:"):continue
		var npc: int=int(key.split(":")[2])
		if kinds.has(npc):continue
		kinds[npc]=true
		var record: Dictionary=ROSTER.for_spawn_lookup(key,str(world.field_map.data.map_id)).record
		if record.is_empty():continue
		if LOOT.is_boss_record(record) and str(slot.region.get("mode","normal"))!="boss":wrong.append([npc,record.get("name")])
	check(wrong.is_empty(),"%s: no ordinary kind is a boss by its name: %s"%[where,wrong])
	return kinds.size()

func first_key(npc: int) -> String:
	for view: Dictionary in DEF.related("NpcSpawnPackNpcClassView","NpcClassID",npc):
		for link: Dictionary in DEF.related("NpcSpawnPackTerritory","NpcSpawnPackID",int(view.NpcSpawnPackID)):
			var key: String=SPAWNS.context_key(npc,int(view.ID),int(link.ID))
			if not ROSTER.record(key).is_empty():return key
	return ""

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.level=99
	world.set_process(false)
	var aden: Dictionary=boss_rows()
	for npc: int in ADEN:
		if not check(aden.has(npc),"아덴: boss %d has a slot"%npc):continue
		var problem: String=await appears(aden[npc])
		check(problem.is_empty(),"아덴: boss %d appears: %s"%[npc,problem])
	# 흑장로 (358) of 용의 계곡 is an ordinary monster of the original; its name
	# alone made it a boss (user report 2026-12-23 "흑장로는 일반 몬스터고").
	var elder: Dictionary={}
	for slot: Dictionary in world.field_population.slots:
		if str(slot.region.source_m_key).contains(":npc:358:"):elder=slot;break
	if check(not elder.is_empty() and str(elder.region.get("mode","normal"))=="normal","아덴: 흑장로 has an ordinary slot"):
		check(await appears(elder)=="no mark, HP or ground" and is_instance_valid(elder.monster),"아덴: 흑장로 appears without a boss mark")
		if is_instance_valid(elder.monster):check(not elder.monster.is_boss and elder.monster.max_hp==553,"아덴: 흑장로 is no boss: HP %d"%elder.monster.max_hp)
	for npc: int in [358,1882]:check(not LOOT.is_boss_record(ROSTER.record(first_key(npc))),"%d is no boss by its name"%npc)
	check(LOOT.is_boss_record(ROSTER.record(first_key(369))),"드레이크 369 of the boss list stays one")
	evidence["aden_kinds"]=by_name("아덴")
	check(int(evidence.aden_kinds)>=200,"아덴: its kinds were read: %d"%evidence.aden_kinds)
	for land: int in EXPECTED:
		var entered: Dictionary={"ok":false,"reason":"no place"}
		for territory: Dictionary in DEF.related("Territories","LandID",land):
			if DEF.related("NpcSpawnPackTerritory","TerritoriesID",int(territory.ID)).is_empty():continue
			if (int(territory.EndX)-int(territory.StartX)+1)*(int(territory.EndY)-int(territory.StartY)+1)>60000:continue
			entered=await world.content523_enter_land_loading(land,[int(territory.StartX),int(territory.StartY),int(territory.EndX),int(territory.EndY)],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE+["PccheckLog"],{"gold":world.gold})
			if entered.get("ok",false):break
		if not check(entered.get("ok",false) and int(world.orim_current_land().get("land_id",-1))==land,"Land %d entered: %s"%[land,entered.get("reason","")]):continue
		for _i: int in 20:await process_frame
		var bosses: Dictionary=boss_rows()
		by_name("Land %d"%land)
		var ids: Array=bosses.keys()
		ids.sort()
		check(ids==EXPECTED[land],"Land %d has the original bosses %s: %s"%[land,EXPECTED[land],ids])
		if ORDINARY.has(land):
			var plain: Array=world.field_population.slots.filter(func(slot: Dictionary) -> bool:return str(slot.region.source_m_key).contains(":npc:%d:"%ORDINARY[land]))
			check(not plain.is_empty() and plain.all(func(slot: Dictionary) -> bool:return str(slot.region.mode)=="normal"),"Land %d: %d is an ordinary monster"%[land,ORDINARY[land]])
		for npc: int in EXPECTED[land]:
			if not bosses.has(npc):continue
			var problem: String=await appears(bosses[npc])
			check(problem.is_empty(),"Land %d: boss %d appears: %s"%[land,npc,problem])
	world.queue_free()
	await process_frame
