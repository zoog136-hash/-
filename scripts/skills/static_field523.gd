extends RefCounted
## What 스태틱 필드 does after its hit, from the original rows.
##
##  - 107963 "#대미지" runs 71001 "#디버프": BuffClass 70671 for 10 s. Its
##    BuffStack rows make the target take 3 / 6 / 9 % more melee damage
##    (AttackedMeleeDamageScale and AttackedSpellMeleeDamageScale) at 1 / 2 / 3
##    stacks. It is an original debuff like the skills' own
##    (status_service.set_source_debuff): it adds to theirs.
##  - 기가 드라이브 (SpellTransformID) puts 107313 in the place of 107963: the
##    same damage and debuff, and 107333 leaves a field on the ground where the
##    caster stood (SpellPlateDuration 1.5 s, SpellPlateInterval 1 s, gone when
##    the caster is EraseOnDistance 15 cells away). Its hit 107353 deals
##    15 + 3d8 and adds a stack.
##
## How often a field hits is a reading (추정): the rows give its interval and
## duration only. 다크 소울 88862 "#3회 타격" (1 s, 2.5 s) names its count, one
## hit at the start and one per interval, and stackable_spell523.gd runs it so.
## The same count gives this field 2 hits, at 0 s and 1 s; no name says that.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const ROWS = preload("res://scripts/skills/stackable_spell523.gd")
const EFFECT := 107963
const DEBUFF := "static_field:"
const TAKEN := "source_melee_taken_pct"

static var _specs: Dictionary = {}

var owner_ref: WeakRef
var service: RefCounted:
	get: return owner_ref.get_ref() if owner_ref != null else null
var fields: Array = []

func configure(owner: RefCounted) -> void: owner_ref = weakref(owner)

func clear() -> void: fields.clear()

static func _whole(rows: Array, name: String) -> int:
	var value: Variant = ROWS._first(rows, name)
	return int(value) if value != null else 0

## {row, base, number, sides, debuff, field} of an effect spell; debuff and
## field are {} when its rows run none.
static func spec(effect_id: int) -> Dictionary:
	if SOURCE.not_installed(): return {}
	var key: String = "%d|%d" % [effect_id, SOURCE.cache_generation()]
	if not _specs.has(key): _specs[key] = _read(effect_id)
	return _specs[key]

static func _read(effect_id: int) -> Dictionary:
	var rows: Array = ROWS._bonus_rows(effect_id)
	var result: Dictionary = {"id":effect_id, "row":SOURCE.row("SpellClass", effect_id), "base":_whole(rows, "SpellDamageBase"), "number":_whole(rows, "SpellDamageDiceNumber"),
		"sides":_whole(rows, "SpellDamageDiceSpotCount"), "debuff":_debuff(rows), "field":{}}
	# The debuff spell, then the field spell and the spell the field runs.
	var next: int = _whole(rows, "NextSpellClassID")
	for _step: int in 3:
		if next <= 0: break
		var linked: Array = ROWS._bonus_rows(next)
		var interval: float = _whole(linked, "SpellPlateInterval") / 1000.0
		if interval > 0.0:
			var hit: Dictionary = _read(_whole(linked, "NextSpellClassID"))
			result.field = {"row":SOURCE.row("SpellClass", next), "interval":interval, "duration":_whole(linked, "SpellPlateDuration") / 1000.0,
				"hits":_whole(linked, "SpellPlateDuration") / _whole(linked, "SpellPlateInterval") + 1,
				"erase":float(_whole(linked, "EraseOnDistance")) * ROWS.CELL, "hit":hit}
			break
		if result.debuff.is_empty(): result.debuff = _debuff(linked)
		next = _whole(linked, "NextSpellClassID")
	return result

## {buff, seconds, percent: [1 stack, 2 stacks, ...]} of a debuff spell's rows.
static func _debuff(rows: Array) -> Dictionary:
	var buff: int = _whole(rows, "BuffClassID")
	var seconds: int = _whole(rows, "SpellDebuffMinDuration")
	if buff <= 0 or seconds <= 0 or seconds != _whole(rows, "SpellDebuffMaxDuration"): return {}
	var steps: Dictionary = {}
	for stack: Dictionary in SOURCE.related("BuffStack", "BuffClassID", buff):
		for link: Dictionary in SOURCE.related("BuffStackBonus", "BuffStackID", int(stack.ID)):
			var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", -1)))
			if str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", -1))).get("Name", "")) == "AttackedMeleeDamageScale": steps[int(stack.StackCount)] = float(bonus.Value) / 10000.0
	var percent: Array = []
	while steps.has(percent.size() + 1): percent.append(steps[percent.size() + 1])
	var row: Dictionary = SOURCE.row("BuffClass", buff)
	var group: int = int(row.get("BuffGroupID", 0))
	return {"buff":buff, "seconds":float(seconds), "percent":percent, "source_debuff":{"buff_id":buff, "group":group, "priority":int(row.get("BuffGroupPriority", 0)),
		"overlap":SOURCE.row("BuffGroup", group).get("IsAllowOverlap") == true}} if not percent.is_empty() else {}

func weaken(target: TwilightMonster, debuff: Dictionary) -> void:
	if debuff.is_empty() or not is_instance_valid(target) or target.dead: return
	var status: RefCounted = service.status
	var source: String = DEBUFF + str(int(debuff.buff))
	var entry: Dictionary = status.debuffs.get(target.get_instance_id(), {})
	var held: int = int(entry.sources.get(source, {}).get("stacks", 0)) if status.same_life(entry, target) else 0
	var stacks: int = mini(held + 1, debuff.percent.size())
	var identity: Dictionary = debuff.source_debuff.duplicate()
	identity["stacks"] = stacks
	status.set_source_debuff(target, source, float(debuff.seconds), {TAKEN:debuff.percent[stacks - 1]}, identity)

## `skill` is the 스태틱 필드 hit that ran this effect.
func open(skill: Dictionary, effect: Dictionary) -> void:
	var field: Dictionary = effect.get("field", {})
	if field.is_empty(): return
	var world: Node = service.world
	fields.append({"skill":skill, "field":field, "at":world.player.global_position, "map":world.field_map, "age":0.0, "hits":0})
	service._emit_hit_effect(skill, field.row, world.player.global_position)

func tick(delta: float) -> void:
	if fields.is_empty(): return
	var world: Node = service.world
	for entry: Dictionary in fields.duplicate():
		if world.hp <= 0 or not is_same(entry.map, world.field_map) or world.player.global_position.distance_to(entry.at) > float(entry.field.erase):
			fields.erase(entry)
			continue
		entry.age += delta
		while int(entry.hits) < int(entry.field.hits) and float(entry.age) >= float(entry.field.interval) * int(entry.hits):
			entry.hits += 1
			_hit(entry)
		if float(entry.age) >= float(entry.field.duration): fields.erase(entry)

func _hit(entry: Dictionary) -> void:
	var world: Node = service.world
	var hit: Dictionary = entry.field.hit
	var power: int = int(hit.base)
	for _die: int in int(hit.number): power += world.rng.randi_range(1, maxi(1, int(hit.sides)))
	var skill: Dictionary = {"id":str(entry.skill.id), "name":str(entry.skill.get("name", "")), "power":power, "attack_type":"melee", "element":"physical", "shape":"area"}
	# Same reach, target limit and sight rule as the skill's own area.
	var near: Array[TwilightMonster] = []
	for child: Node in world.monsters_root.get_children():
		if not child is TwilightMonster or child.dead or child.is_queued_for_deletion(): continue
		if child.global_position.distance_to(entry.at) <= float(entry.skill.radius) and service.Catalog.SOURCE523.target_allowed(entry.skill, child) \
				and world._has_line_of_sight_world(entry.at, child.global_position): near.append(child)
	near.sort_custom(func(a: TwilightMonster, b: TwilightMonster) -> bool: return a.global_position.distance_squared_to(entry.at) < b.global_position.distance_squared_to(entry.at))
	if near.size() > int(entry.skill.targets): near.resize(int(entry.skill.targets))
	# Like the skill's own hit, a field hit starts no other proc.
	service.proc_depth += 1
	for target: TwilightMonster in near:
		if not is_instance_valid(target) or target.dead: continue
		service.deal_damage(skill, target, Vector2.INF, true)
		weaken(target, hit.debuff)
	service.proc_depth -= 1
