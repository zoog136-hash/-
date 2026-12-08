extends SceneTree
## 강화 단계 오라 발동 (InvokeOption type 38 Aura_Spell) on the actual Main:
## 글루딘의 환희 #328364 casts 글루딘의 신속 every 30 s (move speed +50% for
## 10 s); 기르타스의 양손검 #362401 casts 데스 락 every 40 s on up to 4
## monsters within 9 cells (55% each, 70% slow for 4 s) and waits while no
## monster is near. Without the original definition ZIP only the static
## rules are checked.
const AURA = preload("res://scripts/crafting/enchant_aura523.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const GLUDIN := 328364
const GIRTAS := 362401
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("ENCHANT_AURA523_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func wear(world: Node, id: int) -> bool:
	world.equipped_items.clear(); world._invalidate_equipment_static()
	world.inventory = {}; world.item_instances = {}
	AURA.reset(world)
	var staged: Dictionary = INVENTORY.stage(world,[{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok",false), "grant #%d (%s)" % [id,str(staged.get("error",""))]): return false
	world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
	var physical: String = ""
	for key: String in world.item_instances: physical = key
	world._equip_or_acquire_item(world.item_instances[physical].record,false,physical)
	world._invalidate_equipment_static()
	return check(world._is_instance_equipped(physical), "#%d is worn" % id)

func monster(world: Node, offset: Vector2) -> TwilightMonster:
	var actor: TwilightMonster = world.MONSTER_SCENE.instantiate(); world.monsters_root.add_child(actor)
	actor.setup({"name":"대상","hp":1000000,"atk":1,"speed":60,"drop":[]},world.player,world,null)
	actor.set_process(false); actor.set_physics_process(false)
	actor.global_position = world.player.global_position + offset
	return actor

func advance(world: Node, seconds: float) -> void:
	var steps: int = int(seconds / 0.25)
	for i: int in steps: AURA.tick(world, 0.25)

func runtime() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world, "기사"), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false)
	world._clear_monsters()
	var field: Variant = world.field_map
	world.field_map = null
	var gludin: Dictionary = AURA.spell(113004)
	check(gludin.get("self") == {"move_speed": 50} and float(gludin.get("duration", 0)) == 10.0 and float(gludin.get("cast_delay", 0)) == 30.0, "글루딘의 신속: move speed +50%% for 10 s every 30 s (%s)" % JSON.stringify(gludin.get("self")))
	var lock: Dictionary = AURA.spell(119941)
	check(lock.get("self", {}).is_empty() and lock.get("debuff", {}).get("radius") == 9 and lock.get("debuff", {}).get("count") == 4 and is_equal_approx(float(lock.get("debuff", {}).get("slow", 0)), 0.7) and int(lock.get("debuff", {}).get("chance", 0)) == 550000, "데스 락: 4 monsters within 9 cells, 55%%, slow 70%% (%s)" % JSON.stringify(lock.get("debuff")))
	if wear(world, GLUDIN):
		var before: float = world._effective_move_speed_multiplier()
		AURA.tick(world, 0.01)
		var during: float = world._effective_move_speed_multiplier()
		check(is_equal_approx(during, before * 1.5), "the ring's first cast: move speed x1.5 (%.3f -> %.3f)" % [before, during])
		advance(world, 10.5)
		var after: float = world._effective_move_speed_multiplier()
		check(is_equal_approx(after, before), "after 10 s the buff ends (%.3f)" % after)
		advance(world, 20.0)
		check(is_equal_approx(world._effective_move_speed_multiplier(), before * 1.5), "30 s later it is cast again")
		evidence["gludin"] = {"before":before,"during":during,"after":after}
		world.equipped_items.clear(); world._invalidate_equipment_static()
		advance(world, 1.0)
		check(is_equal_approx(world._effective_move_speed_multiplier(), before), "unequipped: the buff is gone")
	if wear(world, GIRTAS):
		AURA.fired.clear()
		advance(world, 2.0)
		check(AURA.fired.is_empty(), "no monster near: 데스 락 waits (Param3 시전 가능 체크)")
		var near: Array = []
		for i: int in 6: near.append(monster(world, Vector2(32 * (i + 1), 0)))
		var far: TwilightMonster = monster(world, Vector2(32 * 20, 0))
		world.rng.seed = 11
		var slowed: int = 0; var casts: int = 0; var max_targets: int = 0
		for round: int in 10:
			for actor: TwilightMonster in near + [far]: actor.slow_remaining = 0.0; actor.slow_multiplier = 1.0
			AURA.fired.clear()
			advance(world, 40.0)
			for entry: Dictionary in AURA.fired: casts += 1; slowed += int(entry.slowed); max_targets = maxi(max_targets, int(entry.targets))
		check(casts == 10, "one cast per 40 s (%d)" % casts)
		check(max_targets == 4, "at most 4 targets within 9 cells (%d)" % max_targets)
		check(slowed >= 12 and slowed <= 32, "about 55%% of 40 targets are slowed (%d)" % slowed)
		check(far.slow_remaining <= 0.0, "a monster 20 cells away is never slowed")
		evidence["death_lock"] = {"casts":casts,"slowed":slowed,"max_targets":max_targets}
		for actor: TwilightMonster in near + [far]: actor.queue_free()
	world.field_map = field
	world.queue_free()
	await process_frame

func run() -> void:
	check(AURA.TYPE_ID == 38, "Aura_Spell InvokeOption type")
	if not SOURCE.not_installed(): await runtime()
	print("ENCHANT_AURA523_RESULT " + JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "original Aura_Spell runtime")))
	quit(0 if failures.is_empty() else 1)
