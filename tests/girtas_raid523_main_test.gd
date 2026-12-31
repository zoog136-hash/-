extends SceneTree
## 기르타스 레이드 on actual Main and the original ground (user decision
## 2026-12-24): paid once and never for a refusal, the four 군왕, the portal
## that opens with the last of them, 기르타스 who stands up again as 진 기르타스,
## and no fee for a raid whose bosses are all beaten. Blows are the test's; the
## places, bodies, drops, prices and timers are the game's own.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const RAID=preload("res://scripts/dungeons/girtas_raid523.gd")
const DUNGEON=preload("res://scripts/dungeons/competition_dungeon523.gd")
const TOWN=preload("res://scripts/npc/source523_town_npcs.gd")
const REQUIRED=preload("res://scripts/monsters/required_buff523.gd")
const FORMS=preload("res://scripts/monsters/npc_second_form523.gd")
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("GIRTAS_RAID_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	check(RAID.entry_refusal(null).is_empty() and RAID.kings_left(null)>=0,"without a world nothing is refused")
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else: check(not "--girtas-raid" in OS.get_cmdline_user_args(),"the original pack is required")
	print("GIRTAS_RAID_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"기르타스 레이드 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func here() -> int: return int(world.field_map.data.get("source_land_id",-1))

func frames(count: int) -> void:
	for _i: int in count:await process_frame

func bosses() -> Dictionary:
	var rows: Dictionary={}
	for slot: Dictionary in world.field_population.slots:
		if str(slot.region.get("mode",""))=="boss":rows[FORMS.npc_of(str(slot.region.source_m_key))]=slot
	return rows

## The boss of `slot` as the population brings it, near the player.
func appears(slot: Dictionary) -> TwilightMonster:
	var population: Node=world.field_population
	var until: int=Time.get_ticks_msec()+120000
	while not is_instance_valid(slot.monster) and Time.get_ticks_msec()<until:
		slot.remaining=0.0
		population._spawn_slot(slot)
		await process_frame
	return slot.monster if is_instance_valid(slot.monster) else null

## Beaten: the slot is released as after a real fight.
func beat(slot: Dictionary) -> void:
	var monster: TwilightMonster=slot.monster
	monster.take_damage(monster.max_hp*4,false,"melee")
	for _i: int in 1200:
		if slot.monster!=monster:break
		await process_frame

func portal() -> Dictionary:
	for npc: Dictionary in TOWN.INPUTS.project_regions(RAID.CASTLE).get(RAID.CASTLE,[]):
		if int(npc.get("source523_earth_object_class_id",-1))==RAID.PORTAL:return npc
	return {}

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	check(REQUIRED.needed(RAID.GIRTAS)==0 and REQUIRED.needed(RAID.TRUE_GIRTAS)==0 and REQUIRED.needed(53064)==55261,"기르타스 asks for no buff this game never gives; 에이션트 가디언 keeps his")
	world.set_process(false)
	world.player.set_physics_process(false)
	world.level=84
	world.gold=5000000
	check(not world.competition523_quote(RAID.DUNGEON).ok,"level 84 is refused: %s"%world.competition523_quote(RAID.DUNGEON).reason)
	world.level=95
	world.gold=1999999
	check(not world.competition523_quote(RAID.DUNGEON).ok and world.gold==1999999,"1,999,999 is refused")
	world.gold=5000000
	var quote: Dictionary=world.competition523_quote(RAID.DUNGEON)
	if not check(quote.ok,"the raid is offered: %s"%quote.get("reason","")):return
	var entered: Dictionary=await world.competition523_enter_loading(RAID.DUNGEON,quote.ticket)
	if not check(entered.ok and here()==RAID.CASTLE and world.gold==3000000,"다크엘프의 성지 for 2,000,000: %s, %d left"%[entered.reason,world.gold]):return
	evidence.entry=entered.reason
	await frames(20)
	check(not world.ai_users.hunting_field(),"no AI user hunts the paid raid")
	# A camp's own teleporter to the battle ground.
	var guide: Dictionary={}
	for npc: Dictionary in TOWN.INPUTS.project_regions(RAID.CASTLE).get(RAID.CASTLE,[]):
		if int(npc.get("source523_earth_object_class_id",-1))==4842 and int(npc.source_position[0])==32620:guide=npc
	if check(not guide.is_empty() and TOWN.has_own_destination(guide),"the 에바 camp's 접전지역 텔레포터"):
		var beside: Dictionary=world.field_map.nearest_clear_point(world.field_map.coordinates.to_world(Vector2(32620,32791)),8)
		if await world.prepare_map_point(beside.position):world.player.global_position=beside.position
		world.refresh_map_after_jump()
		await frames(3)
		world.portal_cooldown=0.0
		await world._open_town_npc_function(TOWN.record(world,str(guide.id)))
		var asked: Control=world.hud.get_node_or_null("Root/TwilightConfirmation")
		if check(asked!=null,"it asks: %s"%world.hud.message_label.text):asked._accept()
		for _i: int in 1800:
			if world.gold==2900000:break
			await process_frame
		await frames(5)
		var cell: Array=world.orim_current_land().cell
		check(world.gold==2900000 and cell[0]>=32693 and cell[0]<=32710 and cell[1]>=32803 and cell[1]<=32837,"to the 접전지역 for 100,000: %s, %d left"%[cell,world.gold])
	var kings: Dictionary=bosses()
	var ids: Array=kings.keys();ids.sort()
	check(ids==RAID._kings() and ids.size()>=3,"the 군왕 who have a body: %s"%[ids])
	var center: Vector2=world.field_map.coordinates.to_world(Vector2(32740,32860))
	var near: Dictionary=world.field_map.nearest_clear_point(center,12)
	world.field_map.path_search_limit_override=400000
	check(near.ok and not world.field_map.path(world.player.global_position,near.position).is_empty(),"the 군왕 can be walked to from the camp")
	world.field_map.path_search_limit_override=-1
	var gate: Dictionary=portal()
	if not check(not gate.is_empty(),"the portal to 이계의 제단"):return
	if await world.prepare_map_point(near.position):world.player.global_position=near.position
	world.refresh_map_after_jump()
	world.field_population.set_process(false)
	await frames(5)
	for npc: int in ids:
		world.portal_cooldown=0.0
		await world._open_town_npc_function(TOWN.record(world,str(gate.id)))
		check(here()==RAID.CASTLE and world.hud.message_label.text.begins_with("군왕을 모두"),"shut before %d falls: %s"%[npc,world.hud.message_label.text])
		var king: TwilightMonster=await appears(kings[npc])
		if not check(king!=null and king.shows_boss_marker() and is_instance_valid(king.source_m_view) and king.loot_source_identity.get("current_source_admitted")==true,"%d stands there with body, mark and drops"%npc):return
		evidence[str(npc)]=[king.monster_name,king.monster_level,king.max_hp]
		await beat(kings[npc])
	check(RAID.kings_left(world)==0 and "\n".join(world.hud.log_history).contains("이계의 제단으로 향하는 포탈이 생성되었습니다"),"the last one opens the portal")
	check(RAID.entry_refusal(world).is_empty(),"and is worth a new entry")
	# 이계의 제단.
	var gold: int=world.gold
	world.portal_cooldown=0.0
	await world._open_town_npc_function(TOWN.record(world,str(gate.id)))
	for _i: int in 1800:
		if here()==RAID.LAIR:break
		await process_frame
	if not check(here()==RAID.LAIR and world.gold==gold,"이계의 제단, free: Land %d: %s"%[here(),world.hud.message_label.text]):return
	await frames(20)
	var lair: Dictionary=bosses()
	check(lair.keys()==[RAID.GIRTAS],"기르타스 alone, 진 기르타스 not beside him: %s"%[lair.keys()])
	var landing: Dictionary=world.field_map.nearest_clear_point(world.field_map.coordinates.to_world(Vector2(32860,32861)),12)
	if await world.prepare_map_point(landing.position):world.player.global_position=landing.position
	world.refresh_map_after_jump()
	world.field_population.set_process(false)
	var slot: Dictionary=lair[RAID.GIRTAS]
	var girtas: TwilightMonster=await appears(slot)
	if not check(girtas!=null and girtas.source_m_npc_id==RAID.GIRTAS and girtas.shows_boss_marker(),"기르타스 appears"):return
	evidence.girtas=[girtas.monster_name,girtas.monster_level,girtas.max_hp]
	await beat(slot)
	check(RAID._away(world,RAID.LAIR,RAID.GIRTAS)==0,"his life goes on")
	var risen: TwilightMonster=await appears(slot)
	if not check(risen!=null and risen.source_m_npc_id==RAID.TRUE_GIRTAS and risen.shows_boss_marker() and is_instance_valid(risen.source_m_view),"as 진 기르타스: %s"%[risen.source_m_npc_id if risen!=null else 0]):return
	evidence.true_girtas=[risen.monster_name,risen.monster_level,risen.max_hp]
	await beat(slot)
	check(RAID._away(world,RAID.LAIR,RAID.GIRTAS)>86000,"gone for a day: %d"%RAID._away(world,RAID.LAIR,RAID.GIRTAS))
	var controller: RefCounted=world._aden_play_controller()
	var cell: Array=world.orim_current_land().cell
	check(controller.entry_refusal(RAID.LAIR,[cell[0],cell[1],cell[0],cell[1]],controller.RESUME_WAIVE).is_empty(),"a spot saved in the lair reopens")
	check(controller.entry_refusal(RAID.CASTLE,[32600,32770,32602,32772],controller.RESUME_WAIVE).is_empty(),"and one in the castle: "+controller.entry_refusal(RAID.CASTLE,[32600,32770,32602,32772],controller.RESUME_WAIVE))
	world.portal_cooldown=0.0
	var back: Dictionary=await world.dungeon523_return_to_village_loading()
	check(back.get("ok",false) and here()==4,"back to the village: %s"%back.get("reason",""))
	gold=world.gold
	var empty: Dictionary=world.competition523_quote(RAID.DUNGEON)
	check(not empty.ok and str(empty.reason).contains("뒤 다시 나타납니다") and world.gold==gold,"nobody pays for an empty raid: %s"%empty.get("reason",""))
	evidence.empty=empty.get("reason","")
	world.queue_free()
	await frames(2)
