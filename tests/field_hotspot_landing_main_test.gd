extends SceneTree
## Headless isolated Main. No fabricated floor, spawn definitions, actor records
## or art. Only the starting position and elapsed simulation time are scripted.
const QA=preload("res://tests/qa_class_selection.gd")
var world: Node
var errors: Array[String]=[]
var checks:=0
var completed:=false
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
func _initialize() -> void:run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		errors.append(label)
		printerr("HUNT_LIVE_FAIL ",label)
	return ok

func run() -> void:
	var installed:=PROFILE.pack_configured()
	if not installed:
		check(not OS.get_cmdline_user_args().has("--live-hunt"),"verified source pack required")
		print("HUNT_LIVE_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":errors},false,"Aden source live population")))
		quit(0 if errors.is_empty() else 1)
		return
	# The ordinary rules (1 s respawn, no visible respawn, the 2026-12-16 slots)
	# with the hunting spot list off. field_hotspots523_main_test runs it on.
	preload("res://scripts/maps/field_hotspots523.gd").use({})
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	if check(QA.enter_game(world),"enter Main"):
		await QA.wait_for_aden_source(self,world)
		if check(world.current523_aden_source_active(),"source pack host"):await visit()
	world.queue_free()
	await process_frame
	check(completed,"both visits completed")
	print("HUNT_LIVE_RESULT ",JSON.stringify({"failures":errors,"checks":checks}))
	quit(0 if errors.is_empty() else 1)

func move_to(p: Vector2) -> void:
	world.player.clear_click_path()
	world.player.global_position=p
	world.player.camera.reset_smoothing()
	world.refresh_map_after_jump()

func group(id: int) -> Array:
	var result: Array=[]
	for slot: Dictionary in world.field_population.slots:
		if int(slot.region.get("source_territory_id",0))==id and slot.region.mode=="normal":
			result.append(slot)
	return result

func live(slots: Array) -> Array:
	var actors: Array=[]
	for slot: Dictionary in slots:
		if is_instance_valid(slot.monster) and not slot.monster.dead:
			actors.append(slot.monster)
	return actors

func fill(slots: Array, count: int) -> int:
	# Build tokens use the monotonic clock, even on an uncapped headless runner.
	var began:=Time.get_ticks_msec()
	var previous:=began
	var frame:=0
	while previous-began<120000:
		if live(slots).size()==count:return frame
		await process_frame
		var now:=Time.get_ticks_msec()
		if now-previous<30:continue
		world.field_population._process(float(now-previous)*0.001)
		previous=now
		frame+=1
		for actor: Node in world.monsters_root.get_children():
			actor.set_physics_process(false)
	return -1

func visit() -> void:
	var field: Object=world.field_map
	var land: int=field.data.get("source_land_id",-1)
	var regions: Array=field.get_meta("current523_spawn_summary",{}).get("hotspots",[])
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"hunt.landing","land":land,"areas":regions.size()}))
	if not check(land==4 and regions.size()==5,"five projected Aden sites"):return
	world.player.set_auto_enabled(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	var location: Dictionary={}
	var slots: Array=[]
	var id:=0
	for area: Array in regions:
		id=int(area[0])
		slots=group(id)
		if slots.size()!=int(area[1])+int(area[2]):continue
		var rect: Rect2i=slots[0].region.source_rect
		var point: Vector2=field.coordinates.to_world(Vector2(rect.get_center()))
		location=field.nearest_clear_point(point,12,func(p: Vector2)->bool:return not field.is_safe(p) and field.source_spawn_active(slots[0].region,p))
		if location.get("ok",false) and await world.prepare_map_point(location.position):break
		location={}
	if not check(location.get("ok",false),"walkable source floor within original region"):return
	move_to(location.position)
	var expected:=slots.size()
	var frames:=await fill(slots,expected)
	var actors:=live(slots)
	var holds: Array=[]
	for slot: Dictionary in slots:holds.append([str(slot.get("patch523_spawn_hold","")),slot.get("remaining"),slot.get("spawn_failures",0)])
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"hunt.actors","territory":id,"registered":expected,"live":actors.size(),"frames":frames,"holds":holds}))
	if not check(expected==5 and actors.size()==expected,"one plus four original live actors"):return
	for actor: Node in actors:
		check(field.walkable(actor.global_position) and not field.is_safe(actor.global_position) and not actor.shows_boss_marker(),"legal ordinary actor")
		actor.take_damage(99999999)
	if not check(live(slots).is_empty(),"group killed"):return
	var pop: Node=world.field_population
	var tail: int=pop._hunt_tail
	pop._process(0.999)
	if not check(live(slots).is_empty() and pop._hunt_head==tail-expected,"nothing due before 1s"):return
	await process_frame
	pop._process(0.001)
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"hunt.deadline","due":expected-(tail-pop._hunt_head),"live":live(slots).size()}))
	if not check(pop._hunt_head>tail-expected,"1s begins bounded attempts"):return
	# Walk the observer out of sight. The original no-visible-respawn
	# gate must remain in force even after a kill is due.
	var away: Dictionary={}
	for dir: Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		away=field.nearest_clear_point(location.position+dir*1200.0,8,func(p: Vector2)->bool:return not field.is_safe(p) and field.source_spawn_active(slots[0].region,p))
		if away.get("ok",false) and await world.prepare_map_point(away.position):break
		away={}
	if not check(away.get("ok",false),"observer point still in loading range"):return
	move_to(away.position)
	await process_frame
	var refilled:=await fill(slots,expected)
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"hunt.recovered","refill":refilled,"live":live(slots).size(),"active":pop._zone_active(slots[0].region)}))
	if not check(live(slots).size()==expected,"fill within unchanged retries"):return
	# Exercise the normal Main save and launch, not the retired review-map
	# toggle, which requires a prior renderer outside the source session.
	if not check(world._save_game_durable(true)==OK,"save on original field"):return
	var before: Vector2=world.player.global_position
	world.queue_free()
	await process_frame
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	world.set_process(false)
	world.save_timer=-100000
	if not check(QA.enter_game(world),"resume same isolated profile"):return
	await QA.wait_for_aden_source(self,world)
	if not check(world.current523_aden_source_active() and int(world.field_map.data.get("source_land_id",-1))==land,"reopen same real field"):return
	world.player.set_auto_enabled(false)
	world.player.set_physics_process(false)
	world.field_population.set_process(false)
	var offset: float=before.distance_to(world.player.global_position)
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"hunt.resume","offset":offset}))
	if not check(offset<=48.0,"original location restored within one cell"):return
	slots=group(id)
	var again:=await fill(slots,expected)
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"hunt.reentered","id":id,"refill":refilled,"slots":slots.size(),"live":live(slots).size(),"frames":again}))
	completed=check(world.current523_aden_source_active() and slots.size()==expected and live(slots).size()==expected,"same population after unloading and reopening")
