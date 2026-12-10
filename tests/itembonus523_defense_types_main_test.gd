extends SceneTree
## Original 523 equipment defense ItemBonus rows (docs/ITEMBONUS523_UNSUPPORTED.md)
## on actual Main with the original pack: physical grant -> equip -> stat ->
## the incoming-hit calculation uses it -> save -> reload -> unequip.
##
## 1. Newly wired rows the native projection left unhandled
##    (scripts/loot/equipment_original_defense523.gd):
##    - RangeDamageReduction (Value, UIUnit Denominator 0): 신념의 가더 #185343
##      reduces incoming ranged hits by 5, melee hits unchanged.
##    - PVPDamageReductionPercent (Percentage, UIUnit Denominator 10000):
##      에이르의 구원 #253282 50000 -> PvP damage reduction 5%, only against a
##      player combatant (AI user), monster hits unchanged.
## 2. Quest gear 2802 암령의 장갑 (각인) / 9091 수호의 가더 (각인), held by the
##    quest equipment owner because of their ElementalResistance (Earth 40000 ->
##    4%), SpecialResistance (Stun 50000 -> 5%), DamageReduction (1) and
##    RegenMP rows: the owner's row check now accepts them with the native
##    projection's own values; the worn records give earth resistance against
##    an earth hit, stun resistance in the status roll and flat damage
##    reduction against a physical hit. Unmapped targets (Ice, Lapidification)
##    still hold an item.
## Without the original definition ZIP only the static rules are checked.
const DEF = preload("res://scripts/loot/equipment_original_defense523.gd")
const QUEST = preload("res://scripts/quests/quest_equipment523.gd")
const P = preload("res://scripts/loot/current523_native_item_projection.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const RANGE_GUARD := 185343
const PVP_GUARD := 253282
const EARTH_GLOVES := 2802
const STUN_GUARD := 9091
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var combat_point: Vector2 = Vector2.INF

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("ITEMBONUS523_DEFENSE_FAIL: ", label)
	return condition

func _initialize() -> void: call_deferred("run")

func rules() -> void:
	check(DEF.TYPES.RangeDamageReduction==["ranged_damage_reduction","Value"] and DEF.TYPES.PVPDamageReductionPercent==["pvp_damage_reduction_pct","Percentage"], "RangeDamageReduction / PVPDamageReductionPercent keys and units")
	for name: String in DEF.TYPES: check(not P.TYPED.has(name) and not P.FLAT.has(name), name+" is not in the baked projection")
	check(DEF.values_of({"source_unhandled_bonuses":[{"bonus_type":"RangeDamageReduction","item_bonus_id":1,"bonus_id":1}]}).is_empty(), "a non-native record reads nothing")
	check(DEF.values_from([{"bonus_type":"DamageReduction","item_bonus_id":1,"bonus_id":1}]).is_empty(), "other bonus types are not read")

func native(world: Node, id: int) -> Dictionary:
	for candidate: Dictionary in world.catalog_db.get("아이템",[]):
		if candidate.get("source_m_native_item")==true and int(candidate.get("source_item_class_id",0))==id: return candidate
	return {}

func fresh_grant(world: Node, id: int) -> String:
	world.equipped_items.clear(); world._invalidate_equipment_static()
	world.inventory = {}; world.item_instances = {}
	var staged: Dictionary = INVENTORY.stage(world,[{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok",false) and world._save_game(true,staged.overrides)==OK, "physical grant of #%d: %s" % [id,str(staged.get("error",""))]): return ""
	world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
	var physical: String = ""
	for key: String in world.item_instances: physical = key
	return physical

func equip(world: Node, id: int, physical: String) -> bool:
	var record: Dictionary = world.item_instances[physical].record
	var classes: Array = P.FIELDS.field_view(record,"source_class_names",[])
	if not classes.is_empty() and not classes.has(world.job_class): world.job_class = str(classes[0])
	world._equip_or_acquire_item(record,false,physical)
	world._invalidate_equipment_static()
	return check(world._is_instance_equipped(physical), "#%d equips (job %s)" % [id,world.job_class])

func find_combat_point(world: Node) -> void:
	var safe: Vector2 = world.player.global_position
	combat_point = safe
	if world.field_map == null: return
	var seeded := RandomNumberGenerator.new(); seeded.seed = 802891
	# The start point is in the original Giran village, a safe zone
	# (TerritoriesVillage 1367, about 5 km across): widen the ring until the
	# fixture stands outside it.
	for reach: float in [1800.0, 4000.0, 8000.0]:
		for attempt: int in range(128):
			var candidate: Vector2 = world.field_map.random_landing(seeded,safe,600,reach)
			if world.field_map.point_clear(candidate,4) and not world.field_map.is_safe(candidate) and not world.field_map.is_safe(candidate+Vector2(24,0)): combat_point = candidate; break
		if combat_point != safe: break
	check(combat_point!=safe, "incoming fixture is outside the safe zone")

## HP lost from one landed monster hit (no critical, sure hit) of `kind`.
func incoming(world: Node, kind: String, element: String, player_combatant: bool, damage: int = 1000) -> int:
	var target: TwilightMonster = load("res://scenes/Monster.tscn").instantiate()
	world.monsters_root.add_child(target)
	target.setup({"name":"원본 방어 검증 대상","hp":10000,"lv":1,"atk":0},world.player,world,null)
	target.set_physics_process(false)
	target.global_position = combat_point
	target.set_meta("is_player_combatant",player_combatant)
	world.player.global_position = combat_point+Vector2(24,0)
	target.melee_accuracy = 999999; target.ranged_accuracy = 999999; target.magic_accuracy = 999999
	target.melee_critical_rate = 0; target.ranged_critical_rate = 0; target.magic_critical_rate = 0
	target.attack_element = element
	if world.max_hp < 100000:
		world.max_hp = 100000; world._invalidate_equipment_static()
	world.hp = world._effective_max_hp(); var initial: int = world.hp
	world.rng.seed = 424242
	world._on_player_hit(target,damage,kind)
	var loss: int = initial-world.hp
	world.hp = initial
	target.queue_free()
	return loss

func memo_key(id: int) -> String:
	return "%s|%d" % [str(SOURCE.verified_key()),id]

## Loss with the item's runtime rows hidden (its other effects stay worn).
func incoming_hidden(world: Node, id: int, kind: String, player_combatant: bool) -> int:
	var saved: Dictionary = DEF._memo.duplicate()
	DEF._memo[memo_key(id)] = {}
	world._invalidate_equipment_static()
	var loss: int = incoming(world,kind,"physical",player_combatant)
	DEF._memo = saved
	world._invalidate_equipment_static()
	return loss

func save_reload(world: Node, physical: String) -> void:
	check(world._save_game(true)==OK, "save with %s equipped" % physical)
	world.equipped_items.clear(); world._invalidate_equipment_static()
	world._load_game(true)
	await process_frame
	world._invalidate_equipment_static()

func range_guard(world: Node) -> void:
	var record: Dictionary = native(world,RANGE_GUARD)
	if not check(not record.is_empty(), "#%d is a registered native item" % RANGE_GUARD): return
	check(DEF.values_of(record)=={"ranged_damage_reduction":5.0}, "#%d original row reads ranged damage reduction 5 (%s)" % [RANGE_GUARD,JSON.stringify(DEF.values_of(record))])
	var physical: String = fresh_grant(world,RANGE_GUARD)
	if physical.is_empty(): return
	var before: float = world._equipment_original_defense_sum("ranged_damage_reduction")
	if not equip(world,RANGE_GUARD,physical): return
	var after: float = world._equipment_original_defense_sum("ranged_damage_reduction")
	check(before==0.0 and after==5.0, "#%d equipped: ranged damage reduction %.0f -> %.0f" % [RANGE_GUARD,before,after])
	var ranged: int = incoming(world,"ranged","physical",false)
	var ranged_hidden: int = incoming_hidden(world,RANGE_GUARD,"ranged",false)
	var melee: int = incoming(world,"melee","physical",false)
	var melee_hidden: int = incoming_hidden(world,RANGE_GUARD,"melee",false)
	check(ranged>0 and ranged_hidden-ranged==5, "#%d: a ranged hit loses 5 less HP (%d vs %d without the row)" % [RANGE_GUARD,ranged,ranged_hidden])
	check(melee>0 and melee==melee_hidden, "#%d: a melee hit is unchanged (%d / %d)" % [RANGE_GUARD,melee,melee_hidden])
	await save_reload(world,physical)
	var reloaded: float = world._equipment_original_defense_sum("ranged_damage_reduction")
	check(world._is_instance_equipped(physical) and reloaded==5.0 and incoming(world,"ranged","physical",false)==ranged, "#%d keeps ranged damage reduction 5 after reload" % RANGE_GUARD)
	world.equipped_items.clear(); world._invalidate_equipment_static()
	check(world._equipment_original_defense_sum("ranged_damage_reduction")==0.0, "#%d unequipped: back to 0" % RANGE_GUARD)
	evidence["range_guard"] = {"ranged":ranged,"ranged_without_row":ranged_hidden,"melee":melee}

func pvp_guard(world: Node) -> void:
	var record: Dictionary = native(world,PVP_GUARD)
	if not check(not record.is_empty(), "#%d is a registered native item" % PVP_GUARD): return
	check(DEF.values_of(record)=={"pvp_damage_reduction_pct":5.0}, "#%d original row reads PvP damage reduction 5%% (%s)" % [PVP_GUARD,JSON.stringify(DEF.values_of(record))])
	var physical: String = fresh_grant(world,PVP_GUARD)
	if physical.is_empty(): return
	var stat_before: float = world._pvp_stat("pvp_damage_reduction_pct")
	var pve_before: float = world._pve_reduction_percent("melee",false)
	if not equip(world,PVP_GUARD,physical): return
	var stat_after: float = world._pvp_stat("pvp_damage_reduction_pct")
	check(is_equal_approx(stat_after-stat_before,5.0), "#%d equipped: PvP damage reduction %+.1f%% (%.1f -> %.1f)" % [PVP_GUARD,stat_after-stat_before,stat_before,stat_after])
	check(is_equal_approx(world._pve_reduction_percent("melee",false),pve_before), "#%d does not change monster (PvE) reduction" % PVP_GUARD)
	var pvp: int = incoming(world,"melee","physical",true)
	var pvp_hidden: int = incoming_hidden(world,PVP_GUARD,"melee",true)
	var pve: int = incoming(world,"melee","physical",false)
	var pve_hidden: int = incoming_hidden(world,PVP_GUARD,"melee",false)
	check(pvp>0 and pvp<pvp_hidden, "#%d: a player combatant's hit is reduced (%d vs %d without the row)" % [PVP_GUARD,pvp,pvp_hidden])
	check(pve>0 and pve==pve_hidden, "#%d: a monster hit is unchanged (%d / %d)" % [PVP_GUARD,pve,pve_hidden])
	await save_reload(world,physical)
	check(world._is_instance_equipped(physical) and is_equal_approx(world._pvp_stat("pvp_damage_reduction_pct"),stat_after) and incoming(world,"melee","physical",true)==pvp, "#%d keeps PvP damage reduction after reload" % PVP_GUARD)
	world.equipped_items.clear(); world._invalidate_equipment_static()
	check(is_equal_approx(world._pvp_stat("pvp_damage_reduction_pct"),stat_before), "#%d unequipped: PvP damage reduction back to %.1f" % [PVP_GUARD,stat_before])
	evidence["pvp_guard"] = {"pvp":pvp,"pvp_without_row":pvp_hidden,"pve":pve}

func quest_rows(world: Node) -> void:
	for id: int in QUEST.IDS+[226318]:
		var definition: Dictionary = D.definition_id(str(id))
		if not check(not definition.is_empty(), "quest gear #%d has an original definition" % id): continue
		var record: Dictionary = D.variant_item(definition.native_record,1)
		check(QUEST.effects_supported(id,definition,record), "quest gear #%d: every original row has an owner and matches the record" % id)
	for id: int in [515,44812]:
		var definition: Dictionary = D.definition_id(str(id))
		check(not definition.is_empty() and not QUEST.effects_supported(id,definition,D.variant_item(definition.native_record,1)), "#%d (SpecialResistance with an unmapped status) stays held" % id)
	var owner: RefCounted = world.quest_item_provider.equipment_owner
	if owner.data.is_empty():
		evidence["quest_profile"] = "quest equipment owner has no rules input on this base (applied by PR #1498)"
	else:
		for id: int in [EARTH_GLOVES,STUN_GUARD]:
			check(not owner.profile(id,1).is_empty(), "quest equipment profile of #%d is applied" % id)

func earth_gloves(world: Node) -> void:
	var record: Dictionary = native(world,EARTH_GLOVES)
	if not check(not record.is_empty(), "#%d is a registered native item" % EARTH_GLOVES): return
	check(int(record.get("element_resist_earth",0))==4 and int(record.get("strFlat",0))==1, "#%d record: earth resistance 4, STR 1" % EARTH_GLOVES)
	var physical: String = fresh_grant(world,EARTH_GLOVES)
	if physical.is_empty(): return
	var resist_before: float = world._player_element_resistance("earth")
	var earth_before: int = incoming(world,"melee","earth",false)
	var plain_before: int = incoming(world,"melee","physical",false)
	if not equip(world,EARTH_GLOVES,physical): return
	var resist_after: float = world._player_element_resistance("earth")
	var earth_after: int = incoming(world,"melee","earth",false)
	var plain_after: int = incoming(world,"melee","physical",false)
	check(is_equal_approx(resist_after-resist_before,4.0) and is_equal_approx(world._player_element_resistance("fire"),0.0), "#%d equipped: earth resistance %+.1f, other elements unchanged" % [EARTH_GLOVES,resist_after-resist_before])
	check(earth_after>0 and earth_after<earth_before and plain_after==plain_before, "#%d: an earth hit is reduced (%d -> %d), a physical hit unchanged (%d / %d)" % [EARTH_GLOVES,earth_before,earth_after,plain_before,plain_after])
	await save_reload(world,physical)
	check(world._is_instance_equipped(physical) and is_equal_approx(world._player_element_resistance("earth"),resist_after) and incoming(world,"melee","earth",false)==earth_after, "#%d keeps earth resistance after reload" % EARTH_GLOVES)
	world.equipped_items.clear(); world._invalidate_equipment_static()
	check(is_equal_approx(world._player_element_resistance("earth"),resist_before), "#%d unequipped: earth resistance back" % EARTH_GLOVES)
	evidence["earth_gloves"] = {"earth_hit":[earth_before,earth_after],"physical_hit":[plain_before,plain_after],"earth_resistance":[resist_before,resist_after]}

func stun_guard(world: Node) -> void:
	var record: Dictionary = native(world,STUN_GUARD)
	if not check(not record.is_empty(), "#%d is a registered native item" % STUN_GUARD): return
	check(int(record.get("stun_resistance",0))==5 and int(record.get("damage_reduction",0))==1 and int(record.get("def",0))==1, "#%d record: stun resistance 5, damage reduction 1, AC 1" % STUN_GUARD)
	var physical: String = fresh_grant(world,STUN_GUARD)
	if physical.is_empty(): return
	var stun_before: int = world._stun_resistance_stat()
	var reduction_before: int = world._damage_reduction_stat()
	var hit_before: int = incoming(world,"melee","physical",false)
	if not equip(world,STUN_GUARD,physical): return
	var stun_after: int = world._stun_resistance_stat()
	var reduction_after: int = world._damage_reduction_stat()
	var hit_after: int = incoming(world,"melee","physical",false)
	check(stun_after-stun_before==5 and reduction_after-reduction_before==1, "#%d equipped: stun resistance %+d, damage reduction %+d" % [STUN_GUARD,stun_after-stun_before,reduction_after-reduction_before])
	var chance_before: float = world._status_effect_chance(50,int(world.level),stun_before,int(world.level))
	var chance_after: float = world._status_effect_chance(50,int(world.level),world._stun_resistance_stat(),int(world.level))
	check(is_equal_approx(chance_before-chance_after,0.05), "#%d: a monster stun roll drops %.2f -> %.2f" % [STUN_GUARD,chance_before,chance_after])
	check(hit_after>0 and hit_after<=hit_before-1, "#%d: a physical hit is reduced (%d -> %d)" % [STUN_GUARD,hit_before,hit_after])
	await save_reload(world,physical)
	check(world._is_instance_equipped(physical) and world._stun_resistance_stat()==stun_after and world._damage_reduction_stat()==reduction_after, "#%d keeps stun resistance and damage reduction after reload" % STUN_GUARD)
	world.equipped_items.clear(); world._invalidate_equipment_static()
	check(world._stun_resistance_stat()==stun_before and world._damage_reduction_stat()==reduction_before, "#%d unequipped: back to %d / %d" % [STUN_GUARD,stun_before,reduction_before])
	evidence["stun_guard"] = {"stun":[stun_before,stun_after],"reduction":[reduction_before,reduction_after],"hit":[hit_before,hit_after]}

## User decision (2026-12-10): Ice/Lapidification/Sleep/Dark resistance is
## recorded and shown now; the statuses come after the game pack ships.
## [item, stat key, status]: 44812 마요 얼음 부츠 (Ice), 515 메두사 방패
## (Lapidification, read from its row only: not every class wears a shield),
## 658 심연의 반지 (Sleep), 215472 나그바스의 투구 (Dark).
const SPECIAL_ITEMS := [[44812,"ice_resistance",true],[515,"stone_resistance",false],[658,"sleep_resistance",true],[215472,"dark_resistance",true]]
func special_resistances(world: Node) -> void:
	for spec: Array in SPECIAL_ITEMS:
		var id: int = int(spec[0]); var key: String = str(spec[1])
		var record: Dictionary = native(world,id)
		if not check(not record.is_empty(), "#%d is a registered native item" % id): continue
		var amount: float = float(DEF.values_of(record).get(key,0.0))
		evidence["special_%d" % id] = {"key":key,"value":amount,"values":DEF.values_of(record)}
		check(amount>0.0 and amount==floorf(amount), "#%d original SpecialResistance row reads %s %.1f (%s)" % [id,key,amount,JSON.stringify(DEF.values_of(record))])
		if not bool(spec[2]): continue
		var physical: String = fresh_grant(world,id)
		if physical.is_empty(): continue
		check(int(world._character_stats_snapshot().get(key,-1))==0, "#%d before equipping: %s 0" % [id,key])
		if not equip(world,id,physical): continue
		check(int(world._character_stats_snapshot().get(key,-1))==int(amount), "#%d equipped: the character sheet shows %s %d" % [id,key,int(amount)])
		await save_reload(world,physical)
		check(world._is_instance_equipped(physical) and int(world._character_stats_snapshot().get(key,-1))==int(amount), "#%d keeps %s %d after reload" % [id,key,int(amount)])
		world.equipped_items.clear(); world._invalidate_equipment_static()
		check(int(world._character_stats_snapshot().get(key,-1))==0, "#%d unequipped: %s back to 0" % [id,key])

func runtime() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false)
	world._clear_monsters(); world._clear_drops()
	find_combat_point(world)
	quest_rows(world)
	await range_guard(world)
	await pvp_guard(world)
	await earth_gloves(world)
	await stun_guard(world)
	await special_resistances(world)
	world.queue_free()
	await process_frame

func run() -> void:
	rules()
	if not SOURCE.not_installed(): await runtime()
	print("ITEMBONUS523_DEFENSE_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "original equipment defense rows on actual Main")))
	quit(0 if failures.is_empty() else 1)
