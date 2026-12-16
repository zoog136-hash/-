extends "res://tests/kent_siege_main_test.gd"
## The original geometry/AI actors perform their own movement and attacks.
## Only the launch position, local siege clock and player commands are scripted.
const IMAGES=preload("res://scripts/maps/current523_map_images.gd")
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
	var areas: Array=[]
	var hints: Array=[]
	for area: Dictionary in IMAGES.areas(4):
		var text:=str(area.name).replace(" ","")
		if not text.contains("켄트"):continue
		var r: Rect2i=area.rect
		var matches: bool=text=="켄트성" or text=="켄트성내성"
		hints.append([area.area_id,r.size.x,r.size.y,matches])
		if matches:areas.append(area)
	var related: Dictionary={}
	var markers: Array=[]
	for relation: Dictionary in links.shard.spawn_relations:
		var t: Dictionary=links.territories[relation.TerritoriesID]
		var title:=str(t.Name).replace(" ","")
		for view: Dictionary in links.views_by_pack.get(int(relation.NpcSpawnPackID),[]):
			var npc: Dictionary=links.npcs.get(int(view.NpcClassID),{})
			var label:=str(npc.get("Name","")).replace(" ","")
			if not title.contains("켄트성") and not label.contains("켄트"):continue
			if label.contains("수호탑") or label.contains("성문"):
				related[int(t.ID)]=[int(view.NpcClassID),label.contains("수호탑"),npc.get("TestNPC")]
	for t: Dictionary in links.territories.values():
		var label:=str(t.Name).replace(" ","")
		if not label.contains("켄트성"):continue
		var role: String="tower" if label.contains("수호탑") else "gate" if label.contains("성문") else "castle" if label=="켄트성" else "inside" if label.contains("내성") else "siege" if label.contains("공성") else ""
		if not role.is_empty():markers.append([int(t.ID),role])
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"kent.identities","areas":hints,"related":related,"sites":markers.slice(0,22),"gate":siege._original_id("gate"),"tower":siege._original_id("tower")}))
	var location:=Vector2.INF
	var selected: Dictionary={}
	for area: Dictionary in areas:
		var rect: Rect2i=area.rect
		for y: int in [2,1,3]:
			for x: int in [2,1,3]:
				var cell:=rect.position+Vector2i(rect.size.x*x/4,rect.size.y*y/4)
				var point: Vector2=field.coordinates.to_world(Vector2(cell))
				var spot: Dictionary=field.nearest_clear_point(point,8,func(p: Vector2)->bool:return not field.is_safe(p))
				if not spot.get("ok",false):continue
				var lane: Array=siege._placement(w,spot.position)
				if lane.size()!=4:continue
				var inside:=true
				for pair: Array in lane:
					if not rect.has_point(field.world_to_cell(Vector2(pair[0],pair[1]))+field.coordinates.origin):inside=false
				if inside and await w.prepare_map_point(spot.position):
					location=spot.position
					selected=area
					break
			if location.is_finite():break
		if location.is_finite():break
	if not verify(location.is_finite(),"usable Kent area"):return
	w.player.clear_click_path()
	w.player.global_position=location
	w.player.camera.reset_smoothing()
	w.refresh_map_after_jump()
	service.on_map_changed()
	await process_frame
	var start: Vector2=w.player.global_position
	await press(w,"SiegeStart")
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
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"kent.combat","area":selected.area_id,"motion":moved,"hit":hits,"defense":defense,"tower":tower,"stage":siege.run.get("stage","ended")}))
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
