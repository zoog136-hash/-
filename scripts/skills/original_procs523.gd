extends RefCounted
## Attack procs of learned passives and ON/OFF skills in their original terms
## (user decision 2026-12-22 "다 추천대로"). data/skills/original_procs523*.json
## hold, per skill, the InvokeOption rows and the SpellClass chain they run:
## chance, weapon types, range, material, waves (delay, area, base + dice) and
## effects, with the row IDs. A skill listed there no longer runs its former
## public estimate in skill_service.trigger (unless "keeps_proc").
##
## Readings the tables do not settle (추정):
##  - a wave marked SpellWeaponBasedDamage adds its base + dice to the weapon
##    attack, as every other such skill here does;
##  - CastDelay of the invoked check spell is the proc's reuse time;
##  - TargetLimitCount 0 is the usual 8 targets;
##  - ChainReactionCount jumps go to the nearest target not struck yet within
##    ChainReactionRange of the last one, each at full damage; the branch of
##    Sequence 1 is one more target of the first jump;
##  - "behind": such a jump goes to a target on the far side of the struck one,
##    as the skill's text says ("후방의 적");
##  - a control that forbids moving and attacking is the host's stun, rolled
##    against the resistance type its spell names; its ChainBuffClass slow
##    starts when it ends;
##  - the spell a wave runs with BonusApplicationType 5 lands on the main target;
##  - a delayed wave starts where the caster (or its target) then is, and the
##    waves left stop on death, a map change or when the skill is turned off;
##  - procs land without a hit roll and start no other proc, as before;
##  - a spell of the caster's own area with a picture of its own ("burst")
##    shows it once, at the caster;
##  - "caster_group" (SpellClass.AdditionalEffectSpriteGroupID, a group named
##    "..._Me") is drawn on the caster, one of its pictures for each wave.
## The first file holds the 투사 skills; each other class has its own.
const PATH := "res://data/skills/original_procs523%s.json"
const PARTS := ["", "_royal", "_elf", "_berserker", "_reaper", "_thunder", "_rune", "_darkelf", "_darkknight", "_holyknight", "_gunner"]
const CELL := 48.0
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const DEFAULT_TARGETS := 8
const COMBAT_BOOK = preload("res://scripts/skills/combat_book_spells523.gd")
const BANKS = preload("res://scripts/animation/source_weapon_banks.gd")
const MAP_LOADING = preload("res://scripts/boot/dungeon_loading.gd")
const REFUSAL = preload("res://scripts/ui/use_refusal_text.gd")
const LINKED_ROWS = preload("res://scripts/skills/linked_effect_rows523.gd")

static var _data: Dictionary = {}

var owner_ref: WeakRef
var service: RefCounted:
	get: return owner_ref.get_ref() if owner_ref != null else null
## Options of the learned skills, rebuilt only when learning, cards, level or
## the weapon change (skill_catalog.resolved_signature).
var _options: Array = []
var _tier_stats: Dictionary = {}
var _signature: String = ""
var _queue: Array = []
## Hits of an area proc still to land. One hit costs about 2 ms on a desktop
## (picture, roll, sound, damage), so at most hits_per_frame land in one frame,
## in the order they were chosen; a longer line drains within LINE_FRAMES.
var _line: Array = []
var hits_per_frame: int = 2
const LINE_FRAMES := 8
var rebuilds: int = 0
## The weapon the notices last saw; none yet after a load, which stays silent.
var _watching: bool = false
var _seen_weapon: Variant = null
var _seen_type: int = 0
## What carry_switches() still has to tell.
var _carried: String = ""

func configure(owner: RefCounted) -> void: owner_ref = weakref(owner)

func clear() -> void:
	_queue.clear()
	_line.clear()

static func data() -> Dictionary:
	if _data.is_empty():
		for part: String in PARTS:
			if not FileAccess.file_exists(PATH % part): continue
			var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH % part))
			if value is Dictionary and value.get("schema") == 1: _data.merge(value.get("skills", {}))
		if _data.is_empty(): _data = {"":{}}
	return _data

## True when the skill's former proc in skill_service.trigger is replaced.
static func replaces(id: String) -> bool:
	return data().has(id) and not bool(data()[id].get("keeps_proc", false))

## The records' shown values and stats, over their public estimate. Runs after
## the catalog is built, so no baked table depends on it.
static func install(catalog) -> void:
	for id: String in data():
		var record: Dictionary = catalog.by_id.get(id, {})
		var entry: Dictionary = data()[id]
		if not dress(record): continue
		if entry.has("requires"):
			if not catalog.relations.has(id): catalog.relations[id] = {}
			catalog.relations[id]["requires_skill"] = entry.requires.duplicate()
		for upgrade: String in entry.get("upgrades_add", {}):
			if catalog.relations.get(upgrade, {}).has("patch"): catalog.relations[upgrade].patch.merge(entry.upgrades_add[upgrade], true)
		for upgrade: String in entry.get("upgrades", {}):
			if catalog.relations.get(upgrade, {}).has("patch"):
				catalog.relations[upgrade]["patch"] = entry.upgrades[upgrade].duplicate(true)
				catalog.drop_replaced_stats(catalog.by_id.get(upgrade, {}))
		catalog.drop_replaced_stats(record)

## The part of install that is one record's own (skill_catalog._stage_record
## runs it again); false when the entry does not count for it.
static func dress(record: Dictionary) -> bool:
	var id: String = str(record.get("id", ""))
	var entry: Dictionary = data().get(id, {})
	if entry.is_empty(): return false
	var local: bool = bool(record.get("local_design", false))
	# A switch that names the ON `buff` runs the options below, by their "toggle".
	var listed: bool = entry.get("switch", {}).has("buff")
	var switched: bool = entry.has("switch") and not listed and record.has("source_approx523")
	if entry.has("switch") and not listed and not switched: return false
	if id.begins_with("lmref_") and not local and not switched and not (listed and record.has("source_approx523")) and not bool(record.get("reference_approx523", false)): return false
	if bool(entry.get("needs_rows", false)) and SPELL_ROWS.not_installed(): return false # the local estimate stays
	for field: String in entry.get("drop", []): record.erase(field)
	record.merge(entry.get("set", {}).duplicate(true), true)
	if switched: _install_switch(record, bool(entry.switch.first))
	if listed: record.merge({"switch523":bool(entry.switch.first), "switch_buff523":int(entry.switch.buff)}, true)
	if entry.has("summary"):
		record["desc"] = str(entry.summary) + ("" if local else " · 원본 523 수치, 일부 추정")
		record["runtime_desc"] = record.desc
	return true

## An original passive with an ON spell (ToggleOnSpellClassID): what only the
## BuffClass of one state holds starts only in that state (`switch` of the
## invoke); every other row of the skill counts in both. `first` is the state
## until the player switches it: the tables name none.
static func _install_switch(record: Dictionary, first: bool) -> void:
	var spec: Dictionary = record.source_approx523.duplicate()
	spec.invokes = spec.invokes.map(func(invoke: Dictionary) -> Dictionary:
		var on: bool = not bool(invoke.get("toggle_off", false))
		if on: record["switch_buff523"] = int(invoke.group.buff_id)
		if on and invoke.has("items"): record["proc_items"] = invoke.items.duplicate()
		invoke = invoke.merged({"switch":on})
		invoke.erase("unless_items") # the stand-in rule of player_skills523 without a switch
		return invoke)
	record["source_approx523"] = spec
	record["switch523"] = first

## Stats of a passive whose original BuffGroup keeps one tier only: the highest
## one whose other skill is learned. The caller has just read catalog.stat.
func stat(key: String) -> float:
	if owner_ref == null: return 0.0
	options()
	return float(_tier_stats.get(key, 0.0))

static func _tier(entry: Dictionary, learned: Dictionary) -> Dictionary:
	var chosen: Dictionary = {}
	for tier: Dictionary in entry.get("tiers", []):
		if not tier.has("requires") or int(learned.get(tier.requires, 0)) > 0: chosen = tier
	return chosen

func options() -> Array:
	# Every caller has just made the catalog check its signature.
	var catalog = service.catalog
	if _signature == catalog.resolved_signature: return _options
	_signature = catalog.resolved_signature
	rebuilds += 1
	_options = []
	_tier_stats = {}
	var weapon: int = catalog.source_weapon_type_id()
	for id: String in data():
		var record: Dictionary = catalog.by_id.get(id, {})
		if record.is_empty() or int(catalog.learned.get(id, 0)) <= 0: continue
		var entry: Dictionary = data()[id]
		var tier: Dictionary = _tier(entry, catalog.learned)
		if tier.has("stats") and catalog.enabled(record): _tier_stats.merge(tier.stats)
		var rows: Array = entry.get("options", []) + tier.get("options", [])
		for index: int in rows.size():
			var option: Dictionary = rows[index].duplicate()
			for upgrade: String in option.get("with", {}):
				if int(catalog.learned.get(upgrade, 0)) > 0: option.merge(option["with"][upgrade], true)
			if option.has("requires") and int(catalog.learned.get(option.requires, 0)) <= 0: continue
			if option.has("without") and int(catalog.learned.get(option.without, 0)) > 0: continue
			if not option.get("weapons", []).is_empty() and not option.weapons.has(float(weapon)): continue
			option["record"] = record
			option["skill"] = catalog.resolve(record)
			# A source-built skill has no effect row of its own: the spell it runs.
			if option.has("spell"): option.skill["source523_effect_row"] = COMBAT_BOOK.SOURCE.row("SpellClass", int(option.spell))
			option["key"] = "proc523:" + id + ":" + str(option.get("reuse_key", index))
			if not catalog.source523.stages.is_empty(): _raise(option, catalog.source523)
			_options.append(option)
	return _options

## The chance and the wave damage of the skill card's stage. A skill bound in
## relic_spell_bindings523 has its chance raised by delta_for (_chance).
func _raise(option: Dictionary, source523) -> void:
	if option.has("chance") and not option.skill.has("relic_invoke_probability"): option["chance"] = source523.stage_link(int(option.get("link", 0)), float(option.chance) * 1000000.0) / 1000000.0
	if not option.get("waves", []).any(func(wave: Dictionary) -> bool: return source523.stages.spell.has(int(wave.get("spell", 0)))): return
	option["waves"] = option.waves.map(func(wave: Dictionary) -> Dictionary:
		var more: float = source523.stage_add("spell", int(wave.get("spell", 0)), "SpellDamageBase")
		return wave if more == 0.0 else wave.merged({"base":int(wave.get("base", 0)) + int(more)}, true))

func _usable(option: Dictionary, attack: Dictionary, hit: bool) -> bool:
	# First: an OFF skill then costs a normal attack next to nothing.
	if option.has("toggle") and bool(option.toggle) != bool(service.toggles.get(str(option.record.id), false)): return false
	if not service.catalog.enabled(option.record): return false
	if bool(option.get("main_target", false)) and not bool(attack.get("main_target", true)): return false
	if option.has("attack_type") and str(attack.get("attack_type", "")) != option.attack_type: return false
	return hit or bool(option.get("on_miss", false))

## A normal attack of the player: BySpellAttack is false in every listed row.
static func _normal(attack: Dictionary, source_skill: Dictionary) -> bool:
	return source_skill.is_empty() and not attack.is_empty() and not bool(attack.get("by_spell", false))

func _chance(option: Dictionary, attack: Dictionary) -> float:
	return clampf(float(option.chance) + service.Catalog.RELIC_LEVELS.EFFECTS.INVOKE.delta_for(option.skill, attack), 0.0, 1.0)

## The damage scale of this normal attack (1.0 when none fires); the highest
## one counts, as for the other amplifiers.
var multiplier_option: int = 0
func multiplier(attack: Dictionary, after_reduction: bool) -> float:
	var result: float = 1.0
	if not _normal(attack, {}): return result
	for option: Dictionary in options():
		if not option.has("multiplier") or bool(option.get("after_reduction", false)) != after_reduction or not _usable(option, attack, true): continue
		# DeathBlowCount: every such landed attack.
		if option.has("every"):
			var count: int = (int(service.reference_hit_counts.get(option.key, 0)) + 1) % int(option.every)
			service.reference_hit_counts[option.key] = count
			if count != 0: continue
		if service.world.rng.randf() < _chance(option, attack):
			if float(option.multiplier) > result: multiplier_option = int(option.get("option", 0))
			result = maxf(result, float(option.multiplier))
			_count(option)
	return result

func on_attack(target: TwilightMonster, attack: Dictionary, source_skill: Dictionary, hit: bool) -> void:
	if not _normal(attack, source_skill): return
	var world: Node = service.world
	for option: Dictionary in options():
		if option.has("multiplier") or option.has("casts") or option.has("attacked") or option.has("leap") or not _usable(option, attack, hit): continue
		var alive: bool = is_instance_valid(target) and not target.dead
		if not alive and option.has("strip"): continue
		# A heal still comes when the hit killed the target.
		if not alive and (option.has("waves") or option.has("weaken") or option.has("imprison")): continue
		if option.has("against") and bool(target.get_meta("is_player_combatant", false)) != (option.against == "player"): continue
		if option.has("cells") and world._weapon_cell_distance(target) > int(option.cells): continue
		if float(world.skill_cooldowns.get(option.key, 0)) > 0: continue
		# The target's debuff is neither stacked nor renewed while it lasts.
		if option.has("weaken") and _weakened(option, target): continue
		if world.rng.randf() >= _chance(option, attack): continue
		var items: Dictionary = option.get("items", {})
		if not items.is_empty() and not _pay(str(option.record.id), items):
			_tell_missing(option, items)
			continue
		if float(option.get("reuse", 0)) > 0: world.skill_cooldowns[option.key] = float(option.reuse)
		_count(option)
		if option.has("strip"): _strip(option, target)
		if option.has("pull"): _pull_in(option.pull)
		if option.has("weaken"): _weaken(option, target)
		if option.has("imprison"): _imprison(option, target)
		if option.has("stack"): _stack(option)
		if option.has("heat"): service.elf_fire.add_heat(target, int(option.heat))
		_run(option, target)

## An enemy attacked the player, landed or not (IsAttackedInvoke Param4).
func on_attacked() -> void:
	for option: Dictionary in options():
		if not option.has("attacked") or float(service.world.skill_cooldowns.get(option.key, 0)) > 0 or not service.catalog.enabled(option.record): continue
		if service.world.rng.randf() >= float(option.chance): continue
		service.world.skill_cooldowns[option.key] = float(option.reuse)
		_count(option)
		_stack(option)

## One more stack for its full time; each time it runs out one stack is lost
## (추정: the rows give the time and the values of each stack only).
func _stack(option: Dictionary) -> void:
	var limit: int = 0
	for level: String in option.stack.limits:
		if int(level) <= int(service.world.level): limit = maxi(limit, int(option.stack.limits[level]))
	var id: String = str(option.record.id)
	service.stack(id, option.stack.stats, limit, float(option.stack.seconds), true)
	service.stacks[id]["decay"] = float(option.stack.seconds)

## 플래시 (69391, 69791) leaves 썬더 마크's certain mark (70431) on its target
## when that passive is learned.
func on_dash(skill: Dictionary, target: TwilightMonster) -> void:
	var catalog = service.catalog
	for id: String in data():
		if not data()[id].get("mark_casts", []).has(str(skill.id)) or int(catalog.learned.get(id, 0)) <= 0: continue
		var record: Dictionary = catalog.by_id.get(id, {})
		if not record.is_empty() and catalog.enabled(record):
			service.triggered_fx += 1
			service.apply_thunder_mark(catalog.resolve(record), target)
			service.triggered_fx -= 1

## 익스플로전 ON puts the leap 113792 in the place of 113642, the ON form of
## 리프 어택 (SpellTransformID): with both ON the caster jumps to a monster it can
## reach (attack_forms523.advance), and the option runs where it lands.
func prepare_leap(skill: Dictionary, target: TwilightMonster) -> void:
	if owner_ref == null or not service.attack_forms.advance(skill, target) or bool(target.get_meta("is_player_combatant", false)): return
	var spell: float = float(skill.get("source523", {}).get("spell_id", 0))
	for option: Dictionary in options():
		if option.has("leap") and option.leap.has(spell) and _usable(option, {}, true): skill["landing523"] = option.key

func on_landing(skill: Dictionary, target: TwilightMonster) -> void:
	for option: Dictionary in options():
		if option.key != skill.landing523: continue
		_count(option)
		_run(option, target)

## Whether 크리티컬 크래쉬 passes this counter (IgnoreCounterBarrierProbability).
func ignores_counter(option_id: int) -> bool:
	var catalog = service.catalog
	var id: String = COMBAT_BOOK.skill_id(COMBAT_BOOK.CRASH)
	if int(catalog.learned.get(id, 0)) <= 0 or not catalog.by_id.has(id) or not catalog.enabled(catalog.by_id[id]): return false
	if service.world.rng.randf() >= float(COMBAT_BOOK.counter_ignore().get(option_id, 0.0)): return false
	service.event_counts["proc523:" + id + ":counter"] = int(service.event_counts.get("proc523:" + id + ":counter", 0)) + 1
	return true

## A lightning mark was left: 오버 차지 starts at the fifth one, and none counts
## during its reuse time.
func on_mark() -> void:
	var catalog = service.catalog
	var world: Node = service.world
	for id: String in data():
		if not data()[id].has("mark_count") or int(catalog.learned.get(id, 0)) <= 0 or float(world.skill_cooldowns.get(id, 0)) > 0 or not catalog.enabled(catalog.by_id[id]): continue
		var count: int = int(service.reference_hit_counts.get(id, 0)) + 1
		service.reference_hit_counts[id] = count % int(data()[id].mark_count)
		if count < int(data()[id].mark_count): continue
		var skill: Dictionary = catalog.resolve(catalog.by_id[id])
		service.triggered_fx += 1
		service.PUBLIC_COMBAT.temporary_buff(service, skill)
		service.triggered_fx -= 1
		world.skill_cooldowns[id] = float(skill.proc_cooldown)
		if skill.has("reset_cast_group"):
			for peer: Dictionary in service.cast_group_peers(int(skill.reset_cast_group)): world.skill_cooldowns.erase(str(peer.name))
		service.event_counts["proc523:" + id + ":mark"] = int(service.event_counts.get("proc523:" + id + ":mark", 0)) + 1

## Every tenth cast of a spell (SpellStackCount) runs the option at the target
## of that cast. "casts" names the spell run, or the skill's own bound spell. A
## cast of several arrows or bullets lands once per flight and counts once.
func on_cast(skill: Dictionary, target: TwilightMonster) -> void:
	if int(skill.get(service.COMBAT_LOG_HIT, [1])[0]) != 1: return
	var spell: float = float(skill.get("execution_spell_id", skill.get("source523", {}).get("spell_id", 0)))
	if spell <= 0.0 or not is_instance_valid(target): return
	for option: Dictionary in options():
		if not option.has("casts") or not option.casts.has(spell) or not service.catalog.enabled(option.record): continue
		var count: int = int(service.reference_hit_counts.get(option.key, 0)) + 1
		if count >= int(option.every) and not target.dead and service.world._weapon_cell_distance(target) <= int(option.cells):
			count = 0
			_count(option)
			_run(option, target)
		service.reference_hit_counts[option.key] = mini(count, int(option.every))

func _run(option: Dictionary, target: TwilightMonster) -> void:
	var world: Node = service.world
	option = service.gunner.sniping(option)
	for wave: Dictionary in option.get("waves", []):
		var entry: Dictionary = {"option":option, "wave":wave, "target":weakref(target), "life_id":target.life_id, "at":target.global_position,
			"direction":world.player.global_position.direction_to(target.global_position), "map":world.field_map, "due":float(wave.get("at", 0))}
		if float(entry.due) <= 0.0: _strike(entry)
		else: _queue.append(entry)
	# CannotCastSpells: the caster's own spells of that group wait.
	for spell: Variant in option.get("block", {}).get("spells", []):
		var blocked: String = str(service.catalog.by_id.get(service.catalog.source523.record_for_spell(int(spell)), {}).get("name", ""))
		if not blocked.is_empty(): world.skill_cooldowns[blocked] = maxf(float(world.skill_cooldowns.get(blocked, 0)), float(option.block.seconds))
	if option.has("heal"):
		var cure: Dictionary = {"id":str(option.record.id), "mode":"proc"}
		var row: Dictionary = _heal_row(option)
		if not row.is_empty(): cure["_late_effect"] = true
		service.triggered_fx += 1
		service.heal(cure, int(option.heal))
		if not row.is_empty(): service.show_row_effect(row, world.player.global_position)
		service.triggered_fx -= 1
	if option.has("mana"): world.mp = mini(world._effective_max_mp(), world.mp + int(option.mana))
	if bool(option.get("buff", false)): service.PUBLIC_COMBAT.temporary_buff(service, option.skill)
	if option.has("frost"): service.gunner.snipe_frost(target)

## The player killed a monster: KillNPCFixedDrainHP, a fixed amount that no
## healing bonus changes.
func on_kill() -> void:
	var catalog = service.catalog
	for id: String in data():
		if not data()[id].has("kill") or int(catalog.learned.get(id, 0)) <= 0 or not catalog.enabled(catalog.by_id[id]): continue
		var world: Node = service.world
		if world.hp > 0: world.hp = mini(world._effective_max_hp(), world.hp + int(data()[id].kill.hp) + int(catalog.source523.stage_add("buff", int(data()[id].kill.get("buff", 0)), "KillNPCFixedDrainHP")))
		if not show_drain(id, "KillNPCDrainEffectSpriteID"): service._emit_verified_source_effect(catalog.by_id[id], "impact", world.player.global_position)
		service.event_counts["proc523:" + id + ":kill"] = int(service.event_counts.get("proc523:" + id + ":kill", 0)) + 1

## The picture of a kill's own drain on the player: the Bonus of the skill's
## buff, or `drain_sprite` where that buff is not the skill row's own (다크 소울
## 34922 -> 92871 -> BuffClass 54302).
func show_drain(id: String, kind: String) -> bool:
	var player: Node2D = service.world.player
	if data().get(id, {}).has("drain_sprite"): return player.original_source_preview.notify_current_source_bonus_effect(kind, int(data()[id].drain_sprite), player.global_position, 0)
	return service.show_bonus_picture({"id":id}, kind, player.global_position)

## The player killed an AI user: the "PC" kill rows of learned passives.
func on_player_kill(victim: TwilightMonster) -> void:
	var catalog = service.catalog
	var world: Node = service.world
	catalog._refresh_resolved_cache()
	for id: String in data():
		if not data()[id].has("kill_player") or int(catalog.learned.get(id, 0)) <= 0 or not catalog.enabled(catalog.by_id[id]): continue
		var rule: Dictionary = data()[id].kill_player.duplicate()
		for upgrade: String in rule.get("with", {}):
			if int(catalog.learned.get(upgrade, 0)) > 0: rule.merge(rule["with"][upgrade], true)
		if rule.has("level_range") and absi(int(world.level) - victim.monster_level) > int(rule.level_range): continue
		var stage: Callable = func(kind: String) -> float: return catalog.source523.stage_add("buff", int(rule.get("buff_class", 0)), kind)
		if rule.has("chance") and world.rng.randf() >= float(rule.chance) + stage.call("KillPCDrainHPProbability") / 1000000.0: continue
		var skill: Dictionary = catalog.resolve(catalog.by_id[id])
		if bool(rule.get("buff", false)) and float(world.skill_cooldowns.get(id, 0)) <= 0:
			service.triggered_fx += 1
			service.PUBLIC_COMBAT.temporary_buff(service, skill)
			service.triggered_fx -= 1
			world.skill_cooldowns[id] = float(skill.get("proc_cooldown", 0))
		if world.hp > 0: world.hp = mini(world._effective_max_hp(), world.hp + int(world._effective_max_hp() * (float(rule.get("hp_percent", 0)) + stage.call("KillPCPercentDrainHP")) / 100.0))
		if rule.has("hp_percent"): show_drain(id, "KillPCDrainEffectSpriteID")
		world.mp = mini(world._effective_max_mp(), world.mp + int(world._effective_max_mp() * float(rule.get("mp_percent", 0)) / 100.0))
		service.event_counts["proc523:" + id + ":player"] = int(service.event_counts.get("proc523:" + id + ":player", 0)) + 1

## A proc's materials. Receipted stacks are checked as their save would check
## them and committed in memory like a shot arrow (native_stack.consume_ammo);
## the coalesced background save writes them. A cast skill's payment saves at
## once, which every few attacks would stall the phone. Quest stacks keep that
## way: their ledger is part of the same save.
## `upkeep`: the seconds of a buff that is already on are no use of an item, so
## 석화 (CannotUseItem) does not refuse them.
func _pay(id: String, items: Dictionary, upkeep: bool = false) -> bool:
	var world: Node = service.world
	var cost: Dictionary = {"id":id, "mp":0, "hp":0, "items":items}
	var plan: Dictionary = service.material_plan(cost)
	if not str(plan.reason).is_empty(): return false
	if plan.physical_materials.is_empty() or not plan.physical_ammo.is_empty() or plan.physical_materials.any(func(request: Dictionary) -> bool: return request.has("quest_reward_receipt")): return service.spend(cost)
	if STACK.busy or world.quest_service.save_blocked or not str(world.patch523_owner_state_problem).is_empty() or world.hp <= 0 or not upkeep and not world._patch523_item_allowed(): return false
	# Only the spent stacks are copied, as a cast's own payment does (skill_material_payment523).
	var paid: Dictionary = STACK.stage_debit(world, plan.physical_materials, true)
	if not paid.get("ok", false): return false
	var payload: Dictionary = paid.overrides
	for key: String in plan.spent:
		var left: int = int(payload.inventory.get(key, 0)) - int(plan.spent[key])
		if left < 0 or world._item_locked(key): return false
		if left == 0: payload.inventory.erase(key)
		else: payload.inventory[key] = left
	# stage_debit has proven this very payload; plain materials beside it have not been.
	if not plan.spent.is_empty():
		STACK.busy = true
		STACK._candidate_kind = "skill_material_use"
		STACK._candidate = payload
		var problem: String = STACK.override_error(world, payload)
		STACK._candidate = {}
		STACK._candidate_kind = ""
		STACK.busy = false
		if not problem.is_empty(): return false
	world.inventory = payload.inventory
	world.item_instances = payload.item_instances
	world.consumable_service.import_state(payload.consumable_state)
	world._request_play_save()
	return true

## The material ran out: said when a proc fails for it, at most every 30 s.
func _tell_missing(option: Dictionary, items: Dictionary) -> void:
	var key: String = option.key + ":missing"
	if float(service.world.skill_cooldowns.get(key, 0)) > 0: return
	# Refused for another reason (saving is blocked): nothing is missing.
	var reason: String = service.cost_reason({"id":str(option.record.id), "items":items})
	if reason.is_empty(): return
	service.world.skill_cooldowns[key] = 30.0
	service.world.hud.show_message("%s · %s" % [option.record.name, reason])

## Why a learned skill can never fire with the held weapon: "근거리 무기 착용
## 필요", the original skill texts' own words; "" when it can. `toggled`
## narrows it to the options of one ON/OFF state. Never called per hit.
func weapon_need(id: String, toggled: Variant = null) -> String:
	var catalog = service.catalog
	var record: Dictionary = catalog.by_id.get(id, {})
	var names: Array = record.get("weapons", [])
	if not names.is_empty(): return "" if names.has(service.world._current_weapon_type()) else _weapon_words(names)
	var types: Array = []
	var entry: Dictionary = data().get(id, {})
	# Its other proc fires with any weapon (아우라키아).
	if bool(entry.get("keeps_proc", false)): return ""
	for option: Dictionary in entry.get("options", []) + _tier(entry, catalog.learned).get("options", []):
		if toggled != null and option.has("toggle") and bool(option.toggle) != bool(toggled): continue
		if option.get("weapons", []).is_empty(): return ""
		for type: float in option.weapons:
			if not types.has(type): types.append(type)
	if types.is_empty() or types.has(float(catalog.source_weapon_type_id())): return ""
	var local: Dictionary = BANKS.data().get("local_weapon_type_to_source", {})
	return _weapon_words(types.map(func(type: float) -> String: return str(local.find_key(type)) if local.find_key(type) != null else str(service.world.RANGED_WEAPON_FAMILIES.get(int(type), ""))))

static func _weapon_words(names: Array) -> String:
	var words: PackedStringArray = []
	var melee: bool = names.has("한손검") and names.has("단검")
	if melee: words.append("근거리 무기")
	for name: String in names:
		if not melee or name in ["활", "건틀렛", "라이플", "핸드캐넌", "바주카"]: words.append(name)
	return ", ".join(words) + " 착용 필요"

## The original switches these whatever the weapon (SpellClass.CastingWeaponType
## 0): true when the weapon is all that keeps `skill` from being enabled.
func switches_anyway(skill: Dictionary) -> bool:
	if str(skill.get("mode", "")) != "toggle_proc" and not service.progression.is_toggle(skill): return false
	var bare: Dictionary = skill.duplicate()
	bare.erase("weapons")
	bare.erase("approx_weapon_types")
	return service.catalog.enabled(bare)

## " · <reason>" after "<skill> ON": the wrong weapon, else too little material
## for one proc, with what is held of what one needs.
func on_notice(skill: Dictionary) -> String:
	var need: String = weapon_need(str(skill.id), true)
	if not need.is_empty(): return " · " + need
	var items: Dictionary = skill.get("proc_items", {})
	for item: String in items:
		var amount: int = int(items[item])
		if _holds(skill, item, amount): continue
		var held: int = 0
		while held + 1 < amount and _holds(skill, item, held + 1): held += 1
		return " · %s (%d/%d)" % [REFUSAL.material(item), held, amount]
	return ""

## Already the player's wording: the refusal scope of the press would take
## "흑마법 결정체" for an owner's word ("정체") and hide the sentence.
func tell(text: String) -> void:
	var hud: Object = service.world.hud
	var scope: Variant = hud.get("use_refusal_scope")
	hud.set("use_refusal_scope", "")
	hud.show_message(text)
	hud.set("use_refusal_scope", scope)

func _holds(skill: Dictionary, item: String, amount: int) -> bool:
	return str(service.material_plan({"id":str(skill.id), "items":{item:amount}}).reason).is_empty()

## Said once, at the change to a weapon some skill that is ON cannot use. Every
## way to change a weapon replaces the worn record, so a frame only compares it.
func _watch_weapon() -> void:
	var worn: Variant = service.world.equipped_items.get("weapon")
	if _watching and is_same(worn, _seen_weapon): return
	var first: bool = not _watching
	_watching = true
	_seen_weapon = worn
	var type: int = service.catalog.source_weapon_type_id()
	var lines: PackedStringArray = []
	# An empty hand between two weapons is no change of its own.
	if type != 0 and type != _seen_type:
		_seen_type = type
		var names: Dictionary = {}
		for states: Dictionary in [service.toggles, service.progression.on]:
			for id: String in states:
				var record: Dictionary = service.catalog.by_id.get(id, {})
				if not bool(states[id]) or record.is_empty() or not service.catalog.owned(record): continue
				var need: String = weapon_need(id, true)
				if not need.is_empty(): names[need] = str(names[need]) + ", " + str(record.name) if names.has(need) else str(record.name)
		for need: String in names: lines.append("%s · %s" % [names[need], need])
	if not first and not lines.is_empty(): service.world.hud.show_message(" / ".join(lines))

## Whether an ON/OFF skill of any of the three owners is ON.
func is_on(id: String) -> bool:
	return bool(service.toggles.get(id, service.catalog.by_id.get(id, {}).get("switch523", false))) or bool(service.progression.on.get(id, false))

## Whether this BuffClass is the ON buff of a switch that is OFF (임페리얼
## 아머(마스터) 83551, asked for by 103661). Any other buff: false.
var _switch_buffs: Dictionary[int, String] = {}
func switched_off(buff: int) -> bool:
	if _switch_buffs.is_empty():
		_switch_buffs[0] = ""
		for id: String in data():
			var on: int = int(data()[id].get("switch", {}).get("buff", 0))
			if on > 0: _switch_buffs[on] = id
	return _switch_buffs.has(buff) and not is_on(_switch_buffs[buff])

## After a load. A switch that used to be a cast (`carried` of its entry) has no
## state in an older save: whoever kept the cast on AUTO goes on with it ON and
## is told once, everyone else starts OFF. The state written here is what later
## loads read, so what the player switches afterwards stays.
func carry_switches() -> void:
	_carried = ""
	for id: String in data():
		var text: String = str(data()[id].get("switch", {}).get("carried", ""))
		if text.is_empty() or service.toggles.has(id) or int(service.catalog.learned.get(id, 0)) <= 0: continue
		service.toggles[id] = _slotted_on_auto(id)
		if service.toggles[id]: _carried = text

## AUTO on any quick slot, on every page, of this class or another one.
func _slotted_on_auto(id: String) -> bool:
	var sets: Dictionary = service.catalog.class_slots.duplicate()
	sets[service.world.job_class] = service.world.quickslots # the kept copy of the class in play is older
	for slots: Variant in sets.values():
		if not slots is Array: continue
		for slot: Variant in slots:
			if not slot is Dictionary or str(slot.get("kind", "")) != "skill" or not bool(slot.get("auto", false)): continue
			if str(service.catalog.record_for(str(slot.get("skill_id", slot.get("id", "")))).get("id", "")) == id: return true
	return false

## A loaded save starts over: what it was left in is not told.
func forget_weapon() -> void:
	_watching = false
	_seen_type = 0

func _count(option: Dictionary) -> void:
	service.event_counts[option.key] = int(service.event_counts.get(option.key, 0)) + 1

func _weakened(option: Dictionary, target: TwilightMonster) -> bool:
	var entry: Dictionary = service.status.debuffs.get(target.get_instance_id(), {})
	return service.status.same_life(entry, target) and entry.sources.has(option.key)

## 체인소드 마스터리(임팩트) ON 97092 -> 123962 -> 123942 -> 123952: the nearest
## monsters outside the inner radius, "3칸 초과 6칸 내 NPC 최대 4인", are drawn to
## the caster for the one point of damage of the row. A boss does not move, as
## in every pull here, nor does one that cannot leave its place (123952 has no
## IgnoreCannotMoveTarget). SiegeTargetKind 434 NoOne: not in a siege. 추정: which four (the node 1172 is not in the tables).
func _pull_in(pull: Dictionary) -> void:
	var world: Node = service.world
	if world.ai_users.battle() != null: return
	var from: Vector2 = world.player.global_position
	var near: Array[TwilightMonster] = []
	for child: Node in world.monsters_root.get_children():
		if not child is TwilightMonster or child.dead or child.shows_boss_marker() or child.source_host_stationary or child.walkless_body() or child.is_queued_for_deletion() or bool(child.get_meta("is_player_combatant", false)): continue
		var away: float = child.global_position.distance_to(from)
		if away > float(pull.beyond) * CELL and away <= float(pull.cells) * CELL and world._has_line_of_sight_world(from, child.global_position): near.append(child)
	near.sort_custom(func(a: TwilightMonster, b: TwilightMonster) -> bool: return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	for victim: TwilightMonster in near.slice(0, int(pull.targets)):
		service.throw_picture(victim, int(pull.spell))
		service.PUBLIC_COMBAT._pull(world, victim, float(pull.cells) * CELL, 32.0)
		victim.take_damage(int(pull.damage), false, "skill_pulse")

## 실드 크래쉬 (SpellBuffGroup): the shields (buff group) of the target are gone.
func _strip(option: Dictionary, target: TwilightMonster) -> void:
	service.world.patch523_npc_spells.extensions.remove_buff_group(target, int(option.strip))
	service._emit_verified_source_effect(option.skill, "success", target.combat_hit_position())

## ArmorClassDecreasePercent: that share of the target's own AC, as a plus on
## its AC (easier to hit), like 썬더 마크. DamageReductionDecreasePercent: its
## reduction counts for that much less (status_service.cut_reduction).
func _weaken(option: Dictionary, target: TwilightMonster) -> void:
	var change: Dictionary = {"source_reduction_decrease_pct":float(option.weaken.reduction_percent)} if option.weaken.has("reduction_percent") else {"ac":int(absf(target.armor_class) * float(option.weaken.ac_percent) / 100.0)}
	# Its own BuffClass: it adds up with the skills' debuffs like any other.
	var source523 = service.catalog.source523
	var spell: int = int(option.spell) if option.has("spell") else int(source523.SOURCE_ROWS.row("InvokeOption", int(option.get("option", 0))).get("Param1", 0))
	var buff: int = source523._spell_value(spell, "BuffClassID")
	if buff > 0: service.status.set_source_debuff(target, option.key, float(option.weaken.seconds), change, source523._source_debuff(buff))
	else: service.status.set_modifiers(target, option.key, float(option.weaken.seconds), change)
	if option.has("spell"): service._emit_verified_source_effect(option.skill, "success", target.combat_hit_position())
	service._emit_verified_source_effect(option.skill, "impact", target.combat_hit_position())

## 물감옥 (BuffClass 73141): no move, attack, spell or skill; then the slow of
## its ChainBuffClass 73161. The host's boss factors apply to both.
func _imprison(option: Dictionary, target: TwilightMonster) -> void:
	# CannotMove too: a target that no hold can keep is not caged either.
	if target.status_immunities.has("hold"): return
	var world: Node = service.world
	var id: String = str(option.record.id)
	var hold: Dictionary = option.imprison
	var seconds: float = world.rng.randf_range(float(hold.seconds[0]), float(hold.seconds[1]))
	var control: Dictionary = {"id":id, "status":"stun", "resistance":str(hold.resistance), "status_chance":float(hold.hit), "duration":seconds, "debuff":option.skill.get("debuff", {})}
	control.merge(service.catalog.source523.level_rows(int(hold.spell)))
	if not service.status.apply(control, target, world): return
	service.event_counts[option.key + ":held"] = int(service.event_counts.get(option.key + ":held", 0)) + 1
	var boss: float = float(service.status.rules.get("boss_duration_factor", .35)) if target.is_boss else 1.0
	_queue.append({"option":option, "slow":{"seconds":float(hold.slow_seconds) * boss, "factor":1.0 - float(hold.slow_percent) / 100.0},
		"target":weakref(target), "life_id":target.life_id, "map":world.field_map, "due":seconds * boss})
	service._emit_verified_source_effect(option.skill, "success", target.combat_hit_position())
	# 아쿠아 샤크 of the 스피릿 upgrade: its rows give no tick time, so its own
	# earlier numbers stay (relations patch, local_design_missing12.json).
	if option.skill.has("shark_power"):
		var dealt: int = service.local_runtime.damage(option.skill, target, int(option.skill.shark_power), world.player.global_position)
		service.heal(option.skill, mini(dealt, int(option.skill.heal_on_hit)))

## A fixed amount past every reduction, given back as HP (SpellDrainHP).
func _drain(wave: Dictionary, target: TwilightMonster) -> void:
	if target == null: return
	var world: Node = service.world
	var before: int = target.hp
	target.take_damage(int(wave.base), false, "magic")
	if world.hp <= 0: return
	world.hp = mini(maxi(world.hp, world._effective_max_hp()), world.hp + int(maxi(0, before - target.hp) * float(wave.drain)))
	world._refresh_combat_hud()

## The linked row of the skill that is this wave's own spell (디그니티 has one
## picture for the single and one for the area hits).
func _effect_row(skill: Dictionary, spell: int) -> Dictionary:
	for row: Dictionary in LINKED_ROWS.rows_for(str(skill.id), service._own_source_effect_row(skill)):
		if int(row.ID) == spell: return row
	return {}

func tick(delta: float) -> void:
	_watch_weapon()
	# On the first frame in play, not behind the loading screen.
	if not _carried.is_empty() and service.world.field_map != null and not MAP_LOADING.busy(service.world):
		service.world.hud.append_log(_carried)
		tell(_carried)
		_carried = ""
		# Killed before the next autosave, it would be told again.
		service.world._request_deferred_save("carry_switches")
	if not _line.is_empty(): _land(maxi(hits_per_frame, ceili(float(_line_hits()) / LINE_FRAMES)))
	if _queue.is_empty(): return
	var world: Node = service.world
	for entry: Dictionary in _queue.duplicate():
		var option: Dictionary = entry.option
		if world.hp <= 0 or not is_same(entry.map, world.field_map) or (bool(option.get("toggle", false)) and not bool(service.toggles.get(str(option.record.id), false))):
			_queue.erase(entry)
			continue
		entry.due = float(entry.due) - delta
		if float(entry.due) > 0.0: continue
		_queue.erase(entry)
		_strike(entry)

func _strike(entry: Dictionary) -> void:
	var wave: Dictionary = entry.get("wave", {})
	if wave.has("needs") and (int(service.catalog.learned.get(wave.needs.learned, 0)) <= 0 or not service.world.active_skill_buffs.has(wave.needs.buff)): return
	var target: TwilightMonster = entry.target.get_ref()
	if target != null and (not is_instance_valid(target) or target.dead or target.life_id != int(entry.life_id)): target = null
	if entry.has("slow"):
		if target != null and not target.status_immunities.has("slow"): target.apply_slow(float(entry.slow.seconds), float(entry.slow.factor))
		return
	if wave.has("drain"):
		_drain(wave, target)
		return
	if target != null: entry.at = target.global_position
	var skill: Dictionary = entry.option.skill.duplicate()
	for field: String in ["heal", "mana", "hits", "status", "source_spell_ignores"]: skill.erase(field)
	skill.merge({"power":int(wave.base), "source_damage_dice":{"number":int(wave.get("dice", 0)), "sides":int(wave.get("sides", 1))},
		"source523_weapon_based":bool(wave.get("weapon", false)), "proc523":true, "attack_type":str(wave.get("attack_type", "melee")), "element":str(wave.get("element", "physical")),
		"shape":str(wave.get("shape", "single")), "source_spell":int(wave.get("spell", 0))}, true)
	if bool(wave.get("weapon_large_max", false)): skill["weapon_large_max"] = true
	if bool(wave.get("no_percent_reduction", false)): skill["source_spell_ignores"] = {"reduction_percent":true}
	# SpellAttackMultiple without damage rows: that many weapon attacks.
	if wave.has("multiple"): skill.merge({"hits":int(wave.multiple), "source523_weapon_attack":true}, true)
	var own_effect: Dictionary = _effect_row(skill, int(wave.spell)) if wave.has("effect") else {}
	if not own_effect.is_empty(): skill["source523_effect_row"] = own_effect
	if bool(wave.get("own_hits", false)): skill["hits"] = int(entry.option.skill.get("hits", 1))
	# Else the wave's own SpellClass row shows its sprites: a travelling or area
	# body once per wave, the explosion on each monster hit. A chain keeps the
	# skill's row, drawn from one target to the next.
	var row: Dictionary = _wave_row(entry.option, wave) if own_effect.is_empty() and not bool(wave.get("burst", false)) and not wave.has("jumps") else {}
	if not row.is_empty():
		skill["source523_effect_row"] = row
		_show_body(entry, row)
	if bool(wave.get("burst", false)):
		service._emit_verified_source_effect(skill, "impact", service.world.player.global_position)
		skill["source523_effect_row"] = {}
	if wave.has("caster_group") and not service._triggered_fx_hidden(true):
		var pictures: GDScript = service.local_runtime.EVENT_PICTURES
		pictures.group_event(service.world, int(wave.caster_group), service.world.player.global_position, pictures.facing_to(service.world, entry.at))
	var link: Vector2 = service.world.player.combat_projectile_origin() if wave.has("jumps") else Vector2.INF
	var waiting: bool = not _line.is_empty()
	for victim: TwilightMonster in _victims(entry, target):
		_line.append({"skill":skill, "wave":wave, "map":entry.map, "target":weakref(victim), "life_id":victim.life_id, "link":link})
		if bool(wave.get("fixed", false)): _line.back()["hit"] = _fixed_hit.bind(skill, int(wave.base))
		# A jump starts where the last one landed.
		if wave.has("jumps"): link = victim.combat_hit_position()
	if not waiting: _land(hits_per_frame)

## A wave whose original damage is in no table (헤라클레스): its former fixed
## amount, past the damage formula as before.
func _fixed_hit(victim: TwilightMonster, skill: Dictionary, amount: int) -> void:
	victim.take_damage(amount, false, "skill_pulse")
	service._emit_verified_source_effect(skill, "impact", victim.combat_hit_position())

## Hits of another owner's area (포텐셜) join the line: hit(victim) for each
## that still lives on this map when its turn comes.
func line_up(victims: Array, hit: Callable) -> void:
	var waiting: bool = not _line.is_empty()
	for victim: TwilightMonster in victims:
		_line.append({"skill":{}, "map":service.world.field_map, "target":weakref(victim), "life_id":victim.life_id, "hit":hit})
	if not waiting: _land(hits_per_frame)

func _hits(part: Dictionary) -> int: return maxi(1, int(part.skill.get("hits", 1)))

func _line_hits() -> int: return _line.reduce(func(sum: int, part: Dictionary) -> int: return sum + _hits(part), 0)

## The next hits of the line: whole targets, at least one.
func _land(budget: int) -> void:
	service.proc_depth += 1
	while not _line.is_empty() and budget > 0:
		var part: Dictionary = _line[0]
		if budget < _hits(part) and budget < hits_per_frame: break
		_line.pop_front()
		var victim: TwilightMonster = part.target.get_ref()
		if service.world.hp <= 0 or not is_same(part.map, service.world.field_map) or not is_instance_valid(victim) or victim.dead or victim.life_id != int(part.life_id): continue
		budget -= _hits(part)
		if part.has("hit"):
			part.hit.call(victim)
			continue
		var wave: Dictionary = part.wave
		service.hit_percent_ignore = float(wave.get("ignore_percent", 0))
		if part.skill.has("hits"): service._reference_hit_series(part.skill, victim)
		else: service.deal_damage(part.skill, victim, part.link)
		if str(wave.get("effect", "")) == "success": service._emit_verified_source_effect(part.skill, "success", victim.combat_hit_position())
	service.hit_percent_ignore = 0.0
	service.proc_depth -= 1

const SPELL_ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
## The effect row of a wave after the owned tiers' SpellTransformID; a wave
## without a spell ID runs its InvokeOption's own spell (썬더 플릭 107273).
func _wave_row(option: Dictionary, wave: Dictionary) -> Dictionary:
	if SPELL_ROWS.not_installed(): return {}
	var spell: int = int(wave.get("spell", 0))
	if spell <= 0: spell = int(SPELL_ROWS.row("InvokeOption", int(option.get("option", 0))).get("Param1", 0))
	if spell <= 0: return {}
	# Kept with the option, which is made again when learning changes.
	var rows: Dictionary = option.get_or_add("wave_rows", {})
	if not rows.has(spell): rows[spell] = _shown_row(service.catalog.source523.transformed_effect(spell, service.progression._owns, service.catalog.possible_owned_records()))
	return rows[spell]

## A SpellClass row when it selects an original effect, else {}.
func _shown_row(spell: int) -> Dictionary:
	var row: Dictionary = SPELL_ROWS.row("SpellClass", spell)
	return row if service._row_has_original_effect(row) else {}

func _show_body(entry: Dictionary, row: Dictionary) -> void:
	if not service.OPTION_PREFS.invoke_effects(): return
	var world: Node = service.world
	var preview: Variant = world.player.original_source_preview
	if int(row.get("CasterEffectSpriteID", 0)) > 0: preview.notify_current_source_spell_event(row, "cast", world.player.global_position, world.player.motion.facing8)
	# Without an explosion the hits show EffectSpriteID themselves (hit_effect_stage).
	if int(row.get("EffectSpriteID", 0)) <= 0 or int(row.get("EffectExplosionSpriteID", 0)) <= 0: return
	var at: Vector2 = world.player.global_position if str(entry.wave.get("shape", "single")) in ["cone", "self_circle"] else entry.at
	if preview.notify_current_source_spell_event(row, "effect", at, world.player.motion.facing8):
		var key: String = "row_effect:%d:effect" % int(row.ID)
		service.event_counts[key] = int(service.event_counts.get(key, 0)) + 1

## The recovery spell an option casts, for its sprites: the first shown row
## under its InvokeOption that restores HP (다크 웨이브 116384, 파푸리온 64951).
func _heal_row(option: Dictionary) -> Dictionary:
	if SPELL_ROWS.not_installed(): return {}
	if not option.has("heal_row"):
		option["heal_row"] = {}
		var pending: Array[int] = [int(SPELL_ROWS.row("InvokeOption", int(option.get("option", 0))).get("Param1", 0))]
		var seen: Dictionary = {}
		while not pending.is_empty() and seen.size() < 12:
			var spell: int = pending.pop_front()
			if spell <= 0 or seen.has(spell): continue
			seen[spell] = true
			var heals: bool = false
			for link: Dictionary in service.catalog.source523.spell_rows(spell):
				var name: String = str(link.type.get("Name", ""))
				if name in ["HPRestoration", "HPRestorationPercent", "RestorationID"]: heals = true
				elif name in ["SpellClassID", "NextSpellClassID", "AdditionalSpellClassID"]: pending.append(int(link.bonus.get("Value", 0)))
			var row: Dictionary = _shown_row(spell) if heals else {}
			if not row.is_empty():
				option["heal_row"] = row
				break
	return option.heal_row

func _chain(entry: Dictionary, target: TwilightMonster) -> Array[TwilightMonster]:
	var wave: Dictionary = entry.wave
	var option: Dictionary = entry.option
	var result: Array[TwilightMonster] = []
	if target == null: return result
	result.append(target)
	var reach: float = float(wave.jump_cells) * CELL
	var allowed := func(actor: TwilightMonster) -> bool:
		if bool(wave.get("behind", false)) and entry.direction.dot(actor.global_position - target.global_position) <= 0.0: return false
		return service.Catalog.SOURCE523.target_allowed(option.skill, actor) and (not option.has("against") or bool(actor.get_meta("is_player_combatant", false)) == (option.against == "player"))
	var last: TwilightMonster = target
	for jump: int in int(wave.jumps):
		var next: TwilightMonster = service.next_chain_target(last, result, reach, allowed)
		if next == null: break
		result.append(next)
		if jump == 0 and service.world.rng.randf() < float(wave.get("branch", 0)):
			var extra: TwilightMonster = service.next_chain_target(last, result, reach, allowed)
			if extra != null: result.append(extra)
		last = next
	return result

func _victims(entry: Dictionary, target: TwilightMonster) -> Array[TwilightMonster]:
	var wave: Dictionary = entry.wave
	var result: Array[TwilightMonster] = []
	var shape: String = str(wave.get("shape", "single"))
	if shape == "single":
		if target != null: result.append(target)
		return result
	if shape == "chain": return _chain(entry, target)
	var world: Node = service.world
	var from: Vector2 = world.player.global_position
	var center: Vector2 = entry.at if shape == "target_circle" else from
	var reach: float = float(wave.cells) * CELL
	for child: Node in world.monsters_root.get_children():
		if not child is TwilightMonster or child.dead or child.is_queued_for_deletion(): continue
		if child.global_position.distance_squared_to(center) > reach * reach: continue
		if shape == "cone" and absf(entry.direction.angle_to(from.direction_to(child.global_position))) > deg_to_rad(float(wave.angle) / 2.0) + 0.0001: continue
		if bool(wave.get("monsters_only", false)) and bool(child.get_meta("is_player_combatant", false)): continue
		if not service.Catalog.SOURCE523.target_allowed(entry.option.skill, child): continue
		if entry.option.has("against") and bool(child.get_meta("is_player_combatant", false)) != (entry.option.against == "player"): continue
		# "NPC 한정" around a main target of any kind.
		if bool(wave.get("others_monsters", false)) and child != target and bool(child.get_meta("is_player_combatant", false)): continue
		if world._has_line_of_sight_world(from, child.global_position): result.append(child)
	# SampleTargetMinCount / MaxCount: that many random targets (추정: evenly drawn).
	var limit: int = world.rng.randi_range(int(wave.sample[0]), int(wave.sample[1])) if wave.has("sample") else int(wave.get("targets", DEFAULT_TARGETS))
	# The struck target is hit even outside the sector (its spell reaches 8 cells).
	if bool(wave.get("always_target", false)) and target != null and not result.has(target): result.append(target)
	if result.size() <= limit: return result
	if bool(entry.option.get("random_targets", false)):
		for index: int in range(result.size() - 1, 0, -1):
			var other: int = world.rng.randi_range(0, index)
			var kept: TwilightMonster = result[index]
			result[index] = result[other]
			result[other] = kept
	else: result.sort_custom(func(a: TwilightMonster, b: TwilightMonster) -> bool: return a.global_position.distance_squared_to(center) < b.global_position.distance_squared_to(center))
	if (bool(wave.get("keeps_target", false)) or bool(wave.get("always_target", false))) and result.has(target):
		result.erase(target)
		result.push_front(target)
	result.resize(limit)
	return result
