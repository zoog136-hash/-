extends SceneTree
## Closing the game in the middle of a fight with a boss a 보스 소환석 of 지배의
## 탑 정상 brought (tests/domination_stones523_main_test.gd): a real save, Main
## freed and opened again with the same character. The boss goes on with its HP,
## the stone is not there a second time, outside its hours the fight waits for
## the next ones, and the day after the kill survives a restart too. The bar
## over the field names the boss the player chose, not the nearest one.
## Without the original pack: skipped.
const ACCOUNT=preload("res://scripts/characters/account_store.gd")
const CLASSES=preload("res://scripts/characters/class_catalog.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const FORMS=preload("res://scripts/monsters/npc_second_form523.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const SUMMIT: int=47223
const STONE: int=65153
const OTHER: int=65163
var world: Node
var store: RefCounted
var character: String=""
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func _initialize() -> void: run.call_deferred()

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("DOMINATION_STONE_RESTART_FAIL ",label)
	return ok

func run() -> void:
	var ran: bool=PRESENCE.definitions()
	if ran: await play()
	else: check(not "--stone-restart" in OS.get_cmdline_user_args(),"the original pack is required")
	ACCOUNT.session.clear()
	print("DOMINATION_STONE_RESTART_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},ran,"a stone's boss over a restart on actual Main")))
	quit(0 if failures.is_empty() else 1)

func frames(count: int) -> void:
	for _i: int in count:await process_frame

func enter() -> bool:
	if not check(store.open().get("ok",false) and store.select_character(character).get("ok",false),"character selected"):return false
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	world.set_process(false)
	world.player.set_physics_process(false)
	world.save_timer=-1000000.0
	await QA.wait_for_aden_source(self,world)
	await frames(4)
	if world.field_population!=null:world.field_population.set_process(false)
	return check(world.current523_aden_source_active(),"the original map opens")

func here() -> int:return int(world.field_map.data.get("source_land_id",-1))

func restart(label: String) -> bool:
	if not check(world._save_game(true)==OK,label+": saved"):return false
	world._finish_background_save(true)
	world.queue_free();await frames(6)
	return await enter() and check(here()==SUMMIT,"%s: opens at the summit, Land %d"%[label,here()])

func slot_of(npc: int,any_hour: bool=true) -> Dictionary:
	for slot: Dictionary in world.field_population.slots:
		if FORMS.npc_of(str(slot.region.get("source_m_key","")))==npc:
			# The stones' own hours are checked in domination_stones523.
			if any_hour:slot.region.erase("source_open_windows")
			return slot
	return {}

func stand_by(slot: Dictionary) -> void:
	var near: Dictionary=world.field_map.nearest_clear_point(world.field_map.coordinates.to_world(Vector2((slot.region.source_rect as Rect2i).position)),12)
	if await world.prepare_map_point(near.position):world.player.global_position=near.position
	world.refresh_map_after_jump()
	await frames(3)

func appears(slot: Dictionary,limit: int=120000) -> TwilightMonster:
	var until: int=Time.get_ticks_msec()+limit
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

func state(slot: Dictionary) -> Dictionary:
	return world.field_population.boss_director.state_for(str(world.field_map.data.map_id),slot.region)

func play() -> void:
	root.size=Vector2i(1280,720)
	if not check(not FileAccess.file_exists(ACCOUNT.DEFAULT_PATH),"isolated user directory"):return
	var classes: RefCounted=CLASSES.new()
	store=ACCOUNT.new()
	if not check(classes.configure() and store.open().get("ok",false),"account opens"):return
	var made: Dictionary=store.create_character("소환석기사",1,1,classes)
	if not check(made.get("ok",false),"character created"):return
	character=str(made.id)
	if not await enter():return
	world.level=95
	world.exp_need=world.EXP_PROGRESSION.table_requirement(95)
	var box: Dictionary=DEF.row("Territories",169583)
	var entered: Dictionary=await world.content523_enter_land_loading(SUMMIT,[int(box.StartX),int(box.StartY),int(box.EndX),int(box.EndY)],world.MAP523_ARRIVAL_WAIVE+world.DUNGEON523_ENTRY_WAIVE+["PccheckLog"],{"gold":world.gold})
	if not check(entered.get("ok",false) and here()==SUMMIT,"지배의 탑 정상: %s"%entered.get("reason","")):return
	world.field_population.set_process(false)
	var form: int=int(FORMS.STONE_FORMS[STONE])
	var slot: Dictionary=slot_of(STONE)
	await stand_by(slot)
	var stone: TwilightMonster=await appears(slot)
	if not check(stone!=null and stone.source_m_npc_id==STONE,"the stone stands"):return
	await beat(slot)
	var boss: TwilightMonster=await appears(slot)
	if not check(boss!=null and boss.source_m_npc_id==form,"and brings its boss"):return
	boss.hp=int(boss.max_hp*0.4)
	var left: int=boss.hp
	# The bar: a nearer boss does not take it from the chosen one.
	var other: Dictionary=slot_of(OTHER)
	await stand_by(other)
	await appears(other);await beat(other)
	var second: TwilightMonster=await appears(other)
	if check(second!=null and second.shows_boss_marker(),"a second boss"):
		var bar: CanvasLayer=world.field_population.boss_hud
		world.player.global_position=second.global_position+Vector2(40,0)
		world._select_monster(boss);world.selected_monster=boss
		bar._process(0.0)
		check(bar.panel.visible and bar.title.text.begins_with(boss.monster_name) and int(bar.bar.value)==boss.hp,"the bar names the chosen boss: "+bar.title.text)
		world._select_monster(second);world.selected_monster=second
		bar._process(0.0)
		check(bar.title.text.begins_with(second.monster_name),"and follows the choice: "+bar.title.text)
		await beat(other)
	world.selected_monster=null
	await stand_by(slot)
	if not await restart("in the fight"):return
	slot=slot_of(STONE,false)
	check(str(state(slot).phase)=="alive" and int(state(slot).get("form",0))==form,"the save keeps the boss: %s"%state(slot))
	# Outside the hours nobody comes, and nothing is lost.
	var hours: Array=slot.region.get("source_open_windows",[])
	if is_instance_valid(slot.monster):world.field_population.put_away(slot.monster)
	slot.has_spawned=false # as in a session that has not shown it yet
	var tomorrow: int=int(Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system())+9*3600+2*86400).weekday)+1
	slot.region["source_open_windows"]=[[tomorrow,0,1]]
	check(not hours.is_empty() and await appears(slot,1500)==null and str(state(slot).phase)=="alive","outside the hours the fight waits: %s"%state(slot))
	slot=slot_of(STONE)
	await stand_by(slot)
	boss=await appears(slot)
	if not check(boss!=null and boss.source_m_npc_id==form,"the boss is back, not a second stone: %s"%(boss.source_m_npc_id if boss!=null else 0)):return
	evidence.boss=[boss.monster_name,left,boss.hp]
	check(absi(boss.hp-left)<=int(boss.max_hp*0.02),"with the HP it had: %d -> %d"%[left,boss.hp])
	check(boss.shows_boss_marker() and boss.monster_level==95,"as the same boss")
	check(str(state(slot_of(OTHER)).phase)=="cooldown","the other stone stays used up")
	await beat(slot)
	var ready: float=float(state(slot).ready_at)
	check(str(state(slot).phase)=="cooldown" and ready-Time.get_unix_time_from_system()>86000.0,"beaten: a day until the next stone")
	if not await restart("after the kill"):return
	slot=slot_of(STONE)
	check(str(state(slot).phase)=="cooldown" and absf(float(state(slot).ready_at)-ready)<2.0,"the day goes on over the restart, it does not begin again: %s"%state(slot))
	await stand_by(slot)
	check(await appears(slot,1500)==null,"no stone before it is over")
	state(slot).ready_at=Time.get_unix_time_from_system()-1.0
	stone=await appears(slot)
	check(stone!=null and stone.source_m_npc_id==STONE,"then the stone stands again, not the boss: %s"%(stone.source_m_npc_id if stone!=null else 0))
	world.queue_free();await frames(4)
