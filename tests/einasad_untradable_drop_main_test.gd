extends SceneTree
## Empty Einasad gauge (stage 0): the original EinasadBenefit row 22 (Level 0,
## EinasadBenefitTypeID 22 GetItem, Value = DescID 155361 "거래 불가 장비 획득
## 가능"). Which items that means is the original ItemClass.EinasadLevel (0 =
## always, 1 = from stage 1); user decision 2026-12-24. Until then the drop
## kept equipment by IsTradable / IsPersonalTradable, and before 2026-12-10 by
## "각인" in its catalog NAME.
## Checks on actual Main with the original pack: the benefit rows, the rule on
## real catalog records (rune kept, boots 582 removed, a level 0 각인 item
## kept, adena untouched), every registered equipment record of a drop item
## against its column and the two former rules (evidence "former_rules"), and
## that _roll_drop uses the rule. Non-equipment and the quest items:
## rules523_drop0_main_test.gd.
##   godot --headless --path . --script res://tests/einasad_untradable_drop_main_test.gd -- --source523-pack=<root>
const QA = preload("res://tests/qa_class_selection.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const AIN = preload("res://scripts/ainhasad_service.gd")
## Original ItemClass IDs: rune (EinasadLevel 0, no 각인), boots (EinasadLevel 1),
## adena (not equipment).
const RUNE := 226318
const BOOTS := 582
const ADENA := 26
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("EINASAD_UNTRADABLE_DROP_FAIL ", label)
	return ok

func _initialize() -> void: call_deferred("run")

func run() -> void:
	# Pack-free: the drop loop no longer reads the item name.
	var world_text: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	check(world_text.contains("if not can_drop_tradeable_equipment and not _drops_without_blessing(entry):"), "_roll_drop asks the stage-0 rule")
	check(not world_text.contains("not can_drop_tradeable_equipment and not item_name.contains(\"각인\")"), "the 각인 name rule is gone from _roll_drop")
	check(not AIN.untradable_equipment_id(0) and not AIN.untradable_equipment_id(-1), "no original ID is never untradable")
	var ran: bool = not SOURCE.not_installed()
	if ran: await _runtime()
	print("EINASAD_UNTRADABLE_DROP_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "evidence":evidence}, ran, "original ItemClass tradability on actual Main")))
	quit(0 if failures.is_empty() else 1)

func _record(world: Node, id: int) -> Dictionary:
	for item: Variant in (world.loot_catalog.get("patch523_by_name", {}) as Dictionary).values():
		if item is Dictionary and int((item as Dictionary).get("source_item_class_id", -1)) == id and int(item.get("source_bless_raw", 1)) == 1: return item
	return {}

func _entry(world: Node, id: int) -> Dictionary:
	var record: Dictionary = _record(world, id)
	return {"item_name":str(record.get("name", "")), "quantity":1, "item_record":record, "source_m_drop_proof":{"source_item_class_id":id, "bless_raw":1, "required_quest_id":0}}

func _runtime() -> void:
	var benefit: Dictionary = SOURCE.row("EinasadBenefit", 22)
	check(int(benefit.get("Level", -1)) == 0 and int(benefit.get("EinasadBenefitTypeID", -1)) == 22 and int(benefit.get("Value", -1)) == 155361, "EinasadBenefit 22 is the stage-0 GetItem row (%s)" % str(benefit))
	check(str(SOURCE.row("EinasadBenefitType", 22).get("Name", "")) == "GetItem", "benefit type 22 is GetItem")
	check(str(SOURCE.row("DescData_Korean", 155361).get("Description", "")) == "거래 불가 장비 획득 가능", "its text is 거래 불가 장비 획득 가능")
	var rune: Dictionary = SOURCE.row("ItemClass", RUNE)
	var boots: Dictionary = SOURCE.row("ItemClass", BOOTS)
	evidence["rows"] = {"rune":[rune.get("Name"), rune.get("IsTradable"), rune.get("IsPersonalTradable")], "boots":[boots.get("Name"), boots.get("IsTradable"), boots.get("IsPersonalTradable")]}
	check(rune.get("IsTradable") == false and rune.get("IsPersonalTradable") == false and not str(rune.get("Name", "")).contains("각인"), "the rune is untradable and has no 각인 in its name")
	check(boots.get("IsTradable") == true, "the boots are tradable")
	check(int(rune.get("EinasadLevel", -1)) == 0 and int(boots.get("EinasadLevel", -1)) == 1, "EinasadLevel: the rune 0, the boots 1")
	check(AIN.untradable_equipment_id(RUNE) and not AIN.untradable_equipment_id(BOOTS), "the rule reads the original columns")
	# Every drop item whose name has 각인 is untradable in the original.
	var engraved: int = 0
	var engraved_tradable: Array = []
	var seen: Dictionary = {}
	for row: Dictionary in SOURCE.rows("NpcItemDropView"):
		var id: int = int(row.ItemClassID)
		if seen.has(id): continue
		seen[id] = true
		var item: Dictionary = SOURCE.row("ItemClass", id)
		if not str(item.get("Name", "")).contains("각인"): continue
		engraved += 1
		if not AIN.untradable_equipment_id(id): engraved_tradable.append(id)
	evidence["engraved_drop_items"] = engraved
	check(engraved > 0 and engraved_tradable.is_empty(), "every 각인 drop item is untradable (%d; tradable %s)" % [engraved, str(engraved_tradable)])
	var w: Node = load("res://Main.tscn").instantiate()
	root.add_child(w)
	for i: int in 30: await process_frame
	if not check(QA.enter_game(w), "actual Main entry"): return
	w.save_timer = -100000
	w.field_population.set_process(false)
	var rune_entry: Dictionary = _entry(w, RUNE)
	var boots_entry: Dictionary = _entry(w, BOOTS)
	var adena_entry: Dictionary = _entry(w, ADENA)
	evidence["records"] = {"rune":[rune_entry.item_name, w._equipment_slot_base(w._find_catalog_item_record(rune_entry.item_name))], "boots":[boots_entry.item_name, w._equipment_slot_base(w._find_catalog_item_record(boots_entry.item_name))], "adena":adena_entry.item_name}
	check(not str(rune_entry.item_name).is_empty() and w._equipment_slot_base(w._find_catalog_item_record(rune_entry.item_name)) != "", "the rune is a registered equipment record")
	check(not str(boots_entry.item_name).is_empty() and w._equipment_slot_base(w._find_catalog_item_record(boots_entry.item_name)) != "", "the boots are a registered equipment record")
	check(w._drops_without_blessing(rune_entry), "stage 0: the level 0 rune still drops")
	check(not w._drops_without_blessing(boots_entry), "stage 0: the level 1 boots do not drop")
	check(adena_entry.item_name.is_empty() or w._drops_without_blessing(adena_entry), "stage 0: adena is untouched")
	# An engraved equipment record of level 0 from the catalog keeps dropping.
	var engraved_entry: Dictionary = {}
	for item: Variant in (w.loot_catalog.get("patch523_by_name", {}) as Dictionary).values():
		if item is Dictionary and str(item.get("name", "")).contains("각인") and int(item.get("source_item_class_id", -1)) > 0 and w._equipment_slot_base(item) != "" and int(SOURCE.row("ItemClass", int(item.source_item_class_id)).get("EinasadLevel", -1)) == 0:
			engraved_entry = {"item_name":str(item.name), "item_record":item, "source_m_drop_proof":{"source_item_class_id":int(item.source_item_class_id)}}
			break
	check(not engraved_entry.is_empty() and w._drops_without_blessing(engraved_entry), "stage 0: level 0 각인 equipment still drops (%s)" % str(engraved_entry.get("item_name", "")))
	# The rule over every registered equipment record of a drop item.
	var drop_ids: Dictionary = {}
	for row: Dictionary in SOURCE.rows("NpcItemDropView"): drop_ids[int(row.ItemClassID)] = true
	var compared: int = 0
	var wrong: Array = []
	var by_name: int = 0
	var by_trade: int = 0
	var examples: Array = []
	for item: Variant in (w.loot_catalog.get("patch523_by_name", {}) as Dictionary).values():
		if not item is Dictionary or not drop_ids.has(int(item.get("source_item_class_id", -1))) or w._equipment_slot_base(item) == "": continue
		compared += 1
		var entry: Dictionary = {"item_name":str(item.name), "item_record":item, "source_m_drop_proof":{"source_item_class_id":int(item.source_item_class_id)}}
		var id: int = int(item.source_item_class_id)
		var kept: bool = w._drops_without_blessing(entry)
		if kept != (int(SOURCE.row("ItemClass", id).get("EinasadLevel", -1)) == 0): wrong.append(id)
		by_name += int(kept != str(item.name).contains("각인"))
		if kept != AIN.untradable_equipment_id(id):
			by_trade += 1
			if examples.size() < 12: examples.append([str(item.name), id, kept])
	evidence["former_rules"] = {"equipment_records":compared, "differ_from_name":by_name, "differ_from_trade":by_trade, "examples":examples}
	check(compared > 0, "equipment drop records compared (%d)" % compared)
	check(wrong.is_empty(), "every equipment record follows its EinasadLevel: %s" % str(wrong.slice(0, 20)))
	# The live gauge decides when the rule applies.
	w.ain_service.blessing = 0
	w.ain_service.dragon_orb_expires_at = 0
	check(not w.ain_service.protected_drops(), "an empty gauge is stage 0")
	w.queue_free()
	await process_frame
