extends SceneTree
## Frame CPU cost, refill delay and memory of one hunting spot (headless, real
## time paced at 60 Hz). Runs on main as well as on a branch: it uses only the
## population's slots. Test-only: the player neither moves nor fights; a
## scripted hit kills the spot's monsters. No spawn, drop or monster value is
## changed.
##   --territory=<Territories.ID>  the measured spot (default 258732)
##   --mode=single|sweep|idle      one kill per --every seconds, every living
##                                 monster of the spot per --every, or no kill
##   --stand=<Territories.ID>      where the player stands (default: the spot)
##   --seconds=20 --every=0.5
const QA=preload("res://tests/qa_class_selection.gd")
const HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const FRAME_USEC: int=16667
var world: Node

func _initialize() -> void: run.call_deferred()

func arg(key: String,fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--"+key+"="): return value.split("=",true,1)[1]
	return fallback

func stats(values: Array) -> Dictionary:
	if values.is_empty(): return {"n":0}
	var sorted: Array=values.duplicate();sorted.sort()
	var total: float=0.0
	for v: float in sorted: total+=v
	return {"n":sorted.size(),"mean":snappedf(total/sorted.size(),0.001),"p50":snappedf(sorted[sorted.size()/2],0.001),"p95":snappedf(sorted[int(sorted.size()*0.95)],0.001),"p99":snappedf(sorted[int(sorted.size()*0.99)],0.001),"max":snappedf(sorted[-1],0.001)}

func spot(ids: Array) -> Array:
	return world.field_population.slots.filter(func(slot: Dictionary) -> bool:
		return int(slot.region.get("source_territory_id",0)) in ids and str(slot.region.get("mode",""))=="normal")

func living(slot: Dictionary) -> bool:
	return is_instance_valid(slot.monster) and not slot.monster.dead

func run() -> void:
	seed(20261221)
	root.size=Vector2i(2000,897)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	if not QA.enter_game(world): printerr("HOTSPOT_BENCH_FAIL enter");quit(1);return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.rng.seed=20261221
	var ids: Array=Array(arg("territory","258732").split(",")).map(func(v: String) -> int:return int(v))
	var slots: Array=spot(ids)
	if slots.is_empty(): printerr("HOTSPOT_BENCH_FAIL no slots");quit(1);return
	var mode: String=arg("mode","single")
	var field: Object=world.field_map
	var stand: Array=spot([int(arg("stand",str(ids[0])))])
	var box: Rect2i=stand[0].region.source_rect
	var land: Dictionary=field.nearest_clear_point(field.coordinates.to_world(Vector2(box.get_center())),12,func(p: Vector2) -> bool:return not field.is_safe(p))
	if not land.get("ok",false) or not await world.prepare_map_point(land.position): printerr("HOTSPOT_BENCH_FAIL landing");quit(1);return
	world.player.set_auto_enabled(false)
	world.player.set_physics_process(false)
	world.player.clear_click_path()
	world.player.global_position=land.position
	world.player.camera.reset_smoothing()
	world.refresh_map_after_jump()
	# First fill and cold banks are not measured.
	var settle: int=Time.get_ticks_msec()
	while Time.get_ticks_msec()-settle<16000:
		world.max_hp=99999999;world.hp=99999999
		OS.delay_usec(4000)
		await process_frame
	var filled: int=slots.filter(living).size()
	var every: int=int(float(arg("every","0.5"))*1000.0)
	var limit: int=int(float(arg("seconds","20"))*1000.0)
	var frames: Array=[];var pop_ms: Array=[];var delays: Array=[];var alive: Array=[];var builds: Array=[]
	var details: Dictionary={};var died: Dictionary={}
	var kills: int=0;var most: int=0;var visible_dead: int=0
	var began: int=Time.get_ticks_msec();var next: int=began+every
	HITCH.take_window(60)
	var memory: Array=[OS.get_static_memory_usage()/1048576.0,Performance.get_monitor(Performance.OBJECT_NODE_COUNT),Performance.get_monitor(Performance.OBJECT_COUNT)]
	var had: Dictionary={}
	for slot: Dictionary in slots: had[slot.slot_id]=living(slot)
	await process_frame
	while Time.get_ticks_msec()-began<limit:
		var now: int=Time.get_ticks_msec()
		world.max_hp=99999999;world.hp=99999999
		var born: int=0;var up: int=0
		for slot: Dictionary in slots:
			var is_up: bool=living(slot)
			if is_up:
				up+=1
				if not had[slot.slot_id]:
					born+=1
					if died.has(slot.slot_id): delays.append(float(now-died[slot.slot_id]));died.erase(slot.slot_id)
			had[slot.slot_id]=is_up
		alive.append(float(up));builds.append(float(born));most=maxi(most,born)
		if mode!="idle" and now>=next:
			next+=every
			for slot: Dictionary in slots:
				if not living(slot): continue
				slot.monster.take_damage(99999999)
				if not living(slot):
					kills+=1;died[slot.slot_id]=now;had[slot.slot_id]=false
				if mode=="single": break
		# The pacing sleep is outside the measured interval; the scripted kill
		# above is outside it too (loot and XP are the same on both sides).
		OS.delay_usec(maxi(0,FRAME_USEC-int((frames.back() if not frames.is_empty() else 5.0)*1000.0)))
		var started: int=Time.get_ticks_usec()
		await process_frame
		frames.append(float(Time.get_ticks_usec()-started)/1000.0)
	for part: String in str(HITCH.take_window(60).get("detail_top","")).split(",",false):
		if part.get_slice(".",0) in ["spawn","population","setup","view","sp2","cooked","source","kill"]: details[part.get_slice(":",0)]=part.get_slice(":",1)
	print("HOTSPOT_BENCH ",JSON.stringify({"territory":ids,"mode":mode,"slots":slots.size(),"filled":filled,"kills":kills,
		"frame_ms":stats(frames),"alive":stats(alive),"refill_ms":stats(delays),"unfilled":died.size(),"max_born_in_frame":most,"last_second_details":details,
		"monsters":world.monsters_root.get_child_count(),"pool":world.field_population.available.size(),
		"memory_mb":[snappedf(memory[0],0.1),snappedf(OS.get_static_memory_usage()/1048576.0,0.1)],"nodes":[memory[1],Performance.get_monitor(Performance.OBJECT_NODE_COUNT)],"objects":[memory[2],Performance.get_monitor(Performance.OBJECT_COUNT)]}))
	world.queue_free();await process_frame
	quit(0)
