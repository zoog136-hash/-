extends SceneTree
## Real Main at 2000x897 on the installed 523 pack: the player walks straight
## through obstacles freed by the small-obstacle pass (V1 2026-12-20, V2
## 2026-12-21): single tiles in 기란 and 아덴 villages and 3-4 tile rock
## clusters in 용의 계곡, the northern desert and the elven forest, by touch and
## by a click route, while a cell of a large structure (a wall of 아덴 village,
## part of a 3000+ cell component) stays blocked.
## Run with --source523-pack. Uses only field/world APIs that predate the
## rule, so the same file fails on the base commit and passes on the head.
const QA = preload("res://tests/qa_class_selection.gd")
## Each spot: [start, finish] source cells on one row through the obstacle.
const SPOTS := {"giran_village": [Vector2i(33337,32794), Vector2i(33342,32794)],
	"aden_village": [Vector2i(33871,33097), Vector2i(33876,33097)],
	"dragon_valley_4tile": [Vector2i(33272,32263), Vector2i(33280,32263)],
	"north_desert_3tile": [Vector2i(32859,33102), Vector2i(32866,33102)],
	"elven_forest_4tile": [Vector2i(33078,32296), Vector2i(33088,32296)],
	# Listed props of 17 to 32 edges (aden_small_props523.gd, 2026-12-24).
	"prop_crystal": [Vector2i(32732,33264), Vector2i(32739,33264)],
	"prop_flowerbed": [Vector2i(33642,32674), Vector2i(33649,32674)],
	"prop_log": [Vector2i(32815,32652), Vector2i(32824,32652)],
	"prop_boat": [Vector2i(33884,33461), Vector2i(33891,33461)],
	"prop_snow_rock": [Vector2i(34029,32339), Vector2i(34038,32339)],
	# Named: the pumpkin carriage of 기란 (74 edges).
	"prop_carriage": [Vector2i(33425,32813), Vector2i(33436,32813)]}
## Of the same size but no prop: a hut, a watchtower and a tent stay closed.
const CLOSED := {"hut": Vector2i(33587,33199), "watchtower": Vector2i(34078,32260), "tent": Vector2i(32480,33675)}
const MONSTER = preload("res://scenes/Monster.tscn")
## A wall of the original three cells deep. Its front row (x 33858) is open
## ground: only its upper right edge is blocked.
const WALL := Vector2i(33859,33112)
var world: Node
var failures: Array[String] = []
var results: Dictionary = {}

func _initialize() -> void: call_deferred("run")

func check(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)
		print("SMALL_OBSTACLE_WALK_FAIL ", what)

func _blocked_raw(field: Variant, cell: Vector2i) -> bool:
	var pair: Array = field.source_cell_info(cell).get("raw_pair", [])
	return pair.size() == 2 and ((int(pair[0]) | int(pair[1])) & 1) != 0

## The walk measures the ground alone: no monster of this place stands in the way
## or holds the player (a 바실리스크 of the northern desert petrifies for up to
## 7 s), and what one did during the wait before ends here.
## AI users stay away too: cleared only, they come back during the walk and push
## the walker aside.
func quiet_field() -> void:
	world.ui_preferences[world.ai_users.SETTING_ENABLED] = false
	world.field_population.set_process(false)
	world.ai_users.clear_actors()
	world._clear_monsters()
	world.patch523_npc_spells.clear()
	for timer: String in ["stun_remaining","hold_remaining","fear_remaining"]: world.player.set(timer,0.0)

func cross(name: String, spot: Array, manual: bool) -> void:
	var field: Variant = world.field_map
	var start: Vector2 = field.coordinates.to_world(Vector2(spot[0]))
	var finish: Vector2 = field.coordinates.to_world(Vector2(spot[1]))
	var obstacle: Array[Vector2i] = []
	for x: int in range(spot[0].x, spot[1].x + 1):
		if _blocked_raw(field, Vector2i(x, spot[0].y)): obstacle.append(Vector2i(x, spot[0].y))
	var open: bool = not obstacle.is_empty()
	for cell: Vector2i in obstacle: open = open and field.walkable(field.coordinates.to_world(Vector2(cell)))
	var route: PackedVector2Array = world.find_world_path(start,finish)
	var direct: bool = route.size() == 1 and field.line_clear(start,finish)
	var actor: Variant = world.player
	actor.clear_click_path()
	actor.velocity = Vector2.ZERO
	actor.global_position = start
	if manual: actor.set_touch_vector(start.direction_to(finish))
	elif not route.is_empty(): actor.set_click_path(route,finish)
	var crossed := false
	var arrived := false
	var deviation := 0.0
	for i in 300:
		await physics_frame
		world.hp = world.max_hp
		var here: Vector2 = actor.global_position
		if field.world_to_cell(here) + field.coordinates.origin in obstacle: crossed = true
		deviation = maxf(deviation, absf(start.direction_to(finish).cross(here-start)))
		if here.distance_to(finish) <= 7:
			arrived = true
			break
	actor.set_touch_vector(Vector2.ZERO)
	actor.clear_click_path()
	actor.velocity = Vector2.ZERO
	var key: String = name + (":touch" if manual else ":route")
	results[key] = {"obstacle_cells":obstacle.size(),"obstacle_open":open,"direct_route":direct,"crossed":crossed,"arrived":arrived,"deviation":snappedf(deviation,0.01)}
	print("SMALL_OBSTACLE_WALK ", key, " ", JSON.stringify(results[key]))
	check(open, key + ": obstacle cells walkable")
	check(direct, key + ": straight route through the obstacle")
	check(crossed and arrived and deviation < 3.0, key + ": player walks through the obstacle")

## The player's walk (cross), a monster's walk, the search of auto hunting and
## the line of sight must all give the same answer at this obstacle.
func agree(name: String, spot: Array) -> void:
	var field: Variant = world.field_map
	var start: Vector2 = field.coordinates.to_world(Vector2(spot[0]))
	var finish: Vector2 = field.coordinates.to_world(Vector2(spot[1]))
	check(world._has_line_of_sight_world(start,finish) and world._has_line_of_sight_world(finish,start), name + ": seen across the obstacle, both ways")
	var hunt: Dictionary = field.hunt_path_step(start,finish)
	check(not bool(hunt.get("pending",false)) and (hunt.path as PackedVector2Array).size() == 1, name + ": auto hunting takes the straight way")
	# The player stands where the walk ended; bodies do not pass each other.
	world.player.global_position = start + finish.direction_to(start) * 100.0
	# Nor do the monsters and AI users that live here.
	quiet_field()
	await process_frame
	var monster: Variant = MONSTER.instantiate()
	world.add_child(monster)
	monster.set_physics_process(false)
	monster.world_controller = world
	monster.move_speed = 120.0
	monster.global_position = start
	var deviation := 0.0
	for i in 400:
		await physics_frame
		monster.repath_cooldown -= 1.0 / 60.0
		monster._move_toward(finish,1.0 / 60.0)
		deviation = maxf(deviation, absf(start.direction_to(finish).cross(monster.global_position-start)))
		if monster.global_position.distance_to(finish) <= 9: break
	check(world.ai_users.actors.is_empty(), name + ": nobody else came onto the walk")
	check(monster.global_position.distance_to(finish) <= 9 and deviation < 3.0, name + ": a monster walks through the obstacle (%.1f px left, %.1f px aside)" % [monster.global_position.distance_to(finish), deviation])
	monster.queue_free()
	world.field_population.set_process(true)

## Every navigation row the field holds (worker result, arrival preparation or
## main-thread fallback) against the main-thread computation of the same bytes.
func _identical(field: Variant, counts: Array[int]) -> void:
	for member: String in field._raw_cache:
		var row: Dictionary = field._raw_cache[member]
		var origin: Vector2i = field.source_origins.get(member, Vector2i(-1,-1))
		if field.EDGE != null and field.edge_rule:
			counts[1] += 1
			if row.get("walk_bits") == field.EDGE.build(row.sections.attributes, row.sections.floor, field._neighbour_reader(origin), true, field.small_props(member)).bits: counts[0] += 1
			else: print("SMALL_OBSTACLE_WALK_FAIL differs from the edge rule: ", member)
			continue
		var cells: PackedInt32Array = field.small_obstacle_local_cells(origin, row.sections.attributes, row.sections.floor)
		var expected: PackedByteArray = (row.sections.attributes as PackedByteArray).duplicate()
		for cell: int in cells: expected.encode_u32(cell * 4, expected.decode_u32(cell * 4) & ~0x00010001)
		var walk: PackedByteArray = row.get("walk_attributes", row.sections.attributes)
		counts[1] += 1
		if walk == expected: counts[0] += 1
		else: print("SMALL_OBSTACLE_WALK_FAIL differs from V2: ", member)

func _pack_given() -> bool:
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): return true
	return false

func run() -> void:
	if not _pack_given():
		# CI has no private pack: reported as skipped.
		print("SMALL_OBSTACLE_WALK_RESULT ", JSON.stringify({"result":"SKIPPED","skipped":true,"skip_reason":"needs --source523-pack","failures":[]}))
		quit(0)
		return
	preload("res://scripts/resources/sp2_background_loader.gd").enabled = false
	preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
	preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	root.size = Vector2i(2000,897)
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	for i in 30: await process_frame
	if not QA.enter_game(world): quit(1); return
	await QA.wait_for_aden_source(self,world)
	world.save_timer = -100000
	for i in 120: await process_frame
	world.rng.seed = 1783
	seed(1783)
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel","LandCondition","CompetitionDungeonLand","NoSpell"]
	world.hud.workspace.hide()
	world.player.set_physics_process(true)
	var after_arrival: Dictionary = {"landings":0,"main_computes":0,"main_usec":0,"main_max_usec":0,"worker_results":0,"prepared_chunks":0}
	var identical: Array[int] = [0, 0]
	for name: String in SPOTS:
		var anchor: Vector2i = SPOTS[name][0]
		# The loading entry, as teleports, scrolls and map moves use it.
		var entered: Dictionary = await world.content523_enter_land_loading(4,[anchor.x-2,anchor.y-2,anchor.x,anchor.y+2],waive,{})
		if not bool(entered.get("ok",false)):
			# Not a landing (the walk below still places the player directly):
			# kept out of the after-arrival counts.
			after_arrival["not_landed"] = (after_arrival.get("not_landed",[]) as Array) + [[name, str(entered.get("reason",""))]]
		var field_now: Variant = world.field_map
		check(field_now != null and field_now.has_method("source_cell_info"), name + ": Aden source field is active")
		if field_now == null or not field_now.has_method("source_cell_info"): continue
		var prepared: Variant = world._aden_play_controller().get("last_arrival_navigation")
		if prepared is Dictionary:
			after_arrival.prepared_chunks += int(prepared.get("chunks",0))
			after_arrival["prepared_usec"] = int(after_arrival.get("prepared_usec",0)) + int(prepared.get("usec",0))
			after_arrival["prepared_frames"] = int(after_arrival.get("prepared_frames",0)) + int(prepared.get("frames",0))
		var start_metrics: Dictionary = (field_now.get("small_obstacle_metrics") as Dictionary).duplicate(true)
		var landing_origin: Vector2i = field_now._source_origin(anchor)
		for i in 300:
			world.hp = world.max_hp
			await process_frame
		quiet_field()
		await cross(name, SPOTS[name], true)
		await cross(name, SPOTS[name], false)
		world.field_population.set_process(true)
		if name.begins_with("prop_"): await agree(name, SPOTS[name])
		var end_metrics: Dictionary = field_now.get("small_obstacle_metrics")
		if not bool(entered.get("ok",false)):
			_identical(field_now, identical)
			continue
		after_arrival.landings += 1
		after_arrival.main_computes += int(end_metrics.main_computes) - int(start_metrics.main_computes)
		after_arrival.main_usec += int(end_metrics.main_usec) - int(start_metrics.main_usec)
		after_arrival.worker_results += int(end_metrics.worker_results) - int(start_metrics.worker_results)
		after_arrival.main_max_usec = maxi(int(after_arrival.main_max_usec), int(end_metrics.main_max_usec))
		var late: Array = []
		var seen_origins: Array = start_metrics.get("main_origins", [])
		for o: Variant in end_metrics.get("main_origins", []):
			if not seen_origins.has(o): late.append([(o.x - landing_origin.x) / 64, (o.y - landing_origin.y) / 64])
		after_arrival[name + "_late_chunk_offsets"] = late
		_identical(field_now, identical)
	results["after_arrival"] = after_arrival
	results["held_chunks_identical"] = identical
	print("SMALL_OBSTACLE_WALK_ARRIVAL_OK ", JSON.stringify({"after_arrival":after_arrival,"identical":identical}))
	check(identical[0] == identical[1] and identical[1] > 0, "every held navigation chunk equals the main-thread grid")
	var field: Variant = world.field_map
	if field != null and field.has_method("source_cell_info"):
		var wall: Vector2 = field.coordinates.to_world(Vector2(WALL))
		var before: Vector2 = field.coordinates.to_world(Vector2(WALL + Vector2i(-2,0)))
		var info: Dictionary = field.source_cell_info(WALL)
		results["wall"] = {"walkable":field.walkable(wall),"status":info.get("status",""),"raw_pair":info.get("raw_pair",[]),"route":world.find_world_path(before,wall).size()}
		print("SMALL_OBSTACLE_WALK wall ", JSON.stringify(results["wall"]))
		check(not field.walkable(wall) and info.get("status") == "policy_blocked", "large-structure cell stays blocked")
		check(field.walkable(before + (wall - before) * 0.5) and not field.line_clear(before + (wall - before) * 0.5, wall), "the ground in front of the wall is open, the wall edge is not")
		check(world.find_world_path(before,wall).is_empty() and not field.line_clear(before,wall), "no route into the large structure")
		for name: String in CLOSED:
			var inside: Vector2 = field.coordinates.to_world(Vector2(CLOSED[name]))
			check(_blocked_raw(field,CLOSED[name]) and not field.walkable(inside), "a %s stays closed" % name)
	var metrics: Variant = field.get("small_obstacle_metrics") if field != null else null
	if metrics is Dictionary: print("SMALL_OBSTACLE_WALK_METRICS_OK ", JSON.stringify(metrics))
	print("SMALL_OBSTACLE_WALK_RESULT ",JSON.stringify({"results":results,"failures":failures.slice(0,12)}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
