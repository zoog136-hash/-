extends SceneTree
## 스태틱 필드 only dealt its damage. The original also leaves BuffClass 70671
## on everything it hits (3 / 6 / 9 % more melee damage taken for 10 s), and
## 기가 드라이브 makes it leave an electric field on the ground (107333/107353).
## Actual Main with the original pack: basic attacks start the skill.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const STATIC = "lm_b08f206fe97abc83"
var world: Node
var skills
var catalog
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("STATIC_FIELD_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world, "뇌신"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			preload("res://tests/weightless_bag.gd").apply(world)
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			skills = world.original_skills
			catalog = skills.catalog
			pack_ran = true
			world._clear_monsters()
			debuff()
			field()
		world.queue_free()
		for i: int in 4: await process_frame
	print("STATIC_FIELD_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "static field on actual Main")))
	quit(0 if failures.is_empty() else 1)

func prepare(names: Array) -> void:
	world.job_class = "뇌신"
	world.level = 90
	world.hp = 100000
	world.equipped_items.clear()
	world.equipped_items["weapon"] = {"name":"검증 무기", "slot":"weapon", "type":"창"}
	skills.clear()
	catalog.learned.clear()
	for name: String in names: catalog.learned[str(catalog.record_for(name).id)] = 1
	skills.progression.on = {STATIC:true}
	for stone: String in ["번개석", "번개석 (각인)"]: world.inventory[stone] = 100000
	world._invalidate_equipment_static()

func spawn(offset: Vector2) -> TwilightMonster:
	var actor: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(actor)
	actor.setup({"name":"검증 대상", "lv":1, "hp":100000000, "atk":0, "ac":0, "mr":0, "sprite_id":"", "exp":0}, world.player, world, null)
	actor.set_process(false)
	actor.set_physics_process(false)
	actor.global_position = world.player.global_position + offset
	return actor

func taken(target: TwilightMonster) -> float:
	return skills.status.modifier(target, "source_melee_taken_pct")

## Basic attacks until the skill runs once more.
func start_static(target: TwilightMonster) -> bool:
	var before: int = int(skills.progression.fired.get(STATIC, 0))
	for i: int in 400:
		skills.progression.clocks.clear()
		world._resolve_normal_attack(target, "melee")
		if int(skills.progression.fired.get(STATIC, 0)) > before: return true
	return false

func hit(target: TwilightMonster, kind: String, context: Dictionary = {}) -> int:
	var before: int = target.hp
	world._deal_successful_player_hit(target, 1000, false, kind, true, true, context)
	return before - target.hp

func debuff() -> void:
	prepare(["스태틱 필드"])
	var target: TwilightMonster = spawn(Vector2(30, 0))
	var far: TwilightMonster = spawn(Vector2(400, 0))
	var plain: Dictionary = {"melee":hit(target, "melee"), "ranged":hit(target, "ranged"), "magic":hit(target, "magic")}
	var seen: Array = []
	for step: int in 4:
		if not check(start_static(target), "a basic attack starts 스태틱 필드"): return
		seen.append(taken(target))
	evidence["taken"] = seen
	check(seen == [3.0, 6.0, 9.0, 9.0], "each hit adds 3% melee damage taken, up to 9%: " + str(seen))
	check(taken(far) == 0.0 and skills.progression.static_field.fields.is_empty(), "nothing out of reach, and no field without 기가 드라이브")
	evidence["damage"] = [plain, hit(target, "melee"), hit(target, "ranged"), hit(target, "magic")]
	check(absi(hit(target, "melee") - roundi(plain.melee * 1.09)) <= 1, "a melee hit deals 9%% more: %s" % str(evidence.damage))
	check(absi(hit(target, "melee", {"ignore_damage_reduction":true}) - roundi(plain.melee * 1.09)) <= 1, "also one that ignores reductions")
	check(hit(target, "ranged") == plain.ranged and hit(target, "magic") == plain.magic, "ranged and magic hits do not")
	skills.status.tick(9.9)
	check(taken(target) == 9.0, "it lasts 10 seconds")
	skills.status.tick(0.2)
	check(taken(target) == 0.0, "and then ends")
	target.queue_free()
	far.queue_free()

func field() -> void:
	prepare(["스태틱 필드", "기가 드라이브"])
	var target: TwilightMonster = spawn(Vector2(30, 0))
	var other: TwilightMonster = spawn(Vector2(-60, 0))
	var far: TwilightMonster = spawn(Vector2(400, 0))
	var ground = skills.progression.static_field
	if not check(start_static(target) and ground.fields.size() == 1, "with 기가 드라이브 it leaves a field"): return
	check(taken(target) == 3.0 and taken(other) == 3.0, "its first hit weakens as before")
	# One hit at the start and one after a second; the caster walks off, the
	# field stays where it was.
	world.player.global_position += Vector2(96, 0)
	for second: int in 2:
		var before: Array = [target.hp, other.hp, far.hp]
		skills.progression.tick(0.01)
		var dealt: Array = [before[0] - target.hp, before[1] - other.hp, before[2] - far.hp]
		evidence["field_%d" % second] = dealt
		check(dealt[0] > 0 and dealt[1] > 0 and dealt[2] == 0, "at %d s it hits what stands in it: %s" % [second, dealt])
		check(taken(target) == 6.0 + 3.0 * second and taken(other) == 6.0 + 3.0 * second and taken(far) == 0.0, "and adds a stack")
		before = [target.hp, other.hp]
		skills.progression.tick(0.98)
		check([target.hp, other.hp] == before, "nothing in between")
	var before: Array = [target.hp, other.hp]
	skills.progression.tick(0.5)
	check(ground.fields.is_empty(), "the field ends after 1.5 seconds")
	skills.progression.tick(5.0)
	check([target.hp, other.hp] == before, "with no further hit")
	# Dropped when its caster is gone.
	for leave: String in ["distance", "map", "death"]:
		if not check(start_static(target) and ground.fields.size() == 1, "a new field"): return
		before = [target.hp, other.hp]
		var at: Vector2 = world.player.global_position
		var map: Variant = world.field_map
		match leave:
			"distance": world.player.global_position += Vector2(48 * 16, 0)
			"map": world.field_map = PlayableField.new()
			"death": world.hp = 0
		skills.progression.tick(0.01)
		check(ground.fields.is_empty() and [target.hp, other.hp] == before, "no field hit after: " + leave)
		world.player.global_position = at
		world.field_map = map
		world.hp = 100000
	var row: Dictionary = skills._current_source_effect_row({"id":STATIC, "source523_effect_row":ground.spec(107313).row})
	evidence["effect_row"] = [int(row.get("ID", 0)), int(ground.spec(107313).field.row.get("ID", 0))]
