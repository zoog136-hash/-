extends SceneTree
## 소지 효과 (ItemBonus.IsPossession): carried original items add their plain
## numeric rows through the existing item-buff sums (item_possession523
## carried_totals, TWILIGHT approximation: bag only, once per ItemClass,
## different items add up). Without the original definition ZIP only the
## static rules are checked.
const POSSESSION = preload("res://scripts/loot/item_possession523.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const INVENTORY = preload("res://scripts/loot/patch523_item_inventory.gd")
const QA = preload("res://tests/qa_class_selection.gd")
## 정복자의 서클릿: Stun resistance 5, DamageReduction 5, HP 1000, melee/ranged
## damage 5, SP 5, melee/ranged hit 10, magic hit 5.
const CONQUEROR := 196231
const CONQUEROR_ROWS := {"stun_resistance":5,"damage_reduction":5,"hp_flat":1000,"melee_damage":5,"ranged_damage":5,"sp":5,"melee_accuracy":10,"ranged_accuracy":10,"magic_accuracy":5}
## 발록의 가호 (Live): PVE 대미지 리덕션 +2. 헌신의 성배: melee/ranged/magic damage +1, EXP +4%.
const BALROG := 216182
const DEVOTION := 338458
## 불멸의 가호(1단): PvP reduction +5 (PvP-only, AI users).
const IMMORTAL := 200723
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("ITEM_POSSESSION_CARRY523_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func rules() -> void:
	check(POSSESSION.plain_key_id("정복자의 서클릿 · 원본#196231") == 196231 and POSSESSION.plain_key_id("물약") == 0 and POSSESSION.plain_key_id("x · 원본#-3") == 0, "plain bag keys name their ItemClass")
	check(not POSSESSION.CARRY.has("IgnoreNoTeleport") and not POSSESSION.CARRY.has("PossessionBuffCardID"), "teleport and buff-card carry rows have their own (or no) owners")
	var owner := POSSESSION.new()
	check(owner.carried_totals().is_empty() and owner.buff_value("melee_damage") == 0, "no world: nothing carried")

func grant(world: Node, ids: Array) -> bool:
	world.equipped_items.clear(); world._invalidate_equipment_static()
	world.inventory = {}; world.item_instances = {}
	if ids.is_empty():
		world.item_possession523.refresh_carried()
		return true
	var lines: Array = []
	for id: int in ids: lines.append({"item_class_id":id,"amount":1,"bless_raw":1,"enchant":0})
	var staged: Dictionary = INVENTORY.stage(world,lines,{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
	if not check(staged.get("ok",false), "physical grant of %s: %s" % [str(ids),str(staged.get("error",""))]): return false
	world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
	world.item_possession523.refresh_carried()
	return true

func stats(world: Node) -> Dictionary:
	world._invalidate_equipment_static()
	return {"max_hp":world._effective_max_hp(),"melee":world._catalog_damage_bonus("melee"),"magic":world._catalog_damage_bonus("magic"),"xp":world._experience_multiplier(),"pvp_reduction":world._pvp_stat("pvp_damage_reduction"),"pve_reduction":world._active_item_buff_total("pve_damage_reduction"),"melee_dmg_buff":world._active_item_buff_total("melee_damage"),"stun":world._active_item_buff_total("stun_resistance")}

func runtime() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world), "actual Main map entry")
	world.field_population.set_process(false); world.player.set_physics_process(false)
	world._clear_monsters(); world._clear_drops()
	check(POSSESSION.carry_rows(CONQUEROR) == CONQUEROR_ROWS, "정복자의 서클릿 original carry rows (%s)" % JSON.stringify(POSSESSION.carry_rows(CONQUEROR)))
	check(POSSESSION.carry_rows(BALROG) == {"pve_damage_reduction":2}, "발록의 가호: PVE 대미지 리덕션 +2")
	check(POSSESSION.carry_rows(DEVOTION) == {"melee_damage":1,"ranged_damage":1,"magic_damage":1,"xp":4}, "헌신의 성배: damage +1 each, EXP +4%% (%s)" % JSON.stringify(POSSESSION.carry_rows(DEVOTION)))
	check(POSSESSION.carry_rows(IMMORTAL) == {"pvp_damage_reduction":5}, "불멸의 가호(1단): PvP reduction +5")
	check(POSSESSION.carry_rows(122424).is_empty(), "지배 부적 has no plain numeric carry row (its own owner)")
	if not grant(world, []): return
	var empty: Dictionary = stats(world)
	if not grant(world, [CONQUEROR]): return
	var conqueror: Dictionary = stats(world)
	check(world.item_possession523.carried_classes == [CONQUEROR], "the carried circlet is counted (%s)" % str(world.item_possession523.carried_classes))
	check(conqueror.max_hp - empty.max_hp == 1000, "carried circlet: max HP +1000 (%d -> %d)" % [empty.max_hp, conqueror.max_hp])
	check(conqueror.melee_dmg_buff - empty.melee_dmg_buff == 5 and conqueror.stun - empty.stun == 5, "carried circlet: melee damage +5 and stun resistance +5 in the item-buff sums")
	if not grant(world, [CONQUEROR, CONQUEROR, BALROG, DEVOTION, IMMORTAL]): return
	var all_items: Dictionary = stats(world)
	check(all_items.max_hp - empty.max_hp == 1000, "two circlets still count once (HP +%d)" % (all_items.max_hp - empty.max_hp))
	check(all_items.pve_reduction - empty.pve_reduction == 2, "발록의 가호 adds PVE reduction +2")
	check(all_items.magic - empty.magic == 1, "헌신의 성배 adds magic damage +1 (%d -> %d)" % [empty.magic, all_items.magic])
	check(is_equal_approx(all_items.xp - empty.xp, 0.04), "헌신의 성배 adds EXP +4%% (%.4f -> %.4f)" % [empty.xp, all_items.xp])
	check(all_items.pvp_reduction - empty.pvp_reduction == 5.0, "불멸의 가호 adds PvP reduction +5 (read only against AI users)")
	if not grant(world, []): return
	var dropped: Dictionary = stats(world)
	check(dropped == empty, "without the items everything returns (%s)" % JSON.stringify(dropped))
	evidence = {"empty":empty,"conqueror":conqueror,"all":all_items}
	world.queue_free()
	await process_frame

func run() -> void:
	rules()
	if not SOURCE.not_installed(): await runtime()
	print("ITEM_POSSESSION_CARRY523_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "original possession carry on actual Main")))
	quit(0 if failures.is_empty() else 1)
