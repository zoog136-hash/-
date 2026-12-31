extends RefCounted
## Effects of the final CON / INT / WIS and of a killer's 죽음 that the original
## tables only name (UIStaticTextData_Korean STATINFO_*), user decision
## 2026-12-24. The numbers are published ones, each with its source grade:
## A = official Korean notice, C = several independent players agree,
## 추정 = inferred from them. Sources: docs/STAT_EFFECTS523.md.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const RANK_WEIGHT = preload("res://scripts/ai_users/rank_weight523.gd")

## CON: +5 % potion recovery at 20 and per 10 more (A, 2021-02-10 notice; the
## running totals 10 / 15 / 20 at 30 / 40 / 50 are 추정).
const CON_POTION_FIRST: int = 20
const CON_POTION_STEP: int = 10
const CON_POTION_PERCENT: int = 5
## ConstantData 282 MaxStatValue: the last published step.
const CON_POTION_MAX_CON: int = 50

## INT: MP cost -floor(INT * 2 / 3) % (values C, the formula 추정); no source
## above 45, so a higher INT counts as 45.
const INT_MP_MAX_INT: int = 45

## Natural MP recovery: every 15 s (C), floor(WIS / 5) (C) + floor(level /
## ClassLevelDenominator MPRegen) MP (original divisor, its use here 추정).
const NATURAL_MP_SECONDS: float = 15.0
const NATURAL_MP_WIS: int = 5
const MP_REGEN_DENOMINATOR: int = 26

## A killer's 죽음: every 3 points take 0.3 percentage points more experience
## (A, official 2019-01-14 test, measured up to +9; no published value above).
const DEATH_STEP: int = 3
const DEATH_STEP_PERCENT: float = 0.3

static var _divisors: Dictionary = {}

static func con_potion_percent(con: int) -> int:
	if con < CON_POTION_FIRST: return 0
	return (int(float(mini(con, CON_POTION_MAX_CON) - CON_POTION_FIRST) / CON_POTION_STEP) + 1) * CON_POTION_PERCENT

## `more`: points above the 30 % of INT 45 (AddMPConsumeMaxPercent, 10 of 매직
## 마스터(에이션트)); that INT goes on at the same rate up to them is 추정.
static func int_mp_percent(intelligence: int, more: int = 0) -> int:
	return int(float(clampi(intelligence, 0, INT_MP_MAX_INT + int(more * 1.5)) * 2) / 3.0)

static func killer_exp_percent(points: int) -> float:
	return DEATH_STEP_PERCENT * float(int(float(maxi(0, points)) / DEATH_STEP))

## --- MP cost ----------------------------------------------------------------

## The final cost of a cast. The saved MP is rounded down, so the cost is
## rounded up (추정), and a skill that costs MP never becomes free.
static func reduced_mp(raw: int, percent: int) -> int:
	return 0 if raw <= 0 else maxi(1, raw - int(float(raw * percent) / 100.0))

## The final stat, its worn parts read together (_read_in_stat_scope).
static func final_stat(world: Object, stat: String) -> int:
	return int(world._read_in_stat_scope(world._effective_attribute.bind(stat)))

## INT's reduction as last published (world.mp_cost_percent). Every stat change
## publishes the character state, and an equipment change empties the value, so
## no cast or AUTO check walks the worn items for it.
static func mp_percent(world: Object) -> int:
	var kept: Variant = world.get("mp_cost_percent") if is_instance_valid(world) else null
	if kept == null: return 0
	return int(kept) if int(kept) >= 0 else publish_mp_percent(world)

static func publish_mp_percent(world: Object) -> int:
	var skills: Variant = world.get("original_skills")
	world.mp_cost_percent = int_mp_percent(final_stat(world, "INT"), skills.more_mp_percent() if skills is Object and skills.has_method("more_mp_percent") else 0)
	return world.mp_cost_percent

## The one cost every check, payment and text reads (skill_service.spend hands
## it to the ammunition and material owners inside the skill). "mp_exact" marks
## an upkeep or a proc payment: only the cast itself is reduced.
static func skill_mp(world: Object, skill: Dictionary) -> int:
	var raw: int = maxi(0, int(skill.get("mp", 0)))
	return raw if raw == 0 or bool(skill.get("mp_exact", false)) else reduced_mp(raw, mp_percent(world))

## --- Natural MP recovery ----------------------------------------------------

## The class's original MPRegen level divisor (40, 마검사 20); 0 without the row.
static func mp_level_divisor(world: Object, job: String) -> int:
	if _divisors.has(job): return _divisors[job]
	var skills: Variant = world.get("original_skills")
	if skills == null or skills.catalog == null or skills.catalog.source523 == null: return 0
	var class_id: int = int(skills.catalog.source523.bindings.get("class_ids", {}).get(job, 0))
	var divisor: int = 0
	if class_id > 0:
		for row: Dictionary in SOURCE.related("ClassLevelDenominator", "ClassID", class_id):
			if int(row.get("LevelDenominatorTypeID", 0)) == MP_REGEN_DENOMINATOR: divisor = int(row.get("LevelDenominatorValue", 0))
	if divisor > 0: _divisors[job] = divisor
	return divisor

static func natural_mp(wisdom: int, level: int, divisor: int) -> int:
	return int(float(maxi(0, wisdom)) / NATURAL_MP_WIS) + (int(float(maxi(0, level)) / divisor) if divisor > 0 else 0)

static func natural_mp_tick(world: Object) -> int:
	return natural_mp(final_stat(world, "WIS"), int(world.level), mp_level_divisor(world, str(world.job_class)))

## patch523_passive_items.tick's weight rule: recovery stops from half the
## carried weight unless a worn item or the 랭킹 bonus keeps it.
static func weight_permits(world: Object, effects: Dictionary) -> bool:
	return world._inventory_total_weight()*2 < world._carrying_capacity() or int(effects.get("HPMPRegenOverWeight",0)) > 0 or RANK_WEIGHT.keeps_recovery(world)

## 멘탈 포커스 (MPRegenOverWeightProbability): this share of the MP the
## weight penalty takes away comes back.
static func kept_mp(world: Object, lost: int) -> int:
	if world.get("original_skills") == null: return 0
	return int(floor(maxi(0,lost)*clampf(float(world.original_skills.stat("mpRegenOverWeightPct")),0.0,100.0)/100.0+0.0001))

## One timer per frame; the stats and the carried weight are read when a tick
## is due. It writes no log line and requests no save: the MP goes with the
## next ordinary one.
static func tick_natural_mp(world: Object, delta: float) -> void:
	world.natural_mp_elapsed += maxf(0.0, delta)
	if world.natural_mp_elapsed < NATURAL_MP_SECONDS: return
	var cycles: int = int(floor(world.natural_mp_elapsed / NATURAL_MP_SECONDS))
	world.natural_mp_elapsed = fmod(world.natural_mp_elapsed, NATURAL_MP_SECONDS)
	if world.hp <= 0: return
	var maximum: int = world._effective_max_mp()
	if world.mp >= maximum: return
	var effects: Dictionary = world.equipment_effects.get("source_item_passives", {})
	var gain: int = cycles * natural_mp_tick(world)
	if not weight_permits(world, effects): gain = kept_mp(world, gain)
	if gain <= 0: return
	world.mp = mini(maximum, world.mp + gain)
	world._refresh_combat_hud()
