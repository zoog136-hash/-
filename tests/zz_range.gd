extends "res://tests/zz_boss_probe.gd"
## click / stick / auto-pursuit moves: turnbacks, dwell, picture offset.
func measure(goal: Callable,seconds: float) -> Dictionary:
	var pl: Node=world.player; var spot: Vector2=pl.global_position; var last: Vector2=spot; var still: float=0; var worst: float=0; var back: int=0; var dir:=Vector2.ZERO; var i: int=0; var backs: Array=[]; var walked: float=0
	while i<int(seconds*60) and not goal.call():
		await physics_frame
		world.hp=100000; i+=1
		var d: Vector2=pl.global_position-last; last=pl.global_position; walked+=d.length()
		if d.length()>0.3:
			if dir!=Vector2.ZERO and d.normalized().dot(dir)<-0.7:
				print("PTURN at=",pl.global_position," was=",dir," now=",d.normalized()," tgt=",world.auto_target.global_position if is_instance_valid(world.auto_target) else null," name=",world.auto_target.get_instance_id() if is_instance_valid(world.auto_target) else 0," path=",pl.click_path.slice(pl.path_index,pl.path_index+3)," detour=",pl._detour_points)
				back+=1; backs.append(Vector2i(pl.global_position))
			dir=d.normalized()
		if pl.global_position.distance_to(spot)>30.0: spot=pl.global_position; still=0.0
		else: still+=1.0/60.0
		worst=maxf(worst,still)
	return {"s":snappedf(i/60.0,.1),"back":back,"still":snappedf(worst,.1),"at":backs,"walked":int(walked)}
func run() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate(); root.add_child(world); world.save_timer=-1000000.0
	QA.enter_game(world,arg("job","마법사")); await QA.wait_for_aden_source(self,world); world.level=99; equip(arg("job","요정"))
	land=int(arg("lands","283"))
	if land!=4:
		for t: Dictionary in DEF.related("Territories","LandID",land):
			if DEF.related("NpcSpawnPackTerritory","TerritoriesID",int(t.ID)).is_empty():continue
			var e: Dictionary=await world.content523_enter_land_loading(land,[int(t.StartX),int(t.StartY),int(t.EndX),int(t.EndY)],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE,{"gold":world.gold})
			if e.get("ok",false):break
	for _i: int in 200:await physics_frame
	var f: Object=world.field_map; var pl: Node=world.player; var home: Vector2=pl.global_position
	world.ai_users.clear_actors(); world.field_population.set_process(false)
	var target: Node=null
	for m: Node in world.monsters_root.get_children():
		m.set_physics_process(false)
		if m is TwilightMonster and not m.dead and target==null: target=m
		else: m.queue_free()
	await process_frame
	var spots: Array=[]
	for ring: int in [300,450,600]:
		for k: int in 24:
			var p: Vector2=home+Vector2.RIGHT.rotated(TAU*(float(k)+0.3)/24.0)*float(ring)
			if not f.walkable(p) or f.line_clear(p,home) or f.is_safe(p): continue
			var route: PackedVector2Array=f.path(home,p)
			if not route.is_empty() and route.size()<=40: spots.append([p,route])
	var mode: String=arg("mode","click"); var sum: Dictionary={"n":0,"back":0,"stuck":0,"missed":0,"s":0.0}
	var reset: Callable=func() -> void:
		pl.set_auto_enabled(false); pl.set_touch_vector(Vector2.ZERO); pl.clear_click_path(); pl.global_position=home; pl.velocity=Vector2.ZERO; pl.camera.reset_smoothing(); world.refresh_map_after_jump()
	if mode=="stick":
		world.set_process(false)
		for k: int in 24:
			reset.call(); pl.set_touch_vector(Vector2.RIGHT.rotated(TAU*k/24.0))
			var r: Dictionary=await measure(func() -> bool:return false,8.0); pl.set_touch_vector(Vector2.ZERO)
			sum.n+=1; sum.back+=r.back; sum.stuck+=int(r.still>3.0); sum.s+=r.s
			print("MOVE stick ",land," dir=",k*15," ",r)
	else:
		if mode=="click": world.set_process(false)
		for i: int in mini(spots.size(),7):
			var p: Vector2=spots[i*spots.size()/mini(spots.size(),7)][0]; reset.call()
			for _w: int in 240: await physics_frame
			world.pending_attack={}; reset.call()
			if mode=="click": pl.set_manual_click_path(f.path(home,p),p)
			else:
				if not is_instance_valid(target): break
				target.global_position=p; target.home_position=p; target.hp=target.max_hp; target.max_hp=100000000; target.hp=100000000; pl.set_auto_enabled(true)
			var struck: Array=[0]; world.mp=100000
			var r: Dictionary=await measure(func() -> bool:
				world.mp=100000
				if not world.pending_attack.is_empty() and world.auto_target==target: struck[0]=1
				return struck[0]==1,40.0)
			print("WHY ready=",world._auto_offense_ready(target)," ammo=",world._current_ammo_name()," count=",world.inventory.get(world._current_ammo_name(),0)," unequipped=",world.ammo_unequipped," in_range=",world._in_auto_target_range(world._world_to_cell(pl.global_position),target.global_position)," permits=",target.permits_auto_selection()," dead=",target.dead," stuck=",world.auto_target_stuck_until.size()," failed=",world.auto_target_failed_paths.size()," kind=",world._current_attack_kind()," refused=",world._player_attack_refused(target,world._current_attack_kind(),true))
			r["dist"]=int(pl.global_position.distance_to(p)); r["sight"]=world._has_line_of_sight_world(pl.global_position,p); r["tgt"]=world.auto_target==target; r["cells"]=world._weapon_cell_distance(target); r["range"]=world._current_attack_range_cells()
			var ok: bool=struck[0]==1
			sum.n+=1; sum.back+=r.back; sum.stuck+=int(r.still>3.0); sum.missed+=int(not ok); sum.s+=r.s
			print("MOVE ",mode," ",land," steps=",f.path(home,p).size()," ok=",ok," ",r)
	print("MOVE_SUM ",mode," ",land," ",sum); quit(0)

func equip(job: String) -> void:
	world.level = 80
	var catalog: Object = world.original_skills.catalog
	var type: String = {"기사":"한손검", "요정":"활", "마법사":"지팡이"}.get(job, "한손검")
	for item: Variant in world.catalog_db.get("아이템", []):
		if item is Dictionary and str(item.get("slot", "")) == "weapon" and not bool(item.get("source_test_item", false)) and world._normalized_weapon_type(str(item.get("type", ""))) == type:
			world._equip_or_acquire_item(item)
			if world._current_weapon_type() == type: break
	world.inventory["화살"] = 100000
	for index: int in 5: world._on_quickslot_edit_requested("auto_off", index, -1)
	if job == "마법사":
		var bolt: Dictionary = catalog.record_for("에너지 볼트")
		catalog.learned[str(bolt.id)] = 1
		catalog.revision += 1
		world._rebuild_skill_record_index()
		world._on_quickslot_assignment_requested(0, "skill_auto", str(bolt.id))
	print("AUTO_HUNT_OBSTACLE_JOB ", JSON.stringify({"job":job, "weapon":world._current_weapon_type(), "kind":world._current_attack_kind(), "range_cells":world._current_attack_range_cells(), "slot0":world.quickslots[0]}))

