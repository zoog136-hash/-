extends RefCounted
## Runs the original InvokeOption rows (source_invoke_rows523) of the learned
## passives and the active buffs: counters and evasion, spells cast when the
## player evades, is hit or would die, auras, extra attack terms, their sprites,
## and what those spells leave behind (delayed hits, plates, regeneration).
## The list is rebuilt only when learning, level, weapon or the buffs change.
## A cast's own spells run in skill_service.run_chain; an invoked spell only here.
const ROWS = preload("res://scripts/skills/source_invoke_rows523.gd")
## AttackType rows of a received attack; 72 MeleeMagic has no attack here.
const RECEIVED := {"melee":[0, 1, 52], "ranged":[0, 2, 62], "magic":[0, 3], "dark":[0, 3, 42]}
const COUNTER_KINDS: Array[String] = ["counter", "illusion"]
const MAX_QUEUED := 64
const PLAYERS_ONLY := 52

var owner_ref: WeakRef
var service: RefCounted:
	get: return owner_ref.get_ref() if owner_ref != null else null
var world: Node:
	get: return service.world
var reader: RefCounted:
	get: return service.catalog.source523.invoke_rows

var _by_kind: Dictionary = {}
var _kinds_of: Dictionary = {}
## Skill ID -> the strike an evasion opens on its slot (rows evade_stage).
var _evade_stages: Dictionary = {}
var _version: int = -1
## The lists of the buffs worn lately under one learning state, level and weapon:
## a proc's buff that comes and goes in a fight finds its list again.
var _lists: Dictionary = {}
var _lists_of: Array = []
var _chosen: Array = [] # _chosen_debuff of that state
const LISTS_KEPT := 16
## Lists made from the rows (test counter).
var list_builds: int = 0
var _upkeep: Dictionary = {}
## Options whose effect the running hit shows, and the hit's target.
var fired: Array[int] = []
var struck: Variant = null
var _queue: Array = []
var _plates: Array = []
var _regens: Dictionary = {}
var _auras: Dictionary = {}
var evade_left: int = 0
var evade_seconds: float = 0.0
var last_received: int = 0
var last_kind: String = "melee"
var _amplify_options: Dictionary = {}
var _node_auras: Dictionary = {}
var _step: String = ""

func configure(owner: RefCounted) -> void: owner_ref = weakref(owner)

func clear() -> void:
	fired.clear()
	struck = null
	_queue.clear()
	_plates.clear()
	_regens.clear()
	_auras.clear()
	evade_left = 0
	evade_seconds = 0.0
	contract = {}
	received_spell = {}

# --- the active options ---------------------------------------------------

func of(kind: String) -> Array:
	_refresh()
	return _by_kind.get(kind, [])

## One step of a hit (weapon roll, outgoing, after reduction, trigger; or
## received, answered): the inputs are checked at the first one only, or when a
## step runs by itself.
func begin(step: String, following: String) -> void:
	if step.is_empty() or _step != step: _refresh()
	_step = following

## The list as last checked, for the steps after begin() or of().
func peek(kind: String) -> Array: return _by_kind.get(kind, [])

## Whether the original rows of this active buff hold an option of `kind`, at
## any level and with any weapon: then its local stand-in never runs, also
## while the option itself waits for its weapon. After an of(), like peek().
func buff_has(id: String, kind: String) -> bool: return _kinds_of.get(id, {}).has(kind)

func _refresh() -> void:
	# hit_stats has the same inputs (learning, level, weapon, worn buffs) and is
	# read by the hit anyway: its rebuild is what makes this list again.
	service.hit_stats()
	if _version == service.hit_stats_version: return
	var known: int = _version
	_version = service.hit_stats_version
	var owner: RefCounted = service
	var catalog = owner.catalog
	var passive: Array = catalog.approx_invoke_list()
	var worn: Array = [] # skill id, whether it can be used, its BuffClass IDs
	for name: String in owner.world.active_skill_buffs:
		var buff: Dictionary = owner.world.active_skill_buffs[name]
		var id: String = str(buff.get("skill_id", ""))
		if id.is_empty(): continue
		var ids: Array = [int(buff.invoke_buff)] if buff.has("invoke_buff") else _skill_buffs(id, name)
		if ids.is_empty() and reader.unlinked_invokes(id).is_empty(): continue
		# A cast buff waits while its skill cannot be used (weapon, level, prerequisite).
		worn.append([id, buff.has("invoke_buff") or catalog.enabled(catalog.record_for(id)), ids])
	var weapon: int = catalog.source_weapon_type_id()
	# The passives' own list is made with the stat index; the signature holds the
	# learned skills, the level and the weapon.
	var state: Array = [catalog.stat_rebuild_count, catalog.stat_signature, passive.size(), int(owner.world.level), weapon, owner.Catalog.SOURCE523.SOURCE_ROWS.cache_generation(), owner.runaway.key()]
	if known < 0 or state != _lists_of:
		_lists_of = state
		_lists.clear()
		_chosen = _chosen_debuff(weapon) + owner.runaway.options()
	if not _lists.has(worn):
		if _lists.size() >= LISTS_KEPT: _lists.clear()
		_lists[worn] = _make_lists(passive, worn, weapon)
	_kinds_of = _lists[worn][0]
	_by_kind = _lists[worn][1]
	_evade_stages = _lists[worn][2]

func _make_lists(passive: Array, worn: Array, weapon: int) -> Array:
	list_builds += 1
	var catalog = service.catalog
	var kinds_of: Dictionary = {}
	var evade_stages: Dictionary = {}
	var entries: Array = passive.duplicate()
	for row: Array in worn:
		for rows: Array in row[2].map(func(buff_id: int) -> Array: return reader.buff_invokes(buff_id)) + [reader.unlinked_invokes(row[0])]:
			for invoke: Dictionary in rows: kinds_of.get_or_add(row[0], {})[str(invoke.kind)] = true
			if not row[1]: continue
			for invoke: Dictionary in catalog.source523.approx_level_rows(rows, int(world.level), weapon, []): entries.append(invoke.merged({"skill_id":row[0]}))
		if row[1] and kinds_of.get(row[0], {}).has("evade_spell"):
			# The highest owned tier (current_spell stops at the first of 89142 and 56964).
			var own: int = int(catalog.source523.bindings.get("skills", {}).get(row[0], {}).get("spell_id", 0))
			var opened: Dictionary = reader.evade_stage(int(catalog.spell_swaps().get(own, own)))
			if not opened.is_empty(): evade_stages[row[0]] = opened
	entries.append_array(_switched_auras())
	entries.append_array(_chosen)
	# A non-overlap BuffGroup keeps its highest priority, buffs and passives together.
	var best: Dictionary = {}
	for invoke: Dictionary in entries:
		var group: Dictionary = invoke.get("group", {})
		if not group.is_empty() and not bool(group.overlap): best[int(group.id)] = maxi(int(best.get(int(group.id), 0)), int(group.priority))
	var by_kind: Dictionary = {}
	for invoke: Dictionary in entries:
		var group: Dictionary = invoke.get("group", {})
		if not group.is_empty() and not bool(group.overlap) and int(group.priority) < int(best[int(group.id)]): continue
		if not by_kind.has(str(invoke.kind)): by_kind[str(invoke.kind)] = []
		by_kind[str(invoke.kind)].append(invoke)
	# A skill with one option for PCs (TargetKind 52) and one for the others
	# keeps them apart; a lone PC option also hits monsters (decision 2026-11-16).
	var kinds: Dictionary = {}
	for invoke: Dictionary in by_kind.get("spell", []): kinds.get_or_add(str(invoke.skill_id), {})[int(invoke.target_kind) == PLAYERS_ONLY] = true
	for index: int in by_kind.get("spell", []).size():
		var invoke: Dictionary = by_kind.spell[index]
		if kinds[str(invoke.skill_id)].size() == 2: by_kind.spell[index] = invoke.merged({"against_player":int(invoke.target_kind) == PLAYERS_ONLY})
	return [kinds_of, by_kind, evade_stages]

## The debuff a 마법사 chose for 매직 마스터(에이션트) (skill window 디버프).
func _chosen_debuff(weapon: int) -> Array:
	var conversion: Variant = service.world.get("spell_group_conversion")
	if not conversion is RefCounted: return []
	var result: Array = []
	for buff_id: int in conversion.chosen_passive_buffs():
		for invoke: Dictionary in service.catalog.source523.approx_level_rows(reader.buff_invokes(buff_id), int(world.level), weapon, []):
			result.append(invoke.merged({"skill_id":service.catalog.source523.record_for_spell(conversion.MAGIC_MASTER)}))
	return result

## The auras of learned ON/OFF skills (original_procs523 "aura"). They are listed
## while OFF too, so a switch rebuilds nothing; _tick_switched asks for it.
func _switched_auras() -> Array:
	var result: Array = []
	var catalog = service.catalog
	for id: String in service.ORIGINAL_PROCS.data():
		var entry: Dictionary = service.ORIGINAL_PROCS.data()[id]
		if not entry.has("aura") or not catalog.owned(catalog.record_for(id)) or str(catalog.by_id[id].get("trigger", "")) != "aura": continue
		if not service.original_procs.switches_anyway(catalog.by_id[id]): continue # below its level again
		if not _node_auras.has(id): _node_auras[id] = _node_aura(int(entry.aura))
		var aura: Dictionary = _node_auras[id]
		if aura.is_empty(): continue
		aura = aura.merged({"skill_id":id, "switched":true})
		# RequiredChangeCastGroupSpellClassID: the class's change row counts with
		# that skill learned only (세인트 크로스(디바인) 41611: 6 s → 4 s).
		if aura.has("changed") and service.progression._owns(str(aura.changed.learned)):
			aura.reuse = catalog.source523.source_cast_timing({"row":{"CastDelay":int(aura.reuse * 1000.0)}, "cast_groups":aura.changed.groups}, str(world.job_class)).delay_ms / 1000.0
		result.append(aura)
	return result

## The Aura_Spell of an ON buff whose spell only runs a composition node
## (세인트 크로스 14142 → 118154 → node 874, not in the tables): how often it
## comes, how far it looks and which class change row shortens it are its own
## rows; what lands stays the host record's. In a siege it has no target at all
## (SiegeTargetKind 434 NoOne; the switch 118064 is CannotUseSiegeZone too).
func _node_aura(option_id: int) -> Dictionary:
	var rows = service.Catalog.SOURCE523.SOURCE_ROWS
	var row: Dictionary = rows.row("SpellClass", int(ROWS.option_row(option_id).get("Param1", 0)))
	if row.is_empty(): return {}
	var result: Dictionary = {"kind":"aura", "option_id":option_id, "cast_spell":int(row.ID), "nodes":[], "reuse":float(row.CastDelay) / 1000.0, "cells":int(row.TargetAreaRadius)}
	result["no_siege"] = str(rows.row("TargetKind", int(row.SiegeTargetKindID)).get("Name", "")) == "NoOne"
	for entry: Dictionary in service.catalog.source523.spell_rows(int(row.ID)):
		if str(entry.type.get("Name", "")) != "RequiredChangeCastGroupSpellClassID": continue
		result["changed"] = {"learned":service.catalog.source523.record_for_spell(int(entry.bonus.Value)), "groups":rows.related("SpellChangeCastGroup", "SpellClassID", int(row.ID))}
	return result

## BuffClass IDs of a skill's own buff, after the owned tiers replaced the
## spell (99841 → 55494 → 55514). Skills run by original_procs523 have theirs.
func _skill_buffs(id: String, name: String) -> Array:
	var record: Dictionary = service.catalog.record_for(id)
	# Local toggles (슈팅 스타, 디그니티 ...) run their proc themselves.
	if str(record.get("name", "")) != name or str(record.get("mode", "")) not in ["buff", "counter", "stealth"] or service.ORIGINAL_PROCS.replaces(id): return []
	var spell: int = current_spell(id)
	return reader.caster_buffs(spell) if spell > 0 else []

func current_spell(id: String) -> int:
	var source = service.catalog.source523
	if source.profiles.is_empty() or service.Catalog.SOURCE523.SOURCE_ROWS.not_installed(): return 0
	var spell: int = int(source.bindings.get("skills", {}).get(id, {}).get("spell_id", 0))
	# Like transformed_effect, but a tier that is itself replaced comes first:
	# 그랜드 마스터: 카운터 replaces each of 99841, 55494 and 55514.
	var transforms: Dictionary = source.source_transforms(service.catalog.possible_owned_records())
	for _step: int in 8:
		if not transforms.has(spell): break
		var owned: Array = transforms.get(spell, []).filter(func(entry: Dictionary) -> bool: return service.progression._owns(str(entry.skill)))
		if owned.is_empty(): break
		var further: Array = owned.filter(func(entry: Dictionary) -> bool: return transforms.get(int(entry.to), []).any(func(next: Dictionary) -> bool: return service.progression._owns(str(next.skill))))
		spell = int((further if not further.is_empty() else owned)[0].to)
	return spell

## The option of a skill's own Attack_DamageScale* passive rows, for its
## sprites (브레이브 멘탈 10632); 0 for none.
func amplify_option(id: String) -> int:
	if not _amplify_options.has(id):
		_amplify_options[id] = 0
		var spell: int = int(service.catalog.source523.bindings.get("skills", {}).get(id, {}).get("spell_id", 0))
		if spell > 0 and not service.Catalog.SOURCE523.SOURCE_ROWS.not_installed():
			for buff: int in reader.caster_buffs(spell):
				for invoke: Dictionary in reader.buff_invokes(buff):
					if str(invoke.kind) == "amplify": _amplify_options[id] = int(invoke.option_id)
	return _amplify_options[id]

## The InvokeOptions the learned skills can show in a fight now, and the
## SpellClasses those cast: the passives' and those of every learned buff at
## this level and with this weapon, worn or not. "aimed": 리포스트's options, drawn
## towards the enemy.
func learned_pictures() -> Dictionary:
	var catalog = service.catalog
	var rows: Array = catalog.approx_invoke_list().duplicate()
	var weapon: int = catalog.source_weapon_type_id()
	for record: Dictionary in catalog.possible_owned_records():
		if not catalog.owned(record): continue
		for buff: int in _skill_buffs(str(record.id), str(record.get("name", ""))):
			rows.append_array(catalog.source523.approx_level_rows(reader.buff_invokes(buff), int(world.level), weapon, []))
	var options: Array[int] = []
	var spells: Array[int] = []
	for invoke: Dictionary in rows:
		for id: int in [int(invoke.get("option_id", 0)), int(invoke.get("critical", {}).get("option_id", 0)), int(invoke.get("success", {}).get("option_id", 0))]:
			if id > 0 and id not in options: options.append(id)
		for node: Dictionary in invoke.get("nodes", []) + invoke.get("success", {}).get("nodes", []):
			var spell: int = int(node.get("effect_spell", 0))
			if spell > 0 and spell not in spells: spells.append(spell)
	var riposte: RefCounted = service.local_runtime.riposte
	var aimed: Array[int] = []
	if riposte._ready_to_parry():
		for option: Array in riposte._options.values() + [[riposte._answer.get("option", 0)]]:
			if int(option[0]) > 0 and int(option[0]) not in aimed: aimed.append(int(option[0]))
	return {"options":options, "spells":spells, "aimed":aimed}

## What this skill's own buff costs per second, and the spell it ends with.
func upkeep(id: String, name: String) -> Dictionary:
	if service == null: return {} # Before the service has set this up.
	if str(service.catalog.record_for(id).get("name", "")) != name: return {}
	var spell: int = current_spell(id)
	if spell <= 0: return {}
	if not _upkeep.has(spell):
		_upkeep[spell] = {}
		for buff: int in reader.caster_buffs(spell):
			_upkeep[spell].merge(reader.upkeep(buff))
			var last: int = reader.expire_spell(buff)
			if last > 0: _upkeep[spell]["expire_spell"] = last
	return _upkeep[spell]

## A buff's time ran out (world._tick_skill_buffs), not when it was removed.
func buff_ran_out(buff: Dictionary) -> void:
	if not buff.has("expire_spell") or world.hp <= 0: return
	service.proc_depth += 1
	run(str(buff.skill_id), reader.nodes(int(buff.expire_spell)), null)
	service.proc_depth -= 1

# --- a contract with one enemy ----------------------------------------------

## 매직 미러 (SpellContract 44 → ContractDamageLink 14): for LifeDuration the
## marked enemy's damage is lowered by DamageReductionPercent and
## DamageSendPercent of it goes back, SendMinDamage to SendMaxDamage. 근사: what
## the two percents apply to is read from the field names; one at a time.
var contract: Dictionary = {}

func start_contract(skill: Dictionary, target: TwilightMonster) -> bool:
	var spell: int = int(service.catalog.source523.bindings.skills[str(skill.id)].spell_id)
	var rule: Dictionary = reader.contract(spell)
	if rule.is_empty() or world.rng.randf() >= service.Status.row_chance(service.catalog.source523.level_rows(spell), float(rule.chance), target, world): return false
	contract = rule.duplicate()
	contract.merge({"target":weakref(target), "life_id":target.life_id, "remaining":float(rule.seconds)})
	return true

func bound_to(target: TwilightMonster) -> bool: return not contract.is_empty() and contract.target.get_ref() == target and target.life_id == int(contract.life_id)

func contract_damage(attacker: TwilightMonster, amount: int) -> int:
	if amount <= 0 or attacker == null or not bound_to(attacker): return amount
	if not attacker.dead: attacker.take_damage(clampi(int(amount * float(contract.send)), int(contract.least), int(contract.most)), false, "skill_reflected")
	return amount - int(amount * float(contract.reduction))

## The received attack's SpellClass row; {} for an ordinary one.
var received_spell: Dictionary = {}
const COUNTER_MAGIC := "lmref_5c50edd01eb6541f"

## 카운터 매직 lets a spell marked IsPierceCounterMagic through, unspent.
func pierces_counter_magic(id: String) -> bool:
	if id != COUNTER_MAGIC or received_spell.get("IsPierceCounterMagic") != true: return false
	world.option_awakening.combat.emit_sprite(world.NATIVE_MANUAL_SCROLLS.COUNTER_MAGIC_PIERCE_SPRITE, world.player)
	return true

## Rows whose sprites a self recovery shows: the spell's own and those of the
## self spells it bundles (클리어 66431, 66692; 드래곤 포스 69163).
func recovery_rows(id: String) -> Array:
	var spell: int = current_spell(id)
	# 엘리멘탈 큐어 and 워터 라이프 (44942) show theirs when they come (elf_original523).
	if spell <= 0 or id == service.elf523.CURE: return []
	var life: int = int(service.ELF523.data()[service.ELF523.NATURE].water_life.spell)
	return reader.self_rows(spell).filter(func(row: Dictionary) -> bool: return int(row.ID) != life and service._row_has_original_effect(row))

# --- sprites ---------------------------------------------------------------

## The option's own sprites: Attacker… on the attacker, Target… on the one hit.
func show(option_id: int, attacker: Node2D, target: Node2D) -> void:
	var row: Dictionary = _shown_option(option_id)
	if row.is_empty() or world.get("option_awakening") == null or service._triggered_fx_hidden(true): return
	for field: String in ["AttackerEffectSpriteID", "TargetEffectSpriteID"]:
		var at: Node2D = attacker if field.begins_with("Attacker") else target
		if int(row.get(field, 0)) <= 0 or not is_instance_valid(at): continue
		world.option_awakening.combat.emit_option_effect(row, field, at)
		_note_shown(int(row[field]))
	# A sprite group plays its sprites in turn (룬 마스터리 17142: 26347, 26453).
	var group: int = int(row.get("AttackerEffectSpriteGroupID", 0))
	if group > 0 and is_instance_valid(attacker):
		var turn: int = int(service.reference_hit_counts.get("sprite_group:%d" % group, 0))
		service.reference_hit_counts["sprite_group:%d" % group] = turn + 1
		var preview: Variant = world.player.original_source_preview
		if preview.notify_current_source_invoke_effect(row, "AttackerEffectSpriteGroupID", attacker.global_position, world.player.motion.facing8, {"sprite_group_turn":turn}): _note_shown(-group)

## The option's row, read once (never written to): a counter shows it in the
## very hit it stops.
var _option_rows: Dictionary[int, Dictionary] = {}
var _option_rows_generation: int = -1
func _shown_option(option_id: int) -> Dictionary:
	var generation: int = service.Catalog.SOURCE523.SOURCE_ROWS.cache_generation()
	if generation != _option_rows_generation:
		_option_rows.clear()
		_option_rows_generation = generation
	if not _option_rows.has(option_id):
		var row: Dictionary = ROWS.option_row(option_id)
		if row.is_empty(): return row
		_option_rows[option_id] = row
	return _option_rows[option_id]

func _note_shown(sprite: int) -> void:
	var key: String = "invoke_effect:%d" % sprite
	service.event_counts[key] = int(service.event_counts.get(key, 0)) + 1

## The damage scales the hit really used, once it landed.
func show_fired(target: TwilightMonster) -> void:
	var options: Array[int] = fired
	fired = []
	for option: int in options: show(option, world.player, target)

func show_attack_sprites(attack: Dictionary) -> void:
	for invoke: Dictionary in peek("attack_sprite"):
		if service.approx_invoke_matches(invoke, attack): show(int(invoke.option_id), world.player, world.player)

# --- attack terms ----------------------------------------------------------

func _rolls(invoke: Dictionary) -> bool: return world.rng.randf() < clampf(float(invoke.get("chance", 0)), 0.0, 1.0)

func _stat(name: String) -> float: return service.stat("lfe") if name == "lfe" else float(world._effective_attribute(name))

func flat_damage(attack: Dictionary) -> int:
	var total: float = 0.0
	begin("outgoing", "after")
	for invoke: Dictionary in peek("flat_damage"):
		if service.approx_invoke_matches(invoke, attack) and _rolls(invoke): total += float(invoke.flat) + (_stat(str(invoke.scale_stat)) * float(invoke.per_stat) if invoke.has("scale_stat") else 0.0)
	return int(total)

## Attack_DamageScaleAfterReductionForStat (그림 리퍼 16653).
func stat_multiplier(attack: Dictionary) -> Array:
	var best: Array = [1.0, 0]
	for invoke: Dictionary in peek("amplify_stat"):
		if not service.approx_invoke_matches(invoke, attack) or (bool(invoke.main_target_only) and not bool(attack.get("main_target", true))): continue
		if int(invoke.cells) > 0 and is_instance_valid(struck) and world._weapon_cell_distance(struck) > int(invoke.cells): continue
		var value: float = float(invoke.multiplier) + _stat(str(invoke.scale_stat)) * float(invoke.per_stat)
		if _rolls(invoke) and value > float(best[0]): best = [value, int(invoke.option_id)]
	return best

## Normal attacks only, as weapon_damage (681, 741, 701: BySpellAttack false).
## Chance (of a million) learned passives add to a weapon's own option.
func reinforced() -> Dictionary:
	var result: Dictionary = {}
	begin("", "outgoing")
	for invoke: Dictionary in peek("reinforce"): result[int(invoke.target_option)] = {"raw":int(round(float(invoke.chance) * ROWS.MILLION)), "option_id":int(invoke.option_id)}
	return result

## The skill's weapon damage scale (더블 브레이크 701), one roll per attack.
func weapon_damage(damage: int, extra: int) -> int:
	for invoke: Dictionary in peek("weapon_scale"):
		if not _rolls(invoke): continue
		fired.append(int(invoke.option_id))
		return damage + int(round(float(damage + extra) * (float(invoke.multiplier) - 1.0)))
	return damage

## 이글 아이(스피릿) 13121 on 아쿠아 애로우: the scale of this heal.
func heal_scale() -> float:
	for invoke: Dictionary in of("heal_scale"):
		if not _rolls(invoke): continue
		var row: Dictionary = service.Catalog.SOURCE523.SOURCE_ROWS.row("SpellClass", int(invoke.success_spell))
		if not row.is_empty(): service.show_row_effect(row, world.player.global_position)
		return float(invoke.multiplier)
	return 1.0

# --- received attacks ------------------------------------------------------

func _received(invoke: Dictionary, attacker: TwilightMonster, kind: String) -> bool:
	return int(invoke.attack_type) in RECEIVED["dark" if kind == "magic" and attacker.attack_element == "dark" else kind]

## The counter option with the highest chance against this attack, {} for none.
## The rows give normal and spell attacks the same chance; one roll is made.
func best_counter(attacker: TwilightMonster, kind: String, missed: bool = false) -> Dictionary:
	var best: Dictionary = {}
	if not missed: begin("", "answer")
	for name: String in COUNTER_KINDS:
		for invoke: Dictionary in peek(name):
			if not _received(invoke, attacker, kind) or (missed and (not bool(invoke.get("on_evade", false)) or float(invoke.multiplier) <= 0.0)): continue
			if best.is_empty() or float(invoke.chance) > float(best.chance): best = invoke
	return best

## The next attacks an illusion lets pass (79232: two within 2 s).
func evades_next() -> bool:
	if evade_left <= 0 or evade_seconds <= 0.0: return false
	evade_left -= 1
	return true

## The counter's answer after its roll. False when its material is missing.
func answer(invoke: Dictionary, attacker: TwilightMonster) -> bool:
	if invoke.has("items") and not service.original_procs._pay(str(invoke.skill_id), invoke.items): return false
	service.counter_depth += 1
	show(int(invoke.option_id), attacker, world.player)
	if str(invoke.kind) == "illusion": run(str(invoke.skill_id), invoke.nodes, attacker)
	elif float(invoke.multiplier) > 0.0:
		var kind: String = "ranged" if world._current_attack_kind() == "ranged" else "melee"
		var multiplier: float = float(invoke.multiplier)
		if invoke.has("critical") and world.rng.randf() < float(invoke.critical.chance):
			multiplier *= float(invoke.critical.multiplier)
			show(int(invoke.critical.option_id), attacker, world.player)
		# 근사: a weapon attack is what the scale multiplies.
		var amount: int = int(float(service._roll_skill_damage({"source523_weapon_attack":true, "proc523":true, "attack_type":kind}, attacker).amount) * multiplier)
		amount = service.target_damage(maxi(1, amount), attacker, kind)
		attacker.take_damage(amount, false, "skill_counter")
		_count(invoke)
		service.event_counts["counter_damage:" + str(invoke.skill_id)] = amount
	else: _count(invoke)
	# Invoke_Successed: a further spell of a successful counter (드래곤 아머(임팩트) 2113).
	if invoke.has("success") and not invoke.success.nodes.is_empty() and world.rng.randf() < float(invoke.success.chance):
		show(int(invoke.success.option_id), attacker, world.player)
		run(str(invoke.skill_id), invoke.success.nodes, attacker)
	service.counter_depth -= 1
	return true

## The critical option of the skill that has just evaded this attack, when its
## chance holds, {} otherwise: 패링 15378 / 15488 (melee), 15428 / 15478 (ranged).
func critical_evasion(id: String, attacker: TwilightMonster, kind: String) -> Dictionary:
	for invoke: Dictionary in peek("evade_critical"):
		if str(invoke.skill_id) == id and _received(invoke, attacker, kind): return invoke if _rolls(invoke) else {}
	return {}

func _count(invoke: Dictionary) -> void:
	var key: String = "invoke:%d" % int(invoke.option_id)
	service.event_counts[key] = int(service.event_counts.get(key, 0)) + 1

## Evade_Spell, and the counters and Defence_Spell rows that also answer a miss.
func on_evaded(attacker: TwilightMonster, missed_kind: String) -> void:
	begin("answer" if missed_kind.is_empty() else "", "")
	if not missed_kind.is_empty() and is_instance_valid(attacker) and not attacker.dead:
		var counter: Dictionary = best_counter(attacker, missed_kind, true)
		if not counter.is_empty() and _rolls(counter): answer(counter, attacker)
	_cast_all("evade_spell", attacker, func(_invoke: Dictionary) -> bool: return true)
	_cast_all("defence_spell", attacker, func(invoke: Dictionary) -> bool: return bool(invoke.on_evade))
	if not _evade_stages.is_empty(): _open_evade_stages()

## 추정: the reuse (NextActivateCoolTime) runs from the evasion that opened it.
func _open_evade_stages() -> void:
	for id: String in _evade_stages:
		var stage: Dictionary = _evade_stages[id]
		var key: String = "evade_stage:%d" % int(stage.spell)
		if float(world.skill_cooldowns.get(key, 0)) > 0.0: continue
		world.skill_cooldowns[key] = float(stage.reuse)
		service._open_stage({"id":id}, int(stage.spell), [], ROWS.SOURCE_ROWS.row("SpellClass", int(stage.spell)).get("IsAuto") != true, float(stage.seconds))

func on_damaged(attacker: TwilightMonster) -> void:
	begin("answer", "")
	_cast_all("defence_spell", attacker, func(invoke: Dictionary) -> bool: return last_received >= int(invoke.minimum) and _received(invoke, attacker, last_kind) and (not bool(invoke.player_only) or bool(attacker.get_meta("is_player_combatant", false))))

func _cast_all(kind: String, target: TwilightMonster, allows: Callable) -> void:
	var tried: Dictionary = {}
	for invoke: Dictionary in peek(kind):
		var spell: int = int(invoke.cast_spell)
		if tried.has(spell) or not is_instance_valid(target) or not allows.call(invoke): continue
		tried[spell] = true
		if ready(invoke) and _rolls(invoke): cast(invoke, target)

## The invoked spell's CastDelay, shared by every option that casts it
## (버서커 114662: attack and defence).
func ready(invoke: Dictionary) -> bool: return float(world.skill_cooldowns.get("invoke_spell:%d" % int(invoke.cast_spell), 0)) <= 0.0

func cast(invoke: Dictionary, target: TwilightMonster) -> bool:
	if invoke.has("items") and not service.original_procs._pay(str(invoke.skill_id), invoke.items): return false
	if float(invoke.reuse) > 0.0: world.skill_cooldowns["invoke_spell:%d" % int(invoke.cast_spell)] = float(invoke.reuse)
	_count(invoke)
	show(int(invoke.option_id), world.player, target if str(invoke.kind) == "spell" else world.player)
	service.proc_depth += 1
	run(str(invoke.skill_id), invoke.nodes, target)
	service.proc_depth -= 1
	return true

## A lethal hit: the HP left, or -1 when nothing prevents it. One death runs all
## the options of the skill that prevents it (버닝 하트 113522, 115242).
func survives() -> int:
	var least: float = service.stat("minimumHp")
	if least > 0.0: return maxi(1, int(world._effective_max_hp() * least / 100.0))
	var left: int = -1
	var saved_by: String = ""
	for invoke: Dictionary in peek("die_spell"):
		if (left > 0 and str(invoke.skill_id) != saved_by) or not ready(invoke) or not _rolls(invoke) or not cast(invoke, null): continue
		saved_by = str(invoke.skill_id)
		left = maxi(left, int(invoke.left_hp))
	return left

# --- the spells ------------------------------------------------------------

func run(owner: String, nodes: Array, target: TwilightMonster) -> void:
	# As run_chain: the sprites wait until the last buff is on.
	var outer: bool = service._approx_effects_deferred
	service._approx_effects_deferred = true
	var shared: Dictionary = {}
	for node: Dictionary in nodes:
		if not service._child_allowed(node): continue
		if float(node.delay) > 0.0:
			if _queue.size() < MAX_QUEUED: _queue.append({"owner":owner, "node":node, "due":float(node.delay), "target":weakref(target), "life_id":target.life_id if is_instance_valid(target) else -1, "map":world.field_map})
		else: _execute(owner, node, target, shared)
	if not outer: service._flush_approx_target_effects()

func _execute(owner: String, node: Dictionary, target: TwilightMonster, shared: Dictionary = {}) -> void:
	match str(node.effect):
		"heal":
			service.heal({"id":owner, "mode":"proc", "_late_effect":true}, int(node.amount))
			_show_row(node)
		"regen":
			_regens[int(node.spell_id)] = {"node":node, "left":float(node.seconds), "clock":0.0}
			_show_row(node)
		"immortal":
			service.apply_buff({"id":owner, "name":str(service.catalog.record_for(owner).get("name", owner)) + " (불사)", "duration":float(node.seconds), "stats":{"invulnerable":1}, "mode":"approx_proc"})
			_show_row(node)
		"evade_next":
			evade_left = int(node.count)
			evade_seconds = float(node.seconds)
		"plate_heal": start_plate(owner, node, world.player.global_position)
		"runaway": service.runaway.start(int(node.spell_id))
		_:
			if node.has("plate"): start_plate(owner, node, world.player.global_position)
			else: _hit(owner, node, target, shared)

func _hit(owner: String, node: Dictionary, target: TwilightMonster, shared: Dictionary = {}) -> void:
	if str(node.effect) not in ["damage", "debuff"]:
		service.approx_cast_child(owner, node, target, shared)
		return
	for victim: TwilightMonster in victims(owner, node, target):
		if not is_instance_valid(victim) or victim.dead: continue
		service.approx_cast_child(owner, node, victim, shared)

func victims(owner: String, node: Dictionary, target: TwilightMonster) -> Array[TwilightMonster]:
	var result: Array[TwilightMonster] = []
	var alive: bool = is_instance_valid(target) and not target.dead
	if node.has("chain"):
		var count: int = int(node.chain.count)
		var bonus: int = 0
		for least: int in node.chain.lfe:
			if service.stat("lfe") >= least: bonus = maxi(bonus, int(node.chain.lfe[least]))
		var next: TwilightMonster = target if alive else null
		while next != null and result.size() < count + bonus:
			result.append(next)
			next = service.next_chain_target(next, result, float(node.chain.cells) * service.ORIGINAL_PROCS.CELL)
	elif not node.get("area", {}).is_empty():
		if str(node.area.shape) == "target_circle" and not is_instance_valid(target): return result
		var from: Vector2 = world.player.global_position
		var at: Vector2 = target.global_position if is_instance_valid(target) else from
		return service.original_procs._victims({"wave":node.area, "at":at, "direction":from.direction_to(at) if at != from else Vector2.RIGHT, "option":{"skill":service.catalog.record_for(owner)}}, target if alive else null)
	elif alive: result.append(target)
	return result

func _show_row(node: Dictionary) -> void:
	if node.has("effect_spell"): service.show_row_effect(service._effect_row(int(node.effect_spell)), world.player.global_position)

# --- what stays ------------------------------------------------------------

## SpellPlate: the effect at once and every interval while it lasts, around
## the caster (FollowCaster) or where it was cast. 근사: the first at 0 s.
func start_plate(owner: String, node: Dictionary, at: Vector2) -> void:
	if _plates.size() >= MAX_QUEUED: return
	_plates = _plates.filter(func(plate: Dictionary) -> bool: return int(plate.node.spell_id) != int(node.spell_id))
	var plate: Dictionary = {"owner":owner, "node":node, "at":at, "age":0.0, "done":0, "map":world.field_map}
	_show_row(node)
	_plates.append(plate)
	_pulse(plate)

## A cast area skill whose damage spell is a plate (하울 48551 → 114342): the
## cast is its first hit, these are the rest.
func repeat_cast(skill: Dictionary, direction: Vector2) -> void:
	var dice: Variant = skill.get("source_damage_dice")
	if not dice is Dictionary or service.Catalog.SOURCE523.SOURCE_ROWS.not_installed(): return
	var timed: Dictionary = reader.plate(int(dice.get("damage_spell_id", 0)))
	if timed.is_empty(): return
	_plates = _plates.filter(func(plate: Dictionary) -> bool: return str(plate.get("skill", {}).get("id", "")) != str(skill.id))
	_plates.append({"skill":skill, "direction":direction, "node":{"spell_id":int(dice.damage_spell_id), "plate":timed}, "age":0.0, "done":1, "map":world.field_map})

## The plates among a self buff's area children (우라칸 107203); their first hit
## is the cast's own. They end with the buff.
func repeat_area(owner: String, name: String, area: Dictionary) -> void:
	_plates = _plates.filter(func(plate: Dictionary) -> bool: return str(plate.get("buff", "")) != name)
	for node: Dictionary in area.nodes:
		if str(node.effect) != "damage": continue # 107823, 107843: urakan523
		var timed: Dictionary = reader.plate(int(node.get("effect_spell", node.spell_id)))
		if not timed.is_empty(): _plates.append({"owner":owner, "buff":name, "area":area, "effect":node, "node":{"spell_id":int(node.spell_id), "plate":timed}, "age":0.0, "done":1, "map":world.field_map})

## Plates that stay where the target stands (area_bundle523.ground, 칼립소). A cast lays them anew.
func lay_plates(owner: String, child: Dictionary, target: TwilightMonster) -> void:
	var at: Vector2 = target.global_position
	_plates = _plates.filter(func(plate: Dictionary) -> bool: return not (bool(plate.get("ground", false)) and str(plate.owner) == owner))
	for node: Dictionary in child.plates:
		var plate: Dictionary = {"owner":owner, "ground":true, "node":node, "at":at, "aimed":weakref(target), "life_id":target.life_id, "age":0.0, "done":1 if bool(node.late) else 0, "map":world.field_map}
		if node.has("shown_spell"): service.show_row_effect(service.Catalog.SOURCE523.SOURCE_ROWS.row("SpellClass", int(node.shown_spell)), at)
		_plates.append(plate)
		if not bool(node.late): _pulse(plate)

func _pulse(plate: Dictionary) -> void:
	plate.done = int(plate.done) + 1
	if plate.has("ground"):
		service.AREA_BUNDLE.strike(service, plate)
		return
	if plate.has("area"):
		for victim: TwilightMonster in service.targets({"shape":"self_circle", "radius":float(plate.area.radius), "targets":int(plate.area.limit)}, null):
			if is_instance_valid(victim) and not victim.dead: service.approx_cast_child(str(plate.owner), plate.effect, victim)
		return
	if plate.has("skill"):
		service._emit_verified_source_effect(plate.skill, "impact", world.player.global_position)
		service.impact(plate.skill, null, -1, plate.direction, true)
		return
	var node: Dictionary = plate.node
	if str(node.effect) != "plate_heal":
		service.proc_depth += 1
		_hit(str(plate.owner), node, null)
		service.proc_depth -= 1
		return
	var center: Vector2 = world.player.global_position if bool(node.plate.follow) else plate.at
	var reach: float = float(node.get("area", {}).get("cells", 0)) * service.ORIGINAL_PROCS.CELL
	if reach > 0.0 and world.player.global_position.distance_to(center) > reach: return
	var amount: int = int(node.base)
	for _die: int in int(node.number): amount += world.rng.randi_range(1, maxi(1, int(node.sides)))
	if world.hp > 0: world.hp = mini(world._effective_max_hp(), world.hp + amount)

func tick(delta: float) -> void:
	_step = ""
	if not contract.is_empty():
		contract.remaining = float(contract.remaining) - delta
		if contract.remaining <= 0.0: contract = {}
	evade_seconds = maxf(0.0, evade_seconds - delta)
	if world.hp <= 0:
		if not (_queue.is_empty() and _plates.is_empty() and _regens.is_empty() and contract.is_empty()): clear()
		return
	if not _queue.is_empty():
		for entry: Dictionary in _queue.duplicate():
			entry.due -= delta
			if entry.due > 0.0: continue
			_queue.erase(entry)
			var target: TwilightMonster = entry.target.get_ref()
			if not is_same(entry.map, world.field_map): continue
			if int(entry.life_id) >= 0 and (not is_instance_valid(target) or target.dead or target.life_id != int(entry.life_id)): target = null
			service.proc_depth += 1
			_execute(str(entry.owner), entry.node, target)
			service.proc_depth -= 1
	if not _plates.is_empty():
		for plate: Dictionary in _plates.duplicate():
			if not is_same(plate.map, world.field_map) or (plate.has("buff") and not world.active_skill_buffs.has(plate.buff)):
				_plates.erase(plate)
				continue
			plate.age += delta
			while true:
				var due: float = float(plate.done) * float(plate.node.plate.interval)
				if due >= float(plate.node.plate.duration) - 0.0001:
					_plates.erase(plate)
					break
				if plate.age + 0.0001 < due: break
				_pulse(plate)
	for id: int in _regens.keys():
		var regen: Dictionary = _regens[id]
		regen.clock += delta
		regen.left -= delta
		if regen.clock + 0.0001 >= 1.0:
			regen.clock -= 1.0
			var amount: int = 0
			var level: int = -1
			for limit: int in regen.node.levels:
				if limit <= int(world.level) and limit > level: level = limit; amount = int(regen.node.levels[limit])
			world.hp = mini(world._effective_max_hp(), world.hp + amount)
		if regen.left <= 0.0001: _regens.erase(id)
	_tick_auras(delta)

## Aura_Spell: the spell every CastDelay while the passive or buff is on. It is
## cast a frame early (0.1 s), so a debuff that lasts exactly one CastDelay
## (어쏘리티 67888: 5 s of 5 s) has no gap.
var _aura_clock: float = 0.0
func _tick_auras(delta: float) -> void:
	_aura_clock += delta
	if _aura_clock >= 0.25:
		_aura_clock = 0.0
		_refresh()
	for invoke: Dictionary in peek("aura"):
		var spell: int = int(invoke.cast_spell)
		if invoke.has("switched"):
			_tick_switched(invoke, delta)
			continue
		_auras[spell] = float(_auras.get(spell, 0.0)) - delta
		if float(_auras[spell]) > maxf(delta, 0.1) or world._skill_zone_blocked(false): continue
		_auras[spell] = maxf(1.0, float(invoke.reuse))
		cast(invoke, null)

## A switched aura comes when its CastDelay is over, moving or standing, with any
## weapon. InvokeOptionType 38 Param3 1 is "시전 가능한지 체크": not in a village,
## while no spell can be cast (stun, fear, silence) or over the weight limit,
## nor by the hero of 오림의 흔적 or on the ground of a running siege.
## Without a monster in reach nothing is cast and nothing is paid (해석: that
## check, and NoCastNoTarget on the skill's unused former search row 79022). The
## CastDelay is a cooldown of its own, so a switch or a map change is no shortcut.
const LOOK_SECONDS := 0.25
func _tick_switched(invoke: Dictionary, delta: float) -> void:
	var spell: int = int(invoke.cast_spell)
	var id: String = str(invoke.skill_id)
	if not service.original_procs.is_on(id) or not ready(invoke):
		_auras.erase(spell)
		return
	_auras[spell] = float(_auras.get(spell, 0.0)) - delta
	if float(_auras[spell]) > 0.0: return
	_auras[spell] = LOOK_SECONDS
	if world._skill_zone_blocked(false) or service.cannot_cast_spells() or (bool(invoke.no_siege) and world.ai_users.battle() != null): return
	var target: TwilightMonster = _nearest_monster(id, int(invoke.cells))
	if target == null: return
	var skill: Dictionary = service.catalog.resolve(service.catalog.record_for(id))
	var items: Dictionary = skill.get("proc_items", {})
	if not items.is_empty() and not service.original_procs._pay(id, items):
		service.original_procs._tell_missing({"key":id, "record":skill}, items)
		_auras[spell] = float(invoke.reuse) # this one is lost, not only late
		return
	_auras.erase(spell)
	world.skill_cooldowns["invoke_spell:%d" % spell] = float(invoke.reuse)
	_count(invoke)
	var struck_ones: Array = _monsters_in(id, {"shape":"target_circle", "cells":float(skill.radius) / service.ORIGINAL_PROCS.CELL, "targets":int(skill.targets)}, target)
	var strike: Dictionary = skill.merged({"shape":"single"}, true)
	service.original_procs.line_up(struck_ones, func(victim: TwilightMonster) -> void: service._reference_proc_impact(strike, victim))

## TargetKind AttackableNPC: monsters only, in sight of the caster.
func _monsters_in(id: String, area: Dictionary, target: TwilightMonster = null) -> Array[TwilightMonster]:
	return service.original_procs._victims({"wave":area.merged({"monsters_only":true}), "at":target.global_position if target != null else Vector2.ZERO, "direction":Vector2.RIGHT, "option":{"skill":service.catalog.record_for(id)}}, target)

## The nearest one a player may also have picked automatically.
func _nearest_monster(id: String, cells: int) -> TwilightMonster:
	var nearest: TwilightMonster = null
	var from: Vector2 = world.player.global_position
	for monster: TwilightMonster in _monsters_in(id, {"shape":"self_circle", "cells":cells, "targets":MAX_QUEUED}):
		if monster.permits_auto_selection() and (nearest == null or from.distance_squared_to(monster.global_position) < from.distance_squared_to(nearest.global_position)): nearest = monster
	return nearest
