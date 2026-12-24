extends SceneTree
## The ten 보스 소환석 of 지배의 탑 정상 on actual Main (user decision
## 2026-12-24): there in their original hours only, one each; a broken stone
## stands up as the boss of the same name, with its original body, level 95,
## boss mark and drops; the stone returns after the boss timer.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const SPAWNS=preload("res://scripts/maps/current523_source_spawns.gd")
const FORMS=preload("res://scripts/monsters/npc_second_form523.gd")
const SUMMIT: int=47223
## Monday 2026-12-28 13:00 and 11:00 KST.
const OPEN: int=1798430400
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("DOMINATION_STONES_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	check(FORMS.STONE_FORMS.size()==10 and Time.get_datetime_dict_from_unix_time(OPEN+9*3600).weekday==1 and Time.get_datetime_dict_from_unix_time(OPEN+9*3600).hour==13,"ten stones; the fixture is a Monday 13:00 KST")
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else: check(not "--domination-stones" in OS.get_cmdline_user_args(),"the original pack is required")
	print("DOMINATION_STONES_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"지배의 보스 소환석 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func frames(count: int) -> void:
	for _i: int in count:await process_frame

func appears(slot: Dictionary) -> TwilightMonster:
	var until: int=Time.get_ticks_msec()+120000
	while not is_instance_valid(slot.monster) and Time.get_ticks_msec()<until:
		slot.remaining=0.0
		world.field_population._spawn_slot(slot)
		await process_frame
	return slot.monster if is_instance_valid(slot.monster) else null

func beat(slot: Dictionary) -> void:
	var monster: TwilightMonster=slot.monster
	monster.take_damage(monster.max_hp*4,false,"melee")
	for _i: int in 1200:
		if slot.monster!=monster:break
		await process_frame

func words(name: String) -> String: return name.get_slice("] ",name.get_slice_count("] ")-1).replace("보스 소환석","").replace(" ","")

func play() -> void:
	for stone: int in FORMS.STONE_FORMS:
		var from: Dictionary=DEF.row("NpcClass",stone)
		var to: Dictionary=DEF.row("NpcClass",int(FORMS.STONE_FORMS[stone]))
		check(words(str(from.Name))==words(str(to.Name)) and SPAWNS.ui_boss(int(to.ID)),"%s -> %s"%[from.Name,to.Name])
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.set_process(false)
	world.player.set_physics_process(false)
	world.level=99
	var box: Dictionary=DEF.row("Territories",169583)
	var entered: Dictionary=await world.content523_enter_land_loading(SUMMIT,[int(box.StartX),int(box.StartY),int(box.EndX),int(box.EndY)],world.MAP523_ARRIVAL_WAIVE+world.DUNGEON523_ENTRY_WAIVE+["PccheckLog"],{"gold":world.gold})
	if not check(entered.get("ok",false),"지배의 탑 정상: %s"%entered.get("reason","")):return
	await frames(20)
	world.field_population.set_process(false)
	var stones: Dictionary={}
	for slot: Dictionary in world.field_population.slots:
		var npc: int=FORMS.npc_of(str(slot.region.get("source_m_key","")))
		if FORMS.STONE_FORMS.has(npc):
			check(not stones.has(npc),"one of %d"%npc)
			stones[npc]=slot
	if not check(stones.size()==10,"ten stones stand at the summit: %s"%[stones.keys()]):return
	for npc: int in stones:
		var slot: Dictionary=stones[npc]
		var region: Dictionary=slot.region
		check(SPAWNS.seconds_until_open(region.source_open_windows,OPEN)==0 and SPAWNS.seconds_until_open(region.source_open_windows,OPEN-7200)==3600 and region.respawn_time>=86400.0,"%d: weekdays from 12:00, back in a day: %s %s"%[npc,region.source_open_windows,region.respawn_time])
		# The hours are the table's; the fight is tried at any hour.
		region.erase("source_open_windows")
		var at: Vector2=world.field_map.coordinates.to_world(Vector2((region.source_rect as Rect2i).position))
		var near: Dictionary=world.field_map.nearest_clear_point(at,12)
		if not check(near.get("ok",false) and await world.prepare_map_point(near.position),"%d: ground by the stone"%npc):continue
		world.player.global_position=near.position
		world.refresh_map_after_jump()
		await frames(2)
		var stone: TwilightMonster=await appears(slot)
		if not check(stone!=null and stone.source_m_npc_id==npc and is_instance_valid(stone.source_m_view) and not stone.shows_boss_marker(),"%d: the stone: %s"%[npc,slot.get("patch523_spawn_hold","")]):continue
		await beat(slot)
		var boss: TwilightMonster=await appears(slot)
		if not check(boss!=null and boss.source_m_npc_id==int(FORMS.STONE_FORMS[npc]),"%d: its boss: %s"%[npc,slot.get("patch523_spawn_hold","")]):continue
		evidence[str(boss.source_m_npc_id)]=[boss.monster_name,boss.monster_level,boss.max_hp]
		check(boss.monster_level==95 and boss.shows_boss_marker() and is_instance_valid(boss.source_m_view) and boss.loot_source_identity.get("current_source_admitted")==true,"%s: level %d, mark, body and drops"%[boss.monster_name,boss.monster_level])
		await beat(slot)
		var state: Dictionary=world.field_population.boss_director.state_for(str(world.field_map.data.map_id),region)
		check(str(state.phase)=="cooldown" and float(state.ready_at)-Time.get_unix_time_from_system()>86000.0,"%s: a day until the next stone"%boss_name(npc))
	world.queue_free()
	await frames(2)

func boss_name(npc: int) -> String: return str(DEF.row("NpcClass",int(FORMS.STONE_FORMS[npc])).Name)
