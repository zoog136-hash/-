extends SceneTree
## Crowd / boss frame budget benchmark (CPU side, run with --fixed-fps 60).
## Pulls the live Aden population around the player (a "many monsters"
## scene), lets auto hunt fight, and reports per-frame time plus the frame
## hitch log's per-section and per-detail costs. Optional `--crowd=N` and
## `--boss=<npc id>` (spawned next to the player half way through).
## Test-only: player HP reserve; no monster values or rules are changed.
const QA=preload("res://tests/qa_class_selection.gd")
const HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
var world: Node
var failures: Array[String]=[]

func _initialize() -> void: call_deferred("run")

func arg(name: String,fallback: String) -> String:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--"+name+"="): return value.split("=",true,1)[1]
	return fallback

var entered: int=0
func _on_entered(_node: Node) -> void: entered+=1

func measure(count: int,label: String) -> Dictionary:
	if not world.monsters_root.child_entered_tree.is_connected(_on_entered): world.monsters_root.child_entered_tree.connect(_on_entered)
	entered=0
	var times: PackedFloat64Array=[]
	var counters: Dictionary={}
	HITCH.take_window(int(arg("top","12")))
	var windows: Array=[]
	for frame: int in range(count):
		var start: int=Time.get_ticks_usec()
		await process_frame
		times.append(float(Time.get_ticks_usec()-start)/1000.0)
		for key: String in HITCH._counters: counters[key]=int(counters.get(key,0))+int(HITCH._counters[key])
		if frame%120==119: windows.append(HITCH.take_window(int(arg("top","12"))))
	var sorted:=times.duplicate();sorted.sort()
	var over16:=0
	var total:=0.0
	for t: float in times:
		total+=t
		if t>16.0: over16+=1
	var result: Dictionary={"ai_users":world.ai_users.actors.size(),"label":label,"frames":count,"mean_ms":snappedf(total/count,0.01),"median_ms":snappedf(sorted[count/2],0.01),"p95_ms":snappedf(sorted[int(count*.95)],0.01),"max_ms":snappedf(sorted[-1],0.01),"over16":over16,"monsters":world.monsters_root.get_child_count(),"actors_entered":entered,"counters":counters,"windows":windows}
	print("CROWD_BENCH ",JSON.stringify(result))
	return result

func live_near(radius: float) -> int:
	var n:=0
	for actor: Node in world.monsters_root.get_children():
		if actor is TwilightMonster and not actor.dead and actor.global_position.distance_to(world.player.global_position)<=radius: n+=1
	return n

func region_point(region: Dictionary) -> Vector2:
	if region.get("source_rect") is Rect2i:
		var box: Rect2i=region.source_rect
		var field: Object=world.field_map
		for i: int in range(200):
			var p: Vector2=field.coordinates.to_world(Vector2(world.rng.randi_range(box.position.x,box.end.x-1),world.rng.randi_range(box.position.y,box.end.y-1)))
			if field.walkable(p) and not field.is_safe(p): return p
		return Vector2.INF
	return world.field_map.sample_spawn(str(region.id),world.rng)

func go_to(region: Dictionary) -> void:
	var point: Vector2=region_point(region)
	if not point.is_finite(): print("CROWD_BENCH_NO_POINT ",region.keys());return
	var walk: bool=world.field_map.walkable(point)
	if not walk:
		var near: Vector2=world._random_walkable_position(point,0.0,500.0)
		print("CROWD_BENCH_POINT ",point," walk=false near=",near," walk_near=",world.field_map.walkable(near))
		point=near
	world.player.global_position=point
	print("CROWD_BENCH_SET ",point," now=",world.player.global_position)
	world.player.camera.position_smoothing_enabled=false
	world.player.camera.force_update_scroll()
	for i: int in range(30): await process_frame

func draw_calls(frames: int=6) -> int:
	var best:=0
	for i: int in range(frames):
		await process_frame
		best=maxi(best,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	return best

## Draw calls of the same view with one layer hidden at a time (rendered runs).
func draw_breakdown() -> void:
	world.process_mode=Node.PROCESS_MODE_DISABLED
	var all: int=await draw_calls()
	var rows: Dictionary={"all":all}
	var groups: Dictionary={"hud":[world.hud],"monsters":[world.monsters_root],"player":[world.player],"map":[world.field_renderer]}
	for key: String in groups:
		var hidden: Array=[]
		for node: Variant in groups[key]:
			if node is CanvasItem and (node as CanvasItem).visible: (node as CanvasItem).hide();hidden.append(node)
			elif node is CanvasLayer and (node as CanvasLayer).visible: (node as CanvasLayer).hide();hidden.append(node)
		rows[key]=all-await draw_calls()
		for node: Variant in hidden: node.show()
	var per: Dictionary={}
	for child: Node in world.monsters_root.get_children():
		if child is TwilightMonster and child.visible:
			var n:=0
			for c: Node in child.find_children("*","CanvasItem",true,false):
				if (c as CanvasItem).is_visible_in_tree(): n+=1
			per[child.monster_name]=n
	rows["visible_canvas_items_per_monster"]=per
	print("CROWD_BENCH_DRAWS ",JSON.stringify(rows))
	world.process_mode=Node.PROCESS_MODE_INHERIT

## Times the player-hit handler directly (each step is a "pchit." detail).
func hit_profile(count: int) -> void:
	var attacker: TwilightMonster=null
	for child: Node in world.monsters_root.get_children():
		if child is TwilightMonster and not child.dead: attacker=child;break
	if attacker==null: print("CROWD_BENCH_HITS none");return
	await process_frame
	HITCH.take_window(40)
	var started: int=Time.get_ticks_usec()
	for i: int in range(count):
		world.hp=999999
		world._on_player_hit(attacker,50,"melee")
	var total: float=float(Time.get_ticks_usec()-started)/count
	await process_frame
	var window: Dictionary=HITCH.take_window(40)
	print("CROWD_BENCH_HITS ",JSON.stringify({"usec_per_hit":total,"detail":window.detail_top}))

func run() -> void:
	seed(20261207)
	# --android_loader=1: the phone's loader setting (worker role builds off,
	# input preparation on), see sp2_background_loader.gd `enabled`.
	if arg("android_loader","0")=="1": preload("res://scripts/resources/sp2_background_loader.gd").enabled=false
	# --screen_copy=0: the phone's compositor (no screen copy on Android, the
	# setting the cooked actor pack was made with), see source_sp2_compositor.gd.
	if arg("screen_copy","")=="0": preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available=false
	root.size=Vector2i(1280,720)
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	print("CROWD_BENCH_STEP start")
	if not QA.enter_game(world): failures.append("enter game")
	print("CROWD_BENCH_STEP entered")
	await QA.wait_for_aden_source(self,world)
	print("CROWD_BENCH_STEP aden")
	world.save_timer=-100000
	for i: int in range(120): await process_frame
	print("CROWD_BENCH_STEP warm")
	var map_id: String=arg("map","escaros_world")
	if world.active_map_id!=map_id:
		world._set_map(map_id,false)
		for i: int in range(120): await process_frame
	print("CROWD_BENCH_STEP map=",world.active_map_id," play=",world.current523_aden_play_active," problem=",world.current523_aden_play_problem," source=",world.current523_aden_source_active()," pop=",world.field_population.name," monsters=",world.monsters_root.get_child_count()," summary=",JSON.stringify(world._current523_aden_play_controller.spawn_summary if world._current523_aden_play_controller!=null else {}).left(600))
	world.hp=999999;world.max_hp=999999
	# --ai_users=0|1 and --ai_count=N: same scene with or without AI users.
	if arg("ai_users","")=="0": world.ai_users.set_enabled(false)
	elif arg("ai_users","")=="1":
		var rules: Dictionary=world.AI_USER_STATE.rules()
		if arg("ai_count","")!="": rules.population.per_field=int(arg("ai_count","5"))
		world.ai_users.set_enabled(true)
	var pop: Node=world.field_population
	var regions: Dictionary={}
	for slot: Dictionary in pop.slots:
		var region: Dictionary=slot.region
		var key: String=str(region.get("id",""))
		if not regions.has(key): regions[key]={"region":region,"slots":0}
		regions[key].slots+=1
	var best: Dictionary={}
	var boss_region: Dictionary={}
	for key: String in regions:
		var row: Dictionary=regions[key]
		if str(row.region.get("mode","normal"))=="boss":
			if boss_region.is_empty(): boss_region=row.region
			continue
		if best.is_empty() or int(row.slots)>int(best.slots): best=row
	if arg("pick","dense")=="dense":
		var centers: Array=[]
		for key: String in regions:
			var row: Dictionary=regions[key]
			if str(row.region.get("mode","normal"))=="boss": continue
			var p: Vector2=region_point(row.region)
			if p.is_finite(): centers.append([p,int(row.slots),row])
		var top:=-1
		for c: Array in centers:
			var n:=0
			for d: Array in centers:
				if (c[0] as Vector2).distance_to(d[0])<=700.0: n+=int(d[1])
			if n>top: top=n;best=c[2]
		print("CROWD_BENCH_DENSE slots_within_700=",top)
	print("CROWD_BENCH_STEP slots=",pop.slots.size()," regions=",regions.size()," boss=",not boss_region.is_empty())
	if best.is_empty(): failures.append("no hunting region");quit(1);return
	print("CROWD_BENCH_REGIONS ",regions.size()," best=",best.slots)
	await go_to(best.region)
	print("CROWD_BENCH_ARRIVED ",world.player.global_position)
	var wait:=0
	while wait<1800 and live_near(700.0)<int(arg("crowd","20")):
		await process_frame;wait+=1
	print("CROWD_BENCH_SETUP ",JSON.stringify({"map":world.active_map_id,"region":str(best.region.get("id","")),"slots":best.slots,"near":live_near(700.0),"population":world.monsters_root.get_child_count(),"wait_frames":wait}))
	var co: Object=world.field_map.coordinates
	var src: Vector2=co.to_source(world.player.global_position)
	print("CROWD_BENCH_CELL dx40=",co.to_world(src+Vector2(40,0)).distance_to(world.player.global_position)," dy40=",co.to_world(src+Vector2(0,40)).distance_to(world.player.global_position)," diag40=",co.to_world(src+Vector2(40,40)).distance_to(world.player.global_position))
	world.player.set_auto_enabled(true)
	for i: int in range(60): await process_frame
	var results: Array=[]
	results.append(await measure(int(arg("frames","600")),"crowd"))
	if arg("draws","0")=="1": await draw_breakdown()
	if int(arg("hits","0"))>0: await hit_profile(int(arg("hits","0")))
	if not boss_region.is_empty() and arg("boss","1")=="1":
		await go_to(boss_region)
		results.append(await measure(int(arg("frames","600")),"boss"))
		var bosses:=0
		for actor: Node in world.monsters_root.get_children():
			if actor is TwilightMonster and actor.is_boss and not actor.dead: bosses+=1
		print("CROWD_BENCH_BOSSES ",bosses," region=",str(boss_region.get("id","")))
	print("CROWD_BENCH_RESULT ",JSON.stringify({"failures":failures,"runs":results.size()}))
	world.queue_free();await process_frame
	quit(0 if failures.is_empty() else 1)
