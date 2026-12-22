extends SceneTree
## A route step on an exact cell diagonal beside a blocked cell is walked.
## cell_leg returned a straight leg of length 0 there (float rounding), the
## walk speed is capped by the leg length, and the player stood on an open
## route until moved by hand (found 2026-12-22 on the original Aden map: 78 of
## 3200 routes; AUTO stood 79 s at 34251,32936). FOUND holds halts of that run
## with Aden's own coordinate mapping. Synthetic walls, production field, World
## and player. Also: route, touch stick and monster never enter a blocked cell
## or pass a corner closed on both sides, and the walk speed is unchanged.
const FIELD = preload("res://scripts/maps/current523_aden_source_field.gd")
const WALK = preload("res://scripts/maps/source_walk_speed.gd")
## [source grid foot point x, y, step x, step y]
const FOUND: Array = [[34240.5374755859,32913.5374145508,1,1], [34252.5374755859,32923.5374145508,1,1],
	[34252.5379638672,32940.537902832,1,1], [34251.5374755859,32936.5374145508,1,1],
	[33269.424987793,33390.4249267578,-1,-1], [33270.575012207,33386.5750732422,1,1],
	[33801.5750732422,32113.5750274658,1,1], [33833.4249267578,32125.4249725342,-1,-1]]
var checks: int = 0
var failures: Array[String] = []

class TestField extends FIELD:
	var blocked: Dictionary[Vector2i, bool] = {}
	func _cell_allowed(cell: Vector2i) -> bool: return in_bounds(cell) and not blocked.has(cell)

class Host extends Node2D:
	var field_map: TestField
	var hud: Node = null
	var world: TwilightWorld
	func constrain_original_motion(actor: CharacterBody2D) -> void: world.constrain_original_motion(actor)

var field := TestField.new()
var player: TwilightPlayer
var world := TwilightWorld.new()
var entered: int = 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WALK_EXACT_DIAGONAL_FAIL ", label)

func _initialize() -> void: _run.call_deferred()

## Steps until the goal; seconds walked, or -1 when it was not reached.
func walk(start: Vector2, goal: Vector2, touch: bool = false) -> float:
	player.global_position = start
	player.velocity = Vector2.ZERO
	player.clear_click_path()
	player.set_touch_vector(start.direction_to(goal) if touch else Vector2.ZERO)
	if not touch: player.set_click_path(PackedVector2Array([goal]), goal)
	for step: int in 150:
		player._physics_step(1.0 / 60.0)
		if not field.walkable(player.global_position): entered += 1
		if player.global_position.distance_to(goal) <= 5.0: return (step + 1) / 60.0
	return -1.0

func _run() -> void:
	field.width = 4096
	field.height = 4096
	field.coordinates.configure([32256, 31936], [4096, 4096], {"translation":[0, 768]})
	field.policy = {"attribute_rule":FIELD.CLIENT_RULE, "path_search_limit":2048}
	field.set_meta("current523_source_field", true)
	field.loaded = true
	var host := Host.new()
	host.field_map = field
	host.world = world
	world.field_map = field
	root.add_child(host)
	player = load("res://scenes/Player.tscn").instantiate()
	host.add_child(player)
	player.set_physics_process(false)
	await physics_frame
	var origin := Vector2(field.coordinates.origin)
	var steps: int = 0
	var zero_legs: int = 0
	var wrong: Array = []
	var zero_at: Dictionary = {}
	for row: Array in FOUND:
		var grid_x: float = float(row[0]) - origin.x
		var grid_y: float = float(row[1]) - origin.y
		var start: Vector2 = field.coordinates.grid_to_world(grid_x, grid_y)
		var cell: Vector2i = field.world_to_cell(start)
		var step := Vector2i(row[2], row[3])
		var goal: Vector2 = field.cell_to_world(cell + step)
		# The report holds rounded grid values; the foot point itself is one of
		# the float steps around them (1/128 px in x, 1/1024 px in y).
		for side: Vector2i in [Vector2i(step.x, 0), Vector2i(0, step.y)]:
			field.blocked.clear()
			field.blocked[cell + side] = true
			for nudge: int in 49:
				var foot: Vector2 = start + Vector2((nudge % 7 - 3) / 128.0, (nudge / 7 - 3) / 1024.0)
				if not field.line_clear(foot, goal): continue
				var leg: Dictionary = WALK.cell_leg(field.coordinates, foot, goal, field.line_clear)
				if not leg.is_empty() and float(leg.length) < 0.5: zero_legs += 1; zero_at[str(row)] = true
				# One cell step takes 16/36 s from centre to centre.
				var seconds: float = walk(foot, goal)
				if seconds < 0.3 or seconds > 0.7: wrong.append([row[0], row[1], seconds])
				steps += 1
		field.blocked.clear()
		# The same corner closed on both sides is never passed.
		field.blocked = {cell + Vector2i(step.x, 0):true, cell + Vector2i(0, step.y):true}
		check(not field.line_clear(start, goal), "a corner closed on both sides stays closed")
		for touch: bool in [false, true]:
			check(walk(start, goal, touch) < 0.0, "%s: no way through a closed corner, touch %s" % [str(row), touch])
	check(steps >= FOUND.size() * 8, "the found places are open steps (%d)" % steps)
	check(zero_legs == 0, "no walk leg of length 0 at the found places (%d of %d)" % [zero_legs, steps])
	check(wrong.is_empty(), "every found place is walked at the walk speed: " + str(wrong.slice(0, 4)))
	# Seeded steps in all four diagonal headings, by route and by stick.
	var random := RandomNumberGenerator.new()
	random.seed = 523
	var halted: int = 0
	var walks: int = 0
	for turn: int in 240:
		var cell := Vector2i(random.randi_range(1000, 2100), random.randi_range(150, 1500))
		var step := Vector2i(1 if turn & 1 else -1, 1 if turn & 2 else -1)
		field.blocked = {cell + (Vector2i(step.x, 0) if turn & 4 else Vector2i(0, step.y)):true}
		var back: float = random.randf_range(0.0, 0.45)
		var start: Vector2 = field.coordinates.grid_to_world(cell.x + 0.5 - step.x * back + random.randf_range(-0.0002, 0.0002), cell.y + 0.5 - step.y * back)
		var goal: Vector2 = field.cell_to_world(cell + step)
		if not field.line_clear(start, goal): continue
		walks += 1
		if walk(start, goal) < 0.0: halted += 1
	check(walks > 100 and halted == 0, "seeded diagonal steps are walked (%d of %d halted)" % [halted, walks])
	check(entered == 0, "no step entered a blocked cell (%d)" % entered)
	# Other legs are the ones they were.
	field.blocked.clear()
	var from: Vector2 = field.cell_to_world(Vector2i(1500, 700))
	var long: Dictionary = WALK.cell_leg(field.coordinates, from, field.cell_to_world(Vector2i(1503, 701)), field.line_clear)
	check(long.get("kind") == "diagonal" and is_equal_approx(float(long.length), 48.0), "diagonal first, then straight " + str(long))
	field.blocked[Vector2i(1501, 701)] = true
	var turned: Dictionary = WALK.cell_leg(field.coordinates, from, field.cell_to_world(Vector2i(1503, 701)), field.line_clear)
	check(turned.is_empty() or (turned.get("kind") == "straight_first" and float(turned.length) > 50.0), "a blocked corner still walks the straight part first " + str(turned))
	print("WALK_EXACT_DIAGONAL_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "steps":steps, "zero_leg_places":zero_at.size(), "seeded":walks}))
	host.free()
	world.free()
	quit(0 if failures.is_empty() else 1)
