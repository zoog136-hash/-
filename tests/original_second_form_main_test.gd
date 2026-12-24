extends "res://tests/original_boss_presence_main_test.gd"
## Monsters the original changes into another when they are beaten
## (NpcAttribute type 25): 야히, 발록, 이계의 발록, 타이탄 골렘, 에이션트 가디언,
## the hidden 감시자 리퍼 of an 오만의 탑 floor and the hidden bosses of its top
## (머미 로드 63132 / 63332 with the reviewed body 19651).
## Actual Main on the original pack: the first form is beaten, the second
## stands up in its place, is kept by the save, and only its death ends the life.
const FORMS=preload("res://scripts/monsters/npc_second_form523.gd")
const DIRECTOR=preload("res://scripts/monsters/boss_director.gd")
## [Land, first form, later forms ..., boss]
const LIVES: Array=[[47794,[70534,70544],true],[47824,[70554,70564],true],[47111,[64071,64101],true],[47722,[70112,70122],true],[44544,[53571,53064],true],[48482,[76992,77002],true],
	[22792,[17032,17092],false],[22901,[63082,63192,63282],false],[22901,[63132,63242,63332],false],[47742,[69882,70302],false]]

func run() -> void:
	saved_form()
	var installed: bool=PROFILE.pack_configured()
	if installed:
		links()
		await play()
	else: check(not "--second-forms" in OS.get_cmdline_user_args(),"the original pack is required")
	print("ORIGINAL_SECOND_FORM_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},installed,"changing monsters on actual Main")))
	quit(0 if failures.is_empty() else 1)

func saved_form() -> void:
	check(FORMS.form_key("lineagem_base508:npc:7:spawn:8:territory:9",12)=="lineagem_base508:npc:12:spawn:8:territory:9" and FORMS.npc_of("lineagem_base508:npc:7:spawn:8:territory:9")==7 and FORMS.form_key("x",1)=="","the later form keeps the spawn and place of the first")
	var region: Dictionary={"id":"r","boss_id":"b","respawn_time":60}
	var director:=DIRECTOR.new()
	var body:=TwilightMonster.new()
	director.changed("m",region,12,body)
	var again:=DIRECTOR.new()
	again.import_state(JSON.parse_string(JSON.stringify(director.export_state())))
	check(again.form_of("m",region)==12 and again.can_spawn("m",region),"a saved second form is still that form")
	again.died("m",region)
	check(again.form_of("m",region)==0 and not again.can_spawn("m",region) and not again.states["m:b"].has("form"),"its death ends the life and starts the timer")
	var old:=DIRECTOR.new()
	old.import_state({"version":2,"bosses":{"m:b":{"phase":"alive","hp":5,"position":[],"home":[]}}})
	check(old.form_of("m",region)==0 and not old.states["m:b"].has("form"),"an older save has no form")
	body.free()

func links() -> void:
	for life: Array in LIVES:
		var forms: Array=life[1]
		for index: int in range(1,forms.size()):check(FORMS.next_form(forms[index-1])==forms[index] and FORMS.follows(forms[0],forms[index]),"%d changes into %d"%[forms[index-1],forms[index]])
		check(FORMS.next_form(forms[-1])==0,"%d is the last form"%forms[-1])
	for npc: int in [40604,77091,72002,88651,90]:check(FORMS.next_form(npc)==0,"%d: staged content or no change"%npc)

func until_alive(slot: Dictionary,npc: int) -> String:
	var until: int=Time.get_ticks_msec()+120000
	while Time.get_ticks_msec()<until:
		if is_instance_valid(slot.monster) and not slot.monster.dead and slot.monster.source_m_npc_id==npc:return ""
		if slot.has("patch523_spawn_hold"):return "hold=%s port=%s"%[slot.patch523_spawn_hold,world.field_population.SOURCE_M_PORT.problem]
		world.hp=world._effective_max_hp()
		await process_frame
	return "not seen, slot has %s"%[slot.monster.source_m_npc_id if is_instance_valid(slot.monster) else slot.get("form","nothing")]

func beat(monster: TwilightMonster) -> void:
	monster.hp=1
	monster.take_damage(1000000)

func one_life(land: int,forms: Array,boss: bool) -> void:
	var population: Node=world.field_population
	var slot: Dictionary={}
	for row: Dictionary in population.slots:
		if FORMS.npc_of(str(row.region.get("source_m_key","")))==forms[0]:slot=row;break
	if not check(not slot.is_empty(),"Land %d: %d has a slot"%[land,forms[0]]):return
	var problem: String=await appears(slot)
	if boss or problem!="no mark, HP or ground":
		if not check(problem.is_empty(),"Land %d: %d appears: %s"%[land,forms[0],problem]):return
	var map_id: String=str(world.field_map.data.map_id)
	for index: int in range(1,forms.size()):
		var before: TwilightMonster=slot.monster
		var place: Vector2=before.global_position
		var level: int=before.monster_level
		beat(before)
		problem=await until_alive(slot,forms[index])
		if not check(problem.is_empty(),"Land %d: %d changes into %d: %s"%[land,forms[index-1],forms[index],problem]):return
		var after: TwilightMonster=slot.monster
		check(after.global_position.distance_to(place)<400.0 and after.monster_level==level and after.max_hp>1 and after.hp>0,"%d stands where %d fell, same level: %s"%[forms[index],forms[index-1],[after.global_position.distance_to(place),after.monster_level,level,after.hp]])
		check(is_instance_valid(after.source_m_view) and after.loot_source_identity.get("current_source_admitted")==true,"%d has its original body and drops"%forms[index])
		check(not boss or after.shows_boss_marker() and population.boss_director.form_of(map_id,slot.region)==forms[index],"%d is the same boss life"%forms[index])
		evidence["%d"%forms[index]]=[after.monster_name,after.monster_level,after.max_hp,after.exp_reward,after.drop_items.size()]
	# Another room of the same boss asks while the last form lives.
	var twin: Dictionary={"region":slot.region,"slot_id":-9}
	if boss:check(population._slot_kinds(twin)[0]==FORMS.form_key(str(slot.region.source_m_key),forms[-1]),"another room knows the living form")
	beat(slot.monster)
	for _i: int in 10:await process_frame
	if boss:check(population._slot_kinds(twin)==slot.region.monster_types,"and forgets it with that life")
	var timed: bool=boss or slot.region.has("hidden_monster")
	check(not slot.has("form") and (not timed or not population.boss_director.can_spawn(map_id,slot.region)),"the last form's death ends the life")
	if timed and not boss:
		slot.remaining=0.0
		population._spawn_slot(slot)
		check(not is_instance_valid(slot.monster) and float(slot.remaining)>0.0 and float(population.boss_director.state_for(map_id,slot.region).ready_at)-Time.get_unix_time_from_system()>3000.0,"a hidden monster stays away for its hour, on every visit")

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.level=99
	world.set_process(false)
	for life: Array in LIVES:
		var land: int=life[0]
		var entered: Dictionary=await enter(land,life[1][0])
		if check(entered.get("ok",false) and int(world.orim_current_land().get("land_id",-1))==land,"Land %d entered: %s"%[land,entered.get("reason","")]):
			for _i: int in 20:await process_frame
			await one_life(land,life[1],life[2])
	world.queue_free()
	await process_frame

## In at a place of the Land near the first form's own.
func enter(land: int,npc: int) -> Dictionary:
	var entered: Dictionary={"ok":false,"reason":"no place"}
	var own: Array=[]
	for view: Dictionary in DEF.related("NpcSpawnPackNpcClassView","NpcClassID",npc):
		for link: Dictionary in DEF.related("NpcSpawnPackTerritory","NpcSpawnPackID",int(view.NpcSpawnPackID)):own.append(int(link.TerritoriesID))
	var places: Array=DEF.related("Territories","LandID",land).filter(func(t: Dictionary) -> bool:return (int(t.EndX)-int(t.StartX)+1)*(int(t.EndY)-int(t.StartY)+1)<60000)
	places.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:return int(a.ID) in own and not int(b.ID) in own)
	for territory: Dictionary in places.slice(0,12):
		entered=await world.content523_enter_land_loading(land,[int(territory.StartX),int(territory.StartY),int(territory.EndX),int(territory.EndY)],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE+["OkPVPRevengeTeleport"],{"gold":world.gold})
		if entered.get("ok",false):break
	return entered
