extends SceneTree
## User report 2026-12-23: "흑장로는 일반 몬스터고". The original places 흑장로
## (NpcClass 358 "rn dark elder", no UIBossNpcClass row) in 용의 계곡 as an
## ordinary monster; the boss there is 대 흑장로 (370). An old name list made
## every 흑장로 a boss: boss mark and boss drops on an ordinary spawn.
## Fixture part (always): the rule. Main part (original pack): every kind of the
## Aden field, and one 흑장로 and one 대 흑장로 really spawned.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const LOOT=preload("res://scripts/loot_drop.gd")
const SPAWNS=preload("res://scripts/maps/current523_source_spawns.gd")
const ROSTER=preload("res://scripts/monsters/base508_source_roster.gd")
const ELDER: int=358
const GREAT_ELDER: int=370
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("DARK_ELDER_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	check(not LOOT.is_boss_record({"name":"흑장로","source_m_npc_id":ELDER}),"the original 흑장로 is no boss by its name")
	check(LOOT.is_boss_record({"name":"흑장로"}),"a record of the game's own list keeps its rule")
	check(LOOT.is_boss_record({"name":"흑장로","source_m_npc_id":ELDER,"is_boss":true}),"an explicit flag still decides")
	check(not LOOT.is_boss_record({"name":"오크","source_m_npc_id":1}),"other original monsters stay ordinary")
	var installed: bool=PROFILE.pack_configured()
	if installed: await play()
	print("DARK_ELDER_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"흑장로 and 대 흑장로 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"): return
	await QA.wait_for_aden_source(self,world)
	world.level=99
	for _i: int in 20: await process_frame
	var kinds: Dictionary={}
	var wrong: Array=[]
	for slot: Dictionary in world.field_population.slots:
		var key: String=str(slot.region.get("source_m_key",""))
		if not key.contains(":npc:"): continue
		var npc: int=int(key.split(":")[2])
		if npc==ELDER: evidence["elder_slots"]=int(evidence.get("elder_slots",0))+1
		if kinds.has(npc): continue
		kinds[npc]=slot
		var record: Dictionary=ROSTER.for_spawn_lookup(key,str(world.field_map.data.map_id)).record
		if not record.is_empty() and LOOT.is_boss_record(record) and not SPAWNS.ui_boss(npc): wrong.append([npc,record.get("name")])
	evidence["kinds"]=kinds.size()
	check(kinds.size()>=200 and wrong.is_empty(),"no ordinary kind of the field is a boss by its name (%d kinds): %s"%[kinds.size(),wrong])
	if check(kinds.has(ELDER) and kinds.has(GREAT_ELDER),"용의 계곡 has 흑장로 and 대 흑장로"):
		check(str(kinds[ELDER].region.mode)=="normal" and str(kinds[GREAT_ELDER].region.mode)=="boss","흑장로 spawns as an ordinary monster, 대 흑장로 as a boss")
		var elder: TwilightMonster=await bring(kinds[ELDER])
		if check(is_instance_valid(elder),"흑장로 appears"):
			check(not elder.shows_boss_marker() and not elder.is_boss and not elder.rolls_boss_drops(),"흑장로 has no boss mark and ordinary drops")
			check(elder.monster_level==65,"흑장로 keeps its original level 65: %d"%elder.monster_level)
		var great: TwilightMonster=await bring(kinds[GREAT_ELDER])
		if check(is_instance_valid(great),"대 흑장로 appears"):
			check(great.shows_boss_marker() and great.rolls_boss_drops(),"대 흑장로 keeps the boss mark and boss drops")
	world.queue_free()
	await process_frame

func bring(slot: Dictionary) -> TwilightMonster:
	var population: Node=world.field_population
	var field: Object=world.field_map
	var landing: Dictionary=field.nearest_clear_point(field.coordinates.to_world(Vector2((slot.region.source_rect as Rect2i).get_center())),32,func(p: Vector2) -> bool:return not field.is_safe(p))
	if not landing.get("ok",false) or not await world.prepare_map_point(landing.position): return null
	world.player.global_position=landing.position
	world.player.camera.reset_smoothing()
	world.refresh_map_after_jump()
	for _i: int in 20: await process_frame
	if str(slot.region.mode)=="boss": population.boss_director.state_for(str(field.data.map_id),slot.region).ready_at=0.0
	var until: int=Time.get_ticks_msec()+20000
	while not is_instance_valid(slot.monster) and not slot.has("patch523_spawn_hold") and Time.get_ticks_msec()<until:
		slot.remaining=0.0
		population._spawn_slot(slot)
		await process_frame
	return slot.monster
