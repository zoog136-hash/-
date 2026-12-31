extends SceneTree
## 켄트 성 공성전 stage 1 on actual Main and the original 아덴 ground: the
## calendar, the declaration, a full siege won by the player, the defence of the
## following Sunday, a missed Sunday, saving in the middle, and the people on
## screen. The clock and the hits are driven by the test; places, objects,
## bodies, walls and rules are the game's own.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const RULES=preload("res://scripts/siege523/castle_rules.gd")
const STRIP=preload("res://scripts/siege523/castle_war_hud.gd")
const WAR=preload("res://scripts/siege523/castle_war.gd")
## Sunday 2026-12-27 20:00 KST.
const SUNDAY: int=1798369200
## 켄트 성 and 기란 성 take turns: 켄트 성 every other Sunday.
const WEEKS: int=2*RULES.WEEK
var world: Node
var war: RefCounted
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("KENT_CASTLE_WAR_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	calendar()
	walls()
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else: check(not "--kent-castle" in OS.get_cmdline_user_args(),"the original pack is required")
	print("KENT_CASTLE_WAR_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},installed,"켄트 성 공성전 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func calendar() -> void:
	check(Time.get_datetime_dict_from_unix_time(SUNDAY+9*3600).weekday==0 and Time.get_datetime_dict_from_unix_time(SUNDAY+9*3600).hour==20,"the fixture is a Sunday 20:00 KST")
	for at: int in [SUNDAY-3600,SUNDAY-1,SUNDAY,SUNDAY+2999,SUNDAY+3000,SUNDAY+7*86400-3601]:check(RULES.start_of(at)==SUNDAY,"%d belongs to its Sunday"%(at-SUNDAY))
	check(RULES.start_of(SUNDAY-3601)==SUNDAY-WEEKS,"before 19:00 it is still last Sunday's week")
	check(RULES.phase(SUNDAY-3600)=="prepare" and RULES.phase(SUNDAY-3601)=="none" and RULES.phase(SUNDAY)=="war" and RULES.phase(SUNDAY+2999)=="war" and RULES.phase(SUNDAY+3000)=="none","19:00 declare, 20:00 siege, 20:50 over")
	check(RULES.next_start(SUNDAY+3000)==SUNDAY+WEEKS and RULES.next_start(SUNDAY-86400)==SUNDAY,"the next siege is the next Sunday")

## A castle with two walls and a sealed tower, as 기란 성 and 아덴 성 are: the
## order in which its objects can be struck. 켄트 성 has one wall and no seal.
func walls() -> void:
	var castle:=WAR.new(null)
	check(castle.solid()==["main","west","east","tower"] and castle.gates()==["main","west","east"] and castle.key=="kent_castle","켄트 성: one wall of three gates")
	castle.plan=castle.plan.duplicate(true)
	castle.plan.layers=[["left","right"],["inner"]]
	castle.plan.seals=["first","second"]
	check(castle.solid()==["left","right","inner","first","second","tower"] and castle.gates()==["left","right","inner"],"two walls, two seals and the tower: %s"%[castle.solid()])
	var hp: Dictionary={}
	for kind: String in castle.solid():hp[kind]=1
	castle.state.war={"hp":hp}
	var open:=func() -> Array:return castle.solid().filter(castle._reachable)
	check(open.call()==["left","right"] and castle._shut_wall()==0 and not castle._open_between(0,1),"only the outer gates at first: %s"%[open.call()])
	hp.right=0
	check(open.call()==["left","right","inner"] and castle._shut_wall()==1 and castle._open_between(1,0) and not castle._open_between(0,2),"then the inner gate: %s"%[open.call()])
	hp.inner=0
	check(open.call()==["left","right","inner","first","second"] and castle._shut_wall()==-1 and castle._open_between(0,2),"then the seals: %s"%[open.call()])
	hp.first=0
	check(not castle._reachable("tower") and castle._seals_left()==["second"],"the tower waits for the last seal")
	hp.second=0
	check(castle._reachable("tower"),"and falls after it")
	var wards: Dictionary={"wards":[[Rect2i(10,0,100,100)],[Rect2i(20,0,20,100),Rect2i(30,0,40,100)]]}
	check([Vector2(9.9,5),Vector2(10,5),Vector2(20.5,5),Vector2(80,5)].map(func(cell: Vector2) -> int:return RULES.ward(wards,cell))==[0,1,2,1],"a cell lies behind as many walls as hold it, once for each wall")

func clock(at: int) -> void:
	world.ai_users.state.now_override=at
	war._second=-1
	war.tick(0.0)
	stand()

## The game puts one body a frame on the ground; here all of them at once.
func stand() -> void:
	while war.active() and not war.placed():war._place_next()

func frames(count: int) -> void:
	for _i: int in count:await process_frame

func at_cell(cell: Vector2i) -> void:
	world.player.global_position=world.field_map.coordinates.to_world(Vector2(cell))
	world.refresh_map_after_jump()
	await frames(3)

func hold_people() -> void:
	for actor: Variant in world.ai_users.actors.values()+war.guards:
		if is_instance_valid(actor):actor.set_physics_process(false)

func break_object(kind: String,by_ai: bool=false) -> void:
	var object: Node=war.objects[kind]
	while is_instance_valid(object) and not object.dead:object.take_damage(5000,false,"ai_user" if by_ai else "melee")

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	war=world.ai_users.war
	world.set_process(false)
	world.player.set_physics_process(false)
	var rules: Dictionary=RULES.data()
	if not check(rules.get("cost")==10000 and rules.keep==1800 and rules.take==1200 and rules.seconds==3000 and rules.level==55 and rules.travel==3000 and rules.flags.size()==10 and rules.guards.size()==2,"the original castle: %s"%[rules]):return
	check(rules.objects.main.hp==952 and rules.objects.west.hp==428 and rules.objects.east.hp==428 and rules.objects.tower.hp==362 and rules.objects.main.box==Rect2i(33111,32768,1,5),"its gates and tower")
	# Declaring.
	world.level=54
	world.gold=200000
	clock(SUNDAY-7200)
	check(war.declare_problem().contains("일요일 19:00"),"not before Sunday 19:00: "+war.declare_problem())
	clock(SUNDAY-1800)
	check(war.declare_problem().contains("혈맹"),"a clan is needed")
	world.level=60
	check(world.clan523.create(world,"시험혈맹").ok,"a clan of any class")
	world.level=54
	check(war.declare_problem().contains("55레벨"),"level 55: "+war.declare_problem())
	world.level=60
	world.gold=9999
	check(war.declare_problem().contains("부족"),"the cost must be there")
	world.gold=50000
	var declared: Dictionary=war.declare()
	check(declared.ok and world.gold==40000 and int(war.state.declared)==SUNDAY,"declared for 10,000: %s"%declared.reason)
	check(not war.declare().ok and war.withdraw().ok and world.gold==50000,"it can be taken back before the start")
	check(war.declare().ok and world.gold==40000,"and made again")
	# A Sunday that was missed.
	var kept: Dictionary=war.export_state()
	clock(SUNDAY+86400)
	check(not war.running() and world.gold==50000 and int(war.state.declared)==0 and war.state.owner==WAR.KEEPER.id,"a siege missed while away: the cost is back, the castle unchanged")
	world.gold=40000
	war.import_state(kept)
	war.state.seen=SUNDAY-WEEKS
	# A phone clock that was once ahead.
	war.state.seen=SUNDAY+8*WEEKS
	clock(SUNDAY-900)
	check(int(war.state.seen)==SUNDAY-WEEKS and int(war.state.declared)==SUNDAY,"a clock once ahead does not close the coming Sunday")
	# The start, away from the castle.
	clock(SUNDAY)
	if not check(war.running() and not war.active() and int(war.state.war.ends)==SUNDAY+3000,"it starts at 20:00 wherever the player is"):return
	var travelled: Dictionary=await war.travel("center")
	await frames(20)
	world.player.set_physics_process(false)
	check(travelled.ok and world.gold==37000,"to the middle camp for 3,000: "+str(travelled.reason))
	world.player.movement_locked=true
	check(not (await war.travel("center")).ok and world.gold==37000,"no travel while held")
	world.player.movement_locked=false
	check(not (await war.travel("tower")).ok and world.gold==37000,"not into a castle that is not held")
	war._second=-1
	war.tick(0.0)
	check(war.active() and not war.placed() and war.objects.is_empty() and not world.field_map._closed_cells.is_empty(),"the walls close at once, the bodies come one a frame")
	stand()
	if not check(war.active(),"the siege stands on the ground"):return
	hold_people()
	await frames(10)
	var field: Object=world.field_map
	var o: Vector2i=field.coordinates.origin
	for kind: String in ["main","west","east","tower"]:
		var object: Node=war.objects[kind]
		check(is_instance_valid(object.source_m_view) and object.source_m_view.visible,"%s has its original body: %s"%[kind,object.source_m_view.selection_status.get("reason","") if is_instance_valid(object.source_m_view) else "none"])
	check(war.flags.size()==10 and war.guards.size()==2 and war.guards.all(func(guard: Node) -> bool:return is_instance_valid(guard.source_m_view)),"ten flags and two 근위병 of the original posts")
	check(war.guards.all(func(guard: Node) -> bool:return int(guard.source_m_view.selection_status.sprite_id)==3136 and guard.source_m_view.selection_status.role_actions=={"idle":3,"walk":0,"attack":1,"hit":2,"death":8} and guard.source_m_view.duration("death")>0.0),"the 근위병 walks, strikes and falls with its own body")
	asked()
	var bodies: int=world.monsters_root.get_child_count()
	war._post_guard(rules.guards[0],-1)
	check(war.guards.size()==2 and world.monsters_root.get_child_count()==bodies,"a guard without a body to draw is not posted")
	var sides: Array=world.ai_users.actors.values().map(func(actor: Node) -> String:return str(actor.get_meta(WAR.SIDE,"")))
	check(sides.count("ally")==WAR.ALLIES and sides.count("guard")==WAR.ENEMIES,"both sides are there: %s"%[sides])
	var outside: Vector2=field.coordinates.to_world(Vector2(33105,32770))
	var inside: Vector2=field.coordinates.to_world(Vector2(33120,32770))
	check(not field._cell_allowed(Vector2i(33111,32770)-o) and field.path(outside,inside).is_empty(),"closed gates shut the castle")
	# A gate, the tower, the crown.
	check(world.player.global_position.distance_to(war.objects.main.global_position)>0.0 and field.walkable(war.objects.main.global_position),"the gate is reached from outside")
	war.objects.main.take_damage(100000,false,"melee")
	check(int(war.objects.main.hp)==951,"a hit takes 1, whatever its damage")
	var half: Dictionary=JSON.parse_string(JSON.stringify(world.ai_users.export_state()))
	check(int(half.get("kent_castle",{}).get("war",{}).get("hp",{}).get("main",0))==951,"the save knows the gate")
	war.objects.tower.take_damage(100000,false,"melee")
	check(int(war.objects.tower.hp)==362,"the tower is safe while every gate stands")
	var post: Vector2=war.objects.main.global_position
	war.objects.main.global_position+=Vector2(120,0)
	war.objects.main._physics_process(0.0)
	check(war.objects.main.global_position==post,"a pull does not move a gate")
	check(not world.ai_users.excluded_from_nearest(war.objects.main) and world.ai_users.excluded_from_nearest(war.objects.tower),"the attack button takes the gate, not the tower behind it")
	var ally: Node=side_of("ally")[0]
	check(war.foe(ally).kind=="monster" and war.foe(ally).node in [war.objects.main,war.objects.west,war.objects.east]+war.guards,"the own side goes for the gates and the 근위병")
	# A half broken gate outlives its body.
	war.objects.east.take_damage(1,false,"melee")
	war.unmount()
	check(int(war.state.war.hp.east)==427,"the hits stay when the ground is left")
	war.mount()
	stand()
	hold_people()
	check(int(war.objects.east.hp)==427 and int(war.objects.main.hp)==951,"and are there on return")
	break_object("main")
	routes(field)
	returning()
	await siege_map()
	check(field._cell_allowed(Vector2i(33111,32770)-o) and not field.path(outside,inside).is_empty(),"a broken gate opens the way")
	check(war.crown_problem().contains("떨어지지"),"no crown yet")
	break_object("tower")
	check(war.state.war.crown,"the tower drops the crown")
	await at_cell(Vector2i(33150,32779))
	check(war.crown_problem().contains("가까이"),"only at the tower: "+war.crown_problem())
	await at_cell(Vector2i(33167,32779))
	world.equipped_catalog["변신"]={"name":"x"}
	check(war.crown_problem().contains("변신"),"only untransformed: "+war.crown_problem())
	world.equipped_catalog["변신"]={}
	clock(SUNDAY+600)
	var crown: Dictionary=war.claim()
	stand()
	hold_people()
	await frames(5)
	if not check(crown.ok and war.player_holds() and war.active(),"the crown is taken: "+str(crown.reason)):return
	check(int(war.state.war.hp.main)==952 and int(war.state.war.hp.tower)==362 and int(war.state.war.hp.east)==428 and int(war.objects.east.hp)==428 and not field._cell_allowed(Vector2i(33111,32770)-o),"gates and tower stand again")
	var enemies: Array=world.ai_users.actors.values().filter(func(actor: Node) -> bool:return actor.get_meta(WAR.SIDE,"")=="guard")
	check(enemies.size()==WAR.ENEMIES and enemies.all(func(actor: Node) -> bool:return field.coordinates.to_source(actor.global_position).x<33111.0),"the others are outside")
	war.objects.tower.take_damage(9999,false,"melee")
	check(int(war.objects.tower.hp)==362 and world.ai_users.excluded_from_nearest(war.objects.tower),"the holder does not strike the own tower, nor aim at it")
	check(war.guards.is_empty(),"the old 근위병 are gone")
	# Kept over a restart in the middle.
	var saved: Dictionary=JSON.parse_string(JSON.stringify(world.ai_users.export_state()))
	war.import_state(saved.get("kent_castle"))
	check(war.running() and war.player_holds() and int(war.state.war.since)==SUNDAY+600,"a restart keeps the siege")
	# The attackers' side by the rules: gate, tower, crown.
	clock(SUNDAY+700)
	hold_people()
	break_object("west",true)
	break_object("tower",true)
	var leader: Node=enemies_of()[0]
	leader.global_position=war.crown_point()
	war._battle(WAR.AI_CROWN_SECONDS+0.1)
	stand()
	check(war.state.war.holder==WAR.KEEPER.id and int(war.state.war.since)==SUNDAY+700,"the other side can take it back")
	check(world.field_map.coordinates.to_source(world.player.global_position).x<33111.0,"and the player is put outside")
	await away()
	# Win again and hold 20 minutes.
	clock(SUNDAY+800)
	hold_people()
	break_object("east")
	break_object("tower")
	await at_cell(Vector2i(33167,32779))
	check(war.claim().ok,"taken again")
	clock(SUNDAY+800+1199)
	check(war.running(),"19:59 held is not enough")
	clock(SUNDAY+800+1200)
	check(not war.running() and war.state.owner==WAR.PLAYER_SIDE and int(war.state.defended)==0 and not war.active(),"20 minutes held: the castle is the player's")
	check(world.field_map._closed_cells.is_empty() and war.objects.is_empty(),"the ground is as before")
	var file: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(file is Dictionary and file.get("ai_users",{}).get("kent_castle",{}).get("owner")=="player","the ownership is saved")
	# Already inside before the start.
	var before: Dictionary=war.state.duplicate(true)
	await at_cell(Vector2i(33128,32770))
	war.state=WAR.fresh()
	war.state.war=fight(WAR.KEEPER.id)
	war.mount()
	check(world.field_map.coordinates.to_source(world.player.global_position).x<33111.0,"who waited inside starts outside the closed gates")
	war.state.war={}
	war.unmount()
	war.state=before
	# Next Sunday: the owner defends.
	var next: int=SUNDAY+WEEKS
	clock(next-600)
	check(war.declare_problem().contains("성주"),"the owner does not declare")
	clock(next)
	check(war.running() and war.player_holds() and war.active(),"the owner's siege opens by itself")
	hold_people()
	clock(next+1800)
	check(not war.running() and war.state.owner==WAR.PLAYER_SIDE and int(war.state.defended)==1,"30 minutes kept: defended")
	# The owner in the game but not at the castle.
	await at_cell(Vector2i(33000,32600))
	clock(next+WEEKS)
	check(war.running() and not war.active(),"the owner stays elsewhere")
	clock(next+WEEKS+1800)
	check(not war.running() and war.state.owner==WAR.PLAYER_SIDE and int(war.state.defended)==1,"kept, but not counted as a defence")
	await at_cell(Vector2i(33105,32770))
	next+=WEEKS
	# A Sunday away does not lose the castle.
	clock(next+WEEKS+4000)
	check(not war.running() and war.state.owner==WAR.PLAYER_SIDE,"a Sunday away keeps the castle")
	# Nobody finishes a hold: whoever has the crown at the end.
	war.state=WAR.fresh()
	war.state.seen=next+WEEKS
	war.state.declared=next+2*WEEKS
	clock(next+2*WEEKS)
	hold_people()
	clock(next+2*WEEKS+1790)
	break_object("main")
	break_object("tower")
	await at_cell(Vector2i(33167,32779))
	check(war.claim().ok,"taken at the last moment")
	clock(next+2*WEEKS+3000)
	check(not war.running() and war.state.owner==WAR.PLAYER_SIDE and war.state.last.reason=="시간 종료","at 20:50 the holder of the crown wins")
	await panel()
	await window()
	world.queue_free()
	await process_frame

## What the phone's cooked bodies must hold, exactly (cooked_actor_store.gd).
func asked() -> void:
	for kind: Array in [["main",{"idle":3,"walk":3,"hit":2,"death":8}],["west",{"idle":3,"walk":3,"death":8}],["east",{"idle":3,"walk":3,"hit":2,"death":8}],["tower",{"idle":3,"walk":3,"hit":2,"death":8}]]:
		check(war.objects[kind[0]].source_m_view.selection_status.role_actions==kind[1],"%s asks for its declared actions: %s"%[kind[0],war.objects[kind[0]].source_m_view.selection_status.role_actions])
	check(war.flags[0].selection_status.role_actions=={"idle":3,"walk":3},"a flag only stands")

func side_of(side: String) -> Array:
	return world.ai_users.actors.values().filter(func(actor: Node) -> bool:return actor.get_meta(WAR.SIDE,"")==side)

func enemies_of() -> Array: return side_of("guard")

func fight(holder: String,since: int=SUNDAY) -> Dictionary:
	return {"start":SUNDAY,"ends":SUNDAY+3000,"since":since,"there":since,"holder":holder,"taken":holder==WAR.PLAYER_SIDE,"crown":false,"fought":true,"income":0,"hp":{"main":952,"west":428,"east":428,"tower":362}}

## From every camp an AI user finds its way, with its own short look ahead.
func routes(field: Object) -> void:
	var ally: Node=side_of("ally")[0]
	var stood: Vector2=ally.global_position
	var tower: Vector2=war.crown_point()
	field.path_search_limit_override=1024
	for camp: String in ["left","center","right"]:
		ally.global_position=field.coordinates.to_world(Vector2(RULES.data().places[camp]))
		var first: Vector2=war.way(ally,tower)
		check(first!=tower and not field.path(ally.global_position,first).is_empty(),"%s camp: a way to the broken gate"%camp)
		ally.global_position=first
		check(war.way(ally,tower)==tower and not field.path(first,tower).is_empty(),"%s camp: and on to the tower"%camp)
	field.path_search_limit_override=-1
	check(war._objective(ally)==war.objects.tower,"behind a broken gate the tower is next")
	ally.global_position=stood

func returning() -> void:
	var id: String=side_of("ally")[0].user_id
	world.ai_users._remove(world.ai_users.actors[id])
	war._battle(0.0)
	check(not world.ai_users.actors.has(id),"a fallen one is not back at once")
	world.ai_users.state.now_override+=WAR.RETURN_SECONDS
	war._battle(0.0)
	check(world.ai_users.actors.has(id),"but after 30 seconds")
	hold_people()

## The crown is not kept by leaving with it.
func away() -> void:
	var before: Dictionary=war.state.duplicate(true)
	war.unmount()
	var spot: Vector2=world.player.global_position
	world.player.global_position=world.field_map.coordinates.to_world(Vector2(33000,32600))
	war.state.war=fight(WAR.PLAYER_SIDE,SUNDAY+100)
	war.state.war.there=SUNDAY+100
	clock(SUNDAY+101)
	var bar: CanvasLayer=world.field_population.boss_hud
	bar.set_process(false)
	bar.title.text="시험 보스"
	bar.panel.show()
	await frames(2)
	war._strip.second.emit()
	await frames(2)
	check(not war._strip.get_global_rect().intersects(bar.panel.get_global_rect()),"the strip and a boss's HP bar stand apart: %s %s"%[war._strip.get_global_rect(),bar.panel.get_global_rect()])
	bar.panel.hide()
	bar.set_process(true)
	check(strip("KentWarAway").ends_with("남은 시간 2분 59초") and strip("KentWarStatus").contains("수호탑 "),"outside the castle the strip counts the three minutes: "+strip("KentWarStatus"))
	check(bar_words("Label")=="시험혈맹 켄트 성 점령 중" and bar_words("Label_Time")=="19:59" and not strip("KentWarStatus").contains("수호 중"),"the original time bar tells who holds the castle and how long: %s %s"%[bar_words("Label"),bar_words("Label_Time")])
	check(button_words(2156)=="48:19" and button_words(1764)=="진행 중","the original 공성전 button counts the siege: %s %s"%[button_words(2156),button_words(1764)])
	var name: String=STRIP.NEIGHBOURS.filter(func(panel: String) -> bool:return world.hud.get_node_or_null(panel)==null).front()
	var rival:=PanelContainer.new()
	rival.name=name
	world.hud.add_child(rival)
	check(not STRIP.room(world.hud),"%s takes the place of the bar"%name)
	war._strip.second.emit()
	check(bar_words("Label").is_empty() and strip("KentWarStatus").contains("시험혈맹 혈맹 수호 중 19분 59초"),"with another panel at its place the strip tells it: "+strip("KentWarStatus"))
	rival.free()
	clock(SUNDAY+100+WAR.AWAY_SECONDS)
	check(war.map_words().contains("진행 중") and war.map_words().contains("시험혈맹 혈맹이 지키고"),"the map's 공성전 tab tells it: "+war.map_words())
	check(war.player_holds(),"three minutes to come back")
	check(war.status().has("left") and WAR.new(world.ai_users).status().next==WEEKS-100-WAR.AWAY_SECONDS,"without a siege of one's own the next one is a week away")
	check(strip("KentWarAway")=="3분 안에 돌아오지 않으면 면류관을 빼앗깁니다 · 남은 시간 0분 00초","and the screen says so: "+strip("KentWarAway"))
	clock(SUNDAY+101+WAR.AWAY_SECONDS)
	check(war.running() and war.state.war.holder==WAR.KEEPER.id,"then the crown is lost")
	# Dead in the castle: the game stands still, the strip goes on.
	war.mounted=true
	war.state.war=fight(WAR.PLAYER_SIDE,SUNDAY+100)
	war.state.war.there=SUNDAY+100
	var life: int=world.hp
	world.hp=0
	world.ai_users.state.now_override=SUNDAY+160
	war._strip.second.emit()
	check(strip("KentWarAway").ends_with("남은 시간 2분 00초") and war._strip.z_index>4000,"dead in the castle: "+strip("KentWarAway"))
	world.hp=life
	war._strip.second.emit()
	check(strip("KentWarAway").is_empty(),"alive in the castle there is no danger")
	war.mounted=false
	war.state=before.duplicate(true)
	war.state.war=fight(WAR.PLAYER_SIDE,SUNDAY+100)
	clock(SUNDAY+86400)
	clock(SUNDAY+86401)
	check(not war.running() and war.state.owner==WAR.KEEPER.id,"nor by closing the game with it")
	war.state=before.duplicate(true)
	war.state.war=fight(WAR.PLAYER_SIDE,SUNDAY+100)
	war.state.war.there=SUNDAY+1250
	clock(SUNDAY+86400)
	check(not war.running() and war.state.owner==WAR.PLAYER_SIDE,"but one held almost to the end is won")
	check(war.hud_status().is_empty() and strip("KentWarStatus").is_empty(),"no strip without a siege")
	check(bar_words("Label").is_empty() and button_words(2156).is_empty(),"nor the original bar and button")
	var ended: Node2D=hud523().notice()
	check(ended!=null and ended.is_visible_in_tree() and all_words(ended)==["시험혈맹 혈맹이 켄트 성 공성전에 승리하였습니다."],"the original notice tells who won: %s"%[all_words(ended) if ended!=null else []])
	war.state=before
	world.player.global_position=spot
	clock(SUNDAY+701)
	hold_people()

func panel() -> void:
	world.ai_users.state.now_override=SUNDAY+5*WEEKS-1800
	war.state=WAR.fresh()
	war.state.seen=SUNDAY+4*WEEKS
	world.gold=50000
	world.hud.open_ai_users()
	await frames(4)
	var view: Node=world.hud.workspace.find_child("AiUserPanel",true,false)
	var button: Button=view.find_child("CastleDeclare",true,false) if view!=null else null
	if not check(button!=null,"the declaration button is on the AI 유저 window"):return
	button.pressed.emit()
	await frames(4)
	check(int(war.state.declared)==SUNDAY+5*WEEKS and world.gold==40000 and view.find_child("CastleWithdraw",true,false)!=null,"it declares, and offers to take it back")
	world.hud._close_workspace()

## The text of a line of the status strip ("" = not on the screen).
func strip(line: String) -> String:
	var label: Variant=world.hud.find_child(line,true,false)
	return label.text if label is Label and label.is_visible_in_tree() else ""

## The 공성전 tab of the original map: the castle's own picture and who stands where.
func siege_map() -> void:
	world.hud.toggle_map()
	await frames(6)
	var map: Node=world.hud.original_main_ui_controller._world_map
	var pressed: Dictionary=map._bindings.map_tab_pressed("Siege")
	var view: RefCounted=map.overview()
	if not check(pressed.get("overview",{}).get("ok",false) and view.mode=="Siege","the 공성전 tab opens its original view: %s"%[pressed]):
		world.hud.toggle_map()
		return
	check(view._sprite.texture.get_size()==Vector2(944,468) and all_words(view.scene())[0]==view.siege_texts()[0] and view.siege_texts()[0].begins_with("수성혈("),"켄트 성's picture and who holds it: %s"%[view.siege_texts()])
	# The picture shows the gate; its place in the game must lie on it.
	var gate: Vector2=view.siege_pixel(war.cell_point(RULES.data().objects.main.cell),view.siege_picture().info)
	check(gate.distance_to(Vector2(380,275))<40.0,"the gate lies on the drawn gate: %s"%gate)
	# An AI user stands anywhere around his camp, and beside the right one a few
	# places lie below the picture, where nobody can be marked. So everyone gets
	# a place on it; then one of the own side steps off it and back.
	var allies: Array=side_of("ally").filter(func(actor: Node) -> bool:return not actor.dead)
	var foes: Array=enemies_of().filter(func(actor: Node) -> bool:return not actor.dead)
	var stood: Dictionary={}
	for actor: Node in allies+foes:
		stood[actor]=actor.global_position
		actor.global_position=war.cell_point(RULES.data().places["center" if actor in allies else "tower"])
	view.refresh_siege()
	var sides: Array=dots(view)
	check(allies.size()==WAR.ALLIES and foes.size()==WAR.ENEMIES and sides.count("ally")==1+allies.size() and sides.count("foe")==foes.size() and sides.count("other")==war.guards.size(),"아군 and 적군 are marked, each one: %s"%[sides])
	var area:=Rect2(Vector2.ZERO,view._sprite.texture.get_size())
	var below: Vector2=war.cell_point(RULES.data().places.right)
	while area.has_point(view.siege_pixel(below,view.siege_picture().info)):below.y+=16.0
	allies[0].global_position=below
	view.refresh_siege()
	check(dots(view).count("ally")==allies.size() and dots(view).count("foe")==foes.size(),"one who stands off the picture has no mark: %s"%[dots(view)])
	allies[0].global_position=stood[allies[0]] if area.has_point(view.siege_pixel(stood[allies[0]],view.siege_picture().info)) else war.cell_point(RULES.data().places.center)
	view.refresh_siege()
	check(dots(view).count("ally")==1+allies.size(),"and has it again on the picture: %s"%[dots(view)])
	for actor: Node in stood:actor.global_position=stood[actor]
	view.toggle_dots("foe")
	check(not view._dot_nodes.any(func(dot: Sprite2D) -> bool:return dot.visible and dot.get_meta("siege_side")=="foe"),"적군 is turned off")
	view.toggle_dots("foe")
	map._bindings.map_tab_pressed("Aden")
	check(not view.is_open() and map._special_shortcut_scene.visible,"another tab closes it")
	world.hud.toggle_map()
	await frames(3)

## The side of every mark now on the picture.
func dots(view: RefCounted) -> Array:
	return view._dot_nodes.filter(func(dot: Sprite2D) -> bool:return dot.visible).map(func(dot: Sprite2D) -> String:return dot.get_meta("siege_side"))

func hud523() -> RefCounted: return world.hud.original_main_ui_controller.siege_hud()

func all_words(scene: Node) -> Array:
	return scene.find_children("*","",true,false).filter(func(part: Node) -> bool: return part.has_meta("source_text")).map(func(part: Node) -> String: return str(part.get_meta("source_text").original_options.text))

## A text of the original siege time bar ("" = not on the screen).
func bar_words(suffix: String) -> String:
	var scene: Node2D=hud523().bar()
	if scene==null or not scene.is_visible_in_tree():return ""
	var at: Dictionary=hud523().TREE.locate(scene,hud523()._bar_out,"Nd_Timebar/"+suffix)
	return str(at.player.source_nodes[at.offset].get_meta("source_text").original_options.text)

func button_words(offset: int) -> String:
	var scene: Node2D=hud523().button()
	return str(scene.source_nodes[offset].get_meta("source_text").original_options.text) if scene!=null and scene.is_visible_in_tree() else ""

# ------------------------------------------------------------------ the original window

func siege() -> RefCounted: return world.hud.original_main_ui_controller._feature_windows.siege

## The node of the shown page or its castle row; null = not shown.
func node_of(suffix: String) -> Node:
	var at: Dictionary=siege()._locate(siege()._scene,siege()._out,suffix)
	if not at.get("ok",false):return null
	var node: Variant=at.player.source_nodes.get(at.offset)
	return node if node is CanvasItem and node.is_visible_in_tree() else null

func words(suffix: String) -> String:
	var node: Node=node_of(suffix)
	return str(node.get_meta("source_text").original_options.text) if node!=null and node.has_meta("source_text") else ""

## A real touch on an original button.
func touch(suffix: String) -> bool:
	var node: Node=node_of(suffix)
	if node==null or not node.has_meta("source_button"):return false
	var area: Control=node.get_meta("source_button").get("_input_area")
	if area==null or not area.is_visible_in_tree():return false
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.pressed=pressed
		event.position=area.get_global_transform_with_canvas()*(area.size*0.5)
		root.push_input(event,true)
		await process_frame
	await frames(3)
	return true

func shown(_page: String) -> void: await frames(3)

## The castle row of the open page.
func row_words(suffix: String) -> String:
	var filled: Dictionary=siege().last_result.get("filled",{})
	if (filled.get("outs",[]) as Array).is_empty():return ""
	var at: Dictionary=siege()._locate(filled.scenes[0],filled.outs[0],suffix)
	var node: Variant=at.player.source_nodes.get(at.offset) if at.get("ok",false) else null
	return str(node.get_meta("source_text").original_options.text) if node is CanvasItem and node.is_visible_in_tree() else ""

## Accepts the original question box.
func accept(words_in: String) -> bool:
	var box: Variant=world.hud.find_child("TwilightConfirmation",true,false)
	if box==null:return false
	var said: String=str(box._body_label.original_options.text)
	if not check(said.contains(words_in),"it asks first: "+said):return false
	box._accept()
	await frames(3)
	return true

func window() -> void:
	var next: int=SUNDAY+6*WEEKS
	world.ai_users.state.now_override=next-1800
	war.state=WAR.fresh()
	war.state.seen=next-WEEKS
	world.gold=50000
	world.hud.open_siege523()
	await shown("move")
	if not check(siege().is_open(),"성 관리 opens the original siege window: %s"%[world.hud.original_main_ui_status.get("siege_window")]):return
	check(words("Time/Label")=="30분 00초" and words("Siege_Tap_Move/Cost/Label_Cost")=="3,000","the time to the siege and the price of a move: %s %s"%[words("Time/Label"),words("Siege_Tap_Move/Cost/Label_Cost")])
	check(node_of("Siege_Tap_Alliance")==null and node_of("Btn_SiegeWeapon_Off")==null and node_of("Btn_Move_Siege")==null,"no button without a feature behind it")
	check(row_words("Label_Title")=="켄트 성" and row_words("Nd_Clan/Label_Clan").contains("붉은 기사단"),"the castle and its owner: %s / %s"%[row_words("Label_Title"),row_words("Nd_Clan/Label_Clan")])
	check(await touch("Nd_Outside/Btn_Move_Left") and siege().is_open() and world.gold==50000,"no move before the siege")
	war._second=-1
	war.tick(0.0)
	check(button_words(1764)=="준비 중" and button_words(2156)=="30:00" and bar_words("Label").is_empty(),"the original 공성전 button counts the hour of declarations: %s"%button_words(2156))
	siege().close()
	hud523().button().get("_bindings")[296].activate.call()
	await shown("move")
	check(siege().is_open(),"and opens the window")
	# 선포: tab, page, question, and back.
	check(await touch("Btn_Mercenary_Off") and siege().page=="declare","the 선포 tab")
	await shown("declare")
	check(await touch("Panel_Proclaim/Btn_Normal") and siege().page=="proclaim","공성 선포 opens its own page")
	await shown("proclaim")
	check(words("Cost/Label_Cost")=="10,000" and node_of("Btn_Cancel")==null,"the price, and nothing to take back yet: "+words("Cost/Label_Cost"))
	check(await touch("Btn_Proclaim") and await accept("켄트 성"),"공성 선포 is asked")
	check(int(war.state.declared)==next and world.gold==40000 and node_of("Btn_Proclaim")==null,"declared from the original window")
	await shown("proclaimed")
	check(await touch("Btn_Cancel") and await accept("켄트 성") and int(war.state.declared)==0 and world.gold==50000,"and taken back")
	check(await touch("Btn_Proclaim") and await accept("켄트 성"),"declared again")
	check(preload("res://scripts/ui/back_key.gd")._inner(world.hud.original_main_ui_controller,"siege",siege()) and siege().page=="declare" and siege().is_open(),"the back key leaves the page, not the window")
	check(await touch("Panel_Proclaim/Btn_Normal") and await touch("Btn_Close") and siege().page=="declare" and siege().is_open(),"닫기 leads back to the siege window")
	# The siege: the shown page follows it, and the crown is taken here.
	check(await touch("Btn_Move_Off") and siege().page=="move","the 성 이동 tab")
	await at_cell(Vector2i(33105,32770))
	clock(next)
	siege()._second()
	hold_people()
	check(words("Time/Label")=="50분 00초" and row_words("Nd_Clan/Label_Clan").contains("붉은 기사단"),"the running siege: "+words("Time/Label"))
	world.ai_users.state.now_override=next+5
	siege()._second()
	check(words("Time/Label")=="49분 55초","its clock runs: "+words("Time/Label"))
	break_object("main")
	break_object("tower")
	await at_cell(Vector2i(33167,32779))
	world.equipped_catalog["변신"]={"name":"시험 변신"}
	siege()._second()
	await shown("crown")
	check(await touch("Btn_Move_Siege") and siege().is_open() and not war.player_holds(),"a transformed player is told why not")
	world.equipped_catalog.erase("변신")
	check(words("Btn_Move_Siege/Label")=="면류관 획득" and node_of("Nd_Outside/Btn_Move_Left")==null,"beside the fallen tower the window offers the crown: "+words("Btn_Move_Siege/Label"))
	check(await touch("Btn_Move_Siege") and war.player_holds() and not siege().is_open(),"the crown is taken from the window")
	stand()
	hold_people()
	world.hud.open_siege523()
	await shown("holder")
	check(words("Nd_Inside/Btn_Move_Left/Label")=="성문 안쪽" and words("Nd_Inside/Btn_Move_Right/Label")=="수호탑" and node_of("Nd_Inside/Btn_Move_Center")==null and node_of("Nd_Outside/Btn_Move_Left")==null,"the holder moves inside")
	var gold: int=world.gold
	var income: int=int(war.state.war.income)
	check(await touch("Nd_Inside/Btn_Move_Left"),"성문 안쪽 is touched")
	for _i: int in 1800:
		if world.gold!=gold and not world.player.movement_locked:break
		await process_frame
	var cell: Vector2i=war.player_cell()
	check(world.gold==gold-3000 and (cell-(RULES.data().places.gate as Vector2i)).length()<=6.0 and not siege().is_open(),"moved for 3,000: %s"%[cell])
	check(int(war.state.war.income)==income+3000,"the fee is 전쟁 수입")
	var file: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
	check(file is Dictionary and int(file.gold)==world.gold and int(file.ai_users.kent_castle.war.income)==income+3000,"saved with the arrival, both")
	world.hud._close_workspace()
