extends RefCounted
## 뱅가드 (SpellClass 55454, a #SpellCastAll on the caster): each spell it runs on
## enemies has an area of its own around the caster (99011: 5 cells, 3 targets;
## 99871: 3 cells, everyone), beside the caster's own buff (99001) and what that
## bundle adds to the options of another skill (99321 -> 81191, 리포스트).
## The readings the tables leave open (추정): cells are 48 px as for every
## TargetAreaRadius; TargetLimitCountOrder 1 is taken as nearest first;
## the chances read the level difference as every by-level row does
## (player_skills523._level_rows, status_service.chance).
## Names no game class: player_skills523 preloads it.
const CELL: float = 48.0
const EVERYONE: int = 999
const REINFORCE: String = "Defence_Reinforce"
## Rows of an enemy's debuff that only an AI user meets (ai_user_actor.gd).
const USER_ROWS: Dictionary = {"CannotUseItem":"source_cannot_use_item", "CannotTeleport":"source_cannot_teleport"}

# ---------------------------------------------------------------- the rows

## 칼립소 89152: plates laid where the target stood (SpellPlateTargetPoint). Each
## strike hits everyone inside and leaves its NextSpellClassID debuff on them.
## `chain` is the spell's ordinary chain; it is returned as it is when its damage
## spells are no such plates. 추정: SpellPlateIntervalTimer (89322) waits one
## interval before the first strike, a plate without it (89312) strikes at once.
static func ground(source523: Object, chain: Dictionary) -> Dictionary:
	var spell_id: int = int(chain.get("spell_id", 0))
	var cursor: Dictionary = chain
	while not cursor.is_empty():
		if str(cursor.get("effect", "")) == "damage" and not (cursor.get("ignored", []) as Array).has("SpellPlateTargetPoint"): return chain
		if str(cursor.get("effect", "")) not in ["damage", "debuff"]: return chain
		cursor = cursor.get("next", {})
	var plates: Array = []
	var shown: int = 0
	for id: int in source523._chain_spells(spell_id):
		var row: Dictionary = source523.SOURCE_ROWS.row("SpellClass", id)
		var nodes: Array = source523.invoke_rows.nodes(id)
		if source523._spell_value(id, "SpellPlateTargetPoint") == 1 and not nodes.is_empty() and int(nodes[0].spell_id) == id and nodes[0].has("plate"):
			var node: Dictionary = nodes[0].duplicate(true)
			node["follow"] = nodes.slice(1).map(func(part: Dictionary) -> Dictionary: return _left(source523, part))
			node["late"] = source523._spell_value(id, "SpellPlateIntervalTimer") == 1
			node["ignore_result"] = source523._spell_value(id, "IgnoreAttackResult") == 1
			# The spell before it (89162, 89532) is the one with the picture.
			if shown > 0: node["shown_spell"] = shown
			plates.append(node)
			shown = 0
		elif source523.has_effect_sprite(row): shown = id
	if plates.is_empty(): return chain
	return {"effect":"ground", "spell_id":spell_id, "plates":plates, "ignored":chain.get("ignored", []), "text":" · ".join(plates.map(func(plate: Dictionary) -> String: return _plate_text(plate)))}

## A plate's debuff with the rows only this path meets: 77262 states its slow as
## MoveSpeedPercentDecrease, 77372 goes on as ChainBuffClassID for ChainBuffDuration.
static func _left(source523: Object, part: Dictionary) -> Dictionary:
	var node: Dictionary = part.duplicate(true)
	if str(node.effect) != "debuff": return node
	var flags: Dictionary = source523.buff_flags(int(node.buff_id))
	if flags.has("MoveSpeedPercentDecrease"): node.modifiers["source_move_decrease_pct"] = float(flags.MoveSpeedPercentDecrease) * 0.0001
	node.modifiers.merge(user_rows(source523, int(node.buff_id)))
	var seconds: int = int(flags.get("ChainBuffDuration", 0))
	if int(flags.get("ChainBuffClassID", 0)) > 0 and seconds > 0:
		var unread: Array[String] = []
		var after: Dictionary = source523._approx_buff_child(int(node.spell_id), int(flags.ChainBuffClassID), {"SpellDebuffMinDuration":seconds, "SpellDebuffMaxDuration":seconds}, {"spell_id":int(node.spell_id)}, unread)
		if not after.has("reason"): node["on_expire"] = {"spell_id":int(node.spell_id), "child":after}
	return node

static func _plate_text(plate: Dictionary) -> String:
	var low: int = int(plate.base) + int(plate.number)
	var high: int = int(plate.base) + int(plate.number) * int(plate.sides)
	var text: String = "%s 대상이 있던 자리 %d칸 안의 적에게 무기 피해 +%s" % ["%d초 뒤" % roundi(float(plate.plate.interval)) if bool(plate.late) else "%.1f초 동안 %d초마다" % [float(plate.plate.duration), roundi(float(plate.plate.interval))],
		int(plate.area.cells), str(low) if low == high else "%d~%d" % [low, high]]
	for node: Dictionary in plate.follow:
		if str(node.effect) != "debuff": continue
		text += ", %d초간 %s" % [int(node.duration[1]), _slows(node.modifiers)]
		if node.has("status"): text += "·기술 사용 불가"
		if node.has("on_expire"): text += "(이어서 %d초간 %s)" % [int(node.on_expire.child.duration[1]), _slows(node.on_expire.child.modifiers)]
	return text

static func _slows(modifiers: Dictionary) -> String:
	var parts: Array[String] = []
	for entry: Array in [["이동 속도", float(modifiers.get("source_move_decrease_pct", 0.0))], ["공격 속도", -float(modifiers.get("source_attack_speed_pct", 0.0))]]:
		if entry[1] > 0.0: parts.append("%s %d%% 감소" % [entry[0], roundi(entry[1])])
	return "·".join(parts)

## {field: 1.0} of the USER_ROWS in one BuffClass.
static func user_rows(source523: Object, buff_id: int) -> Dictionary:
	var result: Dictionary = {}
	var flags: Dictionary = source523.buff_flags(buff_id)
	for name: String in USER_ROWS:
		if int(flags.get(name, 0)) == 1: result[USER_ROWS[name]] = 1.0
	return result

## The caster's buff child with "own_areas523" beside it; {} when the bundle is
## anything else than enemy areas around the caster and buffs on oneself.
static func read(source523: Object, spell_id: int) -> Dictionary:
	var buff: Dictionary = {}
	var parts: Array = []
	var added: Dictionary = {}
	var radius: float = 0.0
	for id: int in source523._spell_values(spell_id).get("SpellClassID", []):
		var row: Dictionary = source523.SOURCE_ROWS.row("SpellClass", id)
		if int(row.get("TargettingTypeID", 0)) != 1: return {}
		var child: Dictionary = source523.approx_child_spell(id)
		if int(row.get("TargetKindID", 0)) in source523.PC_AREA_TARGET_KINDS and int(row.get("TargetAreaRadius", 0)) > 0:
			var part: Dictionary = _part(source523, row, child)
			if part.is_empty(): return {}
			parts.append(part)
			radius = maxf(radius, float(part.radius))
			continue
		if int(row.get("TargetAreaRadius", 0)) > 0: return {}
		var more: Dictionary = _reinforced(source523, id)
		if not more.is_empty():
			added = more
			continue
		if str(child.get("effect", "")) != "self_buff" or not buff.is_empty() or child.has("next"): return {}
		buff = child.duplicate(true)
	if buff.is_empty() or parts.is_empty(): return {}
	if not added.is_empty():
		# 81191 is hidden and ends a second before 81011: it is kept in that buff.
		added["until"] = maxf(0.0, float(buff.duration) - float(added.seconds))
		added.erase("seconds")
		buff.buff_flags["reinforce523"] = added
	buff["own_areas523"] = {"radius":radius, "limit":EVERYONE, "nodes":[], "parts":parts, "text":" · ".join(parts.map(func(part: Dictionary) -> String: return _text(part)))}
	return buff

static func _part(source523: Object, row: Dictionary, child: Dictionary) -> Dictionary:
	var nodes: Array = []
	var cursor: Dictionary = child
	while not cursor.is_empty():
		if str(cursor.get("effect", "")) not in ["damage", "debuff"]: return {}
		var node: Dictionary = cursor.duplicate(true)
		for key: String in ["next", "pc_area"]: node.erase(key)
		if str(node.effect) == "debuff": node.modifiers.merge(user_rows(source523, int(node.buff_id)), true)
		nodes.append(node)
		cursor = cursor.get("next", {})
	if nodes.is_empty(): return {}
	var id: int = int(row.ID)
	var limit: int = int(row.get("TargetLimitCount", 0))
	return {"radius":float(row.TargetAreaRadius) * CELL, "limit":limit if limit > 0 else EVERYONE, "nodes":nodes,
		"selected_first":source523._spell_value(id, "PreferSelectedTarget") == 1, "ignore_result":source523._spell_value(id, "IgnoreAttackResult") == 1}

## 아수라 123542: an area around the caster for enemy users (TargetKind 244),
## beside a buff that has no row. Like the other areas of that kind it meets
## monsters too. {} without a hold.
static func users_area(source523: Object, row: Dictionary) -> Dictionary:
	var child: Dictionary = source523.approx_child_spell(int(row.ID))
	if child.has("reason"): return {}
	var part: Dictionary = _part(source523, row, child)
	if part.is_empty(): return {}
	for node: Dictionary in part.nodes:
		if str(node.effect) != "debuff": continue
		var drain: Dictionary = _drain(source523, int(node.buff_id))
		if not drain.is_empty(): node["drain523"] = drain
	return {"radius":part.radius, "limit":part.limit, "nodes":[], "parts":[part], "text":_text(part)}

## PoisonDamageByMaxHP within Min and Max each second (no row gives another
## interval), of which the caster takes DrainHPByPoisonDamage.
static func _drain(source523: Object, buff_id: int) -> Dictionary:
	var values: Dictionary = {}
	for entry: Dictionary in source523.buff_data(buff_id).get("bonuses", []):
		if int(entry.link.get("MinSpellLevel", 0)) == 0: values[str(entry.type.get("Name", ""))] = int(entry.bonus.get("Value", 0))
	if int(values.get("PoisonDamageByMaxHP", 0)) <= 0: return {}
	return {"buff_id":buff_id, "rate":float(values.PoisonDamageByMaxHP) / 1000000.0, "low":int(values.get("MinPoisonDamage", 1)),
		"high":int(values.get("MaxPoisonDamage", 0)), "heal":float(values.get("DrainHPByPoisonDamage", 0)) / 1000000.0}

const CONTROL_NAMES: Dictionary = {"stun":"기절", "hold":"속박"}

## A control and what its debuff adds; `skill` has its "status" and level rows.
static func debuff_text(skill: Dictionary, chance: float, seconds: Array, values: Dictionary) -> String:
	var text: String = "%d%% 확률로 %d~%d초간 %s" % [roundi(chance * 100.0), int(seconds[0]), int(seconds[1]), str(CONTROL_NAMES.get(str(skill.get("status", "")), ""))]
	if skill.has("status_level_step"):
		var bounds: Array = skill.status_chance_bounds
		text += "(대상보다 레벨이 1 높을 때마다 +%d%%, 낮을 때마다 -%d%%, %s최대 %d%%)" % [roundi(float(skill.status_level_step) * 100.0), roundi(float(skill.status_level_step) * 100.0), "최소 %d%%, " % roundi(float(bounds[0]) * 100.0) if float(bounds[0]) > 0.0 else "", roundi(float(bounds[1]) * 100.0)]
	var taken: float = float(values.get("source_melee_taken_pct", 0.0))
	if taken > 0.0: text += ", 받는 근거리·암흑 피해 %d%% 증가" % roundi(taken) if taken == float(values.get("source_dark_taken_pct", 0.0)) else ", 받는 근거리 피해 %d%% 증가" % roundi(taken)
	if float(values.get("source_cannot_teleport", 0.0)) > 0.0: text += ", 텔레포트 불가"
	if float(values.get("source_cannot_use_item", 0.0)) > 0.0: text += ", 아이템 사용 불가"
	return text

static func _text(part: Dictionary) -> String:
	var effects: PackedStringArray = []
	for node: Dictionary in part.nodes:
		if str(node.effect) == "damage": effects.append("%s%d~%d" % ["무기 피해 +" if bool(node.get("weapon_based", false)) else "피해 ", int(node.base) + int(node.number), int(node.base) + int(node.number) * int(node.sides)])
		elif str(node.get("status", "")) in CONTROL_NAMES:
			effects.append(debuff_text(node, float(node.hit_chance), node.duration, node.modifiers))
			if node.has("drain523"): effects.append("속박된 동안 초당 최대 HP의 %d%%(%d~%d)를 흡수" % [roundi(float(node.drain523.rate) * 100.0), int(node.drain523.low), int(node.drain523.high)])
		else:
			var slow: float = float(node.modifiers.get("source_move_decrease_pct", 0.0))
			effects.append("%d%% 확률로 %d초간 %s" % [roundi(float(node.hit_chance) * 100.0), int(node.duration[1]), "이동 속도 %d%% 감소" % roundi(slow) if slow > 0.0 else "기술 사용 불가"])
	return "%d칸 내 %s: %s" % [roundi(float(part.radius) / CELL), "적 %d명" % int(part.limit) if int(part.limit) < EVERYONE else "모든 적", ", ".join(effects)]

## {InvokeOption ID: chance 0..1, "seconds"} of a buff that only raises other
## options (InvokeOptionType Defence_Reinforce, Param1 the raised option).
static func _reinforced(source523: Object, spell_id: int) -> Dictionary:
	var result: Dictionary = {}
	for entry: Dictionary in source523.buff_data(source523._spell_value(spell_id, "BuffClassID")).get("bonuses", []):
		if str(entry.type.get("Name", "")) != "InvokeOption" or int(entry.link.get("MinSpellLevel", 0)) != 0: continue
		var option: Dictionary = source523.SOURCE_ROWS.row("InvokeOption", int(entry.bonus.get("BonusApplicationTargetID", 0)))
		if str(source523.SOURCE_ROWS.row("InvokeOptionType", int(option.get("InvokeOptionTypeID", -1))).get("Name", "")) != REINFORCE: return {}
		if int(entry.bonus.Value) > 0: result[str(int(option.Param1))] = float(entry.bonus.Value) / 1000000.0
	var seconds: int = source523._spell_value(spell_id, "SpellBuffDuration")
	return result.merged({"seconds":seconds}) if not result.is_empty() and seconds > 0 else {}

# ----------------------------------------------------------------- the cast

## What running buffs add to the chance of one InvokeOption.
static func reinforced(world: Node, option: String) -> float:
	var result: float = 0.0
	for buff: Dictionary in world.active_skill_buffs.values():
		var added: Variant = buff.get("reinforce523")
		if added is Dictionary and float(buff.get("remaining", 0.0)) > float(added.until): result += float(added.get(option, 0.0))
	return result

## Enemies of one part: the chosen one first, then the nearest. TargetKind 352
## names enemy users only: a user who is no enemy is left alone.
static func victims(service: Object, part: Dictionary) -> Array:
	var world: Node = service.world
	var found: Array = []
	for actor: Node2D in service.targets({"shape":"self_circle", "radius":float(part.radius), "targets":EVERYONE}, null):
		if not world.ai_users.excluded_from_nearest(actor): found.append(actor)
	var chosen: Variant = world.selected_monster
	if bool(part.selected_first) and is_instance_valid(chosen) and chosen in found:
		found.erase(chosen)
		found.push_front(chosen)
	if found.size() > int(part.limit): found.resize(int(part.limit))
	return found

## One strike of a ground() plate at `at`. No TargetLimitCount row: everyone
## inside, a few a frame (original_procs523.line_up). An AI user who is no enemy
## is left alone (TargetKind 681 EnemyPCOrCalypsoTarget) unless the player aimed
## at that one, which opens the fight as any other cast on a user does.
static func strike(service: Object, plate: Dictionary) -> void:
	var node: Dictionary = plate.node
	var found: Array = service.original_procs._victims({"wave":node.area.merged({"targets":EVERYONE}), "at":plate.at, "direction":Vector2.RIGHT, "option":{"skill":service.catalog.record_for(str(plate.owner))}}, null)
	var aimed: Variant = plate.aimed.get_ref()
	service.original_procs.line_up(found.filter(func(actor: Variant) -> bool: return (is_same(actor, aimed) and actor.life_id == int(plate.life_id)) or not service.world.ai_users.excluded_from_nearest(actor)), _strike_one.bind(service, str(plate.owner), node))

static func _strike_one(actor: Node2D, service: Object, owner: String, node: Dictionary) -> void:
	var missed: bool = misses(service, service.catalog.record_for(owner), node, actor)
	if missed and not bool(node.ignore_result): return
	var outer: bool = service._approx_effects_deferred
	service._approx_effects_deferred = true
	var shared: Dictionary = {}
	if not missed: service.approx_cast_child(owner, node, actor, shared)
	for part: Dictionary in node.follow:
		if is_instance_valid(actor) and not actor.dead: service.approx_cast_child(owner, part, actor, shared)
	if not outer: service._flush_approx_target_effects()

## The hit roll of one damage node. Without IgnoreAttackResult what follows the
## damage is lost with it.
static func misses(service: Object, skill: Dictionary, node: Dictionary, actor: Node2D) -> bool:
	if service.world.rng.randf() < service.hit_chance(node, actor): return false
	actor.show_miss()
	service.log_multi_hit(skill, actor, 0, false, true)
	return true

## IgnoreAttackResult: the debuff is decided on its own, whether the hit landed
## or missed.
static func run(service: Object, skill: Dictionary) -> void:
	var id: String = str(skill.id)
	service._approx_effects_deferred = true
	service.world._begin_area_hud_refresh()
	for part: Dictionary in skill.approx_pc_area_after_buff.parts:
		for actor: Variant in victims(service, part):
			var landed: bool = false
			for node: Dictionary in part.nodes:
				if not is_instance_valid(actor) or actor.dead: break
				if str(node.effect) == "damage":
					landed = not misses(service, skill, node, actor)
					if not landed:
						if not bool(part.ignore_result): break
						continue
				service.approx_cast_child(id, node, actor)
			if landed and is_instance_valid(actor) and not actor.dead: service.trigger("on_hit", actor, skill)
	service._flush_approx_target_effects()
	service.world._end_area_hud_refresh()

## AUTO waits for an enemy it may strike, as for every area strike.
static func auto_ready(service: Object, skill: Dictionary) -> bool:
	return service._has_area_target({"shape":"self_circle", "radius":float(skill.approx_pc_area_after_buff.radius), "targets":EVERYONE, "mode":"attack"})
