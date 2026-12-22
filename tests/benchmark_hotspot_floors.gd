extends SceneTree
## Living monsters around the busiest listed hunting spot of each given Land,
## on actual Main with the original pack. --lands=a,b,... ; --frames=1 adds the
## frame CPU cost standing there and while one spot monster dies every 0.5 s
## (headless, 60 Hz pace; run one process at a time for these).
## --spots=key,... measures those spots of the list instead. The switch
## TWILIGHT_FIELD_HOTSPOTS=0 gives the same places without the list. Test-only:
## the player's HP is held up and travel conditions are waived.
const QA=preload("res://tests/qa_class_selection.gd")
const HOTSPOTS=preload("res://scripts/maps/field_hotspots523.gd")
const POPULATION=preload("res://scripts/maps/field_population.gd")
const FRAME_USEC: int=16667
var world: Node

func _initialize() -> void: run.call_deferred()

func arg(key: String,fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--"+key+"="): return value.split("=",true,1)[1]
	return fallback

func living(slot: Dictionary) -> bool:
	return is_instance_valid(slot.monster) and not slot.monster.dead

func hold() -> void:
	world.max_hp=99999999;world.hp=99999999

func idle(msec: int) -> void:
	var began: int=Time.get_ticks_msec()
	while Time.get_ticks_msec()-began<msec:
		hold();OS.delay_usec(3000)
		await process_frame

func stats(values: Array) -> Array:
	values.sort()
	var total: float=0.0
	for v: float in values: total+=v
	return [snappedf(total/values.size(),0.01),snappedf(values[int(values.size()*0.95)],0.01),snappedf(values[int(values.size()*0.99)],0.01)]

func measure(slots: Array,seconds: float,kill: bool) -> Dictionary:
	var frames: Array=[];var last: float=5.0;var kills: int=0
	var began: int=Time.get_ticks_msec();var next: int=began+500
	while Time.get_ticks_msec()-began<seconds*1000.0:
		hold()
		if kill and Time.get_ticks_msec()>=next:
			next+=500
			for slot: Dictionary in slots:
				if living(slot): slot.monster.take_damage(99999999);kills+=1;break
		OS.delay_usec(maxi(0,FRAME_USEC-int(last*1000.0)))
		var at: int=Time.get_ticks_usec()
		await process_frame
		last=float(Time.get_ticks_usec()-at)/1000.0
		frames.append(last)
	return {"mean_p95_p99":stats(frames),"kills":kills}

func run() -> void:
	seed(20261222)
	root.size=Vector2i(2000,897)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world);current_scene=world
	world.save_timer=-100000
	if not QA.enter_game(world): printerr("FLOORS_FAIL enter");quit(1);return
	await QA.wait_for_aden_source(self,world)
	world.level=95
	world.player.set_auto_enabled(false)
	world.player.set_physics_process(false)
	var places: Dictionary={}
	for zone: Dictionary in HOTSPOTS.document().zones: places.get_or_add(int(zone.land),[]).append(zone)
	var waive: Array=world.MAP523_ARRIVAL_WAIVE+world.DUNGEON523_ENTRY_WAIVE+["OkPVPRevengeTeleport","NoHellKillCount"]
	var jobs: Array=[]
	if arg("spots","").is_empty():
		for key: String in arg("lands","22792").split(","): jobs.append([int(key),""])
	else:
		for key: String in arg("spots","").split(","):
			for land_id: int in places:
				for zone: Dictionary in places[land_id]:
					if zone.key==key: jobs.append([land_id,key])
	for job: Array in jobs:
		var land: int=job[0]
		var row: Dictionary={"land":land,"spots":places[land].size()}
		var first: Array=places[land][0].territories[0].rect
		var moved: Dictionary=world.content523_enter_land(land,[int(first[0]),int(first[1]),int(first[0]+first[2])-1,int(first[1]+first[3])-1],waive)
		if not moved.get("ok",false): row.entry=str(moved.get("reason",""));print("FLOOR ",JSON.stringify(row));continue
		await idle(500)
		var pop: Node=world.field_population
		# The spot with most ordinary slots whose zones are active there.
		var best: int=-1;var spot: Dictionary={}
		for zone: Dictionary in places[land]:
			var r: Array=zone.territories[0].rect
			var center:=Vector2(r[0]+r[2]*0.5,r[1]+r[3]*0.5)
			var n: int=pop.slots.filter(func(slot: Dictionary) -> bool:return str(slot.region.mode)!="boss" and Rect2(slot.region.source_rect).grow(40).has_point(center)).size()
			if zone.key==job[1] or (job[1]=="" and n>best): best=n;spot=zone
		var field: Object=world.field_map
		var q: Array=spot.territories[0].rect
		var landing: Dictionary=field.nearest_clear_point(field.coordinates.to_world(Vector2(q[0]+q[2]/2,q[1]+q[3]/2)),16,func(p: Vector2) -> bool:return not field.is_safe(p))
		if not landing.get("ok",false) or not await world.prepare_map_point(landing.position): row.entry="no landing";print("FLOOR ",JSON.stringify(row));continue
		world.player.clear_click_path()
		world.player.global_position=landing.position
		world.player.camera.reset_smoothing()
		world.refresh_map_after_jump()
		var ids: Array=spot.territories.map(func(t: Dictionary) -> int:return int(t.id))
		var slots: Array=pop.slots.filter(func(slot: Dictionary) -> bool:return int(slot.region.source_territory_id) in ids and slot.region.mode=="normal")
		# Cold original banks are prepared first; then the neighbours settle.
		var arrived: int=Time.get_ticks_msec()
		await idle(8000)
		while Time.get_ticks_msec()-arrived<60000 and not slots.all(living): await idle(500)
		row.filled_s=snappedf((Time.get_ticks_msec()-arrived)/1000.0,0.1)
		await idle(4000)
		var extent: Vector2=root.get_visible_rect().size/world.player.camera.zoom
		var view:=Rect2(world.player.camera.get_screen_center_position()-extent*0.5,extent)
		var on_screen: int=0;var awake: int=0;var alive: int=0
		for actor: Node in world.monsters_root.get_children():
			if not actor is TwilightMonster or actor.dead: continue
			alive+=1;on_screen+=int(view.has_point(actor.global_position));awake+=int(actor.is_physics_processing())
		row.merge({"spot":spot.key,"title":spot.title,"active_slots":best,"spot_slots":slots.size(),"spot_alive":slots.filter(living).size(),"alive":alive,"on_screen":on_screen,"awake":awake,"cap":POPULATION.MAX_AWAKE,"same_land":world.field_map==field})
		if arg("frames","0")=="1":
			row.idle=await measure(slots,12.0,false)
			row.killing=await measure(slots,12.0,true)
		print("FLOOR ",JSON.stringify(row))
	world.queue_free();await process_frame
	quit(0)
