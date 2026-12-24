extends SceneTree
## User report 2026-12-23: "보스들 가끔 가만히 멈춰". Two causes.
## 1. A route through a cell corner misses it by a hair and the map refuses the
##    step. The next route search turned the boss back to the middle of its cell
##    before its stuck time was reached: it paced 12 px on the spot for good
##    (523.2064, 상아탑 7층: 18 of 24 chases; 523.1896, before the S32 edges: 0).
## 2. The route search is bounded (PATH_SEARCH_NODES). Around walls it came back
##    empty every 0.65 s and the boss stood there: on its way home, behind a wall
##    from the player, and answering an AI user, however long it was hit.
## Fixture part (always): the decisions around a refused step and around a route
## that is missing, long or impossible. Main part (original pack): a real boss of
## 오만의 탑 chases from its home to places all around it; every stretch on the
## spot is measured step by step and it must strike in about its walking time.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const MONSTER=preload("res://scenes/Monster.tscn")
const LAND: int=22812
const NPC: int=17172
## A hostile boss may think this long; before the fix it stood for good.
const MAX_STILL: float=3.0
const CHASES_PER_RING: int=4
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var places: Array=[]

class Field extends RefCounted:
	var data: Dictionary={}
	var path_search_limit_override: int=-1
	var clear: bool=false
	var near_route:=PackedVector2Array()
	var long_route:=PackedVector2Array()
	var slices: int=3
	var searches: int=0
	var steps: int=0
	func line_clear(_a: Vector2,_b: Vector2) -> bool:return clear
	func hunt_path_step(_a: Vector2,_b: Vector2,work: Dictionary={}) -> Dictionary:
		steps+=1
		var done: int=int(work.get("done",0))+1
		return {"pending":true,"work":{"done":done}} if done<slices else {"pending":false,"path":long_route}
## 20 px cells; the cell right of the start is shut, so its corner is refused.
class CornerField extends OriginalPlayableField:
	func world_to_cell(p: Vector2) -> Vector2i:return Vector2i((p/20.0).floor())
	func cell_to_world(c: Vector2i) -> Vector2:return Vector2(c)*20.0+Vector2(10,10)
	func line_clear(a: Vector2,b: Vector2) -> bool:
		var from: Vector2i=world_to_cell(a)
		var to: Vector2i=world_to_cell(b)
		return to!=Vector2i(1,0) and (from==to or absi(from.x-to.x)+absi(from.y-to.y)==1)
class PlainField extends RefCounted:
	var data: Dictionary={}
	func line_clear(_a: Vector2,_b: Vector2) -> bool:return false
class Host extends Node2D:
	var field_map: Object
	func constrain_original_motion(actor: CharacterBody2D) -> void:
		actor.velocity=Vector2.ZERO
	func find_world_path(_a: Vector2,_b: Vector2) -> PackedVector2Array:
		if field_map is Field:
			field_map.searches+=1
			return field_map.near_route
		return PackedVector2Array()
## A floor of 48x24 diamond cells with real searches; `shut` cells are walls.
class FloorField extends OriginalPlayableField:
	var shut: Dictionary={}
	var searches: int=0
	func _init(size: Vector2i) -> void:
		coordinates.configure([0,0],[size.x,size.y],{})
		width=size.x
		height=size.y
	func wall(box: Rect2i) -> void:
		for y: int in range(box.position.y,box.end.y):
			for x: int in range(box.position.x,box.end.x): shut[Vector2i(x,y)]=true
	func value_at(cell: Vector2i,_mask: bool=false) -> int:
		return 0 if not in_bounds(cell) or shut.has(cell) else 255
	func can_step(cell: Vector2i,heading: int) -> bool:
		var step: Vector2i=DIRECTIONS[heading]
		return value_at(cell)!=0 and value_at(cell+step)!=0 and value_at(cell+Vector2i(step.x,0))!=0 and value_at(cell+Vector2i(0,step.y))!=0
	func _new_path_navigator() -> OriginalSourceNavigation:
		searches+=1
		return super._new_path_navigator()
class WalkHost extends Host:
	func constrain_original_motion(actor: CharacterBody2D) -> void:
		if not field_map.line_clear(actor.global_position,actor.global_position+actor.velocity/60.0): actor.velocity=Vector2.ZERO
	func find_world_path(a: Vector2,b: Vector2) -> PackedVector2Array:
		return field_map.path(a,b)
class Foe extends Node2D:
	var dead: bool=false

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("BOSS_ROUTE_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	await fixture()
	var installed: bool=PROFILE.pack_configured()
	if installed: await play()
	print("BOSS_ROUTE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"a boss behind walls on actual Main")))
	quit(0 if failures.is_empty() else 1)

func fixture() -> void:
	var host:=Host.new()
	root.add_child(host)
	var field:=Field.new()
	host.field_map=field
	var boss: TwilightMonster=MONSTER.instantiate()
	host.add_child(boss)
	boss.set_physics_process(false)
	boss.world_controller=host
	var player: Node2D=load("res://scenes/Player.tscn").instantiate()
	player.process_mode=Node.PROCESS_MODE_DISABLED
	host.add_child(player)
	boss.target_player=player
	boss.field_boss_presentation=true
	var goal:=Vector2(600,0)
	player.global_position=goal
	field.long_route=PackedVector2Array([Vector2(0,300),Vector2(600,300),goal])
	boss.repath_cooldown=0.0
	boss._chase_player(0.03)
	check(field.searches==1 and not boss._long_search.is_empty() and not boss.returning_home,"a boss without a near route starts the long search")
	for _i: int in 40:
		await physics_frame
		boss._chase_player(0.03)
		if boss._long_route: break
	check(field.searches==1 and field.steps==field.slices,"the failed search is carried on, not repeated: %d searches, %d slices"%[field.searches,field.steps])
	check(boss._long_route and boss.path==field.long_route,"the long route is taken")
	boss.repath_cooldown=0.0
	boss._chase_player(0.03)
	check(field.searches==2 and boss.path==field.long_route and boss._long_search.is_empty(),"a later failed near search leaves the boss on its long route")
	field.near_route=PackedVector2Array([goal])
	boss.repath_cooldown=0.0
	boss._chase_player(0.03)
	check(boss.path==field.near_route and not boss._long_route,"a near route replaces it")
	# One slice per LONG_SEARCH_STEP_GAP physics steps.
	field.near_route=PackedVector2Array()
	field.slices=1000
	field.steps=0
	boss.path=PackedVector2Array(); boss.path_index=0
	boss.repath_cooldown=0.0
	var first: int=Engine.get_physics_frames()
	for _i: int in 40:
		await physics_frame
		for _again: int in 3: boss._chase_player(0.03)
	var frames: int=Engine.get_physics_frames()-first
	check(field.steps>0 and field.steps<=frames/boss.LONG_SEARCH_STEP_GAP+1,"the long search is spread: %d slices in %d steps"%[field.steps,frames])
	# No route at all.
	field.slices=1
	field.long_route=PackedVector2Array()
	boss._forget_routes()
	boss.home_position=Vector2(0,900)
	boss.aggro_remaining=10.0
	await missing(boss,boss._chase_player,func() -> bool:return boss.returning_home)
	check(boss.returning_home and boss.aggro_remaining==0.0,"a boss that cannot reach the player goes home")
	await missing(boss,boss._walk_home,func() -> bool:return not boss.returning_home)
	check(not boss.returning_home and boss.home_blocked_remaining>0.0,"a boss that cannot get home fights on where it is")
	var foe:=Foe.new()
	host.add_child(foe)
	foe.global_position=goal
	boss._forget_routes()
	boss.ai_user_foe=foe
	await missing(boss,boss._tick_ai_user_foe,func() -> bool:return boss.foe_blocked_remaining>0.0)
	check(boss.foe_blocked_remaining>0.0 and not boss._tick_ai_user_foe(0.03),"an AI user out of reach leaves the player to the boss")
	# A miss left by another walk, e.g. a ranged boss stepping back, is not its own.
	boss._forget_routes()
	boss.ai_user_foe=null
	boss.returning_home=false
	field.near_route=PackedVector2Array([goal])
	boss.repath_cooldown=0.0
	boss.route_failed=true
	boss._chase_player(0.03)
	check(not boss.returning_home,"a miss left by a step back does not send the boss home")
	field.near_route=PackedVector2Array()
	# Ordinary monsters get no long search.
	boss.field_boss_presentation=false
	boss._forget_routes()
	boss.returning_home=true
	field.steps=0
	boss.repath_cooldown=0.0
	boss._walk_home(0.03)
	check(field.steps==0 and not boss.returning_home,"an ordinary monster without a way home fights on")
	# Nor does it repeat a failed search for the same goal at once.
	boss._forget_routes()
	field.searches=0
	for _i: int in 4:
		boss.repath_cooldown=0.0
		boss._chase_player(0.03)
	check(field.searches==1,"a failed search waits before it is repeated: %d"%field.searches)
	player.global_position=goal+Vector2(200,0)
	boss.repath_cooldown=0.0
	boss._chase_player(0.03)
	check(field.searches==2,"a goal that moved is searched at once")
	host.field_map=PlainField.new()
	boss.field_boss_presentation=true
	boss._forget_routes()
	boss.returning_home=true
	boss.repath_cooldown=0.0
	boss._walk_home(0.03)
	check(not boss.returning_home,"a field without a sliced search still decides")
	refused_corner(host,boss)
	host.queue_free()
	await far_goal()
	await process_frame

## A diagonal step the map refuses: the boss goes round over the open side cell
## well before the next route search, which would turn it back.
func refused_corner(host: Host,boss: TwilightMonster) -> void:
	var field:=CornerField.new()
	host.field_map=field
	boss._forget_routes()
	boss.returning_home=false
	boss.global_position=Vector2(18,18)
	boss.path=PackedVector2Array([Vector2(30,30),Vector2(90,30)])
	boss.path_index=0
	boss.path_stuck_elapsed=0.0
	boss.repath_cooldown=0.4
	var waited: float=0.0
	while boss.path.size()<3 and waited<0.4:
		boss.repath_cooldown=0.4
		boss._move_toward(Vector2(90,30),1.0/30.0)
		boss.global_position=Vector2(18,18)
		waited+=1.0/30.0
	check(boss.path.size()==3 and boss.path[0]==Vector2(10,30),"a refused corner step goes round over the open cell after %.2f s: %s"%[waited,boss.path])
	check(boss.repath_cooldown>=0.6,"no new search turns it back on the way")
	# The same on a stroll, without a fight.
	boss.path=PackedVector2Array([Vector2(30,30),Vector2(90,30)])
	boss.path_index=0
	boss.path_stuck_elapsed=0.0
	boss.roam_clock=5.0
	waited=0.0
	while boss.path.size()<3 and waited<1.0:
		boss._roam_field(1.0/30.0)
		boss.global_position=Vector2(18,18)
		waited+=1.0/30.0
	check(boss.path.size()==3 and boss.path[0]==Vector2(10,30),"a stroll goes round a refused corner too, after %.2f s: %s"%[waited,boss.path])

## Walks an ordinary monster for `seconds` as its own physics step does.
func walk(monster: TwilightMonster,act: Callable,seconds: float,until: Callable) -> Dictionary:
	var dt: float=1.0/60.0
	var walked: float=0.0
	var turns: int=0
	var heading:=Vector2.ZERO
	var steps: int=int(seconds*60.0)
	for i: int in steps:
		if i%8==0: await physics_frame
		monster.repath_cooldown-=dt
		monster._missing_wait=maxf(0.0,monster._missing_wait-dt)
		var before: Vector2=monster.global_position
		act.call(dt)
		var moved: Vector2=monster.global_position-before
		walked+=moved.length()
		if moved.length()>0.1:
			if heading.dot(moved)<-0.7*heading.length()*moved.length(): turns+=1
			heading=moved
		if until.call(): return {"seconds":snappedf(i*dt,0.1),"walked":int(walked),"turns":turns,"done":true}
	return {"seconds":seconds,"walked":int(walked),"turns":turns,"done":false}

## An ordinary monster whose way round is past the bounded search walks to the
## nearest cell it reached and on from there; in a dead end it stands still.
func far_goal() -> void:
	var host:=WalkHost.new()
	root.add_child(host)
	var monster: TwilightMonster=MONSTER.instantiate()
	host.add_child(monster)
	monster.set_physics_process(false)
	monster.world_controller=host
	monster.move_speed=140.0
	var player: Node2D=load("res://scenes/Player.tscn").instantiate()
	player.process_mode=Node.PROCESS_MODE_DISABLED
	host.add_child(player)
	monster.target_player=player
	var never: Callable=func() -> bool:return false
	# A wall between them, open only far to one side.
	var field:=FloorField.new(Vector2i(90,90))
	host.field_map=field
	field.wall(Rect2i(0,40,70,2))
	var home: Vector2=field.cell_to_world(Vector2i(38,30))
	var goal: Vector2=field.cell_to_world(Vector2i(38,50))
	field.path_search_limit_override=TwilightMonster.PATH_SEARCH_NODES
	check(field.path(home,goal).is_empty(),"the bounded search does not find the far way")
	field.path_search_limit_override=-1
	check(not field.path(home,goal).is_empty(),"a way exists")
	var same: Dictionary=monster.NEAREST_ROUTE.search(field,home,goal,8192)
	check(same.path==field.path(home,goal) and same.nearest.is_empty(),"its search gives the field's own way")
	same=monster.NEAREST_ROUTE.search(field,home,goal,TwilightMonster.PATH_SEARCH_NODES)
	check(same.path.is_empty() and same.nearest[0]==field.world_to_cell(home) and same.nearest.size()>3,"without a result it says how far it came")
	monster.global_position=home
	monster.home_position=home
	player.global_position=goal
	var result: Dictionary=await walk(monster,monster._chase_player,8.0,never)
	check(monster.global_position.distance_to(goal)<home.distance_to(goal)-100.0,"it walks to the nearest cell it can reach: %s"%result)
	# It has reached the wall: the way round leads away from the player.
	field.searches=0
	result=await walk(monster,monster._chase_player,12.0,never)
	check(result.walked<=2 and result.turns==0,"in front of the wall it stands still: %s"%result)
	check(field.searches<=5,"and searches at most every 3 s: %d"%field.searches)
	result=await walk(monster,monster._walk_home,20.0,func() -> bool:return monster.global_position.distance_to(home)<30.0)
	check(result.done,"it walks home again: %s"%result)
	# A route is walked on while its goal stays put, and not after another walk.
	monster._forget_routes()
	field.searches=0
	monster.global_position=home
	monster.path=PackedVector2Array(); monster.path_index=0; monster.repath_cooldown=0.0
	goal=field.cell_to_world(Vector2i(58,32))
	field.wall(Rect2i(50,22,2,18))
	player.global_position=goal
	result=await walk(monster,monster._chase_player,12.0,func() -> bool:return monster.global_position.distance_to(goal)<40.0)
	check(result.done and field.searches==1 and result.turns==0,"one search leads to a goal that stays: %d searches, %s"%[field.searches,result])
	monster.roam_clock=5.0
	monster._route_goal=home
	monster.path=PackedVector2Array([goal]); monster.path_index=0
	monster.global_position=home+Vector2(0,60)
	monster.repath_cooldown=0.0
	field.searches=0
	monster._chase_player(1.0/60.0)
	check(monster._route_goal!=home,"a route for another goal is not walked on")
	# A route point is left only by a line the map allows.
	field=FloorField.new(Vector2i(20,20))
	host.field_map=field
	field.wall(Rect2i(11,10,1,1))
	var middle: Vector2=field.cell_to_world(Vector2i(10,10))
	monster.path=PackedVector2Array([middle,field.cell_to_world(Vector2i(10,11)),field.cell_to_world(Vector2i(11,11))])
	monster.path_index=0
	monster.global_position=middle+Vector2(5,0)
	monster._pass_route_points()
	check(monster.path_index==1,"a point is passed 5 px off when the next one is in line: %d"%monster.path_index)
	monster.path=PackedVector2Array([middle,field.cell_to_world(Vector2i(11,11))])
	monster.path_index=0
	monster._pass_route_points()
	check(monster.path_index==0,"not when a wall stands between")
	monster.global_position=middle
	monster._pass_route_points()
	check(monster.path_index==1,"its middle always counts as reached")
	# A pocket open towards the monster, closed towards the player.
	field=FloorField.new(Vector2i(90,90))
	host.field_map=field
	field.wall(Rect2i(20,44,41,2)); field.wall(Rect2i(20,20,2,26)); field.wall(Rect2i(59,20,2,26))
	monster._forget_routes()
	monster.path=PackedVector2Array(); monster.path_index=0; monster.repath_cooldown=0.0
	home=field.cell_to_world(Vector2i(40,24))
	goal=field.cell_to_world(Vector2i(40,52))
	monster.global_position=home
	player.global_position=goal
	await walk(monster,monster._chase_player,12.0,never)
	check(monster.global_position.distance_to(goal)<home.distance_to(goal)-100.0,"it walks into the pocket")
	result=await walk(monster,monster._chase_player,20.0,never)
	check(result.walked<=2 and result.turns==0,"at its end it stands and does not pace: %s"%result)
	# The player moves about behind the wall.
	var clock: Array=[0.0]
	result=await walk(monster,func(dt: float) -> void:
		clock[0]+=dt
		player.global_position=goal+Vector2(48,24)*sin(clock[0]*2.0)
		monster._chase_player(dt),20.0,never)
	check(result.turns<=2,"a player pacing behind the wall does not make it pace: %s"%result)
	# Where the nearest cell brings a way within the search, it arrives.
	home=field.cell_to_world(Vector2i(38,10))
	goal=field.cell_to_world(Vector2i(38,50))
	for reach: int in range(44,70):
		field=FloorField.new(Vector2i(90,90))
		field.wall(Rect2i(0,40,reach,2))
		field.path_search_limit_override=TwilightMonster.PATH_SEARCH_NODES
		if field.path(home,goal).is_empty(): break
	check(field.path(home,goal).is_empty(),"the bounded search does not find the way round")
	field.path_search_limit_override=-1
	host.field_map=field
	monster._forget_routes()
	monster.path=PackedVector2Array(); monster.path_index=0; monster.repath_cooldown=0.0
	monster.global_position=home
	player.global_position=goal
	var length: float=walk_length(home,field.path(home,goal))
	result=await walk(monster,monster._chase_player,length/monster.move_speed*1.6+4.0,func() -> bool:return monster.global_position.distance_to(goal)<40.0)
	check(result.done,"it reaches a player past the bounded search: %s, %d px"%[result,int(length)])
	evidence.far=result
	# A boss keeps its own long search.
	monster.field_boss_presentation=true
	monster._forget_routes()
	monster.path=PackedVector2Array(); monster.repath_cooldown=0.0
	monster.global_position=home
	monster._nearest_cells.clear()
	monster._chase_player(1.0/60.0)
	check(not monster._nearest_walk and monster._nearest_cells.is_empty(),"a boss does not use the nearest cell")
	host.queue_free()
	await process_frame

func missing(boss: TwilightMonster,act: Callable,done: Callable) -> void:
	boss.path=PackedVector2Array(); boss.path_index=0; boss.repath_cooldown=0.0
	for _i: int in 20:
		await physics_frame
		act.call(0.03)
		if done.call(): return

## The place around its home from which the bounded search fails both ways
## although a route exists.
func blocked_spot(boss: TwilightMonster,rings: Array) -> Vector2:
	var field: Object=world.field_map
	for ring: int in rings:
		for i: int in 72:
			var p: Vector2=boss.home_position+Vector2.RIGHT.rotated(TAU*float(i)/72.0)*float(ring)
			if not field.walkable(p) or not field.point_clear(p) or field.is_safe(p) or field.line_clear(p,boss.home_position): continue
			if field.path(p,boss.home_position).is_empty() or field.path(boss.home_position,p).is_empty(): continue
			field.path_search_limit_override=TwilightMonster.PATH_SEARCH_NODES
			var fails: bool=field.path(p,boss.home_position).is_empty() and field.path(boss.home_position,p).is_empty()
			field.path_search_limit_override=-1
			if fails: return p
	return Vector2.INF

## Moves the player as the game's own jumps do; without the camera reset the
## view slides across the void between floors and the original map closes.
func jump(p: Vector2) -> void:
	world.player.global_position=p
	world.player.camera.reset_smoothing()
	world.refresh_map_after_jump()

func beside(boss: TwilightMonster,distance: float) -> void:
	for i: int in 48:
		var p: Vector2=boss.global_position+Vector2.RIGHT.rotated(TAU*float(i)/48.0)*distance
		if world.field_map.walkable(p) and world._has_line_of_sight_world(boss.global_position,p):
			jump(p)
			return

func start(boss: TwilightMonster,at: Vector2) -> void:
	boss.global_position=at
	boss.returning_home=false
	boss.ai_user_foe=null
	boss._forget_routes()
	boss.motion.cancel_attack()
	boss.attack_cooldown=1.0
	boss.path_stuck_elapsed=0.0
	boss.path=PackedVector2Array(); boss.path_index=0; boss.repath_cooldown=0.0

## Steps the fight and returns the longest stretch spent on one spot (within
## 30 px, so pacing to and fro counts) without a strike.
func fight(boss: TwilightMonster,seconds: float,until: Callable) -> Dictionary:
	var still: float=0.0
	var worst: float=0.0
	var spot: Vector2=boss.global_position
	var sequence: int=boss.motion.sequence
	var strikes: int=0
	var steps: int=0
	for i: int in int(seconds*60.0):
		await physics_frame
		steps+=1
		world.hp=100000
		boss.hp=boss.max_hp
		if i%40==0: boss.take_damage(1)
		if boss.motion.sequence!=sequence: sequence=boss.motion.sequence; strikes+=1
		if boss.motion.active or boss.global_position.distance_to(spot)>30.0: spot=boss.global_position; still=0.0
		else: still+=1.0/60.0
		worst=maxf(worst,still)
		if until.call(): break
	return {"still":snappedf(worst,0.1),"strikes":strikes,"seconds":steps/60}

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"): return
	await QA.wait_for_aden_source(self,world)
	world.level=99
	var entered: Dictionary={}
	for territory: Dictionary in DEF.related("Territories","LandID",LAND):
		if DEF.related("NpcSpawnPackTerritory","TerritoriesID",int(territory.ID)).is_empty(): continue
		entered=await world.content523_enter_land_loading(LAND,[int(territory.StartX),int(territory.StartY),int(territory.EndX),int(territory.EndY)],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE,{"gold":world.gold})
		if entered.get("ok",false): break
	if not check(entered.get("ok",false),"Land %d entered: %s"%[LAND,entered.get("reason","")]): return
	for _i: int in 20: await process_frame
	var boss: TwilightMonster=await bring()
	if not check(is_instance_valid(boss) and boss.shows_boss_marker(),"boss %d stands on its floor"%NPC): return
	world.set_process(false)
	# AI users would hit the boss and draw it to themselves.
	world.ai_users.clear_actors()
	# Four times the speed with the same 1/60 s step.
	Engine.physics_ticks_per_second=240
	Engine.max_physics_steps_per_frame=64
	Engine.time_scale=4.0
	await chases(boss)
	await missing_routes(boss)
	boss.set_physics_process(false)
	await ordinary_far()
	Engine.time_scale=1.0
	Engine.physics_ticks_per_second=60
	world.queue_free()
	await process_frame

## From its home to places behind walls all around it.
func chases(boss: TwilightMonster) -> void:
	var field: Object=world.field_map
	var home: Vector2=boss.home_position
	var rows: Array=[]
	for ring: int in [450,600,750]:
		var started: int=0
		for i: int in 12:
			if started>=CHASES_PER_RING: break
			var p: Vector2=home+Vector2.RIGHT.rotated(TAU*(float(i)+0.3)/12.0)*float(ring)
			if not field.walkable(p) or field.is_safe(p) or field.line_clear(p,home): continue
			var route: PackedVector2Array=field.path(home,p)
			if route.is_empty(): continue
			var length: float=0.0
			var at: Vector2=home
			var pursued: bool=true
			for q: Vector2 in route:
				length+=at.distance_to(q)
				at=q
				# A way round past the pursuit range (550 x 1.7) or the leash ends
				# the chase by the existing rule: it goes home, on foot.
				pursued=pursued and q.distance_to(p)<850.0 and q.distance_to(home)<950.0
			if not pursued: continue
			started+=1
			places.append(p)
			if not check(await world.prepare_map_point(p),"the player's place is ready"): continue
			start(boss,home)
			jump(p)
			var need: float=length/boss.move_speed
			var result: Dictionary=await fight(boss,need*1.6+10.0,func() -> bool:return boss.motion.active)
			rows.append([ring,i,int(need),result.seconds,result.still])
			check(result.strikes>0 and result.still<=MAX_STILL,"the boss reaches the player %d px away (%d): %s, %d s to walk"%[ring,i,result,int(need)])
	evidence.chases=rows
	check(rows.size()>=5,"chases around walls were measured: %d"%rows.size())

func walk_length(from: Vector2,route: PackedVector2Array) -> float:
	var length: float=0.0
	for q: Vector2 in route: length+=from.distance_to(q); from=q
	return length

## A monster farther from the player than the field's monster_sleep_distance
## (1600 px) is put to sleep. A way home can lead that far round the walls.
func keep_near(boss: TwilightMonster) -> void:
	if boss.global_position.distance_to(world.player.global_position)>float(world.field_map.data.streaming.monster_sleep_distance)*0.6: beside(boss,70.0)

## Left behind on its way home it stops where it is; it goes on as soon as the
## player is back, and arrives.
func sleeps_and_wakes(boss: TwilightMonster,far: Vector2,home: Vector2) -> void:
	var sleep: float=world.field_map.data.streaming.monster_sleep_distance
	start(boss,far)
	boss.returning_home=true
	beside(boss,70.0)
	await fight(boss,2.0,func() -> bool:return false)
	# Its next steps must lead no nearer to that place, or it stays awake.
	var ahead: PackedVector2Array=boss.path.slice(boss.path_index,boss.path_index+8)
	var away:=Vector2.INF
	for i: int in 144:
		var p: Vector2=boss.global_position+Vector2.RIGHT.rotated(TAU*float(i%72)/72.0)*(sleep+(60.0 if i<72 else 120.0))
		if not world.field_map.walkable(p) or not world.field_map.point_clear(p): continue
		if Array(ahead).all(func(q: Vector2) -> bool:return q.distance_to(p)>sleep+20.0): away=p; break
	if not check(away.is_finite() and await world.prepare_map_point(away),"a place past the sleep distance is ready"): return
	jump(away)
	for _i: int in 180: await physics_frame
	var spot: Vector2=boss.global_position
	check(is_instance_valid(boss) and not boss.is_physics_processing(),"a boss the player left behind sleeps")
	for _i: int in 120: await physics_frame
	check(boss.global_position==spot and boss.returning_home,"it stays where it fell asleep")
	if not check(await world.prepare_map_point(spot),"the sleeper's place is ready"): return
	beside(boss,70.0)
	var woke: Dictionary=await fight(boss,3.0,func() -> bool:return boss.global_position.distance_to(spot)>30.0)
	check(boss.is_physics_processing() and boss.global_position.distance_to(spot)>30.0,"it walks on when the player is back: %s"%woke)
	var need: float=walk_length(boss.global_position,world.field_map.path(boss.global_position,home))/(boss.move_speed*0.8)
	var rest: Dictionary=await fight(boss,need*1.6+10.0,func() -> bool:
		keep_near(boss)
		return boss.global_position.distance_to(home)<=30.0)
	evidence.woken={"after":woke.seconds,"still":rest.still}
	check(rest.still<=MAX_STILL and boss.global_position.distance_to(home)<=30.0,"and arrives home: %s"%rest)

func missing_routes(boss: TwilightMonster) -> void:
	# Its spawn point is random in its region; walk on from it until both exist.
	var far:=Vector2.INF
	var near:=Vector2.INF
	for place: Vector2 in [boss.home_position]+places:
		boss.home_position=place
		far=blocked_spot(boss,[1000,950,900])
		if far.is_finite(): near=blocked_spot(boss,[500,550,600,700])
		if near.is_finite(): break
	var home: Vector2=boss.home_position
	if not check(far.is_finite() and near.is_finite(),"places whose bounded search fails exist: %s %s"%[far,near]): return
	if not check(await world.prepare_map_point(far),"the place far from home is ready"): return
	start(boss,far)
	boss.returning_home=true
	beside(boss,70.0)
	var need: float=walk_length(far,world.field_map.path(far,home))/(boss.move_speed*0.8)
	var result: Dictionary=await fight(boss,need*1.6+10.0,func() -> bool:
		keep_near(boss)
		return boss.global_position.distance_to(home)<=30.0)
	result.need=int(need)
	evidence.going_home=result
	check(result.still<=MAX_STILL and boss.global_position.distance_to(home)<=30.0,"a boss far from home walks home: %s"%result)
	await sleeps_and_wakes(boss,far,home)
	if not check(await world.prepare_map_point(home),"its home is ready"): return
	start(boss,home)
	var foe:=Foe.new()
	world.add_child(foe)
	foe.global_position=near
	beside(boss,45.0)
	boss.ai_user_foe=foe
	need=walk_length(home,world.field_map.path(home,near))/boss.move_speed
	result=await fight(boss,need*1.6+10.0,func() -> bool:
		keep_near(boss)
		return boss.motion.active)
	result.need=int(need)
	evidence.ai_user=result
	check(result.still<=MAX_STILL and result.strikes>0,"a boss reaches an AI user behind the walls: %s"%result)
	foe.free()

## Ordinary monsters of this floor whose way to the player is past the bounded
## search: one place the walk from cell to cell arrives at, one dead end.
func ordinary_far() -> void:
	var field: Object=world.field_map
	var monster: TwilightMonster=null
	for other: Node in world.monsters_root.get_children():
		if other is TwilightMonster and not other.dead and not other.shows_boss_marker(): monster=other
	if not check(is_instance_valid(monster),"an ordinary monster stands on the floor"): return
	for place: Array in [[Vector2(3961,1921),Vector2(4186,1531),true],[Vector2(3848,1228),Vector2(3414,1112),false]]:
		var from: Vector2=place[0]
		var goal: Vector2=place[1]
		field.path_search_limit_override=TwilightMonster.PATH_SEARCH_NODES
		var near: bool=not field.path(from,goal).is_empty()
		field.path_search_limit_override=-1
		if not check(field.walkable(from) and not near and not field.path(from,goal).is_empty(),"a way past the bounded search: %s"%[place]): continue
		if not check(await world.prepare_map_point(goal),"the player's place is ready"): continue
		jump(goal)
		monster.home_position=from
		start(monster,from)
		monster.set_physics_process(true)
		var result: Dictionary=await fight(monster,45.0 if place[2] else 20.0,func() -> bool:return monster.motion.active)
		if place[2]:
			check(result.strikes>0,"an ordinary monster reaches the player: %s"%result)
		else:
			check(monster.global_position.distance_to(goal)<from.distance_to(goal)-60.0,"an ordinary monster comes nearer")
			var spot: Vector2=monster.global_position
			var strayed: float=0.0
			for i: int in 600:
				await physics_frame
				world.hp=100000
				if i%40==0: monster.take_damage(1); monster.hp=monster.max_hp
				strayed=maxf(strayed,monster.global_position.distance_to(spot))
			result.strayed=strayed
			check(strayed<=2.0,"and stands there without pacing: %.1f px"%strayed)
		evidence["ordinary_%s"%("arrives" if place[2] else "dead_end")]=result
		monster.set_physics_process(false)

func bring() -> TwilightMonster:
	var population: Node=world.field_population
	for slot: Dictionary in population.slots:
		if str(slot.region.get("mode","normal"))!="boss" or not str(slot.region.source_m_key).contains(":npc:%d:"%NPC): continue
		var field: Object=world.field_map
		var landing: Dictionary=field.nearest_clear_point(field.coordinates.to_world(Vector2((slot.region.source_rect as Rect2i).get_center())),32,func(p: Vector2) -> bool:return not field.is_safe(p))
		if not landing.get("ok",false) or not await world.prepare_map_point(landing.position): return null
		jump(landing.position)
		for _i: int in 20: await physics_frame
		population.boss_director.state_for(str(field.data.map_id),slot.region).ready_at=0.0
		var until: int=Time.get_ticks_msec()+20000
		while not is_instance_valid(slot.monster) and not slot.has("patch523_spawn_hold") and Time.get_ticks_msec()<until:
			slot.remaining=0.0
			population._spawn_slot(slot)
			await process_frame
		return slot.monster
	return null
