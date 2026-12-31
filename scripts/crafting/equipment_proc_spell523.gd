extends RefCounted
## Attack_Spell (InvokeOption type 1) effects of worn equipment, drawn mythic
## slots and domination stone sets that neither the baked equipment executor
## (current523_equipment_spell_profiles) nor the weapon damage owner
## (enchant_attack_spell523.spell) runs. compile() turns one original SpellClass
## with its SpellBonus / BuffClass / BuffBonus / BuffStackBonus rows into a plan;
## run() applies it. A spell with any row that has no receiver here is refused
## as a whole. Read at runtime: the baked models are unchanged.
##
## Shapes: fixed magic damage (area, limit, HP drain), control (stun, hold,
## petrification, silence, blindness), poison, slow, stat debuffs, stacking
## debuffs (그랑카인의 분노), turn undead, self buffs, NextSpell children.
##
## Readings the tables do not settle (추정), all existing TWILIGHT rules:
##  - the hit chance row, then the status service's resistance, immunity and
##    boss factors (chance and duration), never below SpellHitProbabilityMin;
##  - petrification is the host stun (as in equipment523/invoke_debuff), and a
##    full stop on the hold axis (심판의 번개) is a stun resisted as hold;
##  - poison ticks once a second with the average die (player_skills523);
##  - drain = actual HP lost x rate, rounded down (아이스 이럽션);
##  - rows bound to a character class act on player combatants (AI users) only,
##    and SpecialResistanceType 84 "ImmuneNPC" never lands on a monster;
##  - an area takes the struck target first, then the nearest ones; an AI user
##    is hit only as the struck target.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PROFILES = preload("res://scripts/crafting/current523_equipment_spell_profiles.gd")
const SPELLS = preload("res://scripts/crafting/patch523_equipment_spells.gd")
const AURA = preload("res://scripts/crafting/enchant_aura523.gd")
const RECEIVERS = preload("res://scripts/loot/equipment_buff523.gd")
const MILLION := 1000000.0
const COST_RULES := ["HPCost","MPCost","VPCost","SpellMaterialTypeID","SpellMaterialItemAmount","SpellCompositionNode","CopySpellClassID","IsChargeSpell","CastingWeaponType","BackwardPathCount","MinCastRange"]
const SELF_KINDS := [1, 2]
const TARGET_KINDS := [7, 10, 11, 52, 422, 591, 613]
const SPELL_VALUES := ["SpellDamageBase","SpellDamageDiceNumber","SpellDamageDiceSpotCount","SpellDrainHP","FixedMagicDamage","IgnoreMagicResistance",
	"BuffClassID","SpellDebuffMinDuration","SpellDebuffMaxDuration","SpellBuffDuration","SuccessedBuffClassID","SpecialResistanceTypeID","NextSpellClassID","BloodEyeRemainHP",
	"SpellHitProbabilityBase","SpellHitProbabilityMin","SpellHitProbabilityMax","SpellHitProbabilityMultiplier","SpellHitProbabilityByLevel",
	"SideEffectBuffClassID","SideEffectProbability","SideEffectBuffMinDuration","SideEffectBuffMaxDuration",
	"TargetLimitCountOrder","IgnoreEraseBuffOnCast","IgnoreReport","IgnoreCannotSpellBuffed","SideEffectSpriteID"]
## Rows without a monster or host receiver; they never refuse a buff.
const SILENT_ROWS := ["StatusEffectID","CannotChat","CannotUseItem","CannotCastSkill","CannotTeleport","CannotLoot","CannotHealed","Stunned","PoisonDamageMotion","ImmuneSpecialResistance","DecreaseCasterSpellProb","IgnoreGuaranteeMinimumHPValue"]
## 슈퍼 아머 (GuaranteeMinimumHPPercent 100, 실렌의 갑옷): while it lasts a hit
## leaves the HP the player had when it fired (user decision 2026-12-31; the row
## does not say of which HP). Its rows without a receiver: no hit motion delay,
## what ends the 신성검사's own buff, the no-looting chain (looting stays open),
## 11 Defence_DebuffTimeDecreasePercent options, and PvP reduction ignore (AI
## users have none to ignore).
const HOLD_HP := "GuaranteeMinimumHPPercent"
const HOLD_ROWS := ["IgnoreDamageMotionDelay","RemoveBuffAfterActionByTimeout","RemoveBuffAfterActionByAttackedLimitations","InvokeOption","ChainBuffClassID","ChainBuffDuration","IgnorePVPDamageReductionPercent"]
const AXIS := {2:"petrification",5:"dark",6:"stun",7:"hold",8:"fear",22:"poison",41:"silence",84:"player_only"}
## SpecialResistanceType -> the names a monster's spell uses for the player
## (npc_attack_rows523.RESISTANCE_KINDS) where they differ from AXIS.
const PLAYER_KINDS := {1:"ice",2:"lapidification"}
## BuffGroup -> the player's own control timers of that group.
const CONTROL_GROUPS := {4:"stun",17:"hold",1862:"fear",22:"silence"}
static var _plans: Dictionary = {}

static func _whole(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))

static func _zero(value: Variant) -> bool:
	return value == null or (value is bool and not value) or (_whole(value) and int(value) == 0)

## The name without its leading [..] tags ("" when it holds only tags).
static func label(name: String) -> String:
	return name.substr(name.rfind("]") + 1).strip_edges()

## The plan of one SpellClass ID, {} when a row has no receiver.
static func plan(id: int) -> Dictionary:
	var key: String = "%s|%d" % [SOURCE.verified_key(), id]
	if not _plans.has(key):
		if _plans.size() >= 512: _plans.clear()
		_plans[key] = _compile(id, 0)
	return _plans[key]

static func _compile(id: int, depth: int) -> Dictionary:
	var raw: Dictionary = SOURCE.row("SpellClass", id) if id > 0 else {}
	if raw.is_empty() or depth > 2 or raw.get("TestSpell") != false or not SOURCE.declared_exclusion("SpellClass", raw).is_empty(): return {}
	if str(raw.get("Name", "")).contains("[안씀]") or str(raw.get("Name", "")).contains("[테스트]"): return {}
	for name: String in COST_RULES:
		if not _zero(raw.get(name, 0)): return {}
	var aim: int = int(raw.get("TargettingTypeID", -1))
	var kind: int = int(raw.get("TargetKindID", -1))
	if aim not in [1, 2] or not (kind in SELF_KINDS or kind in TARGET_KINDS): return {}
	var values: Dictionary = {}
	for row: Dictionary in PROFILES._effects("SpellBonus", "SpellClassID", id):
		var name: String = str(row.type.get("Name", ""))
		if name not in SPELL_VALUES or values.has(name) or not _zero(row.link.get("MinSpellLevel", 0)) or not _whole(row.bonus.get("Value")) or not _zero(row.bonus.get("BonusApplicationTypeID", 0)): return {}
		values[name] = int(row.bonus.Value)
	var out: Dictionary = {"id":id, "raw":raw, "name":label(str(raw.get("Name", ""))), "range":int(raw.get("CastRange", 0)), "cast_delay":int(raw.get("CastDelay", 0)),
		"radius":int(raw.get("TargetAreaRadius", 0)), "limit":int(raw.get("TargetLimitCount", 0)), "around_self":aim == 1, "include_target":raw.get("IncludeTargettingTarget") == true,
		"players_only":kind in [52, 613], "monsters_only":kind == 422, "undead":kind == 7, "axis":str(AXIS.get(int(values.get("SpecialResistanceTypeID", 0)), "")), "self_buff":{}, "buff":{}, "damage":{}, "next":{}}
	if values.has("SpecialResistanceTypeID") and out.axis == "": return {}
	var base: int = int(values.get("SpellDamageBase", 0)); var dice: int = int(values.get("SpellDamageDiceNumber", 0)); var sides: int = int(values.get("SpellDamageDiceSpotCount", 0))
	if base > 0 or dice > 0:
		if base < 0 or dice > 1000 or (dice > 0 and sides < 1) or (int(values.get("FixedMagicDamage", 0)) != 1 and not out.undead): return {}
		out.damage = {"base":base, "dice":dice, "sides":sides, "drain":int(values.get("SpellDrainHP", 0))}
	elif values.has("SpellDrainHP"): return {}
	if values.has("BloodEyeRemainHP"): out["remain_percent"] = int(values.BloodEyeRemainHP)
	if values.has("BuffClassID"):
		var buff: Dictionary = _buff(int(values.BuffClassID), kind not in SELF_KINDS)
		if buff.is_empty(): return {}
		if kind in SELF_KINDS:
			if aim != 1 or int(values.get("SpellBuffDuration", 0)) <= 0: return {}
			buff["seconds"] = float(values.SpellBuffDuration)
			if not buff.own.is_empty(): out.self_buff = buff
			elif not values.has("NextSpellClassID"): return {}
		else:
			buff["low"] = float(values.get("SpellDebuffMinDuration", 0)); buff["high"] = float(values.get("SpellDebuffMaxDuration", 0))
			if buff.low <= 0.0 or buff.high < buff.low or buff.high > 3600.0 or not _harmful(buff): return {}
			out.buff = buff
			out["chance"] = {"base":int(values.get("SpellHitProbabilityBase", 1000000)), "low":int(values.get("SpellHitProbabilityMin", 0)), "high":int(values.get("SpellHitProbabilityMax", 1000000)),
				"mr":int(values.get("SpellHitProbabilityMultiplier", 0)), "level":int(values.get("SpellHitProbabilityByLevel", 0)) == 1}
	elif out.undead and values.has("SpellHitProbabilityBase"):
		out["chance"] = {"base":int(values.SpellHitProbabilityBase), "low":0, "high":int(values.get("SpellHitProbabilityMax", 1000000)), "mr":int(values.get("SpellHitProbabilityMultiplier", 0)), "level":int(values.get("SpellHitProbabilityByLevel", 0)) == 1}
		if values.has("SideEffectBuffClassID"):
			var side: Dictionary = _buff(int(values.SideEffectBuffClassID), true)
			if side.is_empty() or side.modifiers.is_empty(): return {}
			out["side"] = {"buff":side, "chance":int(values.get("SideEffectProbability", 0)), "seconds":float(values.get("SideEffectBuffMinDuration", 0))}
	if values.has("SuccessedBuffClassID"):
		var gained: Dictionary = _buff(int(values.SuccessedBuffClassID), false)
		if gained.is_empty() or gained.own.is_empty() or out.buff.is_empty(): return {}
		gained["seconds"] = float(out.buff.low)
		out["gained"] = gained
	if values.has("NextSpellClassID"):
		out.next = _compile(int(values.NextSpellClassID), depth + 1)
		if out.next.is_empty(): return {}
	if out.damage.is_empty() and out.buff.is_empty() and out.self_buff.is_empty() and out.next.is_empty(): return {}
	return out

static func _harmful(buff: Dictionary) -> bool:
	return not (buff.modifiers.is_empty() and buff.player_modifiers.is_empty() and buff.stacks.is_empty() and buff.poison.is_empty() and buff.blind.is_empty()) or buff.slow > 0.0 or buff.control != ""

## Stat rows for a monster/AI user in the existing equipment debuff keys.
static func _modifier(row: Dictionary, out: Dictionary) -> bool:
	var name: String = str(row.type.get("Name", ""))
	var value: float = float(row.bonus.Value)
	if name == "SpecialResistance" and int(row.bonus.get("BonusApplicationTypeID", 0)) == 2 and int(row.bonus.get("BonusApplicationTargetID", 0)) == 6:
		out["source_stun_resistance"] = float(out.get("source_stun_resistance", 0)) + value * .0001
	elif name == "AttackSpeedPercentDecrease" and value > 0:
		out["source_attack_speed_pct"] = float(out.get("source_attack_speed_pct", 0)) - value * .0001
	elif SPELLS.BUFF_FIELDS.has(name) and int(row.type.get("UnitID", -1)) == int(SPELLS.BUFF_FIELDS[name][1]) and _zero(row.bonus.get("BonusApplicationTypeID", 0)):
		var field: Array = SPELLS.BUFF_FIELDS[name]
		out[field[0]] = float(out.get(field[0], 0)) + value * float(field[2])
	else: return false
	return true

## One BuffClass: `on_enemy` reads its rows as a debuff of the target
## (modifiers, control, poison ...), else as the caster's own values.
static func _buff(id: int, on_enemy: bool) -> Dictionary:
	var raw: Dictionary = SOURCE.row("BuffClass", id)
	if raw.is_empty() or not SOURCE.declared_exclusion("BuffClass", raw).is_empty(): return {}
	var out: Dictionary = {"id":id, "raw":raw, "name":label(str(raw.get("Name", ""))), "modifiers":{}, "player_modifiers":{}, "stacks":[], "poison":{}, "slow":0.0, "blind":[], "control":"", "own":{}, "immune":{}, "immune_groups":{}}
	var flags: Dictionary = {}; var poison: Dictionary = {}; var by_class: Dictionary = {}
	var rows: Array = PROFILES._effects("BuffBonus", "BuffClassID", id)
	out["hold_hp"] = not on_enemy and rows.any(func(row: Dictionary) -> bool: return row.type.get("Name") == HOLD_HP and row.bonus.get("Value") == 100 and _zero(row.bonus.get("BonusApplicationTypeID", 0)))
	for row: Dictionary in rows:
		var name: String = str(row.type.get("Name", ""))
		if name in SILENT_ROWS or (out.hold_hp and (name == HOLD_HP or name in HOLD_ROWS)): continue
		if not _whole(row.bonus.get("Value")) or not _zero(row.link.get("CharacterLevel", 0)) or not _zero(row.link.get("MinSpellLevel", 0)): return {}
		var value: int = int(row.bonus.Value)
		var target: int = int(row.bonus.get("BonusApplicationTargetID", 0)); var application: int = int(row.bonus.get("BonusApplicationTypeID", 0))
		var into: Dictionary = out.modifiers if on_enemy else out.own
		if not _zero(row.link.get("CharacterClass", 0)): into = by_class.get_or_add(int(row.link.CharacterClass), {})
		if not on_enemy:
			if name == "DecreaseCasterSpellBuffGroupProb" and application == 13 and value == 1000000: out.immune_groups[target] = true
			elif name == "SpecialResistance" and application == 2 and value == 1000000:
				if PLAYER_KINDS.has(target): out.immune[PLAYER_KINDS[target]] = true
				elif AXIS.has(target): out.immune[AXIS[target]] = true
			# The original label of this row is "대미지 증가" (native_item_projection).
			elif name == "PierceDamageReductionPercent" and application == 0: into["damage_amp_pct"] = value * .0001
			elif out.hold_hp and name == "IgnorePercentOfMoveSpeedDecrease" and application == 0: into["slow_ignore_pct"] = value * .0001
			elif RECEIVERS.RECEIVERS.has(name) and application == 0: into[RECEIVERS.RECEIVERS[name][0]] = float(value) / float(RECEIVERS.RECEIVERS[name][1])
			else: return {}
		elif name in ["CannotMove", "CannotAttack", "CannotCastSpell"] and value == 1: flags[name] = true
		elif name in ["PoisonDamageDiceNumber","PoisonDamageDiceSpotCount","MinPoisonDamage","MaxPoisonDamage","PoisonDamageByMaxHP"]: poison[name] = value
		elif name in ["MoveSpeedDecrease", "MoveSpeedPercentDecrease"] and value > 0 and value < 1000000: out.slow = value / MILLION
		elif name == "CannotSee" and value == 1: out.blind.append(row)
		# 100 % on its own axis: the control is not renewed while it lasts.
		elif name == "SpecialResistance" and application == 2 and value == 1000000: continue
		elif not _modifier(row, into): return {}
	if not by_class.is_empty():
		# One value for every class: no per-class choice is needed.
		var first: Dictionary = by_class.values()[0]
		for values: Dictionary in by_class.values():
			if values != first: return {}
		if on_enemy: out.player_modifiers = first
		else: out.own.merge(first)
	for stack: Dictionary in SOURCE.related("BuffStack", "BuffClassID", id):
		var values: Dictionary = {}
		for row: Dictionary in PROFILES._effects("BuffStackBonus", "BuffStackID", int(stack.get("ID", -1))):
			if not _whole(row.bonus.get("Value")) or not _modifier(row, values): return {}
		if values.is_empty() or int(stack.get("StackCount", 0)) != out.stacks.size() + 1: return {}
		out.stacks.append(values)
	if poison.has("PoisonDamageDiceNumber"): out.poison = {"tick":maxi(1, int(round(float(poison.PoisonDamageDiceNumber) * (float(poison.get("PoisonDamageDiceSpotCount", 1)) + 1.0) / 2.0)))}
	elif poison.has("PoisonDamageByMaxHP"): out.poison = {"rate":int(poison.PoisonDamageByMaxHP), "low":int(poison.get("MinPoisonDamage", 0)), "high":int(poison.get("MaxPoisonDamage", 0))}
	if flags.has("CannotMove"): out.control = "stun" if flags.has("CannotAttack") else "hold"
	elif flags.has("CannotCastSpell"): out.control = "silence"
	for group: int in out.immune_groups:
		if CONTROL_GROUPS.has(group): out.immune[CONTROL_GROUPS[group]] = true
	return out

static func _is_player(target: Node) -> bool:
	return bool(target.get_meta("is_player_combatant", false))

## Self buffs need no target; any other plan needs one its TargetKind names.
static func targets_enemy(effect: Dictionary) -> bool:
	return effect.self_buff.is_empty()

static func allowed(effect: Dictionary, target: TwilightMonster) -> bool:
	if effect.players_only or effect.monsters_only: return _is_player(target) == bool(effect.players_only)
	return not effect.undead or target.is_undead()

static func _victims(world: Node, effect: Dictionary, target: TwilightMonster) -> Array:
	var out: Array = []
	if int(effect.radius) <= 0: return [target]
	var centre: Vector2i = world._world_to_cell(world.player.global_position if effect.around_self else target.global_position)
	for node: Node in world.monsters_root.get_children():
		if not node is TwilightMonster or bool(node.dead) or not node.visible: continue
		if node == target and not effect.include_target or (node != target and _is_player(node)): continue
		var delta: Vector2i = world._world_to_cell(node.global_position) - centre
		var distance: int = maxi(absi(delta.x), absi(delta.y))
		if distance <= int(effect.radius): out.append([-1 if node == target else distance, node])
	out.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	if int(effect.limit) > 0 and out.size() > int(effect.limit): out.resize(int(effect.limit))
	return out.map(func(pair: Array) -> Node: return pair[1])

static func _roll(world: Node, chance: float) -> bool:
	return chance >= 1.0 or (chance > 0.0 and world.rng.randf() < chance)

## SpellHitProbability rows: by level the step of the player's skills
## (status_service.level_bonus), else less the target's MR by the policy's unit.
static func row_chance(world: Node, effect: Dictionary, target: TwilightMonster) -> float:
	var row: Dictionary = effect.chance
	var settings: Dictionary = SPELLS.ENHANCE.policy()
	var value: float = float(row.base)
	if row.level: value += TwilightSkillStatusService.level_bonus({"status_level_step":float(row.mr) / 100.0}, target, world) * MILLION
	elif int(row.mr) > 0: value -= maxf(0.0, float(target.magic_resistance) + world.original_skills.status.magic_resist_change(target)) * int(row.mr) * float(settings.get("source_equipment_buff_mr_coefficient_unit_raw", 0))
	return clampf(value, float(row.low), minf(MILLION, float(row.high))) / MILLION

## The landing chance of the debuff part; 0 when the target is immune.
static func debuff_chance(world: Node, effect: Dictionary, target: TwilightMonster) -> float:
	var chance: float = row_chance(world, effect, target)
	var axis: String = effect.axis
	var status: RefCounted = world.original_skills.status
	if axis == "player_only":
		if not _is_player(target): return 0.0
		axis = effect.buff.control
	if axis == "": axis = effect.buff.control
	if axis == "": return chance
	if effect.buff.control != "" and target.status_immunities.has(effect.buff.control): return 0.0
	if axis == "petrification":
		if target.status_immunities.has("lapidification"): return 0.0
		chance *= 1.0 - clampf(status.modifier(target, "status_resistance_2") / 100.0, 0.0, 1.0)
		if target.is_boss: chance *= float(status.rules.get("boss_chance_factor", .35))
	else:
		var skill: Dictionary = {"id":"equipment523:%d" % int(effect.id), "status":axis, "status_chance":chance}
		# A row by level keeps the order of the player's skills: Min and Max bound
		# it again after resistance and hit bonuses, before the boss factor.
		if effect.chance.level: skill["status_chance_bounds"] = [float(effect.chance.low) / MILLION, minf(1.0, float(effect.chance.high) / MILLION)]
		if not status.can_affect(skill, target): return 0.0
		chance = float(status.chance(skill, target, world))
		if effect.chance.level: return clampf(chance, 0.0, 1.0)
	return clampf(maxf(chance, float(effect.chance.low) / MILLION), 0.0, 1.0)

## False when every row of the debuff is bound to a character class and the
## target is a monster (이자벨의 권능): there is nothing to land or to report.
static func _touches(buff: Dictionary, target: TwilightMonster) -> bool:
	return _is_player(target) or not (buff.modifiers.is_empty() and buff.stacks.is_empty() and buff.poison.is_empty() and buff.blind.is_empty()) or buff.slow > 0.0 or buff.control != ""

static func _apply_buff(world: Node, effect: Dictionary, target: TwilightMonster, context: Dictionary) -> bool:
	if not _touches(effect.buff, target): return false
	if not _roll(world, debuff_chance(world, effect, target)): return false
	var buff: Dictionary = effect.buff
	var status: RefCounted = world.original_skills.status
	var seconds: float = buff.low if buff.low == buff.high else world.rng.randf_range(buff.low, buff.high)
	if target.is_boss and (effect.axis != "" or buff.control != ""): seconds *= float(status.rules.get("boss_duration_factor", .35))
	var values: Dictionary = buff.modifiers.duplicate()
	if _is_player(target): values.merge(buff.player_modifiers, true)
	if not buff.stacks.is_empty():
		# One more stack for its full time, up to the last BuffStack row.
		var entry: Dictionary = status.debuffs.get(target.get_instance_id(), {})
		var before: Dictionary = entry.get("sources", {}).get("equipment523-buff-group|%d" % int(buff.raw.BuffGroupID), {}) if status.same_life(entry, target) else {}
		var count: int = mini(buff.stacks.size(), int(before.get("native_stacks", 0)) + 1)
		values.merge(buff.stacks[count - 1], true)
		if not status.set_native_equipment_modifiers(target, {"buff":{"source_buff":buff.raw}, "source_spell":effect.raw}, seconds, values, context): return false
		status.debuffs[target.get_instance_id()].sources["equipment523-buff-group|%d" % int(buff.raw.BuffGroupID)]["native_stacks"] = count
	elif not values.is_empty():
		if not status.set_native_equipment_modifiers(target, {"buff":{"source_buff":buff.raw}, "source_spell":effect.raw}, seconds, values, context) and buff.control == "": return false
	match str(buff.control):
		"stun": target.apply_stun(seconds)
		"hold": target.apply_hold(seconds)
		"silence": target.apply_silence(seconds)
	if not buff.poison.is_empty() and not target.status_immunities.has("poison"):
		var tick: int = int(buff.poison.get("tick", 0))
		if tick <= 0: tick = clampi(int(float(target.max_hp) * float(buff.poison.rate) / MILLION), int(buff.poison.low), int(buff.poison.high))
		target.apply_poison(seconds, tick, 1.0)
	if buff.slow > 0.0 and not target.status_immunities.has("slow"): target.apply_slow(seconds, 1.0 - buff.slow)
	# An AI user has no sight clock of its own to end the blindness.
	if not buff.blind.is_empty() and not _is_player(target): target.apply_source_option_debuff(target.PROC_DEBUFF_PREFIX + str(int(buff.raw.BuffGroupID)), seconds, buff.blind)
	return true

static func _damage(world: Node, effect: Dictionary, target: TwilightMonster) -> int:
	var amount: int = int(effect.damage.base)
	for die: int in int(effect.damage.dice): amount += world.rng.randi_range(1, int(effect.damage.sides))
	if not effect.undead and not effect.has("remain_percent"):
		var element: String = str({1:"fire", 2:"water", 3:"wind", 4:"earth"}.get(int(effect.raw.get("ElementalTypeID", 0)), "physical"))
		amount = world.original_skills.target_damage(world._elemental_damage_to_monster(maxi(1, amount), element, target), target, "magic")
	var before: int = target.hp
	target.take_damage(maxi(0, amount), false, "turnUndead" if effect.undead else "magic")
	return maxi(0, before - target.hp)

## Turn undead: the existing rule spares bosses and immune monsters.
static func _turn(world: Node, effect: Dictionary, target: TwilightMonster, context: Dictionary) -> int:
	if target.is_boss or not target.is_undead() or target.status_immunities.has("turnUndead") or target.status_immunities.has("turn_undead"): return 0
	if _roll(world, row_chance(world, effect, target)): return _damage(world, effect, target)
	target.show_miss()
	var side: Dictionary = effect.get("side", {})
	if not side.is_empty() and _roll(world, float(side.chance) / MILLION):
		world.original_skills.status.set_native_equipment_modifiers(target, {"buff":{"source_buff":side.buff.raw}, "source_spell":effect.raw}, float(side.seconds), side.buff.modifiers, context)
	return 0

## Applies a plan whose invoke roll already succeeded. `cooldown` is the
## caller's skill_cooldowns prefix, used for a NextSpell child's own CastDelay.
static func run(world: Node, effect: Dictionary, target: TwilightMonster, context: Dictionary, cooldown: String) -> Dictionary:
	var result: Dictionary = {"targets":0, "hits":0, "damage":0, "debuffs":0, "healed":0, "buffed":false}
	if not effect.self_buff.is_empty():
		var own: Dictionary = effect.self_buff
		AURA.grant(world, "%d" % int(own.raw.BuffGroupID), own.seconds, own.own, own.immune, own.immune_groups, int(world.hp) if own.hold_hp else 0)
		result.buffed = true
	if not is_instance_valid(target): return result
	if effect.has("remain_percent") and (target.dead or float(target.hp) * 100.0 > float(target.max_hp) * float(effect.remain_percent)): return result
	if targets_enemy(effect) and allowed(effect, target) and not (effect.damage.is_empty() and effect.buff.is_empty()):
		var victims: Array = _victims(world, effect, target)
		result.targets = victims.size()
		for victim: TwilightMonster in victims:
			if not is_instance_valid(victim) or victim.dead: continue
			var dealt: int = 0
			if effect.undead: dealt = _turn(world, effect, victim, context)
			elif not effect.damage.is_empty(): dealt = _damage(world, effect, victim)
			if dealt > 0: result.hits += 1; result.damage += dealt
			if not effect.buff.is_empty() and is_instance_valid(victim) and not victim.dead and _apply_buff(world, effect, victim, context):
				result.debuffs += 1
				if effect.has("gained"): AURA.grant(world, "gained|%d" % int(effect.gained.id), effect.gained.seconds, effect.gained.own, {}, {})
			if world.option_awakening != null and is_instance_valid(victim): world.option_awakening.combat.emit_spell(effect.raw, victim)
		if effect.has("remain_percent") and result.hits > 0 and int(effect.cast_delay) > 0: world.skill_cooldowns[cooldown + str(int(effect.id))] = float(effect.cast_delay) / 1000.0
		var drain: int = int(effect.damage.get("drain", 0))
		if drain > 0: result.healed = heal(world, int(result.damage), drain)
	elif not effect.self_buff.is_empty() and world.option_awakening != null: world.option_awakening.combat.emit_spell(effect.raw, world.player)
	if not effect.next.is_empty() and is_instance_valid(target) and float(world.skill_cooldowns.get(cooldown + str(int(effect.next.id)), 0)) <= 0:
		var after: Dictionary = run(world, effect.next, target, context, cooldown)
		for key: String in ["targets", "hits", "damage", "debuffs", "healed"]: result[key] += after[key]
	return result

## SpellDrainHP (per million) of the HP the targets actually lost.
static func heal(world: Node, lost: int, rate: int) -> int:
	if world.hp <= 0: return 0
	var before: int = world.hp
	world.hp = maxi(world.hp, mini(world._effective_max_hp(), world.hp + int(float(lost) * float(rate) / MILLION)))
	if world.hp != before: world._refresh_combat_hud()
	return world.hp - before

static func summary(result: Dictionary) -> String:
	var parts: PackedStringArray = []
	if int(result.damage) > 0: parts.append("피해 %d (%d명)" % [int(result.damage), int(result.hits)])
	if int(result.debuffs) > 0: parts.append("약화 %d명" % int(result.debuffs))
	if int(result.healed) > 0: parts.append("HP +%d" % int(result.healed))
	if bool(result.buffed): parts.append("효과 적용")
	return " · ".join(parts) if not parts.is_empty() else "저항"
