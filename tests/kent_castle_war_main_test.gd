extends SceneTree
## 켄트 성 공성전 stage 1 on actual Main and the original 아덴 ground: the
## calendar, the declaration, a full siege won by the player, the defence of the
## following Sunday, a missed Sunday, saving in the middle, and the people on
## screen. The clock and the hits are driven by the test; places, objects,
## bodies, walls and rules are the game's own.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const RULES=preload("res://scripts/siege523/kent_rules.gd")
const WAR=preload("res://scripts/siege523/kent_war.gd")
## Sunday 2026-12-27 20:00 KST.
const SUNDAY: int=1798369200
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
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else: check(not "--kent-castle" in OS.get_cmdline_user_args(),"the original pack is required")
	print("KENT_CASTLE_WAR_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},installed,"켄트 성 공성전 on actual Main")))
	quit(0 if failures.is_empty() else 1)

func calendar() -> void:
	check(Time.get_datetime_dict_from_unix_time(SUNDAY+9*3600).weekday==0 and Time.get_datetime_dict_from_unix_time(SUNDAY+9*3600).hour==20,"the fixture is a Sunday 20:00 KST")
	for at: int in [SUNDAY-3600,SUNDAY-1,SUNDAY,SUNDAY+2999,SUNDAY+3000,SUNDAY+7*86400-3601]:check(RULES.start_of(at)==SUNDAY,"%d belongs to its Sunday"%(at-SUNDAY))
	check(RULES.start_of(SUNDAY-3601)==SUNDAY-RULES.WEEK,"before 19:00 it is still last Sunday's week")
	check(RULES.phase(SUNDAY-3600)=="prepare" and RULES.phase(SUNDAY-3601)=="none" and RULES.phase(SUNDAY)=="war" and RULES.phase(SUNDAY+2999)=="war" and RULES.phase(SUNDAY+3000)=="none","19:00 declare, 20:00 siege, 20:50 over")
	check(RULES.next_start(SUNDAY+3000)==SUNDAY+RULES.WEEK and RULES.next_start(SUNDAY-86400)==SUNDAY,"the next siege is the next Sunday")

func clock(at: int) -> void:
	world.ai_users.state.now_override=at
	war._second=-1
	war.tick(0.0)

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
	war.state.seen=SUNDAY-RULES.WEEK
	# The start, away from the castle.
	clock(SUNDAY)
	if not check(war.running() and not war.active() and int(war.state.war.ends)==SUNDAY+3000,"it starts at 20:00 wherever the player is"):return
	var travelled: Dictionary=await war.travel("center")
	await frames(20)
	world.player.set_physics_process(false)
	check(travelled.ok and world.gold==37000,"to the middle camp for 3,000: "+str(travelled.reason))
	check(not (await war.travel("tower")).ok and world.gold==37000,"not into a castle that is not held")
	war._second=-1
	war.tick(0.0)
	if not check(war.active(),"the siege stands on the ground"):return
	hold_people()
	await frames(10)
	var field: Object=world.field_map
	var o: Vector2i=field.coordinates.origin
	for kind: String in ["main","west","east","tower"]:
		var object: Node=war.objects[kind]
		check(is_instance_valid(object.source_m_view) and object.source_m_view.visible,"%s has its original body: %s"%[kind,object.source_m_view.selection_status.get("reason","") if is_instance_valid(object.source_m_view) else "none"])
	check(war.flags.size()==10 and war.guards.size()==2 and war.guards.all(func(guard: Node) -> bool:return is_instance_valid(guard.source_m_view)),"ten flags and two 근위병 of the original posts")
	check(war.guards.all(func(guard: Node) -> bool:return guard.source_m_view.selection_status.has("death_unavailable") and guard.source_m_view.selection_status.role_actions.has("attack")),"only the 근위병's undecodable falling file is left out")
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
	break_object("main")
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
	hold_people()
	await frames(5)
	if not check(crown.ok and war.player_holds() and war.active(),"the crown is taken: "+str(crown.reason)):return
	check(int(war.state.war.hp.main)==952 and int(war.state.war.hp.tower)==362 and not field._cell_allowed(Vector2i(33111,32770)-o),"gates and tower stand again")
	var enemies: Array=world.ai_users.actors.values().filter(func(actor: Node) -> bool:return actor.get_meta(WAR.SIDE,"")=="guard")
	check(enemies.all(func(actor: Node) -> bool:return field.coordinates.to_source(actor.global_position).x<33111.0),"the others are outside")
	war.objects.tower.take_damage(9999,false,"melee")
	check(int(war.objects.tower.hp)==362,"the holder does not strike the own tower")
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
	check(war.state.war.holder==WAR.KEEPER.id and int(war.state.war.since)==SUNDAY+700,"the other side can take it back")
	check(world.field_map.coordinates.to_source(world.player.global_position).x<33111.0,"and the player is put outside")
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
	# Next Sunday: the owner defends.
	var next: int=SUNDAY+RULES.WEEK
	clock(next-600)
	check(war.declare_problem().contains("성주"),"the owner does not declare")
	clock(next)
	check(war.running() and war.player_holds() and war.active(),"the owner's siege opens by itself")
	hold_people()
	clock(next+1800)
	check(not war.running() and war.state.owner==WAR.PLAYER_SIDE and int(war.state.defended)==1,"30 minutes kept: defended")
	# The owner in the game but not at the castle.
	await at_cell(Vector2i(33000,32600))
	clock(next+RULES.WEEK)
	check(war.running() and not war.active(),"the owner stays elsewhere")
	clock(next+RULES.WEEK+1800)
	check(not war.running() and war.state.owner==WAR.PLAYER_SIDE and int(war.state.defended)==1,"kept, but not counted as a defence")
	await at_cell(Vector2i(33105,32770))
	next+=RULES.WEEK
	# A Sunday away does not lose the castle.
	clock(next+RULES.WEEK+4000)
	check(not war.running() and war.state.owner==WAR.PLAYER_SIDE,"a Sunday away keeps the castle")
	# Nobody finishes a hold: whoever has the crown at the end.
	war.state=WAR.fresh()
	war.state.seen=next+RULES.WEEK
	war.state.declared=next+2*RULES.WEEK
	clock(next+2*RULES.WEEK)
	hold_people()
	clock(next+2*RULES.WEEK+1790)
	break_object("main")
	break_object("tower")
	await at_cell(Vector2i(33167,32779))
	check(war.claim().ok,"taken at the last moment")
	clock(next+2*RULES.WEEK+3000)
	check(not war.running() and war.state.owner==WAR.PLAYER_SIDE and war.state.last.reason=="시간 종료","at 20:50 the holder of the crown wins")
	await panel()
	world.queue_free()
	await process_frame

func enemies_of() -> Array:
	return world.ai_users.actors.values().filter(func(actor: Node) -> bool:return actor.get_meta(WAR.SIDE,"")=="guard")

func panel() -> void:
	world.ai_users.state.now_override=SUNDAY+5*RULES.WEEK-1800
	war.state=WAR.fresh()
	war.state.seen=SUNDAY+4*RULES.WEEK
	world.gold=50000
	world.hud.open_ai_users()
	await frames(4)
	var view: Node=world.hud.workspace.find_child("AiUserPanel",true,false)
	var button: Button=view.find_child("CastleDeclare",true,false) if view!=null else null
	if not check(button!=null,"the declaration button is on the AI 유저 window"):return
	button.pressed.emit()
	await frames(4)
	check(int(war.state.declared)==SUNDAY+5*RULES.WEEK and world.gold==40000 and view.find_child("CastleWithdraw",true,false)!=null,"it declares, and offers to take it back")
	world.hud._close_workspace()
