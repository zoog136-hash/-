extends RefCounted
class_name TwilightSkillStatusService

const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")

var rules: Dictionary = {}
var debuffs: Dictionary = {}
## Seconds the last applied status or debuff was given.
var last_duration: float = 0.0
## Called with (target, source) for each on_kill source of a target that died.
var on_target_died: Callable = Callable()

func _init() -> void:
	rules = preload("res://scripts/skills/skill_catalog.gd").read_json("status_rules.json")

func clear() -> void:
	var held: Array = debuffs.values()
	debuffs.clear()
	for entry: Dictionary in held: _sync_target(entry, {})

static func same_life(entry: Dictionary, target: Node) -> bool:
	return is_instance_valid(target) and int(entry.get("life_id", -1)) == int(target.get("life_id"))

func tick(delta: float) -> void:
	for key: int in debuffs.keys():
		var entry: Dictionary = debuffs[key]
		var target: Node = entry.target.get_ref()
		if not same_life(entry, target) or target.dead:
			debuffs.erase(key)
			if same_life(entry, target) and on_target_died.is_valid():
				for effect: Dictionary in entry.sources.values():
					if effect.has("on_kill"): on_target_died.call(target, effect)
			continue
		for effect: Dictionary in entry.sources.values():
			effect.remaining -= delta
		refresh_entry(key)

func refresh_entry(key: int) -> void:
	var entry: Dictionary = debuffs[key]
	var sources: Dictionary = entry.sources
	var values: Dictionary
	var remaining := 0.0
	for source: String in sources.keys():
		var effect: Dictionary = sources[source]
		if float(effect.remaining) <= 0:
			sources.erase(source)
			continue
		remaining = maxf(remaining, float(effect.remaining))
	values = _live_values(sources)
	_sync_target(entry, values)
	if sources.is_empty():
		debuffs.erase(key)
	else:
		entry.remaining = remaining
		entry.values = values

## CUSTOM_BALANCE: a self-made debuff keeps the latest live value of a field,
## without adding sources together or erasing unrelated fields. The rows of
## different original debuffs (buff_id: skills, 스태틱 필드, equipment) that are on
## the target together add up instead (their BuffGroup already decided which
## may coexist); a slow and a healing decrease keep the strongest one.
const STRONGEST_VALUES: Array[String] = ["source_move_decrease_pct", "source_hp_heal_decrease_raw", "source_potion_heal_decrease_raw", "source_cannot_see"]
static func _live_values(sources: Dictionary) -> Dictionary:
	var values: Dictionary = {}
	var added: Dictionary = {}
	for effect: Dictionary in sources.values():
		if not effect.has("buff_id"):
			values.merge(effect.values, true)
			continue
		for key: String in effect.values:
			var value: Variant = effect.values[key]
			if added.has(key): value = maxf(float(value), float(added[key])) if key in STRONGEST_VALUES else float(value) + float(added[key])
			added[key] = value
			values[key] = value
	return values

## The movement and sight rows act on the actor itself, only when they change.
static func _sync_target(entry: Dictionary, values: Dictionary) -> void:
	if not entry.get("target") is WeakRef: return
	var target: Node = entry.target.get_ref()
	if not same_life(entry, target) or not target.has_method("set_source_debuff_state"): return
	target.set_source_debuff_state(float(values.get("source_move_decrease_pct", 0)), float(values.get("source_cannot_see", 0)) > 0)

static func buff_identity(buff_id: int) -> Dictionary: return preload("res://scripts/skills/player_skills523.gd").buff_identity(buff_id)

## Whether an original debuff may be put on the target: another BuffClass of
## its non-overlapping BuffGroup with a higher priority keeps it out.
func source_debuff_allowed(target: Node, debuff: Dictionary) -> bool:
	var entry: Dictionary = debuffs.get(target.get_instance_id(), {})
	if bool(debuff.get("overlap", false)) or not same_life(entry, target): return true
	for held: Dictionary in entry.sources.values():
		if int(held.get("group", -1)) == int(debuff.group) and int(held.get("priority", 0)) > int(debuff.priority): return false
	return true

## Whether `debuff` takes the place of `held`: another BuffClass of its
## non-overlapping BuffGroup.
static func _replaces(debuff: Dictionary, held: Dictionary) -> bool:
	return not bool(debuff.get("overlap", false)) and int(held.get("group", -1)) == int(debuff.group) and int(held.get("buff_id", -1)) != int(debuff.buff_id)

## The host slow that a replaced debuff carries ends with it (슬로우 60842 and
## 쉐도우 블라인드 41621 are both BuffGroup 511).
func end_replaced_slow(target: Node, debuff: Dictionary) -> void:
	var entry: Dictionary = debuffs.get(target.get_instance_id(), {})
	if debuff.is_empty() or not same_life(entry, target): return
	var slows: Array = entry.sources.values().filter(func(held: Dictionary) -> bool: return str(held.get("control", "")) == "slow")
	if not slows.is_empty() and slows.all(func(held: Dictionary) -> bool: return _replaces(debuff, held)): target.end_slow()

## One original BuffClass on the target (`debuff`: buff_id, group, priority,
## overlap and the removal rows). The same BuffClass is refreshed and another
## one of its non-overlapping group is replaced; every other debuff stays.
func set_source_debuff(target: Node, source: String, duration: float, values: Dictionary, debuff: Dictionary) -> bool:
	if not is_instance_valid(target) or target.dead or duration <= 0 or not source_debuff_allowed(target, debuff): return false
	var id: int = target.get_instance_id()
	var entry: Dictionary = debuffs.get(id, {})
	if not same_life(entry, target): entry = {"target":weakref(target),"life_id":target.life_id,"sources":{}}
	if str(debuff.get("control", "")) != "slow": end_replaced_slow(target, debuff)
	var remaining: float = duration
	for key: String in entry.sources.keys():
		var held: Dictionary = entry.sources[key]
		var same: bool = key == source or int(held.get("buff_id", -1)) == int(debuff.buff_id)
		if same: remaining = maxf(remaining, float(held.remaining))
		elif not _replaces(debuff, held): continue
		entry.sources.erase(key)
	var added: Dictionary = debuff.duplicate()
	added.merge({"remaining":remaining, "values":values.duplicate(true)}, true)
	entry.sources[source] = added
	debuffs[id] = entry
	refresh_entry(id)
	last_duration = duration
	return true

func has_source_debuff(target: Node, buff_id: int) -> bool:
	var entry: Dictionary = debuffs.get(target.get_instance_id(), {})
	return same_life(entry, target) and entry.sources.values().any(func(held: Dictionary) -> bool: return int(held.get("buff_id", -1)) == buff_id)

## Original IncreaseDebuffDuration: each listed BuffClass still on the target
## lasts `seconds` longer, with the control it carries. On a boss a control or a
## resisted debuff lasts boss_duration_factor of that, as when it was put on.
const CONTROL_TIMERS: Dictionary = {"stun":"stun_remaining", "sleep":"sleep_remaining", "hold":"hold_remaining", "fear":"fear_remaining", "silence":"silence_remaining", "poison":"poison_remaining", "bleed":"bleed_remaining", "slow":"slow_remaining"}
func extend_source_debuffs(target: Node, seconds: float, buff_ids: Array) -> int:
	var id: int = target.get_instance_id()
	var entry: Dictionary = debuffs.get(id, {})
	if not same_life(entry, target): return 0
	var extended: Dictionary = {}
	var count: int = 0
	for held: Dictionary in entry.sources.values():
		if not buff_ids.has(int(held.get("buff_id", -1))) or float(held.remaining) <= 0: continue
		var timer: String = str(CONTROL_TIMERS.get(str(held.get("control", "")), ""))
		var longer: float = seconds * (float(rules.get("boss_duration_factor", .35)) if (not timer.is_empty() or held.has("resisted")) and target.get("is_boss") == true else 1.0)
		held.remaining = float(held.remaining) + longer
		count += 1
		if timer.is_empty() or extended.has(timer) or float(target.get(timer)) <= 0: continue
		extended[timer] = true
		target.set(timer, float(target.get(timer)) + longer)
	if count > 0: refresh_entry(id)
	return count

## IsEraseOnAttacked: a landed hit ends the debuff (수면).
func wake(target: Node) -> void:
	var id: int = target.get_instance_id()
	var entry: Dictionary = debuffs.get(id, {})
	if not same_life(entry, target): return
	var removed: bool = false
	for key: String in entry.sources.keys():
		if not bool(entry.sources[key].get("wake", false)): continue
		entry.sources.erase(key)
		removed = true
	if removed: refresh_entry(id)

func set_modifiers(target: Node, source: String, duration: float, values: Dictionary) -> void:
	if not is_instance_valid(target) or target.dead: return
	var key := target.get_instance_id()
	var entry: Dictionary = debuffs.get(key, {})
	if not same_life(entry, target):
		entry = {"target":weakref(target),"life_id":target.life_id,"sources":{}}
	var sources: Dictionary = entry.sources
	var remaining := maxf(duration, float(sources.get(source, {}).get("remaining", 0)))
	# Reinsert the refreshed source last so collisions retain latest-value
	# precedence. Refresh only this source's timer, never another skill's timer.
	sources.erase(source)
	if duration > 0 and not values.is_empty():
		sources[source] = {"remaining":remaining,"values":values.duplicate(true)}
	debuffs[key] = entry
	refresh_entry(key)

func set_reference_modifiers(target: Node, source: String, duration: float, values: Dictionary, limit: int, one_magic: bool) -> void:
	var id := target.get_instance_id()
	var entry: Dictionary = debuffs.get(id, {})
	var previous: Dictionary = entry.get("sources", {}).get(source, {}) if same_life(entry, target) else {}
	var count: int = mini(maxi(1, limit), int(previous.get("stacks", 0)) + 1)
	var scaled: Dictionary = values.duplicate(false)
	for key: String in scaled:
		# A list holds the value of each stack (BuffStackBonus rows).
		if scaled[key] is Array: scaled[key] = scaled[key][mini(count, scaled[key].size()) - 1]
		elif count > 1: scaled[key] *= count
	set_modifiers(target, source, duration, scaled)
	if debuffs.get(id, {}).get("sources", {}).has(source):
		debuffs[id].sources[source]["stacks"] = count
		debuffs[id].sources[source]["one_magic"] = one_magic

func extend_reference_modifiers(target: Node, seconds: float) -> void:
	var id := target.get_instance_id()
	var entry: Dictionary = debuffs.get(id, {})
	if not same_life(entry, target): return
	var changed := false
	for key: String in entry.sources:
		if not key.begins_with("reference:"): continue
		entry.sources[key].remaining = minf(30, float(entry.sources[key].remaining) + seconds)
		changed = true
	if changed: refresh_entry(id)

func consume_magic_exposure(target: Node) -> void:
	var id := target.get_instance_id()
	var entry: Dictionary = debuffs.get(id, {})
	if not same_life(entry, target): return
	var removed := false
	for key: String in entry.sources.keys():
		if not entry.sources[key].get("one_magic", false): continue
		entry.sources.erase(key)
		removed = true
	if removed: refresh_entry(id)

func set_native_equipment_modifiers(target: Node,profile: Dictionary,duration: float,values: Dictionary,context: Dictionary) -> bool:
	if not is_instance_valid(target) or target.dead:return false
	var raw: Dictionary=profile.buff.source_buff
	# One BuffClass like any other original debuff: its BuffGroup and priority
	# hold against the skills' debuffs, and its rows add to theirs.
	return set_source_debuff(target,"equipment523-buff-group|"+str(int(raw.BuffGroupID)),duration,values,{"buff_id":int(raw.ID),"group":int(raw.BuffGroupID),"priority":int(raw.BuffGroupPriority),
		"overlap":SOURCE_ROWS.row("BuffGroup",int(raw.BuffGroupID)).get("IsAllowOverlap")==true,"native_spell_id":int(profile.source_spell.ID),"equipment_source":context.duplicate(true)})

func remove_modifiers(target: Node, source: String) -> void:
	if not is_instance_valid(target): return
	var key := target.get_instance_id()
	var entry: Dictionary = debuffs.get(key, {})
	if not same_life(entry, target):
		debuffs.erase(key)
		return
	entry.sources.erase(source)
	refresh_entry(key)

func modifier(target: Node, key: String) -> float:
	if not is_instance_valid(target): return 0.0
	var id := target.get_instance_id()
	var entry: Dictionary = debuffs.get(id, {})
	if entry.is_empty(): return 0.0
	# A dead target keeps its entry until tick: its death may start an on_kill row.
	if same_life(entry, target) and target.dead: return 0.0
	if not same_life(entry, target) or float(entry.get("remaining", 0)) <= 0:
		debuffs.erase(id)
		return 0.0
	return float(entry.get("values", {}).get(key, 0))

## What the debuffs take from or give to the target's MR: the flat rows, then
## MagicResistDecreasePercent of its own MR, at least MagicResistDecreaseMinimum
## (다크 언데드 54232), as skill_service._ac_decrease does with AC.
func magic_resist_change(target: TwilightMonster) -> float:
	var change: float = modifier(target, "mr")
	var percent: float = modifier(target, "source_mr_decrease_pct")
	return change - maxf(floorf(float(target.magic_resistance) * percent / 100.0), modifier(target, "source_mr_decrease_min")) if percent > 0.0 else change

func damage_after_reduction(amount: int, target: Node, pierce_fraction: float = 0.0, flat_ignore: int = 0) -> int:
	return maxi(1,int(round(float(amount)-effective_reduction(target,pierce_fraction,flat_ignore))))

## The target's status reduction after a pierce fraction and a flat
## damage-reduction ignore (never below 0; a negative reduction stays).
func effective_reduction(target: Node, pierce_fraction: float = 0.0, flat_ignore: int = 0) -> float:
	# CUSTOM_BALANCE: the stored -3 reduction is a flat +3 received-damage
	# modifier after scaling, not an asserted original NPC defense formula.
	var reduction := int(modifier(target,"reduction"))
	if reduction <= 0: return float(reduction)
	return maxf(0.0, cut_reduction(target, float(reduction))*(1.0-clampf(pierce_fraction,0,1)) - float(maxi(0,flat_ignore)))

## A reduction of `target` under DamageReductionDecreasePercent (아머 피어싱, 썬더 스턴):
## that share less, before anything ignores the rest.
func cut_reduction(target: Node, reduction: float) -> float:
	return reduction * (1.0 - clampf(modifier(target, "source_reduction_decrease_pct"), 0.0, 100.0) / 100.0) if reduction > 0.0 else reduction

func effective_resistance(target: TwilightMonster, kind: String) -> float:
	if not is_instance_valid(target) or target.dead: return 100.0
	var resistance: float = 0.0
	if kind in ["stun","hold","fear","silence","poison","bleed","dark","ice"]:
		resistance = float(target.get(kind + "_resistance"))
	# Preserve existing host mappings. The source stun debuff uses axis 6;
	# a host control name does not establish a new source resistance mapping.
	resistance+=modifier(target,"source_"+kind+"_resistance")
	resistance += modifier(target,"status_resistance_"+str(6 if kind=="stun" else 8 if kind=="fear" else -1))
	# Each existing chance formula keeps its own clamping policy.
	return resistance

## SpecialResistanceType of the spell ("resistance"), when the host control that
## stands for it is another one: what is resisted and which hit bonuses count.
static func resisted_kind(skill: Dictionary) -> String:
	return str(skill.get("resistance", skill.get("status", "")))

## The timer an applied status runs on: a sleep (IsEraseOnAttacked) is a stun a
## hit ends, on its own clock.
static func landed_kind(skill: Dictionary) -> String:
	var kind: String = str(skill.get("status", ""))
	return "sleep" if kind == "stun" and bool(skill.get("source_debuff", {}).get("wake", false)) else kind

## The resistance the skill's roll meets, less the spell's own
## IgnoreSpecialResistance (Value 10000 = 1, the scale of SpecialResistance),
## never below 0.
func roll_resistance(skill: Dictionary, target: TwilightMonster) -> float:
	var resistance: float = effective_resistance(target, resisted_kind(skill))
	var ignored: float = float(skill.get("resist_ignore", 0))
	return maxf(0.0, resistance - ignored) if ignored > 0.0 and resistance > 0.0 else resistance

func can_affect(skill: Dictionary, target: TwilightMonster) -> bool:
	if not is_instance_valid(target) or target.dead: return false
	var kind := str(skill.get("status", resisted_kind(skill)))
	if kind not in ["stun", "hold", "fear", "silence", "slow", "poison", "bleed", "dark", "ice"] or target.status_immunities.has(kind) or target.status_immunities.has(resisted_kind(skill)): return false
	if kind != "slow" and roll_resistance(skill,target) >= 100: return false
	return float(skill.get("status_chance", .6)) > 0

## What the levels add to a success roll whose original row is by level
## ("status_level_step", player_skills523._level_rows): the step for each level
## of the caster above the target, less below it. status_caster_level holds the
## PvP levels (선각자의 지침서), against AI users only. The original gives level 1
## to flags, statues and stones that have no level of their own: no step there.
static func level_bonus(skill: Dictionary, target: TwilightMonster, world: Node) -> float:
	var step: float = float(skill.get("status_level_step", 0))
	if step == 0.0 or target.monster_level <= 1: return 0.0
	return step * float(world.PATCH523_EQUIPMENT_COMBAT.status_caster_level(world, int(world.level), target) - target.monster_level)

## A success chance that meets no status resistance (아머 브레이크 6223, 캔슬레이션
## 7): `base` with the level step, within the row's own Min and Max.
static func row_chance(skill: Dictionary, base: float, target: TwilightMonster, world: Node) -> float:
	if not skill.has("status_level_step"): return clampf(base, 0.0, 1.0)
	return clampf(float(skill.get("status_chance_base", base)) + level_bonus(skill, target, world), float(skill.status_chance_bounds[0]), float(skill.status_chance_bounds[1]))

func chance(skill: Dictionary, target: TwilightMonster, world: Node) -> float:
	var kind: String=resisted_kind(skill)
	var resistance: float=roll_resistance(skill,target)
	var accuracy_bonus: float=0.0
	var halphas: Variant=world.get("halphas_star")
	if halphas!=null:accuracy_bonus=float(halphas.status_hit_bonus(kind))/100.0
	# Keep this service's existing resistance and boss formula. Only earned,
	# equipped Halphas adds percentage points to the existing base chance.
	var base: float=float(skill.get("status_chance",.6))
	# Base and levels first, within 0 and the original Max; the resistance then
	# takes its share of that (TWILIGHT 해석, unofficial Lineage 1 rule). A base row
	# above the Max (패링 87298: 100 % and 80 %) meets the levels whole.
	if skill.has("status_level_step"):base=clampf(float(skill.get("status_chance_base",base))+level_bonus(skill,target,world),0.0,maxf(float(skill.status_chance_bounds[1]),base))
	if kind == "stun" and (skill.get("reference_approx523", false) or skill.get("reference_upgrade523", false)):
		base += clampf(world.original_skills.stat("stunHit") / 100.0, 0.0, .20)
	if accuracy_bonus>0.0:base=maxf(base,minf(1.0,base+accuracy_bonus))
	var result: float=base*(1.0-clampf(resistance/100.0,0,1))
	# Additive hit bonuses are capped at 100%, but they never lower a chance
	# that was already above 100% (Halphas contract) and no-bonus calls keep
	# the existing value untouched.
	var unbonused: float=result
	var growth: Variant=world.get("growth")
	var guardian: Variant=growth.get("guardian_combat") if growth!=null else null
	if guardian!=null:result+=float(guardian.status_hit(kind))/100.0
	# Original HitSpecialResistance (Stun) of the learned skills. The STR, item
	# and guardian parts of world._stun_accuracy_stat are not part of this roll.
	if kind=="stun":result+=world.original_skills.stat("stunAccuracy")/100.0
	if kind=="bleed":result+=world.card_collections.spell_hit_bonus(skill)/100.0
	else:result+=world.card_collections.active_card_spell_hit_bonus(skill)/100.0
	# 상태 이상 적중 증폭 (글루딘의 환희, the level-96 collection) of these statuses.
	var tokens: Variant=world.get("growth96")
	if tokens!=null and kind in tokens.SCALED_STATUSES:result*=tokens.status_scale()
	if result!=unbonused:result=clampf(result,0,maxf(1.0,unbonused))
	# Original SpellHitProbabilityMin / Max bound the final chance (TWILIGHT:
	# after resistance and hit bonuses, before the boss factor).
	if skill.has("status_chance_bounds"):result=clampf(result,float(skill.status_chance_bounds[0]),maxf(float(skill.status_chance_bounds[1]),float(skill.get("status_chance",0))))
	if target.is_boss:result*=float(rules.get("boss_chance_factor",.35))
	return result

func apply(skill: Dictionary, target: TwilightMonster, world: Node) -> bool:
	if not can_affect(skill, target): return false
	var kind := str(skill.get("status", ""))
	if kind in ["dark","ice"] and not world.halphas_star.combat.enabled():return false
	var source_debuff: Dictionary = skill.get("source_debuff", {})
	if not source_debuff.is_empty() and not source_debuff_allowed(target, source_debuff): return false
	if world.rng.randf() >= chance(skill,target,world): return false
	var duration := float(skill.get("duration", 3))
	var bounds: Array = skill.get("duration_bounds", [])
	if bounds.size() == 2: duration = world.rng.randf_range(float(bounds[0]), float(bounds[1]))
	if target.is_boss: duration *= float(rules.get("boss_duration_factor", .35))
	match kind:
		"dark", "ice":
			if not world.halphas_star.combat.apply_status(target,kind,duration):return false
		"stun":
			if landed_kind(skill) == "sleep": target.apply_sleep(duration)
			else: target.apply_stun(duration)
		"hold": target.apply_hold(duration)
		"fear": target.apply_fear(duration, world.player.global_position)
		"silence": target.apply_silence(duration)
		"slow":
			end_replaced_slow(target, source_debuff)
			target.apply_slow(duration, float(skill.get("slow", .6)))
		"poison": target.apply_poison(duration, int(skill.get("tick_damage", 8)), float(skill.get("tick_interval", 1)))
		"bleed": target.apply_bleed(duration, int(skill.get("tick_damage", 8)), float(skill.get("tick_interval", 1)))
		"":
			# An original debuff without a control (쉐도우 블라인드): its rows alone.
			if source_debuff.is_empty(): return false
			source_debuff = source_debuff.duplicate()
			source_debuff["resisted"] = true
			return set_source_debuff(target, str(skill.id), duration, skill.get("debuff", {}), source_debuff)
		_: return false
	last_duration = duration
	var source: String = "status:" + str(skill.get("id", kind))
	if source_debuff.is_empty(): set_modifiers(target, source, duration, skill.get("debuff", {}))
	else:
		source_debuff = source_debuff.duplicate()
		source_debuff["control"] = landed_kind(skill)
		set_source_debuff(target, source, duration, skill.get("debuff", {}), source_debuff)
	var owner: Variant = world.get("original_skills")
	if owner is TwilightOriginalSkillService: owner.status_pictures.on_target(skill, target, landed_kind(skill))
	return true

## A cleanse ends the player's own timers and the debuffs of monster spells
## (patch523_npc_combat.gd player_buffs, each kept with its kind).
const CLEANSE_TIMERS := ["stun", "hold", "fear", "silence", "poison", "bleed"]

static func _monster_debuffs(player: TwilightPlayer) -> RefCounted:
	var host: Node = player.get_parent()
	return host.get("patch523_npc_spells") if host != null else null

static func needs_cleanse(player: TwilightPlayer, kinds: Array) -> bool:
	for kind: String in kinds:
		if kind in CLEANSE_TIMERS and float(player.get(kind + "_remaining")) > 0.0: return true
	var debuffs: RefCounted = _monster_debuffs(player)
	return debuffs != null and debuffs.has_kind(kinds)

static func cleanse(player: TwilightPlayer, kinds: Array) -> void:
	for kind: String in kinds:
		# A later, weaker poison or bleed must not inherit the old tick damage.
		if kind == "poison": player.clear_poison()
		elif kind == "bleed": player.clear_bleed()
		elif kind in CLEANSE_TIMERS: player.set(kind + "_remaining", 0.0)
	var debuffs: RefCounted = _monster_debuffs(player)
	if debuffs != null: debuffs.cleanse(kinds)
