extends SceneTree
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
	check((world.get("_pvp_only_catalog_log") as Array).is_empty(), "the bound-input PvP projection is undone after boot")
	# Bound catalog items: PVP text and pvp_* fields, no PvE amount.
	var helmet: Dictionary = world._source_catalog_record("아이템", {"name":"나그바스의 투구","sourceId":"215472"})
	check(str(helmet.get("sourceId","")) == "215472", "original Nagbas helmet found")
	check(int(helmet.get("pvp_damage_reduction",0)) == 10, "helmet PvP reduction kept PvP-only: " + str(helmet.get("pvp_damage_reduction")))
	check(int(helmet.get("pve_damage_reduction",0)) == 0, "helmet has no PvE reduction from a PvP row: " + str(helmet.get("pve_damage_reduction")))
	check((helmet.get("sourceOptions",[]) as Array).has("PVP 대미지 리덕션 +10"), "helmet keeps the original PvP option text")
	check(not str(helmet.get("desc","")).contains("PVE 대미지 리덕션"), "helmet description is not projected to PvE")
	var shirt: Dictionary = world._source_catalog_record("아이템", {"name":"영웅의 빛나는 완력 티셔츠","sourceId":"152712"})
	check(int(shirt.get("pvp_melee_damage",0)) == 1 and int(shirt.get("pve_melee_damage",0)) == 0, "PvP melee damage stays PvP-only")
	for entry: Variant in world.catalog_db.get("아이템", []):
		if entry is Dictionary and str((entry as Dictionary).get("source","")) == "inven":
			for option: Variant in (entry as Dictionary).get("sourceOptions", []):
				if str(option).begins_with("PVE 대미지 리덕션") and not (entry.get("originalSourceOptions",[]) as Array).has(option):
					check(false, "catalog item option projected to PvE: " + str(entry.get("name","")))
	# Monster (PvE) damage ignores PvP rows; an AI user (PvP) attack reads them.
	world.equipped_items = {}
	world.equipped_catalog = {"변신":{}, "마법인형":{}, "성물":{}}
	world.active_item_buffs = {}
	world._invalidate_equipment_static()
	var pve_base: int = world._pve_damage_after_item_buffs(100)
	var pvp_base: int = world._pve_damage_after_item_buffs(100, 0.0, "", true)
	var melee_base: int = world._equipment_additional_damage("melee")
	world.equipped_items = {"helmet":{"name":"나그바스의 투구","sourceId":"215472","slot":"helmet"},"tshirt":{"name":"영웅의 빛나는 완력 티셔츠","sourceId":"152712","slot":"tshirt"}}
	world._invalidate_equipment_static()
	check(world._pve_damage_after_item_buffs(100) == pve_base, "PvP reduction never reduces monster damage")
	check(world._pve_damage_after_item_buffs(100, 0.0, "", true) == pvp_base - 11, "PvP reduction reduces AI user damage: %d -> %d" % [pvp_base, world._pve_damage_after_item_buffs(100, 0.0, "", true)])
	# The shirt's own "근거리 대미지 +2" applies; its "PVP 근거리 추가 대미지 +1" does not.
	check(world._equipment_additional_damage("melee") == melee_base + 2, "PvP melee damage never adds to monster damage: %d -> %d" % [melee_base, world._equipment_additional_damage("melee")])
	check(world._pvp_outgoing_bonus("melee") == 1, "PvP melee damage adds against AI users")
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
