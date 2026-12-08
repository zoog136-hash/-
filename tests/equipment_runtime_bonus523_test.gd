extends SceneTree
## Original 523 equipment rows resolved at runtime from the baked record's
## source_unhandled_bonuses (the native_item_templates startup model is pinned
## to the published archive, so the projection itself is unchanged).
##
## 1. TargetDamageBonus (NpcGroup, Value): 드래곤 슬레이어 #127793 / (각인)
##    #129653 deal +40 per hit to NpcGroup 11063 "드래곤" members, the same
##    {NpcClassID: amount} rule cards use (source_card_npc_group_damage).
## 2. Equipment CON/WIS/CHA percent (BonusType ConstitutionScale /
## WisdomScale / CharismaScale, Percentage over UIUnit Denominator 10000):
## 로웬델의 망토 #335782 and its engraved #335792 carry STR/CON/WIS/CHA +5%
## each. STR% was projected; CON/WIS/CHA stayed in source_unhandled_bonuses
## and world._effective_attribute_uncached only applied STR/DEX/INT percent.
## They are resolved at runtime (the native_item_templates startup model is
## pinned to the published archive). physical grant -> equip -> effective
## CON/WIS/CHA -> save -> reload -> unequip.
## 3. ElementalCriticalProbability (ElementalResistanceType 1-4) on earrings
##    (수령의 귀걸이 #226892 2%, 파아그리오의 귀걸이 #366498 5%): the element
##    is not distinguished (user decision); the rows add to the one elemental
##    critical chance the flat elemental channels already roll. Without the original definition
## ZIP only the static rules are checked.
const P = preload("res://scripts/loot/current523_native_item_projection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const CLOAKS: Array[int] = [335782,335792]
const SLAYERS: Array[int] = [127793,129653]
const COMBAT = preload("res://scripts/equipment523/combat.gd")
const CRIT_EARRINGS := {226892:2.0,226902:2.0,226912:2.0,226932:2.0,226952:2.0,366438:5.0,366458:5.0,366478:5.0,366498:5.0,366508:5.0}
const DRAGON_NPC: int = 351 # rn turtle dragon, NpcGroup 11063 member
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("EQUIPMENT_RUNTIME_BONUS523_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func rules() -> void:
	check(P.RUNTIME_TYPED.size()==3 and P.RUNTIME_TYPED.ConstitutionScale==["conPercent","Percentage"] and P.RUNTIME_TYPED.WisdomScale==["wisPercent","Percentage"] and P.RUNTIME_TYPED.CharismaScale==["chaPercent","Percentage"], "CON/WIS/CHA scale rows map to con/wis/chaPercent")
	for name: String in P.RUNTIME_TYPED: check(not P.TYPED.has(name), name+" is not in the baked TYPED projection")
	check(P.runtime_typed_value({"source_unhandled_bonuses":[{"bonus_type":"ConstitutionScale","item_bonus_id":1,"bonus_id":1}]},"conPercent")==0.0, "a non-native record reads nothing")
	check(P.runtime_typed_fields([{"bonus_type":"StrengthScale","item_bonus_id":1,"bonus_id":1}]).is_empty(), "other bonus types are not read at runtime")
	var rng := RandomNumberGenerator.new(); rng.seed = 1
	check(COMBAT.elemental_extra([{"equipment523_element_flat_fire":10}],{},rng,2.0,0.0,100.0)==20 and COMBAT.elemental_extra([{"equipment523_element_flat_fire":10}],{},rng,2.0,0.0,0.0)==10, "the summed runtime chance feeds the elemental critical roll")
	check(COMBAT.elemental_extra([],{},rng,2.0,0.0,100.0)==0, "no elemental channel: no critical damage from the chance alone")
	check(P.runtime_npc_group_damage({"source_unhandled_bonuses":[{"bonus_type":"TargetDamageBonus","item_bonus_id":1,"bonus_id":1}]}).is_empty(), "a non-native record has no NPC group damage")

func fresh_grant(world: Node, id: int) -> String:
	world.equipped_items.clear(); world._invalidate_equipment_static()
	world.inventory = {}; world.item_instances = {}
	var staged: Dictionary = INVENTORY.stage(world,[{"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok",false) and world._save_game(true,staged.overrides)==OK, "physical grant of #%d: %s" % [id,str(staged.get("error",""))]): return ""
	world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
	var physical: String = ""
	for key: String in world.item_instances: physical = key
	return physical

func attributes(world: Node) -> Dictionary:
	world._invalidate_equipment_static()
	var out: Dictionary = {}
	for stat: String in ["STR","CON","WIS","CHA"]: out[stat] = int(world._effective_attribute(stat))
	return out

func expected(world: Node, without: Dictionary, stat: String) -> int:
	# The same STR/DEX/INT percent rule (patch523 enhancement policy basis and
	# rounding) over the stat's unequipped value plus the cloak's own flat part.
	var base: int = {"STR":world.str_stat,"CON":world.con_stat,"WIS":world.wis_stat,"CHA":world.cha_stat}[stat]
	var settings: Dictionary = world.PATCH523_ENHANCE.policy()
	var total: int = int(without[stat])
	var basis: int = base if settings.get("attribute_percent_basis","")=="base_only" else total
	var increase: float = float(basis)*5.0/100.0
	return total+(int(round(increase)) if settings.get("attribute_percent_rounding","")=="nearest" else int(floor(increase)))

func native(world: Node, id: int) -> Dictionary:
	for candidate: Dictionary in world.catalog_db.get("아이템",[]):
		if candidate.get("source_m_native_item")==true and int(candidate.get("source_item_class_id",0))==id: return candidate
	return {}

func hit_loss(world: Node, npc_id: int) -> int:
	var monster: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(monster)
	monster.setup({"name":"대상","hp":100,"atk":1,"speed":0,"drop":[]},world.player,world,null)
	monster.set_physics_process(false)
	monster.global_position = world.player.global_position
	monster.source_m_npc_id = npc_id
	monster.max_hp = 1000000; monster.hp = 1000000
	world.rng.seed = 523
	world._deal_successful_player_hit(monster,100,false,"melee",true,false,{},false)
	var loss: int = 1000000-int(monster.hp)
	monster.queue_free()
	return loss

func dragon_slayers(world: Node) -> void:
	var group_size: int = 0
	for member: Dictionary in SOURCE.related("NpcClassForNpcGroup","NpcGroupID",11063):
		if int(member.get("ServerLimitSetID",-1))==0: group_size += 1
	for id: int in SLAYERS:
		var record: Dictionary = native(world,id)
		if not check(not record.is_empty(), "#%d is a registered native weapon" % id): continue
		var damage: Dictionary = P.runtime_npc_group_damage(record)
		check(damage.size()==group_size and group_size==74 and int(damage.get(DRAGON_NPC,0))==40 and not damage.has(1), "#%d reads +40 against the 74 드래곤 group members (%d)" % [id,damage.size()])
		var classes: Array = P.FIELDS.field_view(record,"source_class_names",[])
		if not classes.is_empty() and not classes.has(world.job_class): world.job_class = str(classes[0])
		var physical: String = fresh_grant(world,id)
		if physical.is_empty(): continue
		var plain_before: int = hit_loss(world,1)
		var dragon_before: int = hit_loss(world,DRAGON_NPC)
		world._equip_or_acquire_item(world.item_instances[physical].record,false,physical)
		world._invalidate_equipment_static()
		if not check(world._is_instance_equipped(physical), "#%d equips (job %s)" % [id,world.job_class]): continue
		var plain_after: int = hit_loss(world,1)
		var dragon_after: int = hit_loss(world,DRAGON_NPC)
		check(dragon_after-plain_after==40 and dragon_before==plain_before, "#%d: the same hit deals +40 to a 드래곤 member (plain %d, dragon %d; unequipped %d/%d)" % [id,plain_after,dragon_after,plain_before,dragon_before])
		evidence["slayer_%d" % id] = {"plain":plain_after,"dragon":dragon_after,"unequipped":[plain_before,dragon_before]}
		world.equipped_items.clear(); world._invalidate_equipment_static()

func elemental_crit(world: Node) -> void:
	for id: int in CRIT_EARRINGS:
		var record: Dictionary = native(world,id)
		if not check(not record.is_empty(), "#%d is a registered native earring" % id): continue
		var fields: Dictionary = P.runtime_typed_fields(P.FIELDS.field_view(record,"source_unhandled_bonuses",[]))
		check(fields=={"equipment523_element_crit_pct":CRIT_EARRINGS[id]}, "#%d reads one elemental critical +%s%% (%s)" % [id,str(CRIT_EARRINGS[id]),JSON.stringify(fields)])
	for id: int in [226892,366498]:
		var physical: String = fresh_grant(world,id)
		if physical.is_empty(): continue
		var before: float = world._equipment_runtime_typed_sum("equipment523_element_crit_pct")
		world._equip_or_acquire_item(world.item_instances[physical].record,false,physical)
		world._invalidate_equipment_static()
		if not check(world._is_instance_equipped(physical), "#%d equips" % id): continue
		var after: float = world._equipment_runtime_typed_sum("equipment523_element_crit_pct")
		check(before==0.0 and is_equal_approx(after,CRIT_EARRINGS[id]), "#%d equipped: elemental critical %.1f -> %.1f" % [id,before,after])
		world.equipped_items.clear(); world._invalidate_equipment_static()
		check(world._equipment_runtime_typed_sum("equipment523_element_crit_pct")==0.0, "#%d unequipped: back to 0" % id)
		evidence["element_crit_%d" % id] = after

func runtime() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false)
	world._clear_monsters(); world._clear_drops()
	await dragon_slayers(world)
	elemental_crit(world)
	world.con_stat = 20; world.wis_stat = 20; world.cha_stat = 20; world.str_stat = 20
	for id: int in CLOAKS:
		var record: Dictionary = {}
		for candidate: Dictionary in world.catalog_db.get("아이템",[]):
			if candidate.get("source_m_native_item")==true and int(candidate.get("source_item_class_id",0))==id: record = candidate; break
		if not check(not record.is_empty(), "#%d is a registered native item" % id): continue
		var fields: Dictionary = P.runtime_typed_fields(P.FIELDS.field_view(record,"source_unhandled_bonuses",[]))
		check(fields=={"conPercent":5.0,"wisPercent":5.0,"chaPercent":5.0}, "#%d original rows read CON/WIS/CHA +5%% (%s)" % [id,JSON.stringify(fields)])
		check(float(record.get("strPercent",0))==5.0, "#%d STR%% stays projected (+5)" % id)
		var physical: String = fresh_grant(world,id)
		if physical.is_empty(): continue
		var without: Dictionary = attributes(world)
		world._equip_or_acquire_item(world.item_instances[physical].record,false,physical)
		if not check(world._is_instance_equipped(physical), "#%d equips" % id): continue
		var with_item: Dictionary = attributes(world)
		world.equipped_items.clear()
		var flat_only: Dictionary = {}
		# Flat part of the cloak alone: equip again with percent fields hidden.
		world._equip_or_acquire_item(world.item_instances[physical].record,false,physical)
		var saved_memo: Dictionary = P._runtime_typed_memo.duplicate()
		P._runtime_typed_memo.clear()
		P._runtime_typed_memo["%s|%d"%[str(SOURCE.verified_key()),id]] = {}
		flat_only = attributes(world)
		P._runtime_typed_memo = saved_memo
		for stat: String in ["CON","WIS","CHA"]:
			check(with_item[stat]==expected(world,flat_only,stat) and with_item[stat]>flat_only[stat], "#%d %s %d -> %d with +5%% (flat-only %d)" % [id,stat,int(without[stat]),int(with_item[stat]),int(flat_only[stat])])
		check(world._save_game(true)==OK, "save with #%d equipped" % id)
		world.equipped_items.clear(); world._invalidate_equipment_static()
		world._load_game(true)
		await process_frame
		world.con_stat = 20; world.wis_stat = 20; world.cha_stat = 20; world.str_stat = 20
		var reloaded: Dictionary = attributes(world)
		check(world._is_instance_equipped(physical) and reloaded==with_item, "#%d keeps CON/WIS/CHA after reload (%s)" % [id,JSON.stringify(reloaded)])
		world.equipped_items.clear()
		var removed: Dictionary = attributes(world)
		check(removed==without, "#%d unequipped returns to %s" % [id,JSON.stringify(without)])
		evidence[str(id)] = {"without":without,"flat_only":flat_only,"with":with_item}
	world.queue_free()
	await process_frame

func run() -> void:
	rules()
	if not SOURCE.not_installed(): await runtime()
	print("EQUIPMENT_RUNTIME_BONUS523_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "original equipment runtime bonus on actual Main")))
	quit(0 if failures.is_empty() else 1)
