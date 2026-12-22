extends SceneTree
## What one kill costs beside a hunting spot, on actual Main with the original
## pack: 8 s standing there, then the nearest ordinary monster dies every 0.5 s
## for 20 s. --lands=22852 --frames=1. TWILIGHT_FIELD_HOTSPOTS=0 kills the same
## number at the same place without the list. Headless, 60 Hz pace; run it alone
## on a quiet machine, several times. Lines "FAIR": kill_call (take_damage), k0
## (the frame after it) .. k3, other, refill_ms, ahead_ms, and the names of k0.
## Test-only: HP is held up, travel conditions are waived, and the kills carry
## no player strike (as a skill's).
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

const HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
func details() -> Dictionary:
	var out: Dictionary={}
	for key: String in HITCH._window_details: out[key]=float(HITCH._window_details[key][0])/1000.0
	return out

func mean(v: Array) -> float:
	var t: float=0.0
	for x: float in v: t+=x
	return snappedf(t/maxi(1,v.size()),0.01)
func measure(label: String,seconds: float,kill: bool) -> void:
	var by: Dictionary={};var phys: Dictionary={};var kills: int=0;var spawns: int=0;var total: float=0.0;var frames: int=0;var kill_ms: Array=[]
	var held: Dictionary={};var refill: Array=[];var ahead: Array=[]
	var secs: Dictionary={};var dets: Dictionary={}
	var began: int=Time.get_ticks_msec();var next: int=began+500;var last: float=5.0;var since: int=99
	var pop: Node=world.field_population
	while Time.get_ticks_msec()-began<seconds*1000.0:
		hold();since+=1
		var spent: float=0.0
		if kill and Time.get_ticks_msec()>=next:
			next+=500
			var best: Dictionary={};var far: float=INF
			for slot: Dictionary in pop.slots:
				if living(slot) and str(slot.region.mode)=="normal":
					var d: float=slot.monster.global_position.distance_to(world.player.global_position)
					if d<far: far=d;best=slot
			if not best.is_empty():
				var k: int=Time.get_ticks_usec()
				best.monster.take_damage(99999999)
				spent=float(Time.get_ticks_usec()-k)/1000.0
				kill_ms.append(spent);since=0;kills+=1
		HITCH.take_window(1)
		OS.delay_usec(maxi(0,FRAME_USEC-int(last*1000.0)))
		var at: int=Time.get_ticks_usec();var pf: int=Engine.get_physics_frames()
		await process_frame
		last=float(Time.get_ticks_usec()-at)/1000.0
		total+=last+spent;frames+=1
		# FRAME_HITCH.frame() closes a frame at the START of the next one, after the
		# process_frame signal: what take_window() holds now names the PREVIOUS
		# frame. So each frame waits here for its own names.
		var d2: Dictionary=details()
		if not held.is_empty():
			var spawned: float=d2.get("spawn.total",0.0)
			if spawned>0.5: spawns+=1;refill.append(spawned)
			if d2.has("spawn.view_ahead"): ahead.append(d2["spawn.view_ahead"])
			var key: String="k%d"%held.since if held.since<4 else ("spawn" if spawned>0.5 else "other")
			by.get_or_add(key,[]).append(held.ms);phys.get_or_add(key,[]).append(held.steps)
			if held.since==0 or not kill:
				for x: String in d2: dets[x]=dets.get(x,0.0)+d2[x]
				for x: String in HITCH._window_sections: secs[x]=secs.get(x,0.0)+float(HITCH._window_sections[x])/1000.0
		held={"since":since,"ms":last,"steps":float(Engine.get_physics_frames()-pf)}
	var line: Dictionary={"label":label,"kills":kills,"spawns":spawns,"frames":frames,"busy_ms_per_s":snappedf(total/seconds,0.1),"refill_ms":stats(refill) if not refill.is_empty() else [],"refill_max":refill.max() if not refill.is_empty() else 0,"ahead_n":ahead.size(),"ahead_ms":stats(ahead) if not ahead.is_empty() else [],"kill_call":stats(kill_ms) if not kill_ms.is_empty() else []}
	for key: String in by: line[key]={"n":by[key].size(),"ms":stats(by[key]),"physics_steps":mean(phys[key])}
	var n: int=maxi(1,kills if kill else frames)
	var top: Array=dets.keys();top.sort_custom(func(a,c):return dets[a]>dets[c])
	line.details=top.slice(0,14).map(func(x):return "%s %.1f"%[x,dets[x]/n])
	var ts: Array=secs.keys();ts.sort_custom(func(a,c):return secs[a]>secs[c])
	line.sections=ts.slice(0,10).map(func(x):return "%s %.1f"%[x,secs[x]/n])
	print("FAIR ",JSON.stringify(line))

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
	for key: String in arg("lands","22792").split(","):
		var land: int=int(key)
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
			if n>best: best=n;spot=zone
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
			await measure("idle",8.0,false)
			await measure("kill",20.0,true)
		print("FLOOR ",JSON.stringify(row))
	world.queue_free();await process_frame
	quit(0)
