extends "res://tests/original_proc_main_base.gd"
## Every class's skills against their own original 523 rows and description,
## on actual Main with the original pack (full skill audit 2026-12-23). One
## boot; each class keeps its cases in tests/skill_effects523/<class>.gd:
##   const JOB := "기사"
##   func run(t) -> void   # t is this test: check, cast, attack, spawn, ...
## `--jobs=기사,요정` runs only those case files.
const CASES: Dictionary = {
	"engine_a": preload("res://tests/skill_effects523/engine_a.gd"),
	"engine_b": preload("res://tests/skill_effects523/engine_b.gd"),
	"common": preload("res://tests/skill_effects523/common.gd"),
	"engine_c": preload("res://tests/skill_effects523/engine_c.gd"),
	"engine_d": preload("res://tests/skill_effects523/engine_d.gd"),
	"engine_e": preload("res://tests/skill_effects523/engine_e.gd"),
	"기사": preload("res://tests/skill_effects523/knight.gd"),
	"광전사": preload("res://tests/skill_effects523/berserker.gd"),
	"요정": preload("res://tests/skill_effects523/elf.gd"),
	"군주": preload("res://tests/skill_effects523/lord.gd"),
	"마법사": preload("res://tests/skill_effects523/wizard.gd"),
	"투사": preload("res://tests/skill_effects523/warrior.gd"),
	"암흑기사": preload("res://tests/skill_effects523/darkknight.gd"),
	"총사": preload("res://tests/skill_effects523/gunner.gd"),
	"다크엘프": preload("res://tests/skill_effects523/darkelf.gd"),
	"신성검사": preload("res://tests/skill_effects523/holyknight.gd"),
	"사신": preload("res://tests/skill_effects523/reaper.gd"),
	"뇌신": preload("res://tests/skill_effects523/thunder.gd"),
	"마검사": preload("res://tests/skill_effects523/runeknight.gd"),
	"공통": preload("res://tests/skill_effects523/common.gd")}
var held: String = "한손검"
var current_job: String = "기사"
var ground: Vector2 = Vector2.INF

func job() -> String: return current_job
func marker() -> String: return "SKILL_ORIGINAL_EFFECTS"
func weapon() -> Dictionary: return {"name":"검증 무기", "slot":"weapon", "type":held}

func cases() -> void:
	var only: PackedStringArray = []
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--jobs="): only = arg.trim_prefix("--jobs=").split(",")
	ground = preload("res://tests/active_source_test_positions.gd").combat(world, [Vector2(world.tile_size, 0), Vector2(world.tile_size * 3, 0)])
	check(ground.is_finite(), "open combat ground outside the safe zone")
	for name: String in CASES:
		if not only.is_empty() and name not in only: continue
		var suite: RefCounted = CASES[name].new()
		current_job = str(suite.JOB)
		var before: int = checks
		var failed: int = failures.size()
		suite.run(self)
		evidence["cases " + name] = [checks - before, failures.size() - failed]

## A fresh character of the case's class with only these skills learned.
func arrange(names: Array, weapon_type: String, level: int = 90) -> void:
	held = weapon_type
	world.player.global_position = ground
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.skill_global_cooldown = 0
	skills.progression.on.clear()
	skills.status.clear()
	prepare(names, level)
	catalog.revision += 1
	world.hp = world._effective_max_hp()
	world.mp = 5000

func record(name: String) -> Dictionary: return catalog.record_for(name)
func resolved(name: String) -> Dictionary: return catalog.resolve(record(name))

## A manual press of the learned skill on `target`; the queued contact lands
## at once and flights finish. True when the cast was accepted and paid.
func cast(name: String, target: TwilightMonster = null, keep_reuse: bool = false) -> bool:
	if not keep_reuse:
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0
	world.pending_attack.clear()
	world.player.cancel_attack()
	world.selected_monster = target
	var items: Variant = resolved(name).get("items", {})
	if items is Dictionary:
		for item: Variant in items: world.inventory[str(item)] = maxi(int(world.inventory.get(str(item), 0)), int(items[item]) * 5)
	var ok: bool = skills.cast(record(name), true)
	settle()
	return ok

func settle(seconds: float = 0.8) -> void:
	if not world.pending_attack.is_empty():
		var id: int = int(world.pending_attack.get("id", -1))
		world._release_player_attack(id)
		world._release_player_attack(id)
	for i: int in int(seconds * 30.0): world.combat_flights._physics_process(1.0 / 30.0)

## Skill time only (buff and effect timers), the world stays stopped.
func pass_time(seconds: float) -> void:
	for i: int in int(ceilf(seconds * 10.0)): skills.tick(0.1)

## Remaining seconds of `name` before it can be used again.
func reuse(name: String) -> float: return float(world.skill_cooldowns.get(name, 0))

## A value of one original Bonus row: the expectation comes from the pack.
func original(table: String, link_id: int) -> float: return float(bonus_of(link_id, table).get("Value", 0))

## How many of `count` presses satisfy `hit`; compared with the original chance.
func success_rate(label: String, chance: float, count: int, press: Callable) -> void:
	var seen: int = 0
	for i: int in count:
		if press.call(): seen += 1
	evidence["rate " + label] = [seen, count]
	check(absf(seen - count * chance) <= maxf(3.0, 4.0 * sqrt(count * chance * (1.0 - chance))), "%s succeeds at %.1f%%: %d of %d" % [label, chance * 100.0, seen, count])
