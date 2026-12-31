extends SceneTree
## CannotUseSiegeZone (SpellBonus 933) on actual Main: every skill a player can
## learn is asked on the ground of 켄트, 기란 and 아덴 성 while the siege runs, on
## the cell beside it and without a siege. A refused press says the original's
## own words (1591) and costs nothing; AUTO passes it by in silence; a skill
## that is already on can be switched off. Needs the original pack.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const RULES=preload("res://scripts/siege523/castle_rules.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
## Sunday 2026-12-27 20:00 KST, a Sunday of 켄트 성.
const SUNDAY: int=1798369200
const WORDS: String="공성지역에선 사용할 수 없는 스펠입니다."
const REFUSED: Array=["팬텀 블레이드","임페리얼 배리어","엘리멘탈 가디언","피닉스","블랙 핸드","앱솔루트 배리어","서먼 가디언","쉐도우 대시","쉐도우 스턴","대시","다크 핸드","다크 디멘션","세인트 크로스","세인트 체이서","차지","데스 핸드","데스 파인더","데스 브레이커","플래시","카므플라주","트리니티"]
var world: Node
var users: RefCounted
var service: RefCounted
var records: Array[Dictionary]=[]
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("SIEGE_SPELL_BAN_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	if PRESENCE.absent(self,"SIEGE_SPELL_BAN_RESULT","the original siege grounds and spell rows on actual Main"):return
	await play()
	print("SIEGE_SPELL_BAN_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
	quit(0 if failures.is_empty() else 1)

func frames(count: int) -> void:
	for _i: int in count:await process_frame

func clock(at: int) -> void:
	users.state.now_override=at
	for war: RefCounted in users.wars:
		war._second=-1
		war.tick(0.0)

func said(press: Callable) -> String:
	world.hud.message_label.text=""
	press.call()
	return str(world.hud.message_label.text)

## The names of the skills a press is refused for with the siege's words here.
func refused() -> Array:
	return records.filter(func(record: Dictionary) -> bool:return said(func() -> void:service.ready(record,true)).contains(WORDS)).map(func(record: Dictionary) -> String:return str(record.name))

func same(names: Array) -> bool:
	return names.size()==REFUSED.size() and REFUSED.all(func(name: String) -> bool:return names.has(name))

## No refresh_map_after_jump: it would move the player off a blocked edge cell.
func at_cell(cell: Vector2i) -> void:
	world.player.global_position=world.field_map.coordinates.to_world(Vector2(cell))

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"신성검사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.set_process(false)
	world.player.set_physics_process(false)
	users=world.ai_users
	service=world.original_skills
	world.level=90
	world.gold=1000000
	for id: String in service.catalog.source523.bindings.skills:
		if service.catalog.by_id.has(id):records.append(service.catalog.by_id[id])
	check(records.size()>400,"the skills of every class: %d"%records.size())
	check(world.clan523.create(world,"시험혈맹").ok,"a clan")
	tables()
	for castle: int in [RULES.KENT,RULES.GIRAN,RULES.ADEN]:await siege(users.castle_war(castle))
	world.queue_free()
	await process_frame

func tables() -> void:
	var named: Array=records.filter(func(record: Dictionary) -> bool:return RULES.refuses_spell(spell(record))).map(func(record: Dictionary) -> String:return str(record.name))
	check(same(named),"the original rows name these skills: %s"%[named])
	check(not RULES.refuses_spell(73102),"골든 플레이트's row says 0")
	var transforms: Dictionary=service.catalog.source523.source_transforms(service.catalog.records)
	var open: Array=[]
	for record: Dictionary in records:
		if RULES.refuses_spell(spell(record)):
			for tier: Dictionary in transforms.get(spell(record),[]):if not RULES.refuses_spell(int(tier.to)):open.append([record.name,tier.to])
	evidence["upgrades_without_the_row"]=open
	check(RULES.text.callv(RULES.NO_SIEGE_SPELL)==WORDS,"the original words")

func spell(record: Dictionary) -> int:return int(service.catalog.source523.bindings.skills[record.id].spell_id)

func siege(war: RefCounted) -> void:
	var own: Dictionary=war.rules()
	var title: String=own.name
	var start: int=RULES.next_start(SUNDAY,3000,war.castle)
	var ground: Dictionary=SOURCE.row("Territories",int(SOURCE.related("SiegeZoneData","CastleClassID",war.castle).filter(func(row: Dictionary) -> bool:return int(row.SiegeZoneDataTypeID)==3)[0].TerritoryID))
	clock(start-60)
	war.state.declared=start
	war.state.seen=start-RULES.period(war.castle)
	clock(start)
	if not check(war.running(),"%s: the siege runs"%title):return
	if war.castle==RULES.KENT:check(not users.on_siege_ground() and refused().is_empty(),"%s: away from the castle nothing changes"%title)
	var moved: Dictionary=await war.travel("center")
	world.set_process(false)
	world.player.set_physics_process(false)
	await frames(5)
	if not check(moved.ok,"%s: on the ground: %s"%[title,moved.reason]):return
	# The four edges of the original rectangle, and one cell beyond each.
	var low:=Vector2i(int(ground.StartX),int(ground.StartY))
	var high:=Vector2i(int(ground.EndX),int(ground.EndY))
	var middle: Vector2i=(low+high)/2
	for pair: Array in [[Vector2i(low.x,middle.y),Vector2i.LEFT],[Vector2i(high.x,middle.y),Vector2i.RIGHT],[Vector2i(middle.x,low.y),Vector2i.UP],[Vector2i(middle.x,high.y),Vector2i.DOWN]]:
		at_cell(pair[0])
		check(users.on_siege_ground(),"%s: %s is the siege ground"%[title,pair[0]])
		at_cell(pair[0]+pair[1])
		check(not users.on_siege_ground(),"%s: %s is not"%[title,pair[0]+pair[1]])
	check(refused().is_empty(),"%s: beside it every skill is as before"%title)
	at_cell(middle)
	var names: Array=refused()
	check(same(names),"%s: refused on it: %s"%[title,names])
	if war.castle==RULES.KENT:press(middle,low+Vector2i.LEFT)
	var began: int=Time.get_ticks_usec()
	for _i: int in 1000:service._siege_refuses(str(records[_i%records.size()].id))
	evidence["%s_usec_a_question"%war.key]=(Time.get_ticks_usec()-began)/1000.0
	war._finish("시간 종료")
	check(not users.on_siege_ground() and refused().is_empty(),"%s: once it is over the same ground is open"%title)
	began=Time.get_ticks_usec()
	for _i: int in 1000:service._siege_refuses(str(records[_i%records.size()].id))
	evidence["%s_usec_without_siege"%war.key]=(Time.get_ticks_usec()-began)/1000.0
	if war.plan.own_ground:await leave(war)

## 세인트 체이서 and the switch 세인트 크로스, learned and paid for.
func press(inside: Vector2i,outside: Vector2i) -> void:
	var c: RefCounted=service.catalog
	var chaser: Dictionary=records.filter(func(record: Dictionary) -> bool:return record.name=="세인트 체이서")[0]
	var cross: Dictionary=records.filter(func(record: Dictionary) -> bool:return record.name=="세인트 크로스")[0]
	for record: Dictionary in [chaser,cross]:
		c.learned[record.id]=1
		for item: String in c.resolve(record).get("items",{}):world.inventory[item]=1000
	c.revision+=1
	for rec: Variant in world.item_db:
		if c.enabled(chaser) and c.enabled(cross):break
		if rec is Dictionary and str(rec.get("slot",""))=="weapon" and not str(rec.get("name","")).is_empty():
			world.equipped_items["weapon"]={"name":str(rec.name),"type":str(rec.get("type","")),"slot":"weapon"}
			world._invalidate_equipment_static()
	world.pending_attack.clear();world.skill_cooldowns.clear();world.skill_global_cooldown=0
	world.mp=world._effective_max_mp()
	at_cell(outside)
	check(service.ready(chaser),"세인트 체이서 is ready beside the ground: "+said(func() -> void:service.ready(chaser,true)))
	if not service.original_procs.is_on(str(cross.id)):world._cast_job_skill(str(cross.name),true)
	check(service.original_procs.is_on(str(cross.id)),"세인트 크로스 is switched on there: "+str(world.hud.message_label.text))
	world.skill_cooldowns.clear();world.skill_global_cooldown=0
	at_cell(inside)
	var bag: Dictionary=world.inventory.duplicate(true)
	var mp: int=world.mp
	check(said(func() -> void:world._cast_job_skill(str(chaser.name),true)).contains(WORDS),"a press says it: "+str(world.hud.message_label.text))
	check(world.mp==mp and world.inventory==bag and world.skill_cooldowns.is_empty() and world.skill_global_cooldown<=0 and world.pending_attack.is_empty() and not service.spell_move.busy(),"and costs neither MP, material nor its reuse: %s"%[world.skill_cooldowns])
	check(said(func() -> void:service.auto_wants(chaser)).is_empty() and not service.auto_wants(chaser),"AUTO passes it by in silence")
	world._cast_job_skill(str(cross.name),true)
	check(not service.original_procs.is_on(str(cross.id)),"a switch that is on goes off")
	world.skill_cooldowns.clear();world.skill_global_cooldown=0
	check(said(func() -> void:world._cast_job_skill(str(cross.name),true)).contains(WORDS) and not service.original_procs.is_on(str(cross.id)),"but not on again: "+str(world.hud.message_label.text))
	# A stage by its own rows, though the first press is free: a pull and a dash.
	for row: Array in [["브레스 스턴",66753],["썬더 그랩",64911],["썬더 그랩",124072],["썬더 그랩",123032],["사이드 그랩",62704]]:
		var opener: Dictionary=records.filter(func(record: Dictionary) -> bool:return record.name==row[0])[0]
		service.stages.clear()
		check(not said(func() -> void:service.ready(opener,true)).contains(WORDS),"%s itself is not forbidden"%row[0])
		service._open_stage(c.resolve(opener),row[1],[],true)
		if check(int(service.stage_skill(opener).get("stage_spell523",0))==row[1],"%s opens %d"%row):check(said(func() -> void:service.ready(opener,true)).contains(WORDS),"%s: its %d is refused"%row)
		at_cell(outside)
		check(not said(func() -> void:service.ready(opener,true)).contains(WORDS),"%s: %d not beside the ground"%row)
		at_cell(inside)
	service.stages.clear()
	at_cell(outside)
	check(service.ready(chaser),"세인트 체이서 is ready again outside")
	at_cell(inside)

## The own ground of 기란 성 and 아덴 성 closes after its siege: the way home first.
func leave(war: RefCounted) -> void:
	for _i: int in 1800:
		if int(world.field_map.data.get("source_land_id",-1))!=war.land() and not world.player.movement_locked:break
		war._leave_ground()
		await process_frame
	world.set_process(false)
	await frames(10)
