extends "res://scripts/skills/class_extra_rows523.gd"
## What the original rows of a few 기사 / 광전사 / 뇌신 actives add to the
## child spells player_skills523 already runs. Data and rows:
## data/skills/class_extras523.json (class_extra_rows523.gd). Read once, only
## looked up per cast.
var service_ref: WeakRef
var _charged: Dictionary = {}
var _charged_generation: int = -1
var _charged_of: RefCounted # the rows they were read from
## How long the pressed quick slot was held, for the cast of that press only.
var held_seconds: float = 0.0

func configure(owner: RefCounted) -> void: service_ref = weakref(owner)

## One normal weapon attack: its own hit roll, then the usual damage stage. A
## miss stops the damage only. The debuff that follows shows the sprite (area
## flag: no second one here); a target the hit killed shows it itself. The
## caster's own buffs of the chain follow either way (skill_service.run_chain).
func weapon_hit(record: Dictionary, child: Dictionary, target: TwilightMonster) -> void:
	if not is_instance_valid(target) or target.dead: return
	var service: RefCounted = service_ref.get_ref()
	var hit: Dictionary = {"id":str(record.id), "name":str(record.name), "power":0, "attack_type":str(child.kind), "shape":"single", "source523_weapon_attack":true}
	if service.world.rng.randf() >= service.hit_chance(hit, target):
		target.show_miss()
		service.log_multi_hit(hit, target, 0, false, true)
		return
	service.deal_damage(hit, target, Vector2.INF, true)
	if target.dead: service._emit_verified_source_effect(record, "success", target.combat_hit_position())

## 골든 플레이트 73102 (ChargeID 92 -> ChargeBonus 192, ChargeEffectBonus of
## trigger 11): "스킬 차징 시 스킬 범위 및 대상 인원, 대미지 및 스턴 적중률 증가".
## 추정: SpellTargetAreaRadius 4 is the new radius (3 cells without a charge),
## the sample count adds to its own 4, DamageScale takes the whole hit before the
## target's reductions; the resistances of trigger 1 count from the reached step
## until the finger is let go, at most FinalStepMaxStepTime. SpellEffectSpriteID
## 23820 is shown in place of the row's own 23816.
const PLATE: int = 73102
var _plate_rows: Dictionary = {}
var _plate_generation: int = -1
func plate_charge() -> Dictionary:
	var source523 = service_ref.get_ref().catalog.source523
	if source523 == null: return {}
	var rows = source523.SOURCE_ROWS
	if _plate_generation == rows.cache_generation(): return _plate_rows
	_plate_generation = rows.cache_generation()
	_plate_rows = {}
	for step: Dictionary in rows.related("ChargeBonus", "ChargeID", source523._spell_value(PLATE, "ChargeID")):
		if int(step.Step) != 1: continue
		_plate_rows = {"step":float(step.Time) / 1000.0, "scale":1.0, "ignore":0.0, "more":0, "cells":0, "guard":{}, "guard_ms":int(step.FinalStepMaxStepTime)}
		for link: Dictionary in rows.related("ChargeEffectBonus", "ChargeBonusID", int(step.ID)):
			if int(link.TargetSpellClassID) != PLATE: continue
			var bonus: Dictionary = rows.row("Bonus", int(link.BonusID))
			var type: String = str(rows.row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name", ""))
			if int(link.ChargeTriggerType) == 1 and type == "SpecialResistance" and GUARD_STATS.has(int(bonus.BonusApplicationTargetID)):
				_plate_rows.guard[GUARD_STATS[int(bonus.BonusApplicationTargetID)]] = float(bonus.Value) / 10000.0
			if int(link.ChargeTriggerType) != 11: continue
			match type:
				"SpellEffectSpriteID": _plate_rows["picture"] = bonus
				"DamageScale": _plate_rows.scale = float(bonus.Value) / 1000000.0
				"IgnoreSpecialResistance": _plate_rows.ignore = float(bonus.Value) / 10000.0
				"SampleTargetMaxCount": _plate_rows.more = int(bonus.Value)
				"SpellTargetAreaRadius": _plate_rows.cells = int(bonus.Value)
	return _plate_rows

## SpecialResistanceType -> skill stat.
const GUARD_STATS: Dictionary = {6:"stunResistance", 8:"fearResistance"}
## What the charged slot gives while it is still held; empty otherwise.
var guard: Dictionary = {}
var _guard_ends: int = 0
var _guard_of: String = ""
## The quick slot of this skill reached its step ("" = the press is over).
func hold_charge(id: String) -> void:
	_guard_of = id
	guard = plate_charge().get("guard", {}) if _is_plate(id) else {}
	if not guard.is_empty(): _guard_ends = Time.get_ticks_msec() + int(_plate_rows.guard_ms)

func guard_stat(key: String) -> float:
	if Time.get_ticks_msec() >= _guard_ends: guard = {}
	return float(guard[key]) if guard.has(key) and _can_cast(_guard_of) else 0.0

## Nothing is charged while letting go would cast nothing: the reuse, the MP and
## stones, the weapon. Asked when a resistance is read, not each frame.
func _can_cast(id: String) -> bool:
	var service: RefCounted = service_ref.get_ref()
	var record: Dictionary = service.catalog.by_id.get(id, {})
	if record.is_empty() or not service.catalog.owned(record): return false
	var skill: Dictionary = service.catalog._resolved_reference(record)
	return service.catalog.enabled(skill) and float(service.world.skill_cooldowns.get(str(skill.name), 0)) <= 0.0 and not service._disabled_for(skill) and service.cost_reason(skill).is_empty()

## Seconds a quick slot stays charged under the finger: its step and then
## FinalStepMaxStepTime. 0 = no charge.
## (라그나로크's basis in class_extras523.json still names the former 2 s: that file
## is a seed input, to be corrected with the next change of its rows.)
func charge_limit(id: String) -> float:
	var step: float = charge_seconds(id)
	if step <= 0.0: return 0.0
	if _is_plate(id): return step + float(plate_charge().guard_ms) / 1000.0
	var rows: Array = service_ref.get_ref().catalog.source523.SOURCE_ROWS.related("ChargeBonus", "ChargeID", int(entry(id).charge.charge_id))
	return step + rows.reduce(func(most: float, row: Dictionary) -> float: return maxf(most, float(row.FinalStepMaxStepTime)), 0.0) / 1000.0

func _is_plate(id: String) -> bool:
	var source523 = service_ref.get_ref().catalog.source523
	return source523 != null and not id.is_empty() and source523.record_for_spell(PLATE) == id

func _charge_plate(skill: Dictionary) -> void:
	var charge: Dictionary = plate_charge()
	skill["radius"] = maxf(float(skill.get("radius", 0)), float(charge.cells) * 48.0)
	skill["targets"] = int(skill.get("targets", 0)) + int(charge.more)
	if charge.has("picture"): skill["charge_picture523"] = charge.picture
	skill["approx_child"] = skill.approx_child.duplicate(true)
	var part: Dictionary = skill.approx_child
	while not part.is_empty():
		if str(part.get("effect", "")) == "damage": part["scale523"] = float(charge.scale)
		if str(part.get("resistance", "")) == "stun": part["resist_ignore"] = float(part.get("resist_ignore", 0)) + float(charge.ignore)
		part = part.get("next", {})
	skill["charged523"] = true

## Seconds a quick slot is held for this skill's charged cast; 0 = no charge.
func charge_seconds(id: String) -> float:
	var charge: Dictionary = entry(id).get("charge", {})
	if charge.is_empty() and _is_plate(id): charge = plate_charge()
	if charge.is_empty(): return 0.0
	var catalog: RefCounted = service_ref.get_ref().catalog
	# Without the original pack the record runs no child spells.
	if int(catalog.learned.get(id, 0)) <= 0 or not catalog.by_id.get(id, {}).has("approx_child"): return 0.0
	return float(charge.step)

## 골든 플레이트 held for its step: a wider and harder cast. 라그나로크: the charge's follow-up spell (a move to the
## target, then 107433) after the spells of the ordinary cast.
func charge(skill: Dictionary) -> void:
	var held: float = held_seconds
	held_seconds = 0.0
	if held <= 0.0 or not skill.has("approx_child"): return
	var step: float = charge_seconds(str(skill.id))
	if step <= 0.0 or held < step: return
	if _is_plate(str(skill.id)): _charge_plate(skill); return
	var follow: Dictionary = _follow_up(int(entry(str(skill.id)).charge.next_spell))
	if follow.is_empty(): return
	skill["approx_child"] = skill.approx_child.duplicate(true)
	var tail: Dictionary = skill.approx_child
	while tail.has("next"): tail = tail.next
	tail["next"] = follow
	skill["charged523"] = true

func _follow_up(spell: int) -> Dictionary:
	var source523 = service_ref.get_ref().catalog.source523
	var generation: int = source523.SOURCE_ROWS.cache_generation()
	if generation != _charged_generation or not is_same(_charged_of, source523): _charged.clear(); _charged_generation = generation; _charged_of = source523
	if not _charged.has(spell):
		var child: Dictionary = source523.approx_child_spell(spell, 2)
		if not child.has("reason"): child["dash"] = true
		_charged[spell] = {} if child.has("reason") else child
	return _charged[spell]

## 타이탄 스턴: the recovery of its own child spell, once the cast is paid.
func on_cast(skill: Dictionary) -> void:
	var regen: Dictionary = entry(str(skill.get("id", ""))).get("self_regen", {})
	if regen.is_empty() or not skill.has("approx_child"): return
	var service: RefCounted = service_ref.get_ref()
	var world: Node = service.world
	if world.hp <= 0: return
	world.hp = mini(world._effective_max_hp(), world.hp + int(regen.hp) * int(regen.seconds))
	# 타이탄 스턴: the recovery's own sprite and the stun's caster sprite.
	service.show_row_effect(service._effect_row(int(regen.spell)), world.player.global_position)
	service.show_row_effect(service._effect_row(int(skill.approx_child.get("effect_spell", skill.approx_child.spell_id))), world.player.global_position, ["cast"])
	service.event_counts["class_extras:regen"] = int(service.event_counts.get("class_extras:regen", 0)) + 1
