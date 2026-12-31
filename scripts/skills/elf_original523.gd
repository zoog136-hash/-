extends RefCounted
## 요정 skills on their original rows (user decision 2026-12-22): the values and
## row IDs are in data/skills/elf_original523.json.
##  - 네이쳐스 블레싱 may leave 워터 라이프, which doubles the next healing spell;
##  - 엘리멘탈 큐어's 페어리 퀸 (HP 15 % or less, or 엘리멘탈 마스터);
##  - 아쿠아 애로우 heals by the bow's attack;
##  - 엘리멘탈 가디언's attacks, spirit magic and stun.
const PATH := "res://data/skills/elf_original523.json"
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const ITEM_OPTIONS = preload("res://scripts/item_options.gd")
const NATURE := "lmref_45510acb4ca3620c"
const CURE := "lmref_59ea5986590d805d"
const AQUA := "lmref_681e5733fb0baaf8"
const GUARDIAN := "lmref_c4d92d7699d410cd"
const STUN := "lmref_abb46932647df2be"
const CELL := 48.0

var service: RefCounted:
	get: return _owner.get_ref() if _owner != null else null
var world: Node
var _owner: WeakRef
var _children: Dictionary = {}
var _children_of: RefCounted # the rows they were read from (an enhancement stage has its own)

static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty(): _data = JSON.parse_string(FileAccess.get_file_as_string(PATH)).skills
	return _data

func configure(owner: RefCounted) -> void:
	_owner = weakref(owner)
	world = owner.world

static func install(catalog) -> void:
	for id: String in data():
		if catalog.by_id.has(id): dress(catalog.by_id[id])

static func dress(record: Dictionary) -> void:
	var entry: Dictionary = data().get(str(record.get("id", "")), {})
	if entry.is_empty() or not (bool(record.get("local_design", false)) or bool(record.get("reference_approx523", false))): return
	for field: String in entry.get("drop", []): record.erase(field)
	record.merge(entry.get("set", {}).duplicate(true), true)
	if entry.has("weapon_types"): record["approx_weapon_types"] = entry.weapon_types.map(func(type: float) -> int: return int(type))
	if entry.has("summary"):
		record["desc"] = str(entry.summary)
		record["runtime_desc"] = record.desc
	if entry.has("note"): # after the amount; skill_catalog adds it again when the rows write that anew
		record["heal_note"] = str(entry.note)
		for field: String in ["desc", "runtime_desc"]: record[field] = (str(record.get(field, "")) + " " + str(entry.note)).strip_edges()
	if record.has("design_provenance"):
		for field: String in entry.get("set", {}).keys() + ["local_kind"]:
			record.design_provenance[field] = {"value":record.get(field), "status":"original523", "basis":str(entry.rows)}

## 워터 라이프 is not IsImmuneToDead.
func clear() -> void:
	if world != null and world.hp <= 0: _take_water_life()

# --- healing ---------------------------------------------------------------

func _water_life_name() -> String: return str(data()[NATURE].name)

func _take_water_life() -> float:
	var buff: Variant = world.active_skill_buffs.get(_water_life_name())
	if not buff is Dictionary or not buff.has("heal_scale"): return 1.0
	world.active_skill_buffs.erase(_water_life_name())
	return float(buff.heal_scale)

## The amount of a healing spell the character casts: 워터 라이프 doubles it and
## ends (IsEraseOnHealed). A proc, a potion or a spell that only cures never asks.
func healing(amount: int) -> int:
	return int(amount * _take_water_life()) if amount > 0 else amount

func after_heal(skill: Dictionary) -> void:
	if str(skill.get("id", "")) != NATURE: return
	show(int(data()[NATURE].healed), "success", world.player.global_position)
	var rule: Dictionary = data()[NATURE].water_life
	if world.rng.randf() >= float(rule.chance): return
	# Kept under the skill's own name: its icon, and it survives a reload.
	world.active_skill_buffs[_water_life_name()] = {"remaining":float(rule.seconds), "skill_id":NATURE, "skill_stats":{}, "stealth":false, "break_on_damage":false,
		"break_on_attack":false, "drain_mp_percent":0.0, "speed":1.0, "heal_scale":float(rule.scale)}
	show(int(rule.spell), "effect", world.player.global_position)

## Before the cast is paid: HP as it is now decides 엘리멘탈 큐어's 페어리 퀸.
func prepare_cast(skill: Dictionary) -> void:
	if str(skill.get("id", "")) != CURE: return
	var rule: Dictionary = data()[CURE].queen
	var master: bool = service.catalog.enabled(service.catalog.by_id.get(str(rule.master), {"runtime_blocked":true}))
	if master: skill["cooldown"] = minf(float(skill.get("cooldown", 0)), float(rule.master_cooldown)) # only shortens
	elif world.hp * 100 > world._effective_max_hp() * int(rule.hp_percent): return
	skill["statuses"] = rule.statuses.duplicate()
	var row: Dictionary = _row(int(rule.master_effect if master else rule.effect))
	if not row.is_empty(): skill["source523_effect_row"] = row

func aqua_amount() -> int:
	var maximum: int = ITEM_OPTIONS.weapon_size_damage(world._equipped_weapon_record(), false)
	return maxi(1, int((world._ranged_normal_damage_stat() + (world.rng.randi_range(1, maximum) if maximum > 0 else 0)) * float(data()[AQUA].weapon_share)))

# --- 엘리멘탈 가디언 ----------------------------------------------------------

## The guardian's next attack on `enemy` ({} while none can be used): one of the
## usable NpcAttack rows by its Prob; the chosen row waits its FixedDelayTime.
func guardian_attack(enemy: TwilightMonster, from: Vector2) -> Dictionary:
	var rule: Dictionary = data()[GUARDIAN].guardian
	var waits: Dictionary = service.local_runtime.cooldowns
	var distance: float = from.distance_to(enemy.global_position) / CELL
	var choices: Array = []
	for kind: String in ["spirit", "ranged"]:
		if distance <= float(rule[kind].cells) and not waits.has("guardian:" + kind) and (kind != "spirit" or not spirit_magic().is_empty()):
			choices.append({"kind":kind, "weight":rule[kind].weight, "reuse":rule[kind].reuse, "motion":rule[kind].motion})
	if distance <= float(rule.melee_cells): choices.append_array(_guardian_level(rule).melee)
	var total: int = 0
	for choice: Dictionary in choices: total += int(choice.weight)
	if total <= 0: return {}
	var roll: int = world.rng.randi_range(1, total)
	for choice: Dictionary in choices:
		roll -= int(choice.weight)
		if roll > 0: continue
		if choice.has("kind"): waits["guardian:" + str(choice.kind)] = float(choice.reuse)
		return choice
	return {}

## 45232 keeps the aura 59582 on while the guardian stands.
func guardian_aura() -> void:
	var buff: Dictionary = world.active_skill_buffs[str(data()[GUARDIAN].name)]
	if buff.skill_stats.is_empty(): buff["skill_stats"] = data()[GUARDIAN].guardian.aura.duplicate()

func _guardian_level(rule: Dictionary) -> Dictionary:
	var result: Dictionary = rule.levels[0]
	for row: Dictionary in rule.levels:
		if int(world.level) >= int(row.level): result = row
	return result

## The guardian's own row of the learned spirit magic of the chosen element
## (RequiredOwnerSpellClassID, RequiredOwnerMasterSpellGroupID), {} without one.
func spirit_magic() -> Dictionary:
	var spells: Dictionary = data()[GUARDIAN].guardian.spirit.spells
	for learned: String in spells:
		var id: String = service.catalog.source523.record_for_spell(int(learned))
		if id.is_empty() or not service.catalog.enabled(service.catalog.by_id.get(id, {"runtime_blocked":true})): continue
		var child: Dictionary = _child(int(spells[learned]))
		if not child.has("reason"): return {"magic":child, "owner":id}
	return {}

func guardian_strike(skill: Dictionary, primary: TwilightMonster, attack: Dictionary) -> void:
	var rule: Dictionary = data()[GUARDIAN].guardian
	var kind: String = str(attack.get("kind", "melee" if attack.has("base") else "ranged"))
	if kind == "spirit":
		var magic: Dictionary = spirit_magic()
		if not magic.is_empty() and world.rng.randf() < service.Status.row_chance(service.catalog.source523.level_rows(int(rule.spirit.spell)), float(rule.spirit.chance), primary, world): service.approx_cast_child(str(magic.owner), magic.magic, primary)
	elif kind == "ranged":
		var ranged: Dictionary = rule.ranged
		var area: Dictionary = {"id":GUARDIAN, "shape":"area", "radius":float(skill.radius), "targets":int(skill.targets)}
		show(int(ranged.spell), "effect", primary.combat_hit_position())
		for enemy: TwilightMonster in service.targets(area, primary): _guardian_hit(enemy, ranged)
	else: _guardian_hit(primary, {"base":attack.base, "dice":10, "sides":10})

func _guardian_hit(enemy: TwilightMonster, roll: Dictionary) -> void:
	var amount: int = int(roll.base)
	for _die: int in int(roll.dice): amount += world.rng.randi_range(1, int(roll.sides))
	enemy.take_damage(service.target_damage(maxi(1, amount - enemy.defense_value), enemy), false, "local_skill:" + GUARDIAN)
	service.event_counts[GUARDIAN] = int(service.event_counts.get(GUARDIAN, 0)) + 1

## 엘리멘탈 스턴 did not land: the guardian stuns the same target at once.
func after_failed_status(skill: Dictionary, target: TwilightMonster) -> void:
	if str(skill.get("id", "")) != STUN or not service.summons.active(GUARDIAN) or not is_instance_valid(target) or target.dead: return
	var rule: Dictionary = data()[GUARDIAN].guardian.stun
	var waits: Dictionary = service.local_runtime.cooldowns
	if waits.has("guardian:stun"): return
	var child: Dictionary = _child(int(rule.spell))
	if child.has("reason"): return
	waits["guardian:stun"] = float(rule.reuse)
	service.triggered_fx += 1
	show(int(rule.spell), "cast", service.summons.actor.global_position)
	service.run_chain(GUARDIAN, child, target) # shows 119862's own row on the target
	service.triggered_fx -= 1

# --- rows ------------------------------------------------------------------

func _row(spell: int) -> Dictionary:
	return {} if ROWS.not_installed() else ROWS.row("SpellClass", spell)

func _child(spell: int) -> Dictionary:
	if ROWS.not_installed(): return {"reason":"no rows"}
	if not is_same(_children_of, service.catalog.source523):
		_children_of = service.catalog.source523
		_children.clear()
	if not _children.has(spell): _children[spell] = _children_of.approx_child_spell(spell, 2)
	return _children[spell]

func show(spell: int, stage: String, point: Vector2) -> void:
	if service._triggered_fx_hidden(): return
	var row: Dictionary = _row(spell)
	if row.is_empty() or not world.player.original_source_preview.notify_current_source_spell_event(row, stage, point, world.player.motion.facing8): return
	var key: String = "row_effect:%d:%s" % [spell, stage]
	service.event_counts[key] = int(service.event_counts.get(key, 0)) + 1
