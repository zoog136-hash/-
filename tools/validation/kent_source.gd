extends "res://tests/kent_siege_main_test.gd"
## The original geometry/AI actors perform their own movement and attacks.
## Only the launch position, local siege clock and player commands are scripted.
const SPAWNS=preload("res://scripts/maps/current523_source_spawns.gd")
var completed:=false

func run() -> void:
	root.size=Vector2i(1280,720)
	var w: TwilightWorld=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	w.save_timer=-100000
	check(QA.enter_game(w),"Main")
	await QA.wait_for_aden_source(self,w)
	if verify(w.current523_aden_source_active(),"mounted field"):
		w.field_population.set_process(false)
		w._clear_monsters()
		w.player.set_auto_enabled(false)
		w.ai_users.state.now_override=1700000000
		w.rng.seed=404
		await field_test(w)
	w.ai_users.siege.detach()
	w.ai_users.clear_actors()
	w.queue_free()
	await process_frame
	check(completed,"verified source battle finished")
	print("KENT_SOURCE_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func field_test(w: Node) -> void:
	var service: RefCounted=w.ai_users
	var siege: RefCounted=service.siege
	var field: Object=w.field_map
	var links: RefCounted=SPAWNS.catalog_for(field)
	if not verify(links!=null and int(links.land.ID)==4,"original Aden"):return
	var bounds: Rect2i=siege.kent_bounds()
	var site: Dictionary=siege.SOURCE.row("Territories",258732)
	var center:=Vector2((site.StartX+site.EndX)*0.5,(site.StartY+site.EndY)*0.5)
	var spot: Dictionary=field.nearest_clear_point(field.coordinates.to_world(center),12,func(p: Vector2)->bool:return siege._clear(w,p))
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"kent.landing","castle":bounds.has_area(),"departure":spot.get("ok",false),"gate":siege._original_id("gate"),"tower":siege._original_id("tower")}))
	if not verify(bounds.has_area() and spot.get("ok",false) and await w.prepare_map_point(spot.position),"valid original departure"):return
	var location: Vector2=spot.position
	w.player.clear_click_path()
	w.player.global_position=location
	w.player.camera.reset_smoothing()
	w.refresh_map_after_jump()
	service.on_map_changed()
	await process_frame
	var start: Vector2=w.player.global_position
	if not verify(not bounds.has_point(Vector2i(field.coordinates.to_source(start).floor())),"starts outside castle"):return
	await press(w,"SiegeStart")
	for i in 9000:
		if not siege.entering:break
		await process_frame
	var inside: bool=bounds.has_point(Vector2i(field.coordinates.to_source(w.player.global_position).floor()))
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"kent.arrive","inside":inside,"active":siege.active(),"actors":service.actors.size(),"mounted":siege.mounted,"blocked":siege._blocked(w,service),"waiting":siege.waiting}))
	if not verify(inside,"inside territory 1713"):return
	if not verify(siege.mounted and is_instance_valid(siege.target) and service.actors.size()==4,"four participants on the source floor"):return
	var hits:=false
	var defense:=false
	var moved:=false
	var tower:=false
	var first: Node=service.actors[siege.run.members[0]]
	var origin: Vector2=first.global_position
	for frame in 2100:
		await physics_frame
		if not siege.active():break
		if is_instance_valid(first) and first.global_position.distance_to(origin)>10.0:moved=true
		for actor: Node in service.actors.values():
			if actor.get_meta("kent_siege","")=="ally" and actor.hp<actor.max_hp:defense=true
		if is_instance_valid(siege.target) and siege.target.hp<siege.target.max_hp:hits=true
		service.tick(1.0/60.0)
		if siege.active() and siege.run.stage=="tower":tower=true
		if siege.active() and siege.run.stage=="crown":break
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"kent.combat","area":siege.KENT_TERRITORY,"motion":moved,"hit":hits,"defense":defense,"tower":tower,"stage":siege.run.get("stage","ended")}))
	if not verify(moved and hits and defense and tower and siege.run.get("stage")=="crown","autonomous siege movement and both sides' strikes"):return
	w._set_click_destination(siege.point(3))
	for frame in 480:
		await physics_frame
		if w.player.global_position.distance_to(siege.point(3))<=80.0:break
	await press(w,"SiegeCrown")
	if not verify(siege.run.get("stage")=="defend","real crown reach"):return
	service.state.now_override+=15
	service.tick(0.1)
	var won: bool=not siege.active() and siege.result.get("outcome")=="win"
	var returned: bool=w.player.global_position.is_equal_approx(start)
	w._load_game(true)
	await process_frame
	check(won and returned,"occupied then returned")
	completed=verify(not service.siege.active() and service.siege.result.get("outcome")=="win","reload recorded win")
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"kent.restore","win":won,"return":returned,"load":completed}))
