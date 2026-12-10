extends SceneTree
## A movement-only dash (총사 대시, reference_dash_only) pressed with its
## target already beside the player moved nothing yet paid MP and started
## its cooldown (skill_effect_cooldown_sweep: "the cast changes the game").
## It now refuses with a message and pays nothing; a target farther away
## still pulls the player forward. Real Main, real quick-slot cast owner.
const QA := preload("res://tests/qa_class_selection.gd")
const MONSTER := preload("res://scenes/Monster.tscn")
var checks: int = 0
var failures: Array[String] = []
var world: Node
var origin: Vector2 = Vector2.INF

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("DASH_ADJACENT_REFUSAL_FAIL: ", label)
	return ok

func _initialize() -> void:
	call_deferred("run")

func spawn(offset: Vector2):
	var actor = MONSTER.instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"dash_target","hp":60000,"lv":1,"mr":0,"ac":0},world.player,world,null)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + offset
	return actor

func press(record: Dictionary, offset: Vector2) -> Dictionary:
	world.player.cancel_attack()
	world.pending_attack.clear()
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	for m: Node in world.monsters_root.get_children(): m.free()
	world.player.global_position = origin
	world.selected_monster = spawn(offset)
	world.mp = world._effective_max_mp()
	for item: String in ["명예 코인", "스킬 재료 · 명예 코인"]: world.inventory[item] = 999
	world.hud.message_label.text = ""
	var before: Dictionary = {"mp":world.mp, "pos":world.player.global_position}
	var cast: bool = world._cast_job_skill(str(record.id))
	return {"cast":cast, "mp":int(before.mp) - world.mp, "cooldown":float(world.skill_cooldowns.get(str(record.name),0)),
		"moved":(world.player.global_position - before.pos).length(), "msg":str(world.hud.message_label.text)}

func run() -> void:
	world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	check(QA.enter_game(world, "총사"), "actual Main entry as 총사")
	for i: int in 4: await process_frame
	var service = world.original_skills
	var c = service.catalog
	world.set_process(false)
	world.player.set_physics_process(false)
	world.player.set_auto_enabled(false)
	world._clear_monsters()
	world.level = 80
	world.gold = 100000000
	# With the original 523 pack the field is the source map: its line of
	# sight and walk cells decide the target and the dash landing, and a
	# synthetic AStar grid at the map origin (inside a wall there) does not
	# replace them. Use real clear combat ground with both offsets free, the
	# same way reference_skills523_main_test does.
	if world.current523_aden_source_active(): origin = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(world.tile_size*0.3,0), Vector2(world.tile_size*3,0)])
	if not origin.is_finite():
		var grid := AStarGrid2D.new()
		grid.region = Rect2i(-17, -17, 38, 38)
		grid.cell_size = Vector2.ONE * world.tile_size
		grid.update()
		world.astar = grid
		origin = Vector2.ONE * world.tile_size * 0.5
	var record: Dictionary = {}
	for r: Dictionary in c.records:
		if str(r.get("name","")) == "대시" and r.get("classes",[r.get("class","")]).has("총사") and bool(c.resolve(r).get("reference_dash_only",false)): record = r
	if check(not record.is_empty(), "총사 대시 is a movement-only dash record"):
		if not c.owned(record): c.buy_book(str(record.id)); c.learn(str(record.id))
		check(c.owned(record), "총사 대시 learned through the book owner")
		var near: Dictionary = press(record, Vector2(world.tile_size*0.3,0))
		check(not near.cast and near.mp == 0 and near.cooldown <= 0.0 and near.moved < 1.0, "adjacent target: nothing paid, nothing moved " + str(near))
		check(near.msg == "이미 대상 가까이 있습니다", "adjacent target: the press says why " + str(near))
		var far: Dictionary = press(record, Vector2(world.tile_size*3,0))
		check(far.cast and far.mp > 0 and far.cooldown > 0.0 and far.moved > 1.0, "distant target: the dash still moves the player " + str(far))
	world.queue_free()
	for i: int in 2: await process_frame
	print("DASH_ADJACENT_REFUSAL_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
