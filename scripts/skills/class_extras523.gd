extends "res://scripts/skills/class_extra_rows523.gd"
## What the original rows of a few 기사 / 광전사 / 뇌신 actives add to the
## child spells player_skills523 already runs. Data and rows:
## data/skills/class_extras523.json (class_extra_rows523.gd). Read once, only
## looked up per cast.
var service_ref: WeakRef
var _charged: Dictionary = {}
var _charged_generation: int = -1
## How long the pressed quick slot was held, for the cast of that press only.
var held_seconds: float = 0.0

func configure(owner: RefCounted) -> void: service_ref = weakref(owner)

## One normal weapon attack: its own hit roll, then the usual damage stage. A
## miss stops the damage only. The debuff that follows shows the sprite (area
## flag: no second one here); a target the hit killed shows it itself, and the
## cast stops there, so the caster's own buffs of the chain run here.
func weapon_hit(record: Dictionary, child: Dictionary, target: TwilightMonster) -> void:
	if not is_instance_valid(target) or target.dead: return
	var service: RefCounted = service_ref.get_ref()
	var hit: Dictionary = {"id":str(record.id), "name":str(record.name), "power":0, "attack_type":str(child.kind), "shape":"single", "source523_weapon_attack":true}
	if service.world.rng.randf() >= service.hit_chance(hit, target):
		target.show_miss()
		service.log_multi_hit(hit, target, 0, false, true)
		return
	service.deal_damage(hit, target, Vector2.INF, true)
	if not target.dead: return
	service._emit_verified_source_effect(record, "success", target.combat_hit_position())
	var rest: Dictionary = child.get("next", {})
	while not rest.is_empty():
		if str(rest.get("effect", "")) == "self_buff": service.approx_cast_child(str(record.id), rest, null)
		rest = rest.get("next", {})

## Seconds a quick slot is held for this skill's charged cast; 0 = no charge.
func charge_seconds(id: String) -> float:
	var charge: Dictionary = entry(id).get("charge", {})
	if charge.is_empty(): return 0.0
	var catalog: RefCounted = service_ref.get_ref().catalog
	# Without the original pack the record runs no child spells.
	if int(catalog.learned.get(id, 0)) <= 0 or not catalog.by_id.get(id, {}).has("approx_child"): return 0.0
	return float(charge.step)

## 라그나로크 held for its step: the charge's follow-up spell (a move to the
## target, then 107433) after the spells of the ordinary cast.
func charge(skill: Dictionary) -> void:
	var held: float = held_seconds
	held_seconds = 0.0
	if held <= 0.0 or not skill.has("approx_child"): return
	var step: float = charge_seconds(str(skill.id))
	if step <= 0.0 or held < step: return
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
	if generation != _charged_generation: _charged.clear(); _charged_generation = generation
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
	service.event_counts["class_extras:regen"] = int(service.event_counts.get("class_extras:regen", 0)) + 1

## 팬텀 블레이드: ForceFixTarget (and LimitMaxAttackRange) of the debuff that
## just landed, for as long as its control status lasts on the target (a longer
## one of another skill does not lengthen it).
static func on_debuff(child: Dictionary, target: TwilightMonster) -> void:
	var taunt: Dictionary = data().taunts.get(str(int(child.get("buff_id", 0))), {})
	if taunt.is_empty() or not is_instance_valid(target) or target.dead: return
	var left: float = float(target.get(str(child.get("status", "")) + "_remaining"))
	target.apply_taunt(minf(left, float(child.duration[1])), int(taunt.get("reach", 0)))
