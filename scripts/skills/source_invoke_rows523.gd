extends RefCounted
## Reads the original InvokeOption rows and the SpellClass chains they cast.
## Each row type is described by its own InvokeOptionType Param1..6 text; the
## kinds and parameters used here are data/skills/source_approx523.json
## `invokes.types`. Rules the tables do not state (근사):
##  - NextSpellClassID with application 5/1 or 1/1 runs like a plain one;
##  - TargetLimitCount 0 is the usual 8 targets (original_procs523);
##  - the CastDelay of the invoked spell is its reuse time.
## Owned by player_skills523 (one reader per catalog); everything is kept per
## row set, so a hit never reads a table.
const SOURCE_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const RUNAWAY = preload("res://scripts/skills/warrior_runaway523.gd")
const MILLION := 1000000.0
const DAMAGE_FLAGS := {"IgnoreMagicResistance":"magic_resistance", "IgnoreDamageReductionCalculation":"damage_reduction", "IgnoreCalculateReductionPercent":"reduction_percent"}
const CHAIN_EFFECTS := ["dash", "pull", "dispel", "cleanse"]
const ATTACK_TYPES := {1:"melee", 2:"ranged"}

var _owner: WeakRef
var _generation: int = -1
var _nodes: Dictionary = {}
var _buffs: Dictionary = {}
var _skill_buffs: Dictionary = {}
var _plates: Dictionary = {}
var _evade_stages: Dictionary = {}
var _unlinked: Dictionary = {}

func configure(source: RefCounted) -> void: _owner = weakref(source)

func _check() -> void:
	if _generation == SOURCE_ROWS.cache_generation(): return
	_generation = SOURCE_ROWS.cache_generation()
	for memo: Dictionary in [_nodes, _buffs, _skill_buffs, _plates, _evade_stages, _unlinked]: memo.clear()

static func _integer(value: Variant) -> bool: return value is int or (value is float and value == floorf(value))

static func option_row(id: int) -> Dictionary: return SOURCE_ROWS.row("InvokeOption", id) if id > 0 else {}

## The extra fields of one InvokeOption of `rule.kind` ({"reason"} when it
## cannot run). `_approx_invoke` already read chance, attack kinds and weapons.
func fields(option: Dictionary, rule: Dictionary) -> Dictionary:
	var source: RefCounted = _owner.get_ref()
	var result: Dictionary = {"attack_type":int(option.get("AttackTypeID", 0))}
	if int(option.get("TargetEffectSpriteID", 0)) > 0 or int(option.get("AttackerEffectSpriteID", 0)) > 0 or int(option.get("AttackerEffectSpriteGroupID", 0)) > 0: result["shown"] = true
	match str(rule.kind):
		"counter":
			# Param1 증폭율 (0: evades only), Param2 대미지 감소율, Param4 회피 시에도 발동.
			if float(option.get("Param2", 0)) < MILLION: return {"reason":"카운터 부분 감소"}
			result["multiplier"] = float(option.get("Param1", 0)) / MILLION
			result["on_evade"] = bool(option.get("Param4", false))
			var critical: Dictionary = option_row(int(option.get("SuccessedInvokeOptionID", 0)))
			match str(SOURCE_ROWS.row("InvokeOptionType", int(critical.get("InvokeOptionTypeID", -1))).get("Name", "")):
				"Defence_CriticalCounterBarrier": result["critical"] = {"option_id":int(critical.ID), "chance":float(critical.Param1) / MILLION, "multiplier":float(critical.Param2) / MILLION}
				"Invoke_Successed": result["success"] = {"option_id":int(critical.ID), "chance":float(critical.Param1) / MILLION, "nodes":nodes(int(critical.Param2))}
		"illusion", "evade_spell", "defence_spell", "die_spell", "aura":
			result.merge(_cast_fields(int(option.get("Param1", 0))))
			if result.nodes.is_empty(): return {"reason":"발동 하위 주문 %d 원본 수치 행 없음" % int(option.get("Param1", 0))}
			if str(rule.kind) == "defence_spell":
				# Param2 발동할 최소 대미지, Param3 PC 공격만, Param4 공격 실패시에도.
				result["minimum"] = int(option.get("Param2", 0))
				result["player_only"] = int(option.get("Param3", 0)) == 1
				result["on_evade"] = bool(option.get("Param4", false))
			if str(rule.kind) == "die_spell": result["left_hp"] = maxi(1, int(option.get("Param2", 0)))
		"evade_critical":
			# Param1 크리티컬 회피 확률, Param2 발동할 SpellClassID.
			result.merge(_cast_fields(int(option.get("Param2", 0))))
			if result.nodes.is_empty(): return {"reason":"발동 하위 주문 %d 효과 없음" % int(option.get("Param2", 0))}
			result["chance"] = float(option.get("Param1", 0)) / MILLION
		"spell":
			result.merge(_cast_fields(int(option.get("Param1", 0))))
			result["main_target_only"] = bool(option.get("Param4", false))
			result["on_miss"] = bool(option.get("Param5", false))
			if int(option.get("Param3", 0)) > 0: result["no_stack"] = true
			if int(option.get("Param6", 0)) > 0: result["learned"] = source.record_for_spell(int(option.Param6))
		"count_spell":
			# The spell of its success option, at every full stack of attacks (the
			# buff's MaxStackAttackCountForInvokeAttackCountSpell, "every").
			var success: Dictionary = option_row(int(option.get("SuccessedInvokeOptionID", 0)))
			result.merge(_cast_fields(int(success.get("Param2", 0))))
			if result.nodes.is_empty(): return {"reason":"발동 하위 주문 %d 효과 없음" % int(success.get("Param2", 0))}
			result.merge({"kind":"spell", "every":1, "on_miss":false, "main_target_only":bool(option.get("Param4", false)), "chance":float(success.get("Param1", 0)) / MILLION}, true)
			result["spell"] = result.nodes[0]
		"flat_damage":
			result["flat"] = float(option.get("Param1", 0))
			if int(option.get("Param2", 0)) > 0:
				var formula: Dictionary = stat_formula(int(option.Param2))
				if formula.is_empty(): return {"reason":"추가 대미지 공식 %d" % int(option.Param2)}
				result.merge(formula)
		"weapon_scale": result["multiplier"] = float(option.get("Param1", 0)) / MILLION
		"reinforce": result["target_option"] = int(option.get("Param1", 0))
		"amplify_stat":
			# Param1 대상 스탯 (8 DTH), Param2 베이스 배율, Param3 스탯 1당 배율, Param4 메인 타겟만, Param6 범위.
			if int(option.get("Param1", 0)) != 8: return {"reason":"증폭 스탯 %d" % int(option.get("Param1", 0))}
			result.merge({"multiplier":float(option.get("Param2", 0)) / MILLION, "scale_stat":"DTH", "per_stat":float(option.get("Param3", 0)) / MILLION,
				"main_target_only":bool(option.get("Param4", false)), "cells":int(option.get("Param6", 0))})
		"heal_scale":
			result["multiplier"] = float(option.get("Param1", 0)) / MILLION
			result["success_spell"] = int(option_row(int(option.get("SuccessedInvokeOptionID", 0))).get("Param2", 0))
	return result

func _cast_fields(spell: int) -> Dictionary:
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", spell)
	return {"cast_spell":spell, "nodes":nodes(spell), "reuse":float(row.get("CastDelay", 0)) / 1000.0, "target_kind":int(row.get("TargetKindID", 0))}

## FormulaType 282 (Attack_AdditionalDamage 17112/17122/17132/17402/17432):
## {"num1":7 (LFE), "num2":per point, millionths}. 근사: the tables hold the two
## numbers, the skill text says the damage is in proportion to LFE.
static func stat_formula(id: int) -> Dictionary:
	if int(SOURCE_ROWS.row("Formula", id).get("FormulaTypeID", -1)) != 282: return {}
	for entry: Dictionary in SOURCE_ROWS.related("FormulaEntity", "FormulaID", id):
		var values: Variant = JSON.parse_string(str(entry.get("Argument", "")))
		if values is Dictionary and int(values.get("num1", -1)) == 7: return {"scale_stat":"lfe", "per_stat":float(values.get("num2", 0)) / MILLION}
	return {}

## InvokeOption rows of one BuffClass (base spell level), every CharacterLevel
## row; choose with player_skills523.approx_level_rows.
func buff_invokes(buff_id: int) -> Array:
	_check()
	if _buffs.has(buff_id): return _buffs[buff_id]
	var result: Array = []
	_buffs[buff_id] = result # a buff whose invoke gives the same buff ends here
	var source: RefCounted = _owner.get_ref()
	var buff: Dictionary = source.buff_data(buff_id)
	if buff.get("buff_class", {}).is_empty() or buff.get("excluded") == true: return result
	# WeaponType / WeaponGroup rows: the whole buff works with these only (81821: 7).
	var weapons: Array[int] = []
	for entry: Dictionary in buff.get("bonuses", []):
		var kind: String = str(entry.type.get("Name", ""))
		if kind not in ["WeaponType", "WeaponGroup"] or int(entry.link.get("MinSpellLevel", 0)) != 0 or int(entry.bonus.get("BonusApplicationTypeID", 0)) != 0 or not _integer(entry.bonus.get("Value")): continue
		if kind == "WeaponType": weapons.append(int(entry.bonus.Value))
		else: weapons.append_array(source.weapon_group_types(int(entry.bonus.Value)))
	for entry: Dictionary in buff.get("bonuses", []):
		if str(entry.type.get("Name", "")) != "InvokeOption" or int(entry.link.get("MinSpellLevel", 0)) != 0 or int(entry.link.get("CharacterClass", 0)) != 0: continue
		if int(entry.bonus.get("BonusApplicationTypeID", 0)) != 10 or not _integer(entry.bonus.get("Value")): continue
		var invoke: Dictionary = source._approx_invoke(int(entry.bonus.BonusApplicationTargetID), float(entry.bonus.Value), int(entry.link.get("CharacterLevel", 0)))
		if invoke.has("reason"): continue
		if invoke.weapons.is_empty(): invoke["weapons"] = weapons
		invoke["group"] = group_of(buff.buff_class)
		result.append(invoke)
	return result

## The options of a skill whose buff rows the tables lack (`invokes.unlinked`,
## 패링 15378): theirs while the skill's own buff is on.
func unlinked_invokes(id: String) -> Array:
	_check()
	if not _unlinked.has(id):
		var source: RefCounted = _owner.get_ref()
		_unlinked[id] = source.approx_rules().get("invokes", {}).get("unlinked", {}).get(id, {}).get("options", []) \
			.map(func(option: Variant) -> Dictionary: return source._approx_invoke(int(option), MILLION, 0)) \
			.filter(func(invoke: Dictionary) -> bool: return not invoke.has("reason"))
	return _unlinked[id]

## {id, overlap, priority} of a BuffClass row's BuffGroup.
static func group_of(row: Dictionary) -> Dictionary:
	if not bool(row.get("IsBuffGroup", false)): return {}
	var id: int = int(row.get("BuffGroupID", -1))
	return {"id":id, "overlap":SOURCE_ROWS.row("BuffGroup", id).get("IsAllowOverlap") == true, "priority":int(row.get("BuffGroupPriority", 0))}

## BuffClass IDs a cast of this spell puts on the caster: its own, those of its
## bundle children, and those of its ON spell (#OFF/#ON toggles).
func caster_buffs(spell: int) -> Array:
	_check()
	if _skill_buffs.has(spell): return _skill_buffs[spell]
	var result: Array = []
	var on: int = 0
	for entry: Dictionary in _plain(spell):
		var value: int = int(entry.bonus.Value)
		match str(entry.type.Name):
			"BuffClassID": result.append(value)
			"ToggleOnSpellClassID", "ChangeSpecialSpellClassID": on = value
			"SpellClassID":
				if int(SOURCE_ROWS.row("SpellClass", value).get("TargettingTypeID", 0)) == 1:
					for child: Dictionary in _plain(value):
						if str(child.type.Name) == "BuffClassID": result.append(int(child.bonus.Value))
	if on > 0:
		result = []
		for entry: Dictionary in _plain(on):
			if str(entry.type.Name) == "BuffClassID": result.append(int(entry.bonus.Value))
	_skill_buffs[spell] = result
	return result

func _plain(spell: int) -> Array:
	return _owner.get_ref().spell_rows(spell).filter(func(entry: Dictionary) -> bool: return int(entry.link.get("MinSpellLevel", 0)) == 0 and int(entry.bonus.get("BonusApplicationTypeID", 0)) == 0 and int(entry.bonus.get("BonusApplicationTargetID", 0)) == 0 and _integer(entry.bonus.get("Value")))

## What the buff costs every second while it lasts: BuffClass MPCostPercent
## (Percentage of the maximum MP, at least MinMPCost; 인비지블리티 "초당 Max MP
## 0.5% 소모" is 5000) and the BuffBonus SpellMaterialTypeID × SpellMaterialAmount
## (도펠겡어 킹 "초당 흑마법 결정체 4개 소모"; no amount row is 1, 인카네이션).
func upkeep(buff_id: int) -> Dictionary:
	var buff: Dictionary = _owner.get_ref().buff_data(buff_id)
	var row: Dictionary = buff.get("buff_class", {})
	if row.is_empty(): return {}
	var result: Dictionary = {}
	if int(row.get("MPCostPercent", 0)) > 0: result.merge({"mp_percent":float(row.MPCostPercent) / MILLION, "mp":int(row.get("MinMPCost", 0))})
	var material: int = 0
	var amount: int = 1
	for entry: Dictionary in buff.get("bonuses", []):
		if int(entry.link.get("MinSpellLevel", 0)) != 0 or not _integer(entry.bonus.get("Value")): continue
		match str(entry.type.get("Name", "")):
			"SpellMaterialTypeID": material = int(entry.bonus.Value)
			"SpellMaterialAmount": amount = int(entry.bonus.Value)
	if material > 0:
		var source: RefCounted = _owner.get_ref()
		var bridge: Dictionary = source.bindings.get("material_inventory_keys", {}).get(str(material), {})
		if not bridge.is_empty() and not source.material_holds.has(str(material)): result["items"] = {str(bridge.inventory_key):amount}
	return result

## The spell a self buff casts when its time runs out (우라칸 84823 → 107233).
func expire_spell(buff_id: int) -> int:
	var spell: int = 0
	var timeout: bool = false
	for entry: Dictionary in _owner.get_ref().buff_data(buff_id).get("bonuses", []):
		if int(entry.link.get("MinSpellLevel", 0)) != 0 or not _integer(entry.bonus.get("Value")): continue
		match str(entry.type.get("Name", "")):
			"RemoveBuffAfterSpellClassID": spell = int(entry.bonus.Value)
			"RemoveBuffAfterActionByTimeout": timeout = int(entry.bonus.Value) == 1
	return spell if timeout else 0

## The follow-up an evasion opens under a buff (PassiveCastSpellClassID, 카운터
## 리벤지(다크로드) 56964 -> 88902): {spell, seconds it stays open, reuse}, from its
## SpellCounterRevengeCategory row. The swords of the lower tiers (88882, 88892)
## strike for their own rows (99 + 1 and the weapon): they also grow with the
## evaded damage, but no row says how, so that part is left out.
func evade_stage(spell: int) -> Dictionary:
	_check()
	if _evade_stages.has(spell): return _evade_stages[spell]
	var result: Dictionary = {}
	var values: Dictionary = {}
	for entry: Dictionary in _plain(spell): values[str(entry.type.Name)] = int(entry.bonus.Value)
	var cast: int = int(values.get("PassiveCastSpellClassID", 0))
	var rule: Dictionary = SOURCE_ROWS.row("SpellCounterRevengeCategory", int(values.CounterRevenge)) if cast > 0 and values.has("CounterRevenge") else {}
	if not rule.is_empty() and rule.get("AutoEmit") == false:
		result = {"spell":cast, "seconds":float(rule.EmitTimeout) / 1000.0, "reuse":float(rule.NextActivateCoolTime) / 1000.0}
	_evade_stages[spell] = result
	return result

## The ContractDamageLink of a SpellContract spell, {} for any other. The
## success chance is SpellHitProbabilityBase, before the level step (level_rows).
## "cells" and "leave": its ContractDistanceCheck, the distance and the spell on a
## target that goes farther (패러독스 62954: 8, 93233).
func contract(spell: int) -> Dictionary:
	var values: Dictionary = {}
	for entry: Dictionary in _plain(spell): values[str(entry.type.Name)] = int(entry.bonus.Value)
	if int(values.get("ContractID", 0)) <= 0: return {}
	for link: Dictionary in SOURCE_ROWS.related("ContractDamageLink", "ContractID", int(values.ContractID)):
		var result: Dictionary = {"chance":float(values.get("SpellHitProbabilityBase", MILLION)) / MILLION, "seconds":float(values.get("LifeDuration", 0)), "send":float(link.DamageSendPercent) / 100.0,
			"reduction":float(link.DamageReductionPercent) / 100.0, "least":int(link.SendMinDamage), "most":int(link.SendMaxDamage)}
		for check: Dictionary in SOURCE_ROWS.related("ContractDistanceCheck", "ContractID", int(values.ContractID)): result.merge({"cells":int(check.MaxDistance), "leave":int(check.SpellClassID)})
		return result
	return {}

## This SpellClass row and the self-targeted ones it bundles, not the ones for
## party members (라이프 스트림 95682).
func self_rows(spell: int, depth: int = 2) -> Array:
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", spell)
	if row.is_empty() or int(row.get("TargettingTypeID", 0)) != 1 or str(_owner.get_ref().row_target_kind(row)).ends_with("ButMe"): return []
	var result: Array = [row]
	if depth > 0:
		for entry: Dictionary in _plain(spell):
			if str(entry.type.Name) in ["SpellClassID", "NextSpellClassID"]: result.append_array(self_rows(int(entry.bonus.Value), depth - 1))
	return result

## {interval, duration, follow} of a SpellPlate spell, {} for any other.
func plate(spell: int) -> Dictionary:
	_check()
	if not _plates.has(spell):
		var values: Dictionary = {}
		for entry: Dictionary in _plain(spell): values[str(entry.type.Name)] = int(entry.bonus.Value)
		_plates[spell] = {"interval":float(values.SpellPlateInterval) / 1000.0, "duration":float(values.SpellPlateDuration) / 1000.0, "follow":int(values.get("FollowCaster", 0)) == 1} \
			if int(values.get("SpellPlateInterval", 0)) > 0 and int(values.get("SpellPlateDuration", 0)) > 0 else {}
	return _plates[spell]

## The effects a SpellClass runs, in table order, bundles and follow-ups
## included: each is a child of skill_service.approx_cast_child (damage, debuff,
## self_buff, heal_pct) or one of source_invokes523 (heal, regen, plate_heal,
## immortal, evade_next), with its own row, delay, area and chain.
func nodes(spell: int) -> Array:
	_check()
	if not _nodes.has(spell):
		_nodes[spell] = []
		var result: Array = []
		_walk(spell, 0.0, 4, result)
		_nodes[spell] = result
	return _nodes[spell]

func _walk(spell: int, delay: float, depth: int, result: Array) -> void:
	spell = int(_owner.get_ref().NODE_EFFECTS.get(spell, spell))
	var row: Dictionary = SOURCE_ROWS.row("SpellClass", spell)
	if depth <= 0 or row.is_empty() or row.get("TestSpell") != false or int(row.get("SpellCompositionNode", 0)) != 0 or int(row.get("SpellCategoryID", 0)) == 371: return
	var source: RefCounted = _owner.get_ref()
	var values: Dictionary = {}
	var children: Array[int] = []
	var next: Array[int] = []
	var chain: Dictionary = {}
	var buff: int = 0
	for entry: Dictionary in source.spell_rows(spell):
		if int(entry.link.get("MinSpellLevel", 0)) != 0 or not _integer(entry.bonus.get("Value")): continue
		var name: String = str(entry.type.get("Name", ""))
		if source._read_status_row(name, entry.bonus, values): continue
		var value: int = int(entry.bonus.Value)
		var at := Vector2i(int(entry.bonus.get("BonusApplicationTypeID", 0)), int(entry.bonus.get("BonusApplicationTargetID", 0)))
		if name == "NextSpellClassID" and at in [Vector2i.ZERO, Vector2i(5, 1), Vector2i(1, 1)]: next.append(value)
		elif name == "AddChainReactionCountByLFE" and at.x == 4: chain[at.y] = value
		elif at != Vector2i.ZERO: continue
		elif name == "SpellClassID": children.append(value)
		elif name == "BuffClassID": buff = value
		else: values[name] = value
	var own: Dictionary = _own(spell, row, values, buff, chain)
	if not own.is_empty():
		# The row whose sprites it shows, as approx_child_spell's effect_spell.
		var shown: Dictionary = {"effect_spell":spell} if source.has_effect_sprite(row) else {}
		own.merge(shown.merged({"spell_id":spell, "delay":delay}), true)
		if int(values.get("RequiredSpellClassID", 0)) > 0: own["requires"] = [int(values.RequiredSpellClassID)]
		if int(values.get("RequiredBuffClassID", 0)) > 0: own["requires_buff"] = int(values.RequiredBuffClassID)
		# A base above the Max (87298: 100 % and 80 %) meets the levels whole.
		var rider: Dictionary = own.get("rider", {})
		if int(values.get("SpellHitProbabilityBase", 0)) > int(values.get("SpellHitProbabilityMax", MILLION)):
			for part: Dictionary in [own, rider]:
				if part.has("status_level_step"): part["status_chance_base"] = float(values.SpellHitProbabilityBase) / MILLION
		# What an AI user may not do meanwhile (76228 CannotUseItem, CannotTeleport).
		for part: Dictionary in [own, rider]:
			if str(part.get("effect", "")) == "debuff" and part.has("buff_id"): part["modifiers"] = part.get("modifiers", {}).merged(source.AREA_BUNDLE.user_rows(source, int(part.buff_id)), true)
		own.erase("rider")
		result.append(own)
		if not rider.is_empty(): result.append(rider.merged(shown.merged({"spell_id":spell, "delay":delay, "area":own.get("area", {})}), true))
	if buff in RUNAWAY.BUFFS: result.append({"effect":"runaway", "spell_id":spell, "delay":delay})
	for child: int in children: _walk(child, delay, depth - 1, result)
	for follow: int in next: _walk(follow, delay + float(values.get("NextSpellDelay", 0)) / 1000.0, depth - 1, result)

func _own(spell: int, row: Dictionary, values: Dictionary, buff: int, chain: Dictionary) -> Dictionary:
	var node: Dictionary = {}
	var source: RefCounted = _owner.get_ref()
	var ignored: Array[String] = []
	var timed: Dictionary = plate(spell)
	if not timed.is_empty() and (values.has("SpellPlateHealDamageBase") or values.has("SpellPlateHealDiceNumber")):
		node = {"effect":"plate_heal", "base":int(values.get("SpellPlateHealDamageBase", 0)), "number":int(values.get("SpellPlateHealDiceNumber", 0)), "sides":int(values.get("SpellPlateHealDiceSpotCount", 1)), "plate":timed}
	elif int(values.get("SpellDamageBase", 0)) + int(values.get("SpellDamageDiceNumber", 0)) > 0:
		node = {"effect":"damage", "base":int(values.get("SpellDamageBase", 0)), "number":int(values.get("SpellDamageDiceNumber", 0)), "sides":int(values.get("SpellDamageDiceSpotCount", 1)),
			"attack_type":ATTACK_TYPES.get(int(values.get("SpellAttackType", 0)), "magic"), "hits":maxi(1, int(values.get("SpellAttackMultiple", 1)))}
		if node.number > 100 or node.sides < 1: return {}
		if int(values.get("SpellWeaponBasedDamage", 0)) == 1 or int(values.get("UseAmmoDamage", 0)) == 1:
			# FixedWeaponMaxLargeDamage: the weapon's large damage, no stat bonus.
			if int(values.get("FixedWeaponMaxLargeDamage", 0)) == 1: node["weapon_large_max"] = true
			else: node["weapon_based"] = true
		if int(values.get("FixedMagicDamage", 0)) == 1 and not node.has("weapon_based"): node["fixed"] = true
		var ignores: Dictionary = {}
		for name: String in DAMAGE_FLAGS:
			if int(values.get(name, 0)) == 1: ignores[DAMAGE_FLAGS[name]] = true
		if not ignores.is_empty(): node["ignores"] = ignores
		if int(values.get("SpellAttackType", 0)) == 42: node["dark"] = true
		if int(values.get("SpellDrainHP", 0)) > 0: node["drain"] = float(values.SpellDrainHP) / MILLION
		if not timed.is_empty(): node["plate"] = timed
		if int(values.get("ChainReactionCount", 0)) > 1: node["chain"] = {"count":int(values.ChainReactionCount), "cells":int(values.get("ChainReactionRange", 0)), "lfe":chain}
		if buff > 0:
			var rider: Dictionary = source._with_expire_spell(source._approx_buff_child(spell, buff, values, {}, ignored), buff)
			if rider.get("effect", "") == "debuff": node["rider"] = rider
	elif int(values.get("HPRestoration", 0)) > 0: node = {"effect":"heal", "amount":int(values.HPRestoration)}
	elif int(values.get("HPRestorationPercent", 0)) > 0: node = {"effect":"heal_pct", "percent":float(values.HPRestorationPercent) / 10000.0}
	elif buff > 0:
		node = _timed_buff(buff, float(values.get("SpellBuffDuration", 0)))
		if node.is_empty(): node = source._with_expire_spell(source._approx_buff_child(spell, buff, values, {}, ignored), buff)
		if node.has("reason"): return {}
	if node.is_empty():
		# The moves, cleanses and dispels the cast chains know.
		var other: Dictionary = source.approx_child_spell(spell, 1)
		if str(other.get("effect", "")) not in CHAIN_EFFECTS or other.has("carrier"): return {}
		other.erase("next")
		return other
	var radius: int = int(row.get("TargetAreaRadius", 0))
	if radius > 0 and node.effect in ["damage", "debuff", "plate_heal"]:
		var angle: int = int(values.get("ShiftedCircularSectorAngle", 0))
		var shape: String = "cone" if angle > 0 else ("self_circle" if int(row.get("TargettingTypeID", 0)) == 1 else "target_circle")
		node["area"] = {"shape":shape, "cells":radius, "angle":angle}
		var limit: int = int(values.get("SampleTargetMaxCount", 0)) if int(values.get("SampleTargetMaxCount", 0)) > 0 else int(row.get("TargetLimitCount", 0))
		if limit > 0: node.area["targets"] = limit
	return node

## Self buffs no stat row describes.
func _timed_buff(buff: int, seconds: float) -> Dictionary:
	if seconds <= 0.0: return {}
	var levels: Dictionary = {}
	var values: Dictionary = {}
	for entry: Dictionary in _owner.get_ref().buff_data(buff).get("bonuses", []):
		if int(entry.link.get("MinSpellLevel", 0)) != 0 or not _integer(entry.bonus.get("Value")): continue
		var name: String = str(entry.type.get("Name", ""))
		if name == "IncreaseHPSec": levels[int(entry.link.get("CharacterLevel", 0))] = int(entry.bonus.Value)
		else: values[name] = int(entry.bonus.Value)
	if not levels.is_empty(): return {"effect":"regen", "seconds":seconds, "levels":levels}
	if int(values.get("SpellImmortal", 0)) == 1: return {"effect":"immortal", "seconds":seconds}
	if int(values.get("IllusionCounterEvasion", 0)) == 1 and int(values.get("BuffRemoveAttackedCount", 0)) > 0: return {"effect":"evade_next", "seconds":seconds, "count":int(values.BuffRemoveAttackedCount)}
	return {}
