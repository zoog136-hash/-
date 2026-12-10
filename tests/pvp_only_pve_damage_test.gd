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
	# The clan horn bakes its PvP reduction under the PvP-only key (no PvE field,
	# no runtime move: the single-player PvP -> PvE rule is removed 2026-12-10).
	check(PROJECTION.HORN_PERCENT_FIELDS.get("PVPDamageReductionPercent") == "pvp_damage_reduction_pct", "horn bake field is PvP-only")
	var spec: Dictionary = {"kind":"source_timed_buff","approx_listed_effects":[],"typed_effects":{"xp":20,"pvp_damage_reduction_pct":3}}
	check(PROJECTION.runtime_typed_effects(spec) == {"xp":20,"pvp_damage_reduction_pct":3}, "horn typed effects are used as baked")

## Every other holder of original PvP rows (user decision 2026-12-10: the
## single-player PvP -> PvE rule is removed): each keeps a PvP-only key that
## monster combat never reads and world._pvp_stat reads against AI users.
func every_source_pvp_only(world: TwilightWorld, pve_base: int, pvp_base: int, melee_base: int) -> void:
	# Item buff described in text ("PVP 대미지 리덕션/감소").
	var described: Dictionary = world._timed_item_buff_from_record({"name":"PvP 시험 버프", "desc":"PVP 대미지 리덕션 +7 · PVP 대미지 감소 +3% · 지속 시간 60초"})
	check(int(described.get("pvp_damage_reduction", 0)) == 7 and int(described.get("pvp_damage_reduction_pct", 0)) == 3 and not described.has("pve_damage_reduction") and not described.has("pve_damage_reduction_pct"), "described PVP buff lines stay PvP-only: " + str(described))
	# Growth totals (symbols, guardians, growth96) under the PvP codes.
	var codes: Dictionary = {"pvp_damage_reduction:flat":9, "pvp_melee_damage:flat":4}
	for code: String in codes: world.growth.totals[code] = float(world.growth.totals.get(code, 0.0)) + float(codes[code])
	world._invalidate_equipment_static()
	check(world._pve_damage_after_item_buffs(100) == pve_base and world._equipment_additional_damage("melee") == melee_base, "growth PvP codes never reach monster combat")
	check(world._pve_damage_after_item_buffs(100, 0.0, "", true) == pvp_base - 9 and world._pvp_outgoing_bonus("melee") == 4, "growth PvP codes apply against AI users")
	for code: String in codes: world.growth.totals[code] = float(world.growth.totals.get(code, 0.0)) - float(codes[code])
	# Relic / skill card PvP reduction increment (브레이브 아머, 썬더 프로텍션).
	var before_skill: float = world._pvp_stat("pvp_damage_reduction")
	world.active_skill_buffs["pvp_fixture"] = {"skill_id":"pvp_fixture", "remaining":60.0, "skill_stats":{"pvpDamageReduction":5}}
	world._invalidate_equipment_static()
	check(is_equal_approx(world._pvp_stat("pvp_damage_reduction") - before_skill, 5.0), "relic PvP reduction applies against AI users")
	check(world._pve_damage_after_item_buffs(100) == pve_base, "relic PvP reduction never reduces monster damage")
	world.active_skill_buffs.erase("pvp_fixture")
	world._invalidate_equipment_static()
	# Guardian PvP rows read only in a PvP context.
	check(world.growth.guardian_combat.pvp_numeric_value("PVPDamageReduction", {}) == 0.0 and not world.growth.guardian_local_rules.get("combat", {}).has("pvp_numeric_to_pve"), "guardian PvP rows have no PvE path")
	# Static mappings: titles, equipment spells, mastery and protection.
	check(preload("res://scripts/titles/item_appellation523.gd").RECEIVERS["PVPDamageReduction"][0] == "pvp_damage_reduction", "item appellation PvP reduction is PvP-only")
	check(preload("res://scripts/crafting/patch523_equipment_spells.gd").BUFF_FIELDS["PVPDamageReduction"][0] == "pvp_damage_reduction", "equipment spell PvP reduction is PvP-only")
	check(not world.titles.policy.has("pvp_bonus_in_pve") and not preload("res://scripts/protection/protection523_runtime.gd").fresh().policy.has("project_pvp_to_pve"), "no title or 가호 PvE switch")
	# Baked growth / card data: every original PvP row holds a PvP-only key.
	var symbol: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/growth/symbol_source523.json"))
	var cards: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cards/patch523_collections.json"))
	var counts: Dictionary = {"symbol":0, "card":0}
	pvp_rows(symbol, "symbol", counts)
	pvp_rows(cards, "card", counts)
	evidence["pvp_only_rows"] = counts
	check(int(counts.symbol) == 11 and int(counts.card) == 201, "baked symbol/card PvP rows found: " + str(counts))

func pvp_rows(value: Variant, label: String, counts: Dictionary) -> void:
	if value is Array:
		for entry: Variant in value: pvp_rows(entry, label, counts)
		return
	if not value is Dictionary: return
	var row: Dictionary = value
	var type_name: String = str(row.get("bonus_type", {}).get("Name", "")) if row.get("bonus_type") is Dictionary else str(row.get("source_original", {}).get("bonus_type", {}).get("Name", "")) if row.get("source_original") is Dictionary and row.source_original.get("bonus_type") is Dictionary else ""
	if type_name.contains("PVP"):
		var keys: Array = (row.get("effects", {}) as Dictionary).keys() if row.get("effects") is Dictionary else ([row.key] if row.has("key") and row.has("runtime_policy") else [])
		for key: Variant in keys:
			counts[label] = int(counts[label]) + 1
			check(str(key).begins_with("pvp_"), "%s PvP row %s keyed %s" % [label, type_name, str(key)])
	for child: Variant in row.values():
		if child is Dictionary or child is Array: pvp_rows(child, label, counts)

func main_world() -> void:
	var world: TwilightWorld = (load("res://Main.tscn") as PackedScene).instantiate() as TwilightWorld
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world), "actual Main class confirmation")
	world.player.set_physics_process(false)
	# No catalog entry is projected PvP -> PvE (removed 2026-12-10).
	check(not ("_pvp_only_catalog_log" in world) and not world.has_method("_apply_pvp_only_catalog"), "no PvP -> PvE catalog projection or undo exists")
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
	every_source_pvp_only(world, pve_base, pvp_base, melee_base)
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
	var buff: Dictionary = PROJECTION.runtime_typed_effects({"approx_listed_effects":[],"typed_effects":{"pvp_damage_reduction_pct":50}}).duplicate(true)
	buff["remaining"] = 60.0
	world.active_item_buffs = {"horn_fixture":buff}
	world._invalidate_equipment_static()
	check(world._pve_damage_after_item_buffs(100) == pve_base, "horn PvP reduction never reduces monster damage")
	check(world._pve_damage_after_item_buffs(100, 0.0, "", true) < pvp_base, "horn PvP reduction reduces AI user damage")
	world.active_item_buffs = {}
	world.queue_free()
	await process_frame
