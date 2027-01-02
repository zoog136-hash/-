extends SceneTree

# Legacy-save (V20, items by name only) + cross-system persistence validation.
# Runs only in an isolated profile (ISOLATED_CHECKS); never touches player saves.
# The old names left the catalog on 2026-12-09 (3f83d4ac4). A real old save has
# no legacy_item_migration523 marker: with the 523 pack a load replaces each
# name by the original item of exactly that name and deletes the others (the
# loaded file is kept); without it the names and counts wait as they are.
const MIGRATION = preload("res://scripts/loot/legacy_item_migration523.gd")
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const GONE: String = "낡은 장검"
const SAVE_PATH: String = "user://twilight_v20_save.json"
var failures: Array[String] = []
var assertions: int = 0
## The old save's sword, and its name after the load.
var sword: String = GONE
var sword_now: String = GONE

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	assertions += 1
	if not condition:
		failures.append(description)
		print("STAGE5_SAVE_FAIL: " + description)

func _write_save(data: String) -> bool:
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(data)
	file.close()
	return true

func _sword_ids(world: Node) -> Array[String]:
	var names: Array[String] = []
	var instances: Dictionary = world.get("item_instances") as Dictionary
	for raw: Variant in instances.keys():
		var item: Variant = instances[raw]
		if item is Dictionary and str((item as Dictionary).get("name", "")) == sword_now:
			names.append(str(raw))
	names.sort()
	return names

## {old, now}: a weapon name an old save can hold, and the original item a load
## gives for it.
func _original_weapon(world: Node) -> Dictionary:
	var index: Dictionary = MIGRATION.name_index(world)
	for display: String in index:
		if not MIGRATION.is_legacy(world, display): continue
		var target: Dictionary = MIGRATION.resolve(world, index, display)
		if not target.has("id"): continue
		var record: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % int(target.id))
		if DROPS.equipment(record) and str(record.get("slot", "")) == "weapon" and world._safe_enhancement_level("weapon", record) >= 4: return {"old": display, "now": str(record.name)}
	return {}

func _run() -> void:
	var packed: PackedScene = load("res://Main.tscn") as PackedScene
	if packed == null:
		_check(false, "Main.tscn can load")
		_finish()
		return
	var world: Node = packed.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world.set("save_timer", -10000.0)
	world.call("_save_game", true)
	var loaded: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	_check(loaded is Dictionary, "Current-format save is JSON")
	if not (loaded is Dictionary):
		world.queue_free()
		await process_frame
		_finish()
		return
	var legacy: Dictionary = (loaded as Dictionary).duplicate(true)

	var native: bool = PRESENCE.definitions()
	if native:
		var weapon: Dictionary = _original_weapon(world)
		_check(not weapon.is_empty(), "an original weapon that an old name can become")
		sword = str(weapon.get("old", ""))
		sword_now = str(weapon.get("now", ""))

	# Emulate a V20-era name-keyed save, including a removed cleansing potion.
	legacy["inventory"] = {
		sword: 2,
		"무기 마법 주문서 (각인)": 4,
		"HP 물약": 11,
		"해독제": 3,
		"상태이상 해제 물약": 1
	}
	if native: legacy["inventory"][GONE] = 1
	legacy["equipped_items"] = {}
	legacy.erase(MIGRATION.KEY)
	legacy["enhancement_levels"] = {sword: 4}
	legacy["consumable_state"] = {
		"elemental_enchants": {sword: {"element": "fire", "level": 2}},
		"elixirs_used": 2,
		"half_elixirs_used": 1,
		"permanent_damage_bonuses": {"melee_damage": 1, "ranged_damage": 0, "magic_damage": 0}
	}
	legacy["gold"] = 7777
	legacy["hp_recovery_elapsed"] = 7.0
	legacy["mp_recovery_elapsed"] = 11.0
	legacy.erase("item_instances")
	legacy.erase("next_item_instance_id")
	legacy.erase("experience")
	legacy["exp"] = 77
	_check(_write_save(JSON.stringify(legacy)), "Can write isolated legacy save")
	world.call("_load_game", true)
	var ids: Array[String] = _sword_ids(world)
	var instances: Dictionary = world.get("item_instances") as Dictionary
	var inventory: Dictionary = world.get("inventory") as Dictionary
	var service: Node = world.get("consumable_service") as Node
	_check(int(inventory.get(sword_now, 0)) == 2, "Both swords stay in the bag: %s" % str(inventory.get(sword_now)))
	_check(ids.size() == (2 if native else 0), "Each original sword has a physical ID, a waiting old name none: %d" % ids.size())
	if native:
		_check(not inventory.has(GONE) and not inventory.has(sword), "No old name is left in the bag")
		var marker: Dictionary = world.legacy_item_marker
		_check(marker.get("deleted", []).any(func(row: Dictionary) -> bool: return row.name == GONE and int(row.amount) == 1), "A name without an original is deleted and listed")
		var kept: String = "user://" + str(marker.get("backup", ""))
		_check(not str(marker.get("backup", "")).is_empty() and FileAccess.get_file_as_string(kept) == JSON.stringify(legacy), "The old file is kept as it was")
	else: _check(int((world.get("enhancement_levels") as Dictionary).get(sword, 0)) == 4, "The waiting swords keep their +4")
	_check(int(world.get("gold")) == 7777, "Legacy gold survives")
	_check(int(world.get("experience")) == 77, "Legacy exp alias survives")
	_check(not inventory.has("해독제") and not inventory.has("상태이상 해제 물약"), "Removed cleansers do not resurrect")
	if not native: _check(int(inventory.get("HP 물약", 0)) == 11, "Unrelated consumable counts survive")
	_check(is_equal_approx(float(world.get("hp_recovery_elapsed")), 7.0), "HP timer survives")
	_check(is_equal_approx(float(world.get("mp_recovery_elapsed")), 11.0), "MP timer survives")
	if ids.size() == 2:
		var elemental_count: int = 0
		for id: String in ids:
			var item: Dictionary = instances[id] as Dictionary
			_check(int(item.get("level", -1)) == 4, "Name-based legacy enchant migrated to a physical copy " + id)
			if int(item.get("element_level", 0)) == 2 and str(item.get("element", "")) == "fire":
				elemental_count += 1
		_check(elemental_count == 1, "Legacy elemental enchant migrates onto exactly one copy")
	if service != null:
		var service_data: Dictionary = service.call("export_state") as Dictionary
		_check(int(service_data.get("elixirs_used", 0)) == 2, "Elixir usage restored")
		_check(int(service_data.get("half_elixirs_used", 0)) == 1, "Half-elixir usage restored")
		var bonuses: Dictionary = service_data.get("permanent_damage_bonuses", {}) as Dictionary
		_check(int(bonuses.get("melee_damage", 0)) == 1, "Permanent consumable damage restored")

	# New third copy must not inherit legacy +4 or elemental upgrades.
	inventory[sword_now] = 3
	world.call("_sync_item_instances")
	var new_ids: Array[String] = _sword_ids(world)
	if native: _check(new_ids.size() == 3, "Third physical sword obtains a new ID")
	var fresh_ids: Array[String] = []
	for id: String in new_ids:
		if not ids.has(id):
			fresh_ids.append(id)
	if native: _check(fresh_ids.size() == 1, "Only one physical ID allocated on pickup")
	if fresh_ids.size() == 1:
		var fresh: Dictionary = (world.get("item_instances") as Dictionary)[fresh_ids[0]] as Dictionary
		_check(int(fresh.get("level", -1)) == 0, "Newly dropped copy must start at +0")
		_check(int(fresh.get("element_level", -1)) == 0, "Newly dropped copy must have no elemental upgrade")

	world.call("_save_game", true)
	var current_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	_check(current_data is Dictionary, "Modern save written after legacy migration")
	if current_data is Dictionary:
		var current: Dictionary = current_data as Dictionary
		_check((current.get("item_instances", {}) as Dictionary).size() >= (3 if native else 0), "New save persists physical item records")
		_check(current.has("consumable_state") and current.has("ground_drops"), "Modern save persists consumables and world drops")
	world.call("_load_game", true)
	_check(_sword_ids(world) == new_ids, "Repeated save/load preserves exact physical IDs")
	_check(int((world.get("inventory") as Dictionary).get(sword_now, 0)) == 3, "Repeated save/load preserves physical count")
	if fresh_ids.size() == 1 and (world.get("item_instances") as Dictionary).has(fresh_ids[0]):
		_check(int(((world.get("item_instances") as Dictionary)[fresh_ids[0]] as Dictionary).get("level", -1)) == 0, "Save/load does not spread an older enchant to new copy")

	# A save whose items have IDs keeps its attribute on the item: a load changes
	# nothing of the items or of the consumable state.
	if native:
		var attributed: Dictionary = (world.get("item_instances") as Dictionary)[new_ids[1]]
		attributed["element"] = "water"
		attributed["element_level"] = 3
		world.mark_ownership_changed()
	world.call("_save_game", true)
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	world.call("_load_game", true)
	world.call("_save_game", true)
	var after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if native: _check(int(before.item_instances[new_ids[1]].get("element_level", 0)) == 3, "The attribute is saved on the item")
	for key: String in ["inventory", "item_instances", "equipped_items", "enhancement_levels", "consumable_state", "warehouse"]:
		_check(JSON.stringify(before.get(key)) == JSON.stringify(after.get(key)), "A current save loads and saves the same %s" % key)

	# Malformed save should not replace a healthy in-memory character.
	var preserved_gold: int = int(world.get("gold"))
	_check(_write_save("{this-is-not-json"), "Can stage a corrupted save in isolated test directory")
	world.call("_load_game", true)
	_check(int(world.get("gold")) == preserved_gold, "Invalid JSON save does not destroy active character")
	world.queue_free()
	await process_frame
	_finish()

func _finish() -> void:
	print("STAGE5_SAVE_COMPATIBILITY_RESULT ", JSON.stringify(PRESENCE.partial({"checks": assertions, "failures": failures, "sword": sword_now}, PRESENCE.definitions(), "old names replaced by the original items")))
	quit(0 if failures.is_empty() else 1)
