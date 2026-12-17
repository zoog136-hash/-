extends SceneTree
## Identical real floor views, validity checks, bag/quest/audio/HUD handlers.
## This fixture controls geometry (empty AStar test grid), not phone rendering.
const QA=preload("res://tests/qa_class_selection.gd")
class Reference extends TwilightLootPickupController:
	func _original_before(a: String,b: String)->bool:
		var current_a:bool=not manager.current_batch.is_empty() and str(manager.records[a].hunt_batch)==manager.current_batch
		var current_b:bool=not manager.current_batch.is_empty() and str(manager.records[b].hunt_batch)==manager.current_batch
		if current_a!=current_b:return current_a
		var da:int=roundi(player.global_position.distance_to(_destination(a))*10.0)
		var db:int=roundi(player.global_position.distance_to(_destination(b))*10.0)
		if da!=db:return da<db
		var ga:int=TwilightDropVisual.GRADES.find(str(manager.records[a].grade));var gb:int=TwilightDropVisual.GRADES.find(str(manager.records[b].grade))
		return ga>gb if ga!=gb else a<b
	func _ranked_candidates(automatic:bool,limit:int)->Array[String]:
		var ids:Array[String]=[]
		for id:String in manager.views.keys():
			if float(blocked.get(id,0))>clock:continue
			if automatic and bool(manager.records[id].get("player_dropped",false)):continue
			if manager.valid_view(manager.views[id]) and player.global_position.distance_to(_destination(id))<=SCAN_RADIUS:ids.append(id)
		ids.sort_custom(_original_before)
		return ids.slice(0,limit)

class SliceField extends Current523AdenSourceField:
	var requests: Array[Array] = []
	func line_clear(from: Vector2, to: Vector2) -> bool:
		return from == to
	func hunt_path_step(_from: Vector2, to: Vector2, work: Dictionary = {}) -> Dictionary:
		requests.append([to, work.is_empty()])
		if work.is_empty(): return {"pending":true, "work":{"fixture":true}}
		return {"pending":false, "path":PackedVector2Array([to])}

var failures:Array[String]=[]
var checks:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures.append(msg);printerr("GROUND_PICKUP_SHORTLIST_FAIL ",msg)
func _initialize()->void:run.call_deferred()
func stats(raw:Array)->Dictionary:
	var v:=raw.duplicate();v.sort();var over:=0;var tail:=0
	for x:int in v:
		if x>16000 and x<=50000:over+=1
		if x>50000:tail+=1
	return {"n":v.size(),"median_us":v[v.size()/2],"p95_us":v[ceili(v.size()*0.95)-1],"max_us":v[-1],"gt16_to50":over,"gt50":tail}
func spawn(w: Node,id:String,point:Vector2,grade:String,batch:String,dropped:bool)->void:
	var now:=Time.get_unix_time_from_system()
	var view: Button=w.ground_loot._commit_spawn({"map_id":w.ground_loot.current_map,"id":id,"state":"ground","item_name":"HP 물약","position":[point.x,point.y],"grade":grade,"hunt_batch":batch,"quantity":1,"created_at":now,"expires_at":now+900,"player_dropped":dropped})
	view.set("visible_since",Time.get_ticks_msec()-950)

func check_spatial_candidates(w: Node, live: TwilightLootPickupController, ref: Reference) -> void:
	w._clear_drops()
	ck(w.ground_loot.views.is_empty(), "fresh map before broad phase")
	w.ground_loot.current_batch = "hunt"
	for i: int in 280:
		spawn(w, "distant%d" % i, Vector2(1100 + i * 64, -512), "영웅", "hunt", false)
	for i: int in 12:
		spawn(w, "edge%d" % i, Vector2(-64 + (-460 if i % 2 else 460), -128), "일반", "hunt", i == 2)
	spawn(w, "just_outside", Vector2(396.1, -128), "영웅", "hunt", false)
	for off: Vector2 in [Vector2(-64, -128), Vector2(-64.25, -128), Vector2(1200, -512)]:
		w.player.global_position = off
		ck(w.ground_loot.nearby_view_ids(off, live.SCAN_RADIUS).size() < 32, "active-map broad phase excludes distant IDs")
		for auto: bool in [true, false]:
			for limit: int in [1, 8]:
				ck(live._ranked_candidates(auto, limit) == ref._ranked_candidates(auto, limit), "exact ties, boundary, negative cells and moving origin")
	w.ground_loot._remove("edge0")
	w.player.global_position = Vector2(-64, -128)
	ck(live._ranked_candidates(true, 8) == ref._ranked_candidates(true, 8), "removed drop never reappears")
	w._clear_drops()

func check_map_buckets(w: Node, live: TwilightLootPickupController, ref: Reference) -> void:
	var manager: TwilightGroundLootManager = w.ground_loot
	ck(manager.views.is_empty(), "no previous drops in map test")
	var first: String = manager.current_map
	var second := "m523_land_918273"
	w.player.global_position = Vector2.ZERO
	# Use identical coordinates on both maps, with enough local views to
	# exercise indexed lookup after each normal activation.
	for active: String in [first, second]:
		manager.activate(active)
		for i: int in 270:
			spawn(w, active + "-distant%d" % i, Vector2(520 + i % 15 * 7, (i / 15) * 7), "일반", "past", false)
		spawn(w, active + "-near", Vector2(-16, -16), "일반", "hunt", false)
		ck(live._ranked_candidates(false, 8) == [active + "-near"], "separate overlapping map floors")
	for active: String in [first, second, first]:
		manager.activate(active)
		ck(manager.nearby_view_ids(Vector2.ZERO, live.SCAN_RADIUS).size() == 1, "only current-map bucket after re-entry")
		for auto: bool in [false, true]:
			var ranked := live._ranked_candidates(auto, 8)
			ck(ranked == [active + "-near"] and ranked == ref._ranked_candidates(auto, 8), "map switch retains exact assignment")
	manager.clear_map(second)
	manager.clear_map(first)

func check_auto_slices(w: Node) -> void:
	w._clear_drops()
	var field := SliceField.new()
	w.field_map = field
	w.player.global_position = Vector2.ZERO
	w.player.clear_click_path()
	w.player.movement_locked = false
	w.player.auto_enabled = true
	var loot: TwilightLootPickupController = w.loot_pickup
	w.ground_loot.current_batch = "slice_fixture"
	spawn(w,"sliced",Vector2(120,0),"일반","slice_fixture",false)
	ck(w._run_auto_ground_pickup() and loot.target_id=="sliced" and w.player.click_path.is_empty(),"pending AUTO pickup keeps the target without walking or collecting")
	w.ground_loot.records["sliced"].position = [160,0]
	ck(loot.run_auto() and field.requests.back()==[Vector2(160,0),true],"moving the drop discards the pending route")
	loot.tick(2.3)
	ck(loot.run_auto() and w.player.click_path==PackedVector2Array([Vector2(160,0)]),"route budget wait is not stuck movement")
	loot.cancel()
	ck(loot.run_auto() and field.requests.back()==[Vector2(160,0),true],"cancelled routes do not reach the next request")
	w.player.auto_enabled = false
	loot.tick(0.0)
	ck(loot.target_id.is_empty() and w.player.click_path.is_empty(),"turning AUTO off cancels the pending route")
	w.player.auto_enabled = true
	ck(loot.run_auto() and field.requests.back()==[Vector2(160,0),true],"turning AUTO back on starts with fresh work")
	var count := int(w.inventory.get("HP 물약",0))
	w.player.global_position = Vector2(160,0)
	ck(loot.run_auto() and int(w.inventory.get("HP 물약",0))==count+1 and not w.ground_loot.views.has("sliced"),"AUTO arrival grants the item exactly once")
	loot.cancel()
	w.player.auto_enabled = false
	w.field_map = null

func run()->void:
	var w: Node=load("res://Main.tscn").instantiate();root.add_child(w);w.set_process(false);w.player.set_physics_process(false)
	ck(QA.enter_game(w),"real Main before fixture")
	# With the original pack Main opens the 523 field deferred after entry;
	# a fixture field swapped in first made that open fail (pack run
	# 48417219584: "복귀할 지도와 캐릭터를 확인하지 못했습니다") and its population
	# read the fixture. Let it finish before replacing the field.
	await QA.wait_for_aden_source(self, w)
	# These checks rank and pick up drops on a fixture field: close the 523
	# session that just opened so the fixture is the only field.
	if w.current523_aden_play_active: w.close_current523_aden_play(false)
	w.field_population.set_process(false);w.player.auto_enabled=false;w._clear_monsters();w._clear_drops()
	w.field_map=null;w.astar=AStarGrid2D.new();w.astar.region=Rect2i(-40,-40,80,80);w.astar.update()
	# The no-map Core route can leave current_map empty. Give this fixture
	# an explicit land so the world's normal _clear_drops clears each sample.
	w.ground_loot.activate("m523_land_918272")
	w.player.global_position=Vector2.ZERO
	var live:TwilightLootPickupController=w.loot_pickup
	var ref:=Reference.new();ref.configure(w,w.ground_loot)
	var report:Dictionary={}
	var fps_cap:int=Engine.max_fps
	# The frame budget concerns work. Also allow the production 60 FPS cap
	# as a second experiment, where a 16.67 ms present interval is expected.
	if OS.get_environment("TWILIGHT_PICKUP_UNCAPPED")=="1":Engine.max_fps=0
	var bench:=OS.get_environment("TWILIGHT_PICKUP_RANK_BENCH")=="1"
	for n:int in ([4,32,128] if bench else [32]):
		w._clear_drops();w.ground_loot.current_batch="new"
		var rs:Dictionary={"before_scan":[],"after_scan":[],"before_action":[],"after_action":[],"before_next_frame":[],"after_next_frame":[]}
		for i:int in n:
			var pos:=Vector2.from_angle(float(i)*2.399963)*float(100+(i*71)%300)
			if i<2:pos=Vector2(200,0) # exact distance and grade ties
			spawn(w,"far%03d"%i,pos,"일반" if i%3!=0 else "영웅","new" if i%2==0 else "prior",i%7==0)
		for c:TwilightLootPickupController in [live,ref]:c.blocked={"far002":c.clock+10}
		for batch:String in ["","new"]:
			w.ground_loot.current_batch=batch
			for off:Vector2 in [Vector2.ZERO,Vector2(50,23)]:
				w.player.global_position=off
				for auto:bool in [true,false]:
					for lim:int in [1,8]:ck(live._ranked_candidates(auto,lim)==ref._ranked_candidates(auto,lim),"priority including old batch, collect mode, ties, position and blocked")
		w.ground_loot.current_batch="new";w.player.global_position=Vector2.ZERO
		for j:int in (100 if bench else 2):
			for tag:String in (["before","after"] if j%2==0 else ["after","before"]):
				var owner:TwilightLootPickupController=ref if tag=="before" else live
				w.loot_pickup=owner;owner.cancel();w.player.clear_click_path()
				spawn(w,"near",Vector2(0,0),"영웅","new",false)
				var start:=Time.get_ticks_usec();var selected:=owner._ranked_candidates(false,1);rs[tag+"_scan"].append(Time.get_ticks_usec()-start)
				ck(selected==["near"],"repeated exact nearest target")
				var count:=int(w.inventory.get("HP 물약",0))
				# No benchmark pre-scan inside either button-to-next-frame interval.
				await process_frame
				start=Time.get_ticks_usec();var handled:=owner.request_nearby()
				rs[tag+"_action"].append(Time.get_ticks_usec()-start)
				ck(handled and int(w.inventory.get("HP 물약",0))==count+1 and not w.ground_loot.views.has("near"),"button to real bag grant, no wait or duplicate")
				await process_frame
				rs[tag+"_next_frame"].append(Time.get_ticks_usec()-start)
				owner.cancel()
		for key:String in rs:rs[key]=stats(rs[key])
		report[str(n)]=rs
	w.loot_pickup=live
	check_spatial_candidates(w, live, ref)
	check_map_buckets(w, live, ref)
	check_auto_slices(w)
	w.queue_free();await process_frame
	print("GROUND_PICKUP_SHORTLIST_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"samples":report,"engine_cap":Engine.max_fps,"normal_cap":fps_cap}))
	quit(0 if failures.is_empty() else 1)
