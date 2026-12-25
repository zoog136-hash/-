extends RefCounted
class_name TwilightSkillStatusService

var rules: Dictionary = {}
var debuffs: Dictionary = {}
## Called with (target, source) for each on_kill source of a target that died.
var on_target_died: Callable = Callable()

func _init() -> void:
	rules = preload("res://scripts/skills/skill_catalog.gd").read_json("status_rules.json")

func clear() -> void:
	debuffs.clear()

static func same_life(entry: Dictionary, target: Node) -> bool:
	return is_instance_valid(target) and int(entry.get("life_id", -1)) == int(target.get("life_id"))

func tick(delta: float) -> void:
	for key: int in debuffs.keys():
		var entry: Dictionary = debuffs[key]
		var target: Node = entry.target.get_ref()
		if not same_life(entry, target) or target.dead:
			debuffs.erase(key)
			if same_life(entry, target) and on_target_died.is_valid():
				for effect: Dictionary in entry.sources.values():
					if effect.has("on_kill"): on_target_died.call(target, effect)
			continue
		for effect: Dictionary in entry.sources.values():
			effect.remaining -= delta
		refresh_entry(key)

func refresh_entry(key: int) -> void:
	var entry: Dictionary = debuffs[key]
	var sources: Dictionary = entry.sources
	var values: Dictionary = {}
	var remaining := 0.0
	for source: String in sources.keys():
		var effect: Dictionary = sources[source]
		if float(effect.remaining) <= 0:
			sources.erase(source)
			continue
		remaining = maxf(remaining, float(effect.remaining))
		# CUSTOM_BALANCE: keep the latest live value for an overlapping field,
		# without adding sources together or erasing unrelated modifier fields.
		values.merge(effect.values, true)
	if sources.is_empty():
		debuffs.erase(key)
	else:
		entry.remaining = remaining
		entry.values = values

func set_modifiers(target: Node, source: String, duration: float, values: Dictionary) -> void:
	if not is_instance_valid(target) or target.dead: return
	var key := target.get_instance_id()
	var entry: Dictionary = debuffs.get(key, {})
	if not same_life(entry, target):
		entry = {"target":weakref(target),"life_id":target.life_id,"sources":{}}
	var sources: Dictionary = entry.sources
	var remaining := maxf(duration, float(sources.get(source, {}).get("remaining", 0)))
	# Reinsert the refreshed source last so collisions retain latest-value
	# precedence. Refresh only this source's timer, never another skill's timer.
	sources.erase(source)
	if duration > 0 and not values.is_empty():
		sources[source] = {"remaining":remaining,"values":values.duplicate(true)}
	debuffs[key] = entry
	refresh_entry(key)

## A mark without a value of its own: `on_kill` runs when the target dies in time.
func mark_on_kill(target: Node, source: String, duration: float, on_kill: Dictionary) -> void:
	set_modifiers(target, source, duration, {"on_kill_mark":1.0})
	var entry: Dictionary = debuffs.get(target.get_instance_id(), {})
	if same_life(entry, target) and entry.sources.has(source): entry.sources[source]["on_kill"] = on_kill

func set_reference_modifiers(target: Node, source: String, duration: float, values: Dictionary, limit: int, one_magic: bool) -> void:
	var id := target.get_instance_id()
	var entry: Dictionary = debuffs.get(id, {})
	var previous: Dictionary = entry.get("sources", {}).get(source, {}) if same_life(entry, target) else {}
	var count: int = mini(maxi(1, limit), int(previous.get("stacks", 0)) + 1)
	var scaled: Dictionary = values.duplicate(false)
	for key: String in scaled:
		# A list holds the value of each stack (BuffStackBonus rows).
		if scaled[key] is Array: scaled[key] = scaled[key][mini(count, scaled[key].size()) - 1]
		elif count > 1: scaled[key] *= count
	set_modifiers(target, source, duration, scaled)
	if debuffs.get(id, {}).get("sources", {}).has(source):
		debuffs[id].sources[source]["stacks"] = count
		debuffs[id].sources[source]["one_magic"] = one_magic

func extend_reference_modifiers(target: Node, seconds: float) -> void:
	var id := target.get_instance_id()
	var entry: Dictionary = debuffs.get(id, {})
	if not same_life(entry, target): return
	var changed := false
	for key: String in entry.sources:
		if not key.begins_with("reference:"): continue
		entry.sources[key].remaining = minf(30, float(entry.sources[key].remaining) + seconds)
		changed = true
	if changed: refresh_entry(id)

func consume_magic_exposure(target: Node) -> void:
	var id := target.get_instance_id()
	var entry: Dictionary = debuffs.get(id, {})
	if not same_life(entry, target): return
	var removed := false
	for key: String in entry.sources.keys():
		if not entry.sources[key].get("one_magic", false): continue
		entry.sources.erase(key)
		removed = true
	if removed: refresh_entry(id)

func set_native_equipment_modifiers(target: Node,profile: Dictionary,duration: float,values: Dictionary,context: Dictionary) -> bool:
	if not is_instance_valid(target) or target.dead:return false
	var raw: Dictionary=profile.buff.source_buff
	var key: String="equipment523-buff-group|"+str(int(raw.BuffGroupID))
	var entry: Dictionary=debuffs.get(target.get_instance_id(),{})
	if same_life(entry,target):
		var previous: Dictionary=entry.sources.get(key,{})
		if float(previous.get("remaining",0))>0 and int(previous.get("native_priority",-1))>int(raw.BuffGroupPriority):return false
	set_modifiers(target,key,duration,values)
	entry=debuffs.get(target.get_instance_id(),{})
	if not same_life(entry,target) or not entry.sources.has(key):return false
	entry.sources[key]["native_priority"]=int(raw.BuffGroupPriority)
	entry.sources[key]["native_buff_id"]=int(raw.ID)
	entry.sources[key]["native_spell_id"]=int(profile.source_spell.ID)
	entry.sources[key]["equipment_source"]=context.duplicate(true)
	return true

func remove_modifiers(target: Node, source: String) -> void:
	if not is_instance_valid(target): return
	var key := target.get_instance_id()
	var entry: Dictionary = debuffs.get(key, {})
	if not same_life(entry, target):
		debuffs.erase(key)
		return
	entry.sources.erase(source)
	refresh_entry(key)

func modifier(target: Node, key: String) -> float:
	if not is_instance_valid(target): return 0.0
	var id := target.get_instance_id()
	var entry: Dictionary = debuffs.get(id, {})
	if entry.is_empty(): return 0.0
	# A dead target keeps its entry until tick: its death may start an on_kill row.
	if same_life(entry, target) and target.dead: return 0.0
	if not same_life(entry, target) or float(entry.get("remaining", 0)) <= 0:
		debuffs.erase(id)
		return 0.0
	return float(entry.get("values", {}).get(key, 0))

func damage_after_reduction(amount: int, target: Node, pierce_fraction: float = 0.0, flat_ignore: int = 0) -> int:
	return maxi(1,int(round(float(amount)-effective_reduction(target,pierce_fraction,flat_ignore))))

## The target's status reduction after a pierce fraction and a flat
## damage-reduction ignore (never below 0; a negative reduction stays).
func effective_reduction(target: Node, pierce_fraction: float = 0.0, flat_ignore: int = 0) -> float:
	# CUSTOM_BALANCE: the stored -3 reduction is a flat +3 received-damage
	# modifier after scaling, not an asserted original NPC defense formula.
	var reduction := int(modifier(target,"reduction"))
	if reduction <= 0: return float(reduction)
	return maxf(0.0, cut_reduction(target, float(reduction))*(1.0-clampf(pierce_fraction,0,1)) - float(maxi(0,flat_ignore)))

## A reduction of `target` under 아머 피어싱 (DamageReductionDecreasePercent):
## that share less, before anything ignores the rest.
func cut_reduction(target: Node, reduction: float) -> float:
	return reduction * (1.0 - clampf(modifier(target, "reduction_cut"), 0.0, 100.0) / 100.0) if reduction > 0.0 else reduction

func effective_resistance(target: TwilightMonster, kind: String) -> float:
	if not is_instance_valid(target) or target.dead: return 100.0
	var resistance: float = 0.0
	if kind in ["stun","hold","fear","silence","poison","bleed","dark","ice"]:
		resistance = float(target.get(kind + "_resistance"))
	# Preserve existing host mappings. The source stun debuff uses axis 6;
	# a host control name does not establish a new source resistance mapping.
	if kind=="stun":resistance+=modifier(target,"source_stun_resistance")
	resistance += modifier(target,"status_resistance_"+str(6 if kind=="stun" else 8 if kind=="fear" else -1))
	# Each existing chance formula keeps its own clamping policy.
	return resistance

func can_affect(skill: Dictionary, target: TwilightMonster) -> bool:
	if not is_instance_valid(target) or target.dead: return false
	var kind := str(skill.get("status", ""))
	if kind not in ["stun", "hold", "fear", "silence", "slow", "poison", "bleed", "dark", "ice"] or target.status_immunities.has(kind): return false
	if kind != "slow" and effective_resistance(target,str(skill.get("resistance",kind))) >= 100: return false
	return float(skill.get("status_chance", .6)) > 0

func chance(skill: Dictionary, target: TwilightMonster, world: Node) -> float:
	# "resistance": the original SpecialResistanceType of the spell, when the
	# host control that stands for it is another one.
	var kind: String=str(skill.get("resistance",skill.get("status","")))
	var resistance: float=effective_resistance(target,kind)
	var accuracy_bonus: float=0.0
	var halphas: Variant=world.get("halphas_star")
	if halphas!=null:accuracy_bonus=float(halphas.status_hit_bonus(kind))/100.0
	# Keep this service's existing resistance and boss formula. Only earned,
	# equipped Halphas adds percentage points to the existing base chance.
	var base: float=float(skill.get("status_chance",.6))
	if kind == "stun" and (skill.get("reference_approx523", false) or skill.get("reference_upgrade523", false)):
		base += clampf(world.original_skills.stat("stunHit") / 100.0, 0.0, .20)
	if accuracy_bonus>0.0:base=maxf(base,minf(1.0,base+accuracy_bonus))
	var result: float=base*(1.0-clampf(resistance/100.0,0,1))
	# Additive hit bonuses are capped at 100%, but they never lower a chance
	# that was already above 100% (Halphas contract) and no-bonus calls keep
	# the existing value untouched.
	var unbonused: float=result
	var growth: Variant=world.get("growth")
	var guardian: Variant=growth.get("guardian_combat") if growth!=null else null
	if guardian!=null:result+=float(guardian.status_hit(kind))/100.0
	if kind=="bleed":result+=world.card_collections.spell_hit_bonus(skill)/100.0
	else:result+=world.card_collections.active_card_spell_hit_bonus(skill)/100.0
	if result!=unbonused:result=clampf(result,0,maxf(1.0,unbonused))
	if target.is_boss:result*=float(rules.get("boss_chance_factor",.35))
	return result

func apply(skill: Dictionary, target: TwilightMonster, world: Node) -> bool:
	if not can_affect(skill, target): return false
	var kind := str(skill.get("status", ""))
	if kind in ["dark","ice"] and not world.halphas_star.combat.enabled():return false
	if world.rng.randf() >= chance(skill,target,world): return false
	var duration := float(skill.get("duration", 3))
	var bounds: Array = skill.get("duration_bounds", [])
	if bounds.size() == 2: duration = world.rng.randf_range(float(bounds[0]), float(bounds[1]))
	if target.is_boss: duration *= float(rules.get("boss_duration_factor", .35))
	match kind:
		"dark", "ice":
			if not world.halphas_star.combat.apply_status(target,kind,duration):return false
		"stun": target.apply_stun(duration)
		"hold": target.apply_hold(duration)
		"fear": target.apply_fear(duration, world.player.global_position)
		"silence": target.apply_silence(duration)
		"slow": target.apply_slow(duration, float(skill.get("slow", .6)))
		"poison": target.apply_poison(duration, int(skill.get("tick_damage", 8)), float(skill.get("tick_interval", 1)))
		"bleed": target.apply_bleed(duration, int(skill.get("tick_damage", 8)), float(skill.get("tick_interval", 1)))
		_: return false
	set_modifiers(target, "status:" + str(skill.get("id", kind)), duration, skill.get("debuff", {}))
	var owner: Variant = world.get("original_skills")
	if owner is TwilightOriginalSkillService: owner.status_pictures.on_target(skill, target, kind)
	return true

## A cleanse ends the player's own timers and the debuffs of monster spells
## (patch523_npc_combat.gd player_buffs, each kept with its kind).
const CLEANSE_TIMERS := ["stun", "hold", "fear", "silence", "poison", "bleed"]

static func _monster_debuffs(player: TwilightPlayer) -> RefCounted:
	var host: Node = player.get_parent()
	return host.get("patch523_npc_spells") if host != null else null

static func needs_cleanse(player: TwilightPlayer, kinds: Array) -> bool:
	for kind: String in kinds:
		if kind in CLEANSE_TIMERS and float(player.get(kind + "_remaining")) > 0.0: return true
	var debuffs: RefCounted = _monster_debuffs(player)
	return debuffs != null and debuffs.has_kind(kinds)

static func cleanse(player: TwilightPlayer, kinds: Array) -> void:
	for kind: String in kinds:
		# A later, weaker poison or bleed must not inherit the old tick damage.
		if kind == "poison": player.clear_poison()
		elif kind == "bleed": player.clear_bleed()
		elif kind in CLEANSE_TIMERS: player.set(kind + "_remaining", 0.0)
	var debuffs: RefCounted = _monster_debuffs(player)
	if debuffs != null: debuffs.cleanse(kinds)
