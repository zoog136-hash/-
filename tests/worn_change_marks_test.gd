extends SceneTree
## Between two hits the worn items are not compared with anything while nothing
## announced a change (world.gd _kept_worn). So every function that writes a
## worn item, or an owned item in place, must announce it: with
## _invalidate_equipment_static(), mark_ownership_changed() or ownership_mark.gd.
## A new writer without one fails here; one that needs none is listed with why.
const WRITES: Array[String] = [
	"\\bequipped_items((\\[[^\\]]+\\])|(\\.\\w+)){0,2}\\s*[+-]?=(?!=)",
	"\\bequipped_items(\\[[^\\]]+\\]|\\.\\w+)?\\.(erase|clear|merge|assign)\\(",
	"\\bitem_instances(\\[[^\\]]+\\])((\\[[^\\]]+\\])|(\\.\\w+))\\s*[+-]?=(?!=)",
	"\\bitem_instances(\\[[^\\]]+\\])\\.(erase|clear|merge|assign)\\(",
	"\\bphysical(\\[[^\\]]+\\]|\\.\\w+)\\s*[+-]?=(?!=)",
]
const MARKS: String = "_invalidate_equipment_static|mark_ownership_changed|ownership_mark\\.gd|equipment_records_dirty *= *true"
const LOAD: String = "a load: _apply_loaded_game invalidates before anything is shown"
const COPY: String = "a copy that becomes the owned items only by replacing the table"
const OTHER: String = "not a worn or owned item"
const REVIEWED: Dictionary = {
	"scripts/characters/account_store.gd:validate":OTHER,
	"scripts/crafting/patch523_rules.gd:refresh_derived_options":"its one caller, world._apply_loaded_patch523_equipment, invalidates",
	"scripts/crafting/quest_material_inputs.gd:join":COPY,
	"scripts/equipment523/alchemy_pending_migration.gd:stage_snapshot":COPY,
	"scripts/equipment523/set_effects.gd:_resolve":OTHER,
	"scripts/loot/current523_equip_group_limit.gd:_release":LOAD,
	"scripts/loot/legacy_item_migration523.gd:_run_legacy":LOAD,
	"scripts/loot/native_stack_compact.gd:_flatten_floor":OTHER,
	"scripts/loot/save_provenance_trim.gd:floor_entries":OTHER,
	"scripts/loot/save_provenance_trim.gd:_records_in":OTHER,
	"scripts/loot/source523_ground_acquisition.gd:collect":COPY,
	"scripts/maps/current523_oman_travel.gd:owned_travel_item":OTHER,
	"scripts/protection/protection523_runtime.gd:consume_materials":COPY,
	"scripts/quests/quest_equipment523.gd:quote":COPY,
	"scripts/ui/original_ui/source_main_inventory_view.gd:_row_part":OTHER,
	"scripts/warehouse/inventory_automation.gd:preview":COPY,
	"scripts/warehouse/inventory_maintenance.gd:_occupied_slots":OTHER,
	"scripts/warehouse/local_warehouse.gd:retrieve":COPY,
	"scripts/world.gd:_migrate_patch523_physical_records":LOAD,
	"scripts/world.gd:_instance_sync_physical_rows":OTHER,
	"scripts/world.gd:_attach_missing_equipment_instance_ids":LOAD,
	"scripts/world.gd:_normalize_equipment_slots":LOAD,
}
var checks: int = 0
var failures: Array[String] = []
var writes: Array[RegEx] = []
var marks: RegEx = RegEx.create_from_string(MARKS)
var head: RegEx = RegEx.create_from_string("^(?:static )?func (\\w+)")

func ck(value: bool, title: String) -> void:
	checks += 1
	if not value: failures.append(title)

## function -> its first write, for every function that writes without a mark.
func unmarked(source: String) -> Dictionary:
	var found: Dictionary = {}
	var name: String = ""
	var first: String = ""
	var marked: bool = false
	for line: String in (source + "\nfunc end_of_file() -> void:").split("\n"):
		var started: RegExMatch = head.search(line)
		if started != null:
			if not first.is_empty() and not marked: found[name] = first
			name = started.get_string(1)
			first = ""
			marked = false
		if line.strip_edges().begins_with("#"): continue
		if not marked and marks.search(line) != null: marked = true
		if first.is_empty() and writes.any(func(write: RegEx) -> bool: return write.search(line) != null): first = line.strip_edges()
	return found

func scripts(folder: String) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"): found.append(folder.path_join(file))
	for child: String in DirAccess.get_directories_at(folder): found.append_array(scripts(folder.path_join(child)))
	return found

func _initialize() -> void:
	for pattern: String in WRITES:
		writes.append(RegEx.create_from_string(pattern))
		ck(writes[-1].is_valid(), "pattern: " + pattern)
	# The scan itself: what it must see and what it must pass.
	for line: String in ["equipped_items[slot] = {}", "world.equipped_items.erase(slot)", "world.equipped_items = next", "equipped_items.ring1.level = 2", "equipped_items[slot][\"def\"] = 1",
		"item_instances[id].level += 1", "item_instances[id][\"record\"] = next", "physical[\"bless_state\"] = \"blessed\"", "item_instances[id].erase(\"record\")"]:
		ck(unmarked("func a() -> void:\n\t%s" % line) == {"a":line}, "seen: " + line)
		ck(unmarked("func a() -> void:\n\t%s\n\tworld._invalidate_equipment_static()" % line).is_empty(), "marked: " + line)
		ck(unmarked("func a() -> void:\n\t%s\nfunc b() -> void:\n\tmark_ownership_changed()" % line).has("a"), "another function's mark does not count: " + line)
	for line: String in ["if equipped_items[slot] == worn: return", "var worn: Dictionary = equipped_items[slot]", "if item_instances[id].level == 3: return", "# equipped_items = {}"]:
		ck(unmarked("func a() -> void:\n\t%s" % line).is_empty(), "only read: " + line)
	var found: Dictionary = {}
	var files: Array[String] = scripts("res://scripts")
	for path: String in files:
		var rows: Dictionary = unmarked(FileAccess.get_file_as_string(path))
		for name: String in rows: found[path.trim_prefix("res://") + ":" + name] = rows[name]
	ck(files.size() > 500, "the game's scripts are read: %d" % files.size())
	for key: String in found: ck(REVIEWED.has(key), "%s writes a worn or owned item without announcing it: %s" % [key, found[key]])
	for key: String in REVIEWED: ck(found.has(key), key + " needs no entry here any more")
	print("WORN_CHANGE_MARKS_RESULT ", JSON.stringify({"checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)
