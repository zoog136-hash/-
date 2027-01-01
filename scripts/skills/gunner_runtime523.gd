extends RefCounted
## Runs the source-built 총사 skills of gunner_spells523.gd: 아이스 런처, 매지컬 샷
## and its four bullets, 브레이크 샷 and its two passives, 앱솔루트 제로, 클리어 샷.
## Aiming, costs, the flight and AUTO are the ordinary cast of skill_service; it
## hands the landed shot to impact().
##
## Readings the tables do not settle (추정):
##  - Success: the existing formula of original SpellHitProbability rows
##    (patch523_equipment_spells.buff_chance_raw): base, less the target's MR
##    times the row's multiplier, or, for a row marked SpellHitProbabilityByLevel,
##    plus the multiplier in %p for each level above the target
##    (status_service.level_bonus), within the row's min and max. Status
##    resistance and the boss factors are those of status_service.
##  - 앱솔루트 제로 stacks at 75 %, 100 % on a chilled target (Bonus 1918101 and
##    1918121, 8 s at 1918041 / 1918071): 523 does not ship the composition node
##    these rows belong to; they stand beside its stack buff 83911 (1918031,
##    1918061), and the text says a chilled target is likelier.
##  - 매지컬 샷 and 브레이크 샷: which rows are theirs (gunner_spells523 NODES).
##    A stage's IgnoreSpecialResistance is taken off the target's resistance.
##  - The chill field pulses when it opens and once per interval.
##  - TargetLimitCount 0 is the usual 8 targets.
##  - EraseOnDistance counts 48 px cells, as for the field of static_field523.
##  - 데스 스나이핑 with 앱솔루트 제로 ON is 104871 / 104881 (데우스): the numbers
##    of 47702 / 67551, its own pictures, and one 빙결 stack by 105858 (via
##    105868). That stack's chance is FROST_ROWS, unlinked Bonus rows between
##    those of 105848 and 105868. DistanceAttackClassID 11 (the farthest
##    distance's damage always) has no table in 523: no bonus.
##  - 그레시안 실드 with it ON is 105611 / 105621: 10 % less damage of the three
##    kinds while the shield stands (BuffClass 84331 / 84341). The ShieldID of
##    those buffs has no table either: the shield keeps its amount.
##  - 대시(트루퍼) and 앱솔루트 제로 both learned (ON or OFF): two dash bullets
##    (BuffClass 84451), each loaded again in turn. The ON rows 105571 / 105591
##    are the same as 60563 / 105451.
##  - 차징 샷 (18004): ChargeBonus gives 매지컬 샷 two steps of 0.9 s. CHARGED are
##    the unlinked success rows of each step, in the order and with the
##    BuffClass and IgnoreSpecialResistance rows of the bullets they belong to
##    (3 points more a step); the step's other effect is the knockback 67011 /
##    105531. Holding the skill's quick slot charges it (pointer_transfer.gd) and
##    letting go shoots at the step reached; the last step shoots by itself after
##    its FinalStepMaxStepTime. Every other cast, a tap included, is step 0.
const SPELLS = preload("res://scripts/skills/gunner_spells523.gd")
const MAP_LOADING = preload("res://scripts/boot/dungeon_loading.gd")
const LEVELS = preload("res://scripts/cards/relic_spell_levels.gd")
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const ZERO_ID := "m523:spell:104521"
const ENHANCE_POLICY := "source_equipment_buff_"
const SLOW := "skill:gunner523"
const AREA_CELL := 48.0
const TARGETS := 8
const CHILL := 104561
const FIELD := 104551
const CHILL_BUFF := 83891
const STACK_BUFF := 83911
const STACK_SECONDS := 8.0
const STACK_BASE := 0.75
const STACK_BASE_CHILLED := 1.0
const FREEZE := 104771
const BURST := 104781
const ZERO_ON := 104611
const ZERO_BUFF := 83921
const FROZEN_INVOKE := 18961
const SCALE_INVOKE := 18991
const STACK_INVOKE := 18891
const COUNTER := 67721
const COUNTER_TITAN := 54373
const COUNTER_EFFECT := 67681
const RAPID_SHOT := 17324
const PEACEMAKER := 67021
## 래피드 샷(피스메이커), 앱솔루트 제로 OFF / ON: the same numbers, other pictures.
## Its nodes ask for the target's 현상 수배 (BuffClass 84001), and for the buff
## 83961 of the same proc on the caster, which this game does not keep apart.
const PEACEMAKER_ROWS: Array[int] = [104811, 104861]
const GUARD := 105611
const GUARD_BUFF := 84331
const GUARD_KINDS: Dictionary = {"melee":"MeleeDamageReductionPercent", "ranged":"RangeDamageReductionPercent", "magic":"MagicDamageReductionPercent"}
const SHIELD_SPELL := 54353
const DASH := 17514
const DASH_TROOPER := 60583
const DASH_BULLETS := 2
const FROST_ROWS: Dictionary = {"base":1964218, "min":1964178, "max":1964208, "mr":1964158, "by_level":1964198}
const CHARGING := 18004
## Longest rest of the 8 s reuse time a held slot waits out before it charges:
## this game's choice, as long as a shot let go of waits (FinalStepMaxStepTime).
const REUSE_WAIT: float = 3.0
const DEUS := 67221
const DEUS_BUFF := 69131
## Bullet -> [success base rows of step 1, of step 2], one per enhancement stage.
const CHARGED: Dictionary = {
	SPELLS.STUN:[[1941891, 1941871, 1941851, 1941831, 1941251], [1943811, 1942011, 1941991, 1941971, 1941181]],
	SPELLS.GRAB:[[1942691, 1942681, 1942671, 1942661, 1942551], [1942941, 1942931, 1942921, 1942911, 1942801]],
	SPELLS.HORROR:[[1942331], [1942041]], SPELLS.CANCEL:[[1942471], [1942391]]}
const KNOCKBACKS: Array[int] = [67011, 105531]
## Bonus rows of BuffClass 83921 that name a picture.
const ON_PICTURE := 1936041
const SHOT_PICTURE := 1936051
const FROZEN_SHOT_PICTURE := 1937641
## Default order when no bullet is chosen: the first learned one the target can take.
const BULLET_ORDER: Array[int] = [SPELLS.STUN, SPELLS.HORROR, SPELLS.GRAB, SPELLS.CANCEL]
const STATUS: Dictionary = {SPELLS.STUN:"stun", SPELLS.HORROR:"fear", SPELLS.GRAB:"hold"}

var owner_ref: WeakRef
var service: RefCounted:
	get: return owner_ref.get_ref() if owner_ref != null else null
## Target instance id -> {target, life_id, chill, stacks, stack_left, frozen,
## fear, blocked:{BuffGroup id: seconds}} of the enemies under one of these
## effects. Empty for everyone else, so nothing below costs them anything.
var enemies: Dictionary = {}
var fields: Array = []
## Dealing the hit of a weapon-attack skill (래피드 샷), or a freeze's burst.
var _weapon_shot: bool = false
var _burst: bool = false
var _upkeep: float = 0.0
var _rapid: String = ""
## Percent less damage per attack kind while the 그레시안 실드 raised with
## 앱솔루트 제로 ON stands; empty for everyone else.
var _guard: Dictionary = {}
## Dash bullets not loaded (a fraction while one loads) and one's time.
var _dash_missing: float = 0.0
var _dash_reload: float = 0.0
## 매지컬 샷 being charged: {elapsed, ends:[seconds of each step], hold, shown,
## outside: the finger is off the slot}. Let go: also {fire: its step, due: seconds
## it may wait for the attack in progress}.
var _charge: Dictionary = {}

func configure(owner: RefCounted) -> void: owner_ref = weakref(owner)

func clear() -> void:
	for entry: Dictionary in enemies.values(): _release(entry)
	enemies.clear()
	fields.clear()
	_upkeep = 0.0
	_guard.clear()
	_charge.clear()

# ------------------------------------------------------------- switches

func _owned(spell: int) -> bool:
	var record: Dictionary = service.catalog.by_id.get(SPELLS.skill_id(spell), {})
	return not record.is_empty() and service.catalog.owned(record)

## The switch alone: asked on every hit, so it is the first and only cost of a
## character without the skill.
func _zero_switch() -> bool:
	return owner_ref != null and bool(service.toggles.get(ZERO_ID, false))

## A skill bound to its own original row is learned.
func _knows(spell: int) -> bool:
	var record: Dictionary = service.catalog.by_id.get(service.catalog.source523.record_for_spell(spell), {})
	return not record.is_empty() and service.catalog.owned(record)

## 앱솔루트 제로 is ON.
func absolute_zero_on() -> bool:
	return _zero_switch() and _owned(SPELLS.ZERO)

## A press that only switches: the choice of a bullet, and turning 앱솔루트 제로 OFF.
func admits(skill: Dictionary) -> bool:
	var kind: String = str(skill.get("gunner523", ""))
	if kind != "series" and not (kind == "zero" and bool(service.toggles.get(str(skill.id), false))): return false
	return service.world.hp > 0 and service.catalog.owned(skill)

## True / false when the press ends here, null for an ordinary cast.
func cast(skill: Dictionary, manual: bool) -> Variant:
	match str(skill.gunner523):
		"series": return _choose(skill)
		"zero": return _switch_zero(skill)
		"clear":
			# TargetKind 601 is a party member other than the caster.
			if manual: service.world.hud.show_message("대상이 없습니다 · 파티원에게만 사용할 수 있습니다")
			return false
		"magic":
			if _learned_bullets().is_empty():
				if manual: service.world.hud.show_message("매지컬 샷 계열 스킬을 먼저 습득하세요")
				return false
			# Only the charge let go of (_shoot) is a charged shot; AUTO waits for it.
			if not _charge.is_empty():
				if not manual: return false
				if _charge.has("fire"): skill["charged523"] = _charge.fire
	return null

func auto_wants(skill: Dictionary, target: TwilightMonster) -> bool:
	match str(skill.gunner523):
		"ice", "break": return is_instance_valid(target) and not target.dead
		"magic":
			if not _charge.is_empty() or not is_instance_valid(target) or target.dead: return false
			var bullet: int = bullet_for(target)
			return bullet > 0 and (not STATUS.has(bullet) or float(target.get(STATUS[bullet] + "_remaining")) <= 0.0)
	return false

func _choose(skill: Dictionary) -> bool:
	var chosen: bool = not bool(service.toggles.get(str(skill.id), false))
	for bullet: int in BULLET_ORDER: service.toggles.erase(SPELLS.skill_id(bullet))
	if chosen: service.toggles[str(skill.id)] = true
	# Slots pulled down for another bullet show the new choice.
	for slot: Variant in service.world.quickslots:
		if slot is Dictionary and str(slot.get("kind", "")) == "skill" and BULLET_ORDER.has(SPELLS.spell_of(str(slot.get("skill_id", "")))) and bool(slot.get("auto", false)):
			slot["auto"] = chosen and str(slot.skill_id) == str(skill.id)
	service.world.hud.show_message(str(skill.name) + (" 선택" if chosen else " 선택 해제"))
	service.world._update_hud("gunner_runtime523._choose")
	service.world._request_deferred_save()
	return true

func _learned_bullets() -> Array:
	return BULLET_ORDER.filter(func(bullet: int) -> bool: return _owned(bullet))

## The bullet 매지컬 샷 fires at `target`: the chosen one, else the first of
## BULLET_ORDER the target is not immune to, else the first learned one. 0 = none.
func bullet_for(target: TwilightMonster) -> int:
	var learned: Array = _learned_bullets()
	for bullet: int in learned:
		if bool(service.toggles.get(SPELLS.skill_id(bullet), false)): return bullet
	for bullet: int in learned:
		if not STATUS.has(bullet) or service.status.can_affect({"status":STATUS[bullet]}, target): return bullet
	return int(learned[0]) if not learned.is_empty() else 0

func _zero_items() -> Dictionary:
	return {SPELLS.MATERIAL:SPELLS.number(ZERO_BUFF, "SpellMaterialAmount", true)}

func _switch_zero(skill: Dictionary) -> bool:
	var on: bool = not bool(service.toggles.get(str(skill.id), false))
	if on:
		var problem: String = service.cost_reason({"id":str(skill.id), "items":_zero_items()})
		if not problem.is_empty():
			service.world.hud.show_message(problem)
			return false
		if not service.original_procs._pay(str(skill.id), _zero_items()):
			service.world.hud.show_message(_unpaid())
			return false
		service.toggles[str(skill.id)] = true
		_upkeep = 0.0
	else: service.toggles[str(skill.id)] = false
	service.world.hud.show_message(str(skill.name) + (" ON" if on else " OFF"))
	service.world._update_hud("gunner_runtime523._switch_zero")
	if on: _picture(ON_PICTURE, service.world.player.global_position)
	service.world._request_deferred_save()
	return true

## 100 정제석 each second while ON; OFF when they cannot be paid
## (RefreshToggleOffOnRemove). False: a save in progress, asked again next tick.
func _pay_zero() -> bool:
	var id: String = SPELLS.skill_id(SPELLS.ZERO)
	if service.original_procs._pay(id, _zero_items()): return true
	if STACK.busy or STACK.save_paused(): return false
	service.toggles[id] = false
	service.world.hud.show_message("앱솔루트 제로 OFF · " + _unpaid())
	service.world._update_hud("gunner_runtime523._pay_zero")
	return true

## Why the 정제석 were not taken: too few, locked, or held by a save.
func _unpaid() -> String:
	var plan: Dictionary = service.material_plan({"id":SPELLS.skill_id(SPELLS.ZERO), "items":_zero_items()})
	if not str(plan.reason).is_empty(): return str(plan.reason)
	return "지금은 정제석을 사용할 수 없습니다"

# ------------------------------------------------------------- chances

## Enhancement stage of a skill: its card's stage and the worn relic's raise,
## as relic_spell_levels.project reads them for the other skills.
func stage(spell: int) -> int:
	var card: int = int(SPELLS.SPELLS[spell][1])
	return int(LEVELS.level_for(service.world, int(SPELLS.SOURCE.row("BuffCard", card).get("GradeID", 0)), LEVELS.skill_card_level(service.world, card)).effective_level)

func _ready_to_fire() -> bool:
	return _knows(SPELLS.READY)

## The existing success formula of original rows (see the header), 0..1.
## `charge` is the charging step of a 매지컬 샷.
func row_chance(spell: int, target: TwilightMonster, at_stage: int = 0, ready: bool = false, charge: int = 0) -> float:
	var row: Dictionary = {}
	for field: String in FROST_ROWS: row[field] = SPELLS.success(spell, field, at_stage, ready)
	if charge > 0:
		var bases: Array = CHARGED[spell][charge - 1]
		row.base = _bonus(bases[clampi(at_stage, 0, bases.size() - 1)])
	return _chance(row, target)

static func _bonus(id: int) -> int:
	return int(SPELLS.SOURCE.row("Bonus", id).get("Value", 0))

func _chance(row: Dictionary, target: TwilightMonster) -> float:
	var world: Node = service.world
	var policy: Dictionary = world.PATCH523_ENHANCE.policy()
	var raw: float = float(row.base)
	if int(row.by_level) == 1:
		raw += service.Status.level_bonus({"status_level_step":float(row.mr) / 100.0}, target, world) * 1000000.0
	else:
		var resistance: float = float(world.card_collections.magic_resistance_after_pierce(maxi(0, target.magic_resistance + int(service.status.magic_resist_change(target)))))
		raw -= resistance * float(row.mr) * float(policy.get(ENHANCE_POLICY + "mr_coefficient_unit_raw", 0))
	return clampf(raw, float(row.min), float(row.max) if int(row.max) > 0 else 1000000.0) / 1000000.0

func _ice_lands(chance: float, target: TwilightMonster) -> bool:
	var skill: Dictionary = {"id":SPELLS.skill_id(SPELLS.ZERO), "status":"ice", "status_chance":chance}
	return service.status.can_affect(skill, target) and service.world.rng.randf() < service.status.chance(skill, target, service.world)

func _boss_time(target: TwilightMonster) -> float:
	return float(service.status.rules.get("boss_duration_factor", .35)) if target.is_boss else 1.0

# ------------------------------------------------------------- landed shots

func impact(skill: Dictionary, target: TwilightMonster) -> void:
	if not is_instance_valid(target) or target.dead: return
	match str(skill.gunner523):
		"ice": _ice_launcher(skill, target)
		"magic": _magic_shot(skill, target)
		"break": _break_shot(skill, target)
	service.world._refresh_combat_hud()

func _show(row_id: int, stage: String, point: Vector2) -> void:
	var row: Dictionary = SPELLS.SOURCE.row("SpellClass", row_id)
	if not row.is_empty(): service._emit_verified_source_effect({"id":"gunner523:%d" % row_id, "source523_effect_row":row, "mode":"attack"}, stage, point)

func _picture(bonus: int, point: Vector2) -> bool:
	return service.world.player.original_source_preview.notify_current_source_table_effect("Bonus", SPELLS.SOURCE.row("Bonus", bonus), "Value", point, 0)

## One hit of a row's SpellDamageBase + dice; a miss shows as one.
func _strike(skill: Dictionary, spell: int, target: TwilightMonster, kind: String, sure: bool = false) -> bool:
	var hit: Dictionary = {"id":str(skill.id), "name":str(skill.name), "source_spell":spell, "power":SPELLS.number(spell, "SpellDamageBase"), "attack_type":kind, "element":"physical", "shape":"single",
		"source_damage_dice":{"number":SPELLS.number(spell, "SpellDamageDiceNumber"), "sides":SPELLS.number(spell, "SpellDamageDiceSpotCount")},
		"source523_weapon_based":SPELLS.number(spell, "SpellWeaponBasedDamage") == 1}
	if not sure and service.world.rng.randf() >= service.hit_chance(hit, target):
		target.show_miss()
		service.log_multi_hit(hit, target, 0, false, true)
		return false
	service.deal_damage(hit, target, Vector2.INF, true)
	return true

func _near(at: Vector2, cells: float) -> Array[TwilightMonster]:
	var world: Node = service.world
	var result: Array[TwilightMonster] = []
	for child: Node in world.monsters_root.get_children():
		if not child is TwilightMonster or child.dead or child.is_queued_for_deletion() or child.concealed523: continue
		if child.global_position.distance_squared_to(at) <= pow(cells * AREA_CELL, 2) and world._has_line_of_sight_world(at, child.global_position): result.append(child)
	if result.size() <= TARGETS: return result
	result.sort_custom(func(a: TwilightMonster, b: TwilightMonster) -> bool: return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	result.resize(TARGETS)
	return result

func _ice_launcher(skill: Dictionary, target: TwilightMonster) -> void:
	var at: Vector2 = target.global_position
	service._emit_verified_source_effect(skill, "impact", target.combat_hit_position())
	var cells: float = float(SPELLS.SOURCE.row("SpellClass", SPELLS.ICE).get("TargetAreaRadius", 0))
	for victim: TwilightMonster in _near(at, cells):
		if not is_instance_valid(victim) or victim.dead: continue
		if _strike(skill, SPELLS.ICE, victim, "ranged") and is_instance_valid(victim) and not victim.dead: service.trigger("on_hit", victim, skill)
		chill(victim)
	# 105848 with 앱솔루트 제로 ON: one stack on the aimed target only.
	if absolute_zero_on(): stack_frost(target, 1.0)
	fields.append({"at":at, "map":service.world.field_map, "age":-SPELLS.number(CHILL, "NextSpellDelay") / 1000.0, "pulses":0})

func _magic_shot(skill: Dictionary, target: TwilightMonster) -> void:
	var bullet: int = bullet_for(target)
	if bullet <= 0: return
	var shown: int = SPELLS.BULLETS[bullet][0]
	var spell: int = SPELLS.BULLETS[bullet][1]
	var series: Dictionary = service.catalog.by_id[SPELLS.skill_id(bullet)]
	_show(shown, "impact", target.combat_hit_position())
	if _strike(series, spell, target, "magic") and is_instance_valid(target) and not target.dead: service.trigger("on_hit", target, skill)
	if not is_instance_valid(target) or target.dead: return
	var charge: int = int(skill.get("charged523", 0))
	var applied: bool = false
	if bullet == SPELLS.CANCEL:
		applied = service.world.rng.randf() < row_chance(bullet, target, stage(bullet), false, charge)
		if applied: _remove_buffs(target, func(row: Dictionary) -> bool: return bool(row.get("IsGood", false)) and not bool(row.get("IsImmuneToCancellation", false)))
	else:
		var debuff: Dictionary = {}
		var buff: int = SPELLS.number(spell, "BuffClassID")
		if bullet == SPELLS.HORROR: debuff = {"source_ranged_taken_pct":SPELLS.number(buff, "AttackedRangeDamageScale", true) / 10000.0}
		var at_stage: int = stage(bullet)
		var chance: float = row_chance(bullet, target, at_stage, false, charge)
		# status.apply multiplies by (100 - resistance): give back what is ignored.
		var resistance: float = clampf(service.status.effective_resistance(target, STATUS[bullet]), 0.0, 100.0)
		var ignored: float = minf(resistance, SPELLS.success(bullet, "ignore", at_stage) / 10000.0)
		if ignored > 0.0 and resistance < 100.0: chance *= (100.0 - resistance + ignored) / (100.0 - resistance)
		applied = service.status.apply({"id":str(series.id), "status":STATUS[bullet], "status_chance":chance, "debuff":debuff, "source_debuff":service.status.buff_identity(buff),
			"duration_bounds":[SPELLS.number(spell, "SpellDebuffMinDuration"), SPELLS.number(spell, "SpellDebuffMaxDuration")]}, target, service.world)
		if applied and bullet == SPELLS.HORROR:
			var entry: Dictionary = _enemy(target)
			entry.fear = target.fear_remaining
			_refresh_speed(entry)
	service.log_skill_effect(series, target, applied)
	if applied: _show(shown, "success", target.combat_hit_position())
	if charge > 0: _knock_back(target, charge)

## 67011 / 105531 (TargetKind 52, a player; monsters too by the user's decision
## of 2026-11-16): never a boss, nor an enemy that cannot leave its place.
func _knock_back(target: TwilightMonster, step: int) -> void:
	if target.shows_boss_marker() or target.walkless_body(): return
	# 105531 has no SpellMoveEffectSet: the same move with its own distance.
	var move: Dictionary = service.spell_move.plan(KNOCKBACKS[0])
	if str(move.get("kind", "")) != "target_knockback": return
	move.merge({"ok":true, "move_cells":SPELLS.number(KNOCKBACKS[step - 1], "SpellMoveMultiple")}, true)
	service.spell_move.begin(move, target, service.catalog.source_weapon_type_id())

# ------------------------------------------------------------- 차징 샷

## This quick slot is held to charge: 매지컬 샷 of a character with 차징 샷.
func charges(entry: Dictionary) -> bool:
	if str(entry.get("kind", "")) != "skill" or not _knows(CHARGING): return false
	return str(service.world._skill_record(str(entry.get("skill_id", entry.get("id", "")))).get("id", "")) == SPELLS.skill_id(SPELLS.MAGIC) and _owned(SPELLS.MAGIC)

## A finger rests on that slot for `seconds`: 1 it charges, 0 not yet (an attack
## is in progress, or its own reuse time is almost over), -1 refused, with the reason a cast gives.
func hold(seconds: float) -> int:
	var world: Node = service.world
	if world.death_recovery.blocked() or MAP_LOADING.busy(world): return -1
	var record: Dictionary = service.catalog.by_id[SPELLS.skill_id(SPELLS.MAGIC)]
	var reuse: float = float(world.skill_cooldowns.get(str(record.name), 0.0))
	if _swinging() or (reuse > 0.0 and reuse <= REUSE_WAIT): return 0
	var scope: String = service._begin_refusal(true)
	var begun: bool = service.ready(record, true) and _begin_charge(service.catalog.resolve(record), seconds)
	service._end_refusal(true, scope)
	return 1 if begun else -1

func _swinging() -> bool:
	return not service.world.pending_attack.is_empty() or service.world.skill_global_cooldown > 0.0

func _begin_charge(skill: Dictionary, seconds: float) -> bool:
	var world: Node = service.world
	if _learned_bullets().is_empty():
		world.hud.show_message("매지컬 샷 계열 스킬을 먼저 습득하세요")
		return false
	if not is_instance_valid(world._skill_target(float(skill.range), service.range_cells(skill))):
		world.hud.show_message(service._target_refusal(skill))
		return false
	var ends: Array = []
	var time: float = 0.0
	var hold: float = 0.0
	var combat: RefCounted = world.halphas_star.combat
	# With the cards' and the combination's, read once for the whole charge.
	var faster: float = combat.charge_reduction(float(SPELLS.number(DEUS_BUFF, "DecreaseChargeStepTime", true)) if _knows(DEUS) else 0.0)
	var steps: Array = SPELLS.SOURCE.related("ChargeBonus", "ChargeID", SPELLS.number(SPELLS.BULLETS[_learned_bullets()[0]][0], "ChargeID"))
	steps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.Step) < int(b.Step))
	for step: Dictionary in steps:
		time += combat.shortened(float(step.Time), faster)
		ends.append(time)
		hold = float(step.FinalStepMaxStepTime) / 1000.0
	if ends.is_empty(): return false
	_charge = {"elapsed":seconds, "ends":ends, "hold":hold, "shown":0, "outside":false}
	world.hud.show_message("%s 차징 시작 · 손을 떼면 발사" % str(skill.name))
	return true

## The finger left the slot or came back: off it, nothing shoots.
func hold_outside(outside: bool) -> void:
	if not _charge.is_empty(): _charge.outside = outside

## The finger is lifted: the shot of the step reached, or none off the slot.
func release() -> void:
	if _charge.is_empty() or _charge.has("fire"): return
	if bool(_charge.outside):
		drop_charge()
		return
	_charge.fire = _charge_step()
	_charge.due = _charge.hold
	_shoot()

## The hold was broken off: nothing was paid. A charge let go of still shoots.
func drop_charge() -> void:
	if _charge.is_empty() or _charge.has("fire"): return
	_cancel_charge()

func _cancel_charge() -> void:
	_charge.clear()
	service.world.hud.show_message("%s 차징 취소" % str(service.catalog.by_id[SPELLS.skill_id(SPELLS.MAGIC)].name))

## An ordinary cast with its own refusals; only an attack in progress is waited
## for, at most FinalStepMaxStepTime. A refused shot costs nothing and is over.
func _shoot() -> void:
	if _swinging():
		if float(_charge.due) <= 0.0: _cancel_charge()
		return
	if MAP_LOADING.busy(service.world) or not service.cast(service.catalog.by_id[SPELLS.skill_id(SPELLS.MAGIC)], true): _charge.clear()

## The charged shot is registered and paid.
func end_charge() -> void: _charge.clear()

func _charge_step() -> int:
	return _charge.ends.filter(func(end: float) -> bool: return float(_charge.elapsed) >= end).size()

func _tick_charge(delta: float) -> void:
	var world: Node = service.world
	var record: Dictionary = service.catalog.by_id[SPELLS.skill_id(SPELLS.MAGIC)]
	if world.hp <= 0 or world.player.is_stunned() or world.player.is_feared() or world.player.is_silenced() or not service.catalog.enabled(record):
		_cancel_charge()
		return
	if _charge.has("fire"):
		_charge.due = float(_charge.due) - delta
		_shoot()
		return
	_charge.elapsed = float(_charge.elapsed) + delta
	var step: int = _charge_step()
	if step > int(_charge.shown):
		_charge.shown = step
		world.hud.show_message("%s 차징 %d단계" % [str(record.name), step])
	# The last step shoots by itself, as if let go of.
	if float(_charge.elapsed) >= float(_charge.ends.back()) + float(_charge.hold): release()

func _break_shot(skill: Dictionary, target: TwilightMonster) -> void:
	service._emit_verified_source_effect(skill, "impact", target.combat_hit_position())
	var ready: bool = _ready_to_fire()
	var applied: bool = _break(target, SPELLS.HARM, SPELLS.BREAK, SPELLS.HARM, SPELLS.numbers(SPELLS.HARM, "SpellBuffGroup"), SPELLS.numbers(SPELLS.HARM, "CancelGroupExceptBuffClassID"), ready)
	if _owned(SPELLS.BREAK_BARRIER): applied = _break(target, SPELLS.BARRIER, SPELLS.BREAK_BARRIER, SPELLS.BARRIER, SPELLS.numbers(SPELLS.BARRIER, "SpellBuffGroup"), [], ready) or applied
	if _owned(SPELLS.BREAK_COUNTER):
		applied = _break(target, SPELLS.COUNTER, SPELLS.BREAK_COUNTER, COUNTER_EFFECT, SPELLS.numbers(COUNTER, "SpellBuffGroup") + SPELLS.numbers(COUNTER_TITAN, "SpellBuffGroup"), [], ready) or applied
	service.log_skill_effect(skill, target, applied)

## Removes the target's buffs of these BuffGroups and keeps new ones off for
## the row's time at the stage of `skill`.
func _break(target: TwilightMonster, node: int, skill: int, effect: int, groups: Array, kept: Array, ready: bool) -> bool:
	var at_stage: int = stage(skill)
	if service.world.rng.randf() >= row_chance(node, target, at_stage, ready): return false
	_remove_buffs(target, func(row: Dictionary) -> bool: return groups.has(int(row.get("BuffGroupID", 0))) and not kept.has(int(row.get("ID", 0))))
	var entry: Dictionary = _enemy(target)
	for group: int in groups: entry.blocked[group] = {"left":float(SPELLS.success(node, "time", at_stage, ready)), "kept":kept}
	_show(effect, "success", target.combat_hit_position())
	return true

## Timed original buffs an enemy gave itself (patch523_npc_extensions).
func _remove_buffs(target: TwilightMonster, removes: Callable) -> void:
	var held: Dictionary = service.world.patch523_npc_spells.extensions.actor_buffs
	var id: int = target.get_instance_id()
	if not held.has(id): return
	var left: Array = held[id].filter(func(entry: Dictionary) -> bool: return not removes.call(entry.source))
	if left.is_empty(): held.erase(id)
	else: held[id] = left

## Whether 브레이크 샷 still keeps this BuffClass row off `actor`.
func blocks_buff(actor: Node, buff: Dictionary) -> bool:
	if enemies.is_empty() or not is_instance_valid(actor): return false
	var entry: Dictionary = enemies.get(actor.get_instance_id(), {})
	if entry.is_empty() or int(entry.life_id) != int(actor.life_id): return false
	var rule: Dictionary = entry.blocked.get(int(buff.get("BuffGroupID", 0)), {})
	return not rule.is_empty() and not rule.kept.has(int(buff.get("ID", 0)))

# ------------------------------------------------------------- cold

func _enemy(target: TwilightMonster) -> Dictionary:
	var id: int = target.get_instance_id()
	var entry: Dictionary = enemies.get(id, {})
	if entry.is_empty() or int(entry.life_id) != target.life_id:
		entry = {"target":weakref(target), "life_id":target.life_id, "chill":0.0, "stacks":0, "stack_left":0.0, "frozen":0.0, "fear":0.0, "blocked":{}, "attack_slow":0.0}
		enemies[id] = entry
	return entry

func is_chilled(target: TwilightMonster) -> bool: return _time(target, "chill") > 0.0
func is_frozen(target: TwilightMonster) -> bool: return _time(target, "frozen") > 0.0
func frost_stacks(target: TwilightMonster) -> int: return int(_time(target, "stacks"))

func _time(target: TwilightMonster, key: String) -> float:
	if enemies.is_empty() or not is_instance_valid(target): return 0.0
	var entry: Dictionary = enemies.get(target.get_instance_id(), {})
	return float(entry[key]) if not entry.is_empty() and int(entry.life_id) == target.life_id else 0.0

## 냉기: slower movement and attacks (BuffClass 83891) for the row's 2 s.
func chill(target: TwilightMonster) -> bool:
	if not is_instance_valid(target) or target.dead or not _ice_lands(row_chance(CHILL, target), target): return false
	var entry: Dictionary = _enemy(target)
	entry.chill = maxf(float(entry.chill), SPELLS.number(CHILL, "SpellDebuffMinDuration") * _boss_time(target))
	_refresh_speed(entry)
	return true

## One 빙결 stack at `base` before resistance; the last one freezes. A frozen
## target takes none (BuffClass 84011).
func stack_frost(target: TwilightMonster, base: float) -> bool:
	if not is_instance_valid(target) or target.dead or is_frozen(target) or not _ice_lands(base, target): return false
	var limit: int = SPELLS.stacks(STACK_BUFF).size()
	if limit <= 0: return false
	var entry: Dictionary = _enemy(target)
	entry.stacks = mini(limit, int(entry.stacks) + 1)
	entry.stack_left = STACK_SECONDS * _boss_time(target)
	if int(entry.stacks) >= limit: _freeze(entry, target)
	_refresh_speed(entry)
	return true

func _freeze(entry: Dictionary, target: TwilightMonster) -> void:
	if not service.status.can_affect({"status":"stun"}, target) or not _ice_lands(row_chance(FREEZE, target), target): return
	entry.frozen = service.world.rng.randf_range(SPELLS.number(FREEZE, "SpellDebuffMinDuration"), SPELLS.number(FREEZE, "SpellDebuffMaxDuration")) * _boss_time(target)
	entry.stacks = 0
	entry.stack_left = 0.0
	target.apply_stun(float(entry.frozen))
	target.show_status_text("동결")

## The burst when the freeze ends: weapon attack + 104781's base and dice, never
## evaded or countered.
func _thaw(target: TwilightMonster) -> void:
	var row: Dictionary = SPELLS.SOURCE.row("SpellClass", BURST)
	if row.is_empty() or service.world.player.global_position.distance_to(target.global_position) > float(row.CastRange) * SPELLS.CELL: return
	_show(BURST, "impact", target.combat_hit_position())
	service.proc_depth += 1
	_burst = true
	_strike(service.catalog.by_id[SPELLS.skill_id(SPELLS.ZERO)], BURST, target, "ranged", true)
	_burst = false
	service.proc_depth -= 1

## The strongest slow of the entry's effects counts, as between other slows; an
## enemy immune to slows keeps its speed.
func _refresh_speed(entry: Dictionary) -> void:
	var move: float = 0.0
	var attack: float = 0.0
	if float(entry.chill) > 0.0:
		move = SPELLS.number(CHILL_BUFF, "MoveSpeedDecrease", true) / 1000000.0
		attack = -SPELLS.number(CHILL_BUFF, "AttackSpeedBonus", true) / 1000000.0
	if int(entry.stacks) > 0:
		var stack: Dictionary = SPELLS.stacks(STACK_BUFF)[int(entry.stacks) - 1]
		move = maxf(move, float(stack.get("MoveSpeedPercentDecrease", [0])[0]) / 1000000.0)
		attack = maxf(attack, float(stack.get("AttackSpeedPercentDecrease", [0])[0]) / 1000000.0)
	if float(entry.fear) > 0.0: move = maxf(move, SPELLS.number(SPELLS.number(SPELLS.BULLETS[SPELLS.HORROR][1], "BuffClassID"), "MoveSpeedDecrease", true) / 1000000.0)
	var target: Variant = entry.target.get_ref()
	if is_instance_valid(target) and target.status_immunities.has("slow"):
		move = 0.0
		attack = 0.0
	entry.attack_slow = attack
	_set_move(entry, move)

func _set_move(entry: Dictionary, slow: float) -> void:
	var target: Variant = entry.target.get_ref()
	if not is_instance_valid(target) or target.life_id != int(entry.life_id): return
	if slow > 0.0:
		target.source_option_sequence += 1
		target.source_option_debuffs[SLOW] = {"remaining":60.0, "sequence":target.source_option_sequence, "effects":[], "movement":1.0 - slow}
	elif not target.source_option_debuffs.erase(SLOW): return
	target._refresh_source_option_speed()

func _release(entry: Dictionary) -> void: _set_move(entry, 0.0)

func tick(delta: float) -> void:
	if _dash_missing > 0.0: _dash_missing = maxf(0.0, _dash_missing - delta / _dash_reload)
	if not _charge.is_empty(): _tick_charge(delta)
	if _zero_switch(): _tick_zero(delta)
	if not fields.is_empty(): _tick_fields(delta)
	if enemies.is_empty(): return
	for id: int in enemies.keys():
		var entry: Dictionary = enemies[id]
		var target: Variant = entry.target.get_ref()
		if not is_instance_valid(target) or target.dead or target.life_id != int(entry.life_id):
			_release(entry)
			enemies.erase(id)
			continue
		var changed: bool = false
		for key: String in ["chill", "fear"]:
			if float(entry[key]) <= 0.0: continue
			entry[key] = maxf(0.0, float(entry[key]) - delta)
			changed = changed or float(entry[key]) <= 0.0
		if int(entry.stacks) > 0:
			entry.stack_left = float(entry.stack_left) - delta
			# IsDecreaseStackOnTimeEnd: one stack less, for its time again.
			if float(entry.stack_left) <= 0.0:
				entry.stacks = int(entry.stacks) - 1
				entry.stack_left = STACK_SECONDS * _boss_time(target)
				changed = true
		for group: int in entry.blocked.keys():
			entry.blocked[group].left = float(entry.blocked[group].left) - delta
			if float(entry.blocked[group].left) <= 0.0: entry.blocked.erase(group)
		# Slower attacks: the enemy's own attack delay runs down that much slower.
		if float(entry.attack_slow) > 0.0 and target.attack_cooldown > 0.0: target.attack_cooldown += delta * float(entry.attack_slow)
		if changed: _refresh_speed(entry)
		if float(entry.frozen) > 0.0:
			entry.frozen = maxf(0.0, float(entry.frozen) - delta)
			if float(entry.frozen) <= 0.0: _thaw(target)
		if float(entry.chill) <= 0.0 and float(entry.fear) <= 0.0 and int(entry.stacks) <= 0 and float(entry.frozen) <= 0.0 and entry.blocked.is_empty(): enemies.erase(id)

func _tick_zero(delta: float) -> void:
	if service.world.hp <= 0 or not _owned(SPELLS.ZERO): return
	_upkeep += delta
	if _upkeep < 1.0: return
	_upkeep = fmod(_upkeep, 1.0) if _pay_zero() else 1.0

func _tick_fields(delta: float) -> void:
	var world: Node = service.world
	var interval: float = SPELLS.number(FIELD, "SpellPlateInterval") / 1000.0
	var row: Dictionary = SPELLS.SOURCE.row("SpellClass", FIELD)
	for field: Dictionary in fields.duplicate():
		field.age = float(field.age) + delta
		if world.hp <= 0 or not is_same(field.map, world.field_map) or interval <= 0.0 or float(field.age) >= SPELLS.number(FIELD, "SpellPlateDuration") / 1000.0 \
				or world.player.global_position.distance_to(field.at) > SPELLS.number(FIELD, "EraseOnDistance") * AREA_CELL:
			fields.erase(field)
			continue
		while float(field.age) >= interval * int(field.pulses):
			if int(field.pulses) == 0: _show(FIELD, "impact", field.at)
			field.pulses = int(field.pulses) + 1
			for target: TwilightMonster in _near(field.at, float(row.TargetAreaRadius)): chill(target)

# ------------------------------------------------------------- 빙결 탄환

## 래피드 샷 deals weapon attacks (SpellCategory SpellAttackWeapon) and counts
## as one; other skills do not.
func begin_hit(skill: Dictionary) -> void:
	_weapon_shot = _zero_switch() and _is_rapid(skill) and absolute_zero_on()

func end_hit() -> void: _weapon_shot = false

func _is_rapid(skill: Dictionary) -> bool:
	if _rapid.is_empty(): _rapid = service.catalog.source523.record_for_spell(RAPID_SHOT)
	return not _rapid.is_empty() and str(skill.get("id", "")) == _rapid

## This hit is an 빙결 탄환: a landed gun attack while 앱솔루트 제로 is ON.
func _freezing(attack: Dictionary) -> bool:
	if not _zero_switch(): return false
	if _weapon_shot: return true
	return str(attack.get("attack_type", "")) == "ranged" and not bool(attack.get("by_spell", false)) and absolute_zero_on() and SPELLS.GUNS.has(service.world._current_weapon_type())

## InvokeOption 18961: a frozen target's hit before the other damage scales.
func strengthen(target: TwilightMonster, amount: int, attack: Dictionary) -> int:
	if enemies.is_empty() or not is_frozen(target) or not _freezing(attack): return amount
	return int(amount * float(SPELLS.SOURCE.row("InvokeOption", FROZEN_INVOKE).get("Param2", 1000000)) / 1000000.0)

## InvokeOption 18991: the hit's scale after the target's reduction.
func after_reduction(attack: Dictionary) -> float:
	return float(SPELLS.SOURCE.row("InvokeOption", SCALE_INVOKE).get("Param1", 1000000)) / 1000000.0 if _freezing(attack) else 1.0

## ElementalDamage of BuffClass 83921, the original element 2 (water).
func element_damage(channel: String) -> float:
	return float(SPELLS.number(ZERO_BUFF, "ElementalDamage@2", true)) if channel == "water" and absolute_zero_on() else 0.0

## InvokeOption 18891: a landed 빙결 탄환 tries to leave a stack.
func on_attack(target: TwilightMonster, attack: Dictionary, source_skill: Dictionary) -> void:
	if not _zero_switch() or not is_instance_valid(target) or target.dead: return
	if source_skill.is_empty():
		if not _freezing(attack): return
	elif not _is_rapid(source_skill) or not absolute_zero_on(): return
	if service.world.rng.randf() < SPELLS.number(ZERO_BUFF, "InvokeOption@%d" % STACK_INVOKE, true) / 1000000.0:
		stack_frost(target, STACK_BASE_CHILLED if is_chilled(target) else STACK_BASE)

## Whether this hit passes the counter `invoke` of its target
## (IgnoreCounterBarrierProbability, more on a frozen one; the burst always).
func ignores_counter(target: TwilightMonster, invoke: int, packet: Dictionary) -> bool:
	if _burst: return true
	if not _freezing({"attack_type":str(packet.get("channel", "")), "by_spell":bool(packet.get("by_spell", false))}): return false
	var chance: float = SPELLS.number(ZERO_BUFF, "IgnoreCounterBarrierProbability@%d" % invoke, true) / 1000000.0
	if is_frozen(target): chance += float(SPELLS.SOURCE.row("InvokeOption", FROZEN_INVOKE).get("Param3", 0)) / 1000000.0
	return service.world.rng.randf() < chance

# ------------------------------------------------------------- skills it strengthens

## 데스 스나이핑's option while 앱솔루트 제로 is ON (original_procs523_gunner).
func sniping(option: Dictionary) -> Dictionary:
	if not option.has("on_zero") or not absolute_zero_on(): return option
	var result: Dictionary = option.duplicate()
	result["skill"] = option.skill.duplicate()
	result.skill["source523_effect_row"] = SPELLS.SOURCE.row("SpellClass", int(option.on_zero.spell))
	result["frost"] = true
	return result

func snipe_frost(target: TwilightMonster) -> void:
	if not is_instance_valid(target) or target.dead: return
	var row: Dictionary = {}
	for field: String in FROST_ROWS: row[field] = _bonus(FROST_ROWS[field])
	stack_frost(target, _chance(row, target))

## A shield was raised for `id`: true when it is 그레시안 실드 with 앱솔루트 제로 ON.
func raise_guard(id: String) -> bool:
	if id != service.catalog.source523.record_for_spell(SHIELD_SPELL): return false
	_guard.clear()
	if not absolute_zero_on(): return false
	service.shields[id]["guard"] = true
	_hold_guard()
	return true

func _hold_guard() -> void:
	for kind: String in GUARD_KINDS: _guard[kind] = SPELLS.number(GUARD_BUFF, GUARD_KINDS[kind], true) / 10000.0

## A loaded shield is what it was raised as, whatever the switch says now. A
## save from before the mark has none.
func restore_guard(id: String, saved: Dictionary) -> void:
	if saved.get("guard") is bool and saved.guard and id == service.catalog.source523.record_for_spell(SHIELD_SPELL):
		service.shields[id]["guard"] = true
		_hold_guard()

func show_guard() -> void: _show(GUARD, "success", service.world.player.global_position)

func guard_percent(kind: String) -> float:
	if _guard.is_empty(): return 0.0
	if not service.shields.has(service.catalog.source523.record_for_spell(SHIELD_SPELL)):
		_guard.clear()
		return 0.0
	return float(_guard.get(kind, 0.0))

func _two_dashes() -> bool: return _owned(SPELLS.ZERO) and _knows(DASH_TROOPER)

## The wait after a dash: none while a bullet is left, else until the next.
func dash_wait(skill: Dictionary, seconds: float) -> float:
	if seconds <= 0.0 or str(skill.id) != service.catalog.source523.record_for_spell(DASH) or not _two_dashes(): return seconds
	_dash_reload = seconds
	_dash_missing = minf(DASH_BULLETS, _dash_missing + 1.0)
	return maxf(0.0, _dash_missing - (DASH_BULLETS - 1)) * seconds

## A loaded character's bullets, from the wait it was saved with: both spent
## while it runs, else both loaded.
func restore_dash() -> void:
	_dash_missing = 0.0
	var record: Dictionary = service.catalog.by_id.get(service.catalog.source523.record_for_spell(DASH), {})
	if record.is_empty(): return
	var left: float = float(service.world.skill_cooldowns.get(str(record.name), 0.0))
	if left <= 0.0 or not _two_dashes(): return
	_dash_reload = service.cooldown_seconds(service.catalog.resolve(record))
	if _dash_reload > 0.0: _dash_missing = minf(DASH_BULLETS, DASH_BULLETS - 1 + left / _dash_reload)

## 래피드 샷 at a target under 피스메이커's debuff shows that form's own row.
func dress(skill: Dictionary, target: TwilightMonster) -> void:
	if _is_rapid(skill) and _knows(PEACEMAKER) and _wanted(target): skill["source523_effect_row"] = SPELLS.SOURCE.row("SpellClass", PEACEMAKER_ROWS[int(absolute_zero_on())])

## 피스메이커's debuff (reference_debuff of its proc) is on the target.
func _wanted(target: TwilightMonster) -> bool:
	if not is_instance_valid(target): return false
	var entry: Dictionary = service.status.debuffs.get(target.get_instance_id(), {})
	return service.status.same_life(entry, target) and entry.sources.has("reference:" + service.catalog.source523.record_for_spell(PEACEMAKER))

## AmmoEffectSpriteIDForSpell of the row `dress` gave, 0 for others.
func bullet_sprite(skill: Dictionary) -> int:
	return SPELLS.number(int(skill.source523_effect_row.ID), "AmmoEffectSpriteIDForSpell") if skill.has("source523_effect_row") and _is_rapid(skill) else 0

## AmmoExplosionSpriteIDByCasterBuff / ByTargetBuff (frozen, BuffClass 84021) of
## a normal gun shot: true when it is drawn in place of the bullet's own.
func shot_explosion(target: Node2D, point: Vector2) -> bool:
	if not absolute_zero_on() or not SPELLS.GUNS.has(service.world._current_weapon_type()): return false
	return _picture(FROZEN_SHOT_PICTURE if target is TwilightMonster and is_frozen(target) else SHOT_PICTURE, point)
