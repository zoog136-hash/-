extends SceneTree
const PRESENCE = preload("res://tests/pack_presence.gd")
const ITEM_OPTIONS = preload("res://scripts/item_options.gd")
## User decision 2026-12-07: original PvP numbers are PvP-only. They reach AI
## users (player combatants), never monsters. The published startup models keep
## the earlier PvP -> PvE projection in the equipment rules' bound input and the
## clan horn spec; the actual Main must still read them PvP-only after boot.
##   godot --headless --path <repo> --script res://tests/pvp_only_pve_damage_test.gd
const QA = preload("res://tests/qa_class_selection.gd")
const PROJECTION = preload("res://scripts/loot/current523_native_item_projection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("PVP_ONLY_PVE_DAMAGE_FAIL: " + label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	horn_spec()
	await main_world()
	print("PVP_ONLY_PVE_DAMAGE_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func horn_spec() -> void:
	# The clan horn bake keeps the published PvE field; use/display read PvP-only.
	var spec: Dictionary = {"kind":"source_timed_buff","approx_listed_effects":[],"typed_effects":{"xp":20,"pve_damage_reduction_pct":3},
		"source_buff_bonus":[{"bonus":{"Value":30000},"bonus_type":{"Name":"PVPDamageReductionPercent"}},{"bonus":{"Value":200000},"bonus_type":{"Name":"ExperienceAdditionPercent"}}]}
	check(PROJECTION.HORN_PERCENT_FIELDS.get("PVPDamageReductionPercent") == "pve_damage_reduction_pct", "horn bake field stays the published one")
	var typed: Dictionary = PROJECTION.runtime_typed_effects(spec)
	check(typed == {"xp":20,"pvp_damage_reduction_pct":3}, "horn PvP reduction is PvP-only at runtime: " + str(typed))
	check(spec.typed_effects == {"xp":20,"pve_damage_reduction_pct":3}, "baked horn spec is not modified")
	var other: Dictionary = {"kind":"source_timed_buff","typed_effects":{"pve_damage_reduction_pct":3},"source_buff_bonus":spec.source_buff_bonus}
	check(PROJECTION.runtime_typed_effects(other) == {"pve_damage_reduction_pct":3}, "non-horn buffs keep their fields")

func main_world() -> void:
	var world: TwilightWorld = (load("res://Main.tscn") as PackedScene).instantiate() as TwilightWorld
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world), "actual Main class confirmation")
	world.player.set_physics_process(false)
	check(world.get("_pvp_only_catalog_log") == null and not world.has_method("_apply_pvp_only_catalog"), "the Inven PvP -> PvE projection is removed")
	# The Inven catalog (catalog_v19) whose PVP option text this test read is
	# deleted (original 523 only, 2026-12-09): no Inven record is registered.
	for entry: Variant in world.catalog_db.get("아이템", []):
		if entry is Dictionary and str((entry as Dictionary).get("source","")) == "inven":
			check(false, "an Inven catalog record is registered: " + str(entry.get("name","")))
	# Monster (PvE) damage ignores PvP rows; an AI user (PvP) attack reads them.
	world.equipped_items = {}
	world.equipped_catalog = {"변신":{}, "마법인형":{}, "성물":{}}
	world.active_item_buffs = {}
	world._invalidate_equipment_static()
	var pve_base: int = world._pve_damage_after_item_buffs(100)
	var pvp_base: int = world._pve_damage_after_item_buffs(100, 0.0, "", true)
	var melee_base: int = world._equipment_additional_damage("melee")
	# PvP-only typed fields held by an item buff: the same keys world._pvp_stat
	# reads from worn gear, buffs, collections and growth.
	world.active_item_buffs = {"pvp_fixture":{"remaining":60.0, "duration":60.0, "pvp_damage_reduction":11, "pvp_melee_damage":1}}
	world._invalidate_equipment_static()
	check(world._pve_damage_after_item_buffs(100) == pve_base, "PvP reduction never reduces monster damage")
	check(world._pve_damage_after_item_buffs(100, 0.0, "", true) == pvp_base - 11, "PvP reduction reduces AI user damage: %d -> %d" % [pvp_base, world._pve_damage_after_item_buffs(100, 0.0, "", true)])
	check(world._equipment_additional_damage("melee") == melee_base, "PvP melee damage never adds to monster damage: %d -> %d" % [melee_base, world._equipment_additional_damage("melee")])
	check(world._pvp_outgoing_bonus("melee") == 1, "PvP melee damage adds against AI users")
	world.active_item_buffs = {}
	world._invalidate_equipment_static()
	# Worn original gear with PvP rows: only the installed 523 pack has such
	# gear (worn stat fields come from original records only).
	if PRESENCE.definitions():
		var helmet: Dictionary = {}
		var shirt: Dictionary = {}
		for entry: Variant in world.catalog_db.get("아이템", []):
			if not entry is Dictionary or entry.get("source_m_native_item") != true: continue
			if helmet.is_empty() and int(entry.get("pvp_damage_reduction", 0)) > 0 and int(entry.get("pve_damage_reduction", 0)) == 0: helmet = entry
			elif shirt.is_empty() and int(entry.get("pvp_melee_damage", 0)) > 0 and int(entry.get("pve_melee_damage", 0)) == 0 and str(entry.get("slot", "")) != str(helmet.get("slot", "")): shirt = entry
		check(not helmet.is_empty() and not shirt.is_empty(), "original gear with PvP-only reduction and PvP-only melee damage")
		if not helmet.is_empty() and not shirt.is_empty():
			world.equipped_items = {str(helmet.slot):{"name":str(helmet.name),"sourceId":str(helmet.sourceId),"slot":str(helmet.slot)},str(shirt.slot):{"name":str(shirt.name),"sourceId":str(shirt.sourceId),"slot":str(shirt.slot)}}
			world._invalidate_equipment_static()
			var reduction: int = int(helmet.get("pvp_damage_reduction", 0)) + int(shirt.get("pvp_damage_reduction", 0))
			var melee: int = ITEM_OPTIONS.additional_damage(helmet, "melee") + ITEM_OPTIONS.additional_damage(shirt, "melee")
			check(world._pve_damage_after_item_buffs(100) == pve_base, "worn PvP reduction never reduces monster damage")
			check(world._pve_damage_after_item_buffs(100, 0.0, "", true) == maxi(1, pvp_base - reduction), "worn PvP reduction reduces AI user damage by %d" % reduction)
			check(world._equipment_additional_damage("melee") == melee_base + melee, "worn PvP melee damage never adds to monster damage")
			check(world._pvp_outgoing_bonus("melee") == int(helmet.get("pvp_melee_damage", 0)) + int(shirt.get("pvp_melee_damage", 0)), "worn PvP melee damage adds against AI users")
			world.equipped_items = {}
			world._invalidate_equipment_static()
	else:
		print("VALIDATION_SCOPE no original 523 definitions: worn PvP-only gear needs the 523 pack's gear (checked above through an item buff)")
	# A used clan horn buff (runtime PvP-only typed effects) reaches AI users only.
	world.equipped_items = {}
	world._invalidate_equipment_static()
	var buff: Dictionary = PROJECTION.runtime_typed_effects({"approx_listed_effects":[],"typed_effects":{"pve_damage_reduction_pct":50},
		"source_buff_bonus":[{"bonus":{"Value":500000},"bonus_type":{"Name":"PVPDamageReductionPercent"}}]}).duplicate(true)
	buff["remaining"] = 60.0
	world.active_item_buffs = {"horn_fixture":buff}
	world._invalidate_equipment_static()
	check(world._pve_damage_after_item_buffs(100) == pve_base, "horn PvP reduction never reduces monster damage")
	check(world._pve_damage_after_item_buffs(100, 0.0, "", true) < pvp_base, "horn PvP reduction reduces AI user damage")
	world.active_item_buffs = {}
	world.queue_free()
	await process_frame
