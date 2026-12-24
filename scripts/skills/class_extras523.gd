extends RefCounted
## What the original rows of a few 기사 / 광전사 / 뇌신 actives add to the
## child spells player_skills523 already runs. Data and rows:
## data/skills/class_extras523.json. Read once, only looked up per cast.
const PATH := "res://data/skills/class_extras523.json"
static var _data: Dictionary = {}
var service_ref: WeakRef
var _charged: Dictionary = {}
var _charged_generation: int = -1
## How long the pressed quick slot was held, for the cast of that press only.
var held_seconds: float = 0.0

static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary and parsed.get("schema") == 1 else {"skills":{}, "taunts":{}}
	return _data

static func entry(id: String) -> Dictionary: return data().skills.get(id, {})

func configure(owner: RefCounted) -> void: service_ref = weakref(owner)

## 플링: the weapon hit of the spell's own AmmoClassID, before its child spells.
static func with_weapon_hit(id: String, child: Dictionary) -> Dictionary:
	var hit: Dictionary = entry(id).get("weapon_hit", {})
	if hit.is_empty(): return child
	return {"spell_id":int(hit.spell), "name":str(child.get("name", "")), "effect":"weapon_hit", "kind":str(hit.attack_type), "next":child}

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

static func described(id: String, summary: String) -> String:
	var own: Dictionary = entry(id)
	if own.has("weapon_hit"): summary += " · 무기 피해 1회"
	if own.has("self_regen"): summary += " · 자신의 HP %d 회복" % (int(own.self_regen.hp) * int(own.self_regen.seconds))
	if own.has("charge"): summary += " · 퀵슬롯을 %.1f초 이상 눌렀다 떼면 뇌제강림 발동" % float(own.charge.step)
	return summary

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
