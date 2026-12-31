extends RefCounted
## Configurable TWILIGHT execution where the source lacks a final server contract.
var _owner: WeakRef
var service: RefCounted:
	get: return _owner.get_ref() if _owner != null else null
var enabled: bool = false
var reverse_healing: bool = false
var poison_interval: float = 1.0
## A monster's heal goes to itself or to its most hurt ally, never to the player:
## 0 by the spell's own target, 1 always the caster, 2 the NPC selected by hand.
var heal_target: int = 0
const ROWS = preload("res://scripts/monsters/npc_attack_rows523.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const FORCED_FORM = preload("res://scripts/monsters/forced_form523.gd")
## 기란 감옥 1-4층, the only original NpcBuff Lands with a counter barrier
## (LandAttribute 154063/154073/154083/154053 -> BuffClass 62333): 20% of the
## direct hits on the monsters there do nothing (user decision 2026-12-25). The
## 3% reflection is not applied: the rows do not say what it is 3% of. The two
## general switches (environment_enabled, reaction_enabled) stay off.
const COUNTER_LANDS: Array[int] = [53, 54, 55, 56]
const NPC_BUFF: int = 504
const INVOKE_BONUS: int = 3091
const COUNTER_BARRIER: int = 11
## Direct hits without a begin_incoming packet: AI users, summons, 엘리멘탈 가디언.
const OTHER_HITS: Array[String] = ["ai_user", "skill_summon", "local_skill:lmref_c4d92d7699d410cd"]
var _area: Dictionary = {}
var _area_key: Vector2i = Vector2i(-1, -1)
var environment_enabled: bool = false
var native_regions: bool = true
var own_attribute: int = 0
var own_map: String = ""
var own_center: Vector2 = Vector2.ZERO
var own_radius: float = 320
var reaction_enabled: bool = false
var reaction_scale: float = 1.0
var settings_path: String = "user://patch523_npc_extensions.cfg"
var active: Dictionary = {}
var last_event: Dictionary = {}
var incoming: Dictionary = {}
var reaction_depth: int = 0
var suppressed: Dictionary = {}
var actor_buffs: Dictionary = {}
var environment_clock: float = 0
var remaining = preload("res://scripts/monsters/patch523_npc_remaining.gd").new()

func configure(owner: RefCounted) -> void:
	_owner = weakref(owner)
	var cfg := ConfigFile.new()
	var loaded: bool = cfg.load(settings_path) == OK and int(cfg.get_value("rules","schema",0)) == 1
	remaining.configure(self,cfg)
	if not loaded: return
	for key: String in ["enabled","reverse_healing","environment_enabled","native_regions","reaction_enabled"]: set(key,bool(cfg.get_value("rules",key,get(key))))
	poison_interval = service.compatibility.bounded(cfg.get_value("rules","poison_interval",1),.1,10,1)
	heal_target = int(service.compatibility.bounded(cfg.get_value("rules","heal_target",0),0,2,0))
	own_attribute = int(cfg.get_value("rules","own_attribute",0)); own_map = str(cfg.get_value("rules","own_map",""))
	var center: Variant = cfg.get_value("rules","own_center",Vector2.ZERO)
	own_center = center if center is Vector2 and center.is_finite() else Vector2.ZERO
	own_radius = service.compatibility.bounded(cfg.get_value("rules","own_radius",320),16,2048,320)
	reaction_scale = service.compatibility.bounded(cfg.get_value("rules","reaction_scale",1),0,10,1)

func save_settings() -> Error:
	var cfg := ConfigFile.new(); cfg.set_value("rules","schema",1)
	for key: String in ["enabled","reverse_healing","poison_interval","heal_target","environment_enabled","native_regions","own_attribute","own_map","own_center","own_radius","reaction_enabled","reaction_scale"]: cfg.set_value("rules",key,get(key))
	remaining.save_into(cfg)
	var temporary: String = settings_path+".tmp"
	var result: Error = cfg.save(temporary)
	if result != OK: return result
	result = DirAccess.rename_absolute(temporary,settings_path)
	if result != OK: DirAccess.remove_absolute(temporary)
	return result

func clear() -> void:
	remaining.clear()
	active.clear(); incoming.clear(); last_event.clear(); suppressed.clear(); actor_buffs.clear(); environment_clock = 0

func heal_spec(spell: Dictionary) -> Dictionary:
	var id: int = int(spell.get("ID",0))
	var rows: RefCounted = service.attack_rows
	# Most SpellHeal rows state the healed amount as their spell dice.
	var field: String = "HPRestoration" if not rows.values("SpellBonus",id,"HPRestoration").is_empty() else "SpellDamage"
	var base: int = int(rows.scalar("SpellBonus",id,field+("Base" if field == "SpellDamage" else ""),"Value"))
	var count: int = int(rows.scalar("SpellBonus",id,field+"DiceNumber","Value"))
	var spots: int = int(rows.scalar("SpellBonus",id,field+"DiceSpotCount","Value"))
	if spots <= 0: count = 0 # 발록 치료 4000 names dice without sides.
	return {"base":base,"count":count,"spots":spots} if base >= 0 and count >= 0 and count <= 1000 and spots >= 0 and spots <= 1000000 and (count == 0 or spots > 0) and (base > 0 or count > 0) else {}

func handles(spell: Dictionary) -> bool:
	if not enabled or bool(spell.get("TestSpell",false)): return false
	if not flat_cost_supported(spell): return false
	var id: int = int(spell.get("ID",0))
	var category: int = int(spell.get("SpellCategoryID",0))
	var kind: int = int(spell.get("TargetKindID",0))
	if int(spell.get("TargettingTypeID",0)) not in [1,2]: return false
	if category == 2 and not transform_spec(spell).is_empty(): return true
	if category == 2: return (ROWS.SELF_KINDS.has(kind) or ROWS.ALLY_KINDS.has(kind)) and service.attack_rows.duration(id).x > 0 and not service.attack_rows.values("SpellBonus",id,"BuffClassID","BuffClassID").is_empty()
	if category == 4: return not heal_spec(spell).is_empty()
	return category == 3 and ROWS.HOSTILE_KINDS.has(kind)

## {BuffClass ID: values} of a spell that turns the player into another form.
func transform_spec(spell: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if int(spell.get("SpellCategoryID",0)) != 2 or int(spell.get("TargettingTypeID",0)) != 2 or not ROWS.HOSTILE_KINDS.has(int(spell.get("TargetKindID",0))): return out
	var id: int = int(spell.get("ID",0))
	if service.attack_rows.duration(id).x <= 0: return out
	for value: Variant in service.attack_rows.values("SpellBonus",id,"BuffClassID","BuffClassID"):
		var form: Dictionary = FORCED_FORM.values(service.attack_rows,int(value))
		if form.is_empty(): return {}
		out[int(value)] = form
	return out

## Whether the spell is aimed at the player, not at the caster or its allies.
func harmful(spell: Dictionary) -> bool:
	return int(spell.get("SpellCategoryID",0)) == 3 or not transform_spec(spell).is_empty()

func release(actor: Node, spell: Dictionary, already_paid: bool = false) -> bool:
	var id: int = int(spell.ID)
	if not already_paid and not can_pay(actor,spell): return false
	var cost: int = int(spell.get("MPCost",0))
	if cost > 0 and not already_paid: actor.mp -= cost # Explicit host policy: once at validated release.
	var forms: Dictionary = transform_spec(spell)
	if not forms.is_empty():
		# No chance row: it lands as the monster's other spells do.
		if not service.world._roll_monster_hit(actor,"magic") or service.countered(spell): return false
		var turned: bool = false
		for buff: int in forms: turned = service.apply_player_buff(buff,service.attack_rows.duration(id).x,service.buff_values(buff).merged(forms[buff])) or turned
		last_event = {"kind":"transform","spell":id,"applied":turned}
		return turned
	if int(spell.SpellCategoryID) == 2:
		var changed: bool = false
		for ally: Node in _allies(actor,spell):
			changed = _buff_actor(ally,id) or changed
		last_event = {"kind":"npc_self_buff","spell":id,"applied":changed,"group_policy":"nonoverlap; no invented priority winner"}
		return changed
	if int(spell.SpellCategoryID) == 4:
		var target: Node = actor
		if heal_target == 2:
			target = service.world.get("selected_monster")
			if not is_instance_valid(target) or bool(target.get("dead")) or not service.world._has_line_of_sight_world(actor.global_position,target.global_position): return false
		elif heal_target == 0:
			for ally: Node in _allies(actor,spell):
				if float(ally.hp)*float(target.max_hp) < float(target.hp)*float(ally.max_hp): target = ally
		var dice: Dictionary = heal_spec(spell); var amount: int = int(dice.base)
		for n: int in int(dice.count): amount += service.world.rng.randi_range(1,int(dice.spots))
		amount = heal_actor(target,amount)
		last_event = {"kind":"heal","spell":id,"source_dice":dice,"host_target_mode":heal_target,"target":target.get_instance_id(),"amount":amount}
		return true
	if not service.world._roll_monster_hit(actor,"magic") or service.countered(spell): return false
	var groups: Array = service.catalog.values("SpellBonus",id,"SpellBuffGroup")
	var removed: int = 0
	for buff_id: int in service.player_buffs.keys():
		var source: Dictionary = service.catalog.row("BuffClass",buff_id)
		if bool(source.get("IsImmuneToCancellation",false)): continue
		if (not groups.is_empty() and groups.has(source.get("BuffGroupID"))) or (groups.is_empty() and bool(source.get("IsGood",false))): service.player_buffs.erase(buff_id); removed += 1
	# Equipment source buffs retain their own exact group/immunity checks.
	removed += service.world.equipment523.cancel(service.world,groups)
	removed += remaining.cancel_host(groups)
	removed += cancel_quest_regen(groups)
	var duration: Vector2 = service.catalog.duration(id)
	if duration.x > 0:
		for value: Variant in service.catalog.values("SpellBonus",id,"BuffClassID","BuffClassID"):
			service.apply_player_buff(int(value),duration.x,service.buff_values(int(value)))
	service.player_buffs_changed()
	last_event = {"kind":"cancel","spell":id,"removed":removed,"scope":"source-managed buffs only; source group/immunity respected"}
	return true

## A player cleanse takes the monster spells' buffs of these groups, by the
## same rule as an original cancel spell.
func cancel_player_groups(groups: Array) -> void:
	if groups.is_empty(): return
	var removed: bool = false
	for buff_id: int in service.player_buffs.keys():
		var source: Dictionary = service.catalog.row("BuffClass",buff_id)
		if bool(source.get("IsImmuneToCancellation",false)) or not groups.has(int(source.get("BuffGroupID",0))): continue
		service.player_buffs.erase(buff_id)
		removed = true
	if removed: service.sync_restrictions()

## The caster, and for a company spell the living monsters its area reaches
## (the attack's own range when the spell gives no area).
func _allies(actor: Node, spell: Dictionary) -> Array:
	var result: Array = [actor]
	if not ROWS.ALLY_KINDS.has(int(spell.get("TargetKindID",0))): return result
	var root: Variant = service.world.get("monsters_root")
	if not is_instance_valid(root): return result
	var cells: int = maxi(int(spell.get("TargetAreaRadius",0)),int(spell.get("CastRange",0)))
	var reach: float = float(maxi(1,cells))*service.attack_rows.cell()
	for other: Node in root.get_children():
		if other == actor or not other is TwilightMonster or other.dead or bool(other.get_meta("is_player_combatant",false)): continue
		if other.global_position.distance_squared_to(actor.global_position) <= reach*reach: result.append(other)
	return result

func heal_actor(target: Node, amount: int) -> int:
	if not is_instance_valid(target) or bool(target.get("dead")) or amount <= 0: return 0
	# A healing reversal reads the whole heal; the 0 floor of the healing decrease
	# comes after it.
	if service.world.original_skills != null: amount = service.world.original_skills.reference_npc_healing(target, amount)
	amount = target.source_option_healing(amount)
	target.hp = mini(target.max_hp,target.hp+amount); target.hp_bar.value = target.hp
	return amount

func _buff_actor(actor: Node, spell_id: int) -> bool:
	var key: int = actor.get_instance_id()
	var entries: Array = actor_buffs.get(key,[]).filter(func(old: Dictionary) -> bool: return int(old.life) == int(actor.life_id) and int(old.generation) == int(service.world.combat_generation))
	var changed: bool = false
	var seconds: float = service.attack_rows.duration(spell_id).x
	for value: Variant in service.attack_rows.values("SpellBonus",spell_id,"BuffClassID","BuffClassID"):
		var source: Dictionary = service.catalog.row("BuffClass",int(value)); var blocked: bool = false
		if source.is_empty(): continue
		for old: Dictionary in entries:
			if int(old.id) != int(value) and int(old.source.BuffGroupID) == int(source.BuffGroupID) and not bool(service.catalog.row("BuffGroup",int(source.BuffGroupID)).get("IsAllowOverlap",false)): blocked = true
		if blocked or (service.world.original_skills != null and service.world.original_skills.gunner.blocks_buff(actor,source)): continue
		entries = entries.filter(func(old: Dictionary) -> bool: return int(old.id) != int(value))
		entries.append({"actor":weakref(actor),"life":actor.life_id,"generation":service.world.combat_generation,"source":source,"id":int(value),"remaining":seconds}); changed = true
	actor_buffs[key] = entries
	return changed

func cancel_quest_regen(groups: Array)->int:
	return preload("res://scripts/quests/quest_regen523.gd").cancel(service.world,groups)

func can_pay(actor: Node, spell: Dictionary) -> bool:
	var cost: int = int(spell.get("MPCost",0))
	return cost >= 0 and (cost == 0 or (actor.get("mp") is int and int(actor.get("mp")) >= cost))

func can_start(actor: Node, attack: Dictionary) -> bool:
	if service == null or not enabled: return true
	var spell: Dictionary = service.catalog.row("SpellClass",int(attack.get("SpellID",0)))
	return not bool(attack.get("IsSpell",false)) or int(spell.get("MPCost",0)) == 0 or (flat_cost_supported(spell) and can_pay(actor,spell))

## A monster has no bag, so the material of a spell is not asked for (TWILIGHT
## reading: the original gives these attacks a weight, so they are cast). MP and
## HP are paid from its own. Not for its own buffs: the only one that asks a
## material (6203 언케니 닷지, 근거리 회피) changes a number a monster does not have.
func flat_cost_supported(spell: Dictionary) -> bool:
	if int(spell.get("VPCost",0)) != 0 or int(spell.get("HPCost",0)) < 0: return false
	if int(spell.get("SpellMaterialItemAmount",0)) != 0 and int(spell.get("SpellCategoryID",0)) in [2,4]: return false
	var cost: int = int(spell.get("MPCost",0))
	return cost >= 0 and (cost == 0 or (service != null and service.catalog.row("Unit",int(spell.get("MPCostUnit",0))).get("Name") == "Value"))

## `whole`: a heal no decrease touches (IgnoreHPHealDecreasePercent).
func healing(amount: int, potion: bool, whole: bool = false) -> int:
	var raw: float = 0
	if not service.player_buffs.is_empty():
		if service.blocks("CannotHealed"): return 0
		for buff: Dictionary in service.player_buffs.values(): raw = maxf(raw,float(buff.values.get("HPPotionDecreasePercent" if potion else "HPHealDecreasePercent",0)))
	# The held alignment stage (BuffGroup 5264) comes on top of the strongest
	# debuff, and stands without any. TWILIGHT 해석: that the two add up is not
	# stated in the tables.
	var alignment: Variant = service.world.get("alignment_buff") if potion and service.world != null else null
	if alignment is Object: raw = minf(1000000.0, raw + alignment.potion_decrease())
	# HPPotionDecreaseResist (리커버리 아머): that many points of the decrease are undone.
	if potion and raw > 0 and service.world.get("original_skills") != null: raw = maxf(0,raw-service.world.original_skills.hit_stat("potionDecreaseResistPct")*10000.0)
	if raw <= 0.0 or whole: return maxi(0,amount)
	var result: int = (maxi(0,amount)*(1000000-int(raw)))/1000000
	return result if enabled and reverse_healing and not potion else maxi(0,result)

func on_player_event(event: String) -> void:
	var fields: Dictionary = {"attacked":"IsEraseOnAttacked","spell_attacked":"IsEraseOnSpellAttacked","attack":"IsEraseOnAttack","cast":"IsEraseOnCast","healed":"IsEraseOnHealed","move":"IsEraseOnMove"}
	if not fields.has(event) or service.player_buffs.is_empty(): return
	var ended: bool = false
	for id: int in service.player_buffs.keys():
		if bool(service.catalog.row("BuffClass",id).get(fields[event],false)): ended = service.player_buffs.erase(id) or ended
	if ended: service.player_buffs_changed()

func tick_player(delta: float) -> void:
	if not enabled: return
	for id: int in service.player_buffs.keys():
		if not service.player_buffs.has(id): continue
		var entry: Dictionary = service.player_buffs[id]
		var count: int = int(entry.values.get("PoisonDamageDiceNumber",0)); var spots: int = int(entry.values.get("PoisonDamageDiceSpotCount",0))
		if count <= 0 or count > 10000 or spots <= 0 or spots > 1000000: continue
		entry["poison_clock"] = float(entry.get("poison_clock",0))+minf(maxf(0,delta),float(entry.remaining))
		var generation: int = int(service.world.combat_generation); var steps: int = 0
		while float(entry.poison_clock)+.0000001 >= poison_interval and steps < 32:
			entry.poison_clock -= poison_interval; steps += 1
			var damage: int = 0
			for n: int in count: damage += service.world.rng.randi_range(1,spots)
			service.world._on_player_poison_tick(damage)
			if int(service.world.combat_generation) != generation or not service.player_buffs.has(id): return

func bind_current(attribute_id: int) -> bool:
	if not is_instance_valid(service.world.get("field_map")): return false
	var found: bool = false
	for entry: Dictionary in service.catalog.content.tables.get("LandAttribute",{}).values():
		if int(entry.row.ID) == attribute_id: found = true
	if not found: return false
	own_attribute = attribute_id; own_map = str(service.world.active_map_id); own_center = service.world.player.global_position
	return true

## `groups`: only those original BuffGroups (세인트 퍼니셔 61234), without the
## buffs no cancellation ends; [] all of the good ones. The spell's own BuffClass
## (`immunity_buff`) then holds its group for `seconds`: it cannot be raised again.
func dispel_reference_target(actor: TwilightMonster, groups: Array = [], immunity_buff: int = 0, seconds: float = 0.0) -> void:
	if not enabled or not is_instance_valid(actor) or actor.dead: return
	var id := actor.get_instance_id()
	var kept: Array = actor_buffs.get(id, []).filter(func(entry: Dictionary) -> bool:
		if int(entry.life) != actor.life_id or int(entry.generation) != service.world.combat_generation: return false
		if groups.is_empty(): return not bool(entry.source.get("IsGood", false))
		return not groups.has(int(entry.source.get("BuffGroupID", 0))) or bool(entry.source.get("IsImmuneToCancellation", false)))
	var source: Dictionary = service.catalog.row("BuffClass", immunity_buff) if immunity_buff > 0 and seconds > 0.0 else {}
	if not source.is_empty(): kept.append({"actor":weakref(actor),"life":actor.life_id,"generation":service.world.combat_generation,"source":source,"id":immunity_buff,"remaining":seconds})
	if kept.is_empty(): actor_buffs.erase(id)
	else: actor_buffs[id] = kept

## Takes every buff of one original BuffGroup off the actor.
func remove_buff_group(actor: TwilightMonster, group: int) -> void:
	var id := actor.get_instance_id()
	if not actor_buffs.has(id): return
	var kept: Array = actor_buffs[id].filter(func(entry: Dictionary) -> bool: return int(entry.source.get("BuffGroupID", 0)) != group)
	if kept.is_empty(): actor_buffs.erase(id)
	else: actor_buffs[id] = kept

func actor_invisible(actor: Node) -> bool:
	if service == null or not enabled or not service.host_enabled or not is_instance_valid(actor): return false
	# Only an already applied, live self-spell buff is authoritative here.
	# Environment/NpcAttribute activation and other invisibility variants keep
	# their separate unresolved contracts; no state is produced by this query.
	for value: Variant in actor_buffs.get(actor.get_instance_id(),[]):
		if not value is Dictionary: continue
		var entry: Dictionary = value
		if not entry.get("actor") is WeakRef or entry.actor.get_ref() != actor: continue
		if bool(actor.get("dead")) or int(entry.get("life",-1)) != int(actor.get("life_id")) or int(entry.get("generation",-1)) != int(service.world.combat_generation): continue
		var duration: Variant = entry.get("remaining",0)
		if typeof(duration) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(duration)) or float(duration) <= 0: continue
		var id: int = int(entry.get("id",0))
		var source: Dictionary = service.catalog.row("BuffClass",id)
		if source.is_empty() or entry.get("source") != source: continue
		for detail: Dictionary in service.catalog.bonuses("BuffBonus",id):
			if detail.type.get("Name","") != "Invisible": continue
			if int(detail.type.get("UnitID",-1)) != 20 or int(detail.unit.get("ID",-1)) != 20 or detail.unit.get("Name","") != "TrueFalse": continue
			if int(detail.bonus.get("BonusApplicationTypeID",-1)) != 0 or int(detail.bonus.get("BonusApplicationTargetID",-1)) != 0: continue
			if int(detail.link.get("CharacterLevel",0)) != 0 or int(detail.link.get("CharacterClass",0)) != 0 or int(detail.link.get("MinSpellLevel",0)) != 0: continue
			var flag: Variant = detail.bonus.get("Value")
			if typeof(flag) in [TYPE_INT,TYPE_FLOAT] and float(flag) == 1.0: return true
	return false

func bindings(actor: Node) -> Array:
	var result: Array = []
	if service == null: return result
	if not service.host_enabled or not is_instance_valid(actor) or bool(actor.get("dead")): return result
	if enabled:
		for entry: Dictionary in actor_buffs.get(actor.get_instance_id(),[]):
			if int(entry.life) == int(actor.life_id) and int(entry.generation) == int(service.world.combat_generation): 
				if not entry.has("details"): entry["details"] = service.catalog.buff_details(int(entry.id))
				result.append({"attribute":{"ID":0,"Value":entry.id},"buff":entry.details,"self_spell":true})
	var field: Variant = service.world.get("field_map")
	if not environment_enabled or field == null: return result
	var definition: Variant = field.get("definition")
	var land_id: int = int(definition.get("source_map_id",-1)) if definition is Dictionary else -1
	var land: Dictionary = service.catalog.row("Land",land_id)
	# AssetPath confirms the Land namespace against the exact current source map.
	if native_regions and str(land.get("AssetPath","")) == "%d/" % land_id and field.get("coordinates") != null:
		var xy: Array = field.coordinates.source_components(actor.global_position)
		xy = [floori(xy[0]),floori(xy[1])]
		for binding: Dictionary in service.catalog.environment_buffs(land_id):
			var t: Dictionary = binding.territory
			if int(binding.attribute.TerritoryID) == 0 or (int(t.get("LandID",-1)) == land_id and xy[0] >= t.StartX and xy[0] <= t.EndX and xy[1] >= t.StartY and xy[1] <= t.EndY): result.append(binding)
	if own_attribute > 0 and str(service.world.active_map_id) == own_map and actor.global_position.distance_to(own_center) <= own_radius:
		for entry: Dictionary in service.catalog.content.tables.get("LandAttribute",{}).values():
			if int(entry.row.ID) == own_attribute:
				var duplicate: bool = false
				for old: Dictionary in result:
					if int(old.attribute.ID) == own_attribute: duplicate = true
				if not duplicate: result.append({"attribute":entry.row,"buff":service.catalog.buff_details(int(entry.row.Value)),"host_context":true})
	var own_extra: Dictionary = remaining.own_binding(actor)
	if not own_extra.is_empty():
		var exists: bool = false
		for prior: Dictionary in result:
			if int(prior.attribute.Value) == int(own_extra.attribute.Value): exists = true
		if not exists: result.append(own_extra)
	var suppression: Dictionary = suppressed.get(actor.get_instance_id(),{})
	var excluded: Dictionary = suppression.get("ids",{}) if int(suppression.get("life",-1)) == int(actor.life_id) and int(suppression.get("generation",-1)) == int(service.world.combat_generation) else {}
	return result.filter(func(binding: Dictionary) -> bool: return not excluded.has(int(binding.attribute.ID)))

func dismiss(actor: Node) -> bool:
	if not is_instance_valid(actor): return false
	var ids: Dictionary = {}
	for binding: Dictionary in bindings(actor):
		if not bool(binding.buff.source.get("IsImmuneToCancellation",false)): ids[int(binding.attribute.ID)] = true
	if ids.is_empty(): return false
	suppressed[actor.get_instance_id()] = {"ids":ids,"life":actor.life_id,"generation":service.world.combat_generation}
	return true

const ACTOR_VALUES := ["MeleeDamage","RangeDamage","MagicDamage","ArmorClass","ArmorClassBonus","MagicResist","MeleeHit","DamageReduction","HPPlus","Strength","Dexterity","AddtionalExperience"]
const ACTOR_SPEEDS := ["MoveSpeedBonus","AttackSpeedBonus"]

## Sums of the buffs a monster holds, kept per buff: read for every hit.
func _buff_sums(buff_id: int) -> Dictionary:
	var sums: Dictionary = {}
	for name: String in ACTOR_VALUES:
		var value: float = service.attack_rows.scalar("BuffBonus",buff_id,name,"Value")
		if value != 0.0: sums[name] = value
	for name: String in ACTOR_SPEEDS:
		var share: float = service.attack_rows.scalar("BuffBonus",buff_id,name,"Percentage")
		if share != 0.0: sums[name] = share
	return sums

func actor_values(actor: Node) -> Dictionary:
	var values: Dictionary = {}
	if not environment_enabled:
		if service == null or not enabled or not service.host_enabled or actor_buffs.is_empty() or not is_instance_valid(actor) or bool(actor.get("dead")): return values
		for entry: Dictionary in actor_buffs.get(actor.get_instance_id(),[]):
			if int(entry.life) != int(actor.life_id) or int(entry.generation) != int(service.world.combat_generation): continue
			if not entry.has("sums"): entry["sums"] = _buff_sums(int(entry.id))
			for name: String in entry.sums: values[name] = float(values.get(name,0))+float(entry.sums[name])
		return values
	for binding: Dictionary in bindings(actor):
		if bool(binding.get("drop_profile",false)): continue
		var sums: Dictionary = _buff_sums(int(binding.attribute.Value))
		for name: String in sums: values[name] = float(values.get(name,0))+float(sums[name])
	return values

## A monster's own haste (MoveSpeedBonus / AttackSpeedBonus, 1,000,000 = 100%).
func speed_factor(actor: Node, name: String) -> float:
	if actor_buffs.is_empty(): return 1.0
	return maxf(.1,1.0+float(actor_values(actor).get(name,0))/1000000.0)

func outgoing(actor: Node, amount: int, channel: String) -> int:
	return amount+int(actor_values(actor).get({"melee":"MeleeDamage","ranged":"RangeDamage","magic":"MagicDamage"}.get(channel,"MeleeDamage"),0))+remaining.attribute_damage(actor,channel)

## `spell`: the SpellClass of a skill hit (skill_service.hit_spell), 0 for others.
func begin_incoming(actor: Node, amount: int, channel: String, by_spell: bool, spell: int = 0) -> Dictionary:
	var packet: Dictionary = {"actor":weakref(actor),"channel":channel,"by_spell":by_spell,"spell":spell,"amount":amount,"source_attack_type":remaining.classify(channel,by_spell)}
	incoming[actor.get_instance_id()] = packet
	return packet

## Rectangle and options of the Land's barrier, read once per Land.
func _counter_area() -> Dictionary:
	var field: Variant = service.world.get("field_map")
	var definition: Variant = field.get("definition") if field != null else null
	var land: int = int(definition.get("source_map_id", -1)) if definition is Dictionary else -1
	if land not in COUNTER_LANDS: return {}
	var key := Vector2i(land, SOURCE.cache_generation())
	if key == _area_key: return _area
	if SOURCE.not_installed(): return {}
	_area = {}
	_area_key = key
	for given: Dictionary in SOURCE.related("LandAttribute", "LandID", land):
		if int(given.LandAttributeTypeID) != NPC_BUFF: continue
		var t: Dictionary = SOURCE.row("Territories", int(given.TerritoryID))
		if t.is_empty() or int(t.LandID) != land: continue
		var options: Dictionary = {}
		for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", int(given.Value)):
			var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
			if int(bonus.get("BonusTypeID", 0)) != INVOKE_BONUS: continue
			var option: Dictionary = SOURCE.row("InvokeOption", int(bonus.BonusApplicationTargetID))
			# Param2 1000000: the hit loses all of its damage.
			if int(option.get("InvokeOptionTypeID", 0)) != COUNTER_BARRIER or int(option.Param2) < 1000000: continue
			options[Vector2i(int(option.AttackTypeID), int(bool(option.BySpellAttack)))] = {"id":int(option.ID), "chance":float(bonus.Value) / 1000000.0}
		if options.is_empty(): continue
		_area = {"box":Rect2i(int(t.StartX), int(t.StartY), int(t.EndX) - int(t.StartX) + 1, int(t.EndY) - int(t.StartY) + 1),
			"options":options, "name":str(SOURCE.row("BuffClass", int(given.Value)).get("Name", "")).get_slice("] ", 1)}
	return _area

## Whether the barrier of 기란 감옥 stops this direct hit. Damage over time, item
## effects and the player's own counters are no direct hits.
func _area_blocks(actor: Node, amount: int, kind: String, packet: Dictionary) -> bool:
	if amount <= 0 or (packet.is_empty() and kind not in OTHER_HITS): return false
	if environment_enabled and reaction_enabled: return false # The switched rule rolls then.
	var area: Dictionary = _counter_area()
	if area.is_empty(): return false
	var coordinates: Variant = service.world.field_map.get("coordinates")
	if coordinates == null: return false
	var xy: Array = coordinates.source_components(actor.global_position)
	if not (area.box as Rect2i).has_point(Vector2i(floori(xy[0]), floori(xy[1]))): return false
	# A hit without a packet names no attack type; all ten rows say 20%.
	var type := Vector2i(1, 0) if packet.is_empty() else Vector2i(int(packet.source_attack_type), int(bool(packet.by_spell)))
	var option: Dictionary = area.options.get(type, {})
	if option.is_empty() or service.world.rng.randf() >= float(option.chance): return false
	var id: int = int(option.id)
	var skills: Variant = service.world.get("original_skills")
	if not packet.is_empty() and skills != null and (skills.spell_passes_counter(int(packet.spell)) or skills.original_procs.ignores_counter(id)
			or skills.gunner.ignores_counter(actor, id, packet) or skills.counter_avoided(id)): return false
	if kind != "ai_user":
		actor.aggro_remaining = 10.0 # A stopped hit provokes like a landed one.
		service.world.hud.append_log("%s · %s: 피해 0" % [actor.monster_name, area.name])
	service.world.show_combat_number(actor.combat_caption_position(), str(area.name), Color(0.78, 0.86, 1.0), false, false, true)
	last_event = {"kind":"area_counter", "invoke":id, "by_spell":bool(packet.get("by_spell", false)), "reflected":0, "remaining_damage":0}
	return true

func before_damage(actor: Node, amount: int, kind: String) -> int:
	if service == null or not service.host_enabled: return amount
	var matching: Array = bindings(actor)
	active[actor.get_instance_id()] = {"actor":weakref(actor),"bindings":matching}
	var packet: Dictionary = incoming.get(actor.get_instance_id(),{})
	incoming.erase(actor.get_instance_id())
	# The hit's leftover damage-reduction ignore (skill_service.target_damage).
	var own: float = float(actor_values(actor).get("DamageReduction",0))
	if service.world.original_skills != null: own = service.world.original_skills.status.cut_reduction(actor, own)
	var reduction: int = preload("res://scripts/crafting/patch523_equipment_combat.gd").reduction_after_ignore(roundi(own), preload("res://scripts/crafting/patch523_equipment_combat.gd").take_ignore(actor))
	var reduced: int = maxi(0,amount-reduction)
	if _area_blocks(actor,amount,kind,packet): return 0
	if not reaction_enabled or packet.is_empty() or reaction_depth > 0 or amount <= 0: return reduced
	for binding: Dictionary in matching:
		if bool(binding.get("drop_profile",false)): continue
		for invoke: Dictionary in binding.buff.invokes:
			var r: Dictionary = invoke.source
			var attack_type: String = str(service.catalog.row("AttackType",int(r.get("AttackTypeID",0))).get("Name",""))
			if int(r.get("AttackTypeID",0)) != int(packet.get("source_attack_type",0)) or bool(r.get("BySpellAttack",false)) != bool(packet.by_spell) or int(r.get("InvokeOptionTypeID",0)) != 11: continue
			if int(r.get("MaterialAmount",0)) != 0 or int(r.get("SuccessedInvokeOptionID",0)) != 0: continue
			if service.world.original_skills != null and service.world.original_skills.original_procs.ignores_counter(int(r.ID)): continue
			var chance: float = clampf(float(invoke.edge.bonus.Value)/1000000.0,0,1)
			if service.world.rng.randf() >= chance: continue
			if service.world.original_skills != null and service.world.original_skills.gunner.ignores_counter(actor,int(r.ID),packet): continue
			var skills: Variant = service.world.get("original_skills")
			if skills != null and skills.counter_avoided(int(r.ID)): return reduced
			# Formula order/rounding is explicitly host policy, raw parameters retained.
			reduced = maxi(0,int(float(reduced)*(1.0-clampf(float(r.Param2)/1000000.0,0,1))))
			var reflection: int = maxi(0,int(float(amount)*float(r.Param1)/1000000.0*reaction_scale*(skills.counter_damage_left() if skills != null else 1.0)))
			var generation: int = int(service.world.combat_generation)
			reaction_depth += 1
			if reflection > 0: service.world.apply_patch523_secondary_damage(reflection,"카운터 반사")
			reaction_depth -= 1
			if generation != int(service.world.combat_generation): return 0
			last_event = {"kind":"environment_counter","attribute":binding.attribute.ID,"invoke":r.ID,"by_spell":packet.by_spell,"channel":packet.channel,"reflected":reflection,"remaining_damage":reduced,"formula_origin":"TWILIGHT configurable interpretation"}
			return reduced # one exact branch, never sum the ten alternatives
	return reduced

func tick_environment(delta: float = .25) -> void:
	for key: int in actor_buffs.keys():
		var remaining: Array = []
		for entry: Dictionary in actor_buffs[key]:
			entry.remaining -= maxf(0,delta)
			var actor: Node = entry.actor.get_ref()
			if enabled and service.host_enabled and is_instance_valid(actor) and not bool(actor.dead) and actor.life_id == int(entry.life) and service.world.combat_generation == int(entry.generation) and float(entry.remaining) > 0: remaining.append(entry)
		if remaining.is_empty(): actor_buffs.erase(key)
		else: actor_buffs[key] = remaining
	environment_clock -= maxf(0,delta)
	if environment_clock > 0: return
	environment_clock = .25
	active.clear()
	if service != null and service.host_enabled: _counter_area() # Read on entering the floor, not at the first hit.
	if not environment_enabled or not service.host_enabled: return
	var root: Variant = service.world.get("monsters_root")
	if not is_instance_valid(root): return
	for actor: Node in root.get_children():
		if actor.get("dead") == null or bool(actor.get("dead")): continue
		if suppressed.has(actor.get_instance_id()):
			var state: Dictionary = suppressed[actor.get_instance_id()]
			var held: Dictionary = state.ids if int(state.life) == int(actor.life_id) and int(state.generation) == int(service.world.combat_generation) else {}
			suppressed.erase(actor.get_instance_id())
			var still_inside: Array = bindings(actor)
			var remaining: Dictionary = {}
			for binding: Dictionary in still_inside:
				if held.has(int(binding.attribute.ID)): remaining[int(binding.attribute.ID)] = true
			if not remaining.is_empty(): suppressed[actor.get_instance_id()] = {"ids":remaining,"life":actor.life_id,"generation":service.world.combat_generation}
		var found: Array = bindings(actor)
		if not found.is_empty(): active[actor.get_instance_id()] = {"actor":weakref(actor),"bindings":found}
