extends SceneTree
## User report 2026-12-23 (523.2064) "보스들 가끔 가만히 멈춰". Bosses on the
## original ground of actual Main chase a player who stands out of sight behind
## a corner or a long wall, walk home and roam: they arrive, and never stand
## with a route left. Fixed random points; the boss is stepped at 60 Hz.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const CHASE_SECONDS: int=25
const IDLE_SECONDS: float=2.0
var world: Node
var random:=RandomNumberGenerator.new()
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var long_places: int=0

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("BOSS_CORNER_CHASE_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var installed: bool=PROFILE.pack_configured()
	if installed:await play()
	else: check(not "--boss-chase" in OS.get_cmdline_user_args(),"the original pack is required")
	print("BOSS_CORNER_CHASE_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},installed,"boss chase on actual Main")))
	quit(0 if failures.is_empty() else 1)

func play() -> void:
	random.seed=4242
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer=-1000000.0
	if not check(QA.enter_game(world,"기사"),"actual Main starts"):return
	await QA.wait_for_aden_source(self,world)
	world.level=99
	world.set_process(false)
	world.player.set_physics_process(false)
	for npc: int in [370,369]:await fight(npc)
	var box: Array=[]
	for territory: Dictionary in DEF.related("Territories","LandID",22792):
		if DEF.related("NpcSpawnPackTerritory","TerritoriesID",int(territory.ID)).is_empty() or (int(territory.EndX)-int(territory.StartX)+1)*(int(territory.EndY)-int(territory.StartY)+1)>60000:continue
		box=[int(territory.StartX),int(territory.StartY),int(territory.EndX),int(territory.EndY)]
		break
	var entered: Dictionary=await world.content523_enter_land_loading(22792,box,world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE,{"gold":world.gold})
	if check(entered.get("ok",false),"오만의 탑 1층"):await fight(17152)
	check(long_places>=2,"places behind long walls: %d"%long_places)
	world.queue_free()
	await process_frame

func boss(npc: int) -> TwilightMonster:
	var population: Node=world.field_population
	var field: Object=world.field_map
	for slot: Dictionary in population.slots:
		if str(slot.region.get("mode","normal"))!="boss" or not str(slot.region.source_m_key).contains(":npc:%d:"%npc):continue
		var box: Rect2i=slot.region.source_rect
		var landing: Dictionary=field.nearest_clear_point(field.coordinates.to_world(Vector2(box.get_center())),32,func(p: Vector2) -> bool:return not field.is_safe(p))
		if not landing.get("ok",false) or not await world.prepare_map_point(landing.position):return null
		world.player.global_position=landing.position
		world.refresh_map_after_jump()
		for _i: int in 20:await process_frame
		population.set_process(false)
		if is_instance_valid(slot.monster):return slot.monster
		population.boss_director.states.clear()
		population.boss_director.state_for(str(field.data.map_id),slot.region).ready_at=0.0
		slot.erase("patch523_spawn_hold")
		var until: int=Time.get_ticks_msec()+120000
		while not is_instance_valid(slot.monster) and not slot.has("patch523_spawn_hold") and Time.get_ticks_msec()<until:
			slot.remaining=0.0
			population._spawn_slot(slot)
			await process_frame
		return slot.monster if is_instance_valid(slot.monster) else null
	return null

func put(monster: TwilightMonster,at: Vector2) -> void:
	world.field_population.teleport_body(monster,at)
	monster.returning_home=false
	monster.aggro_remaining=10.0
	monster.path=PackedVector2Array()
	monster.path_index=0
	monster.repath_cooldown=0.0
	monster.path_stuck_elapsed=0.0
	monster.attack_cooldown=0.0
	monster.sight_clock=0.0
	monster.velocity=Vector2.ZERO
	monster.ai_user_foe=null
	monster.motion.cancel_attack()
	monster.set_physics_process(false)

## One 60 Hz step; every step is a new one for the shared search budget.
func step(monster: TwilightMonster) -> void:
	TwilightMonster._long_search_frame=-1000
	world.hp=world._effective_max_hp()
	monster.hp=monster.max_hp
	TwilightMonster._path_budget_frame=-1
	monster._physics_step(1.0/60.0)

func short_route(from: Vector2,to: Vector2) -> PackedVector2Array:
	var field: Object=world.field_map
	field.path_search_limit_override=TwilightMonster.PATH_SEARCH_NODES
	var route: PackedVector2Array=field.path(from,to)
	field.path_search_limit_override=-1
	return route

## Points the boss cannot see from its post: `near` ones the ordinary chase
## search finds, and ones only the longer search does.
## Each is [where the boss starts, the place]; the post itself is random in its
## area, so for the long ones the start may lie up to 400 px beside it.
func points(home: Vector2,low: float,high: float,long: bool,count: int,to_home: bool=false) -> Array[Array]:
	var field: Object=world.field_map
	var found: Array[Array]=[]
	var start: Vector2=home
	var until: int=Time.get_ticks_msec()+15000
	for tried: int in 6000:
		if found.size()>=count or Time.get_ticks_msec()>until:break
		if long and not to_home and tried%300==299:
			var beside: Vector2=home+Vector2.from_angle(random.randf()*TAU)*random.randf_range(50.0,400.0)
			if field.walkable(beside) and not field.is_safe(beside):start=beside
		var point: Vector2=start+Vector2.from_angle(random.randf()*TAU)*random.randf_range(low,high)
		if not field.walkable(point) or field.is_safe(point) or world._has_line_of_sight_world(start,point):continue
		var from: Vector2=point if to_home else start
		var to: Vector2=home if to_home else point
		if short_route(from,to).is_empty()!=long:continue
		# Within the rules and the time given: a boss turns back when it is more
		# than 935 px from the player or 1050 px from its post.
		var route: PackedVector2Array=field.path(from,to) if long else short_route(from,to)
		if route.is_empty():continue
		var length: float=0.0
		for k: int in range(1,route.size()):length+=route[k].distance_to(route[k-1])
		if not to_home and (length>1400.0 or Array(route).any(func(p: Vector2) -> bool:return p.distance_to(home)>950.0 or p.distance_to(to)>880.0)):continue
		found.append([start,point])
	return found

func fight(npc: int) -> void:
	var monster: TwilightMonster=await boss(npc)
	if not check(monster!=null,"boss %d stands at its post"%npc):return
	var home: Vector2=monster.home_position
	var seen: Dictionary={}
	evidence[str(npc)]=seen
	for long: bool in [false,true]:
		var reached: int=0
		var worst: float=0.0
		var targets: Array[Array]=points(home,150.0,480.0,long,4 if long else 10)
		for pair: Array in targets:
			put(monster,pair[0])
			world.player.global_position=pair[1]
			await physics_frame
			var idle: int=0
			var last: Vector2=monster.global_position
			var before: int=reached
			var homes: int=0
			var was: bool=false
			for _i: int in 60*CHASE_SECONDS*(2 if long else 1):
				step(monster)
				if monster.returning_home and not was:homes+=1
				was=monster.returning_home
				if monster.motion.active:
					reached+=1
					break
				# Twitching inside one cell is standing too.
				if monster.global_position.distance_to(last)<20.0:idle+=1
				else:
					idle=0
					last=monster.global_position
				worst=maxf(worst,idle/60.0)
			if reached==before:
				var full: PackedVector2Array=world.field_map.path(pair[0],pair[1])
				var length: float=0.0
				for k: int in range(1,full.size()):length+=full[k].distance_to(full[k-1])
				print("MISS ",JSON.stringify({"npc":npc,"long":long,"turned_home":homes,"returning":monster.returning_home,"left":int(monster.global_position.distance_to(pair[1])),"from_start":int(monster.global_position.distance_to(pair[0])),"route_px":int(length),"route_max_from_home":int(Array(full).map(func(p: Vector2) -> float:return p.distance_to(home)).max()),"route_max_from_target":int(Array(full).map(func(p: Vector2) -> float:return p.distance_to(pair[1])).max()),"target":world.field_map.coordinates.to_source(pair[1]).round(),"start":world.field_map.coordinates.to_source(pair[0]).round(),"path":[monster.path_index,monster.path.size()]}))
		seen["long" if long else "corner"]=[targets.size(),reached,snappedf(worst,0.01)]
		if not long:check(targets.size()>=5,"%d: enough hidden places: %d"%[npc,targets.size()])
		else:long_places+=targets.size()
		check(reached==targets.size(),"%d %s: %d of %d hidden players are reached"%[npc,"behind a long wall" if long else "around a corner",reached,targets.size()])
		check(worst<=IDLE_SECONDS,"%d %s: never stands %.2f s"%[npc,"behind a long wall" if long else "around a corner",worst])
	# The way home beyond the chase search, the player beside it.
	var far: Array[Array]=points(home,600.0,1000.0,true,2,true)
	for pair: Array in far:
		var from: Vector2=pair[1]
		put(monster,from)
		world.player.global_position=from
		monster.returning_home=true
		await physics_frame
		var idle: int=0
		var longest: int=0
		var last: Vector2=from
		for _i: int in 60*90:
			step(monster)
			if not monster.returning_home:break
			if monster.global_position.distance_to(last)<20.0:idle+=1
			else:
				idle=0
				last=monster.global_position
			longest=maxi(longest,idle)
		check(longest<=60*IDLE_SECONDS,"%d walks home without standing: %.2f s"%[npc,longest/60.0])
		check(not monster.returning_home or monster.global_position.distance_to(home)<from.distance_to(home)*0.8 or longest<=60*IDLE_SECONDS,"%d gets on: %d of %d px left"%[npc,monster.global_position.distance_to(home),from.distance_to(home)])
	seen.home=far.size()
	# Roaming: no stop with a route left.
	put(monster,home)
	world.player.global_position=home+Vector2(760,0)
	monster.aggro_remaining=0.0
	var still: int=0
	var halts: int=0
	var before: Vector2=home
	for i: int in 60*60:
		if i%300==0:await physics_frame
		step(monster)
		still=still+1 if monster.aggro_remaining<=0.0 and monster.path_index<monster.path.size() and monster.global_position.distance_to(before)<0.01 else 0
		if still==60:halts+=1
		before=monster.global_position
	check(halts==0,"%d roams without stopping on its way: %d"%[npc,halts])
	# An AI user out of every reach does not hold the boss back from the player.
	var foe:=Node2D.new()
	foe.set_script(load("res://tests/boss_corner_chase_foe.gd"))
	root.add_child(foe)
	put(monster,home)
	world.player.global_position=home+Vector2(30,0) if world.field_map.walkable(home+Vector2(30,0)) else home
	foe.global_position=sealed(home)
	if foe.global_position.is_finite():
		monster.ai_user_foe=foe
		await physics_frame
		var struck: bool=false
		for _i: int in 60*6:
			step(monster)
			struck=struck or monster.motion.active
		check(struck,"%d leaves an AI user it cannot reach and fights the player"%npc)
		seen.foe=true
	foe.free()

## A place near the boss no search can reach (a closed cell).
func sealed(home: Vector2) -> Vector2:
	for _i: int in 2000:
		var point: Vector2=home+Vector2.from_angle(random.randf()*TAU)*random.randf_range(150.0,600.0)
		if not world.field_map.walkable(point):return point
	return Vector2.INF
