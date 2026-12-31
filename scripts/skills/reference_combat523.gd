extends RefCounted
## Local PvE receivers for the public-reference catalog. Persistent status and
## resource ownership stay with the existing skill, actor and inventory owners.
var damage_link: Dictionary = {}


static func uses_local_effect(skill: Dictionary) -> bool:
	return bool(skill.get("reference_approx523", false)) or bool(skill.get("reference_upgrade523", false))

func clear() -> void:
	damage_link.clear()

static func forward_landing(world: Node, skill: Dictionary, target: TwilightMonster) -> Vector2:
	var origin: Vector2 = world.player.global_position
	var direction: Vector2 = world.player.motion.direction.normalized()
	if direction.is_zero_approx(): direction = Vector2.DOWN
	var distance: float = clampf(float(skill.get("dash_distance", 140)), 16, 320)
	if is_instance_valid(target):
		direction = origin.direction_to(target.global_position)
		distance = maxf(0, origin.distance_to(target.global_position) - float(skill.get("dash_stop", 26.0)))
	var steps := maxi(1, ceili(distance / 8.0))
	var landing := origin
	for step: int in range(1, steps + 1):
		var point := origin + direction * (distance * float(step) / float(steps))
		if not world._is_walkable_world(point) or (world.field_map != null and not world.field_map.point_clear(point, 4.0)) \
			or not world._has_line_of_sight_world(landing, point):
			if is_instance_valid(target): return Vector2.INF
			break
		landing = point
	if not is_instance_valid(target) and landing.distance_squared_to(origin) < 40.0: return Vector2.INF
	return landing

const DECK_CARDS := {"transform":"변신", "doll":"마법인형", "relic":"성물"}

static func apply_cast_effects(service, skill: Dictionary) -> void:
	var world: Node = service.world
	TwilightSkillStatusService.cleanse(world.player, skill.get("reference_cleanse", []))
	for name: String in skill.get("reference_reset_skills", []):
		world.skill_cooldowns.erase(name)
	if skill.get("mode") == "heal":
		world.mp = mini(world._effective_max_mp(),world.mp + int(skill.get("mana", 0)))
	if skill.get("reference_mark_nearest", false):
		var target: TwilightMonster = world._skill_target(float(skill.radius))
		if is_instance_valid(target):
			service.status.set_modifiers(target, "reference:" + str(skill.id), float(skill.duration), {"taken":.05})
			service._emit_verified_source_effect(skill, "success", target.combat_hit_position())
	var kind: String = str(skill.get("reference_deck", ""))
	if kind.is_empty(): return
	# The three 고스트 card spells (62714, 62734, 92903: BuffDeckID 1, 2, 98) do
	# what the deck's summoning scroll does and give nothing of their own. The
	# worn card is called again; ownership, its effects and the saved selection
	# are unchanged.
	var worn: Dictionary = world.worn_transform_record() if kind == "transform" else world.equipped_catalog.get(DECK_CARDS.get(kind, ""), {})
	if worn.is_empty():
		world.hud.show_message("장착한 %s 없습니다" % {"transform":"변신이", "doll":"마법인형이", "relic":"성물이"}[kind])
		return
	if kind == "doll": world._apply_doll_visual(worn)
	else: world.apply_reference_skill_look(kind)

static func temporary_buff(service, skill: Dictionary) -> void:
	var config: Dictionary = skill.get("reference_self_buff", {})
	if config.is_empty(): return
	var buff: Dictionary = skill.duplicate(false)
	buff.merge(config, true)
	buff.erase("reference_pulse")
	buff["mode"] = "buff"
	service.apply_buff(buff)
	# The record's own row has no sprite; the one that holds the buff does (샤우팅 74352).
	if config.has("shown_spell"): service.show_row_effect(service._effect_row(int(config.shown_spell)), service.world.player.global_position)

func contact(service, skill: Dictionary, target: TwilightMonster, damage: int) -> void:
	var world: Node = service.world
	var steal: float = float(skill.get("reference_lifesteal", 0))
	if damage > 0 and steal > 0:
		world.hp = mini(world._effective_max_hp(), world.hp + mini(100, int(damage * steal)))
	if not is_instance_valid(target) or target.dead: return
	var id: String = "reference:" + str(skill.id)
	var duration: float = float(skill.get("duration", 5))
	if skill.get("reference_dispel", false):
		world.patch523_npc_spells.extensions.dispel_reference_target(target)
	if skill.get("reference_taunt", false):
		target.aggro_remaining = maxf(target.aggro_remaining, duration)
	if skill.get("reference_pull", false) and not target.shows_boss_marker():
		_pull(world, target)
	var mana: int = int(target.mp * float(skill.mana_drain523)) if skill.has("mana_drain523") else mini(target.mp, int(skill.get("reference_mana_gain", 0)))
	if mana > 0:
		mana = maxi(0, mini(mana, world._effective_max_mp() - world.mp))
		target.mp -= mana
		world.mp += mana
	var modifiers: Dictionary = skill.get("reference_debuff", {})
	if skill.has("source_debuff") and not skill.has("status"):
		# The original debuff row of the skill's own spell (아머 브레이크 21643),
		# or of the tier that took its place (player_skills523.replace_cast).
		var bounds: Array = skill.duration_bounds
		service.status.set_source_debuff(target, id, world.rng.randf_range(float(bounds[0]), float(bounds[1])), modifiers, skill.source_debuff)
	elif not modifiers.is_empty():
		service.status.set_reference_modifiers(target, id, duration, modifiers, int(skill.get("reference_debuff_stacks", 1)),
			bool(skill.get("reference_one_magic", false)))
	var extension: float = float(skill.get("reference_extend_debuff", 0))
	if extension > 0 and skill.has("reference_extend_buffs"): service.status.extend_source_debuffs(target, extension, skill.reference_extend_buffs)
	elif extension > 0: service.status.extend_reference_modifiers(target, extension)
	var tick: int = int(skill.get("reference_dot", 0))
	if tick > 0:
		service.status.apply({"id":skill.id,"status":"bleed","status_chance":1.0,"duration":float(skill.get("reference_dot_seconds", 4)),
			"tick_damage":tick,"tick_interval":1.0}, target, world)
	var heal_amount: int = int(skill.get("reference_self_heal",0))
	if heal_amount > 0: service.heal(skill, heal_amount)

## Contact has already run once, through deal_damage or the pure status path.
## Only effects conditional on landing the status belong here.
func status_applied(service, skill: Dictionary, target: TwilightMonster) -> void:
	var fraction: float = float(skill.get("reference_damage_link", 0))
	if fraction > 0:
		damage_link = {"target":weakref(target),"life_id":target.life_id,"fraction":fraction,
			"range":float(skill.get("range",240)),"remaining":float(skill.get("reference_status_duration", 5))}
	var execute: int = int(skill.get("reference_status_execute", 0))
	if execute > 0 and service.world.rng.randf() < .25 and not target.dead:
		target.take_damage(execute + mini(100, int(float(target.max_hp - target.hp) * .06)), false, "skill_status")

## A contract's own success roll (_apply_distance_contract). It lays no status,
## so neither a resistance nor the boss factor of one takes part, as 매직 미러.
func start_link(service, skill: Dictionary, target: TwilightMonster) -> bool:
	var contract: Dictionary = skill.contract523
	if service.world.rng.randf() >= service.Status.row_chance(skill, float(contract.chance), target, service.world): return false
	damage_link = {"target":weakref(target), "life_id":target.life_id, "fraction":float(skill.reference_damage_link), "range":float(contract.reach),
		"remaining":float(contract.seconds), "owner":str(skill.id), "hold":contract.hold}
	var bind: Dictionary = contract.bind
	if not bind.is_empty(): service.status.set_source_debuff(target, "contract:" + str(skill.id), float(bind.seconds), bind.values, bind.debuff)
	return true

## The target went out of the circle: the contract ends and holds it.
func _left(service, target: TwilightMonster) -> void:
	var link: Dictionary = damage_link
	damage_link = {}
	if not link.has("hold"):
		target.apply_hold(float(link.remaining))
		return
	service.approx_cast_child(str(link.owner), link.hold, target)
	# 77833 takes the skills as well; the hold's own roll decides both.
	if bool(link.hold.get("with_silence", false)) and service.status.has_source_debuff(target, int(link.hold.buff_id)) and not target.status_immunities.has("silence"): target.apply_silence(service.status.last_duration)

static func _pull(world: Node, target: TwilightMonster, reach: float = 135.0, stop: float = 30.0) -> void:
	var start: Vector2 = target.global_position
	var toward: Vector2 = world.player.global_position
	var landing: Vector2 = start.move_toward(toward, clampf(start.distance_to(toward) - stop, 0, reach))
	if not world._is_walkable_world(landing) or (world.field_map != null and not world.field_map.point_clear(landing, 4.0)): return
	if world._has_line_of_sight_world(start, landing): target.global_position = landing

func tick_link(service, delta: float) -> void:
	if damage_link.is_empty(): return
	damage_link.remaining -= delta
	if float(damage_link.remaining) <= 0:
		damage_link = {}
		return
	var target: TwilightMonster = damage_link.target.get_ref()
	if not TwilightSkillStatusService.same_life(damage_link, target) or target.dead: damage_link = {}
	elif damage_link.has("hold") and target.global_position.distance_squared_to(service.world.player.global_position) > float(damage_link.range) ** 2: _left(service, target)

func linked_damage(service, amount: int) -> int:
	if damage_link.is_empty() or amount <= 0: return amount
	var target: TwilightMonster = damage_link.target.get_ref()
	if not TwilightSkillStatusService.same_life(damage_link, target) or target.dead:
		damage_link.clear()
		return amount
	if target.global_position.distance_squared_to(service.world.player.global_position) > float(damage_link.range) ** 2:
		_left(service, target)
		return amount
	var moved: int = int(amount * float(damage_link.fraction))
	if moved > 0: target.take_damage(moved, false, "skill_reflected")
	return amount - moved

static func pulse(service, name: String, buff: Dictionary, delta: float) -> void:
	var config: Dictionary = buff.get("reference_pulse", {})
	if config.is_empty(): return
	buff["pulse_clock"] = float(buff.get("pulse_clock", 0.0)) - delta
	if float(buff.pulse_clock) > 0.0: return
	buff.pulse_clock = float(config.interval)
	var world: Node = service.world
	var mana: int = int(config.get("mp", 0)) + ceili(float(config.get("mp_percent", 0)) * world._effective_max_mp())
	if mana > 0 or not config.get("items", {}).is_empty():
		var payment: Dictionary = {"id":buff.skill_id,"reference_approx523":true,"mp":mana,"mp_exact":true,"items":config.get("items", {})}
		if not service.spend(payment):
			world.active_skill_buffs.erase(name)
			return
	TwilightSkillStatusService.cleanse(world.player, config.get("cleanse", []))
	var radius: float = float(config.get("radius", 0))
	if radius <= 0: return
	var skill: Dictionary = service.catalog.resolve(service.catalog.record_for(str(buff.skill_id)))
	for target: TwilightMonster in service.targets({"shape":"self_circle","radius":radius,"targets":int(config.get("targets",4))},null):
		var amount: int = int(config.get("damage", 0))
		if amount > 0: target.take_damage(amount, false, "skill_pulse")
		if not target.dead:
			var lasting: float = float(config.get("duration", config.interval))
			if config.has("source_debuff"): service.status.set_source_debuff(target, "reference:" + str(buff.skill_id), lasting, config.modifiers, config.source_debuff)
			else: service.status.set_modifiers(target, "reference:" + str(buff.skill_id), lasting, config.get("modifiers", {}))
			if config.has("slow"): target.apply_slow(lasting, float(config.slow))
		service._emit_verified_source_effect(skill, "impact", target.combat_hit_position())

static func proc_allowed(skill: Dictionary, target: TwilightMonster, source: Dictionary, attack: Dictionary, world: Node) -> bool:
	if bool(skill.get("reference_normal_only", false)) and (bool(attack.get("by_spell", false)) or not source.is_empty()): return false
	if bool(skill.get("reference_critical_only", false)) and not bool(attack.get("critical", false)): return false
	if skill.has("reference_attack_kind") and attack.get("attack_type") != skill.reference_attack_kind: return false
	if skill.has("reference_trigger_name") and source.get("name") != skill.reference_trigger_name: return false
	if skill.get("reference_undead_only", false) and (not is_instance_valid(target) or not target.is_undead()): return false
	if skill.has("reference_health_below") and float(world.hp) > float(world._effective_max_hp()) * float(skill.reference_health_below): return false
	return not bool(skill.get("reference_passive_counter", false)) and not bool(skill.get("reference_survival", false))

static func reset_on_kill(service, skill: Dictionary) -> void:
	if not bool(skill.get("reference_reset_on_kill", false)): return
	var throttle: String = "reference_kill_reset:" + str(skill.id)
	var cooldowns: Dictionary = service.world.skill_cooldowns
	if float(cooldowns.get(throttle, 0)) > 0: return
	cooldowns.erase(str(skill.name))
	cooldowns[throttle] = 2.0
