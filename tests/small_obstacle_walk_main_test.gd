extends SceneTree
## Real Main at 2000x897 on the installed 523 pack: the player walks straight
## through single-tile obstacles freed by TWILIGHT_SINGLE_TILE_ISLAND_PASS_V1
## (user decision 2026-12-20), one in 기란 village and one in 아덴 village, by
## touch and by a click route, while a cell of a large structure (a wall of
## 아덴 village, part of a 3000+ cell component) stays blocked.
## Run with --source523-pack. Uses only field/world APIs that predate the
## rule, so the same file fails on the base commit and passes on the head.
const QA = preload("res://tests/qa_class_selection.gd")
## Island anchor (x,y): (x,y) second half, (x+1,y) both, (x+1,y+1) first half.
const SPOTS := {"giran_village": Vector2i(33339,32794), "aden_village": Vector2i(33873,33097)}
const WALL := Vector2i(33858,33112)
var world: Node
var failures: Array[String] = []
var results: Dictionary = {}

func _initialize() -> void: call_deferred("run")

func check(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)
		print("SMALL_OBSTACLE_WALK_FAIL ", what)

func cross(name: String, anchor: Vector2i, manual: bool) -> void:
	var field: Variant = world.field_map
	var start: Vector2 = field.coordinates.to_world(Vector2(anchor + Vector2i(-2,0)))
	var finish: Vector2 = field.coordinates.to_world(Vector2(anchor + Vector2i(3,0)))
	var island: Array[Vector2i] = [anchor, anchor + Vector2i(1,0), anchor + Vector2i(1,1)]
	var open: bool = true
	for cell: Vector2i in island: open = open and field.walkable(field.coordinates.to_world(Vector2(cell)))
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
	for i in 240:
		await physics_frame
		world.hp = world.max_hp
		var here: Vector2 = actor.global_position
		if field.world_to_cell(here) + field.coordinates.origin in island: crossed = true
		deviation = maxf(deviation, absf(start.direction_to(finish).cross(here-start)))
		if here.distance_to(finish) <= 7:
			arrived = true
			break
	actor.set_touch_vector(Vector2.ZERO)
	actor.clear_click_path()
	actor.velocity = Vector2.ZERO
	var key: String = name + (":touch" if manual else ":route")
	results[key] = {"island_open":open,"direct_route":direct,"crossed":crossed,"arrived":arrived,"deviation":snappedf(deviation,0.01)}
	print("SMALL_OBSTACLE_WALK ", key, " ", JSON.stringify(results[key]))
	check(open, key + ": island cells walkable")
	check(direct, key + ": straight route through the island")
	check(crossed and arrived and deviation < 3.0, key + ": player walks through the island")

func run() -> void:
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
	var waive: Array = world.ITEM523_TELEPORT_WAIVE.duplicate() + ["MinLevel","LandCondition","CompetitionDungeonLand"]
	world.hud.workspace.hide()
	world.player.set_physics_process(true)
	for name: String in SPOTS:
		var anchor: Vector2i = SPOTS[name]
		world.content523_enter_land(4,[anchor.x-4,anchor.y-2,anchor.x-2,anchor.y+2],waive)
		for i in 300:
			world.hp = world.max_hp
			await process_frame
		check(world.field_map != null and world.field_map.has_method("source_cell_info"), name + ": Aden source field is active")
		if world.field_map == null or not world.field_map.has_method("source_cell_info"): continue
		check(world.field_map.source_cell_info(anchor + Vector2i(1,0)).raw_pair == [1,1] or world.field_map.source_cell_info(anchor + Vector2i(1,0)).raw_pair == [5,5], name + ": original bytes still block the centre half tiles")
		await cross(name, anchor, true)
		await cross(name, anchor, false)
	var field: Variant = world.field_map
	if field != null and field.has_method("source_cell_info"):
		var wall: Vector2 = field.coordinates.to_world(Vector2(WALL))
		var before: Vector2 = field.coordinates.to_world(Vector2(WALL + Vector2i(-2,0)))
		var info: Dictionary = field.source_cell_info(WALL)
		results["wall"] = {"walkable":field.walkable(wall),"status":info.get("status",""),"raw_pair":info.get("raw_pair",[]),"route":world.find_world_path(before,wall).size()}
		print("SMALL_OBSTACLE_WALK wall ", JSON.stringify(results["wall"]))
		check(not field.walkable(wall) and info.get("status") == "policy_blocked", "large-structure cell stays blocked")
		check(world.find_world_path(before,wall).is_empty() and not field.line_clear(before,wall), "no route into the large structure")
	print("SMALL_OBSTACLE_WALK_RESULT ",JSON.stringify({"results":results,"failures":failures.slice(0,12)}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
