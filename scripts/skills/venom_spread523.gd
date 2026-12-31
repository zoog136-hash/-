extends RefCounted
## 베놈 마스터리(데스티니) ON 103761 (BuffClass 68511): the poison 66271 also lays
## 66301 (BuffClass 68531, 1 s); when that runs out, or its target dies, 66281
## poisons the monsters within 2 cells of it: "대상 주변 2칸 범위 내 NPC 대상에게
## 중독 효과 확산". 66281 has no follow-up, so it does not go on from them.
## 추정: the poison is the one of the skill itself (the rows hold no damage of
## 66281 without a card stage); its chance and time are its own rows.
const MASTERY: String = "lmref_91c2505f87247504"
const DESTINY: String = "lmref_5a981b54f9671b9d"
const SPREAD: int = 66281
const CARRIER: int = 66301
const CELL: float = 48.0
const MOST: int = 16 # targets waiting at once
var _service: WeakRef
var _waiting: Array[Dictionary] = []

func _init(service: Object) -> void: _service = weakref(service)
func clear() -> void: _waiting.clear()
func waits() -> bool: return not _waiting.is_empty()

## The skill's poison just landed on `target`.
func landed(skill: Dictionary, target: TwilightMonster) -> void:
	var service: Object = _service.get_ref()
	if str(skill.get("id", "")) != MASTERY or not bool(service.toggles.get(DESTINY, false)) or int(service.catalog.learned.get(DESTINY, 0)) <= 0 or _waiting.size() >= MOST: return
	if _waiting.any(func(entry: Dictionary) -> bool: return entry.target.get_ref() == target): return
	var rows: Object = service.catalog.source523
	var seconds: float = float(rows._spell_value(CARRIER, "SpellDebuffMaxDuration"))
	if seconds <= 0.0: return
	var poison: Dictionary = skill.duplicate()
	poison.merge(rows.level_rows(SPREAD), true)
	poison.merge({"status_chance":float(rows._spell_value(SPREAD, "SpellHitProbabilityBase")) / 1000000.0,
		"duration_bounds":[float(rows._spell_value(SPREAD, "SpellDebuffMinDuration")), float(rows._spell_value(SPREAD, "SpellDebuffMaxDuration"))],
		"source523_effect_row":service._effect_row(SPREAD)}, true)
	_waiting.append({"target":weakref(target), "life_id":target.life_id, "at":target.global_position, "left":seconds, "skill":poison, "map":service.world.field_map})

func tick(delta: float) -> void:
	var world: Node = _service.get_ref().world
	for index: int in range(_waiting.size() - 1, -1, -1):
		var entry: Dictionary = _waiting[index]
		if world.hp <= 0 or not is_same(entry.map, world.field_map):
			_waiting.remove_at(index)
			continue
		var target: TwilightMonster = entry.target.get_ref() as TwilightMonster
		var lives: bool = is_instance_valid(target) and not target.dead and target.life_id == int(entry.life_id)
		if lives: entry.at = target.global_position
		entry.left = float(entry.left) - delta
		if lives and float(entry.left) > 0.0: continue
		_waiting.remove_at(index)
		_spread(entry, target if lives else null)

func _spread(entry: Dictionary, from: TwilightMonster) -> void:
	var service: Object = _service.get_ref()
	var world: Node = service.world
	var reach: float = float(service._effect_row(SPREAD).get("TargetAreaRadius", 0)) * CELL
	for child: Node in world.monsters_root.get_children():
		if not child is TwilightMonster or child == from or child.dead or child.is_queued_for_deletion() or bool(child.get_meta("is_player_combatant", false)): continue
		if child.global_position.distance_squared_to(entry.at) > reach * reach or child.poison_remaining > 0.0: continue
		if not service.status.apply(entry.skill, child, world): continue
		service.event_counts["venom_spread523"] = int(service.event_counts.get("venom_spread523", 0)) + 1
		service.show_row_effect(service._effect_row(SPREAD), child.combat_hit_position(), ["effect"])
