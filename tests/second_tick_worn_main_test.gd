extends "res://tests/hud_publish_worn_scope_main_test.gd"
## Once a second the world checks the wear conditions of every worn item, shows
## the blessing, recovers and reads the AUTO potion line. One tick checks each
## worn item with its inputs once, and a locked bag item keeps its identity
## (unconfirmed523 _carried_id). Actual Main with the synthetic equipment of
## the publish test: what a tick decides must be what the records built again
## decide, from the first tick after a change.
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")

func rebuilt_problems() -> Dictionary:
	var out: Dictionary = {}
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var record: Dictionary = world._source_catalog_record("아이템", world.equipped_items.get(slot, {}))
		if record.get("source_m_native_item", false): out[slot] = DROPS.equipment_error(record, world.job_class, world.level, 540)
	return out

func worn_slots() -> Array:
	return world.equipped_items.keys().filter(func(slot: String) -> bool: return not world.equipped_items[slot].is_empty())

## One tick takes off exactly what the rebuilt records refuse.
func tick(label: String, refused: int) -> void:
	var problems: Dictionary = rebuilt_problems()
	var before: Array = worn_slots()
	var expected: Array = before.filter(func(slot: String) -> bool: return str(problems.get(slot, "")).is_empty())
	ck(before.size() - expected.size() == refused, "%s: %d items are refused (%d)" % [label, refused, before.size() - expected.size()])
	var bag: int = world.item_instances.size()
	world._process_slow(1.0)
	ck(worn_slots() == expected, "%s: the first tick takes off exactly those: %s / %s" % [label, str(worn_slots()), str(expected)])
	ck(world.item_instances.size() == bag, label + ": the items stay in the bag")
	ck(world._worn_hold_depth == 0 and world._worn_held.is_empty(), label + ": nothing is held after the tick")
	for slot: String in worn_slots():
		var worn: Dictionary = world.equipped_items[slot]
		ck(world._worn_stat_row(slot, worn) == world._source_catalog_record("아이템", worn), "%s: %s reads as built again" % [label, slot])

## Items without a supplier tag read the registered catalog row, so they
## resolve without the original definitions.
func native(slot: String, id: int) -> Dictionary:
	var row: Dictionary = super.native(slot, id)
	row.erase("source")
	if slot == "weapon": row.source_level_limit_min = 50
	if slot in ["gloves", "boots"]: row.source_level_limit_max = 70
	if slot == "helmet": row.source_class_names = [str(world.job_class)]
	return row

func equip() -> void:
	installed_definitions()
	world.level = 60
	super.equip()
	for entry: Dictionary in world.item_instances.values(): world.inventory[entry.name] = 1

func behavior() -> void:
	tick("nothing changed", 0)
	world._process_slow(1.0)
	var kept: Dictionary = world._worn_stat_rows.duplicate()
	world._process_slow(1.0)
	var rebuilt: Array = kept.keys().filter(func(slot: String) -> bool: return not is_same(kept[slot], world._worn_stat_rows.get(slot)))
	ck(rebuilt.is_empty() and kept.size() > 20, "an unchanged tick builds no worn record (%s of %d)" % [str(rebuilt), kept.size()])
	world.level = 71
	tick("a higher level than two items allow", 2)
	world.level = 49
	tick("a lower level than the weapon needs", 1)
	var job: String = world.job_class
	world.job_class = "투사" if job != "투사" else "기사"
	tick("another class", 1)
	world.job_class = job
	world.level = 60
	tick("the rest stays", 0)
	# A definition that changes under the same worn item.
	world.catalog_item_by_source_id[world.equipped_items.cloak.sourceId]["source_level_limit_min"] = 61
	tick("a changed definition", 1)
	identity()
	carried()

func carried_now() -> Array:
	world.item_possession523.refresh_carried()
	return [world.item_possession523.carried_classes, world.item_possession523._carry_totals]

## The carried-item bonuses follow every change of the bag at the next read.
func carried() -> void:
	var owner: Object = world.item_possession523
	owner.refresh_carried()
	for index: int in 4: owner._carry_class[981 + index] = {"melee_damage":1 << index}
	var native_item := func(id: int, locked: bool) -> Dictionary:
		var record: Dictionary = {"name":"소지 %d" % id, "source_m_native_item":true, "source_item_class_id":id}
		if locked: record.make_read_only()
		return {"name":record.name, "record":record, "level":0}
	ck(carried_now() == [[], {}], "nothing carried")
	world.item_instances["held"] = native_item.call(981, true)
	ck(carried_now() == [[981], {"melee_damage":1}] and carried_now() == [[981], {"melee_damage":1}], "a locked item counts, once")
	world.item_instances["held"] = native_item.call(982, true)
	ck(carried_now() == [[982], {"melee_damage":2}], "another item under the same key")
	world.item_instances["open"] = native_item.call(983, false)
	ck(carried_now() == [[982, 983], {"melee_damage":6}], "an open record counts")
	world.item_instances["open"].record.source_item_class_id = 984
	ck(carried_now() == [[982, 984], {"melee_damage":10}], "an open record edited in place is read again")
	world.item_instances["open"].record.source_m_native_item = false
	ck(carried_now() == [[982], {"melee_damage":2}], "and stops counting")
	world.item_instances.erase("held")
	ck(carried_now() == [[], {}] and not owner._held_ids.has("held"), "a sold item stops at once")
	world.inventory["표 · 원본#983"] = 2
	ck(carried_now() == [[983], {"melee_damage":4}], "a plain stack counts by its key")
	world.inventory["표 · 원본#983"] = 0
	ck(carried_now() == [[], {}], "an empty stack does not")
	world.inventory.erase("표 · 원본#983")
	world.item_instances.erase("open")

func identity() -> void:
	var runtime: Object = world.unconfirmed523
	var records: Array = [{"source_item_class_id":50, "sourceId":"m523:item:50"}, {"source_item_class_id":50, "sourceId":"m523:item:51"}, {"sourceId":"m508:item:7:bless:2"},
		{"source_item_class_id":1.5, "sourceId":"m523:item:1"}, {"source_item_class_id":9.0, "sourceId":"m523:item:9"}, {"sourceId":"m523:item:x"}, {}]
	for record: Dictionary in records:
		var id: int = runtime.native_id(record)
		ck(runtime._carried_id("same", record) == id and runtime._carried_id("same", record) == id, "an open record reads as native_id: " + str(record))
		record.make_read_only()
		ck(runtime._carried_id("same", record) == id and runtime._carried_id("same", record) == id, "a locked record too, under the same key: " + str(record))
	var open: Dictionary = {"sourceId":"m523:item:70"}
	runtime._carried_id("open", open)
	open.sourceId = "m523:item:71"
	ck(runtime._carried_id("open", open) == 71, "a record edited in place is read again")
	for index: int in world.item_instances.size() + 200:
		var locked: Dictionary = {"sourceId":"m523:item:%d" % (index + 1)}
		locked.make_read_only()
		runtime._carried_id("many-%d" % index, locked)
	ck(runtime._carried_ids.size() <= world.item_instances.size() + 65, "gone items do not pile up")
