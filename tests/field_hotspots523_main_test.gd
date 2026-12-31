extends SceneTree
## Actual Main on the original Aden field with the player standing inside a
## hunting spot: every killed monster is replaced at once, in view, on open
## floor and not on the player, one per frame, from pooled actors. Test-only:
## the player's HP is held up (a new character dies to these monsters).
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const HOTSPOTS=preload("res://scripts/maps/field_hotspots523.gd")
## One spot per shape: three kinds in one row, two overlapping rows, one kind.
const SPOTS: Array=[["petra_1",10],["collapsed_ice_wall",7],["barrier_forest_1",6]]
const ROUNDS: int=3
var world: Node
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("FIELD_HOTSPOT_MAIN_FAIL: ",label)
	return ok

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var installed: bool=PROFILE.pack_configured()
	if installed: await play()
	else: check(not "--live-hotspots" in OS.get_cmdline_user_args(),"the original pack is required")
	print("FIELD_HOTSPOT_MAIN_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},installed,"hunting spots on actual Main")))
	quit(0 if failures.is_empty() else 1)

func play() -> void:
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	world.save_timer=-100000
	if check(QA.enter_game(world),"enter Main"):
		await QA.wait_for_aden_source(self,world)
		if check(world.current523_aden_source_active(),"original Aden field"):
			# A level-up re-reads the area's original entry conditions.
			world.level=95
			world.player.set_auto_enabled(false)
			world.player.set_physics_process(false)
			# The field's AI users hunt these monsters too, whenever they like: one
			# killed between two rounds was still on its way back when the next
			# round counted. What they kill is checked on its own (hunted()).
			world.ai_users.set_enabled(false)
			check(world.ai_users.actors.is_empty(),"no AI user hunts beside the test")
			for spot: Array in SPOTS: await visit(spot[0],spot[1])
			await beside()
	world.queue_free();await process_frame

## A place about 35 cells beside petra_5: its zone is awake, but no point of it
## is within spawning reach. The field's ordinary monsters must appear as ever
## (they did not: the spot's failing searches took every frame's spawn turn).
func beside() -> void:
	var at:=Vector2(57240,19368)
	var field: Object=world.field_map
	if not check(field.walkable(at) and await world.prepare_map_point(at),"the place beside petra_5"): return
	world.player.clear_click_path()
	world.player.global_position=at
	world.player.camera.reset_smoothing()
	world.refresh_map_after_jump()
	var pop: Node=world.field_population
	var spot: Array=pop.slots.filter(func(slot: Dictionary) -> bool:return slot.region.get("hotspot")=="petra_5")
	var others: Array=pop.slots.filter(func(slot: Dictionary) -> bool:return not slot.region.has("hotspot") and slot.region.mode=="normal" and pop._zone_active(slot.region))
	check(spot.size()==10 and pop._zone_active(spot[0].region) and not pop._spot_in_reach(spot[0].region) and others.size()>=5,"an awake spot out of reach among %d ordinary slots"%others.size())
	pop._fill_remaining=0.0
	var began: int=Time.get_ticks_msec()
	while Time.get_ticks_msec()-began<40000 and others.filter(living).size()<5:
		world.max_hp=99999999;world.hp=99999999
		OS.delay_usec(3000)
		await process_frame
	evidence["beside"]={"ordinary":others.filter(living).size(),"seconds":snappedf((Time.get_ticks_msec()-began)/1000.0,0.1)}
	check(others.filter(living).size()>=5,"ordinary monsters appear beside the spot: %s"%[evidence.beside])
	check(pop._instant_due.is_empty() and not spot.any(living),"the spot out of reach is not tried")

func living(slot: Dictionary) -> bool:
	return is_instance_valid(slot.monster) and not slot.monster.dead

func frames_until(slots: Array,seconds: float) -> float:
	var began: int=Time.get_ticks_msec()
	while Time.get_ticks_msec()-began<seconds*1000.0:
		if slots.all(living): return (Time.get_ticks_msec()-began)/1000.0
		world.max_hp=99999999;world.hp=99999999
		OS.delay_usec(3000)
		await process_frame
	return -1.0

## A monster an AI user kills comes back at once as well.
func hunted(key: String,slots: Array) -> void:
	var slot: Dictionary=slots[0]
	if not check(slots.all(living),key+": every monster is there for the AI user"): return
	var prey: TwilightMonster=slot.monster
	var life: int=prey.life_id
	prey.take_damage(99999999,false,"ai_user")
	check(not living(slot),key+": the AI user's prey is dead")
	var took: float=await frames_until(slots,20.0)
	check(took>=0.0 and took<8.0 and (slot.monster!=prey or slot.monster.life_id!=life),"%s: an AI user's kill is refilled at once: %.2f s"%[key,took])

func visit(key: String,count: int) -> void:
	var pop: Node=world.field_population
	var slots: Array=pop.slots.filter(func(slot: Dictionary) -> bool:return slot.region.get("hotspot")==key)
	if not check(slots.size()==count,"%s has %d slots: %d"%[key,count,slots.size()]): return
	var field: Object=world.field_map
	var landing: Dictionary=field.nearest_clear_point(field.coordinates.to_world(Vector2((slots[0].region.source_rect as Rect2i).get_center())),12,func(p: Vector2) -> bool:return not field.is_safe(p))
	if not check(landing.get("ok",false) and await world.prepare_map_point(landing.position),key+" landing"): return
	world.player.clear_click_path()
	world.player.global_position=landing.position
	world.player.camera.reset_smoothing()
	world.refresh_map_after_jump()
	if not check(await frames_until(slots,60.0)>=0.0,key+" fills"):
		return
	# Past the first fill, so only the ordinary pace remains for other slots.
	pop._fill_remaining=0.0
	var reused: int=0
	var slowest: float=0.0
	for round_id: int in ROUNDS:
		var region_before: Array=slots.map(func(slot: Dictionary) -> int:return slot.region.hash())
		var bodies: Array=[]
		for slot: Dictionary in slots:
			if not check(living(slot),"%s: every monster is there for round %d"%[key,round_id]): return
			bodies.append(slot.monster)
			slot.monster.take_damage(99999999)
		check(not slots.any(living),key+" cleared")
		var ahead: Dictionary=pop.views_ahead.duplicate()
		var died: int=Engine.get_process_frames()
		var overlapped: bool=false
		check(is_same(world.field_population,pop),key+" same visit")
		var before: int=0
		var began: int=Time.get_ticks_msec()
		while before<count and Time.get_ticks_msec()-began<20000:
			world.max_hp=99999999;world.hp=99999999
			OS.delay_usec(3000)
			var pooled: Array=pop.available.duplicate()
			await process_frame
			var now: int=slots.filter(living).size()
			check(now-before<=1,"%s: at most one new monster per frame (%d)"%[key,now-before])
			# What the frame of the kills and the next one built shows by here.
			if Engine.get_process_frames()<=died+2: overlapped=overlapped or now>before or pop.views_ahead.built!=ahead.built
			for slot: Dictionary in slots:
				if not living(slot) or slot.has("seen_life") and slot.seen_life==slot.monster.life_id*1000000+slot.monster.get_instance_id()%1000000: continue
				slot.seen_life=slot.monster.life_id*1000000+slot.monster.get_instance_id()%1000000
				# Which bodies are left in the pool is shared with the field's other
				# monsters; a refill builds a new one only when none is.
				var from_pool: bool=pooled.has(slot.monster)
				check(from_pool or pooled.is_empty(),"%s: no new body beside %d pooled ones"%[key,pooled.size()])
				reused+=int(from_pool)
				var at: Vector2=slot.monster.home_position
				check(field.walkable(at) and not field.is_safe(at) and at.distance_to(world.player.global_position)>=HOTSPOTS.PLAYER_DISTANCE,"%s: open floor away from the player"%key)
				check(str(slot.region.monster_types[0]).contains(":npc:%d:"%slot.monster.source_m_npc_id) and not slot.monster.shows_boss_marker(),"%s: the slot's own original monster"%key)
			before=now
		var took: float=(Time.get_ticks_msec()-began)/1000.0
		slowest=maxf(slowest,took)
		if not check(before==count,"%s refilled in view: %d of %d"%[key,before,count]): return
		check(not overlapped,"%s: no refill work in the frame of the kills and the next"%key)
		check(pop.views_ahead.used-ahead.used==count and pop.views_ahead.built-ahead.built==count and pop._prepared.is_empty(),"%s: every refill took the picture built the frame before: %s"%[key,pop.views_ahead])
		check(slots.all(func(slot: Dictionary) -> bool:return is_instance_valid(slot.monster.source_m_view) and slot.monster.source_m_view.visible and slot.monster.source_m_view.get_parent()==slot.monster),"%s: every refill shows its body"%key)
		check(slots.map(func(slot: Dictionary) -> int:return slot.region.hash())==region_before,"spawn regions are not rewritten")
		# Let the bodies finish so the next life can take them from the pool.
		var rest: int=Time.get_ticks_msec()
		var stuck:=func(body: Variant) -> bool:return is_instance_valid(body) and not body.is_queued_for_deletion() and not pop.available.has(body) and body.dead
		while Time.get_ticks_msec()-rest<2500 or (Time.get_ticks_msec()-rest<15000 and bodies.any(stuck)):
			world.max_hp=99999999;world.hp=99999999
			OS.delay_usec(3000)
			await process_frame
		# Another kind's first spawn may take a body and drop it again while its
		# own picture is not ready (monster.gd _reject_patch523_spawn).
		var left: Array=bodies.filter(stuck).map(func(body: TwilightMonster) -> Array:return [body.source_m_npc_id,str(body.get_parent()),snappedf(body.motion.death_clock,0.01),body.is_physics_processing()])
		check(bodies.size()==count and left.is_empty(),"%s: no body of round %d stays behind as a corpse: %s"%[key,round_id,left])
	await hunted(key,slots)
	check(slowest<8.0,"%s refills at once: %.2f s"%[key,slowest])
	check(reused>0,"%s reuses pooled actors: %d of %d"%[key,reused,count*ROUNDS])
	evidence[key]={"count":count,"slowest_refill_s":snappedf(slowest,0.01),"reused":reused,"rounds":ROUNDS}
