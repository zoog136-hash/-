extends RefCounted
## The active domination stone set ("권능", domination_stone_runtime.active_set)
## in combat. Original DominationStoneSetBonus rows of the set's grade:
##  - InvokeOption type 1: the set's spell at its own chance on a landed attack,
##    run by equipment_proc_spell523 (제니스 퀸, 시어, 뱀파이어 ... 그림 리퍼);
##  - InvokeOption type 58 Die_TriggerSpell (리치의 권능): a lethal hit leaves
##    Param2 HP, and GuaranteeMinimumHPValue holds it for SpellBuffDuration;
##  - the rows "지배 몬스터 대미지 증가/감소 +N%": N is in that original text only.
##    "지배 몬스터" = the monsters of the 지배의 탑 maps (추정: no table lists them).
## Nothing is read until three stones are worn; the rows are kept until the
## equipment records are rebuilt. Reuse times are world.skill_cooldowns.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PROC = preload("res://scripts/crafting/equipment_proc_spell523.gd")
const COMBAT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const COOLDOWN := "domination523|"
const GUARD := "domination523|guard"
const TOWER_MAP := "domination"
## The original Lands of the 지배의 탑: 정상 and 입구 (field maps are named by Land).
const TOWER_LANDS: Array[String] = ["m523_land_47223", "m523_land_47233"]
const MORE_DAMAGE := "지배 몬스터 대미지 증가"
const LESS_DAMAGE := "지배 몬스터 대미지 감소"
const DIE_TRIGGER := 58
const NONE := {"invokes":[], "death":[], "more":0, "less":0}

var fired: Array[Dictionary] = []
var _world: WeakRef
var _stamp: int = -1
var _rows: Dictionary = NONE

func configure(world: Object) -> void: _world = weakref(world)

func rows() -> Dictionary:
	var world: Object = _world.get_ref() if _world != null else null
	if world == null: return NONE
	world._all_equipped_records()
	if _stamp == world.equipment_record_rebuilds: return _rows
	_stamp = world.equipment_record_rebuilds
	_rows = _read(world)
	return _rows

func _read(world: Object) -> Dictionary:
	var stones: RefCounted = world.domination_stones
	var first: Variant = world.equipped_items.get("domination_stone", {})
	if SOURCE.not_installed() or not first is Dictionary or first.is_empty() or "" in stones.state.slots: return NONE
	var active: Dictionary = stones.active_set()
	if not active.get("active", false): return NONE
	var out: Dictionary = NONE.duplicate(true)
	for entry: Dictionary in active.entries:
		if entry.type == "FixedDesc":
			if str(entry.text).begins_with(MORE_DAMAGE): out.more = str(entry.text).to_int()
			elif str(entry.text).begins_with(LESS_DAMAGE): out.less = str(entry.text).to_int()
		elif entry.type == "InvokeOption":
			var option: Dictionary = SOURCE.row("InvokeOption", int(entry.target))
			var row: Dictionary = {"option":option, "probability":int(entry.probability_raw), "bonus_id":int(entry.bonus_id)}
			if int(entry.invoke_type) == DIE_TRIGGER: out.death.append(row)
			elif int(entry.invoke_type) == 1 and not PROC.plan(int(entry.spell_id)).is_empty(): out.invokes.append(row)
	return out

func _in_tower(world: Object) -> bool:
	var map_id: String = str(world._kill_map_id())
	return map_id in TOWER_LANDS or map_id.begins_with(TOWER_MAP)

## Percent more damage to `target` (a monster of the 지배의 탑).
func damage_percent(target: Node) -> int:
	var more: int = int(rows().more)
	return more if more > 0 and not bool(target.get_meta("is_player_combatant", false)) and _in_tower(_world.get_ref()) else 0

## Percent less damage from a monster of the 지배의 탑.
func reduction_percent() -> int:
	var less: int = int(rows().less)
	return less if less > 0 and _in_tower(_world.get_ref()) else 0

## After a landed player attack (world trigger "on_hit").
func on_hit(target: TwilightMonster, attack_kind: String, main_target: bool, by_spell: bool) -> void:
	fired.clear()
	var invokes: Array = rows().invokes
	if invokes.is_empty(): return
	var world: Node = _world.get_ref()
	if world.original_skills == null or world.original_skills.equipment_source_depth > 0 or world.source_save_blocked or world.hp <= 0: return
	for entry: Dictionary in invokes:
		if not is_instance_valid(target) or target.dead: return
		var option: Dictionary = entry.option
		if not COMBAT.attack_matches(option, attack_kind) or bool(option.BySpellAttack) != by_spell or (option.get("Param4") == true and not main_target): continue
		var effect: Dictionary = PROC.plan(int(option.Param1))
		var cooldown: String = COOLDOWN + str(int(effect.id))
		if float(world.skill_cooldowns.get(cooldown, 0)) > 0: continue
		if PROC.targets_enemy(effect) and (not PROC.allowed(effect, target) or world._weapon_cell_distance(target) > maxi(1, int(effect.range))): continue
		if not COMBAT.roll(world, int(entry.probability)): continue
		world.skill_cooldowns[cooldown] = float(effect.cast_delay) / 1000.0
		world.original_skills.equipment_source_depth += 1
		var result: Dictionary = PROC.run(world, effect, target, {"source":"domination523", "row_id":int(entry.bonus_id), "option_id":int(option.ID)}, COOLDOWN)
		world.original_skills.equipment_source_depth -= 1
		result.merge({"option":int(option.ID), "spell":int(effect.id)})
		fired.append(result)
		world.hud.append_log("%s의 권능 · %s" % [effect.name, PROC.summary(result)])

## A lethal hit (hp 0): true when 리치의 권능 keeps the player alive. The world
## asks once at its death boundary, so every damage source is covered.
func prevent_death() -> bool:
	var death: Array = rows().death
	var world: Node = _world.get_ref() if _world != null else null
	if world == null: return false
	if float(world.skill_cooldowns.get(GUARD, 0)) > 0:
		world.hp = 1
		return true
	for entry: Dictionary in death:
		var id: int = int(entry.option.Param1)
		var spell: Dictionary = SOURCE.row("SpellClass", id)
		var seconds: int = 0; var held: int = 0
		for row: Dictionary in PROC.PROFILES._effects("SpellBonus", "SpellClassID", id):
			match str(row.type.get("Name", "")):
				"SpellBuffDuration": seconds = int(row.bonus.Value)
				"BuffClassID":
					for own: Dictionary in PROC.PROFILES._effects("BuffBonus", "BuffClassID", int(row.bonus.Value)):
						if own.type.get("Name") == "GuaranteeMinimumHPValue": held = int(own.bonus.Value)
		if seconds <= 0 or held != 1 or float(world.skill_cooldowns.get(COOLDOWN + str(id), 0)) > 0 or not COMBAT.roll(world, int(entry.probability)): continue
		world.skill_cooldowns[COOLDOWN + str(id)] = float(spell.CastDelay) / 1000.0
		world.skill_cooldowns[GUARD] = float(seconds)
		world.hp = maxi(1, int(entry.option.Param2))
		var name: String = PROC.label(str(spell.Name))
		world.hud.show_message("%s의 권능" % name)
		world.hud.append_log("%s의 권능 · %d초간 무적 상태" % [name, seconds])
		if world.option_awakening != null: world.option_awakening.combat.emit_spell(spell, world.player)
		return true
	return false
