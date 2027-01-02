extends SceneTree
## The rules of data/monsters/dungeon_boss_rules.json (user decision 2026-12-31)
## on actual Main and the original pack: half the HP for the bosses of 오만의 탑
## and 신념의 탑, four times the drop chance and four drop rolls with each item once
## (user decision 2027-01-01: no copies of one item) in 월드 던전, whose
## bosses return on Monday and Thursday at 05:00 Korea time, and twelve times in
## 마스터 던전, whose bosses return once a week.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const RULES=preload("res://scripts/monsters/dungeon_boss_rules523.gd")
const DIRECTOR=preload("res://scripts/monsters/boss_director.gd")
const SPAWNS=preload("res://scripts/maps/current523_source_spawns.gd")
const FORMS=preload("res://scripts/monsters/npc_second_form523.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const LOOT=preload("res://scripts/loot_drop.gd")
const DROPS=preload("res://scripts/loot/patch523_monster_drops.gd")
const LOOT_MANAGER=preload("res://scripts/loot/ground_loot_manager.gd")
const DAY: int=86400
const GEARED: Array[int]=[17152,53703,63282,71684,91164,65994,64613,70544,70574,70564,77002,53064,53084,67063,71774,91903,47534,47734,73041,51341]
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

class StagedField extends RefCounted:
	var data: Dictionary={}
	var source_asset: String=""

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("DUNGEON_BOSS_RULES_FAIL: ",label)
	return ok

func _initialize() -> void:run.call_deferred()

func run() -> void:
	timers()
	chances()
	distinct()
	var installed: bool=PROFILE.pack_configured()
	if installed:
		tables()
		await play()
	else:check(not "--dungeon-boss-rules" in OS.get_cmdline_user_args(),"the original pack is required")
	print("DUNGEON_BOSS_RULES_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"dungeon bosses on actual Main")))
	quit(0 if failures.is_empty() else 1)

func unix(text: String) -> int:return int(Time.get_unix_time_from_datetime_string(text))-9*3600

func timers() -> void:
	var died: int=unix("2027-01-05T13:30:00") # a Tuesday, Korea time
	check(RULES.back_at({"respawn_time":86400.0},died)==died+DAY,"a boss without the rule keeps its timer")
	check(RULES.back_at({"respawn_time":7.0*DAY,"respawn_days":7},died)==died+7*DAY,"no hours: seven days after its death")
	var noon: Array=[]
	for day: int in range(2,7):noon.append([day,720,720])
	var weekly: Dictionary={"respawn_time":7.0*DAY,"respawn_days":7,"source_open_windows":noon}
	check(RULES.back_at(weekly,died)==unix("2027-01-12T12:00:00"),"with hours: when the same hours open the next week")
	check(SPAWNS.seconds_until_open(noon,int(RULES.back_at(weekly,died)))==0 and SPAWNS.seconds_until_open(noon,int(RULES.back_at(weekly,died))-1)>0,"and they are open just then")
	check(RULES.back_at(weekly,unix("2027-01-09T00:10:00"))==unix("2027-01-15T12:00:00"),"killed after its hours: counted from the last ones")
	check(RULES.back_at(weekly,unix("2027-01-10T23:59:00"))==unix("2027-01-15T12:00:00"),"over the end of the week as well")
	check(RULES.back_at({"respawn_time":86400.0,"source_open_windows":noon},died)==died+DAY,"hours alone change nothing")
	var twice: Dictionary={"respawn_time":86400.0,"respawn_moments":[DAY+5*3600,4*DAY+5*3600]}
	for moment: Array in [
			["2027-01-03T12:00:00","2027-01-04T05:00:00"],["2027-01-04T04:59:00","2027-01-04T05:00:00"],["2027-01-04T04:59:59","2027-01-04T05:00:00"],
			["2027-01-04T05:00:00","2027-01-07T05:00:00"],["2027-01-04T05:00:01","2027-01-07T05:00:00"],["2027-01-07T04:59:59","2027-01-07T05:00:00"],
			["2027-01-07T05:00:00","2027-01-11T05:00:00"],["2027-01-09T23:59:59","2027-01-11T05:00:00"],["2027-01-10T00:00:00","2027-01-11T05:00:00"]]:
		check(RULES.back_at(twice,unix(moment[0]))==unix(moment[1]),"월·목 05:00: killed %s, back %s"%moment)
	check(RULES.back_at(twice,unix("2027-01-04T04:59:59")+0.9)==unix("2027-01-04T05:00:00"),"a part of a second changes nothing")
	var words:=DIRECTOR.new()
	var pair: Array=[twice.merged({"id":"a","mode":"boss"}),twice.merged({"id":"b","mode":"boss"}),{"id":"c","mode":"normal"}]
	words.states={words.key("m",pair[0]):{"phase":"cooldown","ready_at":500.0}}
	check(RULES.return_words("m",pair,words,400.0).is_empty(),"no word while one of the bosses stands")
	words.states[words.key("m",pair[1])]={"phase":"cooldown","ready_at":500.0}
	check(RULES.return_words("m",pair,words,400.0)=="이곳의 보스는 월요일·목요일 05:00에 나타납니다." and RULES.return_words("m",pair,words,500.0).is_empty(),"all beaten: when they are back")
	evidence["zone_minutes"]=Time.get_time_zone_from_system().bias
	# What already waits in a save keeps its time; the next death takes the rule.
	var region: Dictionary={"id":"x","boss_id":"m523:boss:1","respawn_time":7.0*DAY,"respawn_days":7}
	var director:=DIRECTOR.new()
	var ready: float=Time.get_unix_time_from_system()+500.0
	director.import_state({"version":2,"bosses":{director.key("m",region):{"phase":"cooldown","ready_at":ready}}})
	check(is_equal_approx(float(director.state_for("m",region).ready_at),ready) and not director.can_spawn("m",region),"an older save's waiting boss keeps its time")
	director.died("m",region)
	var again:=DIRECTOR.new()
	again.import_state(JSON.parse_string(JSON.stringify(director.export_state())))
	check(absf(float(again.state_for("m",region).ready_at)-Time.get_unix_time_from_system()-7.0*DAY)<5.0 and not again.can_spawn("m",region),"the next death waits a week, over a reload too")

func chances() -> void:
	var raised: Dictionary=LOOT.raised_rates(LOOT.BOSS_EQUIPMENT_RATES,12.0)
	check(LOOT.BOSS_EQUIPMENT_RATES.keys().all(func(grade: String) -> bool:return is_equal_approx(raised[grade],LOOT.BOSS_EQUIPMENT_RATES[grade]*12.0)),"every grade is twelve times as likely")
	var full: Dictionary=LOOT.raised_rates({"a":0.3,"b":0.1},12.0)
	check(is_equal_approx(full.a+full.b,1.0) and is_equal_approx(full.a/full.b,3.0),"past 100%% together the grades keep their shares: %s"%full)
	for seed_value: int in 40:
		var one:=RandomNumberGenerator.new()
		var two:=RandomNumberGenerator.new()
		one.seed=seed_value;two.seed=seed_value
		if LOOT._roll_equipment_grade(true,one)!=LOOT._roll_equipment_grade(true,two,1.0) or one.state!=two.state:check(false,"the factor 1 changes no draw")

static func identity_of(entry: Dictionary) -> String:
	return "%d:%d"%[int(entry.source_m_drop_proof.source_item_class_id),int(entry.source_m_drop_proof.bless_raw)]

## A small drop table: three potions, one of them also blessed, and two pieces of
## gear of one grade.
func distinct() -> void:
	var table: Dictionary={}
	for id: int in [11,12,13,21,22]:
		var kind: String="potion" if id<20 else "equipment"
		var variants: Dictionary={}
		for bless: int in ([1,2] if id==11 else [1]):variants[str(bless)]={"source_item_class_id":id,"bless_raw":bless,"bless_state":"normal"}
		table[str(id)]={"item_class_id":id,"kind":kind,"item":{"name":"시험 %d"%id,"grade":"영웅","slot":kind},"variants":variants}
	var before: String=JSON.stringify(table)
	var whole: int=0
	for seed_value: int in 200:
		var rng:=RandomNumberGenerator.new()
		rng.seed=seed_value
		var ids: Array=LOOT.roll_distinct(table,true,rng,12.0,12).map(identity_of)
		var once: Dictionary={}
		for id: String in ids:once[id]=true
		if once.size()!=ids.size():check(false,"no item comes out twice: %s"%[ids]);break
		if ids.size()==6:whole+=1
		elif ids.filter(func(id: String) -> bool:return int(id)<20).size()!=4:check(false,"all four potions come out, the blessed one as its own item: %s"%[ids]);break
	check(whole>100,"and the roll ends when nothing is left: %d of 200"%whole)
	check(JSON.stringify(table)==before,"the shared candidates stay as they were")
	var rng:=RandomNumberGenerator.new()
	check(LOOT.roll_distinct({},true,rng,4.0,4).is_empty(),"no candidates, no drops")

func regions(land: int) -> Array:
	var field:=StagedField.new()
	field.data={"source_land_id":land}
	field.source_asset=str(DEF.row("Land",land).get("AssetPath",""))
	field.set_meta("current523_source_field",true)
	SPAWNS.apply(field)
	return field.data.monster_spawn

func npc_of(region: Dictionary) -> int:return FORMS.npc_of(str(region.source_m_key))

func tables() -> void:
	for land: int in [22792,22882,22901,47914,49324,47503,44544,49573]:check(RULES.kind(land)=="world" and RULES.drops(land)=={"chance":4.0,"quantity":4,"rolls":4} and RULES.respawn_days(land)==0 and RULES.respawn_moments(land)==[DAY+5*3600,4*DAY+5*3600],"Land %d is of the 월드 던전"%land)
	for land: int in [47223,47794,47824,48482]:check(RULES.kind(land)=="master" and RULES.drops(land)=={"chance":12.0,"quantity":12,"rolls":12} and RULES.respawn_days(land)==7 and RULES.respawn_moments(land).is_empty(),"Land %d is of the 마스터 던전"%land)
	for land: int in [4,47242,47232,46411,283,48942,49242,50862]:check(RULES.kind(land)=="" and RULES.drops(land).is_empty() and not RULES.tower(land),"Land %d is neither"%land)
	var towers: Array=[]
	for land: Dictionary in DEF.rows("Land"):if RULES.tower(int(land.ID)):towers.append(str(land.Name))
	check(towers.size()==15 and towers.all(func(name: String) -> bool:return name.contains("오만의 탑") or name.contains("신념의 탑")),"the fifteen floors of the two towers: %s"%[towers])
	var weekly: Dictionary={}
	for land: int in [47223,47794,47824,48482]:
		for region: Dictionary in regions(land):
			var brings: bool=region.mode=="boss" or region.has("hidden_monster")
			if region.has("respawn_days")!=brings:check(false,"Land %d: %d has the wrong timer"%[land,npc_of(region)])
			if brings:weekly[npc_of(region)]=float(region.respawn_time)==7.0*DAY
	check(weekly.size()==31 and weekly.values().all(func(ok: bool) -> bool:return ok),"every boss of the 마스터 던전 waits a week: %s"%[weekly.keys()])
	for land: Array in [[22792,1],[22901,10],[47914,1],[47503,3],[46693,1]]:
		var fixed: Array=regions(land[0]).filter(func(region: Dictionary) -> bool:return region.has("respawn_moments"))
		check(fixed.size()>=land[1] and fixed.all(func(region: Dictionary) -> bool:return (region.mode=="boss" or SPAWNS._brings_boss(npc_of(region))) and not region.has("respawn_days")),"Land %d: its bosses return on the two days: %d"%[land[0],fixed.size()])
	var courts: Array=[]
	for land: int in [47503,47513,47523,47533,47553,47563,47573,47583,47593,47603,47613,47623]:courts.append_array(regions(land).filter(func(region: Dictionary) -> bool:return region.mode=="boss"))
	check(courts.size()==20 and courts.all(func(region: Dictionary) -> bool:return region.has("respawn_moments") and not region.has("source_open_windows")),"the twenty of 라스타바드 stand from Monday and Thursday, not for a Sunday hour: %d"%courts.size())
	var kept: Array=regions(47223).filter(func(region: Dictionary) -> bool:return region.has("hidden_monster") and region.has("source_open_windows"))
	check(kept.size()==10 and kept.all(func(region: Dictionary) -> bool:return region.respawn_days==7),"the stones of the 마스터 던전 keep their weekday noon: %d"%kept.size())
	var hidden: Array=regions(22792).filter(func(region: Dictionary) -> bool:return region.has("hidden_monster"))
	check(hidden.size()==1 and not hidden[0].has("respawn_moments") and hidden[0].respawn_time==3600.0,"the hidden guardian of a floor keeps its hour")
	for land: int in [4,50862]:check(regions(land).all(func(region: Dictionary) -> bool:return not region.has("respawn_moments") and not region.has("respawn_days")),"Land %d keeps its timers"%land)
## The original rows of this boss, rolled many times with each factor. Returns a
## state of the dice whose roll holds much gear.
func rolls(boss: TwilightMonster) -> int:
	var groups: Dictionary=DROPS.candidates_for_roll(boss.loot_source_identity,world.loot_catalog,true)
	var counts: Dictionary={}
	var rich: int=0
	var most_gear: int=0
	for factor: float in [1.0,4.0,12.0]:
		var rng:=RandomNumberGenerator.new()
		rng.seed=523
		var kinds: Dictionary={"rare":0,"other":0,"most":0}
		for _i: int in 1500:
			var rolled: Array=LOOT.roll_patch523(groups,true,rng,factor)
			kinds.most=maxi(kinds.most,rolled.size())
			for entry: Dictionary in rolled:kinds["rare" if DROPS.item_kind(entry.item_record)=="equipment" else "other"]+=1
		counts[factor]=kinds
	evidence["rolls"]=counts
	check(counts[12.0].rare>counts[1.0].rare*8 and counts[12.0].rare<counts[1.0].rare*16 and counts[4.0].rare>counts[1.0].rare*2.5 and counts[4.0].rare<counts[1.0].rare*5.5,"rare grades come about 4 and 12 times as often: %s"%counts)
	check(counts[1.0].most<=LOOT.MAX_BOSS_DROP_ITEMS,"an ordinary boss keeps its ten items")
	var dice:=RandomNumberGenerator.new()
	dice.seed=523
	for _i: int in 300:
		var before: int=dice.state
		var gear: int=LOOT.roll_distinct(groups,true,dice,12.0,12).filter(func(entry: Dictionary) -> bool:return DROPS.ground_metadata(entry).has("physical_item")).size()
		if gear>most_gear:most_gear=gear;rich=before
	evidence["most_gear"]=most_gear
	return rich

const KILLS: int=1000
## A boss killed a thousand times: until 2027-01-01 one roll whose items lay there
## `units` times each, and now `units` rolls with each item once.
func compared(identity: Dictionary,units: int,label: String) -> void:
	var groups: Dictionary=DROPS.candidates_for_roll(identity,world.loot_catalog,true)
	var order: Array=["일반","고급","희귀","영웅","전설","신화","유일"]
	var gear: Dictionary={}
	var table: int=0
	for group: Dictionary in groups.values():
		if group.get("retired_label",false):continue
		table+=group.variants.size()
		if group.kind=="equipment":
			var grade: String=DROPS.roll_grade(group.item)
			gear[grade]=int(gear.get(grade,0))+group.variants.size()
	var line: Dictionary={"table":table,"rare table":gear}
	for now: bool in [false,true]:
		var rng:=RandomNumberGenerator.new()
		rng.seed=20270101
		var kinds: int=0;var total: int=0;var most: int=0;var twice: int=0
		var grades: Dictionary={}
		var spent: int=0;var slowest: int=0
		for _i: int in KILLS:
			var started: int=Time.get_ticks_usec()
			var rolled: Array=LOOT.roll_distinct(groups,true,rng,float(units),units) if now else LOOT.roll_patch523(groups,true,rng,float(units))
			var usec: int=Time.get_ticks_usec()-started
			spent+=usec;slowest=maxi(slowest,usec)
			var once: Dictionary={}
			var seen: Dictionary={}
			for entry: Dictionary in rolled:
				once[identity_of(entry)]=true
				if DROPS.item_kind(entry.item_record)=="equipment":seen[DROPS.roll_grade(entry.item_record)]=true
			if now and once.size()!=rolled.size():twice+=1
			kinds+=once.size();total+=rolled.size()*(1 if now else units);most=maxi(most,rolled.size())
			for grade: String in seen:grades[grade]=int(grades.get(grade,0))+1
		if now:check(twice==0,"%s: no item lies there twice"%label)
		line["after" if now else "before"]={"kinds":snappedf(float(kinds)/KILLS,0.01),"total":snappedf(float(total)/KILLS,0.01),"most":most,"kills with grade":grades,"roll_ms":snappedf(spent/1000.0/KILLS,0.01),"slowest_ms":snappedf(slowest/1000.0,0.1)}
	check(line.after.kinds>=line.before.kinds and line.after.total==line.after.kinds and line.after.most<=table,"%s: more kinds, each once: %s"%[label,line])
	evidence["1000 kills "+label]=line

func enter(land: int) -> bool:
	var entered: Dictionary={"ok":false,"reason":"no place"}
	for territory: Dictionary in DEF.related("Territories","LandID",land):
		if DEF.related("NpcSpawnPackTerritory","TerritoriesID",int(territory.ID)).is_empty():continue
		if (int(territory.EndX)-int(territory.StartX)+1)*(int(territory.EndY)-int(territory.StartY)+1)>60000:continue
		entered=await world.content523_enter_land_loading(land,[int(territory.StartX),int(territory.StartY),int(territory.EndX),int(territory.EndY)],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE+["PccheckLog"],{"gold":world.gold})
		if entered.get("ok",false):break
	if not check(entered.get("ok",false) and int(world.orim_current_land().get("land_id",-1))==land,"Land %d entered: %s"%[land,entered.get("reason","")]):return false
	for _i: int in 20:await process_frame
	return true

func slot_of(npc: int) -> Dictionary:
	for slot: Dictionary in world.field_population.slots:
		if npc_of(slot.region)==npc:return slot
	return {}

func stand(slot: Dictionary) -> TwilightMonster:
	var population: Node=world.field_population
	var field: Object=world.field_map
	var landing: Dictionary=field.nearest_clear_point(field.coordinates.to_world(Vector2((slot.region.source_rect as Rect2i).get_center())),32,func(p: Vector2) -> bool:return not field.is_safe(p))
	if not landing.get("ok",false) or not await world.prepare_map_point(landing.position):return null
	world.player.global_position=landing.position
	world.refresh_map_after_jump()
	population.set_process(false)
	for other: Dictionary in population.slots:
		if other.region.get("boss_id","")!=slot.region.get("boss_id","-") or not is_instance_valid(other.monster) or is_same(other,slot):continue
		other.monster.free()
		other.monster=null
		other.remaining=INF
	var until: int=Time.get_ticks_msec()+120000
	while not is_instance_valid(slot.monster) and Time.get_ticks_msec()<until:
		slot.erase("patch523_spawn_hold")
		slot.remaining=0.0
		population._spawn_slot(slot)
		await process_frame
	if not is_instance_valid(slot.monster):return null
	# It stands there for the count only: nobody dies of it meanwhile.
	slot.monster.set_physics_process(false)
	return slot.monster

func original_hp(npc: int) -> int:return int(DEF.row("NpcClass",npc).HP)

## Kills it (or only rolls its drops with these dice) and reads what lies on the
## floor and what was paid.
func reward(boss: TwilightMonster,units: int,label: String,dice: int=0) -> Array:
	world.ground_loot.records.clear()
	world.ain_service.blessing=world.ain_service.MAX_BLESSING
	var gold: int=world.gold
	var started: int=Time.get_ticks_usec()
	if dice!=0:
		world.rng.state=dice
		world._roll_drop(boss,true,{},true)
	else:boss.take_damage(boss.hp+10,false,"")
	var kill_ms: float=(Time.get_ticks_usec()-started)/1000.0
	var slowest: float=0.0
	for _i: int in 120:
		started=Time.get_ticks_usec()
		world.ground_loot.tick(0.0)
		await process_frame
		slowest=maxf(slowest,(Time.get_ticks_usec()-started)/1000.0)
	var floor_items: Array=world.ground_loot.records.values().filter(func(record: Dictionary) -> bool:return not str(record.get("hunt_batch","")).is_empty())
	var gear: Dictionary={}
	var piles: int=0
	var copies: Array=[]
	var ids: Dictionary={}
	var kinds: Dictionary={}
	for record: Dictionary in floor_items:
		if int(record.quantity)!=1 and record.item_name!=LOOT_MANAGER.CURRENCY.DIAMOND:copies.append([record.item_name,record.quantity])
		if record.item_record.has("source_m_drop_proof"):
			var id: String=identity_of(record.item_record)
			if kinds.has(id):copies.append([record.item_name,id])
			kinds[id]=true
		if record.has("physical_item"):
			gear[record.item_name]=int(gear.get(record.item_name,0))+1
			ids[record.physical_item.id]=true
		else:piles+=1
	check(piles>0 and copies.is_empty(),"%s: each item lies there once: %s"%[label,copies])
	check(ids.size()==gear.values().reduce(func(sum: int,count: int) -> int:return sum+count,0),"%s: each piece of gear is its own"%label)
	check(world.ground_loot.records.keys().all(func(id: String) -> bool:return world.ground_loot.views.has(id)),"%s: all of it is shown"%label)
	check((world.gold-gold)%units==0,"%s: the 아데나 is paid %d times: %d"%[label,units,world.gold-gold])
	evidence[label]={"kill_ms":snappedf(kill_ms,0.1),"slowest_frame_ms":snappedf(slowest,0.1),"piles":piles,"gear":gear,"adena":world.gold-gold}
	return floor_items

func pick_up(records: Array,units: int,label: String) -> void:
	var taken: int=0
	var refused: Array=[]
	var slowest: float=0.0
	var before: Dictionary=world.inventory.duplicate()
	for record: Dictionary in records:
		var view: Variant=world.ground_loot.views.get(record.id)
		if not is_instance_valid(view):refused.append([record.item_name,"no view"]);continue
		world.player.global_position=Vector2(record.position[0],record.position[1])
		await create_timer(0.02).timeout
		var started: int=Time.get_ticks_usec()
		if world._collect_ground_drop(view):taken+=1
		else:refused.append([record.item_name,record.quantity,world.hud.message_label.text])
		slowest=maxf(slowest,(Time.get_ticks_usec()-started)/1000.0)
	check(taken>0 and refused.is_empty(),"%s: all of it can be picked up: %d, %s"%[label,taken,refused])
	var grown: int=0
	for name: Variant in world.inventory:grown=maxi(grown,int(world.inventory[name])-int(before.get(name,0)))
	check(grown>=units,"%s: it went into the bag: %d"%[label,grown])
	evidence[label+" pickup"]={"taken":taken,"slowest_ms":snappedf(slowest,0.1)}

## An AI user beside this monster: one of the dungeons' bosses takes nothing from
## it on any way, and the user does something else; another one is fought.
func beside(boss: TwilightMonster,spared: bool,label: String) -> void:
	var users: RefCounted=world.ai_users
	users.set_enabled(true)
	users.clear_actors()
	users._populated=true
	users.state.ensure_roster(24,world.level,world.rng)
	var home: Vector2=world.player.global_position
	var clear: Dictionary=world.field_map.nearest_clear_point(boss.global_position+Vector2(60,0),32,func(_p: Vector2) -> bool:return true)
	if not check(clear.get("ok",false),"%s: ground beside it"%label):return
	var at: Vector2=clear.position
	var actor: Variant=users.spawn_member(users.state.state.roster.keys()[0],at,at)
	if not check(actor!=null,"%s: an AI user"%label):return
	actor.set_physics_process(false)
	actor.melee_accuracy=1000000
	actor.hp=actor.max_hp
	world.player.global_position=home+Vector2(3000,0) # no quarrel with the player
	world.selected_monster=null;world.auto_target=null
	var others: Array=world.monsters_root.get_children().filter(func(node: Node) -> bool:return node is TwilightMonster and node!=boss and node!=actor)
	for other: Node in others:other.dead=true
	boss.hp=boss.max_hp
	var choice: Dictionary=users.choose_foe(actor)
	check(choice.is_empty() if spared else is_same(choice.get("node"),boss),"%s: an AI user alone with it %s"%[label,"picks nothing" if spared else "picks it"])
	# Already its foe, a blow under way, and struck by it.
	actor.foe=boss;actor.foe_kind="monster"
	check(users.foe_valid(actor,boss,"monster")!=spared and users.choose_foe(actor).is_empty()==spared,"%s: as the foe it already had"%label)
	for kind: String in ["melee","ranged","magic"]:
		for _i: int in 60:users.resolve_strike(actor,boss,"monster",kind)
	check((boss.hp==boss.max_hp)==spared and (boss.ai_user_foe==null)==spared,"%s: 180 blows take %d HP"%[label,boss.max_hp-boss.hp])
	actor.foe=null;actor.foe_kind=""
	for _i: int in 60:
		actor.hp=actor.max_hp
		users.monster_hits_ai(boss,actor)
		if actor.hp<actor.max_hp:break
	check(actor.hp<actor.max_hp and (actor.foe==null)==spared,"%s: its own blow lands on the AI user, who %s"%[label,"does not answer" if spared else "answers"])
	if spared:
		# On its own feet for three seconds, from the boss as its foe.
		actor.foe=boss;actor.foe_kind="monster";actor.hp=actor.max_hp
		var from: Vector2=actor.global_position
		var walked: float=0.0
		actor.set_physics_process(true)
		for _i: int in 180:
			await physics_frame
			walked=maxf(walked,actor.global_position.distance_to(from))
		check(boss.hp==boss.max_hp and actor.foe==null and walked>20.0,"%s: it walks on instead of standing there: %.0f px"%[label,walked])
		actor.set_physics_process(false)
		# An ordinary monster of the same dungeon is hunted as before.
		var plain: TwilightMonster=null
		for row: Dictionary in world.field_population.slots:
			if row.region.mode!="normal" or row.region.has("hidden_monster") or is_instance_valid(row.monster):continue
			plain=await stand(row)
			if plain!=null:break
		if check(plain!=null and plain.drop_factors.is_empty(),"%s: an ordinary monster stands on the map"%label):
			world.player.global_position=plain.global_position+Vector2(3000,0)
			actor.global_position=plain.global_position+Vector2(40,0)
			actor.foe=null;actor.foe_kind=""
			check(is_same(users.choose_foe(actor).get("node"),plain),"%s: the AI user picks it"%label)
			for _i: int in 200:
				if plain.hp<plain.max_hp or plain.dead:break
				users._strike_monster(actor,plain)
			check(plain.hp<plain.max_hp or plain.dead,"%s: and hurts it"%label)
	for other: Variant in others:if is_instance_valid(other) and other.hp>0:other.dead=false
	boss.hp=boss.max_hp
	boss.ai_user_foe=null
	users.clear_actors()
	users.set_enabled(false)
	world.player.global_position=home

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.level=99
	world.str_stat=200;world.con_stat=200
	world.ai_users.set_enabled(false)
	world.set_process(false)
	var population: Node=world.field_population
	# A field boss of 아덴 is the AI users' as well.
	var fields: Array=population.slots.filter(func(row: Dictionary) -> bool:return row.region.mode=="boss")
	var wild: TwilightMonster=null
	for row: Dictionary in fields:
		wild=await stand(row)
		if wild!=null:break
	if check(wild!=null and wild.shows_boss_marker() and wild.drop_factors.is_empty(),"a field boss stands (%d places)"%fields.size()):await beside(wild,false,"field boss "+wild.monster_name)
	# 오만의 탑 1층: a floor boss of the 월드 던전.
	if not await enter(22792):return
	population=world.field_population
	var slot: Dictionary=slot_of(17152)
	var boss: TwilightMonster=await stand(slot)
	if not check(boss!=null,"왜곡의 제니스 퀸 stands"):return
	var full: int=int((original_hp(17152)>>1)*0.5)
	check(boss.max_hp==full and boss.hp==full and int(boss.hp_bar.max_value)==full,"half of the HP it had: %d of %d"%[boss.max_hp,original_hp(17152)>>1])
	check(boss.exp_reward>0 and boss.drop_factors=={"chance":4.0,"quantity":4,"rolls":4},"its drops are the 월드 던전's")
	# A boss saved alive with more than its new HP.
	boss.free();slot.monster=null
	population.boss_director.state_for(str(world.field_map.data.map_id),slot.region).merge({"phase":"alive","hp":original_hp(17152)>>1},true)
	boss=await stand(slot)
	if not check(boss!=null and boss.hp==full and boss.max_hp==full,"an older save's HP stops at the new one"):return
	await beside(boss,true,"왜곡의 제니스 퀸")
	var things: Array=await reward(boss,4,"왜곡의 제니스 퀸")
	await pick_up(things,1,"왜곡의 제니스 퀸")
	var state: Dictionary=population.boss_director.state_for(str(world.field_map.data.map_id),slot.region)
	check(str(state.phase)=="cooldown" and float(state.ready_at)>Time.get_unix_time_from_system() and RULES.week_second(state.ready_at) in RULES.respawn_moments(22792) and float(state.ready_at)-Time.get_unix_time_from_system()<=4.0*DAY,"it returns on the next Monday or Thursday at 05:00")
	# The floor's hidden guardian, and the 감시자 it becomes.
	slot=slot_of(17032)
	var guardian: TwilightMonster=await stand(slot)
	if check(guardian!=null and guardian.max_hp==original_hp(17032) and guardian.drop_factors.is_empty(),"the hidden guardian itself is an ordinary monster"):
		guardian.take_damage(guardian.hp+10,false,"")
		for _i: int in 10:await process_frame
		var keeper: TwilightMonster=await stand(slot)
		check(keeper!=null and keeper.source_m_npc_id==17092 and keeper.max_hp==int(original_hp(17092)*0.5) and keeper.hp==keeper.max_hp and keeper.drop_factors=={"chance":4.0,"quantity":4,"rolls":4},"감시자 리퍼 has half of its HP and the raised drops: %s"%[keeper.max_hp if keeper!=null else null])
		if keeper!=null:
			await reward(keeper,4,"감시자 리퍼")
			state=population.boss_director.state_for(str(world.field_map.data.map_id),slot.region)
			check(absf(float(state.ready_at)-Time.get_unix_time_from_system()-3600.0)<60.0,"and is back after its hour")
	# An ordinary egg of 신념의 탑 2층 becomes an ordinary 좀비된 기사.
	if not await enter(48274):return
	population=world.field_population
	slot=slot_of(74824)
	var egg: TwilightMonster=await stand(slot)
	if check(egg!=null and not slot.region.has("hidden_monster"),"the egg stands"):
		egg.take_damage(egg.hp+10,false,"")
		for _i: int in 10:await process_frame
		var knight: TwilightMonster=await stand(slot)
		check(knight!=null and knight.source_m_npc_id==74844 and knight.max_hp==original_hp(74844) and knight.hp_share==1.0 and knight.drop_factors.is_empty(),"the 좀비된 기사 keeps its HP and drops: %s"%[knight.max_hp if knight!=null else null])
	# 나그바스의 예배당 of the 마스터 던전.
	if not await enter(48482):return
	population=world.field_population
	slot=slot_of(76782)
	boss=await stand(slot)
	if not check(boss!=null,"웨링 stands"):return
	check(boss.max_hp==original_hp(76782)>>1 and boss.drop_factors=={"chance":12.0,"quantity":12,"rolls":12},"a 마스터 던전 boss keeps its HP: %d"%boss.max_hp)
	await beside(boss,true,"웨링")
	# Her own rows hold no gear: the dice of one that does, on the same body.
	var own: Dictionary=boss.loot_source_identity
	var geared: Dictionary={}
	for npc: int in GEARED:
		var identity: Dictionary=DROPS.substitute_identity(own,npc)
		var groups: Dictionary=DROPS.candidates_for_roll(identity,world.loot_catalog,true)
		var gear: Array=groups.values().filter(func(group: Dictionary) -> bool:return group.kind=="equipment" and str(group.item.get("slot"))!="consumable").map(func(group: Dictionary) -> String:return str(group.item.name))
		evidence["gear %d"%npc]=[gear.size(),groups.size(),gear.slice(0,2),load("res://scripts/loot/hunt_adena523.gd").lists_adena(identity)]
		if geared.is_empty() and gear.size()>5:geared=identity
	if not check(not geared.is_empty(),"a boss with gear among its original drops"):return
	rolls(boss)
	boss.loot_source_identity=geared
	things=await reward(boss,12,"웨링 rich",rolls(boss))
	boss.loot_source_identity=own
	var pieces: int=things.filter(func(record: Dictionary) -> bool:return record.has("physical_item")).size()
	evidence["pieces"]=pieces
	# Three bosses of the dungeons, by their own original rows.
	for boss_row: Array in [[17152,4,"왜곡의 제니스 퀸 (오만 1층)"],[53703,4,"오만한 우그누스"],[67063,4,"암살군왕 슬레이브 (라스타바드)"],[70544,12,"야히 (마족들의 땅)"],[64613,12,"사신 그림 리퍼 (지배의 탑 정상)"],[76782,12,"웨링 (나그바스의 예배당)"]]:
		compared(DROPS.substitute_identity(own,boss_row[0]),boss_row[1],boss_row[2])
	await pick_up(things,1,"웨링 rich")
	things=await reward(boss,12,"웨링")
	# A pile of the earlier rule, twelve of one item, may still lie in a save.
	var older: Array=things.filter(func(record: Dictionary) -> bool:return not record.has("physical_item") and record.item_name!=LOOT_MANAGER.CURRENCY.DIAMOND)
	if check(not older.is_empty(),"a pile"):older[0].quantity=12
	await pick_up(things,12,"웨링")
	state=population.boss_director.state_for(str(world.field_map.data.map_id),slot.region)
	check(str(state.phase)=="cooldown" and absf(float(state.ready_at)-Time.get_unix_time_from_system()-7.0*DAY)<60.0,"it returns after a week")
	check(not population.boss_director.can_spawn(str(world.field_map.data.map_id),slot.region),"and not before")
	# A pooled body keeps nothing of its last life.
	var plain: Dictionary={}
	for other: Dictionary in population.slots:if other.region.mode=="normal" and not other.region.has("hidden_monster"):plain=other;break
	var monster: TwilightMonster=await stand(plain)
	check(monster!=null and monster.hp_share==1.0 and monster.drop_factors.is_empty() and monster.max_hp==original_hp(monster.source_m_npc_id),"an ordinary monster there is as ever")
	# These bosses list no 아데나: one that does pays it as many times over.
	if check(plain!=null and monster!=null,"an ordinary monster"):
		monster.drop_factors=RULES.drops(48482)
		for other: Dictionary in population.slots:
			if other.region.mode!="normal" or load("res://scripts/loot/hunt_adena523.gd").lists_adena(monster.loot_source_identity):break
			var next: TwilightMonster=await stand(other)
			if next!=null and next.loot_source_identity!=monster.loot_source_identity:monster=next;monster.drop_factors=RULES.drops(48482)
		things=await reward(monster,12,"아데나")
		check(int(evidence["아데나"].adena)>0,"아데나 was paid")
		var diamonds: Array=things.filter(func(record: Dictionary) -> bool:return record.item_name==LOOT_MANAGER.CURRENCY.DIAMOND)
		check(diamonds.size()==1 and int(diamonds[0].quantity)>=roundi(12*0.3) and int(diamonds[0].quantity)<=roundi(10*12*0.3) and LOOT_MANAGER.hunt_diamond(JSON.parse_string(JSON.stringify(diamonds[0]))),"its 다이아 pile is still known after a reload: %s"%[diamonds.map(func(record: Dictionary) -> int:return int(record.quantity))])
		if not diamonds.is_empty():
			var pile: int=int(diamonds[0].quantity)
			var wallet: int=int(world.inventory.get(LOOT_MANAGER.CURRENCY.DIAMOND,0))
			await pick_up(diamonds,pile,"다이아")
			check(int(world.inventory.get(LOOT_MANAGER.CURRENCY.DIAMOND,0))==wallet+pile,"the whole pile of %d is paid"%pile)
	world.queue_free()
	await process_frame
