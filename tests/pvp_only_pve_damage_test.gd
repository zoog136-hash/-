extends SceneTree
const PRESENCE = preload("res://tests/pack_presence.gd")
const ITEM_OPTIONS = preload("res://scripts/item_options.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
## User decision 2026-12-07: original PvP numbers are PvP-only. They reach AI
## users (player combatants), never monsters. The published startup models keep
## the earlier PvP -> PvE projection in the equipment rules' bound input and the
## clan horn spec; the actual Main must still read them PvP-only after boot.
##   godot --headless --path <repo> --script res://tests/pvp_only_pve_damage_test.gd
const QA = preload("res://tests/qa_class_selection.gd")
const PROJECTION = preload("res://scripts/loot/current523_native_item_projection.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("PVP_ONLY_PVE_DAMAGE_FAIL: " + label)

## Original ItemEnchantBonus PVPDamageReduction / PVP*AdditionDamage rows of a
## worn accessory's rank (patch523_enchantment_projection EXTRA -> pvp_*
## rank extras, merged into the worn record): AI-user hits only, never PvE.
func enchant_pvp_rows(world: TwilightWorld) -> void:
	var found: Dictionary = {}
	for entry: Variant in world.catalog_db.get("아이템", []):
		if not entry is Dictionary or entry.get("source_m_native_item") != true or world._enhancement_kind_for_record(entry) != "accessory": continue
		var prepared: Dictionary = world.PATCH523_ENHANCE.prepare(world.patch523_equipment, entry, 1)
		for rank: Variant in prepared.get("enhancement_extra_options", {}):
			var row: Dictionary = prepared.enhancement_extra_options[rank]
			if float(row.get("pvp_damage_reduction", 0)) > 0.0 or float(row.get("pvp_melee_damage", 0)) > 0.0:
				found = {"record":entry, "rank":int(str(rank)), "row":row}
				break
		if not found.is_empty(): break
	if found.is_empty():
		print("VALIDATION_SCOPE no original accessory has a PvP ItemEnchantBonus row (PVPDamageReduction / PVPMeleeAdditionDamage) in the compiled rules")
		return
	var record: Dictionary = found.record
	var rank: int = found.rank
	var row: Dictionary = found.row
	evidence["enchant_pvp_item"] = [str(record.get("name", "")), rank, row]
	var slot: String = str(world._equipment_slot_base(record))
	slot = {"ring":"ring1", "earring":"earring1", "seal":"seal1"}.get(slot, slot)
	var uid: String = "pvp_enchant_fixture"
	var worn: Dictionary = record.duplicate(true)
	worn["slot"] = slot
	worn["instance_id"] = uid
	world.item_instances[uid] = {"name":str(record.name), "record":record.duplicate(true), "sourceId":str(record.sourceId), "level":rank, "element":"", "element_level":0, "bless_state":"normal"}
	var pvp_reduction_before: float = world._pvp_stat("pvp_damage_reduction")
	var outgoing_before: int = world._pvp_outgoing_bonus("melee")
	var pve_reduction_before: float = world._equipment_inven_sum("pve_damage_reduction")
	var pve_melee_before: float = world._equipment_inven_sum("pve_melee_damage")
	world.equipped_items = {slot:worn}
	world._invalidate_equipment_static()
	var pvp_reduction: int = int(row.get("pvp_damage_reduction", 0))
	var pvp_melee: int = int(row.get("pvp_melee_damage", 0))
	check(int(world._pvp_stat("pvp_damage_reduction") - pvp_reduction_before) >= pvp_reduction, "+%d %s: PvP enchant reduction %d counts against AI users" % [rank, str(record.name), pvp_reduction])
	check(world._pvp_outgoing_bonus("melee") - outgoing_before >= pvp_melee, "+%d %s: PvP enchant melee damage %d adds against AI users" % [rank, str(record.name), pvp_melee])
	check(int(world._equipment_inven_sum("pve_damage_reduction") - pve_reduction_before) == int(row.get("pve_damage_reduction", 0)) + int(NATIVE_FIELDS.field_view(record, "pve_damage_reduction", 0)), "+%d %s: PvP enchant reduction never adds to PvE reduction" % [rank, str(record.name)])
	check(int(world._equipment_inven_sum("pve_melee_damage") - pve_melee_before) == int(row.get("pve_melee_damage", 0)) + int(NATIVE_FIELDS.field_view(record, "pve_melee_damage", 0)), "+%d %s: PvP enchant melee damage never adds to monster damage" % [rank, str(record.name)])
	world.equipped_items = {}
	world.item_instances.erase(uid)
	world._invalidate_equipment_static()

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	horn_spec()
	await main_world()
	print("PVP_ONLY_PVE_DAMAGE_RESULT " + JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence}))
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
		# Original ItemBonus PVPDamageReduction / PVPMeleeAdditionDamage project
		# to pvp_damage_reduction / pvp_melee_damage on the 523 item record
		# (current523_native_item_projection.FLAT). Wear one such item at a
		# time: the PvP stat rises by exactly its PvP field, the PvE sums only
		# by its own PvE fields.
		for pair: Array in [["pvp_damage_reduction", "pve_damage_reduction"], ["pvp_melee_damage", "pve_melee_damage"]]:
			var pvp_key: String = pair[0]
			var item: Dictionary = {}
			var holders: int = 0
			for entry: Variant in world.catalog_db.get("아이템", []):
				if not entry is Dictionary or entry.get("source_m_native_item") != true or str(entry.get("slot", "")) in ["", "material", "consumable", "currency"]: continue
				if float(NATIVE_FIELDS.field_view(entry, pvp_key, 0)) > 0.0:
					holders += 1
					if item.is_empty(): item = entry
			evidence[pvp_key + "_holders"] = holders
			if item.is_empty():
				print("VALIDATION_SCOPE no original 523 wearable carries %s (ItemBonus %s): worn-gear part has no original basis; checked above through an item buff" % [pvp_key, "PVPDamageReduction" if pvp_key == "pvp_damage_reduction" else "PVPMeleeAdditionDamage"])
				continue
			evidence[pvp_key + "_item"] = str(item.get("name", ""))
			var slot: String = str(item.slot)
			var pvp_before: float = world._pvp_stat(pvp_key)
			var pve_before: float = world._equipment_inven_sum(pair[1])
			var outgoing_before: int = world._pvp_outgoing_bonus("melee")
			# Worn as the full original record (source_m_native_item, ItemClass
			# ID, display name): _source_catalog_record re-reads the live catalog
			# entry by sourceId, the one the bound-input PvP undo restored. A bare
			# {name, sourceId} entry resolves to itself and carries no option.
			var worn: Dictionary = item.duplicate(true)
			worn["slot"] = slot
			world.equipped_items = {slot:worn}
			world._invalidate_equipment_static()
			var pvp_value: int = int(NATIVE_FIELDS.field_view(item, pvp_key, 0))
			if pvp_key == "pvp_damage_reduction":
				check(int(world._pvp_stat(pvp_key) - pvp_before) == pvp_value, "worn %s: PvP reduction %d counts against AI users" % [str(item.name), pvp_value])
				check(int(world._equipment_inven_sum(pair[1]) - pve_before) == int(NATIVE_FIELDS.field_view(item, pair[1], 0)), "worn %s: PvP reduction never adds to PvE reduction" % str(item.name))
			else:
				check(world._pvp_outgoing_bonus("melee") - outgoing_before == pvp_value, "worn %s: PvP melee damage %d adds against AI users" % [str(item.name), pvp_value])
				check(world._equipment_additional_damage("melee") == melee_base + ITEM_OPTIONS.additional_damage(item, "melee"), "worn %s: PvP melee damage never adds to monster damage" % str(item.name))
			world.equipped_items = {}
			world._invalidate_equipment_static()
		enchant_pvp_rows(world)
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
