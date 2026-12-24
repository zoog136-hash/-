extends SceneTree
## Installed 523 field, private PC replay. No source art or save is included.
## Run with --source523-pack, the UI pack and --twilight-cooked-actors.
const QA = preload("res://tests/qa_class_selection.gd")
const FIELD = preload("res://scripts/maps/current523_aden_source_field.gd")
const FIRE := Vector2i(33878,32038)
var world: Node
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")

func check(ok: bool, what: String) -> void:
	if not ok: failures.append(what)

func crossing(step: Vector2i, manual: bool) -> void:
	var field: Variant = world.field_map
	var center: Vector2 = field.coordinates.to_world(Vector2(FIRE))
	var start: Vector2 = field.coordinates.to_world(Vector2(FIRE - step * 2))
	var finish: Vector2 = field.coordinates.to_world(Vector2(FIRE + step * 2))
	var actor: Variant = world.player
	actor.clear_click_path()
	actor.velocity = Vector2.ZERO
	actor.global_position = start
	var route: PackedVector2Array = world.find_world_path(start,finish)
	check(route.size() == 1 and field.line_clear(start,finish), "direct route %s" % step)
	if manual: actor.set_touch_vector(start.direction_to(finish))
	else: actor.set_click_path(route,finish)
	var crossed := false
	var deviation := 0.0
	var arrived := false
	for i in 180:
		await physics_frame
		world.hp = world.max_hp
		var here: Vector2 = actor.global_position
		if field.world_to_cell(here) + field.coordinates.origin == FIRE: crossed = true
		deviation = maxf(deviation, absf(start.direction_to(finish).cross(here-start)))
		if here.distance_to(finish) <= 7:
			arrived = true
			break
	actor.set_touch_vector(Vector2.ZERO)
	actor.clear_click_path()
	actor.velocity = Vector2.ZERO
	print("PLAY_FIRE_CROSS ", manual," ",step," ",crossed," ",arrived," ",deviation," ",route.size())
	check(crossed and arrived and deviation < 3.0, "physics across prop %s manual=%s" % [step,manual])

func run() -> void:
	preload("res://scripts/resources/sp2_background_loader.gd").enabled = false
	preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available = false
	preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available = false
	root.size = Vector2i(1280,720)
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
	world.content523_enter_land(4,[33876,32036,33880,32040],waive)
	for i in 300:
		world.hp = world.max_hp
		await process_frame
	var field: Variant = world.field_map
	var info: Dictionary = field.source_cell_info(FIRE)
	check(info.member == FIELD.BONFIRE_MEMBER and info.raw_pair == [5,5], "unchanged raw attributes")
	var raw: Dictionary = field._raw.read_member(info.member)
	var altered := raw.duplicate()
	altered.source_sha256 = ""
	check(not field._bonfire_navigation(altered,info.member).has("walk_attributes"), "wrong member identity")
	check(not field._bonfire_navigation(raw,"other").has("walk_attributes"), "wrong map path")
	var nav: Variant = field._new_path_navigator()
	# The general small-obstacle pass (TWILIGHT_ISOLATED_OBSTACLE_PASS_V2)
	# may free other isolated components of this chunk, the bonfire's own
	# island included; the bonfire stays its reviewed footprint on top of it.
	var islands: PackedInt32Array = field.small_obstacle_local_cells(FIELD.BONFIRE_ORIGIN, raw.sections.attributes, raw.sections.floor)
	var expected_changed: Dictionary = {}
	for i: int in islands: expected_changed[i] = true
	for c: Vector2i in [FIRE,FIRE+Vector2i.LEFT,FIRE+Vector2i.DOWN]:
		var local: Vector2i = c - FIELD.BONFIRE_ORIGIN
		expected_changed[local.y*64+local.x] = true
	# Edge rule (s32_edge_walk.gd): the general grid is this chunk's own walk
	# bytes; the bonfire is one of its small obstacles, not an exception.
	if FIELD.edge_rule:
		var bits: PackedByteArray = FIELD.EDGE.build(raw.sections.attributes, raw.sections.floor, field._neighbour_reader(FIELD.BONFIRE_ORIGIN), true, field.small_props(FIELD.BONFIRE_MEMBER)).bits
		islands = PackedInt32Array()
		for i: int in 4096:
			if (bits[i] & FIELD.EDGE.OPEN) and field._pair_status(raw.sections.attributes,raw.sections.floor,i*2) != "allowed": islands.append(i)
		for i: int in expected_changed: check(i in islands, "the bonfire and the V2 islands stay open")
		expected_changed = {}
		for i: int in islands: expected_changed[i] = true
	var changed := 0
	for i in 4096:
		var cell: Vector2i = FIELD.BONFIRE_ORIGIN + Vector2i(i%64, i>>6)
		var status: Dictionary = field.source_cell_info(cell)
		var ordinary: bool = field._pair_status(raw.sections.attributes,raw.sections.floor,i*2) == "allowed"
		if ordinary != status.walkable:
			changed += 1
			check(status.walkable and (cell in [FIRE,FIRE+Vector2i.LEFT,FIRE+Vector2i.DOWN] or islands.has(i)), "only the reviewed footprint")
		check(status.walkable == field.walkable(field.coordinates.to_world(Vector2(cell))), "manual matches diagnostic")
	check(changed == expected_changed.size(), "exactly the cells the general pass opens")
	var start: Vector2i = FIRE - field.coordinates.origin
	for h: int in [0,2,4,6]:
		check(nav.can_step(start,h) and field.can_step(start,h), "pathfinder agrees at fire")
	check(field.walkable(field.coordinates.to_world(Vector2(FIRE + Vector2i(5,2)))), "the listed prop beside the fire (19 edges) is walked through")
	var wall: Vector2 = field.coordinates.to_world(Vector2(FIRE + Vector2i(15,0)))
	check(not field.walkable(wall) and world.find_world_path(world.player.global_position,wall).is_empty(), "neighbor barrier")
	var seen := false
	for holder in world.find_children("*","Node2D",true,false):
		if holder.get_meta("sprite_id",-1) == 764 and holder.is_visible_in_tree() and holder.has_meta("shown_sprite"): seen = true
	check(seen, "bank art retained")
	world.hud.workspace.hide()
	world.player.set_physics_process(true)
	await crossing(Vector2i(1,1), true)
	await crossing(Vector2i(-1,1), false)
	print("BONFIRE_RESULT ",JSON.stringify({"changed":changed,"visible":seen,"failures":failures.slice(0,8)}))
	world.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
