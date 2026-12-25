extends RefCounted
## Monster spells that are more than one hit or debuff, each only when its own
## original rows say everything it needs (user decision 2026-12-24 "전부 원본대로"):
## - 끌어당기기: SpellCategory 61 with TeleportTypeID 21 and nothing else (9
##   spells named "summon user"). The player lands on a free cell beside the caster.
## - 장판: SpellCategory 51 with SpellPlateInterval and SpellPlateDuration. It stays
##   where it was cast and strikes every interval.
## - 묶음 시전: SpellCategory 184 whose every child is a plain damage spell around the
##   caster, or a delay row (TestSpell) that names one. It goes with the caster.
## Any other row on the spell (CircularAngle, a debuff, a summon) refuses it.
## TWILIGHT readings, not in the rows: which cell the pull ends on, that it never
## misses, and that a zone's first strike comes after one interval.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const ROWS = preload("res://scripts/monsters/npc_attack_rows523.gd")
const PULL: int = 61
const PULL_TO_CASTER: int = 21
const PLATE: int = 51
const BUNDLE: int = 184
const DICE: Array[String] = ["SpellDamageBase", "SpellDamageDiceNumber", "SpellDamageDiceSpotCount"]
const PLATE_ROWS: Array[String] = ["SpellPlateInterval", "SpellPlateDuration"]
const DELAY_ROWS: Array[String] = ["IgnoreCannotCastSpell", "NextSpellDelay", "NextSpellClassID"]
const PULSE_LIMIT: int = 32

var _owner: WeakRef
var service: RefCounted:
	get: return _owner.get_ref() if _owner != null else null
var zones: Array[Dictionary] = []
var _specs: Dictionary = {}
var _generation: int = -1

func configure(owner: RefCounted) -> void:
	_owner = weakref(owner)

## Bonus rows of a spell by name; a conditional row counts under "?".
func _names(spell_id: int) -> Dictionary:
	var result: Dictionary = {}
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", spell_id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		var name: String = str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name", "?"))
		if int(link.get("MinSpellLevel", 0)) != 0 or int(link.get("CharacterLevel", 0)) != 0 or int(link.get("CharacterClass", 0)) != 0: name = "?"
		if not result.has(name): result[name] = []
		result[name].append(int(bonus.get("Value", 0)))
	return result

static func _only(names: Dictionary, allowed: Array[String]) -> bool:
	return not names.is_empty() and names.keys().all(func(name: String) -> bool: return allowed.has(name) and (name == "SpellClassID" or names[name].size() == 1))

## {"base","count","spots"} of a plain damage spell around its caster; {} otherwise.
func _damage(spell: Dictionary, names: Dictionary) -> Dictionary:
	var allowed: Array[String] = DICE.duplicate()
	allowed.append("SpellDrainHP")
	if int(spell.get("SpellCategoryID", 0)) not in [1, 10] or int(spell.get("TargettingTypeID", 0)) != 1 or not ROWS.HOSTILE_KINDS.has(int(spell.get("TargetKindID", 0))) \
			or int(spell.get("TargetAreaRadius", 0)) <= 0 or not _only(names, allowed) or not names.has(DICE[0]): return {}
	return _dice(names)

static func _dice(names: Dictionary) -> Dictionary:
	return {"base":names.get(DICE[0], [0])[0], "count":names.get(DICE[1], [0])[0], "spots":names.get(DICE[2], [0])[0]}

func _strike(at: float, spell: Dictionary, names: Dictionary, picture: Dictionary) -> Dictionary:
	return {"at":at, "spell":spell, "dice":_dice(names), "radius":float(spell.TargetAreaRadius) * service.attack_rows.cell(),
		"drain":float(names.get("SpellDrainHP", [0])[0]) / 1000000.0, "picture":picture}

## {"kind":"pull"} or {"kind":"plate"/"bundle","strikes":[...]}; {} for a spell
## this file does not run.
func spec(spell: Dictionary) -> Dictionary:
	var id: int = int(spell.get("ID", 0))
	if id <= 0 or SOURCE.not_installed(): return {}
	if _generation != SOURCE.cache_generation():
		_specs.clear()
		_generation = SOURCE.cache_generation()
	if not _specs.has(id): _specs[id] = _read(spell)
	return _specs[id]

func _read(spell: Dictionary) -> Dictionary:
	if bool(spell.get("TestSpell", false)) or not ROWS.HOSTILE_KINDS.has(int(spell.get("TargetKindID", 0))): return {}
	var names: Dictionary = _names(int(spell.ID))
	match int(spell.get("SpellCategoryID", 0)):
		PULL:
			return {"kind":"pull"} if int(spell.get("TargettingTypeID", 0)) == 2 and names == {"TeleportTypeID":[PULL_TO_CASTER]} else {}
		PLATE:
			var allowed: Array[String] = DICE + PLATE_ROWS
			if int(spell.get("TargettingTypeID", 0)) != 1 or int(spell.get("TargetAreaRadius", 0)) <= 0 or not _only(names, allowed) or not names.has_all([DICE[0]] + PLATE_ROWS): return {}
			var interval: float = names.SpellPlateInterval[0] / 1000.0
			var count: int = floori(names.SpellPlateDuration[0] / maxf(1.0, names.SpellPlateInterval[0]))
			if interval <= 0.0 or count < 1 or count > PULSE_LIMIT: return {}
			var strikes: Array = []
			for index: int in count: strikes.append(_strike(interval * (index + 1), spell, names, spell))
			return {"kind":"plate", "strikes":strikes}
		BUNDLE:
			if int(spell.get("TargettingTypeID", 0)) != 1 or not _only(names, ["SpellClassID"] as Array[String]) or names.SpellClassID.size() > PULSE_LIMIT: return {}
			var strikes: Array = []
			for child_id: int in names.SpellClassID:
				var child: Dictionary = SOURCE.row("SpellClass", child_id)
				var own: Dictionary = _names(child_id)
				if not _damage(child, own).is_empty() and not bool(child.TestSpell):
					strikes.append(_strike(0.0, child, own, child))
					continue
				if not _only(own, DELAY_ROWS) or not own.has_all(["NextSpellDelay", "NextSpellClassID"]) or own.NextSpellDelay[0] < 0: return {}
				var next: Dictionary = SOURCE.row("SpellClass", own.NextSpellClassID[0])
				var damage: Dictionary = _names(own.NextSpellClassID[0])
				if next.is_empty() or bool(next.TestSpell) or _damage(next, damage).is_empty(): return {}
				# A test spell's picture is never drawn; the bundle itself names the same one.
				var same: bool = int(child.get("EffectSpriteID", 0)) == int(spell.get("EffectSpriteID", 0))
				strikes.append(_strike(own.NextSpellDelay[0] / 1000.0, next, damage, spell if same else child))
			strikes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
			return {"kind":"bundle", "strikes":strikes}
	return {}

## A zone of this monster still runs, or its row waits for FixedDelayTime: a
## NextAttack chain does not start it again.
func waits(actor: Node, row: Dictionary) -> bool:
	if str(spec(row.get("spell", {})).get("kind", "")) not in ["plate", "bundle"]: return false
	var key: int = actor.get_instance_id()
	if zones.any(func(zone: Dictionary) -> bool: return int(zone.owner_id) == key): return true
	var reuse: Dictionary = service.reuse.get(key, {})
	return int(reuse.get("life", -1)) == int(actor.life_id) and int(reuse.get(int(row.id), 0)) > int(service._clock_msec)

func release(actor: Node, spell: Dictionary) -> bool:
	var found: Dictionary = spec(spell)
	if found.kind == "pull": return not service.countered(spell) and _pull(actor)
	zones.append({"owner_id":actor.get_instance_id(), "actor":weakref(actor), "life":int(actor.life_id), "generation":int(service.world.combat_generation),
		"spell_id":int(spell.ID), "follows":found.kind == "bundle", "centre":actor.global_position, "age":0.0, "left":found.strikes.duplicate()})
	service.emit_effect(actor, spell, "EffectSpriteID", actor.global_position)
	_strike_due(zones[-1])
	return true

func clear() -> void:
	zones.clear()

func forget(actor: Node) -> void:
	if zones.is_empty(): return
	var key: int = actor.get_instance_id()
	zones = zones.filter(func(zone: Dictionary) -> bool: return int(zone.owner_id) != key)

func tick(delta: float) -> void:
	if zones.is_empty(): return
	for zone: Dictionary in zones.duplicate():
		zone.age += maxf(0.0, delta)
		if not _alive(zone) or not _strike_due(zone): zones.erase(zone)

func _alive(zone: Dictionary) -> bool:
	var actor: Node = zone.actor.get_ref()
	return service.host_enabled and service.valid_actor(actor) and int(actor.life_id) == int(zone.life) and int(service.world.combat_generation) == int(zone.generation) \
		and int(service.world.hp) > 0 and not bool(actor.get("returning_home"))

## False once the zone is over.
func _strike_due(zone: Dictionary) -> bool:
	while not zone.left.is_empty() and float(zone.left[0].at) <= float(zone.age) + 0.000001:
		var strike: Dictionary = zone.left.pop_front()
		var actor: Node = zone.actor.get_ref()
		if bool(zone.follows): zone.centre = actor.global_position
		var world: Node = service.world
		if float(strike.at) > 0.0: service.emit_effect(actor, strike.picture, "EffectSpriteID", zone.centre)
		if world.player.global_position.distance_to(zone.centre) > float(strike.radius) or not actor._target_attackable(): continue
		var before: int = int(world.hp)
		var hit: bool = bool(world.resolve_patch523_npc_hit(actor, service.CATALOG.roll_damage(strike.dice, world.rng), strike.spell, "magic"))
		if not _alive(zone): return false # The strike killed the player or the map changed.
		if not hit: continue
		var taken: int = before - int(world.hp)
		if float(strike.drain) > 0.0 and taken > 0: service.extensions.heal_actor(actor, int(taken * float(strike.drain)))
		service.emit_effect(actor, strike.spell, "SuccessEffectSpriteID", world.player.global_position)
		service.emit_effect(actor, strike.spell, "EffectExplosionSpriteID", world.player.global_position)
	return not zone.left.is_empty()

## Puts the player on a free cell beside the caster. A cell counts only when a
## straight walk leads from it to where the player stood, so nobody ends in a wall
## or on ground without a way out; without such a cell nothing happens.
func _pull(actor: Node) -> bool:
	var world: Node = service.world
	var player: Node = world.player
	if player.movement_locked or not world.charge_skill.is_empty(): return false
	var cell: float = service.attack_rows.cell()
	var from: Vector2 = player.global_position
	if from.distance_to(actor.global_position) <= cell * 1.5: return true # Already beside it.
	var landing: Vector2 = landing_beside(actor.global_position, from)
	if not landing.is_finite(): return false
	player.global_position = landing
	player.clear_click_path()
	player.camera.reset_smoothing()
	world._clear_auto_target_search()
	world.refresh_map_after_jump()
	return true

func landing_beside(caster: Vector2, from: Vector2) -> Vector2:
	var world: Node = service.world
	var origin: Vector2i = world._world_to_cell(caster)
	var places: Array[Vector2] = []
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			var point: Vector2 = world._cell_to_world(origin + Vector2i(x, y))
			if (x != 0 or y != 0) and world._is_walkable_world(point) and world.consumable_service.landing_allowed(point): places.append(point)
	places.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
	for point: Vector2 in places:
		if world._has_walk_line(point, from): return point
	return Vector2.INF
