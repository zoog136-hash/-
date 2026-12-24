extends SceneTree
## Four rings, two bangles and the paid bangle of the original 523 data on
## actual Main with the original pack (EquipSlotConfig: Finger 4 with 2 of one
## item or group, Bangle_normal 2 with 1 of a group, Bangle_BM 1 on its server
## set). LimitEquipSlot opens no ring or bangle by level or item.
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const GRANT = preload("res://scripts/loot/patch523_item_inventory.gd")
const DELETE = preload("res://scripts/loot/inventory_item_delete.gd")
const LIMIT = preload("res://scripts/loot/current523_equip_group_limit.gd")
const BINDINGS = preload("res://scripts/ui/original_ui/source_main_character_equipment_bindings.gd")
const RINGS: Array[String] = ["ring1", "ring2", "ring3", "ring4"]
const HP_RING := 915 # 기사단의 반지: 최대 HP +20
const STR_RING := 660 # 완력의 반지
const SNAPPER: Array[int] = [2391, 2401, 2421] # 스냅퍼의 지혜 / 방어 / 용사 반지: EquipGroup 2
const BANGLES: Array[int] = [149343, 149353] # 완력 / 민첩의 팔찌: EquipGroup 12
const DEAD_BANGLE := 315942 # 망자의 팔찌: EquipGroup 22
const PAID: Array[int] = [158761, 158771] # 빛나는 용사 / 방어의 팔찌
var world: Node
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}
var pack_ran: bool = false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("RULES523_SLOTS_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.definitions():
		world = load("res://Main.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		for i: int in 6: await process_frame
		if check(QA.enter_game(world, "기사"), "character ready"):
			await QA.wait_for_aden_source(self, world)
			world.save_timer = -100000
			world.set_process(false)
			world.player.set_physics_process(false)
			world.field_population.set_process(false)
			world.background_transactions_enabled = false
			pack_ran = true
			tables()
			rings()
			ring_limits()
			bangles()
			counted_once()
			protected()
			sets()
			screen()
			await old_save()
			await new_save()
		world.queue_free()
		for i: int in 4: await process_frame
	print("RULES523_SLOTS_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "original ring and bangle slots on actual Main")))
	quit(0 if failures.is_empty() else 1)

func bare(level: int = 80) -> void:
	world.job_class = "기사"
	world.level = level
	world.equipped_items = world._empty_equipment_slots()
	for category: String in world.equipped_catalog: world.equipped_catalog[category] = {}
	world.active_item_buffs = {}
	world.active_skill_buffs = {}
	world.inventory = {}
	world.item_instances = {}
	world._invalidate_equipment_static()
	world._refresh_speed_modifiers()

func grant(id: int, enchant: int = 0) -> String:
	var before: Dictionary = world.item_instances.duplicate()
	GRANT.commit(world, [{"item_class_id":id, "amount":1, "bless_raw":1, "enchant":enchant}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	for uid: String in world.item_instances:
		if not before.has(uid): return uid
	check(false, "#%d granted" % id)
	return ""

## Puts it on as the bag's 장착 button does ("" = no slot named).
func put(uid: String, slot: String = "") -> String:
	world._equip_or_acquire_item(world.item_instances[uid].record, false, uid, slot)
	return at(uid)

func wear(id: int, enchant: int = 0, slot: String = "") -> String:
	var uid: String = grant(id, enchant)
	put(uid, slot)
	return uid

## The slot that holds the item, "" when it is in the bag; "2개 칸" counts twice.
func at(uid: String) -> String:
	var found: Array[String] = []
	for slot: String in world.equipped_items:
		if str(world.equipped_items[slot].get("instance_id", "")) == uid: found.append(slot)
	return "" if found.is_empty() else found[0] if found.size() == 1 else "%d개 칸" % found.size()

func sheet() -> Dictionary:
	var out: Dictionary = {}
	var stats: Dictionary = world._character_stats_snapshot()
	for key: String in stats:
		if stats[key] is int or stats[key] is float: out[key] = float(stats[key])
	out["max_hp"] = world._effective_max_hp()
	out["max_mp"] = world._effective_max_mp()
	out["defense"] = world._effective_defense()
	out["capacity"] = world._carrying_capacity()
	out["exp"] = world._experience_multiplier()
	out["pve_reduction"] = world._equipment_inven_sum("pve_damage_reduction")
	return out

func change(a: Dictionary, b: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: String in b:
		if absf(float(b[key]) - float(a.get(key, 0.0))) > 0.0001: out[key] = snappedf(float(b[key]) - float(a.get(key, 0.0)), 0.001)
	return out

func config(slot_id: int) -> Array:
	return DEF.related("EquipSlotConfig", "EquipSlotID", slot_id).map(func(row: Dictionary) -> Array: return [int(row.ServerLimitSetID), int(row.MaxEquipCount), int(row.MaxDuplicationPerItemClassID), int(row.MaxDuplicationPerEquipGroup)])

func tables() -> void:
	check(config(9) == [[0, 4, 2, 2]] and config(152) == [[0, 2, 2, 1]], "original Finger and Bangle_normal rows: %s %s" % [config(9), config(152)])
	check(config(162).any(func(row: Array) -> bool: return row == [772, 1, 1, 1]), "original Bangle_BM row: %s" % [config(162)])
	check(world.MULTI_EQUIPMENT_SLOTS.ring.size() == config(9)[0][1] and world.MULTI_EQUIPMENT_SLOTS.bracelet.size() == config(152)[0][1], "as many slots as the original")
	for slot_id: int in [9, 152, 162]: check(DEF.related("LimitEquipSlot", "EquipSlotID", slot_id).is_empty(), "EquipSlot %d has no unlock row" % slot_id)
	check(preload("res://scripts/loot/current523_server_profile.gd").allows(world, 772).ok and world.BANGLE_SLOT523.open(world), "this game's server is in the paid bangle's set")
	for slot: String in ["ring3", "ring4", "bracelet2", "bracelet_bm"]:
		check(world.EQUIPMENT_SLOT_ORDER.count(slot) == 1 and world.ACCESSORY_EQUIPMENT_SLOTS.count(slot) == 1 and world.EQUIPMENT_SLOT_LABELS.has(slot), "%s is one accessory slot" % slot)

func rings() -> void:
	bare(1)
	var before: int = world._effective_max_hp()
	var worn: Array = []
	for id: int in [HP_RING, HP_RING, STR_RING, STR_RING]: worn.append(at(wear(id)))
	check(worn == RINGS, "four rings from level 1: %s" % [worn])
	bare(1)
	for id: int in [HP_RING, HP_RING]: wear(id)
	for id: int in [658, 657]: wear(id)
	check(world._effective_max_hp() - before == 40, "two rings of HP 20: +%d" % (world._effective_max_hp() - before))
	var fifth: String = grant(656)
	check(put(fifth) == "ring1" and world.equipped_items.ring2.source_item_class_id == HP_RING, "a fifth ring takes the first slot")

func ring_limits() -> void:
	bare()
	var first: String = wear(HP_RING)
	wear(HP_RING)
	var third: String = grant(HP_RING)
	check(put(third, "ring3") == "" and world.hud.message_label.text.contains("2개까지만"), "a third of one ring is refused: %s" % world.hud.message_label.text)
	check(put(third) == "ring1" and at(first) == "", "without a slot it changes places with the first one")
	bare()
	wear(HP_RING)
	var snapper: Array = SNAPPER.map(func(id: int) -> String: return grant(id))
	check(put(snapper[0]) == "ring2" and put(snapper[1]) == "ring3", "two rings of one group")
	check(put(snapper[2], "ring4") == "" and world.equipped_items.ring4.is_empty(), "a third of the group is refused")
	check(put(snapper[2]) == "ring2" and at(snapper[0]) == "", "or replaces one of its group, not the other ring")
	# The quest reward owner asks for its slot here: any of the four, but
	# never past the limits (it has no check of its own).
	var strength: String = grant(STR_RING)
	world._quest_wear_slot = "ring4"
	check(world._equipment_slot_for_record(world.item_instances[snapper[0]].record) == "", "a reward ring over the limit gets no slot")
	check(world._equipment_slot_for_record(world.item_instances[strength].record) == "ring4", "another reward ring gets the slot asked for")
	world._quest_wear_slot = ""
	check(wear(STR_RING) != "" and world.equipped_items.ring4.source_item_class_id == STR_RING, "another ring still fits")

func bangles() -> void:
	bare()
	var normal: String = grant(BANGLES[0])
	check(put(normal) == "bracelet", "the first bangle")
	var same: String = grant(BANGLES[1])
	check(put(same, "bracelet2") == "" and world.hud.message_label.text.contains("1개까지만"), "one bangle per group: %s" % world.hud.message_label.text)
	check(put(same) == "bracelet" and at(normal) == "", "it replaces the worn one of its group")
	var dead: String = grant(DEAD_BANGLE)
	check(put(dead) == "bracelet2" and at(same) == "bracelet", "the second bangle, of another group")
	var paid: String = grant(PAID[0])
	check(put(paid) == "bracelet_bm" and at(same) == "bracelet" and at(dead) == "bracelet2", "the paid bangle beside both")
	var other: String = grant(PAID[1])
	check(put(other, "bracelet") == "bracelet_bm" and at(paid) == "" and at(same) == "bracelet", "one paid bangle, in its own slot only")
	check(put(normal, "bracelet_bm") == "" and at(other) == "bracelet_bm", "a normal bangle does not go there")
	world._unequip_item_reference("%s@@@%s" % [world.item_instances[dead].name, dead])
	check(at(dead) == "" and world.equipped_items.get("bracelet2", {}).is_empty(), "해제 empties the slot")

## The same item gives the same numbers in every slot of its kind, once.
func counted_once() -> void:
	for row: Array in [[SNAPPER[1], ["ring1", "ring3", "ring4"]], [HP_RING, ["ring1", "ring3", "ring4"]], [DEAD_BANGLE, ["bracelet", "bracelet2"]]]:
		var seen: Array = []
		for slot: String in row[1]:
			bare()
			var uid: String = grant(row[0], 5)
			world.item_instances[uid]["bless_state"] = "blessed"
			var none: Dictionary = sheet()
			check(put(uid, slot) == slot, "#%d in %s" % [row[0], slot])
			seen.append(change(none, sheet()))
		check(not seen[0].is_empty() and seen.all(func(found: Dictionary) -> bool: return found == seen[0]), "#%d +5 gives the same in %s: %s" % [row[0], row[1], seen])
		evidence["+5 #%d" % row[0]] = seen[0]
	bare()
	var paid: String = grant(PAID[1], 5)
	var none: Dictionary = sheet()
	put(paid)
	var own: Dictionary = change(none, sheet())
	world.equipped_items["bracelet"] = world.equipped_items.bracelet_bm
	world.equipped_items["bracelet_bm"] = {}
	world._invalidate_equipment_static()
	check(not own.is_empty() and own == change(none, sheet()), "the paid bangle gives what it gave as the bracelet: %s" % own)

func outfit() -> Dictionary:
	bare()
	var worn: Dictionary = {}
	for id: int in [HP_RING, STR_RING, SNAPPER[0], SNAPPER[1], BANGLES[0], DEAD_BANGLE, PAID[0]]:
		var uid: String = wear(id)
		worn[at(uid)] = uid
	return worn

func protected() -> void:
	var worn: Dictionary = outfit()
	check(worn.size() == 7 and not worn.has(""), "four rings and three bangles: %s" % [worn.keys()])
	world._publish_player_hud(false)
	for slot: String in worn:
		var name: String = world.item_instances[worn[slot]].name
		var reference: String = "%s@@@%s" % [name, worn[slot]]
		check(world._is_instance_equipped(worn[slot]) and world.hud.lineage_inventory_ui._is_item_equipped(reference), "the bag marks %s" % slot)
		for mode: String in ["deposit", "sell"]: check(world.inventory_automation._protected(name, worn[slot], mode), "auto %s keeps %s" % [mode, slot])
		check(not DELETE.quote(world, reference).get("ok", false), "%s cannot be deleted while worn" % slot)
		check(str(world.hud.character_state.equipped_items[slot].get("instance_id", "")) == worn[slot], "%s is published" % slot)

func sets() -> void:
	var worn: Dictionary = outfit()
	world.equipment_sets = world.EQUIPMENT_SETS.default_state()
	world.switch_equipment_set(1)
	for slot: String in worn: world._unequip_item_reference("%s@@@%s" % [world.item_instances[worn[slot]].name, worn[slot]])
	var back: Dictionary = world.switch_equipment_set(0)
	check(back.get("missing", -1) == 0 and worn.keys().all(func(slot: String) -> bool: return at(worn[slot]) == slot), "a SET keeps the new slots: %s" % [back])
	world.equipment_sets.sets[1] = {"slots":{"ring1":worn.ring1, "bracelet":worn.bracelet_bm}}
	back = world.switch_equipment_set(1)
	check(back.get("missing", -1) == 0 and at(worn.bracelet_bm) == "bracelet_bm" and at(worn.ring1) == "ring1" and at(worn.ring3) == "", "an older SET with the paid bangle as its bracelet: %s" % [back])

## The original page B: every ring and bangle node has its own item.
func screen() -> void:
	var shown: Dictionary = {}
	for page: Dictionary in BINDINGS.PAGES.values():
		for row: Dictionary in page.slots.values():
			if str(row.source_name).contains("Ring") and not str(row.source_name).contains("Ear") or str(row.source_name).contains("Bangle"): shown[row.source_name] = row.physical_slot
	check(shown == {"Slot_Ring":"ring1", "Slot_Ring_1":"ring2", "Slot_Ring_2":"ring3", "Slot_Ring_3":"ring4", "Slot_Bangle_1":"bracelet_bm", "Slot_Bangle_2":"bracelet", "Slot_Bangle_3":"bracelet2"}, "original nodes: %s" % shown)
	for slot: String in shown.values():
		check(BINDINGS.PHYSICAL_SLOTS.has(slot) and world.hud.lineage_side_ui.equipment_buttons.has(slot), "%s opens its item" % slot)

func reload() -> void:
	world._load_game(true)
	await QA.wait_for_aden_source(self, world)

## A save of before these slots: two rings and one bangle, no new keys.
func old_save() -> void:
	bare()
	var worn: Dictionary = {}
	for id: int in [HP_RING, STR_RING]:
		var uid: String = wear(id)
		worn[at(uid)] = uid
	var paid: String = grant(PAID[0])
	worn["bracelet"] = paid
	world.equipped_items["bracelet"] = world.item_instances[paid].record.duplicate(true)
	world.equipped_items["bracelet"]["instance_id"] = paid
	for slot: String in ["ring3", "ring4", "bracelet2", "bracelet_bm"]: world.equipped_items.erase(slot)
	world._invalidate_equipment_static()
	var before: Dictionary = sheet()
	check(world._save_game(true) == OK, "saved in the old form")
	await reload()
	check(worn.keys().all(func(slot: String) -> bool: return at(worn[slot]) == slot), "an older save opens with the same items in the same slots")
	check(change(before, sheet()).is_empty(), "and the same numbers: %s" % change(before, sheet()))
	var normal: String = grant(BANGLES[0])
	check(put(normal) == "bracelet" and at(paid) == "bracelet_bm", "the next bangle moves the paid one to its slot")

func new_save() -> void:
	var worn: Dictionary = outfit()
	check(world._save_game(true) == OK, "saved")
	await reload()
	check(worn.size() == 7 and worn.keys().all(func(slot: String) -> bool: return at(worn[slot]) == slot), "the new slots are saved")
	var built: int = world.equipment_record_rebuilds
	sheet()
	built = world.equipment_record_rebuilds
	sheet()
	check(world.equipment_record_rebuilds == built, "nothing is rebuilt while nothing changes")
