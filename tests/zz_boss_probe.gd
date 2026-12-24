extends SceneTree
## Records what a boss does while it is hostile; names every idle stretch.
const QA=preload("res://tests/qa_class_selection.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
var world: Node
var land: int=4
var only: Array=[]
func _initialize() -> void: run.call_deferred()
func arg(name: String,fallback: String="") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"+name+"="): return a.get_slice("=",1)
	return fallback
func rows() -> Dictionary:
	var out: Dictionary={}
	for slot: Dictionary in world.field_population.slots:
		if str(slot.region.get("mode","normal"))!="boss":continue
		var npc: int=int(str(slot.region.source_m_key).split(":")[2])
		if not out.has(npc):out[npc]=slot
	return out
func bring(slot: Dictionary) -> Node:
	var pop: Node=world.field_population
	var field: Object=world.field_map
	var box: Rect2i=slot.region.source_rect
	var landing: Dictionary=field.nearest_clear_point(field.coordinates.to_world(Vector2(box.get_center())),32,func(p: Vector2) -> bool:return not field.is_safe(p))
	if not landing.get("ok",false) or not await world.prepare_map_point(landing.position):return null
	world.player.global_position=landing.position
	world.refresh_map_after_jump()
	for _i: int in 20:await physics_frame
	if is_instance_valid(slot.monster) and not slot.monster.dead: return slot.monster
	pop.boss_director.states.clear()
	pop.boss_director.state_for(str(field.data.map_id),slot.region).ready_at=0.0
	slot.erase("patch523_spawn_hold")
	var until: int=Time.get_ticks_msec()+15000
	while not is_instance_valid(slot.monster) and not slot.has("patch523_spawn_hold") and Time.get_ticks_msec()<until:
		slot.remaining=0.0; pop._spawn_slot(slot); await process_frame
	return slot.monster if is_instance_valid(slot.monster) else null
func reason(b: Node) -> String:
	var s=b._patch523_service()
	var own: bool=s!=null and s.owns_actor(b)
	var d: float=b.global_position.distance_to(world.player.global_position)
	var roots: Array=[]
	if own:
		for a: Dictionary in s.catalog.attack_roots(int(b.source_m_npc_id)): roots.append([a.ID,s.support_reason(a),s.extensions.can_start(b,a)])
	return JSON.stringify({"ret":b.returning_home,"home":int(b.global_position.distance_to(b.home_position)),"pl_home":int(world.player.global_position.distance_to(b.home_position)),"d":int(d),"range":b.current_attack_range(),"sight":b.sight_cached,"los":world._has_line_of_sight_world(b.global_position,world.player.global_position),"aggro":snappedf(b.aggro_remaining,.1),"cd":snappedf(b.attack_cooldown,.1),"motion":b.motion.active,"path":b.path.size(),"stat":[b.is_stunned(),b.is_held(),b.is_feared(),b.is_silenced(),b.custom_frozen()],"stationary":b.source_host_stationary,"own":own,"contract":b.source_action_contract_required,"mp":b.get("mp"),"pend":own and s.pending.has(b.get_instance_id()),"roots":roots,"phys":b.is_physics_processing(),"parked":b.visual_parked,"leash":b.ai.get("leash_distance"),"ar":b.ai.get("aggro_radius"),"walk":world.field_map.walkable(b.global_position)})
func place(b: Node,want: float,sight: bool,step: int) -> bool:
	for i: int in 48:
		var p: Vector2=b.global_position+Vector2.RIGHT.rotated(TAU*float((i*7+step)%48)/48.0)*want
		if world.field_map.walkable(p) and world.field_map.point_clear(p) and not world.field_map.is_safe(p) and world._has_line_of_sight_world(b.global_position,p)==sight and not world.field_map.path(b.global_position,p).is_empty():
			world.player.global_position=p; return true
	return false
## The farthest-from-home open point within 260-420 px of the player's spot.
func lead(b: Node,step: int) -> void:
	var best: Vector2=Vector2.INF; var far: float=-1.0
	for i: int in 40:
		var p: Vector2=world.player.global_position+Vector2.RIGHT.rotated(TAU*float(i)/40.0)*(190.0+float(step%3)*40.0)
		if not world.field_map.walkable(p) or not world.field_map.point_clear(p) or world.field_map.is_safe(p): continue
		var d: float=p.distance_to(b.home_position)
		if d>far and not world.field_map.path(b.global_position,p).is_empty(): far=d; best=p
	if best.is_finite(): world.player.global_position=best
func watch(b: Node,mode: String,seconds: float) -> void:
	var still: float=0.0; var worst: float=0.0; var why: String=""; var seq: int=b.motion.sequence; var moves: int=0; var strikes: int=0; var clock: float=0.0
	var last: Vector2=b.global_position; var hit: float=0.0; var step: int=0; var logged: bool=false
	while clock<seconds and is_instance_valid(b) and not b.dead:
		await physics_frame
		var dt: float=1.0/60.0
		clock+=dt; hit+=dt
		world.hp=maxi(int(world.hp),100000); b.hp=maxi(b.hp,b.max_hp*6/10)
		if hit>=0.7: hit=0.0; b.take_damage(1)
		if mode=="kite" and int(clock/2.5)!=step: step=int(clock/2.5); place(b,[90.0,240.0,420.0,650.0][step%4],step%3!=2,step*5)
		if mode=="corner" and int(clock/5.0)!=step: step=int(clock/5.0); place(b,[70.0,130.0,220.0][step%3],false,step*5)
		if mode=="leash":
			# The player walks away from its home and stays about 260 px ahead.
			if int(clock/1.2)!=step:
				step=int(clock/1.2)
				if b.global_position.distance_to(world.player.global_position)<420.0 and clock<seconds*0.6: lead(b,step)
				elif clock>=seconds*0.6 and b.global_position.distance_to(world.player.global_position)>200.0 and step%4==0: place(b,70.0,true,step)
		if mode=="far" and int(clock/6.0)!=step:
			step=int(clock/6.0); place(b,560.0,step%2==0,step*11)
		if b.motion.sequence!=seq: seq=b.motion.sequence; strikes+=1; still=0.0
		elif b.global_position.distance_to(last)>0.4: moves+=1; still=0.0
		elif b.motion.active: still=0.0
		else: still+=dt
		last=b.global_position
		if still>worst: worst=still
		if still>=3.0 and not logged: logged=true; why=reason(b); print("BOSS_FREEZE ",land," ",b.source_m_npc_id," ",b.monster_name," ",mode," t=",snappedf(clock,.1)," ",why)
		if still<0.1: logged=false
	print("BOSS_WATCH ",land," ",b.source_m_npc_id if is_instance_valid(b) else -1," ",b.monster_name if is_instance_valid(b) else "?"," ",mode," worst=",snappedf(worst,.1)," moves=",moves," strikes=",strikes," clock=",snappedf(clock,.1)," end=",[is_instance_valid(b) and b.dead,b.hp if is_instance_valid(b) else 0,b.max_hp if is_instance_valid(b) else 0])
func run() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate(); root.add_child(world); world.save_timer=-1000000.0
	QA.enter_game(world,"기사")
	await QA.wait_for_aden_source(self,world)
	world.level=99
	land=int(arg("land","4"))
	if land!=4:
		for t: Dictionary in DEF.related("Territories","LandID",land):
			if DEF.related("NpcSpawnPackTerritory","TerritoriesID",int(t.ID)).is_empty():continue
			var e: Dictionary=await world.content523_enter_land_loading(land,[int(t.StartX),int(t.StartY),int(t.EndX),int(t.EndY)],world.DUNGEON523_ENTRY_WAIVE+world.MAP523_ARRIVAL_WAIVE,{"gold":world.gold})
			if e.get("ok",false):break
	for _i: int in 20:await process_frame
	var all: Dictionary=rows()
	var ids: Array=all.keys(); ids.sort()
	var want: String=arg("npc")
	print("BOSS_LIST ",land," ",ids)
	for npc: int in ids:
		if not want.is_empty() and not str(npc) in want.split(","):continue
		var b: Node=await bring(all[npc])
		if b==null: print("BOSS_NONE ",npc," ",all[npc].get("patch523_spawn_hold","")); continue
		print("BOSS_AI ",npc," ",b.monster_name," ",reason(b)," is_boss=",b.is_boss," ai=",JSON.stringify(b.ai))
		for mode: String in arg("modes","near,leash,kite,corner,far").split(","):
			if not is_instance_valid(b) or b.dead: b=await bring(all[npc])
			if b==null: print("BOSS_LOST ",npc); break
			place(b,60.0,true,0)
			await watch(b,mode,float(arg("sec","24")))
	print("BOSS_DONE"); quit(0)
