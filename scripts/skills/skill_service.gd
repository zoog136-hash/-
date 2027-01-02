extends RefCounted
class_name TwilightOriginalSkillService
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const FINAL_BLOW = preload("res://scripts/crafting/patch523_final_blow.gd")
const STAT_EFFECTS = preload("res://scripts/progression/stat_effects523.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const HITCH_DRAWS = preload("res://scripts/boot/frame_hitch_draws.gd")
const ARCHIVED_ROWS = preload("res://scripts/skills/archived_rows523.gd")
const TURN_ROWS = preload("res://scripts/crafting/equipment_proc_spell523.gd")
const LINKED_ROWS = preload("res://scripts/skills/linked_effect_rows523.gd")
const AREA_BUNDLE = preload("res://scripts/skills/area_bundle523.gd")
const WEAK_ELEMENTAL = preload("res://scripts/skills/weak_elemental523.gd")
const MATERIAL_PAYMENT = preload("res://scripts/skills/skill_material_payment523.gd")
const USE_REFUSAL = preload("res://scripts/ui/use_refusal_text.gd")
const AUTO_AREA_TARGETS = preload("res://scripts/skills/auto_area_targets.gd")

const ORIGINAL_DEFENSE = preload("res://scripts/loot/equipment_original_defense523.gd")
const EQUIPMENT523_COMBAT = preload("res://scripts/equipment523/combat.gd")
const AMMO_FLIGHT = preload("res://scripts/animation/current523_ammo_flight.gd")
const WEAPON_AMMO = preload("res://scripts/shop/source523_ammo.gd")
const PATCH_AMMO = preload("res://scripts/loot/patch523_ammo.gd")
const WEAPON_SPELLS = preload("res://scripts/crafting/weapon_spell_buff523.gd")
const CURRENT523_EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const HEART_SEEKER := "lmref_8f924b6a5bd9ab0a"
const PUBLIC_PROFILES = preload("res://scripts/skills/reference_profiles523.gd")
const PUBLIC_COMBAT = preload("res://scripts/skills/reference_combat523.gd")
var public_combat := PUBLIC_COMBAT.new()
const LOCAL = preload("res://scripts/skills/local_skill_runtime.gd")
var local_runtime = LOCAL.new()
var estimated_nodes = preload("res://scripts/skills/estimated_nodes523.gd").new()
var progression = preload("res://scripts/skills/progression_runtime523.gd").new()
var spell_move = preload("res://scripts/skills/spell_move523.gd").new()
var attack_forms = preload("res://scripts/skills/attack_forms523.gd").new()
var stackable = preload("res://scripts/skills/stackable_spell523.gd").new()
const ITEM_OPTIONS = preload("res://scripts/item_options.gd")
const ORIGINAL_PROCS = preload("res://scripts/skills/original_procs523.gd")
var original_procs := ORIGINAL_PROCS.new()
var invokes = preload("res://scripts/skills/source_invokes523.gd").new()
const ELF523 = preload("res://scripts/skills/elf_original523.gd")
var elf523 := ELF523.new()
var elf_fire := preload("res://scripts/skills/elf_fire523.gd").new()
var gunner := preload("res://scripts/skills/gunner_runtime523.gd").new()
## Points of the target's percent reduction the running original proc ignores.
var hit_percent_ignore: float = 0.0
const Catalog = preload("res://scripts/skills/skill_catalog.gd")
const KEPT_TABLES = preload("res://scripts/resources/kept_table_sharing.gd")
const COOKED_ACTORS = preload("res://scripts/resources/cooked_actor_store.gd")
const Status = preload("res://scripts/skills/status_service.gd")
const VFX = preload("res://scripts/skills/skill_vfx.gd")
const Summons = preload("res://scripts/skills/summon_service.gd")
const SIEGE = preload("res://scripts/siege523/castle_rules.gd")
var catalog: TwilightOriginalSkillCatalog
var status: TwilightSkillStatusService = Status.new()
## The original pictures of running states (stun, sleep, auras).
var status_pictures := preload("res://scripts/skills/status_pictures523.gd").new(self)
var vfx: TwilightOriginalSkillVFX
var world: Node
var _auto_area_targets := AUTO_AREA_TARGETS.new()
var proc_depth: int = 0
var counter_depth: int = 0
## Drawing only: a skill that starts by itself outside trigger() and counter().
var triggered_fx: int = 0
var shields: Dictionary = {}
var stacks: Dictionary = {}
var marks: Dictionary = {}
var toggles: Dictionary = {}
var counter_counts: Dictionary = {}
var reference_hit_counts: Dictionary = {}
var reference_sense_elapsed: float = 0.0
var combat_elapsed: float = 100
var recovery_elapsed: float = 0
var relic_buff_signature: String = ""
var event_counts: Dictionary = {}
var last_evaded: bool = false
var equipment_links: Dictionary = {}
var equipment_balance: Dictionary = {}
var runtime_defaults: Dictionary = {}
var summons: TwilightOriginalSummonService = Summons.new()
var class_extras := preload("res://scripts/skills/class_extras523.gd").new()

func configure(owner: Node) -> void:
	world = owner
	catalog = Catalog.new()
	catalog.configure(owner)
	catalog.dressers = [ORIGINAL_PROCS.dress, ELF523.dress]
	ORIGINAL_PROCS.install(catalog)
	ELF523.install(catalog)
	elf523.configure(self)
	elf_fire.configure(self)
	var balances := Catalog.read_json("balance.json")
	equipment_balance = balances.get("equipment", {})
	runtime_defaults = balances.get("runtime_defaults", {})
	for entry: Dictionary in Catalog.read_json("equipment_links.json").get("records", []): equipment_links[str(entry.name)] = entry.links
	vfx = VFX.new()
	vfx.name = "OriginalSkillVFX"
	vfx.z_index = 12
	vfx.source_only_policy = _source_only_skill_presentation
	owner.add_child(vfx)
	summons.configure(self)
	local_runtime.configure(self)
	estimated_nodes.configure(self)
	class_extras.configure(self)
	spell_move.configure(owner)
	progression.configure(self)
	stackable.configure(self)
	original_procs.configure(self)
	invokes.configure(self)
	attack_forms.configure(self)
	gunner.configure(self)
	status.on_target_died = _source_target_died

## Seconds no enemy starts a strike at the player (어쌔신 82731 CannotBeTargeted, 2 s
## after its first dash). They keep their target and go on walking, and what was
## begun before lands (coordinator decision 2026-12-31). Each tick reads it from
## the running buff: a load, a death or a jump keeps the buff and clear()s this.
var untargetable: float = 0.0

func clear() -> void:
	untargetable = 0.0
	elf523.clear()
	elf_fire.clear()
	_urakan.clear()
	_auto_area_targets.clear()
	expire_spells.clear()
	_was_invisible = false
	dominated.clear()
	venom.clear()
	_drains.clear()
	estimated_nodes.clear()
	spell_move.clear()
	_spell_move_effect.clear()
	stages.clear()
	_waiting_chains.clear()
	stackable.clear()
	original_procs.clear()
	invokes.clear()
	gunner.clear()
	if progression.owner_ref!=null:progression.suspend()
	if local_runtime.world != null: local_runtime.suspend()
	summons.leave() # a map change or a jump: it follows; a load restores its own
	status.clear()
	status_pictures.clear()
	for id: String in shields.keys(): remove_guardian_shield_buff(id)
	shields.clear()
	stacks.clear()
	marks.clear()
	counter_counts.clear()
	reference_hit_counts.clear()
	reference_sense_elapsed = 0.0
	public_combat.clear()
	if is_instance_valid(vfx): vfx.clear()
	relic_buff_signature = ""

func tick(delta: float) -> void:
	vfx.set_detail(str(world.presentation_settings.get("effect_detail", "full")), bool(world.presentation_settings.get("limit_effect_count", false)))
	# Stage times for the phone record (523.681: skills 78 ms/s, no split).
	var stage: int = FRAME_HITCH.now()
	local_runtime.tick(delta)
	if not expire_spells.is_empty(): _tick_expire_spells(delta)
	_tick_invisibility()
	if not dominated.is_empty(): _tick_dominated(delta)
	if venom.waits(): venom.tick(delta)
	if not _drains.is_empty(): _tick_drains(delta)
	stage = FRAME_HITCH.detail_next("skills.local", stage)
	estimated_nodes.tick(delta)
	stage = FRAME_HITCH.detail_next("skills.estimated", stage)
	spell_move.tick(delta)
	_finish_spell_move_effect()
	if not stages.is_empty(): _tick_stages(delta)
	if not _waiting_chains.is_empty(): _tick_waiting_chains(delta)
	stage = FRAME_HITCH.detail_next("skills.move", stage)
	_keep_always_on()
	stackable.tick(delta)
	elf_fire.tick(delta)
	original_procs.tick(delta)
	invokes.tick(delta)
	gunner.tick(delta)
	stage = FRAME_HITCH.detail_next("skills.stackable", stage)
	status.tick(delta)
	status_pictures.tick(delta)
	stage = FRAME_HITCH.detail_next("skills.status", stage)
	summons.tick(delta)
	stage = FRAME_HITCH.detail_next("skills.summons", stage)
	progression.tick(delta)
	public_combat.tick_link(self, delta)
	stage = FRAME_HITCH.detail_next("skills.progression", stage)
	var staged: String = catalog.stage_step() if catalog != null else ""
	if not staged.is_empty():
		if staged == "taken":
			if world.has_method("_refresh_speed_modifiers"): world._refresh_speed_modifiers()
			if world.has_method("_update_hud"): world._update_hud("skill_service.tick")
		stage = FRAME_HITCH.detail_next("skills.card_stages", stage)
	elif catalog != null and catalog._plain523 != null and catalog._plain523.share_profile_values_step():
		stage = FRAME_HITCH.detail_next("skills.share_profiles", stage)
	elif catalog != null and catalog.source523 != null and world.get("spell_group_conversion") != null and world.spell_group_conversion.lock_profiles_step(catalog._plain523):
		stage = FRAME_HITCH.detail_next("skills.lock_profiles", stage)
	elif catalog != null and _prepare_hit_step():
		stage = FRAME_HITCH.detail_next("skills.prepare_hit", stage)
	elif KEPT_TABLES.step(world):
		stage = FRAME_HITCH.detail_next("skills.share_tables", stage)
	elif COOKED_ACTORS.compact_effect_index_step():
		stage = FRAME_HITCH.detail_next("skills.share_tables", stage)
	combat_elapsed += delta
	recovery_elapsed += delta
	untargetable = 0.0
	refresh_relic_buffs()
	stage = FRAME_HITCH.detail_next("skills.relic", stage)
	for id: String in shields.keys():
		shields[id].remaining -= delta
		if float(shields[id].remaining) <= 0:
			shields.erase(id)
			remove_guardian_shield_buff(id)
	for id: String in stacks.keys():
		stacks[id].remaining -= delta
		if float(stacks[id].remaining) > 0: continue
		# Original stacks run out one at a time (original_procs523).
		if stacks[id].has("decay") and int(stacks[id].count) > 1:
			stacks[id].count -= 1
			stacks[id].remaining += float(stacks[id].decay)
		else: stacks.erase(id)
	for key: int in marks.keys():
		marks[key].remaining -= delta
		var target: Node = marks[key].target.get_ref()
		if not Status.same_life(marks[key], target) or target.dead or float(marks[key].remaining) <= 0: marks.erase(key)
	if _urakan.active: _urakan.tick(self,delta)
	if not world.active_skill_buffs.is_empty() and hit_stat("moveAttack") > 0.0: move_attack.tick(world,delta)
	_tick_buff_rules(delta)
	var ended: bool = false
	for name: String in world.active_skill_buffs.keys():
		var buff: Dictionary = world.active_skill_buffs[name]
		var id := str(buff.get("skill_id", ""))
		if id.is_empty(): continue
		var stats: Dictionary = buff.get("skill_stats", {})
		if stats.has("cannotBeTargeted"): untargetable = maxf(untargetable, float(buff.get("remaining", 0.0)))
		if buff.has("reference_pulse"): PUBLIC_COMBAT.pulse(self, name, buff, delta)
		if buff.has("upkeep_items"):
			# The materials of each second (도펠겡어 킹); without them the buff ends.
			buff["upkeep_clock"] = float(buff.get("upkeep_clock", 0.0)) + delta
			if float(buff.upkeep_clock) >= 1.0:
				buff.upkeep_clock -= 1.0
				if not original_procs._pay(id, buff.upkeep_items, true):
					# Only a missing material ends it: BuffClass 76802 / 74442 name no
					# stun, hold or 석화 that does. A save on its way pays next second.
					var short: String = str(material_plan({"id":id, "mp":0, "hp":0, "items":buff.upkeep_items}).reason)
					if not short.is_empty():
						dispel_active_buff(name)
						original_procs.tell("%s OFF · %s" % [name, short])
						ended = true
						continue
		if stats.has("hpPerSecond"):
			buff["regen_clock"] = float(buff.get("regen_clock", 0.0)) + delta
			if float(buff.regen_clock) >= 1.0:
				buff.regen_clock -= 1.0
				if world.hp > 0: world.hp = mini(world._effective_max_hp(), world.hp + int(stats.hpPerSecond))
		var drain := float(buff.get("drain_mp_percent", 0))
		if drain > 0:
			buff["drain_clock"] = float(buff.get("drain_clock", 0)) + delta
			if float(buff.drain_clock) >= 1:
				buff.drain_clock -= 1
				world.mp = maxi(0, world.mp - maxi(maxi(1, int(buff.get("drain_mp_min", 1))), int(ceil(world._effective_max_mp() * drain))))
				if world.mp <= 0: world.active_skill_buffs.erase(name)
		if not world.active_skill_buffs.has(name):
			vfx.remove_persistent(id)
			ended = true
		elif bool(buff.get("reference_stationary", false)) and world.player.global_position.distance_squared_to(buff.reference_origin) > 49:
			world.active_skill_buffs.erase(name)
			ended = true
	if ended: _buffs_changed() # its speed and look go with it
	stage = FRAME_HITCH.detail_next("skills.timers", stage)
	refresh_buff_visuals()
	FRAME_HITCH.detail("skills.buff_visuals", stage)
	if recovery_elapsed >= 1:
		recovery_elapsed -= 1
		# Mode and delay are plain fields; catalog.enabled() (ownership, level,
		# spell group, weapon) is checked only for recovery skills that are due.
		# Checking it first walked every catalog record each second (the
		# periodic "스킬" frame cost).
		for record: Dictionary in catalog.class_records():
			if record.get("mode") != "recovery" or combat_elapsed < float(record.get("combat_delay", 5)): continue
			if catalog.enabled(record): heal(record, int(record.get("heal", 5)))
		var hp_regen := int(stat("hpRegen"))
		var mp_regen := int(stat("mpRegen"))
		if hp_regen > 0: world.hp = mini(world._effective_max_hp(), world.hp + hp_regen)
		if mp_regen > 0: world.mp = mini(world._effective_max_mp(), world.mp + mp_regen)
		if world.job_class == "암흑기사":
			reference_sense_elapsed += 1.0
			if reference_sense_elapsed >= 5.0:
				reference_sense_elapsed = 0.0
				_reference_sense_low_health()

func _reference_sense_low_health() -> void:
	if not is_instance_valid(world.player) or world.hp <= 0 or stat("referenceSense") <= 0: return
	var sense := catalog.record_for("다크 아이")
	for target: TwilightMonster in targets({"shape":"self_circle","radius":165.0,"targets":4},null):
		if target.hp * 3 > target.max_hp: continue
		_emit_verified_source_effect(sense, "success", target.combat_hit_position())
		break

func refresh_buff_visuals() -> void:
	# Map transitions cancel pending hits, while retained buffs regain their aura.
	# In source-only mode maintain() cannot start a persistent substitute.
	# Keep reconciling any already tracked visuals until they are retired.
	if vfx.persistent.is_empty() and (world.active_skill_buffs.is_empty() or vfx._source_only()): return
	var retained: Dictionary = {}
	for buff: Dictionary in world.active_skill_buffs.values():
		var id := str(buff.get("skill_id", ""))
		var base := catalog.record_for(id)
		if base.is_empty() or not catalog.enabled(base) or float(buff.get("remaining", 0)) <= 0: continue
		retained[id] = true
		if vfx.persistent.has(id): vfx.persistent[id].remaining = float(buff.remaining)
		else: vfx.maintain(id, world.player, float(buff.remaining))
	for id: String in vfx.persistent.keys():
		if not retained.has(id): vfx.remove_persistent(id)

func refresh_buffs_after_learning(learned_id: String) -> void:
	# An upgrade can be learned while its base buff is already active. Resolve
	# that family's stats before the learning transaction updates HUD/save data;
	# this is not a cast and must not refresh time, costs or unrelated buffs.
	if catalog.relations.get(learned_id, {}).get("upgrades_from") == null: return
	var family: Dictionary = {}
	var cursor := learned_id
	while not cursor.is_empty() and not family.has(cursor):
		family[cursor] = true
		var parent: Variant = catalog.relations.get(cursor, {}).get("upgrades_from")
		cursor = str(parent) if parent != null else ""
	for buff: Dictionary in world.active_skill_buffs.values():
		var id := str(buff.get("skill_id", ""))
		if not family.has(id): continue
		var base := catalog.record_for(id)
		if base.is_empty() or not catalog.owned(base): continue
		var skill := catalog.resolve(base)
		buff["skill_stats"] = skill.get("stats", {}).duplicate(true)
		buff["speed"] = float(buff.skill_stats.get("speed", 1))
	hit_stats_dirty = true

func refresh_relic_buffs() -> void:
	var signature: String = catalog._projection_signature()
	if signature == relic_buff_signature: return
	relic_buff_signature = signature
	hit_stats_dirty = true
	for name: String in world.active_skill_buffs:
		var buff: Dictionary = world.active_skill_buffs[name]
		var base: Dictionary = catalog.record_for(str(buff.get("skill_id", "")))
		if base.is_empty() or _invoked_buff(name) or not (catalog.RELIC_LEVELS.EFFECTS.needs_buff_refresh(base) or buff.has("source_buff_class_id")): continue
		var skill: Dictionary = catalog._resolved_reference(base)
		# A weapon or level row of the original buff may count differently now:
		# 버서커스 (54513, staff) gives nothing while another weapon is held. A
		# second buff worn under the same skill keeps its own rows.
		if skill.has("source_self_buff523"):
			if int(buff.get("source_buff_class_id", skill.source_self_buff523.buff_id)) != int(skill.source_self_buff523.buff_id): continue
		elif not catalog.RELIC_LEVELS.EFFECTS.needs_buff_refresh(base): continue
		if buff.has("still_stats"): buff["still_stats"] = skill.get("stats", {}).duplicate(true); continue
		buff["skill_stats"] = local_runtime.berserk_stats(skill) if str(skill.get("local_kind", "")) == "berserk" else skill.get("stats", {}).duplicate(true)
		buff["speed"] = float(buff.skill_stats.get("speed", 1))
	# Never extend remaining time, cast, spend, heal or write a save on refresh.
	world.hp = mini(world.hp, world._effective_max_hp())
	world.mp = mini(world.mp, world._effective_max_mp())
	world._refresh_speed_modifiers()
	if world.player != null: world.player.set_skill_speed_multiplier(world._active_skill_speed_multiplier())

func stat(key: String) -> float:
	refresh_relic_buffs()
	var result: float = catalog.stat(key) + original_procs.stat(key) + local_runtime.stat(key)
	if key=="lfe" and world.get("growth")!=null: result += world.growth.bonus("life:flat")
	if key=="lfe": result += EQUIPMENT523_COMBAT.lfe(world._all_equipped_records())
	if key=="mpRegenOverWeightPct" and world.has_method("worn_bonus"): result += float(world.worn_bonus("mp_regen_over_weight_pct"))
	for buff: Dictionary in world.active_skill_buffs.values():
		if key in ["attackSpeed", "castSpeed", "moveSpeedPct"] and haste_outranked(buff): continue
		if buff.has("skill_id"): result += float(buff.get("skill_stats", {}).get(key, 0))
	for entry: Dictionary in stacks.values(): result += float(entry.get("stats", {}).get(key, 0)) * float(entry.get("count", 0))
	if not class_extras.guard.is_empty(): result += class_extras.guard_stat(key)
	# ConstantData 52701 MaxLifeAttribute.
	return minf(result, float(ORIGINAL_DEFENSE.max_life())) if key == "lfe" else result

## The original BuffClass of a running 1단 가속 spell (헤이스트) lost to a worn
## haste item (world.speed_buff_outranked).
var _buff_classes: Dictionary = {}
func haste_outranked(buff: Dictionary) -> bool:
	if not buff.has("skill_id") or world.get("equipment_buff523") == null or world.equipment_buff523.speed_priority(27) <= 0: return false
	var id: String = str(buff.skill_id)
	if not _buff_classes.has(id): _buff_classes[id] = ORIGINAL_DEFENSE.spell_buff_class(int(catalog.source523.bindings.get("skills", {}).get(id, {}).get("spell_id", 0)))
	return world.speed_buff_outranked(_buff_classes[id]) # never by its own priority

## Keys only a few original rows give (critical damage, reduction ignore, attack
## range ...) and every hit asks for: their totals over the learned passives and
## the worn skill buffs, made again only when one of those changes. Empty for a
## character without any, so a hit asks once and is done.
const HIT_STATS: Array[String] = ["reductionIgnore","meleeReductionIgnore","rangedReductionIgnore","magicReductionIgnore",
	"reductionIgnorePct","meleeReductionIgnorePct","rangedReductionIgnorePct","magicReductionIgnorePct",
	"meleeCritDamage","rangedCritDamage","magicCritDamage","elementFlat_fire","elementFlat_water","elementFlat_wind","elementFlat_earth",
	"undeadDamageMax","meleeDamageVsStunned","attackDrainHp","criticalDrainHp","finalBlowChance","finalBlowScale","magicShieldPierce","potionDecreaseResistPct",
	"moveAttack","cannotLoot",
	"poisonDamageReductionPct","hitHealPct","counterEvadePct","ignoreCounterDamage","voidEvasion_melee","voidEvasion_ranged","weaponRangeAll"]
const HIT_STAT_FAMILIES: Array[String] = ["weaponRange","scytheDistanceDamage","counterIgnore"]
var hit_stats_dirty: bool = true
## Counts the rebuilds: the invoke lists (source_invokes523) follow it.
var hit_stats_version: int = 0
## The cells an original row gives the held weapon (0: none), and cells on top.
var weapon_range: Vector2i = Vector2i.ZERO
var _hit_stats: Dictionary = {}
var _hit_stats_worn: Dictionary = {}
var _hit_stats_count: int = -1
var _hit_stats_build: int = -1
var _hit_stats_revision: int = -1
var _hit_stats_learned: int = -1
var _hit_stats_weapon: Variant = null

func hit_stats() -> Dictionary:
	var index: Catalog = catalog
	# The same check as the index's own, without its signature hashes.
	if not hit_stats_dirty and _hit_stats_build == index.stat_rebuild_count and _hit_stats_revision == index.revision and _hit_stats_learned == index.learned.size() \
		and is_same(_hit_stats_weapon, world.equipped_items.get("weapon")) and is_same(_hit_stats_worn, world.active_skill_buffs) \
		and _hit_stats_count == world.active_skill_buffs.size() and not index.stat_signature.is_empty(): return _hit_stats
	refresh_relic_buffs()
	runaway.refresh()
	catalog._ensure_stat_index()
	_hit_stats = {}
	_add_hit_stats(catalog.static_stat_totals)
	for buff: Dictionary in world.active_skill_buffs.values():
		if buff.has("skill_id"): _add_hit_stats(buff.get("skill_stats", {}))
	var weapon: int = catalog.source_weapon_type_id()
	weapon_range = Vector2i(maxi(int(_hit_stats.get("weaponRange%d" % weapon, 0)), int(_hit_stats.get("weaponRangeAll", 0))), int(_hit_stats.get("weaponRangeAdd%d" % weapon, 0)))
	_hit_stats_worn = world.active_skill_buffs
	_hit_stats_count = world.active_skill_buffs.size()
	_hit_stats_build = catalog.stat_rebuild_count
	_hit_stats_revision = catalog.revision
	_hit_stats_learned = catalog.learned.size()
	_hit_stats_weapon = world.equipped_items.get("weapon")
	hit_stats_dirty = false
	hit_stats_version += 1
	return _hit_stats

func _add_hit_stats(stats: Dictionary) -> void:
	for key: String in stats:
		if key in HIT_STATS or HIT_STAT_FAMILIES.any(func(family: String) -> bool: return key.begins_with(family)):
			_hit_stats[key] = Catalog.joined(key, float(_hit_stats.get(key, 0.0)), float(stats[key]))

func hit_stat(key: String) -> float: return float(hit_stats().get(key, 0.0))

## MeleeDamageOnTargetStunned on every melee hit, a skill's hits included (as
## the other flat melee damage); ScytheDamageBonusByDistance on ordinary ones.
func target_melee_damage(target: TwilightMonster, ordinary: bool) -> int:
	var worn: Dictionary = hit_stats()
	if worn.is_empty(): return 0
	var result: int = int(worn.meleeDamageVsStunned) if worn.has("meleeDamageVsStunned") and target.is_stunned() else 0
	if ordinary and world.job_class == "사신" and catalog.source_weapon_type_id() == SCYTHE_TYPE: result += int(worn.get("scytheDistanceDamage%d" % world._weapon_cell_distance(target), 0))
	return result
const SCYTHE_TYPE := 84

## Whether this original counter (InvokeOption `option_id` of a monster) is
## avoided: CounterBarrierEvadePercent, IgnoreCounterBarrierProbability.
func counter_avoided(option_id: int) -> bool:
	if local_runtime.riposte.passes(option_id): return true
	var worn: Dictionary = hit_stats()
	var percent: float = float(worn.get("counterEvadePct", 0)) + float(worn.get("counterIgnore%d" % option_id, 0)) if not worn.is_empty() else 0.0
	return percent > 0.0 and world.rng.randf() * 100.0 < percent

## The SpellClass that strikes with this hit: the one its maker names, the one
## a repeat or a shot runs, the one that holds the damage rows, the one in the
## place of the cast, the record's own. 0 = no original spell.
static func hit_spell(skill: Dictionary) -> int:
	for key: String in ["source_spell", "source_transformed_effect_id", "execution_spell_id"]:
		if skill.has(key): return int(skill[key])
	var dice: Variant = skill.get("source_damage_dice")
	if dice is Dictionary and dice.has("damage_spell_id"): return int(dice.damage_spell_id)
	var own: Variant = skill.get("source523")
	return int(own.get("replaced_by", own.get("spell_id", 0))) if own is Dictionary else 0

## Whether this spell's hit passes a counter barrier that has just stopped it
## (SpellBonus IgnoreCounterBarriorProb, BonusType 6964: 64 spells, 25 or 100 %).
func spell_passes_counter(spell_id: int) -> bool:
	if spell_id <= 0: return false
	var generation: int = Catalog.SOURCE523.SOURCE_ROWS.cache_generation()
	if generation != _counter_pass_generation: _counter_pass.clear(); _counter_pass_generation = generation
	if not _counter_pass.has(spell_id): _counter_pass[spell_id] = _read_counter_pass(spell_id)
	var chance: float = _counter_pass[spell_id]
	return chance > 0.0 and (chance >= 1.0 or world.rng.randf() < chance)

var _counter_pass: Dictionary[int, float] = {}
var _counter_pass_generation: int = -1
## A spell that strikes nothing itself and only runs the one that does
## (트리니티 97332 -> 96262) goes by that one's row.
func _read_counter_pass(spell_id: int) -> float:
	var source523 = catalog.source523
	if Catalog.SOURCE523.SOURCE_ROWS.not_installed(): return 0.0
	var value: int = source523._spell_value(spell_id, "IgnoreCounterBarriorProb")
	if value <= 0 and int(source523.spell_flag_values(spell_id).attack_type) == 0:
		value = source523._spell_value(int(source523.original_damage_values(spell_id).get("spell_id", 0)), "IgnoreCounterBarriorProb")
	return clampf(float(value) / 1000000.0, 0.0, 1.0)

## The part of a counter's damage that is left (Defence_Decrease_Counter_Damage).
func counter_damage_left() -> float:
	var left: float = 1.0
	if hit_stat("ignoreCounterDamage") > 0.0: return 0.0
	for invoke: Dictionary in invokes.of("counter_damage"):
		if world.rng.randf() >= float(invoke.chance): continue
		left *= clampf(1.0 - float(invoke.percent) / 100.0, 0.0, 1.0)
		invokes.show(int(invoke.option_id), world.player, null)
	return left

## Worn buffs that end on this event (BuffClass IsEraseOn*), except `keep`.
func end_buffs(flag: String, keep: String = "") -> void:
	var ended: bool = false
	for name: String in world.active_skill_buffs.keys():
		if name == keep or not bool(world.active_skill_buffs[name].get(flag, false)): continue
		world.active_skill_buffs.erase(name)
		ended = true
	if ended: _buffs_changed()

func _buffs_changed() -> void:
	hit_stats_dirty = true
	world._refresh_skill_stealth_visual()
	world._refresh_speed_modifiers()
	if world.player != null: world.player.set_skill_speed_multiplier(world._active_skill_speed_multiplier())

## A worn buff that stops the automatic system (CannotUseAutoSystem).
func auto_paused() -> bool:
	for buff: Dictionary in world.active_skill_buffs.values():
		if bool(buff.get("no_auto", false)): return true
	return false

## The exclusive BuffGroup of `skill`'s buff is held by a stronger worn buff.
func buff_outranked(skill: Dictionary) -> bool:
	var group: Array = _group_flags(skill).get("source_buff_group", [])
	if group.is_empty(): return false
	if _item_group_priority(int(group[0])) > int(group[1]): return true
	for name: String in world.active_skill_buffs:
		var other: Array = world.active_skill_buffs[name].get("source_buff_group", [])
		if name != str(skill.name) and not other.is_empty() and int(other[0]) == int(group[0]) and int(other[1]) > int(group[1]): return true
	return false

## The highest priority among the running skill buffs of an exclusive BuffGroup,
## -1 for none.
func group_priority(group: int) -> int:
	var found: int = -1
	for buff: Variant in world.active_skill_buffs.values():
		if not buff is Dictionary or float(buff.get("remaining", 0)) <= 0: continue
		var held: Variant = buff.get("source_buff_group")
		if held is Array and held.size() == 2 and int(held[0]) == group: found = maxi(found, int(held[1]))
	return found

## 카운터 매직's record names no buff row of its own.
func _group_flags(skill: Dictionary) -> Dictionary:
	var flags: Dictionary = skill.get("buff_flags", {})
	if not flags.is_empty() or str(skill.get("id", "")) != invokes.COUNTER_MAGIC: return flags
	var group: Dictionary = catalog.source523.buff_group_of(invokes.COUNTER_MAGIC)
	return {"source_buff_class_id":int(group.buff_id), "source_buff_group":[int(group.id), int(group.priority)]} if not group.is_empty() else {}

## Move speed percent while out of combat (NonCombatBuff).
func peace_speed_percent() -> float:
	return float(catalog.peace_speed[0]) if catalog.peace_speed.size() == 2 and combat_elapsed >= float(catalog.peace_speed[1]) else 0.0

## SubstitueHealForPercent / MaxDamage: part of the damage taken comes back
## until the buff has given its maximum, then it ends.
func heal_from_damage(amount: int) -> void:
	if not hit_stats().has("hitHealPct"): return
	for name: String in world.active_skill_buffs.keys():
		var buff: Dictionary = world.active_skill_buffs[name]
		var percent: float = float(buff.get("skill_stats", {}).get("hitHealPct", 0))
		if percent <= 0.0: continue
		var given: int = int(buff.get("hit_healed", 0))
		var heal_amount: int = mini(int(amount * percent / 100.0), int(buff.skill_stats.get("hitHealMax", 0)) - given)
		if heal_amount > 0: world.hp = mini(world._effective_max_hp(), world.hp + heal_amount)
		buff["hit_healed"] = given + maxi(0, heal_amount)
		if int(buff.hit_healed) >= int(buff.skill_stats.get("hitHealMax", 0)): world.active_skill_buffs.erase(name)

var _peaceful: bool = false
func _tick_buff_rules(delta: float) -> void:
	var peaceful: bool = peace_speed_percent() > 0.0
	var changed: bool = peaceful != _peaceful
	_peaceful = peaceful
	for name: String in world.active_skill_buffs.keys():
		var buff: Dictionary = world.active_skill_buffs[name]
		if not bool(buff.get("break_on_move", false)): continue
		var here: Vector2 = world.player.global_position
		var moved: bool = buff.get("stood_at", here) is Vector2 and here.distance_squared_to(buff.get("stood_at", here)) > 1.0
		buff["stood_at"] = here
		var after: Dictionary = buff.get("after_move", {})
		if after.is_empty():
			if moved: world.active_skill_buffs.erase(name); changed = true
		elif moved:
			if not buff.has("still_stats"): buff["still_stats"] = buff.skill_stats; buff["skill_stats"] = after.stats.duplicate(); changed = true
			buff["held_for"] = 0.0
		elif buff.has("still_stats"):
			buff["held_for"] = float(buff.get("held_for", 0.0)) + delta
			if float(buff.held_for) >= float(after.hold): buff["skill_stats"] = buff.still_stats; buff.erase("still_stats"); changed = true
	if changed: _buffs_changed()

func equipment_modifier(skill: Dictionary, key: String) -> float:
	var result := 0.0
	for record: Dictionary in world._all_equipped_records():
		for entry: Dictionary in record.get("skill_modifiers", []):
			if str(entry.get("skill_id", "")) in ["*", str(skill.id)] or str(entry.get("skill_name", "")) == str(skill.name):
				result += float(entry.get(key, 0))
	return result

## The 523 shop's arrows and bullets are held by their own name ("은 탄환
## (각인)"); the cost says only 화살 / 총알. The worn ones pay, as they do for
## normal attacks; nothing else in the bag is spent for them.
func worn_shop_ammo(item: String) -> Array:
	if item not in ["화살","총알"] or not world.has_method("_current_ammo_name"): return []
	var worn: String = world._current_ammo_name()
	if worn.is_empty() or worn == item or worn != str(world.get("equipped_ammo")): return []
	var record: Dictionary = load("res://scripts/loot/current523_native_stack.gd").call("ammo_record",world,worn)
	return [worn] if str(preload("res://scripts/shop/source523_ammo.gd").definition(record).get("family","")) == item else []

## The last answer for each cost: "" when it can be paid, else its refusal.
## AUTO asks the same skills again and again, and each answer read the original
## bindings and proved the stacks of the bag. They hold until the bag, a lock or
## another input below differs; a count edited in place differs too. A period
## that runs out is seen within a minute. A payment never uses a remembered
## "yes": material_plan() proves the stacks it takes.
var _material_answers: Dictionary = {}
var _material_inputs: Array = []
## Test switch: false asks the bag every time, as before.
var material_answers_kept: bool = true
## How often the bag was really read (tests).
var material_scans: int = 0

## "" when the answer may not be kept: a test host without a counted bag, and
## the ammunition, whose owner also reads the worn stack and 무형 화살.
func _material_key(skill: Dictionary) -> String:
	if not material_answers_kept or not "ownership_revision" in world or not "ui_preferences" in world: return ""
	var items: Dictionary = skill.items
	var ammo: String = str(world.get("equipped_ammo"))
	for item: String in items:
		if item in AMMUNITION or item == ammo: return ""
	var inputs: Array = [world.ownership_revision, world.inventory.hash(), world.item_instances.size(), world.ui_preferences.get("item_locks", {}).hash(),
		world.get("job_class"), world.get("level"), ammo, catalog.get("revision"), world.ui_preferences.get("patch523_source_clock_offset_minutes"), int(Time.get_unix_time_from_system() / 60.0)]
	if inputs != _material_inputs:
		_material_inputs = inputs
		_material_answers.clear()
	return str(items, skill.get("source523", {}).get("applied", []).has("materials"))

## Why the materials of `skill` cannot be paid now; "" when they can.
func material_reason(skill: Dictionary) -> String:
	if skill.get("items", {}).is_empty(): return ""
	var key: String = _material_key(skill)
	if not key.is_empty() and _material_answers.has(key): return str(_material_answers[key].get("reason", ""))
	return str(material_plan(skill).reason)

func material_plan(skill: Dictionary) -> Dictionary:
	var key: String = "" if skill.get("items", {}).is_empty() else _material_key(skill)
	if not key.is_empty() and not _material_answers.get(key, {}).is_empty(): return _material_answers[key].duplicate(true)
	var plan: Dictionary = _read_materials(skill)
	if not key.is_empty(): _material_answers[key] = {} if str(plan.reason).is_empty() else plan.duplicate(true)
	return plan

func _read_materials(skill: Dictionary) -> Dictionary:
	var spent: Dictionary = {}
	var invisible: bool = false
	var physical_ammo: Dictionary={};var physical_materials: Array=[]
	var items: Dictionary = skill.get("items", {})
	if items.is_empty(): return {"reason":"","spent":spent,"physical_ammo":physical_ammo,"physical_materials":physical_materials}
	material_scans += 1
	var original_owner: Script=load("res://scripts/loot/current523_native_stack.gd")
	for item: String in items:
		if item in ["화살", str(world.get("equipped_ammo"))] and world.has_method("_shoots_invisible_arrow") and world._shoots_invisible_arrow(int(items[item])):
			invisible = true
			continue
		var remaining: int = int(items[item])
		var ammo: Dictionary=original_owner.call("original_skill_ammo",world,item,remaining)
		if ammo.get("handled",false):
			if not ammo.get("ok",false) or not physical_ammo.is_empty():return {"reason":str(ammo.get("reason","하나의 스킬에서 서로 다른 실제 탄약 선택은 미지원")),"spent":{}}
			physical_ammo=ammo;continue
		for key: String in worn_shop_ammo(item) + Array(Catalog.SOURCE523.inventory_keys(skill, item)):
			# A receipted physical stack of an original name is its owner's to spend.
			if key.contains(" · 원본#") and world.get("item_instances") is Dictionary and (world.get("item_instances") as Dictionary).values().any(func(entry: Variant) -> bool: return entry is Dictionary and str(entry.get("name","")) == key): continue
			var available: int = maxi(0,int(world.inventory.get(key,0))-int(spent.get(key,0)))
			if available > 0 and _material_locked(item,key): continue
			var amount: int = mini(remaining,available)
			if amount > 0: spent[key] = int(spent.get(key,0)) + amount
			remaining -= amount
		if remaining > 0:
			var original: Dictionary=original_owner.call("plan_spell_material",world,skill,item,remaining)
			# The player reads the original "%param%(이)(가) 부족합니다." with the
			# material's name; the owner's reason stays in the quote for logs.
			if not original.get("ok",false):
				var why: String = str(original.get("reason","")) if original.get("handled",false) else "%s %d개 필요" % [item,int(skill.items[item])]
				return {"reason":USE_REFUSAL.locked(item) if _locked_stock(skill,item) else USE_REFUSAL.material(item),"spent":{},"owner_reason":why}
			physical_materials.append_array(original.requests)
	var plan: Dictionary = {"reason":"","spent":spent,"physical_ammo":physical_ammo,"physical_materials":physical_materials}
	# 무형 화살 (엘리멘탈 웨폰) instead of the arrows of this cast.
	if invisible: plan["invisible_arrow"] = true
	return plan

## A locked stack is no skill's to spend (user decision 2026-12-31; a physical
## original stack is refused by its own owner). The ammunition is what a normal
## attack shoots too, and no original text locks it: it goes on.
const AMMUNITION: Array[String] = ["화살", "총알"]
func _material_locked(item: String, key: String) -> bool:
	return item not in AMMUNITION and world.has_method("_item_locked") and world._item_locked(key)

## Whether some of the material that is short lies behind a lock.
func _locked_stock(skill: Dictionary, item: String) -> bool:
	if item in AMMUNITION or not world.has_method("_item_locked"): return false
	var locks: Dictionary = world.ui_preferences.get("item_locks", {})
	if locks.is_empty(): return false
	var keys: Array = Catalog.SOURCE523.inventory_keys(skill, item)
	for reference: String in locks:
		if not bool(locks[reference]): continue
		var name: String = reference.get_slice("@@@", 0)
		if int(world.inventory.get(name, 0)) > 0 and (name in keys or name.get_slice(" · 원본#", 0) in keys): return true
	return false

## What an automatic cast must leave (auto_hunt_rules); 0 for casts by hand.
var auto_reserve_hp: int = 0
var auto_reserve_mp: int = 0

func cost_reason(skill: Dictionary, quote_materials: bool = true) -> String:
	if not str(skill.get("source523_block_reason", "")).is_empty(): return str(skill.source523_block_reason)
	if bool(skill.get("runtime_blocked", false)): return Catalog.CURRENT.blocked_reason(skill)
	var estimate_reason: String = estimated_nodes.cost_reason(skill)
	if not estimate_reason.is_empty(): return estimate_reason
	var ammo_reason: String=progression.ammo_problem(skill)
	if not ammo_reason.is_empty():return ammo_reason
	if world.mp < STAT_EFFECTS.skill_mp(world, skill): return "MP 부족"
	if world.hp <= int(skill.get("hp", 0)): return "HP 부족"
	if auto_reserve_mp > 0 and int(skill.get("mp", 0)) > 0 and world.mp - STAT_EFFECTS.skill_mp(world, skill) < auto_reserve_mp: return "최소 잔여 MP"
	if auto_reserve_hp > 0 and int(skill.get("hp", 0)) > 0 and world.hp - int(skill.hp) < auto_reserve_hp: return "최소 잔여 HP"
	if skill.get("source523", {}).get("applied", []).has("mana") and world.mp >= world._effective_max_mp(): return "MP가 이미 가득 참"
	return material_reason(skill) if quote_materials else ""

func spend(skill: Dictionary, changed: Variant = null, area_quote: Dictionary = {}) -> bool:
	# Check admission before scanning the bag, then use this exact quote.
	# Physical ownership and the saved payload are revalidated by their owner.
	if not cost_reason(skill, false).is_empty(): return false
	var quoted_native: bool = not area_quote.get("physical_materials", []).is_empty() and area_quote.get("physical_ammo", {}).is_empty()
	var plan: Dictionary = area_quote if quoted_native else material_plan(skill)
	if not str(plan.get("reason","")).is_empty():return false
	if plan.has("invisible_arrow"): skill["invisible_arrow"] = true
	elif str(skill.get("attack_type", "")) == "ranged" and not skill.get("items", {}).is_empty() and world.has_method("_elemental_weapon") and world._elemental_weapon().has("arrow"):
		# The last arrows still hit as themselves, not as 무형 화살.
		skill["paid_arrow"] = {"shop":WEAPON_AMMO.selected(world, "화살"), "profile":PATCH_AMMO.profile(world._find_catalog_item_record(str(world.equipped_ammo)))}
	# The ammunition and material owners pay the MP written in the skill they get.
	var final_mp: int = STAT_EFFECTS.skill_mp(world, skill)
	var physical: Dictionary=plan.get("physical_ammo",{})
	if not physical.is_empty():
		var owner: Script=load("res://scripts/loot/current523_native_stack.gd")
		var current: Dictionary=owner.call("original_skill_ammo",world,str(physical.cost_role),int(physical.quantity))
		if current!=physical:return false
		var paid: Dictionary=owner.call("consume_ammo",world,str(physical.inventory_key),int(physical.quantity),final_mp,null,false,{"hp_cost":int(skill.get("hp",0)),"legacy_spent":plan.spent.duplicate(true),"skill_id":str(skill.get("id","")),"material_requests":plan.get("physical_materials",[]).duplicate(true),"resolved_skill":skill.duplicate(true).merged({"mp":final_mp},true)})
		if not paid.get("ok",false) or not paid.get("saved",false) or paid.get("consumed")!=physical.quantity:
			world.hud.show_message(str(paid.get("reason","원문 스킬 탄약·비용 저장 연결 대기")));return false
		world._refresh_ammo_counters()
		if world.get("offline_reward") != null: world.offline_reward.add_shot(str(physical.inventory_key), int(physical.quantity))
		return true
	# The arrows or bullets in this bill, which the offline reward counts as shots.
	var shot: String = world._current_ammo_name() if not plan.spent.is_empty() and world.get("offline_reward") != null else ""
	var materials: Array = plan.get("physical_materials", [])
	if not materials.is_empty():
		var priced: Dictionary=skill.merged({"mp":final_mp},true)
		var paid: Dictionary=MATERIAL_PAYMENT.pay(world,priced,plan) if MATERIAL_PAYMENT.handles(plan) else load("res://scripts/loot/current523_native_stack.gd").call("spend_original_skill_materials",world,priced,plan)
		if not paid.get("ok",false) or not paid.get("saved",false):world.hud.show_message(str(paid.get("reason","원문 스킬 재료 저장 연결 대기")));return false
		if changed is Dictionary and plan.spent.is_empty():
			changed["native_material_only"] = not materials.any(func(request: Dictionary) -> bool: return request.has("quest_reward_receipt"))
		if plan.spent.has(shot): world.offline_reward.add_shot(shot, int(plan.spent[shot]))
		return true
	world.mp -= final_mp
	world.hp -= int(skill.get("hp", 0))
	var owned_before: int = int(world.get("ownership_revision")) if "ownership_revision" in world else -1
	preload("res://scripts/loot/ownership_mark.gd").touch(world)
	if plan.spent.is_empty() and owned_before >= 0 and world.has_method("keep_published_bag"): world.keep_published_bag(owned_before)
	for item: String in plan.spent: world.inventory[item] = int(world.inventory.get(item,0)) - int(plan.spent[item])
	if plan.spent.has(shot): world.offline_reward.add_shot(shot, int(plan.spent[shot]))
	# Only this branch paid ordinary inventory counts. Never report a native
	# or quest debit as a shop arrow, even if its display name matches.
	if changed is Dictionary and skill.get("source523_repeated_attack",false):
		changed["counted_debits"] = plan.spent
	return true

## Toggle modes that start no motion of their own (switching ON never waits for an attack).
const TOGGLE_MODES: Array[String] = ["toggle_proc"]

## A safe village admits support for the caster only. Area damage can be
## attached even to a buff, and local owners may have different targeting.
static func village_support(skill: Dictionary) -> bool:
	# User decision 2026-12-19: the common 텔레포트 (class 공용, SpellClass 80
	# "[공통][1단] 텔레포트") may also be cast inside a safe village. Only that
	# record; every other skill keeps the village list above unchanged.
	if skill.get("mode","") == "teleport":
		return str(skill.get("class","")) == "공용" and not _has_custom_cast_owner(skill) and not skill.get("spell_move523",{}).get("ok",false)
	if skill.get("mode","") not in ["buff","heal","counter","stealth","convert","cleanse"]: return false
	if _has_custom_cast_owner(skill) or skill.has("approx_pc_area_after_buff") or skill.get("reference_mark_nearest",false): return false
	if skill.get("spell_move523",{}).get("ok",false) or skill.get("reference_dash",false): return false
	for key: String in ["approx_self_child","source_next523"]:
		var child: Dictionary = skill.get(key,{})
		while not child.is_empty():
			if child.get("dash",false) or child.get("effect","") not in ["self_buff","heal","cleanse","mana"]: return false
			child = child.get("next",{})
	return true

## 오림의 흔적 runs its own hero, not the character's skills.
func _hero_run() -> bool:
	var dungeon: Variant = world.get("dungeon_play")
	return dungeon != null and dungeon.hero_run()

## `auto`: asked for an automatic cast, which leaves the hand-only stages alone.
func ready(skill: Dictionary, announce: bool = false, quote_materials: bool = true, auto: bool = false) -> bool:
	var source_status: Dictionary=catalog.source_learning_status(skill)
	if not source_status.is_empty():
		if announce:world.hud.show_message(str(source_status.message))
		return false
	if _hero_run():
		if announce: world.hud.show_message("오림의 흔적에서는 캐릭터의 기술을 사용할 수 없습니다.")
		return false
	if bool(skill.get("runtime_blocked", false)):
		if announce: world.hud.show_message(Catalog.CURRENT.blocked_reason(skill))
		return false
	# Admission reads the projection. Only the subsequent cast needs a copy
	# it can modify with temporary effects and its own attack context.
	var base: Dictionary = skill
	var stage: Dictionary = stage_skill(skill, auto)
	skill = stage if not stage.is_empty() else catalog._resolved_reference(skill)
	if _npc_blocks(skill, "CannotCastSkill"):
		# 임페리얼 배리어's own 4 s (87928) and a monster's debuff: the press says so.
		if announce: world.hud.show_message(USE_REFUSAL.original(USE_REFUSAL.SPELL_STATE))
		return false
	if progression.can_disable(base):return true
	if base.has("gunner523") and gunner.admits(base): return true
	var shot: Dictionary = progression.off_shot(skill)
	if not shot.is_empty(): skill = shot
	if skill.mode == "toggle_proc" and (bool(skill.get("reference_approx523", false)) or skill.has("switch523")) and original_procs.is_on(str(skill.id)):
		return (catalog.enabled(skill) or original_procs.switches_anyway(skill)) and world.hp > 0
	# The disable paths above only turn an existing toggle off.
	if world.has_method("_skill_zone_blocked") and world._skill_zone_blocked():
		if not village_support(skill) or not world.has_method("_village_support_allowed") or not world._village_support_allowed():
			if announce: world._skill_zone_blocked(true)
			return false
	if _siege_refuses(str(base.get("id", "")), int(stage.get("stage_spell523", 0))):
		if announce: world.hud.show_message(SIEGE.text.callv(SIEGE.NO_SIEGE_SPELL))
		return false
	var reason := ""
	if world.halphas_star.combat.frozen(world.player) or not world.halphas_star.combat.charge.is_empty():reason="자체 동빙 또는 차징 중"
	elif spell_move.busy(): reason = "원본 이동 효과 진행 중"
	elif not catalog.owned(skill): reason = "미습득 또는 직업 제한"
	elif str(skill.activation) == "passive" and not stackable.handles(skill): reason = "패시브 기술"
	elif catalog.level_locked(skill): reason = "Lv.%d 필요" % catalog.minimum_level_for(skill)
	elif stage.is_empty() and bool(skill.get("reference_always_on", false)): reason = "항상 적용되는 기술 · 회피한 뒤에 사용할 수 있습니다"
	elif not catalog.enabled(skill) and not original_procs.switches_anyway(skill): reason = "속성 계열 제한" if catalog.school_locked(skill) else "속성 계열 또는 사용 무기 제한"
	elif world.has_method("skill_weight_refusal") and not world.skill_weight_refusal(skill).is_empty(): reason = world.skill_weight_refusal(skill)
	elif skill.mode in ["attack","status"] and skill.get("attack_type") == "melee" and not skill.get("reference_dash_only",false) and world._melee_blocked_by_weapon("melee"):
		reason = "원거리 무기 착용 중에는 근접 공격 기술을 사용할 수 없습니다"
	elif str(skill.mode) == "summon" and (summons.called() or world.active_skill_buffs.has(str(skill.name))): reason = "가디언 또는 보호막 유지 중"
	# Switching a toggle ON (트리플 애로우 #ON) starts no motion of its own, like
	# switching it OFF (can_disable above): an attack in flight does not refuse it.
	# Every toggle_proc likewise (audit 2026-12-11).
	elif not world.pending_attack.is_empty() and not progression.is_toggle(skill) and str(skill.get("mode", "")) not in TOGGLE_MODES: reason = "시전 중"
	elif world.hp <= 0 or world.player.motion.dead: reason = "사망 상태"
	elif not bool(skill.get("cast_while_disabled", false)) and _disabled_for(skill): reason = "상태이상으로 사용 불가"
	elif world.skill_global_cooldown > 0 or (stage.is_empty() and not skill.has("attack_change523") and float(world.skill_cooldowns.get(str(skill.name), 0)) > 0 and not extra_use(skill)): reason = "재사용 대기 중"
	elif camouflage.refuses(skill): reason = "위장 중에는 버프 기술만 사용할 수 있습니다"
	elif stackable.handles(skill):
		var gate: Dictionary = stackable.admission(skill)
		reason = str(gate.get("reason","")) if gate.result!="continue_next_validation" else cost_reason(stackable.cast_skill(skill))
	else:
		reason = "더 강한 버프가 적용 중" if buff_outranked(skill) else cost_reason(skill, quote_materials)
		# AUTO polls a running buff too: its next second is not asked again.
		if reason.is_empty() and str(skill.mode) == "buff" and not (auto and world.active_skill_buffs.has(str(skill.name))): reason = _upkeep_problem(skill)
	if not reason.is_empty() and announce: world.hud.show_message(reason)
	elif auto and USE_REFUSAL.says_locked(reason) and float(world.skill_cooldowns.get(str(skill.id) + ":missing", 0)) <= 0.0:
		# AUTO only passes a slot by; a lock is the player's own to open.
		world.skill_cooldowns[str(skill.id) + ":missing"] = 30.0
		original_procs.tell("%s · %s" % [skill.name, reason])
	return reason.is_empty()

## CannotUseSiegeZone: a new cast of these skills is refused on the ground of a
## siege that runs. The skill's own row decides for its upgrades and stages too,
## and an open stage (`stage`: 체인 그랩 66753 -> 66743, 사이드 그랩(레퀴엠) 62704)
## by its own rows, for the press is that spell alone; what other skills only set off keeps working (docs/skills/IMPLEMENTATION.md).
## Asked at a press and for an AUTO candidate only; away from a siege it ends at
## the castles' own state.
func _siege_refuses(id: String, stage: int = 0) -> bool:
	var users: Variant = world.get("ai_users")
	return users is Object and users.has_method("on_siege_ground") and users.siege_running() \
		and (SIEGE.refuses_spell(int(catalog.source523.bindings.get("skills", {}).get(id, {}).get("spell_id", 0))) \
			or stage > 0 and catalog.source523._chain_spells(stage).any(SIEGE.refuses_spell)) and users.on_siege_ground()

## Why a buff could not pay the materials of its first second (도펠겡어 킹 88912:
## 흑마법 결정체 4, 인카네이션 79442: 신성석 1); "" when it can or has none.
func _upkeep_problem(skill: Dictionary) -> String:
	return material_reason({"id":skill.id, "mp":0, "hp":0, "items":invokes.upkeep(str(skill.id), str(skill.name)).get("items", {})})

## A status that stops this cast; the skill's own rows open some of them
## (player_skills523._apply_cast_rules: cast_while_kinds).
func _disabled_for(skill: Dictionary) -> bool:
	var open: Array = skill.get("cast_while_kinds", [])
	var player = world.player # a test host has its own
	if player.is_stunned() and not open.has("stun"): return true
	if player.is_feared() and not open.has("fear"): return true
	if player.silence_remaining > 0 and not open.has("silence"): return true
	if not player.source_523_spell_blocked or str(skill.get("attack_type","magic")) != "magic": return false
	return (skill.get("cast_while_buffs", []) as Array).is_empty() or _npc_blocks(skill, "CannotCastSpell")

## Whether the caster's state refuses every spell now (stun, fear, silence, a
## blocking buff, freezing, too much weight), or an Orim hero is played: an
## aura that checks it waits.
func cannot_cast_spells() -> bool:
	return _hero_run() or _disabled_for({"attack_type":"magic"}) or _npc_blocks({}, "CannotCastSkill") or world.halphas_star.combat.frozen(world.player) or world.over_attack_weight()

## The same for the original monster spells' own buffs: a skill usable in any
## state passes them all, one with a BuffClass list only those buffs.
func _npc_blocks(skill: Dictionary, name: String) -> bool:
	var spells: Variant = world.patch523_npc_spells
	if not spells.blocks(name): return false
	if bool(skill.get("cast_while_disabled", false)): return false
	var listed: Array = skill.get("cast_while_buffs", [])
	if listed.is_empty(): return true
	for id: int in spells.player_buffs:
		if float(spells.player_buffs[id].values.get(name, 0)) > 0 and id not in listed: return true
	return false

## `manual`: a player's press (quick slot, 스킬 사용). Automatic passes keep
## their silent refusal so a polling loop never floods the message line.
func cast(record: Dictionary, manual: bool = true) -> bool:
	# A press shows a refusal in the player wording (use_refusal_text.gd).
	var scope: String = _begin_refusal(manual)
	var result: bool = call("_cast_impl",record,manual,false)
	_end_refusal(manual,scope)
	return result


func cast_loading(record: Dictionary, manual: bool) -> bool:
	var scope: String = _begin_refusal(manual)
	var result: bool = await _cast_impl(record,manual,true)
	_end_refusal(manual,scope)
	return result

func _begin_refusal(manual: bool) -> String:
	return str(world._begin_use_refusal("skill")) if manual and world.has_method("_begin_use_refusal") else ""

func _end_refusal(manual: bool, previous: String) -> void:
	if manual and world.has_method("_end_use_refusal"): world._end_use_refusal(previous)


static func is_area_cast(skill: Dictionary) -> bool:
	return AREA_CAST_MODES.has(str(skill.get("mode", ""))) and AREA_CAST_SHAPES.has(str(skill.get("shape", "single")))

const AREA_CAST_MODES: Array[String] = ["attack", "status", "turn_undead"]
const AREA_CAST_SHAPES: Array[String] = ["self_circle", "circle", "target_circle", "area", "line", "cone"]

func is_area_quickslot(record: Dictionary) -> bool:
	# A source profile can narrow a legacy area row to a single target. Read
	# the resolved shape without making a mutable copy on the regular poll.
	# One that follows the attack interval is asked each frame like a skill at a
	# single target: the sweep of the area skills comes every 0.5 s.
	if record.has("attack_paced") or not is_area_cast(record): return false
	var skill: Dictionary = catalog._resolved_reference(record)
	return is_area_cast(skill) and not bool(skill.get("spell_move523", {}).get("ok", false)) \
		and not progression.is_toggle(skill) and not stackable.handles(skill)

func cast_auto_area(record: Dictionary) -> bool:
	if world.monsters_root.get_child_count() == 0: return false
	return call("_cast_impl", record, false, false, true)

func clear_auto_area_targets() -> void:
	_auto_area_targets.clear()

func _cast_impl(record: Dictionary, manual: bool, loading: bool, area_only: bool = false) -> bool:
	# On the ordinary automatic area route, HP/MP and cooldowns still gate
	# geometry. The bag only needs a quote once a victim is reachable.
	var defer_materials: bool = area_only and not manual and not bool(record.get("local_design", false))
	if manual and _turn_off_on_retry(record): return true
	if not ready(record, manual, not defer_materials, not manual): return false
	var stage: Dictionary = stage_skill(record, not manual)
	var resolved: Dictionary = stage if not stage.is_empty() else catalog._resolved_reference(record)
	var shot: Dictionary = progression.off_shot(resolved)
	if not shot.is_empty(): resolved = shot
	var area: bool = is_area_cast(resolved)
	var local_effect: bool = PUBLIC_COMBAT.uses_local_effect(resolved)
	var targeted_area: bool = _targeted_area(resolved)
	var ground_area: bool = area and not targeted_area
	if area_only:
		if not area or bool(resolved.get("spell_move523", {}).get("ok", false)) \
				or progression.is_toggle(resolved) or stackable.handles(resolved): return false
		# The ordinary AUTO miss only needs the read-only shape. Keep local
		# skill owners on their own dispatch path.
		if ground_area and not manual and not _has_custom_cast_owner(resolved) and not _has_area_target(resolved): return false
	var skill: Dictionary = resolved.duplicate(true)
	var farther: float = runaway.farther(skill)
	if farther > 0.0: skill["range"] = float(skill.get("range", 0)) + farther
	if str(skill.get("mode", "")) == MARK_RETURN: return _return_to_mark(skill)
	elf523.prepare_cast(skill)
	# 보고서2 R1: original stackable (충전형) spells cast from their own charge store.
	if stackable.handles(skill): return stackable.cast(record)
	if manual: class_extras.charge(skill)
	if progression.is_toggle(skill):return progression.toggle(skill)
	if _has_custom_cast_owner(skill): return local_runtime.cast(skill, manual)
	if skill.has("gunner523"):
		var ended: Variant = gunner.cast(skill, manual)
		if ended is bool: return ended
	# Cast-speed options reduce cooldown through the world's shared policy;
	# they must not also accelerate the contact/presentation timeline.
	skill["cast_time"] = float(skill.get("cast_time", .42))
	var mode := str(skill.mode)
	if bool(skill.get("spell_move523", {}).get("ok", false)): return _cast_spell_move(skill, manual)
	if mode == "teleport":
		# The same rule as the 순간이동 scroll, before anything is paid.
		var refusal: String = world.consumable_service.teleport_refusal()
		if not refusal.is_empty():
			world.hud.show_message(refusal)
			return false
	if mode=="teleport" and world.get("growth")!=null and world.growth.travel.enabled():
		world.growth.travel.open({"kind":"original","id":str(record.id)})
		return false # Selection has not cast or spent anything yet.
	var target: TwilightMonster = null
	var dash_only := false
	if ground_area and not manual and not area_only and not _has_area_target(skill): return false
	# TargettingType 34, "술자가 바라보는 방향" (대시 17514): whoever is selected.
	if str(skill.get("id", "")) == FACING_DASH: dash_only = true
	elif mode in ["attack", "status", "turn_undead"] and not ground_area:
		if not bool(skill.get("reference_dash_only", false)) or is_instance_valid(world.selected_monster):
			target = world._skill_target(float(skill.get("range", 240)), range_cells(skill))
		if not is_instance_valid(target) or target.dead:
			# An explicit unreachable selection never redirects into a dash.
			var unselected: bool = not is_instance_valid(world.selected_monster) and world.world_interactions.selections.is_empty()
			var forward: Dictionary = _forward_cast(skill) if manual and unselected else {}
			if not forward.is_empty():
				skill = forward
				dash_only = true
			elif (estimated_nodes.kind(skill) == "grab" and _forward_learned(skill) or bool(skill.get("reference_dash_without_target", false))) and unselected: dash_only = true
			else:
				# A refused manual cast must say why (the quick slot otherwise looks dead).
				if manual: world.hud.show_message(_target_refusal(skill))
				return false
		if not dash_only and not Catalog.SOURCE523.target_allowed(skill, target):
			if manual: world.hud.show_message("사용할 수 없는 대상입니다")
			return false
	if is_instance_valid(target) and float(skill.get("min_range", 0)) > 0.0 and world.player.global_position.distance_to(target.global_position) < float(skill.min_range):
		if manual: world.hud.show_message("대상이 너무 가깝습니다")
		return false
	gunner.dress(skill, target)
	WEAK_ELEMENTAL.dress(skill, target)
	if attack_forms.refuses(skill):
		if manual: world.hud.show_message("이동 불가 상태에서는 돌진할 수 없습니다")
		return false
	# Only a pull (체인 그랩, pressed again): nothing is paid for one that stays.
	if is_instance_valid(target) and target.shows_boss_marker() and str(skill.get("approx_child", {}).get("effect", "")) == "pull" and not skill.approx_child.has("next"):
		if manual: world.hud.show_message("보스는 끌어올 수 없습니다")
		return false
	# A refusal comes from the last answer; a sweep that can pay is quoted in full.
	var area_quote: Dictionary = material_plan(skill) if defer_materials else {}
	if not str(area_quote.get("reason", "")).is_empty(): return false
	var dash_end := Vector2.INF
	if mode == "attack" and target != null and not ground_area: original_procs.prepare_leap(skill, target)
	# 썬더 그랩 122872 strikes from where the caster stands: only its cast without a
	# target moves.
	if not ground_area and (estimated_nodes.kind(skill) == "grab" and dash_only or bool(skill.get("reference_dash", false))):
		# A pressed dash/grab that has no free path says why (no silent slot).
		if world.field_map == null and not skill.get("reference_dash", false):
			if manual: world.hud.show_message("이동할 수 있는 경로가 없습니다")
			return false
		dash_end = PUBLIC_COMBAT.forward_landing(world, skill, target) if bool(skill.get("reference_dash", false)) else estimated_nodes.dash_plan(skill, target)
		if not dash_end.is_finite():
			if manual: world.hud.show_message("이동할 수 있는 경로가 없습니다")
			return false
		dash_only = dash_only or bool(skill.get("reference_dash_only", false))
		# A movement-only dash toward a target already beside the player
		# would pay its MP and cooldown and move nothing.
		if dash_only and dash_end.distance_squared_to(world.player.global_position) < 16.0:
			if manual: world.hud.show_message("이미 대상 가까이 있습니다")
			return false
	if float(skill.get("reference_execute_below", 0)) > 0.0:
		if not is_instance_valid(target) or float(target.hp) / maxf(1.0, float(target.max_hp)) > float(skill.reference_execute_below):
			if manual: world.hud.show_message("체력이 낮은 대상이 필요합니다")
			return false
	if mode == "turn_undead" and not area and turn_undead_chance(skill, target) <= 0:
		world.hud.show_message("턴 언데드 대상이 아니거나 즉사 면역입니다")
		return false
	if mode == "heal" and _cleanse_only(skill) and not Status.needs_cleanse(world.player, skill.statuses):
		if manual: world.hud.show_message("해제할 상태이상이 없습니다")
		return false
	if mode == "heal" and world.hp >= world._effective_max_hp() and not bool(skill.get("overflow_shield", false)) and skill.get("statuses", []).is_empty() \
		and (not local_effect or (skill.get("stats", {}).is_empty() and int(skill.get("mana", 0)) == 0)):
		# A pressed skill that has nothing to do now says why (no silent slot).
		if manual: world.hud.show_message("HP가 가득 차 있습니다")
		return false
	if mode == "convert" and world.mp >= world._effective_max_mp():
		if manual: world.hud.show_message("MP가 가득 차 있습니다")
		return false
	if mode == "cleanse" and not world.player.is_poisoned():
		if manual: world.hud.show_message("중독 상태가 아닙니다")
		return false
	var teleport_landing: Vector2 = Vector2.INF
	if mode == "summon":
		# Every summon validates its landing before payment (서먼 가디언 paid
		# its MP and cooldown and then spawned nothing when no cell was clear).
		teleport_landing = summons.safe_landing(world.player.global_position, 30, 72)
		if not teleport_landing.is_finite():
			# No clear non-safe-zone cell nearby (e.g. in a village): the quick
			# slot press said nothing before (고스트 마리오네트, 엘리멘탈 가디언).
			if manual: world.hud.show_message("소환할 수 있는 자리가 없습니다")
			return false
	if mode == "teleport":
		# 80 states no distance ("임의의 장소"): anywhere the 순간이동 scroll lands.
		teleport_landing = world.consumable_service._random_destination()
		if not teleport_landing.is_finite():
			world.hud.show_message("이동 가능한 위치가 없습니다")
			return false
	if not camouflage.rule(skill).is_empty(): return camouflage.cast(skill, manual, func() -> bool: return _commit_cast(skill,mode,target,dash_only,dash_end,teleport_landing))
	if loading and mode == "teleport" and world.has_method("travel_map_point"):
		var commit: Callable = func() -> Dictionary:
			# The map was read meanwhile: held or stunned since then, nothing is paid.
			var late: String = world.consumable_service.teleport_refusal()
			if not late.is_empty():
				world.hud.show_message(late)
				return {"ok":false}
			return {"ok":_commit_cast(skill,mode,target,dash_only,dash_end,teleport_landing)}
		var outcome: Dictionary = await world.travel_map_point(teleport_landing,commit)
		return outcome.get("ok",false)
	return _commit_cast(skill,mode,target,dash_only,dash_end,teleport_landing,area_quote)

## A target_circle whose rows run on its target (the public profiles and the
## original chains) is aimed; every other area plays around the caster.
static func _targeted_area(skill: Dictionary) -> bool:
	return str(skill.get("shape", "")) == "target_circle" and (skill.has("aimed523") or PUBLIC_COMBAT.uses_local_effect(skill) or skill.has("approx_child"))

## Original RemoveBuffWhenRetry (쉐도우 하이딩, 인비지블리티, 카므플라주): a
## second press takes the buff off, before any cost or reuse check.
func _turn_off_on_retry(record: Dictionary) -> bool:
	var name: String = str(record.get("name", ""))
	if not world.active_skill_buffs.has(name) or world.hp <= 0 or _hero_run(): return false
	if not bool(catalog._resolved_reference(record).get("remove_on_retry", false)) or not catalog.owned(record): return false
	dispel_active_buff(name)
	world._refresh_skill_stealth_visual()
	world._refresh_speed_modifiers()
	world.hud.show_message(name + " 해제")
	world._update_hud("skill_service._turn_off_on_retry")
	return true

## RequiredBuffClassID of a cast without a target: 썬더 그랩 122712 asks for BuffClass 63583, the
## worn part of 체인소드 마스터리 55693.
const FORWARD_BUFF_OWNERS: Dictionary = {63583:55693}
func _forward_learned(skill: Dictionary) -> bool:
	var source523 = catalog.source523
	var owner: int = int(FORWARD_BUFF_OWNERS.get(source523._spell_value(int(skill.get("no_target523", 0)), "RequiredBuffClassID"), 0))
	return owner <= 0 or catalog._spell_learned(owner) and catalog.enabled(catalog.by_id[source523.record_for_spell(owner)])

const FACING_DASH: String = "lmref_6e19a7d5eb0b5b38"
## The cast of a press with nothing selected (NoTargetTransformSpellClassID
## 114532, 117774, or a move that needs no target, IgnoreSelectSigleObjectTarget):
## CastRange cells ahead, with that spell's cost, reuse delay and self buffs.
func _forward_cast(skill: Dictionary) -> Dictionary:
	var spell_id: int = int(skill.get("no_target523", 0))
	if spell_id <= 0 or not _forward_learned(skill): return {}
	var source523 = catalog.source523
	var row: Dictionary = Catalog.SOURCE523.SOURCE_ROWS.row("SpellClass", spell_id)
	var forward: Dictionary = skill.duplicate(true)
	if int(row.get("ID", 0)) != int(skill.get("approx_transform", {}).get("to_spell", skill.get("source523", {}).get("spell_id", 0))):
		source523.replace_cast(forward, spell_id, catalog.spell_swaps(), str(world.job_class))
	forward.merge({"cast_spell523":spell_id, "mode":"attack", "shape":"single", "reference_dash":true, "reference_dash_only":true, "dash_distance":float(row.get("CastRange", 0)) * 32.0}, true)
	return forward

## ---- Follow-up stages (연계) -------------------------------------------
## ActiveComboSpell (데몰리션 98821, 트리니티 96252) opens after the cast,
## Success/FailChangeSpellClassID (쇼크 스턴(그마) 55264 / 55254) after its
## result, by their original probability. While open, the same slot casts that
## spell with its own cost. TWILIGHT 근사: no row gives the time a stage stays
## open; its own CastDelay is used (2000, 1850, 1650 ms along 트리니티(에이스)).
## Decided 2026-12-24: AUTO leaves a result stage alone when its
## SpellClass.IsAuto is false (쇼크 스턴 55254 after a failure); a press casts it
## at its own cost. ActiveComboSpell stages go on with the cast they belong to.
var stages: Dictionary = {}

func stage_skill(record: Dictionary, auto: bool = false) -> Dictionary:
	var stage: Dictionary = stages.get(str(record.get("id", "")), {})
	if stage.is_empty() or auto and stage.by_hand or float(stage.warm) > 0.0 or not stage.has("mark") and stage.signature != catalog._projection_signature(): return {}
	# Without its buff the slot is the buff's again (AUTO keeps 카운터 리벤지 up).
	if stage.has("buff") and not world.active_skill_buffs.has(stage.buff): return {}
	return stage.skill

## The spell a press of this skill's slot casts now, while a stage is open; else 0.
func stage_spell(id: String) -> int:
	if stages.is_empty(): return 0
	var record: Dictionary = catalog.record_for(id)
	return int(stage_skill(record).get("stage_spell523", 0)) if not record.is_empty() else 0

## `seconds`: how long it stays open, when a row says so. A buff's own stage is
## the strike an evasion opens (source_invokes523._open_evade_stages).
func _open_stage(skill: Dictionary, spell_id: int, rest: Array, by_hand: bool = false, seconds: float = 0.0) -> void:
	var id: String = str(skill.get("id", ""))
	if not catalog.by_id.has(id): return
	var source523 = catalog.source523
	if seconds <= 0.0: seconds = float(Catalog.SOURCE523.SOURCE_ROWS.row("SpellClass", spell_id).get("CastDelay", 0)) / 1000.0
	if seconds <= 0.0: return
	var next: Dictionary = catalog.resolve(catalog.by_id[id])
	var opened_by: String = str(next.name) if str(next.mode) == "counter" else ""
	if not opened_by.is_empty(): next["mode"] = "attack"
	spell_id = attack_forms.stage_cast(id, spell_id)
	# Without an effect of its own it would repeat the base cast (a condition
	# node). A stage can also be a buff on oneself
	# (팬텀 블레이드(베테랑) 55744).
	if not source523.replace_cast(next, spell_id, catalog.spell_swaps(), str(world.job_class), true): return
	var acts: bool = next.has("approx_child") or next.has("source_damage_dice") if next.mode in ["attack", "status"] else next.mode == "buff" and next.has("duration")
	if not acts: return
	attack_forms.fill_stage(next, spell_id)
	next["stage_spell523"] = spell_id
	if not rest.is_empty(): next["stages523"] = {"combo":rest}
	# Neither its tier nor the dash of the skill it follows (썬더 그랩, a "grab").
	for field: String in ["approx_transform", "estimated523"]: next.erase(field)
	stages[id] = {"skill":next, "left":seconds, "warm":source523.stage_warm_up(spell_id), "signature":catalog._projection_signature(), "by_hand":by_hand}
	if not opened_by.is_empty():
		stages[id]["buff"] = opened_by
		next["rolls_hit"] = true
		if next.has("approx_child"): next["approx_child"] = source523.stage_follows_landing(next.approx_child)

func _tick_stages(delta: float) -> void:
	for id: String in stages.keys():
		stages[id].warm = maxf(0.0, float(stages[id].warm) - delta)
		stages[id].left = float(stages[id].left) - delta
		if float(stages[id].left) > 0.0: continue
		# ResetMainSpellCooltimeIfLinkedSpellNotUsed: the mark was not gone back to.
		if bool(stages[id].get("resets", false)): world.skill_cooldowns.erase(str(stages[id].skill.name))
		stages.erase(id)

func _open_combo(skill: Dictionary) -> void:
	stages.erase(str(skill.get("id", "")))
	var combo: Array = skill.get("stages523", {}).get("combo", [])
	if not combo.is_empty(): _open_stage(skill, int(combo[0]), combo.slice(1))

func _open_change(skill: Dictionary, success: bool) -> void:
	var change: Array = skill.get("stages523", {}).get("success" if success else "fail", [])
	if change.is_empty() or _goes_back(int(change[0])) or world.rng.randf() >= float(change[1]): return
	_open_stage(skill, int(change[0]), [], not bool(Catalog.SOURCE523.SOURCE_ROWS.row("SpellClass", int(change[0])).get("IsAuto", false)))

## 다크 디멘션 57004: SaveLocation keeps where the dash began for 5 s, and its
## change spell 89262 (TargetSpellPositioning) goes back there, free, once.
## 추정: a death, a load or a class change drops the mark without resetting the
## reuse (no row tells).
const MARK_RETURN: String = "mark_return523"
func _goes_back(spell: int) -> bool: return catalog.source523._spell_value(spell, "TargetSpellPositioning") == 1
## Coordinates belong to one ground: every portal and stair lays a new field,
## all of them "aden_world".
func _ground() -> Array: return [str(world.active_map_id), world.field_map.get_instance_id() if world.field_map != null else 0]
func _leave_mark(skill: Dictionary, origin: Vector2) -> void:
	var change: Array = skill.get("stages523", {}).get("success", [])
	if change.is_empty() or not _goes_back(int(change[0])): return
	var id: String = str(skill.id)
	var cast: int = _cast_spell(skill)
	var next: Dictionary = catalog.resolve(catalog.by_id[id])
	for field: String in ["approx_child", "approx_transform", "stages523", "reference_dash", "reference_dash_only", "reference_dash_without_target"]: next.erase(field)
	next.merge({"mode":MARK_RETURN, "mp":0, "hp":0, "items":{}, "stage_spell523":int(change[0]),
		"range":float(Catalog.SOURCE523.SOURCE_ROWS.row("SpellClass", int(change[0])).get("CastRange", 0)) * 32.0}, true)
	stages[id] = {"skill":next, "left":float(catalog.source523._spell_value(cast, "SaveLocation")), "warm":catalog.source523.stage_warm_up(int(change[0])),
		"by_hand":true, "mark":origin, "map":_ground(),
		"resets":catalog.source523._spell_value(cast, "ResetMainSpellCooltimeIfLinkedSpellNotUsed") == 1}

func _return_to_mark(skill: Dictionary) -> bool:
	var stage: Dictionary = stages[str(skill.id)]
	var refusal: String = ""
	if stage.map != _ground(): refusal = "공허의 표식이 이 지역에 없습니다"
	elif world.player.is_held(): refusal = "이동 불가 상태에서는 돌아갈 수 없습니다"
	elif spell_move.cells_between(world.player.global_position, stage.mark) > roundi(float(skill.range) / 32.0): refusal = "공허의 표식이 너무 멉니다"
	if not refusal.is_empty():
		world.hud.show_message(refusal)
		return false
	stages.erase(str(skill.id))
	world.skill_global_cooldown = float(skill.get("global_cooldown", .3))
	world._break_invisibility()
	end_buffs("break_on_cast", str(skill.name))
	estimated_nodes.move_to(stage.mark)
	_let_go(skill)
	world._update_hud("skill_service._return_to_mark")
	return true

static func _has_custom_cast_owner(skill: Dictionary) -> bool:
	return bool(skill.get("local_design", false)) and str(skill.get("local_kind", "")) != "generic"


func _commit_cast(skill: Dictionary, mode: String, target: TwilightMonster, dash_only: bool, dash_end: Vector2, teleport_landing: Vector2, area_quote: Dictionary = {}) -> bool:
	# One cast reads the worn items in several places (limits, healing bonus,
	# cooldown, the HUD): like a hit, it compares them with their inputs once.
	var hold: bool = world.has_method("_worn_hold_begin")
	if hold: world._worn_hold_begin()
	var started: int = FRAME_HITCH.now()
	var cast: bool = _commit_held_cast(skill, mode, target, dash_only, dash_end, teleport_landing, area_quote)
	# Which spell, for the slow automatic steps of the phone's report.
	FRAME_HITCH.count_untrailed("cast." + cast_mark(skill))
	FRAME_HITCH.detail("cast.total", started)
	if hold: world._worn_hold_end()
	return cast

## The original SpellClass ID of a skill, or the skill's own id without one.
func cast_mark(skill: Dictionary) -> String:
	var id: String = str(skill.get("id", ""))
	var spell: int = int(catalog.source523.profiles.get(id, {}).get("row", {}).get("ID", 0)) if catalog.source523 != null else 0
	return str(spell) if spell > 0 else id

## The SpellClass this press runs: the open stage, else the skill's own or the
## one that replaces it.
func _cast_spell(skill: Dictionary) -> int:
	if skill.has("stage_spell523"): return int(skill.stage_spell523)
	if skill.has("cast_spell523"): return int(skill.cast_spell523) # without a target
	var own: int = int(catalog.source523.profiles.get(str(skill.get("id", "")), {}).get("row", {}).get("ID", 0))
	return int(catalog.spell_swaps().get(own, own))

## 쉐도우 리커버리 57982, a node without rows: "HP 30% 이하에서 사용 시 ... 홀드/스턴/
## 공포 효과 제거, 선택 대상 해제" (its own text).
const SHADOW_RECOVERY: int = 57982

## 임페리얼 배리어 37951 -> 88211 -> 87928: "4초 동안 대상의 조작으로 인한 해제
## 방지". BuffClass 76588 refuses the attacks, casts, items and pick-ups of the
## player that would end the barrier, as the same rows of a monster's debuff do.
const BARRIER: int = 37951
const BARRIER_HOLD: int = 87928
func _hold_hands(spell: int) -> void:
	var source523: Object = catalog.source523
	var buff: int = source523._spell_value(spell, "BuffClassID")
	var seconds: float = float(source523._spell_value(spell, "SpellBuffDuration"))
	if buff <= 0 or seconds <= 0.0: return
	var values: Dictionary = {}
	for entry: Dictionary in source523.buff_data(buff).get("bonuses", []): values[str(entry.type.Name)] = int(entry.bonus.Value)
	world.patch523_npc_spells.player_buffs[buff] = {"id":buff, "remaining":seconds, "values":values, "kind":""}

## "적 타겟팅 해제" of the spell itself, once per cast.
func _let_go(skill: Dictionary) -> void:
	if catalog.source523.lets_go(_cast_spell(skill)): camouflage.release_pursuers(world, false)

## The body's movement of a cast that strikes nothing by itself: the original
## SpellClass.CastingMotionType. Attack swings the weapon; None (shields, heals,
## haste, teleport ...) moves nothing. SpellDir/SpellNoDir (actions 18/19) are
## not in the cooked bodies, so those casts show their effect only.
const CASTING_MOTION_ATTACK: int = 2
func pose_cast(skill: Dictionary) -> void:
	var row: Dictionary = catalog.source523.profiles.get(str(skill.get("id", "")), {}).get("row", {})
	if int(row.get("CastingMotionType", 0)) == CASTING_MOTION_ATTACK: world.player.pulse_attack()

func _commit_held_cast(skill: Dictionary, mode: String, target: TwilightMonster, dash_only: bool, dash_end: Vector2, teleport_landing: Vector2, area_quote: Dictionary = {}) -> bool:
	# Validation ends here. Order: register the attack motion (cancellable)
	# -> pay the cost (MP/HP/materials/ammo; atomic and saved by its owner)
	# -> cooldown and presentation. A refused registration pays nothing; a
	# refused payment withdraws only this registration (and a dash), never
	# world._clear_combat_actions(). After a paid release, MISS and target
	# death keep the normal rules.
	if mode not in CAST_MODES: return false
	var local_effect: bool = PUBLIC_COMBAT.uses_local_effect(skill)
	var id := str(skill.id)
	if local_effect and mode == "toggle_proc" and bool(toggles.get(id, false)):
		# A switch keeps its OFF: no state means an older save (carry_switches).
		if skill.has("switch523"): toggles[id] = false
		else: toggles.erase(id)
		world.active_skill_buffs.erase(str(skill.name))
		world.hud.show_message(str(skill.name) + " OFF")
		_publish_other_cast(skill, mode, "effects")
		return true
	var area: bool = is_area_cast(skill) and not _targeted_area(skill)
	# A cast its own rows allow in a fear or a provocation (차지(라이징)): that
	# state refuses every attack motion, so it lands without one.
	var at_once: bool = mode in ["attack", "status"] and not dash_only and not area and (skill.has("cast_while_kinds") or skill.has("cast_while_disabled")) \
		and (world.player.is_stunned() or world.player.is_feared() or world.patch523_npc_spells.blocks("CannotCastSkill"))
	var registers: bool = mode in ["attack", "status", "turn_undead"] and not dash_only and not at_once
	var origin: Vector2 = world.player.global_position
	if dash_end.is_finite(): estimated_nodes.move_to(dash_end)
	var registered: int = -1
	var kept_buffs: Dictionary = {}
	if registers:
		kept_buffs = world._break_on_attack_buffs()
		var queued: bool
		if area: queued = world._queue_player_area_attack(skill)
		else:
			var kind := str(skill.get("attack_type", "magic"))
			if kind not in ["magic", "ranged", "melee"]:
				# A control-only status has no physical strike. Preserve timed
				# delivery without borrowing a melee hit for its animation.
				kind = "status" if mode == "status" and kind == "none" and not _has_status_damage(skill) and world._melee_blocked_by_weapon("melee") else "melee"
			queued = world._queue_player_attack(target, kind, impact.bind(skill, target), float(skill.cast_time), false, float(skill.range))
		if not queued:
			_undo_dash(origin, dash_end)
			return false
		registered = int(world.pending_attack.get("id", -1))
	var timing: int = FRAME_HITCH.now() if area or mode in ["buff","counter"] else 0
	var area_has_materials: bool = area and not skill.get("items", {}).is_empty()
	# A plain self heal or MP conversion (AUTO casts one whenever HP falls)
	# pays vitals and materials and changes nothing a stat reads, unless it
	# also starts a buff, a stack or a follow-up.
	var self_vitals: bool = mode in ["heal","convert","cleanse"] and not area and not local_effect and not dash_end.is_finite() \
		and skill.get("source_next523",{}).is_empty() and not skill.has("approx_self_child") and world.has_method("_try_publish_skill_material_hud")
	# An attack registered on a target, single or around it, pays the same; its
	# impact publishes what the hit changes.
	var aimed: bool = registers and not area and not dash_end.is_finite() and kept_buffs.is_empty() \
		and skill.get("source_next523",{}).is_empty() and _aimed_cast_pays_only(skill) and world.has_method("_try_publish_skill_material_hud")
	var light: bool = self_vitals or aimed
	var light_has_materials: bool = light and not skill.get("items", {}).is_empty()
	var spending: Variant = {} if area_has_materials or light_has_materials else null
	var stage: int = FRAME_HITCH.now()
	var weak: bool = float(world.hp) <= world._effective_max_hp() * 0.3
	var paid: bool = spend(skill, spending, area_quote)
	stage = FRAME_HITCH.detail_next("cast.pay", stage)
	if timing != 0:
		timing = FRAME_HITCH.detail_next("skill.area_cost_commit" if area else "skill.buff_cost_commit",timing)
	if not paid:
		if registered >= 0: world._withdraw_player_attack(registered, kept_buffs)
		_undo_dash(origin, dash_end)
		return false
	var cooldown: float = cooldown_seconds(skill)
	if dash_only: cooldown = gunner.dash_wait(skill, cooldown)
	elif skill.has("charged523"): gunner.end_charge()
	# A follow-up stage is used once; the base skill's reuse delay runs on.
	if not skill.has("stage_spell523"):
		if float(world.skill_cooldowns.get(str(skill.name), 0)) > 0.0 and extra_use(skill): _load_extra_use()
		set_cooldown(skill, cooldown)
	if skill.has("stages523") or skill.has("stage_spell523"): _open_combo(skill)
	world.skill_global_cooldown = float(skill.get("global_cooldown", .3))
	var concealed_before: bool = world.is_player_concealed()
	light = light and not concealed_before and (not light_has_materials or spending.get("native_material_only", false))
	var shown_before: Array = _shown_effects()
	world._break_invisibility()
	end_buffs("break_on_cast", str(skill.name))
	_let_go(skill)
	if weak and _cast_spell(skill) == SHADOW_RECOVERY:
		Status.cleanse(world.player, ["stun", "hold", "fear"])
		camouflage.release_pursuers(world, false)
	_leave_mark(skill, origin)
	if _cast_spell(skill) == BARRIER: _hold_hands(BARRIER_HOLD)
	if _cast_spell(skill) == runaway.ASURA: runaway.start(runaway.ASURA_START)
	if not _is_verified_source_skill(skill): vfx.begin_cast(presentation_id(skill), world.player, target)
	_emit_verified_source_effect(skill, "cast", world.player.global_position)
	# A self recovery shows its rows once the cast's buffs, speed refresh and
	# motion are done: those clear the body's overlays.
	var recovery: Array = invokes.recovery_rows(id) if mode in ["heal","convert","cleanse"] else []
	if not recovery.is_empty(): skill["_late_effect"] = true
	match mode:
		"attack", "status", "turn_undead":
			if dash_only:
				world.player.pulse_attack()
				run_self_chain(id, skill.get("approx_child", {}))
				_open_change(skill, true)
			elif at_once: impact(skill, target, target.life_id)
			elif not area:
				world.pending_attack["original_skill"] = skill
				world.pending_attack["original_target_life_id"] = target.life_id
				if range_cells(skill) > 0: world.pending_attack["range_cells"] = range_cells(skill)
		"buff", "counter", "stealth":
			apply_buff(skill,false,false)
			var shield: int = int(skill.get("reference_shield", 0))
			if shield > 0: shields[id] = {"amount":shield, "remaining":float(skill.duration)}
			# TWILIGHT 근사 (4): self heal / cleanse actives.
			if skill.has("approx_pc_area_after_buff"): approx_pc_area_after_buff(skill)
			if skill.has("approx_self_child"):
				run_chain(id, skill.approx_self_child, null)
		"detect":
			estimated_nodes.detect(skill)
			_emit_verified_source_effect(skill, "success", world.player.global_position)
		"heal":
			Status.cleanse(world.player, skill.get("statuses", []))
			var amount := int(skill.get("heal", 0)) + int(world._effective_max_hp() * float(skill.get("heal_percent", 0)))
			if skill.has("reference_heal_sp"): amount += int(world._spell_power_stat() * float(skill.reference_heal_sp))
			if skill.has("heal_dice"):
				var dice: Dictionary=skill.heal_dice
				var sp_scale: float=float(dice.sp_scale) if int(catalog.source523.bindings.class_ids.get(str(world.job_class),-1))==int(dice.sp_class_id) else 0.0
				amount=int(dice.base)+int(world._spell_power_stat()*sp_scale)
				for _die: int in range(clampi(int(dice.number),0,100)):
					amount+=int((int(dice.sides)+1)/2.0) if bool(dice.average) else world.rng.randi_range(1,maxi(1,int(dice.sides)))
			heal(skill, elf523.healing(amount))
			elf523.after_heal(skill)
			if bool(skill.get("show_recovery_buff",false)) and skill.get("stats",{}).is_empty():apply_buff(skill)
			if bool(skill.get("stealth_after", false)): apply_buff(skill, true)
		"cleanse":
			Status.cleanse(world.player, skill.get("statuses", []))
			_emit_fx(presentation_id(skill), "impact", world.player.global_position)
			if recovery.is_empty(): _emit_verified_source_effect(skill, "impact", world.player.global_position)
		"convert":
			var before_mp: int = world.mp
			world.mp = mini(world._effective_max_mp(), world.mp + int(skill.get("mana", 0)))
			if skill.get("source523", {}).get("applied", []).has("mana"):
				world.hud.show_message("%s · MP %d 회복" % [str(skill.name), world.mp - before_mp])
			_emit_fx(id, "impact", world.player.global_position)
			if recovery.is_empty(): _emit_verified_source_effect(skill, "impact", world.player.global_position)
		"teleport":
			world._clear_combat_actions()
			world.player.global_position = teleport_landing
			world.player.clear_click_path()
			world.player.camera.reset_smoothing()
			if world.has_method("refresh_map_after_jump"): world.refresh_map_after_jump()
			_emit_fx(id, "impact", world.player.global_position)
			_emit_verified_source_effect(skill, "impact", world.player.global_position)
		"taunt":
			for monster: TwilightMonster in targets(skill, null): monster.aggro_remaining = maxf(monster.aggro_remaining, float(skill.duration))
			_emit_fx(id, "impact", world.player.global_position)
			_emit_verified_source_effect(skill, "impact", world.player.global_position)
		"toggle_proc":
			toggles[id] = not original_procs.is_on(id)
			if bool(skill.get("reference_approx523", false)) and not skill.get("stats", {}).is_empty():
				if bool(toggles[id]): apply_buff(skill)
				else: world.active_skill_buffs.erase(str(skill.name))
			original_procs.tell(str(skill.name) + (" ON" + original_procs.on_notice(skill) if toggles[id] else " OFF"))
		"summon": summons.spawn(skill, teleport_landing)
	if local_effect:
		PUBLIC_COMBAT.apply_cast_effects(self, skill)
		PUBLIC_COMBAT.temporary_buff(self, skill)
	# TWILIGHT 근사: the original NextSpellClassID follow-up (player_skills523
	# source_next523) runs once the cast is paid, on the cast's target.
	var follow: Dictionary = skill.get("source_next523", {})
	if not follow.is_empty(): run_chain(id, follow, target if is_instance_valid(target) else null)
	if mode not in ["attack","status","turn_undead"]: pose_cast(skill)
	else: class_extras.on_cast(skill)
	var native_material_only: bool = area_has_materials and spending.get("native_material_only", false)
	var light_area_hud: bool = area and kept_buffs.is_empty() and not concealed_before \
		and (not area_has_materials or native_material_only)
	var stacks_before: int = hash(stacks) if light_area_hud else 0
	var buffs_before: int = hash(world.active_skill_buffs) if light_area_hud else 0
	var npc_buffs_before: int = world.player_npc_buff_signature() if light_area_hud and native_material_only else 0
	trigger("on_skill", target, skill)
	if dash_only and is_instance_valid(target): original_procs.on_dash(skill, target)
	if skill.has("landing523"): original_procs.on_landing(skill, target)
	if timing != 0:
		timing = FRAME_HITCH.detail_next("skill.area_feedback" if area else "skill.buff_feedback",timing)
	stage = FRAME_HITCH.detail_next("cast.effects", stage)
	# Such a cast can publish the live stats and paid materials without
	# refolding the bag or refreshing unrelated card ownership.
	if light_area_hud and stacks_before == hash(stacks) and buffs_before == hash(world.active_skill_buffs):
		if not native_material_only:
			world._refresh_combat_hud()
		elif npc_buffs_before != world.player_npc_buff_signature() or not world._try_publish_skill_material_hud():
			world._update_hud("skill_service.cast_material")
	elif light and shown_before == _shown_effects() and world._try_publish_skill_material_hud():
		pass
	elif mode in ["buff","counter"] and not skill.has("approx_self_child") and not skill.has("source_next523") and world.has_method("_publish_timed_buff_hud"):
		world._publish_timed_buff_hud()
	else:
		# Buffs an attack ends went before the state above was read.
		var why: String = "buff_ended" if not kept_buffs.is_empty() else "concealed" if concealed_before else "materials" if not skill.get("items", {}).is_empty() \
			else "effects" if shown_before != _shown_effects() else "aura" if world.has_method("aura_is_published") and not world.aura_is_published() else ""
		_publish_other_cast(skill, mode, why)
	FRAME_HITCH.detail("cast.hud", stage)
	if mode in ["buff","counter","stealth"]: _present_skill_buff(skill)
	for row: Dictionary in recovery: show_row_effect(row, world.player.global_position, ["effect", "impact"])
	if timing != 0:
		FRAME_HITCH.detail("skill.area_hud" if area else "skill.buff_hud",timing)
	return true

## Test switch: false publishes everything after these casts, as before.
var light_casts: bool = true
var other_casts: int = 0

## The rest: switches, summons, teleports, stealth, heals and attacks that also
## start something on the caster. No cast moves gear, cards or ownership: one
## that changed nothing a stat reads (`why` is empty) shows its vitals, and after
## any other the stats and the bag are read again like after a buff. The
## session's totals of the phone log name the spell and why.
func _publish_other_cast(skill: Dictionary, mode: String, why: String) -> void:
	var started: int = FRAME_HITCH.now()
	other_casts += 1
	if not light_casts or not world.has_method("_publish_timed_buff_hud"):
		world._update_hud("skill_service.cast")
		return
	if why.is_empty() and world._try_publish_skill_material_hud(): return
	world._publish_timed_buff_hud()
	HITCH_DRAWS.ran("hud.cast.%s.%s.%s" % [why if not why.is_empty() else "refused", mode, cast_mark(skill)], started)

## False for an attack record that does something to the caster as it is cast
## (reference_combat523.apply_cast_effects, temporary_buff).
static func _aimed_cast_pays_only(skill: Dictionary) -> bool:
	return not PUBLIC_COMBAT.uses_local_effect(skill) \
		or not (skill.has("reference_self_buff") or skill.has("reference_deck") or skill.has("reference_cleanse"))

## The timed effects the shown stats are built from.
func _shown_effects() -> Array:
	var buffs: Dictionary = {}
	for name: String in world.active_skill_buffs:
		if not _icon_only_buff(world.active_skill_buffs[name]): buffs[name] = world.active_skill_buffs[name]
	return [hash(stacks), hash(buffs), hash(world.active_item_buffs), hash(toggles), world.player_npc_buff_signature(), world.ownership_revision]

## A heal's recovery icon: every field a stat could read is neutral, and a
## field not known here counts as one.
const NEUTRAL_BUFF: Dictionary = {"skill_stats":{}, "stealth":false, "break_on_damage":false, "break_on_attack":false, "drain_mp_percent":0.0, "speed":1.0}
static func _icon_only_buff(buff: Dictionary) -> bool:
	for key: Variant in buff:
		if key in ["remaining", "skill_id"]: continue
		if not NEUTRAL_BUFF.has(key) or buff[key] != NEUTRAL_BUFF[key]: return false
	return true

## Why an attack/status skill found no target. TWILIGHT 근사: the 523 tables
## (DescData_Korean / ErrorMessage) hold no client text for this refusal, so
## the plain "대상이 없습니다" / "거리가 멉니다" are used. With nothing selected
## the cast already takes the nearest visible monster in range (_skill_target).
func _target_refusal(_skill: Dictionary) -> String:
	var selected: Variant = world.selected_monster
	if is_instance_valid(selected) and not selected.dead: return "거리가 멉니다"
	return "대상이 없습니다"

## Every mode cast() executes after payment; anything else is refused before it.
const CAST_MODES: Array[String] = ["attack", "status", "turn_undead", "buff", "counter", "stealth", "detect", "heal", "cleanse", "convert", "teleport", "taunt", "toggle_proc", "summon"]

## A dash that moved the caster for an attack that then did not start.
func _undo_dash(origin: Vector2, dash_end: Vector2) -> void:
	if not dash_end.is_finite(): return
	world.player.global_position = origin
	world.player.camera.reset_smoothing()

## [hit number, hit count] of one flight of a multi-hit cast (launch_at_marker).
const COMBAT_LOG_HIT: String = "combat_log_hit"

## The combat-log line of one skill hit (world.gd job-skill wording). Every
## skill hit writes one. A flight, burst or child with several hits also
## names the hit's position in its own sequence ("2/3타").
func log_multi_hit(skill: Dictionary, target: TwilightMonster, amount: int, critical: bool, missed: bool = false) -> void:
	if world.get("hud") == null or not is_instance_valid(target): return
	var hit: Variant = skill.get(COMBAT_LOG_HIT)
	var count: String = (" %d/%d타" % [int(hit[0]), int(hit[1])]) if hit is Array and hit.size() == 2 else ""
	if missed: world.hud.append_log("%s · %s%s MISS" % [str(skill.get("name", "")), target.monster_name, count])
	else: world.hud.append_log("%s · %s%s %d 피해%s" % [str(skill.get("name", "")), target.monster_name, count, amount, " CRITICAL" if critical else ""])

## The combat-log line of a skill's status / debuff on a target (success or resist).
func log_skill_effect(skill: Dictionary, target: TwilightMonster, applied: bool) -> void:
	if world.get("hud") == null or not is_instance_valid(target): return
	world.hud.append_log("%s · %s %s" % [str(skill.get("name", "")), target.monster_name, "적용" if applied else "저항"])

func launch_at_marker(action: Dictionary, target: TwilightMonster) -> void:
	var target_life := int(action.get("original_target_life_id", target.life_id))
	if target.life_id != target_life: return
	var skill: Dictionary = action.original_skill
	var local_effect: bool = PUBLIC_COMBAT.uses_local_effect(skill)
	var hits: int = source_reference_hits(skill) if local_effect else int(skill.get("hits", 1))
	hits = clampi(hits, 1, Catalog.SOURCE523.MAX_SOURCE_HITS)
	# A melee spell with its own AmmoClass flies (다크 블레이드's 검기).
	var kind := str(action.kind) if str(action.kind) in ["magic","ranged"] else "ranged" if skill.has("ammo523") else "timed"
	var origin: Vector2=world.player.combat_projectile_origin()
	var heart: Dictionary=_heart_seeker_source_projectile(skill) if kind!="timed" and skill.get("id")==HEART_SEEKER else {}
	var spell_row: Dictionary=_current_source_effect_row(skill) if kind!="timed" and heart.is_empty() else {}
	var source_flight: Dictionary=source_projectile_row(skill,spell_row)
	var triple_release := kind == "ranged" and hits == 3 and triple_arrow_release(skill, spell_row)
	var ammo: Dictionary = {}
	if not triple_release and not spell_row.is_empty() and source_flight.is_empty():
		var own: Dictionary = catalog.source523.profiles.get(str(skill.id),{})
		var ammo_id: int = int(skill.get("ammo523", Catalog.SOURCE523.visual_ammo_id(own)))
		ammo = AMMO_FLIGHT.source_spell_ammo(spell_row,ammo_id,world.player.original_source_preview)
		if ammo.is_empty(): ammo = AMMO_FLIGHT.source_spell_sprite(gunner.bullet_sprite(skill),world.player.original_source_preview)
	var landed_skill: Dictionary = skill
	if hits > 1 and local_effect:
		# The marker already split this cast into one flight per original hit.
		# Re-reading SpellAttackMultiple in each callback made four hits sixteen.
		landed_skill = skill.duplicate(false)
		landed_skill["hits"] = 1
		landed_skill["reference_hits_split"] = true
	for hit: int in range(hits):
		var shot_action := action.duplicate(false)
		# Each flight of a multi-hit cast writes its own combat-log line
		# ("트리플 애로우 · 대상 2/3타 N 피해"), as the existing job-skill hits do.
		var hit_skill: Dictionary = landed_skill
		if hits > 1:
			hit_skill = landed_skill.duplicate(false)
			hit_skill[COMBAT_LOG_HIT] = [hit + 1, hits]
			# 데스 샷: only its second shot 44302 has the stun rows.
			if bool(skill.get("status_on_last_hit", false)) and hit < hits - 1:
				for field: String in ["status", "source_debuff"]: hit_skill.erase(field)
			# 래피드 샷(트루퍼): its NextSpellClassID 60144 runs once, after the last shot.
			if bool(skill.get("tail_on_last_hit", false)) and hit < hits - 1: hit_skill.erase("approx_tail523")
		shot_action["callback"] = impact.bind(hit_skill, target, target_life)
		var visual_id := presentation_id(skill)
		var visual_options := AMMO_FLIGHT.spell_options(world,origin,target,heart) if not heart.is_empty() else {}
		if triple_release:
			visual_options = {"visual_step": _triple_arrow_step.bind(spell_row, hit_skill, world.player.global_position)}
		if visual_options.is_empty() and not source_flight.is_empty(): visual_options=AMMO_FLIGHT.source_spell_flight_options(world,origin,target,source_flight)
		if visual_options.is_empty() and not ammo.is_empty(): visual_options=AMMO_FLIGHT.spell_ammo_options(world,origin,target,ammo)
		if visual_options.is_empty(): visual_options=vfx.flight_options(visual_id)
		if ammo.has("item_class_id"): visual_options["source_spell_ammo_id"]=ammo.item_class_id
		visual_options.merge({"color":vfx.color_for(visual_id),"motif":vfx.presets.get(visual_id, {}).get("motif", ""),"obstruction":_flight_clear.bind(origin, world.player.global_position, weakref(target))})
		world.combat_flights.launch(origin, target, kind, world._impact_player_attack.bind(shot_action), 1050, hit * .08, visual_options)

## A spell flight travels from the caster's release point (above the feet)
## to the target's hit point; the map's sight and obstruction geometry is on
## the ground. Check the flight's ground track instead: the same fraction of
## the way from the caster's feet to the target's feet, as monster projectiles
## check their ground projection (monster._projectile_clear). The raised
## points themselves fell on cells beside the caster, so on the original
## terrain a flight next to a wall was retired silently after its MP was
## spent (에너지 볼트 beside its target: no damage, no message).
func _flight_clear(from: Vector2, to: Vector2, origin: Vector2, ground_start: Vector2, target_ref: WeakRef) -> bool:
	var target: Node2D = target_ref.get_ref() as Node2D
	if not is_instance_valid(target): return false
	var end: Vector2 = target.combat_hit_position() if target.has_method("combat_hit_position") else target.global_position
	var span: Vector2 = end - origin
	var length: float = span.length_squared()
	var ground_end: Vector2 = target.global_position
	var at := func(point: Vector2) -> Vector2:
		var t: float = clampf((point - origin).dot(span) / length, 0.0, 1.0) if length > 0.0 else 1.0
		return ground_start.lerp(ground_end, t)
	if world._has_ray_sight_world(at.call(from), at.call(to)): return true
	# The gate that admitted this cast has the last word. It counts neighbouring
	# cells joined by a legal step as in sight, while the line between two
	# off-centre foot points can graze a blocked third cell at their corner:
	# by its frame-sized pieces alone every such flight was retired with its MP
	# spent, again and again from the same spot. Out of that sight, the pieces
	# still decide where a wall stops the flight.
	return world._has_line_of_sight_world(ground_start, ground_end) or elf_fire.reaches(target)

## Spell 350 links to repeat 120712. Its action 0 is a non-looping
## eight-way burst with the motion already drawn relative to the shooter.
## Keep the original one-shot track, not a looping projectile variant.
static func triple_arrow_release(skill: Dictionary, row: Dictionary) -> bool:
	return skill.get("source523_repeated_attack", false) and skill.get("execution_spell_id") == 120712 \
		and row.get("ID") == 120712 and row.get("EffectSpriteID") == 24553 \
		and int(row.get("EffectSpriteActionNo", 0)) == 0 and int(row.get("EffectExplosionSpriteID", 0)) == 0

## Each delayed arrow gets its own first unobstructed travel step. A later
## turn of the caster must not redirect a previously released shot.
func _triple_arrow_step(flight: Dictionary, row: Dictionary, hit_skill: Dictionary, anchor: Vector2) -> bool:
	var travel: Vector2 = flight.position - flight.previous
	if travel.is_zero_approx(): return false
	flight.erase("visual_step")
	var facing := AMMO_FLIGHT._facing(travel)
	var shown: bool = world.player.original_source_preview.notify_current_source_spell_event(row, "effect", anchor, facing)
	if shown: hit_skill["_triple_arrow_shown"] = true
	return shown

## A SpellClass row with both EffectSpriteID and EffectExplosionSpriteID
## (에너지 볼트 15843→15844, 파이어 볼, 콘 오브 콜드, 이럽션, 파워 그립): the
## effect sprite travels on the existing flight and the explosion plays where it
## hits (deal_damage "impact"). TWILIGHT 근사: the 523 tables have no
## projectile flag; the explosion pairing is the evidence used. Rows without
## an explosion show EffectSpriteID on the target instead (hit_effect_stage).
static func source_projectile_row(_skill: Dictionary, row: Dictionary) -> Dictionary:
	if row.is_empty() or int(row.get("EffectSpriteID",0)) <= 0 or int(row.get("EffectExplosionSpriteID",0)) <= 0: return {}
	return row

## Whether a target-side stage (impact/success) also shows the row's own
## EffectSpriteID. The original SpellClass puts the main visual of most
## spells there (실드, 콜 라이트닝, 디크리즈 웨이트, 그레이터 힐, 썬더 스턴 ...),
## but only self buffs requested it (apply_buff), so attack/status/heal
## spells whose only original sprite is EffectSpriteID showed nothing.
static func hit_effect_stage(skill: Dictionary, row: Dictionary, stage: String) -> bool:
	# 하트 시커 already travels with its EffectSpriteID (_heart_seeker_source_projectile).
	if stage not in ["impact","success"] or row.is_empty() or skill.get("id") == HEART_SEEKER: return false
	if str(skill.get("mode","")) in ["buff","counter","stealth"]: return false
	# A verified self-centred area never schedules a projectile. The existing
	# release point is where both of its own declared visual layers can play.
	if stage=="impact" and self_area_effect_pair(skill,row): return true
	return int(row.get("EffectSpriteID",0)) > 0 and source_projectile_row(skill,row).is_empty()

## An area cast whose original explosion plays on the monster it was cast
## at (every area shape except the caster-centred self_circle).
static func area_effect_on_target(skill: Dictionary) -> bool:
	return is_area_cast(skill) and str(skill.get("shape","single")) != "self_circle"

static func self_area_effect_pair(skill: Dictionary, row: Dictionary) -> bool:
	return skill.get("shape")=="self_circle" and row.get("TargettingTypeID")==1 and int(row.get("TargetAreaRadius",0))>0 \
		and not source_projectile_row(skill,row).is_empty()

## One EffectSpriteID per skill, hit point and frame: impact and success of
## the same hit, and a heal that also applies its buff (apply_buff requests
## "effect" itself), show it once.
var _hit_effect_key: String = ""
var _hit_effect_shown: bool = false

func _emit_hit_effect(skill: Dictionary, row: Dictionary, point: Vector2) -> bool:
	var key: String = "%s|%d|%d|%d|%d" % [str(skill.get("id","")),int(row.get("ID",0)),Engine.get_process_frames(),roundi(point.x),roundi(point.y)]
	if key == _hit_effect_key: return _hit_effect_shown
	_hit_effect_key = key
	# The picture a charge puts in this one's place (골든 플레이트), when the bank has it.
	_hit_effect_shown = skill.has("charge_picture523") and world.player.original_source_preview.notify_current_source_table_effect("Bonus",skill.charge_picture523,"Value",point,world.player.motion.facing8) \
		or world.player.original_source_preview.notify_current_source_spell_event(row,"effect",point,world.player.motion.facing8)
	return _hit_effect_shown

## Whether a "success" event shows the row's EffectExplosionSpriteID: the
## spell landed on its target, and a row without SuccessEffectSpriteID plays
## its explosion there. Paths that apply a debuff or a self buff without an
## impact event (플링 AC 감소 16203, 위크 엘리멘탈 26339, 다크 블레이드 17256,
## 헤라클레스 28363) showed nothing. An impact of the same hit shows it once.
static func success_lands_explosion(row: Dictionary, stage: String) -> bool:
	return stage == "success" and not row.is_empty() and int(row.get("SuccessEffectSpriteID", 0)) <= 0 and int(row.get("EffectExplosionSpriteID", 0)) > 0

## One EffectExplosionSpriteID per skill, point and frame (impact and the
## success of the same hit).
var _explosion_key: String = ""
var _explosion_shown: bool = false

func _emit_explosion(skill: Dictionary, row: Dictionary, point: Vector2) -> bool:
	var key: String = "%s|%d|%d|%d|%d" % [str(skill.get("id","")),int(row.get("ID",0)),Engine.get_process_frames(),roundi(point.x),roundi(point.y)]
	if key == _explosion_key: return _explosion_shown
	_explosion_key = key
	_explosion_shown = world.player.original_source_preview.notify_current_source_spell_event(row,"impact",point,world.player.motion.facing8)
	return _explosion_shown

func _heart_seeker_source_projectile(skill: Dictionary) -> Dictionary:
	var original: Dictionary=_current_source_effect_row(skill)
	if original.get("ID")!=86758:return {}
	var profile: Dictionary=catalog.source523.profiles.get(HEART_SEEKER,{})
	# Original SpellBonus #552978 explicitly selects AmmoClassID #261738.
	# This affects presentation only; the skill has no new bag ammo cost.
	var links: Array=Catalog.SOURCE523.scalar_values(profile,"AmmoClassID","ItemClassID")
	return original if links.size()==1 and links[0]==261738 else {}

## 토마호크 115262 (ProjectileEndPointToTarget): its EffectSpriteID 28375 flies
## from the caster to every enemy it strikes and its explosion shows where it
## arrives. The pictures only: the hits land at the cast as before.
const THROWN: int = 115262
func _is_thrown(skill: Dictionary) -> bool: return int(skill.get("approx_child", {}).get("effect_spell", 0)) == THROWN
var _explodes_later: bool = false
func throw_picture(target: TwilightMonster, spell: int = THROWN) -> bool:
	if _triggered_fx_hidden() or not is_instance_valid(world.combat_flights): return false
	var origin: Vector2 = world.player.combat_projectile_origin()
	var options: Dictionary = AMMO_FLIGHT.source_spell_flight_options(world, origin, target, _effect_row(spell))
	if options.is_empty(): return false
	# At the place it stands now: a target the hit kills ends a flight aimed at it.
	options.merge({"aim":target.combat_hit_position(), "hit_radius":INF, "visual_impact":func(point: Vector2) -> void: show_row_effect(_effect_row(spell), point, ["impact"])})
	event_counts["thrown523"] = int(event_counts.get("thrown523", 0)) + 1
	world.combat_flights.launch(origin, world.player, "melee", Callable(), 1050.0, 0.0, options)
	return true

func area_marker(skill: Dictionary, generation: int, direction: Vector2) -> void:
	if not is_instance_valid(world) or world.hp <= 0 or generation != world.combat_generation: return
	if world.player.is_stunned() or world.player.is_feared() or world.player.is_silenced(): return
	var point: Vector2 = world.player.global_position
	_emit_fx(presentation_id(skill), "release", point, Vector2.INF, {"direction":direction})
	# The explosion belongs to the cast. Victims still get their hit reactions,
	# critical/status effects and damage rolls independently.
	# Only a self-centred area (self_circle) explodes on the caster. Every other
	# area spell (파이어 볼, 콘 오브 콜드, 미티어 스트라이크, 프로즌 클라우드 ...)
	# shows its original explosion / effect on the monster it was cast at
	# (user report 2026-12-07: these played on the player, not the monster).
	var on_caster: bool = not area_effect_on_target(skill)
	if on_caster and not _is_thrown(skill): _emit_verified_source_effect(skill, "impact", point)
	if not _is_verified_source_skill(skill):
		_emit_fx(presentation_id(skill), "impact", point, Vector2.INF, {"direction":direction, "ground_point":point})
	var aimed: TwilightMonster = world.selected_monster if not on_caster and is_instance_valid(world.selected_monster) and not world.selected_monster.dead else null
	impact(skill, null, -1, direction, true, not on_caster, aimed)
	invokes.repeat_cast(skill, direction)

func targets(skill: Dictionary, primary: TwilightMonster, direction: Vector2 = Vector2.ZERO) -> Array[TwilightMonster]:
	var origin: Vector2 = world.player.global_position
	var shape := str(skill.get("shape", "single"))
	if shape == "single" and is_instance_valid(primary):
		var selected: Array[TwilightMonster] = []
		if Catalog.SOURCE523.target_allowed(skill, primary): selected.append(primary)
		return selected
	var limit: int = int(skill.get("targets", 6))
	if limit <= 0: return []
	var started: int = FRAME_HITCH.now()
	var center: Vector2 = primary.global_position if is_instance_valid(primary) else origin
	var defer_sight: bool = world.monsters_root.get_child_count() > limit
	var result: Array[TwilightMonster] = _area_candidates(skill, shape, origin, center, false, direction, defer_sight)
	var nearest_first: bool = result.size() > limit and _distinct_area_distances(result, center)
	var nearer := func(a: TwilightMonster, b: TwilightMonster) -> bool:
		return a.global_position.distance_squared_to(center) < b.global_position.distance_squared_to(center)
	if defer_sight:
		if nearest_first: result.sort_custom(nearer)
		var kept: int = 0
		for i: int in result.size():
			var monster: TwilightMonster = result[i]
			if not world._has_line_of_sight_world(origin, monster.global_position): continue
			if kept != i: result[kept] = monster
			kept += 1
			if nearest_first and kept == limit: break
		result.resize(kept)
	if not nearest_first:
		result.sort_custom(nearer)
		if result.size() > limit: result.resize(limit)
	FRAME_HITCH.detail("skill.area_targets", started)
	return result

static func _distinct_area_distances(candidates: Array[TwilightMonster], center: Vector2) -> bool:
	# Godot's sort is unstable. With a tie, filter first as before so removing
	# a blocked actor cannot change which tied target is hit or its RNG order.
	var seen: Dictionary = {}
	for monster: TwilightMonster in candidates:
		var distance: float = monster.global_position.distance_squared_to(center)
		if not is_finite(distance) or seen.has(distance): return false
		seen[distance] = true
	return true

## The facing a line / cone cast uses: toward the selected live monster (a
## skill slot tap at a target aims there, 2026-12-06: 콘 오브 콜드 cast while
## facing elsewhere hit nothing), else the caster's current facing.
func area_direction(skill: Dictionary) -> Vector2:
	var facing: Vector2 = world.player.motion.direction
	if str(skill.get("shape", "")) not in ["line", "cone"]: return facing
	var selected: Variant = world.get("selected_monster")
	if not is_instance_valid(selected) or selected.dead: return facing
	var aim: Vector2 = world.player.global_position.direction_to(selected.global_position)
	return aim if aim != Vector2.ZERO else facing

func _has_area_target(skill: Dictionary) -> bool:
	if int(skill.get("targets", 6)) <= 0: return false
	var started: int = FRAME_HITCH.now()
	var origin: Vector2 = world.player.global_position
	var shape: String = str(skill.shape)
	var direction: Vector2 = area_direction(skill) if shape in ["line", "cone"] else Vector2.ZERO
	var found: bool = not _area_candidates(skill, shape, origin, origin, true, direction).is_empty()
	FRAME_HITCH.detail("skill.area_auto_probe", started)
	return found

func _area_candidates(skill: Dictionary, shape: String, origin: Vector2, center: Vector2, first_only: bool = false, direction: Vector2 = Vector2.ZERO, defer_sight: bool = false) -> Array[TwilightMonster]:
	var result: Array[TwilightMonster] = []
	var radius := float(skill.get("radius", skill.get("range", 160)))
	if not is_finite(radius) or radius < 0.0: return result
	var radius_squared: float = radius * radius
	var line: bool = shape == "line"
	var cone: bool = shape == "cone" and direction != Vector2.ZERO
	var reach: float = float(skill.get("range", 0.0))
	var forward: Vector2 = direction.normalized() if direction != Vector2.ZERO else origin.direction_to(center)
	var end: Vector2 = origin + forward * reach if line else origin
	var actors: Array
	var can_remember := false
	var geometry: Array = []
	var bounds := Rect2()
	if first_only or _auto_area_targets.tracks(world.monsters_root):
		if line: bounds = Rect2(origin, end - origin).abs().grow(radius)
		elif cone: bounds = Rect2(origin, Vector2.ZERO).grow(maxf(0.0, reach))
		else: bounds = Rect2(center, Vector2.ZERO).grow(radius)
		bounds = bounds.grow(1.0)
		if not bounds.position.is_finite() or not bounds.size.is_finite(): return result
		actors = _auto_area_targets.candidates(world.monsters_root, bounds)
	else:
		actors = world.monsters_root.get_children()
	if first_only:
		if actors.is_empty(): return result
		_auto_area_targets.prepare_sight(world, origin)
		can_remember = _auto_area_targets.can_remember_geometry()
		if can_remember:
			geometry = [shape, radius, reach, center, end, forward]
			if _auto_area_targets.geometry_missed(geometry):
				FRAME_HITCH.count("skill.area_auto_miss_reused")
				return result
		FRAME_HITCH.count("skill.area_auto_scans")
		FRAME_HITCH.count("skill.area_candidate_rows", actors.size())
	else:
		FRAME_HITCH.count("skill.area_release_candidate_rows", actors.size())
	for child: Node in actors:
		if not child is TwilightMonster: continue
		if child.dead or child.is_queued_for_deletion():
			if can_remember and bounds.has_point(child.global_position): can_remember = false
			continue
		var monster := child as TwilightMonster
		var position: Vector2 = monster.global_position
		var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(position, origin, end) if line else center
		# The field's line check can traverse several source cells and load a
		# chunk. An out-of-range candidate never reaches that check.
		if cone:
			var offset: Vector2 = position - origin
			var depth: float = offset.dot(forward)
			# The local cone row provides reach and end half-width, no angle.
			if not (reach > 0.0 and depth >= 0.0 and offset.length_squared() <= reach * reach \
				and absf(offset.cross(forward)) * reach <= radius * depth): continue
		elif not (position.distance_squared_to(nearest) <= radius_squared):
			continue
		if not Catalog.SOURCE523.target_allowed(skill, monster):
			can_remember = false
			continue
		if first_only:
			# Only the auto cast probe needs a reachable normal attack target.
			# Manual casts and the paid area hit retain the full skill radius.
			if not world._target_in_current_weapon_range(monster) or not world._auto_offense_ready(monster):
				can_remember = false
				continue
			if not monster.permits_auto_selection() \
				or (skill.get("mode") == "status" and not _has_status_damage(skill) and not status.can_affect(skill, monster)) \
				or (skill.get("mode") == "turn_undead" and turn_undead_chance(skill, monster) <= 0.0):
				can_remember = false
				continue
		if defer_sight:
			result.append(monster)
			continue
		var visible: bool = _auto_area_targets.visible_to(world, position) if first_only else world._has_line_of_sight_world(origin, position)
		if not visible: continue
		result.append(monster)
		if first_only: break
	# A miss earned while actors are temporarily ineligible cannot be reused.
	if can_remember and result.is_empty(): _auto_area_targets.remember_geometry_miss(geometry)
	return result

## A host status row can also carry an original direct hit. A replacement
## child owns its own damage, and an unbound status has no implicit attack.
static func _has_status_damage(skill: Dictionary) -> bool:
	if skill.get("reference_debuff_only", false): return false
	var dice: Variant = skill.get("source_damage_dice")
	return dice is Dictionary and (int(skill.get("power", 0)) > 0 or int(dice.get("number", 0)) > 0)

## A repeat (트리플 애로우, 포우 슬레이어) replaces the normal attack, so one cast
## counts as one normal attack for what fires on those (user decision
## 2026-12-24, 추정: the tables leave it open). try_repeat puts this state on the
## cast and all its flights share it: the first one that lands rolls for the
## cast, whatever the number of hits, and a cast that misses with all rolls
## nothing. "scales" keeps the damage scale rolled for the cast's hits.
const REPEAT_ATTACK: String = "repeat_attack"
var _repeat_attack: Dictionary = {}
var _landed_critical: bool = false

func _repeat_landed(skill: Dictionary, target: TwilightMonster) -> void:
	if _repeat_attack.is_empty() or proc_depth > 0 or bool(_repeat_attack.fired) or not is_instance_valid(target): return
	_repeat_attack.fired = true
	var attack: Dictionary = attack_context(str(skill.get("attack_type", "melee")), false, true, true, _landed_critical)
	attack["repeat_cast"] = true
	trigger("on_hit", target, {}, attack)

## 엘리멘탈 웨폰 for this hit. Its added element damage is an option of normal
## attacks (BySpellAttack false) in an exclusive group, so one attack carries
## it once: a normal attack's own hit, or the first hit of a repeat that lands.
func elemental_weapon_for_hit(ordinary: bool) -> Dictionary:
	if ordinary or (proc_depth == 0 and not _repeat_attack.is_empty() and not bool(_repeat_attack.fired)): return local_runtime.elemental_weapon()
	return local_runtime.elemental_weapon_no_flat()

func impact(skill: Dictionary, primary: TwilightMonster, expected_life: int = -1, direction: Vector2 = Vector2.ZERO, area_cast: bool = false, effect_on_target: bool = false, aimed: TwilightMonster = null) -> void:
	# One cast reaches its targets and hits in one call: the worn items are
	# checked once for all of them.
	var holds: bool = world.has_method("_worn_hold_begin")
	if holds: world._worn_hold_begin(true)
	var outer: Dictionary = _repeat_attack
	_repeat_attack = skill.get(REPEAT_ATTACK, {})
	_held_impact(skill, primary, expected_life, direction, area_cast, effect_on_target, aimed)
	_repeat_attack = outer
	if is_instance_valid(primary) and (expected_life < 0 or primary.life_id == expected_life): original_procs.on_cast(skill, primary)
	if holds: world._worn_hold_end(true)

func _held_impact(skill: Dictionary, primary: TwilightMonster, expected_life: int, direction: Vector2, area_cast: bool, effect_on_target: bool, aimed: TwilightMonster) -> void:
	if expected_life >= 0 and (not is_instance_valid(primary) or primary.life_id != expected_life): return
	combat_elapsed = 0
	if skill.has("gunner523"): gunner.impact(skill, primary); return
	skill = elf_fire.sunburst(skill, primary)
	var victims: Array[TwilightMonster] = []
	if not area_cast or not world._source_combat_targets_hidden():
		victims = targets(skill, primary, direction)
	if effect_on_target:
		# One original area explosion, on the aimed monster when it is hit,
		# else on the first monster hit, else where the caster stands.
		var anchor: TwilightMonster = aimed if is_instance_valid(aimed) and aimed in victims else (victims[0] if not victims.is_empty() and is_instance_valid(victims[0]) else aimed)
		_emit_verified_source_effect(skill, "impact", anchor.combat_hit_position() if is_instance_valid(anchor) and not anchor.dead else world.player.global_position)
	var area_started: int = FRAME_HITCH.now() if str(skill.get("shape", "single")) != "single" else 0
	var local_effect: bool = PUBLIC_COMBAT.uses_local_effect(skill)
	var cast_shared: Dictionary = {} # what one cast does once, or to a counted few
	if area_cast: world._begin_area_hud_refresh()
	if requiem_genocide_active(skill):
		# 제노사이드 with 제노사이드(레퀴엠): NPC targets take the distributed
		# bundle; player combatants keep the plain one-hit area (below).
		var npcs: Array[TwilightMonster] = []
		var players: Array[TwilightMonster] = []
		for victim: TwilightMonster in victims:
			if bool(victim.get_meta("is_player_combatant", false)): players.append(victim)
			else: npcs.append(victim)
		requiem_genocide_strikes(skill, npcs, area_cast)
		victims = players
	for target: TwilightMonster in victims:
		if not is_instance_valid(target) or target.dead: continue
		if str(skill.mode) == "turn_undead":
			resolve_turn_undead(skill, target)
			continue
		if skill.has("source_contract"):
			var bound: bool = invokes.start_contract(skill, target)
			log_skill_effect(skill, target, bound)
			_emit_verified_source_effect(skill, "impact" if bound else "fail", target.combat_hit_position())
			continue
		if str(skill.mode) == "status" and not _has_status_damage(skill):
			var status_applied: bool = status.apply(skill, target, world)
			log_skill_effect(skill, target, status_applied)
			if status_applied:
				source_status_landed(str(skill.id), skill, target)
				if local_effect:
					public_combat.contact(self, skill, target, 0)
					public_combat.status_applied(self, skill, target)
				if not area_cast:
					_emit_fx(presentation_id(skill), "impact", target.combat_hit_position(), Vector2.INF, {"ground_point":target.global_position})
					_emit_verified_source_effect(skill, "impact", target.combat_hit_position())
				_emit_verified_source_effect(skill, "success", target.combat_hit_position())
				vfx.maintain_status(presentation_id(skill), target, Status.landed_kind(skill))
			else:
				_emit_fx(presentation_id(skill), "resist", target.combat_hit_position())
				_emit_verified_source_effect(skill, "fail", target.combat_hit_position())
				elf523.after_failed_status(skill, target)
			if skill.has("approx_tail523"): run_chain(str(skill.id), skill.approx_tail523, target, cast_shared)
			_open_change(skill, status_applied)
			continue
		if skill.has("approx_child"):
			# TWILIGHT 근사 active: the original spell (and its follow-ups) as damage/debuff.
			# 88902 rolls its hit; it has no IgnoreAttackResult, so a miss leaves neither stun nor slow.
			if bool(skill.get("rolls_hit", false)) and AREA_BUNDLE.misses(self, skill, skill.approx_child, target):
				_emit_verified_source_effect(skill, "fail", target.combat_hit_position())
				_open_change(skill, false)
				continue
			_explodes_later = _is_thrown(skill) and throw_picture(target)
			run_chain(str(skill.id), skill.approx_child, target, cast_shared, area_cast or str(skill.get("shape","single")) != "single")
			_explodes_later = false
			if skill.has("source_kill_debuff"): _apply_kill_debuff(str(skill.id), skill.source_kill_debuff, target)
			if not area_cast: _open_change(skill, attack_forms.landed(skill, target) or bool(cast_shared.get("applied", true)))
			if is_instance_valid(target) and target.dead and bool(skill.get("reference_reset_on_kill", false)): PUBLIC_COMBAT.reset_on_kill(self, skill)
			if is_instance_valid(target) and not target.dead: trigger("on_hit", target, skill)
			continue
		# Accuracy and the following damage roll read the same worn stats.
		# End the read before any miss display, damage, proc or next victim.
		var debuff_only := bool(skill.get("reference_debuff_only", false))
		var series := local_effect or (area_cast and int(skill.get("hits", 1)) > 1)
		var weapon_roll := bool(skill.get("source523_weapon_attack", false)) or bool(skill.get("source523_weapon_based", false))
		var shared := not debuff_only and not series and not weapon_roll and world.has_method("_stat_memo_begin")
		var rolled: Dictionary = {}
		if shared: world._stat_memo_begin()
		var hit := Status.row_chance(skill, float(skill.reference_hit_chance), target, world) if debuff_only and skill.has("reference_hit_chance") else hit_chance(skill, target)
		var missed: bool = world.rng.randf() >= hit
		if shared:
			if not missed and not target.dead: rolled = _roll_skill_damage(skill, target)
			world._stat_memo_end()
		if missed:
			target.show_miss()
			log_multi_hit(skill, target, 0, false, true)
			_emit_fx(presentation_id(skill), "resist", target.combat_hit_position())
			_emit_verified_source_effect(skill, "fail", target.combat_hit_position())
			# IgnoreAttackResult (브레스 스턴 123682): the control is decided on
			# its own, whether the hit landed or missed.
			_open_change(skill, bool(skill.get("ignore_attack_result", false)) and _land_status(skill, target, local_effect))
			continue
		if skill.has(WEAK_ELEMENTAL.KEY):
			WEAK_ELEMENTAL.reveal(self, skill, target)
			continue
		if debuff_only:
			public_combat.contact(self, skill, target, 0)
			_emit_verified_source_effect(skill, "success", target.combat_hit_position())
			continue
		if series:
			_reference_hit_series(skill, target, area_cast, victims.size())
		else:
			deal_damage(skill, target, Vector2.INF, area_cast, rolled)
		_repeat_landed(skill, target)
		if skill.has("source_kill_debuff"): _apply_kill_debuff(str(skill.id), skill.source_kill_debuff, target)
		elf_fire.landed(skill, target)
		var landed: bool = true
		if not is_instance_valid(target) or target.dead:
			_open_change(skill, true)
			continue
		if skill.has("status"):
			# Resistance only rejects the rider. A miss never reaches this stage.
			landed = _land_status(skill, target, local_effect)
		elif skill.has("contract523"):
			landed = public_combat.start_link(self, skill, target)
			log_skill_effect(skill, target, landed)
			_emit_verified_source_effect(skill, "success" if landed else "fail", target.combat_hit_position())
		if skill.has("approx_tail523"): run_chain(str(skill.id), skill.approx_tail523, target, cast_shared, area_cast)
		_open_change(skill, landed)
		if is_instance_valid(target) and not target.dead: trigger("on_hit", target, skill)
	if skill.has("self_stacks"):
		var config: Dictionary = skill.self_stacks
		stack(str(skill.id), {"atk":config.get("atk", 2)}, int(config.get("max", 3)), float(config.get("duration", 15)))
	if area_cast: world._end_area_hud_refresh()
	else: world._refresh_combat_hud()
	if area_started != 0: FRAME_HITCH.detail("skill.area_apply", area_started)

## The control beside a hit: whether it took hold.
func _land_status(skill: Dictionary, target: TwilightMonster, local_effect: bool) -> bool:
	var applied: bool = status.apply(skill, target, world)
	log_skill_effect(skill, target, applied)
	if applied:
		source_status_landed(str(skill.id), skill, target)
		if local_effect: public_combat.status_applied(self, skill, target)
		vfx.maintain_status(presentation_id(skill), target, Status.landed_kind(skill))
		_emit_verified_source_effect(skill, "success", target.combat_hit_position())
	else:
		_emit_fx(presentation_id(skill), "resist", target.combat_hit_position())
		_emit_verified_source_effect(skill, "fail", target.combat_hit_position())
		elf523.after_failed_status(skill, target)
	return applied

func _reference_hit_series(skill: Dictionary, target: TwilightMonster, area_cast: bool = false, count: int = 1) -> void:
	var hits: int = 1 if skill.get("reference_hits_split", false) else clampi(source_reference_hits(skill), 1, Catalog.SOURCE523.MAX_SOURCE_HITS)
	if skill.has("reference_extra_hit_chance") and world.rng.randf() < float(skill.reference_extra_hit_chance):
		hits = mini(Catalog.SOURCE523.MAX_SOURCE_HITS, hits + 1)
	var focused: bool = skill.has("reference_focus_damage") and count < 3
	var effect: int = _reference_effect(skill)
	var attack: Dictionary = skill.duplicate(false) if focused or hits > 1 or effect > 0 else skill
	if effect > 0:
		attack["source_spell"] = effect
		if _transformed_passes_reduction(skill, effect): attack["source_pass_reduction"] = true
	if focused:
		attack["power"] = int(float(skill.get("power", 20)) * (1 + float(skill.reference_focus_damage)))
	for hit: int in hits:
		if not is_instance_valid(target) or target.dead: break
		if hits > 1: attack[COMBAT_LOG_HIT] = [hit + 1, hits]
		deal_damage(attack, target, Vector2.INF, area_cast)
		if attack.has("hit_heal523") and world.hp > 0: world.hp = mini(world._effective_max_hp(), world.hp + int(attack.hit_heal523))

## Whether the effect spell an owned passive puts in this skill's place passes
## the target's reduction (썬더 플릭 with 기가 드라이브: 107403).
func _transformed_passes_reduction(skill: Dictionary, cast: int = -1) -> bool:
	if cast < 0: cast = _reference_effect(skill)
	return cast > 0 and cast != int(catalog.source523.REFERENCE_SOURCE_EFFECTS[str(skill.id)]) and catalog.source523.passes_reduction(cast)

## The effect spell a reference skill's hits run now, 0 when it has none.
func _reference_effect(skill: Dictionary) -> int:
	var source523 = catalog.source523
	var effect: int = int(source523.REFERENCE_SOURCE_EFFECTS.get(str(skill.get("id", "")), 0))
	if effect <= 0 or source523.profiles.is_empty() or Catalog.SOURCE523.SOURCE_ROWS.not_installed(): return 0
	return source523.transformed_effect(effect, progression._owns, catalog.possible_owned_records())

## Hit count of a reference skill: its own "hits", or, for a reference skill
## bound to an original effect spell (player_skills523 REFERENCE_SOURCE_EFFECTS)
## with the archive installed, that spell's SpellAttackMultiple after the
## caster's owned SpellTransformID rows (썬더 플릭 2, with 기가 드라이브 3).
func source_reference_hits(skill: Dictionary) -> int:
	var effect: int = _reference_effect(skill)
	return catalog.source523.source_attack_multiple(effect) if effect > 0 else int(skill.get("hits", 1))

## 제노사이드(레퀴엠) (passive 92943, buff 77603 SpellTransformID 62624 → 92953).
## Hits per bundle: 3 — basis "user confirmation 2026-12-10" (no 523 row holds
## the number; the passive text pattern "피격 대상이 적을수록 대미지가 강해지는
## 집중 타격 효과 (NPC 한정)" describes it). 92953 SpellSplashMultiple (BonusType
## 9803 "스플래시 공격 n번 발동 확률", Value 100000 / UIUnit 10000×100 = 10 %,
## BonusApplicationType 4 target n = 2) = "더블 슬래시": the bundle fires 2
## times in total. Its HP recovery (NextSpellClassID 94073 RestorationID 133)
## has no amount in the pack (미해석) and is not applied. The PC-only extra hit
## (InvokeOption 16773 → 94313, TargetKind 52 PCButMe) is not applied (미해석).
const REQUIEM_SKILL := "lmref_bd6c944f9db2b192"
const GENOCIDE_SKILL := "lmref_e3a5b72d38720e91"
const REQUIEM_HITS := 3
const REQUIEM_EFFECT := 92953
## Strikes of the last bundle(s), for tests: [[instance id, damage or -1 for a miss], ...].
var requiem_last_strikes: Array = []
var requiem_last_bundles: int = 0

func requiem_genocide_active(skill: Dictionary) -> bool:
	if str(skill.get("id", "")) != GENOCIDE_SKILL or str(skill.get("mode", "")) != "attack": return false
	var requiem: Dictionary = catalog.record_for(REQUIEM_SKILL)
	return not requiem.is_empty() and catalog.owned(requiem)

## The "더블 슬래시" roll: {chance, count} from the installed 92953 row, {} without the pack.
func requiem_double_slash() -> Dictionary:
	var source523 = catalog.source523
	if source523.profiles.is_empty() or Catalog.SOURCE523.SOURCE_ROWS.not_installed(): return {}
	return source523.source_splash_multiple(REQUIEM_EFFECT)

## REQUIEM_HITS hits per bundle over the NPC targets in range: one each on up
## to 3 different targets (primary first), the rest going round again to the
## targets present (1 target: 3 hits; 2 targets: 2 + 1). A target that dies
## passes its remaining hits to the living ones; none alive ends the bundle.
## Every hit rolls its own hit chance, damage, critical and reduction and
## shows its own number (deal_damage).
func requiem_genocide_strikes(skill: Dictionary, npcs: Array[TwilightMonster], area_cast: bool) -> void:
	requiem_last_strikes = []
	requiem_last_bundles = 0
	var bundles: int = 1
	var splash: Dictionary = requiem_double_slash()
	if not splash.is_empty() and world.rng.randf() < float(splash.chance): bundles = int(splash.count)
	var attack: Dictionary = skill.duplicate(false)
	attack.erase("reference_extra_hit_chance")
	attack.erase("reference_focus_damage")
	var struck: Dictionary = {}
	for _bundle: int in bundles:
		var alive: Array = npcs.filter(func(target: Variant) -> bool: return is_instance_valid(target) and not target.dead)
		if alive.is_empty(): break
		requiem_last_bundles += 1
		var order: Array = alive.slice(0, mini(REQUIEM_HITS, alive.size()))
		var next: int = 0
		for _hit: int in REQUIEM_HITS:
			order = order.filter(func(target: Variant) -> bool: return is_instance_valid(target) and not target.dead)
			if order.is_empty():
				# Remaining hits move to any other living target in range.
				order = npcs.filter(func(target: Variant) -> bool: return is_instance_valid(target) and not target.dead).slice(0, REQUIEM_HITS)
				if order.is_empty(): break
			var target: TwilightMonster = order[next % order.size()]
			next += 1
			if world.rng.randf() >= hit_chance(attack, target):
				target.show_miss()
				requiem_last_strikes.append([target.get_instance_id(), -1])
				continue
			var before: int = target.hp
			deal_damage(attack, target, Vector2.INF, area_cast)
			requiem_last_strikes.append([target.get_instance_id(), before - target.hp])
			struck[target] = true
	for target: Variant in struck:
		if is_instance_valid(target) and not target.dead: trigger("on_hit", target, skill)

## Original "cast when the debuff runs out" spells (player_skills523
## _with_expire_spell): 데스 스턴(레퀴엠) stun 66264 → 63164 처형. One small
## record per stunned target, bounded; nothing is spawned while waiting.
const MAX_EXPIRE_SPELLS := 64
var expire_spells: Array = []
## Last fired execution, for tests: {target, hit, damage}.
var last_expire_spell: Dictionary = {}

## What an original debuff that just landed still starts: its forced target
## (ForceFixTarget), its spell for the time it runs out, and a 지배 (AttackRandomCompany) on its own side.
func source_status_landed(owner: String, spec: Dictionary, target: TwilightMonster) -> void:
	if not is_instance_valid(target) or target.dead: return
	if owner == VENOM.MASTERY: venom.landed(spec, target)
	if spec.has("taunt_reach"): target.apply_taunt(maxf(target.taunt_remaining, status.last_duration), int(spec.taunt_reach))
	if spec.has("on_expire"):
		var entry: Dictionary = {"target":weakref(target), "life_id":target.life_id, "owner":owner, "spec":spec.on_expire}
		if str(spec.get("status","")) != "stun": entry["remaining"] = status.last_duration
		# Put on again, the debuff still runs out once: when its longer time ends.
		var held: Array = expire_spells.filter(func(other: Dictionary) -> bool: return other.target.get_ref() == target and other.life_id == entry.life_id and other.spec.spell_id == entry.spec.spell_id)
		if held.is_empty():
			if expire_spells.size() < MAX_EXPIRE_SPELLS: expire_spells.append(entry)
		else:
			if entry.has("remaining"): entry.remaining = maxf(entry.remaining, float(held[0].get("remaining", 0.0)))
			held[0].merge(entry, true)
	if spec.has("drain523"):
		_drains = _drains.filter(func(entry: Dictionary) -> bool: return entry.target.get_ref() != target)
		_drains.append({"target":weakref(target), "life_id":target.life_id, "spec":spec.drain523, "clock":1.0})
	# An AI user's own side is no monster: it only fears.
	if float(spec.get("attack_company", 0)) > 0.0 and not bool(target.get_meta("is_player_combatant", false)) and dominated.size() < MAX_EXPIRE_SPELLS:
		dominated = dominated.filter(func(entry: Dictionary) -> bool: return entry.target.get_ref() != target)
		dominated.append({"target":weakref(target), "life_id":target.life_id, "interval":float(spec.attack_company), "clock":float(spec.attack_company), "remaining":status.last_duration})

## 아수라 76188: each second the hold is on, a share of the target's maximum HP;
## the caster recovers what it really lost.
var _drains: Array = []
func _tick_drains(delta: float) -> void:
	for index: int in range(_drains.size() - 1, -1, -1):
		var entry: Dictionary = _drains[index]
		var target: TwilightMonster = entry.target.get_ref() as TwilightMonster
		if not is_instance_valid(target) or target.dead or target.life_id != int(entry.life_id) or not status.has_source_debuff(target, int(entry.spec.buff_id)):
			_drains.remove_at(index)
			continue
		entry.clock -= delta
		if float(entry.clock) > 0.0: continue
		entry.clock += 1.0
		var amount: int = int(float(target.max_hp) * float(entry.spec.rate))
		if int(entry.spec.high) > 0: amount = mini(amount, int(entry.spec.high))
		var before: int = target.hp
		target.take_damage(maxi(amount, int(entry.spec.low)), false, "poison")
		var healed: int = int(maxi(0, before - (target.hp if is_instance_valid(target) else 0)) * float(entry.spec.heal))
		if healed <= 0 or world.hp <= 0: continue
		world.hp = mini(world._effective_max_hp(), world.hp + healed)
		world._refresh_combat_hud()

## 카이저 76238 AttackRandomCompany: every SpellDebuffInterval the afflicted
## monster strikes a random monster in its own attack reach. TWILIGHT: no row
## holds the damage of that strike, so it is the monster's own attack. An AI
## user is not of its side, and hitting one here would be the player's PvP.
var dominated: Array = []
func _tick_dominated(delta: float) -> void:
	for index: int in range(dominated.size() - 1, -1, -1):
		var entry: Dictionary = dominated[index]
		var actor: TwilightMonster = entry.target.get_ref() as TwilightMonster
		entry.remaining -= delta
		if not is_instance_valid(actor) or actor.dead or actor.life_id != int(entry.life_id) or float(entry.remaining) < 0.0:
			dominated.remove_at(index)
			continue
		entry.clock -= delta
		if float(entry.clock) > 0.0: continue
		entry.clock += float(entry.interval)
		var near: Array[TwilightMonster] = []
		var reach: float = maxf(96.0, actor.current_attack_range())
		for child: Node in world.monsters_root.get_children():
			if child is TwilightMonster and child != actor and not child.dead and not bool(child.get_meta("is_player_combatant", false)) and child.global_position.distance_to(actor.global_position) <= reach: near.append(child)
		if near.is_empty(): continue
		near[world.rng.randi_range(0, near.size() - 1)].take_damage(maxi(1, int(actor.attack_power)), false, "skill_dominated")
		event_counts["dominated"] = int(event_counts.get("dominated", 0)) + 1

## The debuff a hit of this skill leaves whether or not the target survives it
## (AmmoAttackBuffOnDie): its rows on a living target, its OnDie spell at once
## when the same hit killed it.
func _apply_kill_debuff(owner: String, child: Dictionary, target: TwilightMonster) -> void:
	if not is_instance_valid(target): return
	if target.dead: _source_target_died(target, {"on_kill":child.source_debuff.on_kill})
	elif not bool(child.get("chained", false)): approx_cast_child(owner, child, target)

## RemoveBuffAfterActionByOnDie: the target died with the debuff on it, by any
## hand. SpellCastGroupClear ends the reuse time of the group's skills, at most
## once per `throttle` seconds.
func _source_target_died(_target: Node, held: Dictionary) -> void:
	var spec: Dictionary = held.get("on_kill", {})
	var throttle: String = "source_kill_reset:%d" % int(spec.get("spell_id", 0))
	if float(world.skill_cooldowns.get(throttle, 0)) > 0.0: return
	for group: int in spec.get("groups", []):
		for peer: Dictionary in cast_group_peers(group): world.skill_cooldowns.erase(str(peer.get("name", "")))
	if float(spec.get("throttle", 0)) > 0.0: world.skill_cooldowns[throttle] = float(spec.throttle)
	event_counts["source_kill_reset"] = int(event_counts.get("source_kill_reset", 0)) + 1

func _tick_expire_spells(delta: float = 0.0) -> void:
	for index: int in range(expire_spells.size() - 1, -1, -1):
		var entry: Dictionary = expire_spells[index]
		var target: TwilightMonster = entry.target.get_ref() as TwilightMonster
		if not is_instance_valid(target) or target.dead or target.life_id != int(entry.life_id):
			expire_spells.remove_at(index)
			continue
		if entry.has("remaining"):
			entry.remaining -= delta
			if float(entry.remaining) > 0.0: continue
		elif target.is_stunned(): continue
		expire_spells.remove_at(index)
		if entry.spec.has("child"): approx_cast_child(str(entry.owner), entry.spec.child, target)
		else: fire_expire_spell(str(entry.owner), entry.spec, target)

## 63164: damage = lost HP × SpellDamagePercentByHP (15 %), clamped to
## SpellDamageMin/MaxByHP (500..1500), fixed magic (no critical, no element)
## that skips the damage-reduction stage (IgnoreDamageReductionCalculation).
## Hit = SpellHitProbabilityBase (55 %); its by-level row has no
## SpellHitProbabilityMultiplier, so no level step is applied.
func fire_expire_spell(owner: String, spec: Dictionary, target: TwilightMonster) -> void:
	last_expire_spell = {"target":target.get_instance_id(), "hit":false, "damage":0}
	if world.rng.randf() >= float(spec.get("hit_chance", 0.0)):
		target.show_miss()
		return
	var lost: int = maxi(0, int(target.max_hp) - int(target.hp))
	var amount: int = int(float(lost) * float(spec.get("lost_hp_percent", 0.0)))
	if int(spec.get("max", 0)) > 0: amount = mini(amount, int(spec.max))
	amount = maxi(amount, int(spec.get("min", 0)))
	if amount <= 0: return
	var before: int = target.hp
	world._deal_successful_player_hit(target, amount, false, "magic", true, true, {"ignore_damage_reduction":true})
	last_expire_spell = {"target":target.get_instance_id(), "hit":true, "damage":before - (target.hp if is_instance_valid(target) else 0), "amount":amount}
	event_counts["approx_spell:"+owner] = int(event_counts.get("approx_spell:"+owner,0)) + 1

## 사용자 결정 B 2026-12-10 (2026-11-16 pvp_only_to_npc 방침): an original
## enemy-PC area row (player_skills523 `pc_area`) runs the rest of the chain on
## up to `limit` living monsters within `radius` of the struck target, nearest
## first (the target itself first). One pass each; no per-hit nodes.
func approx_pc_area(owner: String, child: Dictionary, center: TwilightMonster, shared: Dictionary = {}, missed: Array = []) -> void:
	var area: Dictionary = child.pc_area
	# IncludeTargettingTarget=false (블레이드 스턴 99741, 카이저 87478): the
	# monster the cast was aimed at has had its own hit; TargetLimitCount others.
	var others: bool = not bool(area.get("primary", true))
	var caster: bool = bool(area.get("from_caster", false))
	var limit: int = int(area.limit)
	var angle: float = deg_to_rad(float(area.get("angle", 0)))
	var victims: Array[TwilightMonster] = targets({"shape":"self_circle" if caster else "target_circle","radius":float(area.radius),"targets":limit + (1 if others else 0) if angle <= 0.0 else 64}, null if caster else center)
	if others: victims.erase(center)
	if angle > 0.0:
		var ahead: Vector2 = world.player.global_position.direction_to(center.global_position)
		victims = victims.filter(func(victim: Variant) -> bool: return victim == center or absf(ahead.angle_to(world.player.global_position.direction_to(victim.global_position))) <= angle / 2.0)
	if victims.size() > limit: victims.resize(limit)
	for victim: TwilightMonster in victims:
		run_chain(owner, child, victim, shared, true, missed.duplicate())
	run_self_chain(owner, child, shared)

## Runs one chain on one target. `shared` belongs to the whole cast: effects on
## the caster run once in it, a TargetLimitCount inside an area counts down in
## it, and applied tells whether a status landed. `inside`: the targets were
## already chosen by an area, so a node's own area is not searched again. `missed`:
## the "landing" marks (player_skills523._follows_landing) that did not land on
## this target; what waits for one of them ("after_landing") is left out.
func run_chain(owner: String, child: Dictionary, target: TwilightMonster, shared: Dictionary = {}, inside: bool = false, missed: Array = []) -> void:
	var outer: bool = _approx_effects_deferred
	_approx_effects_deferred = true
	var cursor: Dictionary = child
	while not cursor.is_empty():
		if not missed.is_empty() and _follows_miss(cursor, missed):
			cursor = cursor.get("next", {})
			continue
		if float(cursor.get("wait", 0)) > 0.0:
			# Original NextSpellDelay (룬 스트라이크 95752: 1.2 s).
			var later: Dictionary = cursor.duplicate(false)
			later.erase("wait")
			_waiting_chains.append({"left":float(cursor.wait), "owner":owner, "child":later, "target":weakref(target) if is_instance_valid(target) else null, "life":target.life_id if is_instance_valid(target) else -1, "shared":shared, "inside":inside, "missed":missed, "generation":world.combat_generation})
			break
		shared.erase("landed")
		if _child_allowed(cursor):
			if str(cursor.get("effect","")) in Catalog.SOURCE523.SELF_EFFECTS: _run_self_node(owner, cursor, shared)
			elif not is_instance_valid(target) or target.dead: pass
			elif not inside and cursor.has("pc_area"):
				if bool(cursor.get("dash",false)): _approx_dash(target, cursor)
				approx_pc_area(owner, cursor, target, shared, missed)
				break
			elif not (inside and cursor.has("limit") and not is_same(cursor, child)) or _count_down(cursor, shared):
				approx_cast_child(owner, cursor, target, shared)
		if cursor.has("landing") and not shared.has("landed"): missed.append(cursor.landing)
		cursor = cursor.get("next", {})
	if not outer: _flush_approx_target_effects()

static func _follows_miss(child: Dictionary, missed: Array) -> bool:
	return child.has("after_landing") and missed.any(func(spell: int) -> bool: return spell in child.after_landing)

## Only the parts of a chain that act on the caster.
func run_self_chain(owner: String, child: Dictionary, shared: Dictionary = {}) -> void:
	var cursor: Dictionary = child
	while not cursor.is_empty():
		if str(cursor.get("effect","")) in Catalog.SOURCE523.SELF_EFFECTS and not cursor.has("wait") and _child_allowed(cursor): _run_self_node(owner, cursor, shared)
		cursor = cursor.get("next", {})

func _run_self_node(owner: String, child: Dictionary, shared: Dictionary) -> void:
	var key: String = "self:%d:%s:%d" % [int(child.get("spell_id",0)), str(child.get("effect","")), int(child.get("buff_id",0))]
	if shared.has(key): return
	shared[key] = true
	approx_cast_child(owner, child, null)

static func _count_down(child: Dictionary, shared: Dictionary) -> bool:
	var key: String = "limit:%d" % int(child.get("effect_spell", child.get("spell_id",0)))
	if int(shared.get(key,0)) >= int(child.limit): return false
	shared[key] = int(shared.get(key,0)) + 1
	return true

## Original RequiredSpellClassID of a sub-spell: only once that skill is
## learned (요정 45102/45112/45122/45142, 하트 시커 123632).
func _child_allowed(child: Dictionary) -> bool:
	return not child.has("requires") or (child.requires as Array).all(func(spell: int) -> bool: return catalog._spell_learned(spell))

var _waiting_chains: Array = []
func _tick_waiting_chains(delta: float) -> void:
	for index: int in range(_waiting_chains.size() - 1, -1, -1):
		var entry: Dictionary = _waiting_chains[index]
		entry.left = float(entry.left) - delta
		if float(entry.left) > 0.0: continue
		_waiting_chains.remove_at(index)
		if int(entry.generation) != int(world.combat_generation) or world.hp <= 0: continue
		var target: TwilightMonster = (entry.target as WeakRef).get_ref() as TwilightMonster if entry.target != null else null
		if is_instance_valid(target) and target.life_id != int(entry.life): target = null
		run_chain(str(entry.owner), entry.child, target, entry.shared, bool(entry.inside), entry.missed)

## 우라칸: the bundle's enemy-PC damage/debuff children on monsters around the caster.
func approx_pc_area_after_buff(skill: Dictionary) -> void:
	var area: Dictionary = skill.approx_pc_area_after_buff
	if area.has("parts"): AREA_BUNDLE.run(self, skill); return
	var id: String = str(skill.get("id", ""))
	var victims := targets({"shape":"self_circle","radius":float(area.radius),"targets":int(area.limit)}, null)
	_approx_effects_deferred = true
	for victim: TwilightMonster in victims:
		for node: Dictionary in area.nodes:
			if not is_instance_valid(victim) or victim.dead: break
			if _child_allowed(node): approx_cast_child(id, node, victim)
	_flush_approx_target_effects()
	invokes.repeat_area(id, str(skill.name), area)
	if id == _urakan.OWNER: _urakan.start(self, skill, victims)

static func presentation_id(skill: Dictionary) -> String:
	return str(skill.get("visual_skill_id", skill.get("id", "")))

func turn_undead_chance(skill: Dictionary, target: TwilightMonster) -> float:
	if not is_instance_valid(target) or target.dead or not target.is_undead(): return 0.0
	if target.status_immunities.has("turnUndead") or target.status_immunities.has("turn_undead"): return 0.0
	# The original rows; without them the bounds and the upgrade bonus of
	# balance.json (CUSTOM_BALANCE), as the boss exclusion is in both.
	var rows: Dictionary = skill.get("turn523", {})
	var chance: float = clampf(Status.row_chance(catalog.source523.level_rows(int(rows.spell_id)), float(rows.chance), target, world), 0.0, float(rows.high)) if not rows.is_empty() else clampf(hit_chance(skill, target) + float(skill.get("turn_accuracy_bonus", 0)), float(skill.get("turn_min_chance", .05)), float(skill.get("turn_max_chance", .99)))
	if target.is_boss: chance *= clampf(float(skill.get("turn_boss_factor", 0)), 0, 1)
	return chance

static func roll_turn_undead(random: RandomNumberGenerator, chance: float) -> bool:
	return random.randf() < clampf(chance, 0, 1)

## The sprite a Bonus of the skill's own spell or buffs names (`kind`: its
## BonusType), once at `point`.
func show_bonus_picture(skill: Dictionary, kind: String, point: Vector2) -> bool:
	var profile: Dictionary = catalog.source523.profiles.get(str(skill.get("id", "")), {})
	var entries: Array = profile.get("bonuses", []).duplicate()
	for buff: Dictionary in profile.get("buffs", []): entries.append_array(buff.get("bonuses", []))
	for entry: Dictionary in entries:
		if entry.type.get("Name") == kind: return world.player.original_source_preview.notify_current_source_table_effect("Bonus", entry.bonus, "Value", point, 0)
	return false

## 매직 마스터: its buff names a picture for the staff's normal attack
## (AttackEffectSpriteID 18951, AttackEffectWeaponTypeID 5). Shown on the struck
## target; the original's place for it is not recorded in the tables.
func _show_attack_effect(target: TwilightMonster, attack: Dictionary, source_skill: Dictionary) -> void:
	if not ORIGINAL_PROCS._normal(attack, source_skill) or not is_instance_valid(target): return
	var buff: Dictionary = world.active_skill_buffs.get("매직 마스터", {})
	if buff.get("reference_magic_normal", false) and world._current_attack_kind() == "magic": show_bonus_picture({"id":buff.skill_id}, "AttackEffectSpriteID", target.global_position)

## The sprite of one row of a small original table, on the player.
func show_table_picture(table: String, id: int, field: String, action: int = -1) -> bool:
	return world.player.original_source_preview.notify_current_source_table_effect(table, preload("res://scripts/resources/current523_definition_rows.gd").row(table, id), field, world.player.global_position, 0, action)

func resolve_turn_undead(skill: Dictionary, target: TwilightMonster) -> void:
	var chance := turn_undead_chance(skill, target)
	# Recheck at impact: changing race, gaining immunity or a stale target must
	# not turn a previously valid projectile into an ordinary damage spell.
	if chance <= 0: return
	if not roll_turn_undead(world.rng, chance):
		target.show_miss()
		_emit_fx(presentation_id(skill), "resist", target.combat_hit_position())
		_emit_verified_source_effect(skill, "fail", target.combat_hit_position())
		world.hud.append_log(str(skill.name) + " · " + target.monster_name + " 저항")
		_turn_failed(skill, target)
		return
	# Use the NPC death signal/drop/XP path, with no weapon lifesteal, critical
	# roll or recursive on-hit proc attached to this instant-death effect.
	target.take_damage(target.hp, false, "turnUndead")
	_emit_fx(presentation_id(skill), "impact", target.combat_hit_position(), Vector2.INF, {"ground_point":target.global_position})
	_emit_verified_source_effect(skill, "impact", target.combat_hit_position())
	_emit_verified_source_effect(skill, "success", target.combat_hit_position())
	event_counts[str(skill.id)] = int(event_counts.get(str(skill.id), 0)) + 1
	world.hud.append_log(str(skill.name) + " · " + target.monster_name + " 언데드 즉사")

## SideEffectProbability of a 턴 언데드 that failed: 31521 on the monster, with
## its picture (8987). The same buff again only starts anew.
func _turn_failed(skill: Dictionary, target: TwilightMonster) -> void:
	var rows: Dictionary = skill.get("turn523", {})
	if not rows.has("side_chance") or world.rng.randf() >= float(rows.side_chance): return
	var buff: Dictionary = TURN_ROWS._buff(int(rows.side_buff), true)
	if buff.is_empty(): return
	status.set_native_equipment_modifiers(target, {"buff":{"source_buff":buff.raw}, "source_spell":{"ID":int(rows.spell_id)}}, float(rows.side_seconds), buff.modifiers, {})
	show_bonus_picture(skill, "SideEffectSpriteID", target.global_position)
	world.hud.append_log(target.monster_name + " 강화 %d초" % int(rows.side_seconds))

## The skill's own original SpellBonus calculation flags (player_skills523
## ORIGINAL_IGNORE_FLAGS): magic_resistance, damage_reduction, reduction_percent.
static func spell_ignores(skill: Dictionary, flag: String) -> bool:
	var flags: Variant = skill.get("source_spell_ignores")
	return flags is Dictionary and bool(flags.get(flag, false))

func hit_chance(skill: Dictionary, target: TwilightMonster) -> float:
	if skill.has("source_hit_chance"): return Status.row_chance(catalog.source523.level_rows(int(skill.get("source_hit_spell",0))), float(skill.source_hit_chance), target, world)
	if str(skill.get("attack_type", "")) == "magic":
		# Original IgnoreMagicResistance: the target's MR does not lower the hit.
		var resistance: int = 0 if spell_ignores(skill, "magic_resistance") else world.card_collections.magic_resistance_after_pierce(maxi(0, target.magic_resistance + int(status.magic_resist_change(target))))
		return world._magic_hit_chance(world._magic_accuracy_stat() - world._pve_only_accuracy(target, "magic") + int(stat("magicPenetration")), resistance)*world.halphas_star.combat.hit_factor(world.player)
	var accuracy: int = world._ranged_accuracy_stat() if str(skill.get("attack_type", "")) == "ranged" else world._melee_accuracy_stat()
	accuracy += int(skill.get("source_addition_hit", 0))
	return physical_hit_chance(accuracy, target,str(skill.get("attack_type","melee")), float(skill.get("source_ignore_dodge", 0.0)))

func physical_hit_chance(accuracy: int, target: TwilightMonster,attack_kind: String="melee", ignore_dodge: float=0.0) -> float:
	# Normal attacks and physical skills read the same live, life-scoped defense.
	# Keep the shared formula's AC normalization and nonnegative DG floor.
	var avoidance: float=status.modifier(target,"er" if attack_kind=="ranged" else "dg")
	avoidance+=status.modifier(target,"source_ranged_evasion" if attack_kind=="ranged" else "source_melee_evasion")
	if attack_kind == "ranged" and world.job_class == "요정": avoidance -= stat("rangedPierce")
	if bool(target.get_meta("is_player_combatant",false)):
		avoidance-=world.pvp_evasion_ignore_stat(attack_kind)
		accuracy-=world._pve_only_accuracy(target,attack_kind)
	# IgnoreDodgeProb of the skill's own spell: that share of the evasion is passed by.
	if ignore_dodge > 0.0 and avoidance > 0.0: avoidance *= 1.0 - ignore_dodge
	# Original Pierce{Melee,Range}Evasion lowers the target's DG/ER at this
	# avoidance step, never below 0, and is never accuracy (decision a-2,
	# 2026-12-10): a target with no evasion is hit exactly as before.
	return world._physical_hit_chance(accuracy, target.hit_armor_class() + int(status.modifier(target, "ac")) + _ac_decrease(target), world._avoidance_after_evasion_ignore(int(avoidance),attack_kind))*world.halphas_star.combat.hit_factor(world.player)

## ArmorClassDecreasePercent of the target's AC, at least ArmorClassDecreaseMinimum.
func _ac_decrease(target: TwilightMonster) -> int:
	var percent: float = status.modifier(target, "source_ac_decrease_pct")
	return maxi(int(absf(float(target.armor_class)) * percent / 100.0), int(status.modifier(target, "source_ac_decrease_min"))) if percent > 0.0 else 0

func _roll_skill_damage(skill: Dictionary, target: TwilightMonster) -> Dictionary:
	var amount: int = 0
	var critical: bool = false
	if bool(skill.get("source523_weapon_attack", false)) or bool(skill.get("source523_weapon_based", false)):
		# The effect row has no SpellDamageBase/dice (트리플 애로우 120712 ranged,
		# 포우 슬레이어 122992 melee; SpellAttackType): every hit is that weapon
		# attack, rolled as a normal attack (weapon + ammo + damage stats + crit
		# + element). The arrows were paid by spend().
		var weapon_kind: String = "ranged" if str(skill.get("attack_type", "melee")) == "ranged" else "melee"
		var invisible: bool = bool(skill.get("invisible_arrow", false)) # 무형 화살, whatever is worn
		var shop: Dictionary = WEAPON_AMMO.selected(world, world._weapon_ammo_family()) if weapon_kind == "ranged" and not invisible else {}
		var bonus: int = world._roll_ammo_profile(world._elemental_weapon().get("arrow", {}), target) if invisible else -1
		if skill.has("paid_arrow") and world._weapon_ammo_family().is_empty():
			shop = skill.paid_arrow.shop
			bonus = world._roll_ammo_profile(skill.paid_arrow.profile, target)
		var roll: Dictionary = world._normal_hit_damage_roll(target, weapon_kind, shop, bonus)
		amount = int(roll.damage) + (0 if skill.has("proc523") else progression.consume_attack_buff(weapon_kind)); critical = bool(roll.critical)
		# SpellWeaponBasedDamage / UseAmmoDamage with its own SpellDamageBase +
		# dice (쇼크 스턴, 블레이드 스턴, 하울 ...): the weapon attack plus the
		# row's base + dice. TWILIGHT 근사: the tables give the weapon flag and
		# the dice, not how the two combine; the sum is the reading used.
		if bool(skill.get("source523_weapon_based", false)): amount += Catalog.SOURCE523.roll_power(skill, world.rng)
		if skill.has("hp_share523"): amount += elf_fire.hp_share(skill.hp_share523, target, int(roll.damage))
	elif bool(skill.get("weapon_large_max", false)):
		# FixedWeaponMaxLargeDamage + IgnoreAttackTypeStatBonus: the weapon's
		# large damage whatever the target's size, no stat bonus, plus the row.
		amount = Catalog.SOURCE523.roll_power(skill, world.rng) + ITEM_OPTIONS.weapon_size_damage(world._equipped_weapon_record(), true)
		critical = world.rng.randf() < world._critical_chance(world._player_critical_rate("melee") + world._pvp_weapon_critical(target, "melee"), target.critical_resistance)
		if critical: amount = world._player_critical_damage(amount, "melee")
	else:
		# Original base + dice when the bound SpellClass declares them (player_skills523).
		amount = Catalog.SOURCE523.roll_power(skill, world.rng) + int(world.card_collections.spell_damage_bonus(skill)) + int(stat("lfe") * float(skill.get("lfe_scale", 0)))
		var source_kind: String=str(skill.get("attack_type","melee"))
		amount += world._magic_item_buff_damage() if source_kind == "magic" else world._weapon_item_buff_damage(source_kind)
		if world.get("growth")!=null and not bool(target.get_meta("is_player_combatant",false)):
			amount+=int(world.growth.bonus("pve_"+source_kind+"_damage:flat"))
			# The growth reduction ignore is damage-reduction ignore, applied by
			# target_damage (world._damage_reduction_ignore), never damage.
		amount = int(amount * (1 + equipment_modifier(skill, "damage_percent") / 100.0))
		amount = int(amount * (1 + equipment_modifier(skill, "level_bonus") * float(runtime_defaults.get("equipment_level_damage_percent", {}).get("value", 2)) / 100.0))
		amount = int(amount * (1 + status.modifier(target, "taken") + (status.modifier(target,"magic_taken") if str(skill.get("attack_type", "")) == "magic" else 0)))
		amount = world._elemental_damage_to_monster(maxi(1, amount), str(skill.get("element", "physical")), target)
		critical = world.rng.randf() < world._critical_chance(world._player_critical_rate(str(skill.get("attack_type", "melee"))) + world._pvp_weapon_critical(target, str(skill.get("attack_type", "melee"))), target.critical_resistance)
		if critical: amount = world._player_critical_damage(amount, str(skill.get("attack_type", "melee")))
	return {"amount":amount, "critical":critical}

func deal_damage(skill: Dictionary, target: TwilightMonster, link_from: Vector2 = Vector2.INF, area_cast: bool = false, rolled: Dictionary = {}) -> void:
	if target.dead: return
	# The roll, the damage and the hit's effects each checked every worn item
	# again; one hit checks them once (world.gd _worn_hold_begin).
	var holds: bool = world.has_method("_worn_hold_begin")
	if holds: world._worn_hold_begin()
	_deal_held_damage(skill, target, link_from, area_cast, rolled)
	if holds: world._worn_hold_end()

func _deal_held_damage(skill: Dictionary, target: TwilightMonster, link_from: Vector2, area_cast: bool, rolled: Dictionary) -> void:
	var local_effect: bool = PUBLIC_COMBAT.uses_local_effect(skill)
	var single_contact: bool = not area_cast and skill.get("mode")=="attack" and str(skill.get("shape","single"))=="single" \
		and not skill.has("status") and int(skill.get("hits",1))==1 and not skill.has("reference_extra_hit_chance")
	var health_before: int = target.hp if local_effect or single_contact else 0
	if rolled.is_empty(): rolled = _roll_skill_damage(skill, target)
	var amount: int = rolled.amount
	if skill.has("scale523"): amount = int(amount * float(skill.scale523)) # a charged cast (DamageScale)
	var critical: bool = rolled.critical
	_landed_critical = critical
	var logged_amount: int = maxi(1, amount)
	gunner.begin_hit(skill)
	if world.get("growth")!=null:
		var main_target: bool = str(skill.get("shape","single")) != "area" or (not area_cast and target == world.selected_monster)
		var context: Dictionary = {"skill_damage":0, "source_spell":hit_spell(skill)}
		if skill.has("reference_armor_pierce"): context["reference_armor_pierce"] = skill.reference_armor_pierce
		# Original IgnoreDamageReductionCalculation / IgnoreCalculateReductionPercent
		# of the skill's own SpellClass skip the target's reduction stage(s).
		if spell_ignores(skill, "damage_reduction"): context["ignore_damage_reduction"] = true
		if spell_ignores(skill, "reduction_percent"): context["ignore_reduction_percent"] = true
		if bool(skill.get("source_pass_reduction", false)): context["pass_reduction"] = true
		if bool(skill.get("source_dark_attack", false)): context["dark_attack"] = true
		if skill.has("after_reduction_scale"): context["after_reduction_scale"] = float(skill.after_reduction_scale)
		world._deal_successful_player_hit(target, maxi(1, amount), critical, str(skill.get("attack_type","magic")), main_target, true, context)
		logged_amount = int(context.skill_damage)
	else:world._deal_successful_player_hit(target, maxi(1, amount), critical,str(skill.get("attack_type","melee")))
	gunner.end_hit()
	log_multi_hit(skill, target, logged_amount, critical)
	if local_effect and is_instance_valid(target):
		public_combat.contact(self, skill, target, maxi(0, health_before - int(target.hp)))
		if target.dead: PUBLIC_COMBAT.reset_on_kill(self, skill)
	if not area_cast and not _explodes_later: _emit_verified_source_effect(skill, "impact", target.global_position, single_contact and target.hp < health_before)
	if critical: _emit_verified_source_effect(skill, "critical", target.global_position)
	if not area_cast and not _is_verified_source_skill(skill):
		_emit_fx(presentation_id(skill), "impact", target.combat_hit_position(), link_from,
			{"direction":world.player.global_position.direction_to(target.global_position), "critical":critical, "ground_point":target.global_position})
	event_counts[str(skill.id)] = int(event_counts.get(str(skill.id), 0)) + 1

var equipment_source_depth: int=0
func execute_equipment_source_spell(profile: Dictionary,target: TwilightMonster,expected_life: int,context: Dictionary) -> Dictionary:
	if profile.get("mode")!="source_buff_modifiers":return execute_equipment_source_damage(profile,target,expected_life,context)
	var source=preload("res://scripts/crafting/patch523_equipment_spells.gd")
	if equipment_source_depth>0 or not source.eligible(world,profile,target,expected_life,context):return {"ok":false,"error":"원본 장비 버프 실행 조건 확인 필요"}
	var values: Dictionary=source.buff_values(profile)
	if values.is_empty() or (values.modifiers.has("source_hold") and target.status_immunities.has("hold")):return {"ok":false,"error":"원본 버프 단위/면역 확인 필요"}
	equipment_source_depth+=1
	var raw: Dictionary=profile.source_spell
	world.skill_cooldowns["equipment523|"+str(context.instance_id)+"|"+str(int(raw.ID))]=float(raw.CastDelay)/1000.0
	var chance: int=source.buff_chance_raw(world,profile,target)
	if chance<=0 or (chance<1000000 and world.rng.randi_range(0,999999)>=chance):
		equipment_source_depth-=1;target.show_miss()
		return {"ok":true,"hit":false,"applied":false,"damage":0,"spell_class_id":int(raw.ID),"hit_weight":chance}
	var low: float=float(values.SpellDebuffMinDuration);var high: float=float(values.SpellDebuffMaxDuration)
	var duration: float=low if low==high else world.rng.randf_range(low,high)
	var applied: bool=status.set_native_equipment_modifiers(target,profile,duration,values.modifiers,context)
	if applied and values.modifiers.has("source_hold"):target.apply_hold(duration)
	if applied and world.option_awakening!=null:world.option_awakening.combat.emit_spell(raw,target)
	world.hud.append_log("원본 장비 디버프 · %s · %.2f초 · 원본 수치/대상 + TWILIGHT 적중 계산" % [str(raw.Name),duration])
	equipment_source_depth-=1
	return {"ok":true,"hit":true,"applied":applied,"damage":0,"spell_class_id":int(raw.ID),"buff_class_id":int(profile.buff.source_buff.ID),"duration":duration,"hit_weight":chance}

func execute_equipment_source_damage(profile: Dictionary,target: TwilightMonster,expected_life: int,context: Dictionary) -> Dictionary:
	# This is a separate native identity entrypoint on the existing execution
	# owner. It neither grants/learns a curated skill nor charges its cast cost.
	var source=preload("res://scripts/crafting/patch523_equipment_spells.gd")
	if equipment_source_depth>0 or not source.eligible(world,profile,target,expected_life,context):return {"ok":false,"error":"원본 장비 주문의 타깃/소유/실행 조건 확인 필요"}
	var values: Dictionary=source.values(profile)
	var raw: Dictionary=profile.source_spell
	var key: String="equipment523|"+str(context.instance_id)+"|"+str(int(raw.ID))
	if float(world.skill_cooldowns.get(key,0))>0:return {"ok":false,"error":"원본 장비 주문 재사용 대기"}
	equipment_source_depth+=1
	var fixed: bool=profile.mode=="fixed_ignore_mr_dr"
	if not fixed and world.rng.randf()>=hit_chance({"attack_type":"magic"},target):
		target.show_miss();equipment_source_depth-=1
		return {"ok":true,"hit":false,"spell_class_id":int(raw.ID),"damage":0}
	var amount: int=int(values.get("SpellDamageBase",0))
	for die: int in range(int(values.get("SpellDamageDiceNumber",0))):amount+=world.rng.randi_range(1,int(values.get("SpellDamageDiceSpotCount",0)))
	if not fixed:
		var element: String=str({0:"physical",1:"fire",2:"water",3:"wind",4:"earth"}.get(int(raw.get("ElementalTypeID",0)),""))
		if element.is_empty():equipment_source_depth-=1;return {"ok":false,"error":"원본 속성 실행 조건 확인 필요"}
		amount=world._elemental_damage_to_monster(maxi(1,amount),element,target)
		amount=target_damage(amount,target,"magic")
	# A native equipment proc is one effect, not another normal/curated attack.
	# Only the spell's own drain applies. It does not enter normal attack hooks.
	world.skill_cooldowns[key]=float(raw.CastDelay)/1000.0
	var drain: int = int(values.get(source.DRAIN_HP,0))
	var prior_target_hp: int = target.hp if drain > 0 else 0
	target.take_damage(maxi(0,amount),false,"magic")
	if drain > 0 and world.hp > 0 and is_instance_valid(target):
		# The source provides the rate. TWILIGHT uses actual HP lost (including
		# the overkill cap) and rounds the resulting recovery down.
		var recovered: int = int(maxi(0,prior_target_hp-target.hp)*drain/source.PER_MILLION)
		if recovered > 0:
			var healed_hp: int = mini(world._effective_max_hp(),world.hp+recovered)
			if healed_hp > world.hp:
				world.hp = healed_hp
				world._refresh_combat_hud()
	if world.option_awakening!=null:world.option_awakening.combat.emit_spell(raw,target)
	world.hud.append_log("원본 장비 주문 · %s · 피해 %d · 원본 주사위/조건 + TWILIGHT 전투 단계" % [str(raw.Name),amount])
	equipment_source_depth-=1
	return {"ok":true,"hit":true,"spell_class_id":int(raw.ID),"damage":amount}

func apply_buff(skill: Dictionary, force_stealth: bool = false, present: bool = true) -> void:
	if buff_outranked(skill): return
	var stats: Dictionary = skill.get("stats", {})
	var buff: Dictionary = {"remaining":float(skill.duration),"skill_id":str(skill.id),"skill_stats":stats.duplicate(true),"stealth":force_stealth or skill.mode == "stealth","break_on_damage":bool(skill.get("break_on_damage", false)),"break_on_attack":bool(skill.get("break_on_attack",false)),"drain_mp_percent":float(skill.get("drain_mp_percent", 0)),"speed":float(stats.get("speed", 1))}
	if skill.has("reference_pulse"):
		buff["reference_pulse"] = skill.reference_pulse
		buff["pulse_clock"] = float(skill.reference_pulse.interval)
	if skill.has("reference_hit_status"): buff["reference_hit_status"] = skill.reference_hit_status
	if skill.get("reference_magic_normal", false): buff["reference_magic_normal"] = true
	if bool(skill.get("reference_stationary", false)):
		buff["reference_stationary"] = true
		buff["reference_origin"] = world.player.global_position
	if PUBLIC_COMBAT.uses_local_effect(skill) and skill.has("reference_kill_stacks"):
		buff["reference_kill_stacks"] = skill.reference_kill_stacks
	var flags: Dictionary = _group_flags(skill)
	if not flags.is_empty():
		buff.merge(flags.duplicate(true), true)
		var group: Array = flags.get("source_buff_group", [])
		if not group.is_empty():
			for other: String in world.active_skill_buffs.keys():
				var held: Array = world.active_skill_buffs[other].get("source_buff_group", [])
				if other != str(skill.name) and not held.is_empty() and int(held[0]) == int(group[0]): dispel_active_buff(other)
			if _item_group_priority(int(group[0])) >= 0: world.end_item_buff_group(int(group[0]), str(skill.name))
	if skill.has("invoke_buff"): buff["invoke_buff"] = int(skill.invoke_buff)
	else: _apply_upkeep(buff, str(skill.id), str(skill.name))
	world.active_skill_buffs[str(skill.name)] = buff
	if stats.has("cannotBeTargeted"): untargetable = float(skill.duration)
	hit_stats_dirty = true
	vfx.maintain(str(skill.id), world.player, float(skill.duration))
	world._refresh_skill_stealth_visual()
	world._refresh_speed_modifiers()
	if world.player != null: world.player.set_skill_speed_multiplier(world._active_skill_speed_multiplier())
	if present: _present_skill_buff(skill)

## An original passive (SpellTypeID 3) that runs as a worn buff, 카운터 리벤지 34862:
## on while it can be used, without a cast or a time of its own. Its slot is
## for the strike an evasion opens.
var _always_on: Array[Dictionary] = []
var _always_on_source: Array[Dictionary] = []
func _keep_always_on() -> void:
	var records: Array[Dictionary] = catalog.possible_owned_records()
	if not is_same(records, _always_on_source):
		_always_on_source = records
		_always_on = records.filter(func(record: Dictionary) -> bool: return bool(record.get("reference_always_on", false)) or record.has("reference_extra_use"))
	for record: Dictionary in _always_on:
		var name: String = str(record.name)
		if record.has("reference_extra_use"):
			_show_extra_use(record, name)
			continue
		if world.active_skill_buffs.has(name):
			# An old save's timed one has no "passive": it showed seconds that stood still.
			world.active_skill_buffs[name]["remaining"] = float(record.duration)
			world.active_skill_buffs[name]["passive"] = true
		elif world.hp > 0 and catalog.owned(record) and catalog.enabled(record):
			apply_buff(catalog.resolve(record), false, false)
			if world.active_skill_buffs.has(name):
				world.active_skill_buffs[name]["passive"] = true
				world._publish_timed_buff_hud()

## The original cost of each second replaces the local ones, on a cast and on a
## load; the MP part is the buff's own drain (tick), whether its stat rows were
## read or not.
func _apply_upkeep(buff: Dictionary, id: String, name: String) -> void:
	var upkeep: Dictionary = invokes.upkeep(id, name)
	if upkeep.has("expire_spell"): buff["expire_spell"] = int(upkeep.expire_spell)
	if not upkeep.has("mp") and not upkeep.has("items"): return
	buff["drain_mp_percent"] = float(upkeep.get("mp_percent", 0.0))
	buff["drain_mp_min"] = int(upkeep.get("mp", 0))
	if upkeep.has("items"): buff["upkeep_items"] = upkeep.items
	if buff.has("reference_pulse"):
		buff["reference_pulse"] = buff.reference_pulse.duplicate()
		for field: String in ["mp", "mp_percent", "items"]: buff.reference_pulse.erase(field)

## Buffs an invoked spell put on: kept under their own name, with their own stats.
static func _invoked_buff(name: String) -> bool: return name.contains(" (발동") or name.ends_with(" (불사)")

func _present_skill_buff(skill: Dictionary) -> void:
	# Existing self-buff application is the presentation event. No periodic
	# replay, duration inference or status activation is created by the renderer.
	# Speed refresh may rebind a pending class body and clear its overlays.
	# Attach the spell after that owner has completed its work.
	if str(skill.get("mode","")) in ["buff","counter","stealth"] or (skill.get("local_design",false) and skill.has("reference_visual523")):
		_emit_verified_source_effect(skill, "effect", world.player.global_position)
		_emit_verified_source_effect(skill, "success", world.player.global_position)

func dispel_active_buff(name: String) -> bool:
	if not world.active_skill_buffs.has(name): return false
	var buff: Dictionary = world.active_skill_buffs[name]
	var id: String = str(buff.get("skill_id",""))
	var row: Dictionary = catalog.record_for(id)
	if str(buff.get("summon_stage","")) == "shield": remove_guardian_shield_buff(id)
	world.active_skill_buffs.erase(name)
	if not id.is_empty():
		toggles.erase(id); shields.erase(id); vfx.remove_persistent(id)
	refresh_buff_visuals()
	return true

func heal(skill: Dictionary, amount: int) -> void:
	var maximum: int = world._effective_max_hp()
	var before: int = world.hp
	var effective := maxi(0, amount + int(stat("lfe") * float(skill.get("lfe_scale", 0))))
	if str(skill.get("mode",""))=="heal" and world.get("growth")!=null: effective = world.growth.magic_healing(effective)
	effective=world.card_collections.magic_heal(effective)
	if str(skill.get("mode","")) in world.PATCH523_ENHANCE.policy().get("healing_magic_modes",[]):
		effective=maxi(0,int(round(float(effective)*(1.0+maxf(0.0,world._equipment_inven_sum("healing_magic_pct"))/100.0))))
	var source_heal_input: int = effective
	effective = EQUIPMENT523_COMBAT.magical_heal(world._all_equipped_records(),effective)
	var whole: bool = str(skill.get("mode", "")) == "heal" and _ignores_heal_decrease(skill)
	effective = world.patch523_npc_spells.extensions.healing(effective,false,whole)
	var generation: int = int(world.combat_generation)
	world.apply_patch523_healing(source_heal_input,false,whole)
	if generation != int(world.combat_generation): return
	if bool(skill.get("overflow_shield", false)) and before + effective > maximum:
		var cap := int(maximum * float(skill.get("shield_cap_percent",100)) / 100.0)
		shields[str(skill.id)] = {"amount":mini(cap, before + effective - maximum),"remaining":float(skill.get("shield_duration",skill.get("duration", 12)))}
	if str(skill.get("mode", "")) == "heal" and not skill.get("stats", {}).is_empty() and not skill.get("stealth_after", false): apply_buff(skill)
	_emit_fx(str(skill.id), "impact", world.player.global_position)
	if not skill.has("_late_effect"): _emit_verified_source_effect(skill, "impact", world.player.global_position)

## 풀 힐 47412 IgnoreHPHealDecreasePercent: "회복 마법량 감소 효과 무시".
func _ignores_heal_decrease(skill: Dictionary) -> bool:
	return catalog != null and catalog.source523 != null and catalog.source523._spell_value(_cast_spell(skill), "IgnoreHPHealDecreasePercent") == 1

func break_attack_buffs() -> void:
	end_buffs("break_on_attack")

func stack(id: String, stats: Dictionary, limit: int, duration: float, triggered: bool = false) -> void:
	var count := mini(limit, int(stacks.get(id, {}).get("count", 0)) + 1)
	stacks[id] = {"count":count,"stats":stats,"remaining":duration}
	if _triggered_fx_hidden(triggered): return
	_emit_fx(id, "impact", world.player.global_position)
	_emit_verified_source_effect({"id":id}, "impact", world.player.global_position)

## 70371 and Urakan's 107843 share one mark counter per monster life.
## Both use the existing TWILIGHT passive's payoff, not another area hit.
##
## Original rows (decision 2026-12-22): 16 s; AC -5 / -10 / -10 % and DG -3 / -6
## / -9 at 1 / 2 / 3 marks (each row replaces the one before). The third runs the
## shock: a stun of stun_seconds with the third row's penalty and 10 % less stun
## resistance, and no new mark while it lasts (BuffClass 70681). The text also
## names damage at three marks and no row holds an amount: the power is 추정.
## Returns whether a mark was left. 우라칸 counts one per pulse (urakan523).
func apply_thunder_mark(skill: Dictionary, target: TwilightMonster, from_plate: bool = false) -> bool:
	if not is_instance_valid(target) or target.dead: return false
	var id := str(skill.id)
	var key := target.get_instance_id()
	var held: Dictionary = status.debuffs.get(key, {})
	if Status.same_life(held,target) and held.sources.has("status:" + id): return false
	var previous: Dictionary = marks.get(key, {})
	var count := (int(previous.get("count",0)) if Status.same_life(previous,target) else 0) + 1
	var current := {"target":weakref(target),"life_id":target.life_id,"count":count,"remaining":16.0}
	marks[key] = current
	var penalty := {"ac":int(abs(target.armor_class) * (.05 if count == 1 else .10)),"dg":-3 * count}
	status.set_modifiers(target,"mark:" + id,16.0,penalty)
	_emit_fx(id, "impact", target.combat_hit_position())
	_emit_verified_source_effect(skill, "impact", target.combat_hit_position())
	if not from_plate: original_procs.on_mark()
	if count < int(skill.get("stacks", 3)): return true
	# A pulse may reach here outside trigger(). Protect the existing payoff
	# against recursion without changing its damage or control calculation.
	proc_depth += 1
	deal_damage(skill,target)
	proc_depth -= 1
	if Status.same_life(current,target):
		var control := skill.duplicate(true)
		control.merge({"status":"stun","status_chance":1.0,"duration_bounds":skill.get("stun_seconds",[2,2])},true)
		penalty["status_resistance_6"] = -10
		control["debuff"] = penalty
		status.apply(control,target,world)
		status.remove_modifiers(target,"mark:" + id)
	if is_same(marks.get(key),current): marks.erase(key)
	return true

## One walk over many skill records with no state change in between:
## begin_pass() reads the shared inputs (projection signature, worn and map
## spells) once and owned_in_pass()/reference_in_pass() answer each record
## exactly as catalog.owned() and catalog._resolved_reference() would. Begin
## again after anything ran that may change learning, cards, equipment or the
## map. The reference is read only. (Kept here: skill_catalog.gd is part of the
## bake cache keys, so a change there makes the phone rebuild those tables.)
var _pass_equipment_spells: Dictionary = {}
var _pass_map_spells: Array = []

## Records this pass already found unusable. One hit walks the learned skills
## three times (before and after the reduction, and for its procs) and asked
## every skill of another weapon, level or school again each time. Inside one
## hit (world.gd _worn_hold_begin) the answer stays for the next walk while
## the projection signature and the worn and map spells are the same; an
## equipment change drops it with everything else that is held.
var _pass_denied: Dictionary = {}
## [the records that can amplify], once a walk of this hit has read them all.
var _pass_amplify: Array = []

func begin_pass() -> void:
	catalog._refresh_resolved_cache()
	_pass_equipment_spells = catalog.equipment_spells()
	_pass_map_spells = catalog.map_spells()
	_pass_denied = {}
	_pass_amplify = []
	var depth: Variant = world.get("_worn_hold_depth")
	if not depth is int or int(depth) <= 0: return
	var held: Variant = world._worn_held.get("skill_pass")
	if held is Array and held[0] == catalog.resolved_signature and held[1] == _pass_equipment_spells and held[2] == _pass_map_spells:
		_pass_denied = held[3]
		_pass_amplify = held[4]
	else: world._worn_held["skill_pass"] = [catalog.resolved_signature, _pass_equipment_spells.duplicate(), _pass_map_spells.duplicate(), _pass_denied, _pass_amplify]

func owned_in_pass(record: Dictionary) -> bool:
	if record.has("equipment_spell523"): return _pass_equipment_spells.has(int(record.equipment_spell523)) and catalog.permitted(record)
	if record.has("map_spell523"): return _pass_map_spells.has(int(record.map_spell523)) and catalog.permitted(record)
	return catalog.owned(record)

## owned and, for a record whose projection is not built yet, enabled: only
## records that can run are ever projected, as before.
func may_run_in_pass(record: Dictionary) -> bool:
	var id: Variant = record.get("id")
	if _pass_denied.has(id): return false
	if owned_in_pass(record) and (catalog.resolved_cache.has(str(record.get("id",""))) or catalog.enabled(record)): return true
	_pass_denied[id] = true
	return false

## After entering, a level-up or a weapon change, the next hit had to project
## every learned skill and read every worn item's final blow at once (80-128 ms
## on a PC, against 25 ms for the hit after it). One of them is prepared per
## step instead, as soon as the change has been published. Only values the hit
## would compute itself are kept, under the same checks; a hit that comes
## earlier computes the rest as before.
var _prepare_signature: String = ""
var _prepare_records: Array[Dictionary] = []
var _prepare_at: int = 0
var _prepared_worn: int = -1
const PREPARE_FRAMES: int = 2

func _prepare_hit_step() -> bool:
	if Engine.get_process_frames() % PREPARE_FRAMES != 0: return false
	return _prepare_one()

func _prepare_one() -> bool:
	if catalog.resolved_signature != _prepare_signature:
		_prepare_signature = catalog.resolved_signature
		_prepare_records = catalog.possible_owned_records() if not _prepare_signature.is_empty() else ([] as Array[Dictionary])
		_prepare_at = 0
	if _prepare_at < _prepare_records.size():
		begin_pass()
		# Changed since: the next step starts over with the new state.
		if catalog.resolved_signature != _prepare_signature: return true
		while _prepare_at < _prepare_records.size():
			var record: Dictionary = _prepare_records[_prepare_at]
			_prepare_at += 1
			if catalog.resolved_cache.has(str(record.get("id", ""))) or not may_run_in_pass(record): continue
			reference_in_pass(record)
			break
		return true
	# The worn rows are walked again only after the worn list was rebuilt.
	if world.get("equipment_records_dirty") != false or _prepared_worn == int(world.equipment_record_rebuilds): return false
	if FINAL_BLOW.prepare_step(world): return true
	_prepared_worn = int(world.equipment_record_rebuilds)
	return false

func reference_in_pass(record: Dictionary) -> Dictionary:
	return catalog._resolve_in_current_cache(record)

## What a record's kept projection can never do, read before the ownership
## checks: every hit asked them for about 220 records to find the few that
## amplify damage or answer its event. The answer belongs to exactly that
## projection object, so a new level, card, relic or weapon asks again.
const ROLE_NOT_AMPLIFY: String = "amplify"
var _hit_roles: Dictionary = {}

func _hit_role(record: Dictionary, role: String) -> bool:
	var known: Variant = _hit_roles.get(record.get("id"))
	if not known is Array: return false
	var projection: Variant = catalog.resolved_cache.get(known[0])
	if projection == null or not is_same(projection, known[1]): return false
	if role == ROLE_NOT_AMPLIFY: return not known[2]
	return known[3] != ("on_hit" if role == "on_miss" else role)

func _note_hit_role(record: Dictionary, skill: Dictionary) -> void:
	var id: String = str(record.get("id", ""))
	var known: Variant = _hit_roles.get(record.get("id"))
	if known is Array and is_same(known[1], skill) or not is_same(catalog.resolved_cache.get(id), skill): return
	_hit_roles[record.get("id")] = [id, skill, skill.mode == "amplify", str(skill.get("trigger", "on_damaged" if skill.mode == "stack_defense" else "on_hit"))]

func trigger(event: String, target: TwilightMonster, source_skill: Dictionary = {}, attack: Dictionary = {}) -> void:
	# A repeat's cast rolls only what a normal attack alone fires; everything
	# else already runs for each of its hits, with the skill as the source.
	var repeat: bool = attack.has("repeat_cast")
	if event == "on_hit" and not repeat and str(source_skill.get("mode", "")) != "summon": summons.notify_attack(target)
	# Extra hits, reflected damage, and procs do not recursively proc themselves.
	if proc_depth > 0: return
	proc_depth += 1
	combat_elapsed = 0 if event != "on_skill" else combat_elapsed
	if not repeat: stackable.on_event(event, attack)
	if event == "on_damaged":
		original_procs.on_attacked()
		if is_instance_valid(target): invokes.on_damaged(target)
	if event == "on_kill":
		original_procs.on_kill()
		for buff: Dictionary in world.active_skill_buffs.values():
			var config: Dictionary = buff.get("reference_kill_stacks", {})
			if not config.is_empty(): stack(str(buff.skill_id), config.stats, int(config.limit), float(config.duration))
	# Whether the projection still applies (levels, cards, relics, weapon) is
	# answered once here and again only after a proc ran: nothing else in this
	# loop changes it, and answering it per record cost most of a kill's and a
	# hit's trigger time. The cheap event check also runs before the full
	# enabled() check; both are free of side effects.
	begin_pass()
	var pass_current: bool = true
	_index_proc_records()
	var candidates: Array[Dictionary] = _trigger_records
	for base: Dictionary in candidates:
		if not pass_current:
			begin_pass()
			pass_current = true
		if _hit_role(base, event) or not may_run_in_pass(base): continue
		var skill: Dictionary = reference_in_pass(base)
		_note_hit_role(base, skill)
		if repeat and not bool(skill.get("reference_normal_only", false)): continue
		var expected := str(skill.get("trigger", "on_damaged" if skill.mode == "stack_defense" else "on_hit"))
		var native_delta: float = Catalog.RELIC_LEVELS.EFFECTS.INVOKE.delta_for(skill, attack)
		if event == "on_miss":
			if expected != "on_hit" or native_delta <= 0: continue
		elif expected != event: continue
		if not catalog.enabled(base): continue
		var id := str(skill.id)
		if float(world.skill_cooldowns.get(id, 0)) > 0: continue
		var local_effect: bool = PUBLIC_COMBAT.uses_local_effect(skill)
		if not PUBLIC_COMBAT.proc_allowed(skill, target, source_skill, attack, world): continue
		if local_effect:
			if str(skill.mode) == "toggle_proc" and not bool(toggles.get(id, false)): continue
			var every: int = int(skill.get("reference_every", 0))
			if every > 1:
				var count: int = int(reference_hit_counts.get(id, 0)) + 1
				reference_hit_counts[id] = count % every
				if count < every: continue
		var chance: float = native_delta if event == "on_miss" else float(skill.get("proc_chance", 1)) + native_delta
		if world.rng.randf() >= clampf(chance, 0, 1): continue
		# The proc may alter its action; the shared projection stays as it is.
		skill = skill.duplicate(true)
		pass_current = false
		match str(skill.mode):
			"stack_defense": stack(id, {"damageReduction":skill.get("reduction_per_stack", 1)}, int(skill.get("max_stacks", 5)), float(skill.duration))
			"stack_attack": stack(id, {"atk":skill.get("atk_per_stack", 1),"meleeHit":skill.get("hit_per_stack", 1)}, int(skill.get("max_stacks", 5)), float(skill.duration))
			"mark":
				apply_thunder_mark(skill,target)
			"toggle_proc":
				if not is_instance_valid(target) or target.dead: continue
				if local_effect:
					var items: Dictionary = skill.get("proc_items", {})
					if not items.is_empty() and not original_procs._pay(id, items):
						original_procs._tell_missing({"key":id, "record":base}, items)
						continue
					_reference_proc_impact(skill, target)
				elif bool(toggles.get(id, false)):
					var cost := skill.duplicate(true)
					cost["mp"] = 0
					if not spend(cost): continue
					var last: TwilightMonster = target
					var visited: Array[TwilightMonster] = []
					for _bounce: int in range(int(skill.get("targets", 3))):
						if last == null: break
						var from: Vector2 = world.player.combat_projectile_origin() if visited.is_empty() else visited.back().combat_hit_position()
						deal_damage(skill, last, from)
						visited.append(last)
						last = next_chain_target(last, visited, float(skill.radius))
				else: deal_damage(skill, target)
			"proc":
				if not local_effect and event == "on_skill" and str(source_skill.get("school", "")) != str(skill.get("trigger_school", "rune")): continue
				if skill.has("heal"): heal(skill, int(skill.heal))
				if event == "on_kill": original_procs.show_drain(id, "KillNPCDrainEffectSpriteID")
				if skill.has("mana"):
					world.mp = mini(world._effective_max_mp(), world.mp + int(skill.mana))
					_emit_fx(id, "impact", world.player.global_position)
					_emit_verified_source_effect(skill, "impact", world.player.global_position)
				if local_effect:
					PUBLIC_COMBAT.temporary_buff(self, skill)
					var shield: int = int(skill.get("reference_shield", 0))
					var guarded: bool = false
					if shield > 0:
						shields[id] = {"amount":shield,"remaining":float(skill.duration)}
						guarded = gunner.raise_guard(id)
						if guarded: gunner.show_guard()
						else: _emit_verified_source_effect(skill, "success", world.player.global_position)
					# 105611 stands for the whole proc: no picture of 67741 beside it.
					_reference_proc_impact(skill, target, not guarded)
				elif is_instance_valid(target) and not target.dead:
					if skill.has("power") and event in ["on_hit", "on_miss"]: deal_damage(skill, target)
		world.skill_cooldowns[id] = float(skill.get("proc_cooldown", 0))
	if event == "on_hit":
		approx_attack_spells(target, attack)
		original_procs.on_attack(target, attack, source_skill, true)
		_show_attack_effect(target, attack, source_skill)
		gunner.on_attack(target, attack, source_skill)
	if event == "on_hit" and is_instance_valid(target) and not target.dead:
		if source_skill.is_empty() and world.job_class in ["암흑기사","신성검사"]:
			for buff: Dictionary in world.active_skill_buffs.values():
				if not buff.has("reference_hit_status") or invokes.buff_has(str(buff.skill_id), "spell"): continue
				var followup: Dictionary = {"id":buff.skill_id,"status":buff.reference_hit_status,"duration":1.8,"status_chance":.16}
				if status.apply(followup, target, world): _emit_verified_source_effect(followup, "success", target.combat_hit_position())
		progression.on_normal_hit(target,source_skill)
		local_runtime.on_hit(target,source_skill)
		if not repeat: trigger_equipment(target)
	proc_depth -= 1

func _reference_proc_impact(skill: Dictionary, target: TwilightMonster, shown: bool = true) -> void:
	if not is_instance_valid(target) or target.dead: return
	var direction: Vector2 = world.player.global_position.direction_to(target.global_position)
	var center: TwilightMonster = null if skill.get("shape", "") in ["self_circle", "cone", "line"] else target
	var targets_hit := targets(skill, center, direction)
	for victim: TwilightMonster in targets_hit:
		if skill.has("power"): _reference_hit_series(skill, victim)
		else: public_combat.contact(self, skill, victim, 0)
		if not victim.dead and skill.has("status") and status.apply(skill, victim, world):
			public_combat.status_applied(self, skill, victim)
			venom.landed(skill, victim)
		if shown and not skill.has("power"): _emit_verified_source_effect(skill, "impact", victim.combat_hit_position())

func trigger_equipment(target: TwilightMonster) -> void:
	var fired: Dictionary = {}
	for record: Dictionary in world._all_equipped_records():
		var links: Array = equipment_links.get(str(record.get("name", "")), []).duplicate(true)
		links.append_array(record.get("skill_procs", []))
		for entry: Dictionary in links:
			var id := str(entry.get("skill_id", ""))
			if id.is_empty() or fired.has(id) or entry.get("status", "") == "BLOCKED": continue
			var chance := float(entry.get("chance", equipment_balance.get(str(entry.get("key", "")), {}).get("value", 0)))
			if world.rng.randf() >= chance: continue
			var skill := catalog.record_for(id).duplicate(true)
			if skill.is_empty(): continue
			var ancestry: Array[String] = []
			while str(skill.mode) == "upgrade":
				ancestry.push_front(str(skill.id))
				if ancestry.size() > catalog.records.size(): break
				skill = catalog.record_for(str(catalog.relations.get(str(skill.id), {}).get("upgrades_from", ""))).duplicate(true)
				if skill.is_empty(): break
			if skill.is_empty(): continue
			for augment_id: String in ancestry: skill.merge(catalog.relations[augment_id].get("patch", {}), true)
			fired[id] = true
			match str(skill.mode):
				"attack", "status", "turn_undead": impact(skill, target)
				"heal": heal(skill, int(skill.get("heal", 0)))
				"buff": apply_buff(skill)

func next_chain_target(previous: TwilightMonster, visited: Array[TwilightMonster], radius: float, allowed: Callable = Callable()) -> TwilightMonster:
	var result: TwilightMonster = null
	var distance := radius * radius
	for child: Node in world.monsters_root.get_children():
		if not child is TwilightMonster or child.dead or visited.has(child): continue
		var d := previous.global_position.distance_squared_to(child.global_position)
		if d < distance and (not allowed.is_valid() or allowed.call(child)) and world._has_line_of_sight_world(previous.global_position, child.global_position):
			result = child
			distance = d
	return result

## skip_percent: the hitting spell's original IgnoreCalculateReductionPercent
## (the percent reduction stage is skipped; flat reduction still applies).
## pass_percent: the hit ignores all of a positive percent reduction
## (기가 드라이브); a negative one still adds damage.
func target_damage(amount: int, target: TwilightMonster,kind: String="", local_pierce: float=0.0, extra_flat_ignore: int=0, skip_percent: bool=false, pass_percent: bool=false) -> int:
	# One common successful-hit boundary covers normal attacks, skills and
	# equipment procs. Instant death intentionally bypasses that boundary.
	var pierce: float = world.totem_reduction_pierce() if world.has_method("totem_reduction_pierce") else 0.0
	# Original Pierce*DamageReduction of this attack kind lowers each flat
	# reduction of the target in order, never below 0; what is left reaches
	# the target's own reduction (NPC DamageReduction / AI user reduction).
	# A learned skill's reduction ignore (배쉬, 발키리, 에테르 웨폰, 룬 마스터리:
	# referenceReductionIgnore) and the hit's conditional flat ignore (fear,
	# extra_flat_ignore) join it here: an ignore is never damage (decision a-2,
	# 2026-12-10), so a target with no reduction takes nothing extra.
	var ignore: int = world._damage_reduction_ignore(kind) if world.has_method("_damage_reduction_ignore") else 0
	ignore += maxi(0, int(stat("referenceReductionIgnore"))) + maxi(0, extra_flat_ignore)
	var status_reduction: float = status.effective_reduction(target,maxf(pierce, local_pierce))
	var result: int=status.damage_after_reduction(amount,target,maxf(pierce, local_pierce),ignore)
	ignore = maxi(0, ignore - int(ceil(maxf(0.0, status_reduction))))
	if kind=="ranged":
		var ranged_reduction: int = int(status.modifier(target,"source_ranged_reduction"))
		result=maxi(1,result-world.PATCH523_EQUIPMENT_COMBAT.reduction_after_ignore(ranged_reduction,ignore))
		if ranged_reduction > 0: ignore = maxi(0, ignore - ranged_reduction)
	world.PATCH523_EQUIPMENT_COMBAT.carry_ignore(target, ignore)
	if kind in ["melee","ranged","magic"] and not skip_percent:
		var settings: Dictionary=world.PATCH523_ENHANCE.policy()
		var percentage: float=clampf(status.modifier(target,"source_"+kind+"_reduction_pct")+status.modifier(target,"source_reduction_pct"),float(settings.get("source_buff_reduction_min_pct",-300)),float(settings.get("source_buff_reduction_max_pct",90)))
		# Original Ignore*DamageReductionPercent lowers only a positive percent
		# reduction, never below 0 (2026-12-10); a negative one is left alone.
		if percentage > 0.0 and pass_percent: percentage = 0.0
		elif percentage > 0.0 and world.has_method("_damage_reduction_ignore_percent"):
			percentage = maxf(0.0, percentage - float(world._damage_reduction_ignore_percent(kind)) - hit_percent_ignore)
		result=maxi(1,int(round(result*(1-percentage/100.0))))
	return result

## Original Attacked{Melee,Range,Magic,Dark}DamageScale of a debuff (스태틱
## 필드 70671): the target takes that much more from attacks and spells of that
## kind. It is no reduction, so a hit that ignores reductions gets it too. A
## normal attack turned into magic is AttackType 72 with its own row
## (AttackedMeleeMagicDamageScale); without one it reads the magic row.
func received_damage(amount: int, target: TwilightMonster, kind: String, ordinary: bool = false) -> int:
	if status.debuffs.is_empty() or kind not in ["melee", "ranged", "magic", "dark"]: return amount
	var percent: float = status.modifier(target, "source_magic_attack_taken_pct") if ordinary and kind == "magic" else 0.0
	if percent == 0.0: percent = status.modifier(target, "source_" + kind + "_taken_pct")
	return maxi(1, int(round(amount * (1.0 + percent / 100.0)))) if percent != 0.0 else amount

func reference_npc_healing(target: TwilightMonster, amount: int) -> int:
	var fraction: float = status.modifier(target, "healing_taken")
	if fraction == -1.0:
		# TWILIGHT 근사: with the original HPHealDecreasePercent (1,150,000 =
		# 115 %) what it takes beyond the whole heal is the damage (15 %).
		var beyond: float = status.modifier(target, "source_hp_heal_decrease_raw") / 1000000.0 - 1.0
		if beyond > 0.0: amount = int(amount * beyond + 0.0001)
		if amount > 0: target.take_damage(amount, false, "skill_reversed_healing")
		return 0
	return maxi(0, int(amount * (1.0 + fraction)))

func attack_context(kind: String, by_spell: bool, hit: bool, main_target: bool = true, critical: bool = false) -> Dictionary:
	return {"confirmed":true,"attack_type":kind,"by_spell":by_spell,"hit":hit,"main_target":main_target,"critical":critical,"source_weapon_type":preload("res://scripts/animation/source_weapon_banks.gd").local_type(world._current_weapon_type())}

func trigger_relic_miss(target: TwilightMonster, kind: String) -> void:
	if proc_depth > 0 or not is_instance_valid(target) or target.dead: return
	var attack: Dictionary = attack_context(kind, false, false)
	begin_pass()
	if not original_procs.options().is_empty():
		proc_depth += 1
		original_procs.on_attack(target, attack, {}, false)
		proc_depth -= 1
		if target.dead: return
		begin_pass()
	invokes.begin("", "hit")
	if invokes.peek("spell").any(func(invoke: Dictionary) -> bool: return bool(invoke.on_miss)):
		proc_depth += 1
		approx_attack_spells(target, attack, false)
		proc_depth -= 1
		if target.dead: return
		begin_pass()
	# No new event/RNG side effects when no active native miss increment exists.
	for base: Dictionary in catalog.possible_owned_records():
		if base.mode != "proc" or ORIGINAL_PROCS.replaces(str(base.id)) or not may_run_in_pass(base): continue
		if Catalog.RELIC_LEVELS.EFFECTS.INVOKE.delta_for(reference_in_pass(base), attack) > 0 and catalog.enabled(base):
			trigger("on_miss", target, {}, attack)
			return

## Original InvokeOptionType names whose damage scale applies to the hit
## AFTER the target's reduction ("AfterReduction" in the type name, original
## InvokeOptionType 4 / 18). Attack_DamageScale stays before reduction.
const AFTER_REDUCTION_INVOKE_TYPES: Array[String] = ["Attack_DamageScaleAfterReduction","Attack_ConditionDamageScaleAfterReduction"]
const RELIC_SPELL_INVOKE = preload("res://scripts/cards/relic_spell_invoke.gd")

## Skill ids whose own "amplify" action is an original AfterReduction invoke
## (룬 블로우: InvokeOption 17002 Attack_DamageScaleAfterReduction).
## Read from fixed SPECS, twice a hit: made once (read only).
static var _after_reduction_ids: Dictionary = {}
static func after_reduction_skill_ids() -> Dictionary:
	if not _after_reduction_ids.is_empty(): return _after_reduction_ids
	var result: Dictionary = {}
	for spell: Variant in RELIC_SPELL_INVOKE.SPECS:
		var spec: Dictionary = RELIC_SPELL_INVOKE.SPECS[spell]
		if str(spec.get("type","")) in AFTER_REDUCTION_INVOKE_TYPES and str(spec.get("mode","")) == "amplify": result[str(spec.consumer)] = true
	_after_reduction_ids = result
	return result

static func invoke_after_reduction(invoke: Dictionary) -> bool:
	return str(invoke.get("option_type","")) in AFTER_REDUCTION_INVOKE_TYPES

## The learned records whose projection is not known to be something else. The
## projections stay the same objects while catalog.resolved_clears does.
var _amplify_records: Array[Dictionary] = []
var _amplify_basis: Array = []
func _may_amplify() -> Array[Dictionary]:
	var records: Array[Dictionary] = catalog.possible_owned_records()
	if _amplify_basis.is_empty() or not is_same(_amplify_basis[0], records) or _amplify_basis[1] != catalog.resolved_clears or _amplify_basis[2] != catalog.resolved_cache.size():
		_amplify_basis = [records, catalog.resolved_clears, catalog.resolved_cache.size()]
		_amplify_records = records.filter(func(record: Dictionary) -> bool: return not _hit_role(record, ROLE_NOT_AMPLIFY))
	return _amplify_records

## The rolled damage scale of learned amplify passives and approximated
## invoke options, split by the original stage: before (Attack_DamageScale)
## or after (…AfterReduction) the target's reduction.
func _amplify_multiplier(attack: Dictionary, after_reduction: bool) -> float:
	var multiplier := 1.0
	var option := 0
	if attack.is_empty() and not _repeat_attack.is_empty():
		if not _repeat_attack.scales.has(after_reduction):
			_repeat_attack.scales[after_reduction] = _normal_attack_scale(attack_context(str(_repeat_attack.kind), false, true), after_reduction)
			option = _scale_option
		multiplier = float(_repeat_attack.scales[after_reduction])
	var after_ids: Dictionary = after_reduction_skill_ids()
	# Nothing in this loop changes learning, cards, relics or the weapon, so the
	# projection is checked once, not again for every learned skill, and only
	# amplify records go through the full enabled() check (no side effects).
	begin_pass()
	if _pass_amplify.is_empty():
		var found: Array[Dictionary] = []
		for record: Dictionary in _may_amplify():
			if _hit_role(record, ROLE_NOT_AMPLIFY) or not may_run_in_pass(record): continue
			var projection: Dictionary = reference_in_pass(record)
			_note_hit_role(record, projection)
			if projection.mode == "amplify": found.append(record)
		_pass_amplify.append(found)
	for record: Dictionary in _pass_amplify[0]:
		var skill: Dictionary = reference_in_pass(record)
		if catalog.superseded.has(str(record.id)) or after_ids.has(str(skill.get("id", record.get("id","")))) != after_reduction: continue
		if not catalog.enabled(record): continue
		var chance: float = float(skill.get("proc_chance", 0)) + Catalog.RELIC_LEVELS.EFFECTS.INVOKE.delta_for(skill, attack)
		if world.rng.randf() < clampf(chance, 0, 1) and float(skill.get("multiplier", 1)) > multiplier:
			multiplier = float(skill.get("multiplier", 1))
			option = invokes.amplify_option(str(skill.id))
	var aimed: float = gunner.after_reduction(attack) if after_reduction else 1.0
	if aimed > multiplier:
		multiplier = aimed
		option = 0
	var normal: float = _normal_attack_scale(attack, after_reduction)
	if normal > multiplier:
		multiplier = normal
		option = _scale_option
	# Only the scale the hit really uses shows its sprite, once it lands.
	if option > 0: invokes.fired.append(option)
	return multiplier

## The InvokeOption behind the last _normal_attack_scale, 0 for none.
var _scale_option: int = 0
func _normal_attack_scale(attack: Dictionary, after_reduction: bool) -> float:
	var multiplier: float = original_procs.multiplier(attack, after_reduction)
	_scale_option = original_procs.multiplier_option if multiplier > 1.0 else 0
	# TWILIGHT 근사 invoke options (Attack_DamageScale*) of learned passives.
	for invoke: Dictionary in invokes.peek("amplify"):
		if invoke_after_reduction(invoke) != after_reduction or not approx_invoke_matches(invoke, attack): continue
		if world.rng.randf() < clampf(float(invoke.get("chance",0)), 0, 1) and float(invoke.get("multiplier",1)) > multiplier:
			multiplier = float(invoke.get("multiplier",1))
			_scale_option = int(invoke.get("option_id", 0))
	if after_reduction:
		var by_stat: Array = invokes.stat_multiplier(attack)
		if float(by_stat[0]) > multiplier:
			multiplier = float(by_stat[0])
			_scale_option = int(by_stat[1])
	return multiplier

func outgoing_damage(amount: int, attack: Dictionary = {}) -> int:
	if proc_depth > 0 or counter_depth > 0: return amount
	var multiplier := 1.0
	amount += invokes.flat_damage(attack)
	for buff: Dictionary in world.active_skill_buffs.values():
		var stats: Dictionary = buff.get("skill_stats", {})
		# Its original row scales the weapon damage instead (더블 브레이크 701).
		if stats.has("doubleChance") and invokes.buff_has(str(buff.get("skill_id", "")), "weapon_scale"): continue
		if world.rng.randf() < float(stats.get("doubleChance", 0)): multiplier = maxf(multiplier, float(stats.get("doubleMultiplier", 1)))
	multiplier = maxf(multiplier, _amplify_multiplier(attack, false))
	return maxi(0, int(amount * multiplier))

## The …AfterReduction damage scale of this hit (1.0 when none fires). The
## caller multiplies the damage left after target_damage.
func after_reduction_multiplier(attack: Dictionary = {}) -> float:
	if proc_depth > 0 or counter_depth > 0: return 1.0
	invokes.begin("after", "hit")
	# The cast buff's own scale (트리플 애로우(스피릿)); the highest one counts.
	return maxf(_amplify_multiplier(attack, true), progression.take_attack_scale())

## TWILIGHT 근사: Attack_Spell invokes of learned approximated passives cast
## their child spell once per hit (each passive at most once per hit).
func approx_attack_spells(target: TwilightMonster, attack: Dictionary, landed: bool = true) -> void:
	var fired: Dictionary = {}
	invokes.begin("hit", "")
	for invoke: Dictionary in invokes.peek("spell"):
		if not approx_invoke_matches(invoke, attack): continue
		# A killing hit still counts for an option that waits for so many hits.
		if not is_instance_valid(target) or target.dead and not invoke.has("every"): continue
		if not landed and not bool(invoke.on_miss): continue
		var owner: String = str(invoke.get("skill_id",""))
		if fired.has(owner) or (bool(invoke.get("main_target_only",false)) and not bool(attack.get("main_target",true))): continue
		if invoke.has("switch") and bool(invoke.switch) != original_procs.is_on(owner): continue
		if invoke.has("against_player") and bool(invoke.against_player) != bool(target.get_meta("is_player_combatant", false)): continue
		if invoke.has("learned") and int(catalog.learned.get(invoke.learned, 0)) <= 0: continue
		if invoke.has("every"):
			var count: int = int(reference_hit_counts.get("invoke:%d" % int(invoke.option_id), 0)) + 1
			var full: bool = count >= int(invoke.every)
			# Full on a hit that kills: it waits for the next hit on a living target
			# (추정: no row says so).
			reference_hit_counts["invoke:%d" % int(invoke.option_id)] = 0 if full and not target.dead else mini(count, int(invoke.every) - 1)
			if not full or target.dead: continue
		# Param3: not again on a target that still has it.
		if bool(invoke.get("no_stack", false)) and _approx_debuffed(owner, target): continue
		if not invokes.ready(invoke) or world.rng.randf() >= clampf(float(invoke.get("chance",0)), 0, 1): continue
		if invokes.cast(invoke, target): fired[owner] = true
		elif invoke.has("switch"): original_procs._tell_missing({"key":"invoke:%d" % int(invoke.option_id), "record":catalog.record_for(owner)}, invoke.items)

func _approx_debuffed(owner: String, target: TwilightMonster) -> bool:
	var entry: Dictionary = status.debuffs.get(target.get_instance_id(), {})
	return Status.same_life(entry, target) and entry.sources.keys().any(func(key: String) -> bool: return key.contains("approx523:") and key.ends_with(":" + owner))

## TWILIGHT 근사 (4) "이동기": move next to the target (walkable cell only).
## `move` "behind" (BackwardMovementOfTarget, 쉐도우 그랩 66251): past the target,
## or in front of it where no one can stand behind it.
func _approx_dash(target: TwilightMonster, move: Dictionary = {}) -> void:
	if not is_instance_valid(target) or target.dead: return
	var stop: float = 32.0 * maxi(1, int(move.get("stop_cells", 1)))
	var at: Vector2 = target.global_position
	var toward: Vector2 = at.direction_to(world.player.global_position)
	if bool(move.get("behind", false)):
		var past: Vector2 = at - toward * stop
		# A thin wall is a closed edge between two open cells.
		if past != at and world._is_walkable_world(past) and (world.field_map == null or world.field_map.line_clear(at, past)):
			world.player.global_position = past
			world.player.face_target(at)
			return
	if world.player.global_position.distance_to(at) <= stop: return
	var end: Vector2 = at + toward * stop
	if world._is_walkable_world(end): world.player.global_position = end

## A chain's target-side sprites wait for the whole chain: a later self_buff
## child (플링 #이동 속도) refreshes speed, which may rebind the class body and
## clear the overlays it owns, so the AC 감소 sprite vanished the same frame.
var _urakan := preload("res://scripts/skills/urakan523.gd").new()
var move_attack := preload("res://scripts/skills/move_attack523.gd").new()
var camouflage := preload("res://scripts/skills/camouflage523.gd").new(self)
const VENOM = preload("res://scripts/skills/venom_spread523.gd")
var venom := VENOM.new(self)
var runaway := preload("res://scripts/skills/warrior_runaway523.gd").new(self)
var _approx_effects_deferred: bool = false
var _approx_effect_queue: Array = []

func _approx_target_effect(record: Dictionary, stage: String, target: TwilightMonster) -> void:
	if not is_instance_valid(target) or target.dead: return
	if _approx_effects_deferred: _approx_effect_queue.append([record, stage, target])
	else: _emit_verified_source_effect(record, stage, target.combat_hit_position())

func _flush_approx_target_effects() -> void:
	_approx_effects_deferred = false
	var queued: Array = _approx_effect_queue
	_approx_effect_queue = []
	for entry: Array in queued:
		if entry[1] == "self":
			show_row_effect(entry[0].source523_effect_row, world.player.global_position)
			continue
		var target: Variant = entry[2]
		if is_instance_valid(target) and not target.dead: _emit_verified_source_effect(entry[0], entry[1], target.combat_hit_position())

## The caster-side sprites of a self effect that has its own row, after every
## buff and speed refresh of the cast (those clear the body's overlays). A cast
## shows the skill's own row itself (_present_skill_buff).
func _approx_self_effect(record: Dictionary, child: Dictionary) -> void:
	if not child.has("effect_spell"): return
	if proc_depth == 0 and int(_own_source_effect_row(record).get("ID", 0)) == int(child.effect_spell): return
	if _approx_effects_deferred: _approx_effect_queue.append([record, "self", null])
	else: show_row_effect(record.source523_effect_row, world.player.global_position)

## One SpellClass row's own caster, effect and explosion sprites at `point`.
func show_row_effect(row: Dictionary, point: Vector2, stages: Array = ["cast", "effect", "impact"]) -> void:
	if _triggered_fx_hidden() or not _row_has_original_effect(row): return
	for stage: String in stages:
		if int(row.get(CURRENT523_EFFECT.STAGES[stage], 0)) > 0 and world.player.original_source_preview.notify_current_source_spell_event(row, stage, point, world.player.motion.facing8):
			var key: String = "row_effect:%d:%s" % [int(row.ID), stage]
			event_counts[key] = int(event_counts.get(key, 0)) + 1

## SpellClass rows an effect is drawn with, read once (never written to): a proc
## shows the same one at every hit.
var _effect_rows: Dictionary[int, Dictionary] = {}
var _effect_rows_generation: int = -1
func _effect_row(spell: int) -> Dictionary:
	var source: GDScript = Catalog.SOURCE523.SOURCE_ROWS
	if _effect_rows_generation != source.cache_generation():
		_effect_rows.clear()
		_effect_rows_generation = source.cache_generation()
	if not _effect_rows.has(spell):
		var row: Dictionary = source.row("SpellClass", spell)
		if row.is_empty(): return row
		if _effect_rows.size() >= 64: _effect_rows.clear()
		_effect_rows[spell] = row
	return _effect_rows[spell]

## The record an effect of this child is drawn with: its own SpellClass row when
## that one selects sprites (쇼크 스턴(베테랑) 55344: 20599).
func _child_effect_record(record: Dictionary, child: Dictionary) -> Dictionary:
	# A replaced cast (approx_transform) without a row here shows the replacing one.
	var row: Dictionary = _effect_row(int(child.effect_spell)) if child.has("effect_spell") else (catalog._resolved_reference(record).get("source523_effect_row", {}) if record.has("id") else {})
	if row.is_empty(): return record
	var shown: Dictionary = record.duplicate(false)
	shown["source523_effect_row"] = row
	return shown

## The status key of a chain's debuff: its BuffClass, then the skill's id last
## (status_pictures523 reads both).
static func _child_key(owner: String, child: Dictionary) -> String:
	return "approx523:%d:%s" % [int(child.get("buff_id",0)), owner]

## A hit shows its row on the target; the debuff that the same row leaves does
## not show it again (엘리멘탈 가디언 119862: 18794).
static func _shown_key(child: Dictionary, target: TwilightMonster) -> String:
	return "shown:%d:%d" % [int(child.get("effect_spell", 0)), target.get_instance_id()]

func approx_cast_child(owner: String, child: Dictionary, target: TwilightMonster, shared: Dictionary = {}) -> void:
	var record: Dictionary = catalog.record_for(owner)
	var name: String = str(record.get("name", owner))
	record = _child_effect_record(record, child)
	if bool(child.get("dash", false)) and str(child.get("effect","")) != "dash": _approx_dash(target, child)
	match str(child.get("effect","")):
		"weapon_hit": class_extras.weapon_hit(record, child, target)
		"ground": if is_instance_valid(target): invokes.lay_plates(owner, child, target)
		"damage":
			# A self-cast child chain (approx_self_child) has no target to hit.
			# Original SpellAttackMultiple (player_skills523 child "hits"): each
			# hit rolls its own dice and runs the whole deal_damage stage (hit
			# check is the caller's, critical/element/reduction per hit, one
			# number each). A target that dies mid-sequence takes no more hits.
			var hits: int = clampi(int(child.get("hits",1)), 1, Catalog.SOURCE523.MAX_SOURCE_HITS)
			for hit: int in hits:
				if not is_instance_valid(target) or target.dead: return
				var power: int = int(child.get("base",0))
				for _die: int in int(child.get("number",0)): power += world.rng.randi_range(1, maxi(1,int(child.get("sides",1))))
				var hit_skill: Dictionary = {"id":owner,"name":name,"power":power,"attack_type":str(child.get("attack_type","magic")),"shape":"single",
					"source_spell":int(child.get("effect_spell", child.get("spell_id",0)))} # a carrier's spell_id covers the one it runs
				if hits > 1: hit_skill[COMBAT_LOG_HIT] = [hit + 1, hits]
				# Original SpellWeaponBasedDamage on the child: weapon attack + its dice.
				if bool(child.get("weapon_based", false)): hit_skill["source523_weapon_based"] = true
				if bool(child.get("weapon_large_max", false)): hit_skill["weapon_large_max"] = true
				if child.has("ignores"): hit_skill["source_spell_ignores"] = child.ignores
				if child.has("scale523"): hit_skill["scale523"] = child.scale523
				if bool(child.get("dark", false)): hit_skill["source_dark_attack"] = true
				if record.has("source523_effect_row"): hit_skill["source523_effect_row"] = record.source523_effect_row
				var health: int = target.hp
				if bool(child.get("fixed", false)):
					# FixedMagicDamage: no critical, no element.
					world._deal_successful_player_hit(target, maxi(1, power), false, "magic", true, true, {"ignore_damage_reduction":spell_ignores(hit_skill, "damage_reduction"), "dark_attack":bool(child.get("dark", false))})
					_emit_verified_source_effect(hit_skill, "impact", target.combat_hit_position())
				else: deal_damage(hit_skill, target)
				if child.has("drain") and world.hp > 0:
					# SpellDrainHP: the HP actually lost × rate, rounded down (as the equipment spell).
					world.hp = mini(world._effective_max_hp(), world.hp + int(maxi(0, health - (target.hp if is_instance_valid(target) else 0)) * float(child.drain)))
					world._refresh_combat_hud()
				event_counts["approx_spell:"+owner] = int(event_counts.get("approx_spell:"+owner,0)) + 1
			if is_instance_valid(target): shared[_shown_key(child, target)] = true
		"debuff":
			if not is_instance_valid(target) or target.dead: return
			var span: Array = child.get("duration",[0,0])
			# One source per original BuffClass: the debuffs of one chain
			# (스트라이커 게일 35 / 249 / 59622) stay on the target together.
			var key: String = _child_key(owner, child)
			var debuff: Dictionary = child.get("source_debuff", {})
			if not str(child.get("status","")).is_empty() or child.has("resistance"):
				# TWILIGHT 근사 (4): control rows through the existing status service (resistance, boss factor).
				var modifiers: Dictionary = child.get("modifiers",{}).duplicate()
				modifiers.merge(record.get("reference_status_debuff523",{}), false)
				var control: Dictionary = child.duplicate(false)
				control.merge({"id":key,"duration":float(span[1]),"status_chance":clampf(float(child.get("hit_chance",1)),0,1),
					"duration_bounds":[float(span[0]),float(span[1])],"tick_damage":int(child.get("tick_damage",8)),"tick_interval":float(child.get("tick_interval",1.0)),"debuff":modifiers}, true)
				var applied: bool = status.apply(control, target, world)
				shared["applied"] = bool(shared.get("applied", false)) or applied
				if applied or not child.has("quiet_miss"): log_skill_effect({"name":name}, target, applied)
				if applied:
					shared["landed"] = true
					event_counts["approx_spell:"+owner] = int(event_counts.get("approx_spell:"+owner,0)) + 1
					source_status_landed(owner, child, target)
					# The skill's own original SpellClass sprite shows on the
					# debuffed target with or without a TWILIGHT reference style
					# (쉐도우 블라인드, 임페리얼 오더 ... showed nothing: user
					# report 2026-12-07). Without either nothing is drawn.
					if not shared.has(_shown_key(child, target)): _approx_target_effect(record, "success", target)
				return
			if world.rng.randf() >= Status.row_chance(child, float(child.get("hit_chance",1)), target, world): return
			if not status.set_source_debuff(target, key, world.rng.randf_range(float(span[0]), float(span[1])), child.get("modifiers",{}), debuff): return
			shared["landed"] = true
			event_counts["approx_spell:"+owner] = int(event_counts.get("approx_spell:"+owner,0)) + 1
			source_status_landed(owner, child, target)
			if not shared.has(_shown_key(child, target)): _approx_target_effect(record, "success", target)
		"heal_pct":
			var amount: int = int(float(world._effective_max_hp()) * float(child.get("percent",0)) / 100.0)
			if amount > 0: world.hp = mini(world._effective_max_hp(), world.hp + amount)
			if bool(child.get("cleanse",false)): _cleanse_child(child)
			event_counts["approx_spell:"+owner] = int(event_counts.get("approx_spell:"+owner,0)) + 1
			if child.has("effect_spell"): _approx_self_effect(record, child)
			elif record.has("reference_visual523"): _emit_verified_source_effect(record, "impact", world.player.global_position)
		"cleanse":
			_cleanse_child(child)
			event_counts["approx_spell:"+owner] = int(event_counts.get("approx_spell:"+owner,0)) + 1
			_approx_self_effect(record, child)
		"dispel":
			# Its own success chance (캔슬레이션 61 %, 에이션트 70 %).
			if not is_instance_valid(target) or world.rng.randf() >= Status.row_chance(child, float(child.get("hit_chance",1)), target, world): return
			world.patch523_npc_spells.extensions.dispel_reference_target(target, child.get("groups",[]), int(child.get("immunity_buff",0)), float(child.get("immunity_seconds",0)))
			event_counts["approx_spell:"+owner] = int(event_counts.get("approx_spell:"+owner,0)) + 1
			_approx_target_effect(record, "success", target)
		"pull":
			# The existing pull rule: a boss does not move, a field boss included.
			if not is_instance_valid(target) or target.dead or target.shows_boss_marker(): return
			PUBLIC_COMBAT._pull(world, target, 1024.0, 32.0 * int(child.get("stop_cells",1)))
			event_counts["approx_spell:"+owner] = int(event_counts.get("approx_spell:"+owner,0)) + 1
		"lost_hp":
			if not is_instance_valid(target) or target.dead: return
			attack_forms.lost_hp(owner, child, target)
			_approx_target_effect(record, "impact", target)
		"dash":
			_approx_dash(target, child)
			event_counts["approx_spell:"+owner] = int(event_counts.get("approx_spell:"+owner,0)) + 1
			# The dash spell's original sprite lands on the monster it reached
			# (차지, 세인트 체이서, 다크 디멘션, 플래시 showed nothing).
			_approx_target_effect(record, "impact", target)
		"self_buff":
			var worn: String = _proc_buff_name(name, child)
			if worn.is_empty(): return
			var stats: Dictionary = child_buff_stats(child)
			var group: Array = child.get("buff_flags",{}).get("source_buff_group",[])
			if not group.is_empty():
				# It stands in for the learned passive of its group (타이탄: 매직
				# 61451 / 골든 플레이트 71722, both magic resistance 20): only
				# what it adds to that passive is counted.
				if catalog.passive_group_priority(int(group[0])) > int(group[1]): return
				var passive: Dictionary = catalog.passive_group_stats(int(group[0]))
				for key: String in passive:
					if key == "speed" or key == "moveSpeedPct": continue
					stats[key] = float(stats.get(key,0.0)) - float(passive[key])
					if is_zero_approx(stats[key]): stats.erase(key)
			var granted: Dictionary = {"id":owner,"name":worn,"duration":float(child.get("duration",0)),"stats":stats,"buff_flags":child.get("buff_flags",{}),"mode":"approx_proc"}
			if child.has("invoke_buff"): granted["invoke_buff"] = int(child.invoke_buff)
			apply_buff(granted)
			event_counts["approx_spell:"+owner] = int(event_counts.get("approx_spell:"+owner,0)) + 1
			_approx_self_effect(record, child)

## A self buff child's stats at this level and weapon.
func child_buff_stats(child: Dictionary) -> Dictionary:
	if not child.has("rows"): return child.get("stats",{}).duplicate(true)
	return Catalog.SOURCE523.self_buff_stats(child, int(world.level), catalog.source_weapon_type_id())

## Every buff of a bundle has its own entry (어쌔신 66231 + 104041, 골든
## 플레이트 four, 세인트 그레이스 58161 + 93833): the one it renews, the one of its
## non-overlap BuffGroup that it replaces, or a free one. "" while its group
## holds a higher priority; apply_buff compares it with other skills' buffs.
func _proc_buff_name(name: String, child: Dictionary) -> String:
	var flags: Dictionary = child.get("buff_flags", {})
	var group: Array = flags.get("source_buff_group", [])
	for shown: String in world.active_skill_buffs:
		if not shown.begins_with(name + " (발동"): continue
		var held: Dictionary = world.active_skill_buffs[shown]
		if int(held.get("source_buff_class_id",0)) == int(flags.get("source_buff_class_id",0)): return shown
		var held_group: Array = held.get("source_buff_group", [])
		if group.is_empty() or held_group.is_empty() or int(held_group[0]) != int(group[0]): continue
		return "" if int(held_group[1]) > int(group[1]) else shown
	var free: String = name + " (발동)"
	var index: int = 2
	while world.active_skill_buffs.has(free):
		free = "%s (발동 %d)" % [name, index]
		index += 1
	return free

## A cleanse takes the statuses its SpellBuffGroup rows name, and the monster
## spells' own buffs of those groups (their IsImmuneToCancellation ones stay).
func _cleanse_child(child: Dictionary) -> void:
	status.cleanse(world.player, child.get("statuses",["stun","hold","fear","silence","poison","bleed","dark","ice"]))
	world.patch523_npc_spells.extensions.cancel_player_groups(child.get("groups",[]))

static func approx_invoke_matches(invoke: Dictionary, attack: Dictionary) -> bool:
	if attack.is_empty(): return false
	if bool(invoke.get("by_spell",false)) != bool(attack.get("by_spell",false)): return false
	return invoke.get("attack_kinds",[]).has(str(attack.get("attack_type","")))

## `missed_kind`: the kind of an attack that missed by itself ("" after a counter).
func on_evaded(attacker: TwilightMonster, missed_kind: String = "") -> void:
	catalog._refresh_resolved_cache()
	original_procs.on_attacked()
	invokes.on_evaded(attacker, missed_kind)
	# TWILIGHT 근사: Evade_IncreaseHPByStrOrInt of learned passives (one heal per
	# evade, own reuse delay from the original Param3 seconds).
	for invoke: Dictionary in invokes.peek("evade_heal"):
		var key: String = "approx_evade:" + str(invoke.get("skill_id",""))
		if float(world.skill_cooldowns.get(key, 0)) > 0 or world.rng.randf() >= clampf(float(invoke.get("chance",0)), 0, 1): continue
		var amount: int = int(float(invoke.get("base",0)) + maxf(float(world._effective_attribute("STR")), float(world._effective_attribute("INT"))) * float(invoke.get("percent",0)) / 100.0)
		if amount > 0: world.hp = mini(world._effective_max_hp(), world.hp + amount)
		invokes.show(int(invoke.option_id), attacker, world.player)
		world.skill_cooldowns[key] = float(invoke.get("cooldown",0))
		break
	for name: String in world.active_skill_buffs:
		var base := catalog.record_for(name)
		if base.is_empty(): continue
		# Almost none has one, so that is asked before the full enabled() check.
		var skill := catalog._resolved_reference(base) # copied below when it fires
		var config: Dictionary = skill.get("evade_proc", {})
		if config.is_empty() or not catalog.enabled(base): continue
		if invokes.buff_has(str(base.id), "evade_spell"): continue # its original Evade_Spell ran above
		if world.rng.randf() < float(config.get("chance", 0)):
			var proc := skill.duplicate(true)
			proc["power"] = int(config.get("power", 25))
			proc_depth += 1
			deal_damage(proc, attacker)
			proc_depth -= 1

## The proc records trigger() rolls and the passive counters among them, in
## catalog order. Which they are depends on the catalog's records only: the
## catalog hands out another array whenever its list is made again. Always new
## arrays here too, so a loop already running keeps its own.
var _proc_source: Array = []
var _trigger_records: Array[Dictionary] = []
var _counter_records: Array[Dictionary] = []
func _index_proc_records() -> void:
	var records: Array[Dictionary] = catalog.combat_proc_records()
	if is_same(records, _proc_source): return
	var rolled: Array[Dictionary] = []
	var counters: Array[Dictionary] = []
	for base: Dictionary in records:
		# A switched passive (세라핌) runs in approx_attack_spells.
		if not ORIGINAL_PROCS.replaces(str(base.id)) and not base.has("switch523"): rolled.append(base)
		if bool(base.get("reference_passive_counter", false)): counters.append(base)
	_proc_source = records
	_trigger_records = rolled
	_counter_records = counters

func counter(attacker: TwilightMonster, kind: String, amount: int) -> bool:
	if counter_depth > 0 or proc_depth > 0 or not is_instance_valid(attacker) or attacker.dead: return false
	if invokes.evades_next(): return true
	var best: Dictionary = {}
	var best_chance: float = 0.0
	var worn: bool = false
	# Original Defence_CounterBarrier / IllusionCounterEvasion rows first; a
	# skill that has them no longer uses its own local chance.
	var original: Dictionary = invokes.best_counter(attacker, kind)
	for name: String in world.active_skill_buffs:
		var base := catalog.record_for(name)
		# 카운터 매직 already had its turn, before the hit (world._try_counter_magic523).
		if base.is_empty() or base.mode != "counter" or str(base.id) == invokes.COUNTER_MAGIC: continue
		if invokes.buff_has(str(base.id), "counter") or invokes.buff_has(str(base.id), "illusion"): continue
		if not catalog.enabled(base): continue
		# Only read here: the deep copy of resolve() waits until one answers.
		var skill := catalog._resolved_reference(base)
		if not skill.get("counter_kinds", ["melee"]).has(kind): continue
		if counter_chance(skill, kind) > best_chance:
			best = skill
			best_chance = counter_chance(skill, kind)
			worn = true
	_index_proc_records()
	var candidates: Array[Dictionary] = _counter_records
	for base: Dictionary in candidates:
		if not base.get("counter_kinds", []).has(kind) or not catalog.enabled(base): continue
		if float(world.hp) > world._effective_max_hp() * float(base.get("reference_health_below", 1)): continue
		var skill := catalog._resolved_reference(base)
		if counter_chance(skill, kind) > best_chance:
			best = skill
			best_chance = counter_chance(skill, kind)
			worn = false
	var chance: float = best_chance
	if chance > 0 and world.job_class == "광전사": chance += stat("referenceCounterBonus") / 100.0
	if not original.is_empty() and float(original.chance) >= chance:
		return roll_counter(world.rng, float(original.chance)) and invokes.answer(original, attacker)
	if best.is_empty() or not roll_counter(world.rng, chance): return false
	if worn: best = best.duplicate(true)
	counter_depth += 1
	_emit_fx(presentation_id(best), "release", world.player.combat_projectile_origin(), Vector2.INF,
		{"direction":world.player.global_position.direction_to(attacker.global_position)})
	var id := str(best.id)
	var critical: Dictionary = invokes.critical_evasion(id, attacker, kind)
	if id == local_runtime.EVENT_PICTURES.PARRY and not _triggered_fx_hidden(): local_runtime.EVENT_PICTURES.parried(world, attacker, kind, not critical.is_empty())
	var count := int(counter_counts.get(id, 0)) + 1
	if count >= int(best.get("counter_evades", 1)):
		counter_counts[id] = 0
		var damage := 0
		# 카운터 리벤지: the original answer is its Evade_Spell (on_evaded).
		if not bool(best.get("reference_counter_no_damage", false)) and not invokes.buff_has(id, "evade_spell"):
			damage = maxi(1, int(world._effective_attack() * float(best.counter_multiplier)))
			attacker.take_damage(damage, false, "skill_counter")
		if PUBLIC_COMBAT.uses_local_effect(best):
			public_combat.contact(self, best, attacker, damage)
			if bool(best.get("reference_counter_once", false)): dispel_active_buff(str(best.name))
		if not critical.is_empty() and not attacker.dead: invokes.cast(critical, attacker)
		if best.has("counter_option"): invokes.show(int(best.counter_option), attacker, world.player)
		if world.rng.randf() < float(best.get("counter_heal_chance", .2)): heal(best, int(best.get("counter_heal", 0)))
		_emit_fx(id, "impact", attacker.combat_hit_position(), world.player.global_position)
		_emit_verified_source_effect(best, "impact", attacker.combat_hit_position())
	else: counter_counts[id] = count
	counter_depth -= 1
	return true

## One chance, or the original rows' chance per worn weapon and attack kind.
func counter_chance(skill: Dictionary, kind: String) -> float:
	if not skill.has("counter_chances"): return float(skill.counter_chance)
	var weapon: int = catalog.source_weapon_type_id()
	for row: Dictionary in skill.counter_chances:
		if row.weapons.has(float(weapon)): return float(row.get(kind, 0))
	return 0.0

static func roll_counter(random: RandomNumberGenerator, chance: float) -> bool:
	return random.randf() < clampf(chance, 0, 1)

## 리무브 커스 is registered in the heal pass but restores no HP. Skills
## with a shield, buff, mana or real healing still have their own purpose.
static func _cleanse_only(skill: Dictionary) -> bool:
	return not skill.get("statuses", []).is_empty() and int(skill.get("heal", 0)) == 0 \
		and float(skill.get("heal_percent", 0.0)) == 0.0 and not skill.has("heal_dice") \
		and skill.get("stats", {}).is_empty() and int(skill.get("mana", 0)) == 0 \
		and not skill.has("reference_heal_sp") and not skill.has("lfe_scale") \
		and not skill.get("overflow_shield", false) and not skill.get("stealth_after", false)

## AUTO: a skill that only leaves original debuffs waits while the target has
## them all, is immune to them or the levels leave them no chance (Min 0). What
## waits for the landing of a debuff that cannot land is no reason to cast.
func _debuff_held(skill: Dictionary, target: TwilightMonster) -> bool:
	if bool(skill.get("reference_debuff_only", false)) and skill.has("source_debuff"): return status.has_source_debuff(target, int(skill.source_debuff.buff_id))
	var child: Dictionary = skill.get("approx_child", {})
	if child.is_empty() or skill.has("source_kill_debuff"): return false
	var missed: Array = []
	while not child.is_empty():
		if child.has("landing") and not _can_land(child, target): missed.append(child.landing)
		elif not missed.is_empty() and _follows_miss(child, missed): pass
		elif str(child.get("effect","")) != "debuff" or _child_allowed(child) and not status.has_source_debuff(target, int(child.get("buff_id",0))) \
			and not (child.has("resistance") and not status.can_affect(child, target)) and _has_chance(child, target): return false
		child = child.get("next", {})
	return true

func _can_land(child: Dictionary, target: TwilightMonster) -> bool:
	if (child.has("status") or child.has("resistance")) and not status.can_affect(child, target): return false
	return status.source_debuff_allowed(target, child.source_debuff) and _has_chance(child, target)

## Whether the roll of approx_cast_child can succeed: only a level step brings a
## chance down to 0; a control's own hit bonuses may lift it again.
func _has_chance(child: Dictionary, target: TwilightMonster) -> bool:
	var base: float = float(child.get("hit_chance", 1))
	if not child.has("status_level_step") or Status.row_chance(child, base, target, world) > 0.0: return true
	return (child.has("status") or child.has("resistance")) and status.chance(child.merged({"status_chance":clampf(base, 0.0, 1.0)}, true), target, world) > 0.0

## A control the target already has; a sleep has its own timer.
static func _control_held(kind: String, target: TwilightMonster) -> bool:
	if not is_instance_valid(target): return false
	if kind == "stun": return target.stun_remaining > 0.0 or target.sleep_remaining > 0.0
	return kind in ["hold","fear","silence","poison","bleed","slow"] and float(target.get(kind + "_remaining")) > 0.0

## The reach of a skill at its target in map cells, counted like the weapon's; 0
## for one without a target. A record holds CastRange (and what a bow or a form
## adds) as 32 px a cell, but a map cell is about 48 px sideways and 28 px along
## the axes. IsAttackRange (제노사이드 62624) is the worn weapon's own reach.
const CASTER_SHAPES: Array[String] = ["self_circle", "line", "cone"]
func range_cells(skill: Dictionary) -> int:
	if skill.has("range_cells"): return int(skill.range_cells)
	if str(skill.get("mode", "")) not in AREA_CAST_MODES or str(skill.get("shape", "")) in CASTER_SHAPES: return 0
	if str(skill.get("progression523", {}).get("kind", "")) != "rapid" and not skill.has("stage_spell523") and catalog.source523 != null \
		and catalog.source523.profiles.get(str(skill.get("id", "")), {}).get("row", {}).get("IsAttackRange", false) == true: return world._current_attack_range_cells()
	return roundi(float(skill.get("range", 0)) / 32.0)

## How far AUTO casts this at its target now: the open stage, else the skill as
## it is learned and armed (플레임 소드 with a bow 10 cells, its record 6): any
## distance within its map cells, none beyond. Cached rows only.
func auto_range(record: Dictionary) -> float:
	if not catalog.by_id.has(str(record.get("id", ""))): return 0.0
	var stage: Dictionary = stage_skill(record, true)
	var skill: Dictionary = stage if not stage.is_empty() else catalog._resolved_reference(record)
	var cells: int = range_cells(skill)
	if cells > 0 and is_instance_valid(world.selected_monster): return INF if world._weapon_cell_distance(world.selected_monster) <= cells else 0.0
	return float(skill.get("range", 0.0)) + runaway.farther(skill)

## Whether a buff's slot holds an open strike AUTO may use (카운터 리벤지(다크로드)
## 88902, IsAuto true).
func strikes_now(record: Dictionary) -> bool:
	if stages.is_empty(): return false
	var stage: Dictionary = stage_skill(record, true)
	return not stage.is_empty() and str(stage.mode) == "attack" and str(catalog.by_id[str(record.id)].mode) == "counter"

var _paced_ask_ms: int = 0
func auto_wants(skill: Dictionary, target: TwilightMonster = null) -> bool:
	# Asked each frame of a fight: the cheap answers first. A refusal (no stone)
	# has read the bag, so it holds for as long as the area sweep waits.
	var paced: bool = skill.has("attack_paced")
	if paced and (float(world.skill_cooldowns.get(str(skill.name), 0)) > 0.0 or not world.pending_attack.is_empty() or world.skill_global_cooldown > 0.0 or Time.get_ticks_msec() < _paced_ask_ms): return false
	if is_instance_valid(target) and str(skill.get("mode", "")) in AREA_CAST_MODES and target == world.selected_monster and auto_range(skill) <= 0.0: return false
	if not ready(skill, false, true, true):
		if paced: _paced_ask_ms = Time.get_ticks_msec() + 500
		return false
	var stage: Dictionary = stage_skill(skill, true)
	skill = stage if not stage.is_empty() else catalog._resolved_reference(skill)
	# The strike an evasion opened on a buff's slot needs an enemy; the buff pass has none.
	if strikes_now(skill) and target == null: return false
	# A buff that stops the automatic system is only pressed by hand.
	if TwilightSkillRules.hand_only(skill) or bool(skill.get("buff_flags", {}).get("no_auto", false)) or not camouflage.rule(skill).is_empty(): return false
	if skill.has(WEAK_ELEMENTAL.KEY): return false # it only tells the player something
	if skill.has("gunner523"): return gunner.auto_wants(skill, target)
	# AUTO never flips a switch: it stays as the player left it.
	if progression.is_toggle(skill) or str(skill.get("mode",""))=="source_toggle" or (bool(skill.get("reference_approx523",false)) and skill.mode=="toggle_proc") or skill.has("switch523"):return false
	if is_area_cast(skill) and not _targeted_area(skill): return _has_area_target(skill)
	if str(skill.get("mode", "")) in ["attack", "status", "turn_undead"] and is_instance_valid(target) and not Catalog.SOURCE523.target_allowed(skill, target): return false
	if bool(skill.get("local_design",false)) and str(skill.get("local_kind",""))!="generic": return local_runtime.auto_wants(skill)
	if is_instance_valid(target) and _debuff_held(skill, target): return false
	match str(skill.mode):
		"turn_undead": return turn_undead_chance(skill, target) > 0
		"heal":
			if Status.needs_cleanse(world.player, skill.get("statuses", [])): return true
			return not _cleanse_only(skill) and float(world.hp) / float(world._effective_max_hp()) <= float(skill.get("auto_hp_threshold", .65))
		"convert": return float(world.mp) / float(world._effective_max_mp()) <= .35 and (int(skill.get("hp", 0)) <= 0 or float(world.hp) / float(world._effective_max_hp()) > .55)
		"cleanse": return world.player.is_poisoned()
		"detect": return not estimated_nodes.hidden_targets(skill).is_empty()
		"attack":
			# A control the target already has is not cast again by AUTO.
			var control: String = str(skill.get("approx_child",{}).get("status","")) if skill.has("approx_transform") else ""
			if _control_held(control, target): return false
		"buff", "counter":
			# A bundle that heals (할루시네이션, 이머전시 케어) waits for a wound.
			if _chain_heals(skill.get("approx_self_child",{})) and float(world.hp) / float(world._effective_max_hp()) > float(skill.get("auto_hp_threshold", .65)): return false
			# 포텐셜 is only for the weapons whose magic it changes.
			if skill.has("weapon_spells523") and not WEAPON_SPELLS.useful(world): return false
			if skill.get("approx_pc_area_after_buff", {}).has("parts") and not AREA_BUNDLE.auto_ready(self, skill): return false
			return not world.active_skill_buffs.has(str(skill.name)) and not _item_holds_group(skill)
		"summon": return not summons.called() and not world.active_skill_buffs.has(str(skill.name))
		"status":
			# "auto_status_only" (엘리멘탈 스턴) and "effect_spell523" (브레스 스턴): the
			# damage alone is no reason for AUTO to spend the cast's coins.
			if _has_status_damage(skill) and not bool(skill.get("auto_status_only", false)) and not skill.has("effect_spell523"): return is_instance_valid(target) and not target.dead
			if not status.can_affect(skill, target): return false
			# A row without a Min (썬더 그랩 122872) falls to 0 % on a target of a
			# much higher level: only a cast by hand spends its materials there.
			if skill.has("status_level_step") and status.chance(skill, target, world) <= 0.0: return false
			if _control_held(str(skill.get("status", "")), target): return false
	return true

## An item's buff already holds the BuffGroup of `skill` with its priority or a
## higher one: AUTO does not cast over it.
func _item_holds_group(skill: Dictionary) -> bool:
	var group: Array = _group_flags(skill).get("source_buff_group", [])
	return not group.is_empty() and _item_group_priority(int(group[0])) >= int(group[1])

func _item_group_priority(group: int) -> int:
	return world.item_group_priority(group) if world.has_method("item_group_priority") and not world.active_item_buffs.is_empty() else -1

static func _chain_heals(child: Dictionary) -> bool:
	var cursor: Dictionary = child
	while not cursor.is_empty():
		if str(cursor.get("effect","")) == "heal_pct": return true
		cursor = cursor.get("next", {})
	return false

## Original percent damage reductions of approximated passives that apply to
## this hit: the general DamageReductionPercent, the typed Melee/Range/Magic
## one of this attack kind only, and PVEDamageReductionPercent only against a
## monster. The combined 80% cap is the existing value; the original
## MaxBonusByCharacterClass caps replace it in the class-formula work (combat
## audit group C).
const RECEIVED_TYPED_REDUCTION: Dictionary = {"melee":"receivedMeleeReductionPct","ranged":"receivedRangedReductionPct","magic":"receivedMagicReductionPct"}
func received_reduction_percent(kind: String, from_player: bool) -> float:
	var percent: float = catalog.stat("receivedReductionPct")
	for entry: Dictionary in stacks.values(): percent += float(entry.get("stats", {}).get("receivedReductionPct", 0)) * float(entry.get("count", 0))
	if RECEIVED_TYPED_REDUCTION.has(kind): percent += catalog.stat(str(RECEIVED_TYPED_REDUCTION[kind])) + original_procs.stat(str(RECEIVED_TYPED_REDUCTION[kind]))
	if not from_player: percent += catalog.stat("receivedPveReductionPct")
	percent += gunner.guard_percent(kind)
	# An active buff's own rows (이뮨 투 함(에이션트) 73191 keeps the base's 50 %).
	for buff: Dictionary in world.active_skill_buffs.values():
		var stats: Dictionary = buff.get("skill_stats", {})
		percent += float(stats.get("receivedReductionPct", 0)) + float(stats.get(RECEIVED_TYPED_REDUCTION.get(kind, ""), 0))
		if not from_player: percent += float(stats.get("receivedPveReductionPct", 0))
	return clampf(percent, 0.0, 80.0)

func incoming_damage(attacker: TwilightMonster, kind: String, amount: int) -> int:
	combat_elapsed = 0
	summons.notify_threat(attacker)
	last_evaded = false
	amount = local_runtime.incoming(attacker,kind,amount)
	if stat("invulnerable") > 0: return 0
	if counter(attacker, kind, amount):
		last_evaded = true
		on_evaded(attacker)
		return 0
	# VoidFieldEvasion (보이드 필드(어벤져) 90914): the hit misses at this chance.
	if kind in ["melee","ranged"] and world.job_class == "암흑기사" and world.rng.randf() * 100.0 < hit_stat("voidEvasion_" + kind):
		last_evaded = true
		on_evaded(attacker, kind)
		return 0
	var multiplier := 1.0
	for buff: Dictionary in world.active_skill_buffs.values(): multiplier *= float(buff.get("skill_stats", {}).get("receivedMultiplier", 1))
	# An AI user (player combatant) attacks through this same entry point.
	# PvE-only values never reduce its hit; its PvP values are read by
	# world._pvp_stat (pvp_damage_reduction / pvp_damage_reduction_pct).
	var from_player: bool = attacker != null and bool(attacker.get_meta("is_player_combatant", false))
	multiplier *= 1.0 - received_reduction_percent(kind, from_player) / 100.0
	var reduction := stat("damageReduction") + stat("receivedReduction")
	if not from_player: reduction += stat("pveDamageReduction")
	# The relic / skill card PvP damage reduction increment (브레이브 아머,
	# 썬더 프로텍션) is PvP-only (original meaning, 2026-12-10): world._pvp_stat
	# reads it against AI users, never against monsters.
	if kind != "magic": reduction += stat("physicalReduction")
	if kind == "ranged": reduction += stat("rangedReduction")
	var result := maxi(0, int(amount * multiplier) - int(reduction))
	if kind != "magic": result = int(result * (1 - clampf(stat("physicalResistance") / 100.0,0,.8)))
	result = local_runtime.riposte.incoming(attacker, kind, result)
	estimated_nodes.incoming(result, attacker)
	# Convert before the triggering hit is applied, including lethal damage.
	summons.intercept(result)
	for id: String in shields.keys():
		var absorb := mini(result, int(shields[id].amount))
		result -= absorb
		shields[id].amount -= absorb
		if int(shields[id].amount) <= 0:
			shields.erase(id)
			remove_guardian_shield_buff(id)
	result = public_combat.linked_damage(self, result)
	result = invokes.contract_damage(attacker, result)
	if result >= world.hp and result > 0:
		var left: int = invokes.survives()
		if left > 0: result = maxi(0, world.hp - left)
	if result >= world.hp and result > 0:
		for base: Dictionary in catalog.combat_proc_records():
			if not base.get("reference_survival", false) or not catalog.enabled(base) or float(world.skill_cooldowns.get(str(base.id), 0)) > 0: continue
			var resolved: Dictionary = catalog._resolved_reference(base)
			world.skill_cooldowns[str(base.id)] = float(resolved.get("proc_cooldown", 120))
			triggered_fx += 1
			PUBLIC_COMBAT.temporary_buff(self, resolved)
			triggered_fx -= 1
			result = maxi(0, world.hp - 1)
			break
	# Losing HP ends shadow hiding; ordinary invisibility only ends on attack.
	if result > 0:
		end_buffs("break_on_damage")
		world._refresh_skill_stealth_visual()
	invokes.last_received = result
	invokes.last_kind = kind
	return result

func remove_guardian_shield_buff(id: String) -> void:
	var record := catalog.record_for(id)
	var resolved := catalog.resolve(record) if not record.is_empty() else {}
	if int(resolved.get("reference_shield", 0)) > 0:
		world.active_skill_buffs.erase(str(record.name))
		vfx.remove_persistent(id)
		return
	if resolved.has("recovery523") and bool(resolved.get("overflow_shield",false)):
		world.active_skill_buffs.erase(str(record.name))
		vfx.remove_persistent(id)
		return
	if estimated_nodes.kind(record) == "protection":
		world.active_skill_buffs.erase(str(record.name))
		vfx.remove_persistent(id)
		return
	if record.is_empty() or str(record.mode) != "summon": return
	var name := str(record.name)
	if str(world.active_skill_buffs.get(name,{}).get("summon_stage","")) != "shield": return
	world.active_skill_buffs.erase(name)
	vfx.remove_persistent(id)

func export_state() -> Dictionary:
	return {"local_design":local_runtime.export_state(),"toggles":toggles.duplicate(true),"shields":shields.duplicate(true),"summon":summons.export_state(),"source523_toggles":progression.export_state(),"stackable523":stackable.export_state()}

func import_state(data: Dictionary) -> void:
	clear()
	summons.clear()
	camouflage.drop()
	original_procs.forget_weapon()
	toggles = data.get("toggles", {}).duplicate(true)
	progression.restore(data.get("source523_toggles",{}))
	var saved_shields: Variant = data.get("shields", {})
	if saved_shields is Dictionary:
		for id: String in saved_shields:
			var record: Dictionary = catalog.record_for(id)
			# A persisted shield must still belong to a learned, currently usable
			# ability. Never let a non-shield skill ID absorb damage after a load.
			if record.is_empty() or not catalog.enabled(record): continue
			var skill: Dictionary = catalog.resolve(record)
			var mode := str(record.get("mode", ""))
			if mode != "summon" and int(skill.get("reference_shield", 0)) <= 0 and (mode != "heal" or not bool(skill.get("overflow_shield", false))): continue
			var value: Variant = saved_shields[id]
			if typeof(value) != TYPE_DICTIONARY: continue
			var cap: int = int(skill.get("reference_shield", world._effective_max_hp()))
			var amount := clampi(int(value.get("amount", 0)), 0, cap)
			var remaining := clampf(float(value.get("remaining", 0)), 0, 60)
			if amount <= 0 or remaining <= 0: continue
			shields[id] = {"amount":amount, "remaining":remaining}
			gunner.restore_guard(id, value)
			if mode == "buff" and skill.has("reference_shield"):
				skill.duration = remaining
				apply_buff(skill)
			if mode == "summon":
				skill.duration = remaining
				apply_buff(skill)
				world.active_skill_buffs[str(record.name)]["summon_stage"] = "shield"
	gunner.restore_dash()
	summons.restore_state(data.get("summon",{}))
	for name: String in world.active_skill_buffs.keys():
		var buff: Dictionary = world.active_skill_buffs[name]
		if buff.has(camouflage.MARK): world.active_skill_buffs.erase(name); continue # the look is not saved
		if _invoked_buff(name): continue
		var base := catalog.record_for(str(buff.get("skill_id", name)))
		# The timed buff an older version kept for a switch (슈팅 스타, 헤라클레스 ...).
		if TOGGLE_MODES.has(str(base.get("mode", ""))) and (bool(base.get("local_design", false)) or (base.get("stats", {}).is_empty() and not base.has("reference_self_buff"))):
			world.active_skill_buffs.erase(name)
			continue
		if base.is_empty(): continue
		if not catalog.enabled(base):
			# Learned but not for the weapon held now: with its BuffClass on it,
			# refresh_relic_buffs() gives the numbers back for the right weapon.
			if catalog.owned(base) and not buff.has("source_buff_class_id"): buff.merge(catalog.resolve(base).get("buff_flags", {}).duplicate(true), true)
			continue
		if str(base.mode) != "summon": buff.erase("summon_stage") # 고스트 마리오네트 called a creature once
		else:
			var stage := str(buff.get("summon_stage",""))
			if (stage == "creature" and not summons.active(str(base.id))) or (stage == "shield" and not shields.has(str(base.id))):
				world.active_skill_buffs.erase(name)
				continue
		var skill := catalog.resolve(base)
		if skill.has("progression523") and (str(skill.activation)=="passive" or skill.has("attack_change523")):
			world.active_skill_buffs.erase(name)
			continue
		var second: bool = skill.has("source_self_buff523") and int(buff.get("source_buff_class_id", skill.source_self_buff523.buff_id)) != int(skill.source_self_buff523.buff_id)
		if not second:
			buff["skill_stats"] = skill.get("stats", {}).duplicate(true)
			buff["speed"] = float(buff.skill_stats.get("speed", 1)) # 고스트 셰이프 of an older save
		if not buff.has("source_buff_class_id"): buff.merge(_group_flags(skill).duplicate(true), true)
		for key: String in ["stood_at", "still_stats"]: buff.erase(key)
		if skill.has("reference_pulse"):
			buff["reference_pulse"] = skill.reference_pulse
			buff["pulse_clock"] = float(skill.reference_pulse.interval)
		# A pulse the skill no longer has (포텐셜 of an older save).
		elif not second: buff.erase("reference_pulse")
		if not second and not buff.has("invoke_buff"):
			buff["drain_mp_percent"] = float(skill.get("drain_mp_percent", 0))
			for key: String in ["drain_mp_min", "upkeep_items"]: buff.erase(key)
			_apply_upkeep(buff, str(skill.id), name)
		if skill.has("reference_hit_status"): buff["reference_hit_status"] = skill.reference_hit_status
		if skill.has("reference_kill_stacks"): buff["reference_kill_stacks"] = skill.reference_kill_stacks
		if skill.get("reference_stationary", false):
			buff["reference_stationary"] = true
			buff["reference_origin"] = world.player.global_position
		vfx.maintain(str(skill.id), world.player, float(buff.get("remaining", 0)))
	local_runtime.restore(data.get("local_design",{}))
	hit_stats_dirty = true
	stackable.import_state(data.get("stackable523",{}))

func _source_only_skill_presentation() -> bool:
	return is_instance_valid(world) and is_instance_valid(world.player) and world.player.original_source_preview.current523_source_only_presentation()

func emit_reference_learning(skill: Dictionary) -> void:
	if skill.has("reference_visual523"):
		_emit_verified_source_effect(skill, "learn", world.player.global_position)

## 설정 > 발동형 스킬 이펙트 출력 범위 "출력 끔": pictures of what triggers by itself.
## Only the drawing is skipped; the roll, damage and cooldown go on.
func _triggered_fx_hidden(triggered: bool = false) -> bool:
	return (triggered or triggered_fx > 0 or proc_depth > 0 or counter_depth > 0) and not OPTION_PREFS.invoke_effects()

func _emit_fx(id: String, stage: String, point: Vector2, from: Vector2 = Vector2.INF, options: Dictionary = {}) -> void:
	if not _triggered_fx_hidden(): vfx.emit_skill(id, stage, point, from, options)

func _emit_verified_source_effect(skill: Dictionary, stage: String, point: Vector2, direct_damage_landed: bool = false) -> void:
	if _triggered_fx_hidden(): return
	var started: int = FRAME_HITCH.now() if str(skill.get("shape", "single")) != "single" else 0
	if _is_verified_source_skill(skill) and world.player.original_source_preview.notify_source_spell_event(int(skill.source_m_spell_id), stage, point, world.player.motion.facing8, world.player.original_source_manifest):
		if started != 0: FRAME_HITCH.detail("skill.area_original_effect", started)
		return
	var row: Dictionary = _current_source_effect_row(skill)
	var shown: bool = false
	if not row.is_empty():
		if stage == "effect": shown = _emit_hit_effect(skill,row,point)
		else:
			if stage == "impact" or success_lands_explosion(row, stage): shown = _emit_explosion(skill,row,point)
			else: shown = world.player.original_source_preview.notify_current_source_spell_event(row,stage,point,world.player.motion.facing8)
			if not skill.get("_triple_arrow_shown", false) and hit_effect_stage(skill,row,stage) and _emit_hit_effect(skill,row,point): shown = true
			# Ordinary direct damage already resolved. Its explicit success
			# sprite has no status callback to request it.
			if direct_damage_landed and int(row.get("SuccessEffectSpriteID",0))>0:
				if world.player.original_source_preview.notify_current_source_spell_event(row,"success",point,world.player.motion.facing8):shown=true
		# Prepare later effects on worker threads as soon as the cast starts.
		if stage == "cast":
			var stages: Array=["impact","success","fail"]
			if skill.get("id")==HEART_SEEKER or self_area_effect_pair(skill,row): stages.append("effect")
			world.player.original_source_preview.prefetch_current_source_spell_effects(row,stages)
	# The original first: a skill whose SpellClass row selects an original
	# effect never adds a TWILIGHT effect on its other stages (cast/success
	# without a sprite showed a drawn ring beside the original sprite).
	if not shown and not skill.has("ammo523") and not _row_has_original_effect(row):
		var style: Dictionary = skill.get("reference_visual523", {})
		if style.is_empty() and skill.has("id"):
			style = catalog.record_for(str(skill.id)).get("reference_visual523", {})
		if not style.is_empty(): vfx.emit_reference_effect(str(skill.id), style, stage, point)
	if started != 0: FRAME_HITCH.detail("skill.area_original_effect", started)

## Rows (by SpellClass ID) that select at least one original effect stage.
var _rows_with_original_effect: Dictionary = {}
func _row_has_original_effect(row: Dictionary) -> bool:
	if row.is_empty(): return false
	var key: int = int(row.get("ID", -1))
	if _rows_with_original_effect.has(key): return true
	var preview: Variant = world.player.original_source_preview if is_instance_valid(world) and is_instance_valid(world.player) else null
	if preview == null: return false
	for stage: String in CURRENT523_EFFECT.STAGES:
		if int(row.get(CURRENT523_EFFECT.STAGES[stage], 0)) <= 0: continue
		if bool(CURRENT523_EFFECT.select_spell_row(row, stage, "patch523", preview._reference_request_context).get("ok", false)):
			_rows_with_original_effect[key] = true
			return true
	return false

## The row whose original effect sprites a skill shows, or {}: its own
## admitted row, or, when that row has no effect sprite field at all, the first
## listed linked row of the same skill that selects an original effect
## (linked_effect_rows523.gd: 데몰리션, 트리플 애로우, 스태틱 필드 ...).
func _current_source_effect_row(skill: Dictionary) -> Dictionary:
	# The effect an owned passive puts in this skill's place (기가 드라이브).
	var replaced: Dictionary = skill.get("source523_effect_row", {})
	if skill.has("ammo523"): return replaced # 88762 (OFF) names no picture of its own
	if _row_has_original_effect(replaced): return replaced
	var row: Dictionary = _own_source_effect_row(skill)
	var id: String = str(skill.get("id", ""))
	if row.is_empty() or not LINKED_ROWS.has(id): return row
	var known: Dictionary = _linked_effect_rows.get(id, {})
	if int(known.get("own", -1)) == int(row.get("ID", -2)): return known.row
	for linked: Dictionary in LINKED_ROWS.rows_for(id, row):
		if _row_has_original_effect(linked):
			# Only a selected row is kept: before the effect bank is ready a
			# later request looks again.
			_linked_effect_rows[id] = {"own":int(row.ID), "row":linked}
			return linked
	return row

## Skill id -> {"own": own row ID, "row": the selected linked row}.
var _linked_effect_rows: Dictionary = {}

## The already admitted skill's pinned current-source row, or {}.
func _own_source_effect_row(skill: Dictionary) -> Dictionary:
	# Reuse the already admitted skill's pinned current-source profile. This
	# changes only its existing cast/impact presentation call, not skill identity,
	# admission, costs, proc timing, damage, progression or saved state.
	var id: String = str(skill.get("id", ""))
	var profile: Dictionary = catalog.source523.profiles.get(id, {})
	var row: Variant = profile.get("row")
	# A reviewed archived exact row (no learn row in 523, no public binding):
	# its own verified row selects the original effect sprites.
	if (not row is Dictionary or row.is_empty()) and ARCHIVED_ROWS.has(id): return ARCHIVED_ROWS.row_for(id)
	if not row is Dictionary or row.is_empty(): return {}
	if catalog.source523.active_sha256.is_empty():
		# The raw-definition owner admits profiles without assigning the compiled
		# pack fingerprint. Optional fields on older owners read as null.
		var owner: Object = catalog.source523
		var source_mode: Variant = owner.get("source_mode")
		if not source_mode is String or source_mode != "original_bound_profiles": return {}
		var source_identity: Variant = owner.get("source_identity")
		var fallback_status: Variant = owner.get("source_fallback_status")
		if not source_identity is Dictionary or not fallback_status is Dictionary: return {}
		var source_archive_sha: String = Catalog.SOURCE523.SOURCE_SHA
		if source_identity.get("kind") != "twilight.current523.original-definitions.v1" or source_identity.get("source_snapshot") != "patch523" or source_identity.get("source_sha256") != source_archive_sha or source_identity.get("source_bytes") != 25031173: return {}
		var applied: Variant = fallback_status.get("applied")
		var deferred: Variant = fallback_status.get("deferred")
		if fallback_status.get("state") != "loaded" or not applied is Array or not applied.has(id) or not deferred is Dictionary or deferred.has(id): return {}
		var bindings: Dictionary = catalog.source523.bindings
		var skills: Variant = bindings.get("skills")
		if not skills is Dictionary: return {}
		var binding: Variant = skills.get(id)
		if bindings.get("source_zip_sha256") != source_archive_sha or not binding is Dictionary or binding.get("spell_id") != row.get("ID"): return {}
	return row

## Original SpellMove skill: validation first, then the same cost/cooldown
## bookkeeping as other casts. Follow-up spells of the move run on arrival.
## A paid original move (플래시 돌진, pull, knockback) shows its spell's own
## original sprite on the monster once the move is over: it showed nothing.
var _spell_move_effect: Dictionary = {}

func _finish_spell_move_effect() -> void:
	if _spell_move_effect.is_empty() or spell_move.busy(): return
	var skill: Dictionary = _spell_move_effect.skill
	var target: Variant = (_spell_move_effect.target as WeakRef).get_ref()
	_spell_move_effect.clear()
	if str(spell_move.last_event.get("state", "arrived")) not in ["arrived", ""]: return
	if is_instance_valid(target) and not target.dead:
		_emit_verified_source_effect(skill, "impact", target.combat_hit_position())
		if elf_fire.arrived(skill, target): return
		original_procs.on_dash(skill, target)
		# The spells of its NextSpellClassID land on arrival (플래시 69391:
		# 69401 150+1d1 weapon hit, 69411 silence).
		var follow: Dictionary = skill.get("approx_child", {}).duplicate(true)
		follow.erase("dash")
		if str(follow.get("effect","dash")) == "dash": follow = follow.get("next", {})
		var shared: Dictionary = {}
		if not follow.is_empty(): run_chain(str(skill.id), follow, target, shared)
		_open_change(skill, bool(shared.get("applied", true)))

func _cast_spell_move(skill: Dictionary, manual: bool = true) -> bool:
	var move: Dictionary = skill.spell_move523
	var target: TwilightMonster = world._skill_target(0.0, int(move.cast_range_cells))
	if skill.has("path_cast523") and not is_instance_valid(target): target = elf_fire.path_target(int(move.cast_range_cells))
	if manual and not is_instance_valid(target) and not is_instance_valid(world.selected_monster) and world.world_interactions.selections.is_empty():
		var forward: Dictionary = _forward_cast(skill)
		if not forward.is_empty():
			var end: Vector2 = PUBLIC_COMBAT.forward_landing(world, forward, null)
			if end.is_finite(): return _commit_cast(forward, "attack", null, true, end, Vector2.INF)
	if not is_instance_valid(target) or target.dead:
		world.hud.show_message("이동 대상이 사거리 %d칸 안에 없습니다" % int(move.cast_range_cells))
		return false
	if world.player.has_method("is_held") and world.player.is_held() and str(move.kind) == "caster_dash":
		world.hud.show_message("이동 불가 상태에서는 돌진할 수 없습니다")
		return false
	if not cost_reason(skill).is_empty():
		world.hud.show_message("원본 이동 스킬 비용 부족")
		return false
	var weapon := preload("res://scripts/cards/polymorph_weapon_limit523.gd").weapon_type_id(world._equipped_weapon_record()) if world.has_method("_equipped_weapon_record") else -1
	var prepared: Dictionary = spell_move.prepare(move, target, weapon)
	if not bool(prepared.get("ok", false)):
		world.hud.show_message(str(prepared.get("reason", "원본 이동 효과를 시작할 수 없습니다")))
		return false
	if not spend(skill): return false
	_leave_mark(skill, world.player.global_position)
	spell_move.commit(prepared)
	_spell_move_effect = {"skill":skill, "target":weakref(target)}
	if skill.has("path_cast523"): _emit_verified_source_effect(skill, "cast", world.player.global_position)
	set_cooldown(skill, float(skill.get("cooldown", 0)) * world._skill_cooldown_factor())
	world.skill_global_cooldown = float(skill.get("global_cooldown", .3))
	world._break_invisibility()
	_let_go(skill)
	world.selected_monster = target
	world.hud.append_log("%s · 원본 이동 %s" % [str(skill.name), {"caster_dash":"돌진","target_pull":"끌어오기","target_knockback":"넉백"}.get(str(move.kind), str(move.kind))])
	return true

## Original SpellCastGroup: the cooldowns of the original client are kept per
## cast group (SpellClearCoolTimeEffect clears a SpellCastGroupID). A named
## group (ID 6 and up: "기사 - 플링", "마법사 흑마법 전용 스킬" = 다크스타·블랙
## 핸드·버서커스 ...) shares its reuse delay between the owned skills in it.
## TWILIGHT 근사: the generic buckets 1 일반 스킬, 2 미사용, 3 특수스킬, 4 맵
## 스킬, 5 유니크 스킬 hold unrelated spells (쇼크 스턴 and 에너지 볼트 are both
## 일반 스킬), so they stay per skill.
const GENERIC_CAST_GROUPS: Array[int] = [0, 1, 2, 3, 4, 5]
var _cast_group_index: Dictionary = {}
var _cast_group_index_size: int = -1

func cast_group_of(skill: Dictionary) -> int:
	var source: Variant = skill.get("source523")
	var changed: Dictionary = changed_cast(skill)
	if not changed.is_empty(): return int(changed.group)
	if source is Dictionary and source.has("cast_group_effective"): return int(source.cast_group_effective)
	var row: Variant = catalog.source523.profiles.get(str(skill.get("id", "")), {}).get("row") if catalog != null and catalog.source523 != null else null
	return int(row.get("CastGroupID", 0)) if row is Dictionary and (row.get("CastGroupID") is int or row.get("CastGroupID") is float) else 0

func cast_group_peers(group: int) -> Array:
	if group in GENERIC_CAST_GROUPS or catalog == null or catalog.source523 == null: return []
	if _cast_group_index_size != catalog.records.size():
		_cast_group_index = {}
		_cast_group_index_size = catalog.records.size()
		for record: Dictionary in catalog.records:
			var row: Variant = catalog.source523.profiles.get(str(record.get("id", "")), {}).get("row")
			if not row is Dictionary or not (row.get("CastGroupID") is int or row.get("CastGroupID") is float): continue
			var key: int = int(row.CastGroupID)
			# The reuse delay of 다크 블레이드 is that of its OFF spell's group.
			if str(catalog.source523.progression_rules.rules.get(str(record.id), {}).get("kind", "")) == "attack_change":
				key = int(catalog.source523.SOURCE_ROWS.row("SpellClass", catalog.source523._spell_value(int(row.ID), "AttackChangeSpellToggleOff")).get("CastGroupID", key))
			if key in GENERIC_CAST_GROUPS: continue
			if not _cast_group_index.has(key): _cast_group_index[key] = []
			_cast_group_index[key].append(record)
	return _cast_group_index.get(group, [])

## The class's SpellChangeCastGroup row {delay_ms, group} while the spell it
## needs is in force: 매직 마스터 47372 as a buff, any other by being learned.
const MAGIC_MASTER: int = 47372
func changed_cast(skill: Dictionary) -> Dictionary:
	var source: Variant = skill.get("source523")
	if not source is Dictionary or not source.has("changed_cast"): return {}
	var changed: Dictionary = source.changed_cast
	var record: Dictionary = catalog.by_id.get(catalog.source523.record_for_spell(int(changed.needs)), {})
	if record.is_empty(): return {}
	return changed if (world.active_skill_buffs.has(str(record.name)) if int(changed.needs) == MAGIC_MASTER else catalog.owned(record)) else {}

## A cast's reuse delay with the cooldown options applied.
func cooldown_seconds(skill: Dictionary) -> float:
	# 제노사이드 62624: no CastDelay, no MP, a weapon attack that only costs its stone.
	# Once per normal attack interval, by hand too (user decision 2027-01-01).
	if skill.has("attack_paced"): return world._normal_attack_interval()
	var changed: Dictionary = changed_cast(skill)
	if not changed.is_empty() and int(changed.delay_ms) > 0: skill = skill.merged({"cooldown":float(changed.delay_ms) / 1000.0}, true)
	if _keeps_reuse(skill): return float(skill.get("cooldown", 0))
	return float(skill.get("cooldown", 0)) * world._skill_cooldown_factor() * clampf(1 - equipment_modifier(skill, "cooldown_percent") / 100.0, .1, 1)

## What the windows multiply a record's own reuse delay by.
func reuse_factor(skill: Dictionary) -> float:
	if _keeps_reuse(skill): return 1.0
	if skill.has("attack_paced"): return world._normal_attack_interval() / float(skill.cooldown)
	var changed: Dictionary = changed_cast(skill)
	var plain: float = float(skill.get("cooldown", 0))
	return world._skill_cooldown_factor() * (float(changed.delay_ms) / 1000.0 / plain if not changed.is_empty() and plain > 0.0 else 1.0)

## 앱솔루트 배리어: "스킬 쿨타임 감소 능력치의 영향을 받지 않는다" (its text; no row).
const FIXED_REUSE: int = 591
func _keeps_reuse(skill: Dictionary) -> bool:
	return catalog.source523 != null and str(skill.get("id", "")) == catalog.source523.record_for_spell(FIXED_REUSE)

## 인비지블리티 346: however BuffClass 252 ends, its FinalSpell 103271 forbids the
## next cast for 5 s ("인비지블리티 후유증"). The cloak it forbids too has no
## receiver here.
const INVISIBILITY: String = "인비지블리티"
var _was_invisible: bool = false
func _tick_invisibility() -> void:
	var on: bool = world.active_skill_buffs.has(INVISIBILITY)
	if _was_invisible and not on and world.hp > 0:
		var seconds: float = float(catalog.source523._spell_value(103271, "SpellBuffDuration"))
		if seconds > 0.0: world.skill_cooldowns[INVISIBILITY] = maxf(float(world.skill_cooldowns.get(INVISIBILITY, 0.0)), seconds)
	_was_invisible = on

## 매직 마스터(에이션트) 47402 -> BuffClass 82411 AddMPConsumeMaxPercent: how many
## points more INT may take off the MP cost ("MP 소모 감소 최대 제한 확장").
func more_mp_percent() -> int:
	if catalog == null or catalog.source523 == null: return 0
	var record: Dictionary = catalog.by_id.get(catalog.source523.record_for_spell(47402), {})
	if record.is_empty() or not catalog.owned(record): return 0
	var more: int = 0
	for entry: Dictionary in catalog.source523.buff_data(catalog.source523._spell_value(47402, "BuffClassID")).get("bonuses", []):
		if str(entry.type.get("Name", "")) == "AddMPConsumeMaxPercent" and int(entry.link.get("MinSpellLevel", 0)) == 0: more += int(entry.bonus.Value)
	return more

## 타임 클리어 41551 -> BuffClass 93464, "특정 스킬 추가 사용 가능": it carries one
## LoadedSpellBullet 34 (SaintSpells, loaded again in ReloadDelay 16 s) that
## SpellBulletMappingView gives 세인트 스턴 and 세인트 컨퓨즈 together. 해석: with it
## one of them can be cast while its own reuse still runs
## (CanUseSpellWithoutAmmo: without it as ever), and that reuse starts anew
## (SpellCoolTimeForceUpsert of 118574 / 118584).
const TIME_CLEAR: String = "lmref_ddde5cd74644c6b6"
const TIME_CLEAR_BULLET: int = 34
func extra_use(skill: Dictionary) -> bool:
	var record: Dictionary = catalog.by_id.get(TIME_CLEAR, {})
	return str(skill.get("name", "")) in record.get("reference_extra_use", []) and float(world.skill_cooldowns.get(str(record.name), 0.0)) <= 0.0 \
		and catalog.owned(record) and catalog.enabled(record)

## Its icon (BuffClass 93464, OnIconID 43661) is there while the use is loaded.
func _show_extra_use(record: Dictionary, name: String) -> void:
	var loaded: bool = world.hp > 0 and float(world.skill_cooldowns.get(name, 0.0)) <= 0.0 and catalog.owned(record) and catalog.enabled(record)
	if world.active_skill_buffs.has(name):
		if loaded and world.active_skill_buffs[name].has("passive"): world.active_skill_buffs[name]["remaining"] = 60.0
		else:
			world.active_skill_buffs.erase(name)
			world._publish_timed_buff_hud()
	elif loaded:
		var buff: int = catalog.source523._spell_value(int(catalog.source523.bindings.skills[TIME_CLEAR].spell_id), "BuffClassID")
		apply_buff({"id":TIME_CLEAR, "name":name, "duration":60.0, "stats":{}, "buff_flags":catalog.source523._self_buff_rows(buff).get("flags", {}), "mode":"approx_proc"}, false, false)
		if not world.active_skill_buffs.has(name): return
		world.active_skill_buffs[name]["passive"] = true
		world._publish_timed_buff_hud()

func _load_extra_use() -> void:
	world.skill_cooldowns[str(catalog.by_id[TIME_CLEAR].name)] = float(Catalog.SOURCE523.SOURCE_ROWS.row("LoadedSpellBullet", TIME_CLEAR_BULLET).get("ReloadDelay", 16000)) / 1000.0

## The one place a cast writes its reuse delay (seconds, already scaled).
func set_cooldown(skill: Dictionary, seconds: float) -> void:
	var name: String = str(skill.get("name", ""))
	world.skill_cooldowns[name] = maxf(0.0, seconds)
	if seconds <= 0.0: return
	for peer: Dictionary in cast_group_peers(cast_group_of(skill)):
		var peer_name: String = str(peer.get("name", ""))
		if peer_name == name or peer_name.is_empty() or not catalog.owned(peer): continue
		world.skill_cooldowns[peer_name] = maxf(float(world.skill_cooldowns.get(peer_name, 0.0)), seconds)

func _is_verified_source_skill(skill: Dictionary) -> bool:
	return skill.has("source_m_spell_id") and str(skill.get("source_m_snapshot", "")) == "base508"




