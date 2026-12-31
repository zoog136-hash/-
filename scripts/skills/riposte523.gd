extends RefCounted
## 리포스트 (SpellClass 55554 -> BuffClass 81001). InvokeOptions of type 53
## (Defence_SwordParrying) parry a landed normal attack: the damage is lowered
## by Param1 + formula Param2 and spell Param3 (99621) starts 응수 (81021).
## BuffStack 1 and 2 of 81021 both hold InvokeOption 17591 (type 52,
## Attack_ReinforceNormalAttack): each normal melee attack lands whatever AC and
## DG say, deals 50 more and passes counters. No row ends 응수 on an attack
## (IsEraseOnAttack 0, no BuffRemoveAttackCount): it lasts its time. A second
## parry adds a stack and IsDecreaseStackOnTimeEnd gives each stack its time.
## The numbers are the record's `riposte523` (local_design_missing12.json), so
## a hit reads no table.
## The reading the tables leave open (추정): the melee damage of formula 421 is
## the one of the stat window, without the weapon's dice.
const EVENT_PICTURES = preload("res://scripts/animation/event_pictures523.gd")
const AMMO_FLIGHT = preload("res://scripts/animation/current523_ammo_flight.gd")
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const REINFORCED = preload("res://scripts/skills/area_bundle523.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const ID := "lmref_30c020a95a8e14eb"
const JOB := "기사"
const ANSWER := "응수"

var owner_ref: WeakRef
var world: Node
var record: Dictionary = {}
var left: float = 0.0 ## seconds 응수 still runs, all stacks
var spell_hit: bool = false ## the hit on the player now is a spell (world)
var _wait: float = 0.0 ## CastDelay of 99621
var _options: Dictionary = {} ## attack type -> [InvokeOption, chance]
var _share: float = 0.0
var _flat: int = 0
var _answer: Dictionary = {}
var _dash: Dictionary = {}
var _counters: Dictionary = {} ## counter option -> answers a normal melee attack

func configure(runtime: RefCounted) -> void:
	owner_ref = weakref(runtime)
	world = runtime.world
	record = runtime.service.catalog.record_for(ID)
	var rule: Dictionary = record.get("riposte523", {})
	_options.clear()
	for kind: String in rule.get("options", {}): _options[kind] = [str(int(rule.options[kind][0])), float(rule.options[kind][1])]
	_share = float(rule.get("reduction_share", 0.0))
	_flat = int(rule.get("reduction_flat", 0))
	_answer = rule.get("answer", {})
	_dash = rule.get("dash", {})

func clear() -> void:
	left = 0.0
	_wait = 0.0

## A map change keeps 응수, death ends it (IsImmuneToDead 0).
func suspend() -> void:
	if world.hp <= 0: clear()

func tick(delta: float) -> void:
	if _wait > 0.0: _wait = maxf(0.0, _wait - delta)
	if left <= 0.0: return
	left = 0.0 if world.hp <= 0 or world.job_class != JOB else maxf(0.0, left - delta)
	if left <= 0.0: _publish()

func _ready_to_parry() -> bool:
	return not _options.is_empty() and world.job_class == JOB and owner_ref.get_ref().service.catalog.enabled(record)

## The damage left of a landed hit; called once per hit, after evasion and the
## percent reductions like the equipment's flat reduction option. Every
## BySpellAttack row is 0 %, so a spell is never parried.
func incoming(attacker: Node2D, kind: String, amount: int) -> int:
	if spell_hit or world.job_class != JOB or not is_instance_valid(attacker) or attacker.get("dead") == true or not _ready_to_parry(): return amount
	# base508_boss_combat names a spell hit by its SpellClassID alone.
	if int(attacker.get_meta("source_stun_spell_id", 0)) > 0: return amount
	var option: Array = _options.get("dark" if attacker.get("attack_element") == "dark" else kind, [])
	if option.is_empty() or not _roll(option[0], option[1]): return amount
	_start_answer()
	_show(int(option[0]), world.player.global_position, attacker)
	var result: int = maxi(0, amount - _flat - int(_share * _melee_damage()))
	world.hud.append_log("리포스트 · 공격을 튕겨냄" + (" · 받는 피해 -%d" % (amount - result) if amount > 0 else ""))
	return result

## The stat window's number as last published: every change of gear, buff or
## debuff publishes it, and working it out costs ten times the parry.
func _melee_damage() -> int:
	var sheet: Variant = world.hud.get("character_state") if world.hud != null else null
	return int(sheet.melee_damage) if sheet is Dictionary and sheet.has("melee_damage") else world._melee_damage_stat()

## InvokeOption 17521 (type 50, Defence_SpellMove): an enemy's dash. The row
## lowers no damage; 99641 casts 99091 (rigid, 99211 knocks one cell back) on
## the enemy and 99621 on the player.
func dashed(attacker: Node2D) -> void:
	if not is_instance_valid(attacker) or attacker.get("dead") == true or not _ready_to_parry() or not _roll(str(int(_dash.option)), float(_dash.chance)): return
	_start_answer()
	var service: RefCounted = owner_ref.get_ref().service
	service.elf523.show(int(_dash.spell), "effect", attacker.global_position)
	if attacker.has_method("apply_stun"): attacker.apply_stun(float(_dash.rigid))
	# As gunner_runtime523: never a boss nor a body that cannot leave its place.
	if attacker.has_method("shows_boss_marker") and attacker.shows_boss_marker() or attacker.get("is_boss") == true or attacker.has_method("walkless_body") and attacker.walkless_body(): return
	# 99211 has no SpellMoveEffectSet: placed at once, as the gunner's 105531.
	service.spell_move.begin({"ok":true, "kind":"target_knockback", "spell_id":int(_dash.knockback.spell), "cast_range_cells":int(_dash.knockback.range), "move_cells":int(_dash.knockback.cells)}, attacker)

func _roll(option: String, own: float) -> bool:
	var chance: float = own + REINFORCED.reinforced(world, option)
	if chance <= 0.0 or world.rng.randf() >= chance: return false
	var runtime: RefCounted = owner_ref.get_ref()
	runtime.proc_events[ID] = int(runtime.proc_events.get(ID, 0)) + 1
	return true

func _start_answer() -> void:
	if _wait > 0.0: return
	_wait = float(_answer.reuse)
	left = minf(ceilf(left / float(_answer.seconds)) + 1.0, float(_answer.stacks)) * float(_answer.seconds)
	_publish()

## 17591 Param4 and Param5: neither AC nor DG evades this attack.
func sure(kind: String) -> bool: return left > 0.0 and kind == "melee"

## 17591 Param1, before the hit's other damage options and scales.
func strengthen(target: Node2D, kind: String) -> int:
	if left <= 0.0 or kind != "melee": return 0
	var events: Dictionary = owner_ref.get_ref().service.event_counts
	events["answer:" + ID] = int(events.get("answer:" + ID, 0)) + 1
	_show(int(_answer.option), target.global_position, target)
	return int(_answer.damage)

## 17591 Param3: no counter of a normal melee attack answers it.
func passes(counter_option: int) -> bool:
	if left <= 0.0: return false
	if not _counters.has(counter_option):
		var row: Dictionary = ROWS.row("InvokeOption", counter_option)
		_counters[counter_option] = int(row.get("AttackTypeID", 0)) == 1 and row.get("BySpellAttack") == false
	return _counters[counter_option]

func _show(option: int, point: Vector2, foe: Node2D) -> void:
	if not OPTION_PREFS.invoke_effects(): return
	var way: Vector2 = foe.global_position - world.player.global_position
	EVENT_PICTURES.invoke_target(world, option, point, AMMO_FLIGHT._facing(way) if way != Vector2.ZERO else world.player.motion.facing8)

## The running 응수 for the buff row (world._combined_active_buffs).
func shown() -> Dictionary:
	return {"display_name":ANSWER, "desc":"근거리 공격 반드시 적중\n근거리 일반 공격 대미지 +%d" % int(_answer.damage), "remaining":left,
		"skill_id":ID, "source_snapshot":"patch523", "source_buff_class":ROWS.row("BuffClass", int(_answer.buff))}

func _publish() -> void:
	if world.hud != null and world.hud.has_method("publish_speed_buff_state"): world.hud.publish_speed_buff_state(world._combined_active_buffs(), {})
