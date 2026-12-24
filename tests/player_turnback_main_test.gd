extends SceneTree
## User report "이동할때 앞으로 갔다 뒤로 갔다". A route through a cell corner
## misses it by a hair, the map refuses the step and the player goes round it
## (side, forward, rejoin). The route went on to its next point on the way, yet
## the rest of the detour was still walked: 24 px on and straight back.
## Fixture part (always): when a detour is given up. Main part (original pack):
## the player walks routes round the walls of 상아탑 7층 and never turns back.
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const LAND: int=283
const ROUTES: int=14
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

class Field extends RefCounted:
	var clear: bool=true
	func line_clear(_a: Vector2,_b: Vector2) -> bool:return clear
class Host extends Node2D:
	var field_map: Object

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("PLAYER_TURNBACK_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	await fixture()
	var installed: bool=PROFILE.pack_configured()
	if installed: await play()
	print("PLAYER_TURNBACK_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"routes round walls on actual Main")))
	quit(0 if failures.is_empty() else 1)

func fixture() -> void:
	var host:=Host.new()
	var field:=Field.new()
	host.field_map=field
	var player: Node2D=load("res://scenes/Player.tscn").instantiate()
	# Kept in the physics space: the way to the next point is a real body test.
	player.disable_mode=CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	player.process_mode=Node.PROCESS_MODE_DISABLED
	host.add_child(player)
	root.add_child(host)
	await physics_frame
	player.click_path=PackedVector2Array([Vector2(24,0),Vector2(-24,0),Vector2(-72,0)])
	player.path_index=0
	player._detour_points=PackedVector2Array([Vector2(24,0)])
	player._detour_path_index=0
	check(not player._detour_outrun(),"the detour to the point it was made for goes on")
	player.path_index=1
	check(player._detour_outrun(),"a detour the route has gone past is given up")
	field.clear=false
	check(not player._detour_outrun(),"not while the way to the next point is shut")
	field.clear=true
	player.path_index=3
	check(not player._detour_outrun(),"nor at the end of the route")
	host.queue_free()
	await process_frame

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
	var field: Object=world.field_map
	var player: Node2D=world.player
	var home: Vector2=player.global_position
	world.set_process(false)
	world.field_population.set_process(false)
	world.ai_users.clear_actors()
	for monster: Node in world.monsters_root.get_children(): monster.queue_free()
	var places: Array=[]
	for ring: int in [300,450,600]:
		for i: int in 24:
			var p: Vector2=home+Vector2.RIGHT.rotated(TAU*(float(i)+0.3)/24.0)*float(ring)
			if not field.walkable(p) or field.line_clear(p,home): continue
			var steps: int=field.path(home,p).size()
			if steps>0 and steps<=40: places.append(p)
	# Four times the speed with the same 1/60 s step.
	Engine.physics_ticks_per_second=240
	Engine.max_physics_steps_per_frame=64
	Engine.time_scale=4.0
	var walked: int=0
	for i: int in mini(ROUTES,places.size()):
		var p: Vector2=places[i*places.size()/mini(ROUTES,places.size())]
		player.clear_click_path()
		player.global_position=home
		player.velocity=Vector2.ZERO
		player.camera.reset_smoothing()
		world.refresh_map_after_jump()
		player.set_manual_click_path(field.path(home,p),p)
		var last: Vector2=home
		var heading:=Vector2.ZERO
		var back: Array=[]
		for _step: int in 40*60:
			await physics_frame
			var moved: Vector2=player.global_position-last
			last=player.global_position
			if moved.length()>0.3:
				if heading!=Vector2.ZERO and moved.normalized().dot(heading)<-0.7: back.append(Vector2i(last))
				heading=moved.normalized()
			if last.distance_to(p)<=12.0: break
		walked+=1
		check(last.distance_to(p)<=12.0 and back.is_empty(),"the walk to %s arrives without turning back: %s"%[Vector2i(p),back])
	Engine.time_scale=1.0
	Engine.physics_ticks_per_second=60
	evidence["routes"]=walked
	check(walked>=8,"routes round walls were walked: %d"%walked)
	world.queue_free()
	await process_frame
