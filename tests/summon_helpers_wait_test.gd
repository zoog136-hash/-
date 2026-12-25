extends SceneTree
## A helper a boss calls comes with its own picture. On a phone that picture is
## read in the background, so the first setup() refuses it with
## "current523_view_deferred" and field_population.summon_for() asks again, as a
## field slot does. Real population and real boss rules; the body, the floor and
## the spell service are fixtures, so no original pack is needed.
const COMPAT = preload("res://scripts/monsters/patch523_boss_compat.gd")
const STEP: float = 0.05
var checks: int = 0
var failures: Array[String] = []

class Body extends TwilightMonster:
	static var refusals: int = 0 # how many setups are refused before one passes
	static var reason: String = "current523_view_deferred"
	static var setups: int = 0
	func _ready() -> void: pass
	func setup(_record: Dictionary, _target: Node2D, _world: Node, _texture: Texture2D) -> bool:
		setups += 1
		life_id += 1
		set_physics_process(false)
		if refusals > 0:
			refusals -= 1
			return _reject_patch523_spawn(reason)
		monster_name = "도우미"
		return true
	func _target_attackable() -> bool: return true

class Floor extends PlayableField:
	func walkable(_at: Vector2) -> bool: return true
	func point_clear(_at: Vector2, _radius: float = 0.0) -> bool: return true
	func is_safe(_at: Vector2) -> bool: return false

class Stage extends Node2D:
	var player: Node2D
	var monsters_root: Node2D
	var MONSTER_SCENE: PackedScene
	var field_population: FieldPopulation
	func _monster_texture(_record: Dictionary) -> Texture2D: return null
	func _on_monster_died(_a: Variant = null, _b: Variant = null) -> void: pass
	func _on_player_hit(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void: pass
	func _select_monster(_a: Variant = null) -> void: pass

class Pop extends FieldPopulation:
	func _ready() -> void: pass
	func _entry_work_step() -> void: pass

class Rows extends RefCounted:
	func scalar(_table: String, _id: int, _type: String, _field: String, _fallback: Variant = 0) -> Variant: return 2053

class Service extends RefCounted:
	var world: Node
	var catalog := Rows.new()
	var host_enabled: bool = true
	func valid_action(actor: Node, _action: Dictionary) -> bool: return is_instance_valid(actor) and not actor.dead

var stage: Stage
var population: Pop
var boss: Body

func _initialize() -> void: call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		print("SUMMON_HELPERS_WAIT_FAIL: ", message)

func body() -> Body:
	var made: Body = stage.MONSTER_SCENE.instantiate()
	stage.monsters_root.add_child(made)
	made.set_physics_process(false)
	return made

func reset(refusals: int, reason: String = "current523_view_deferred") -> void:
	population._clear_summons()
	if is_instance_valid(boss): boss.free()
	boss = body()
	boss.life_id = 7
	Body.refusals = refusals
	Body.reason = reason
	Body.setups = 0

func step(seconds: float) -> void:
	for _i: int in roundi(seconds / STEP): population._process(STEP)

func run() -> void:
	stage = Stage.new()
	root.add_child(stage)
	stage.player = Node2D.new(); stage.add_child(stage.player)
	stage.monsters_root = Node2D.new(); stage.add_child(stage.monsters_root)
	var model: Node = preload("res://scenes/Monster.tscn").instantiate()
	model.set_script(Body)
	stage.MONSTER_SCENE = PackedScene.new()
	stage.MONSTER_SCENE.pack(model)
	model.free()
	population = Pop.new()
	stage.add_child(population)
	stage.field_population = population
	population.set_process(false)
	population.world = stage
	population.field = Floor.new()
	population.field.data = {"map_id": "m"}
	population.records = {"one": {"name": "one", "drop": ["x"]}}
	population.slots = [{"slot_id": 0, "monster": null, "remaining": INF, "patch523_spawn_hold": "fixture", "region": {"id": "r", "mode": "normal", "monster_types": ["one"]}}]
	calls()
	rules()
	print("SUMMON_HELPERS_WAIT_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	population.set_process(false)
	stage.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func calls() -> void:
	var late: Array = []
	var arrived: Callable = func(monster: Node) -> void: late.append(monster)
	reset(0)
	check(population.summon_for(boss, 2, arrived).size() == 2 and late.is_empty() and population.summons.size() == 2, "with their picture ready both come at once")
	reset(4)
	check(population.summon_for(boss, 2, arrived).is_empty() and population.summons.is_empty(), "nobody stands there without a picture")
	step(0.15)
	check(Body.setups == 2, "it does not ask every frame")
	step(1.5)
	check(population.summons.size() == 2 and late.size() == 2 and Body.setups == 6, "both come once their picture is read: %d after %d setups" % [population.summons.size(), Body.setups])
	check(late.all(func(one: Node) -> bool: return one.get_meta("summoned", false) and one.died.is_connected(stage._on_monster_died)), "a late helper is wired as one that came at once")
	check(late.size() == 2 and late[0].global_position != late[1].global_position, "each at the place it was called to")
	var asked: int = Body.setups
	step(2.0)
	check(Body.setups == asked and population.summons.size() == 2, "and nobody comes twice")
	reset(1000)
	for _call: int in 4: population.summon_for(boss, 2)
	check(population._summon_waits.size() == 4, "helpers on the way count for the limit of four")
	Body.refusals = 0
	step(2.0)
	check(population.summons.size() == 4 and population.summon_for(boss, 2).is_empty(), "four stand, no fifth")
	reset(1000)
	population.summon_for(boss, 2)
	step(population.SUMMON_WAIT_SECONDS + 0.2)
	Body.refusals = 0
	step(1.0)
	check(population._summon_waits.is_empty() and population.summons.is_empty(), "a picture that never comes ends the call")
	reset(1000, "patch523_is_spawn_0")
	population.summon_for(boss, 2)
	check(population._summon_waits.is_empty() and Body.setups == 2, "a body the original refuses is not asked for again")
	for gone: String in ["dead", "a new life", "taken away", "cleared", "map left"]:
		reset(2)
		population.summon_for(boss, 2)
		match gone:
			"dead": boss.dead = true
			"a new life": boss.life_id += 1
			"taken away": boss.free()
			"cleared": population._clear_summons(boss.get_instance_id())
			"map left": population._clear_summons()
		step(1.5)
		check(population.summons.is_empty() and population._summon_waits.is_empty(), "caller %s: nobody comes" % gone)

func rules() -> void:
	var service := Service.new()
	service.world = stage
	var compat := COMPAT.new()
	compat.service = service
	compat.enabled = true
	compat.summon_seconds = 3.0
	reset(4)
	var action: Dictionary = {"actor": weakref(boss), "sequence": 1}
	compat.spawn_helpers(boss, {"ID": 1}, action)
	check(compat.summons.is_empty() and int(compat.last_event.host_count) == 0, "the boss rules count nobody before it stands there")
	step(1.5)
	check(compat.summons.size() == 2 and compat.summons.all(func(entry: Dictionary) -> bool:
		var one: Node = entry.monster.get_ref()
		return one.name_label.text.begins_with("TWILIGHT 자체 소환") and int(one.get_meta("patch523_source_set_raw", 0)) == 2053 and int(entry.owner_id) == boss.get_instance_id()), "a late helper gets its name, its source and its time")
	compat.tick(2.0)
	check(compat.summons.size() == 2, "its time starts when it stands there")
	compat.tick(1.5)
	check(compat.summons.is_empty() and population.summons.is_empty(), "and it leaves when that is over")
	reset(4)
	compat.spawn_helpers(boss, {"ID": 1}, {"actor": weakref(boss), "sequence": 1})
	compat.enabled = false
	step(1.5)
	check(compat.summons.is_empty() and population.summons.is_empty(), "switched off meanwhile: nobody stays")
	compat.clear()
