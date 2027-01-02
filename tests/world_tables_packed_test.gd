extends SceneTree
## The world tables kept smaller answer exactly like the full ones: condition
## tables as packed columns, a Land's read Territories only, parked slots as
## packed ids, the minimap picture only while a world is open and the first UI
## scene of a scope on the shared records. Synthetic data, then the original
## tables when the pack is present.
const LINKS = preload("res://scripts/maps/patch523_world_links.gd")
const POPULATION = preload("res://scripts/maps/field_population.gd")
const SOURCE = preload("res://scripts/maps/source_population.gd")
const IMAGES = preload("res://scripts/maps/current523_map_images.gd")
const SCENE = preload("res://scripts/ui/original_ui/sprite_scene.gd")
const PROVIDER = preload("res://scripts/maps/current523_source_portal_provider.gd")
const SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("WORLD_TABLES_PACKED_FAIL: ", label)

func same(a: Variant, b: Variant) -> bool:
	return var_to_bytes(a) == var_to_bytes(b)

func columns() -> void:
	var rows: Array = []
	for index: int in 60:
		rows.append({"ID": 100 + index % 50, "LandID": float(index % 7), "Open": index % 3 == 0, "Region": ["KR", "TW", ""][index % 3], "Value": [-2147483648, 0, 2147483647][index % 3]})
	var packed: Variant = LINKS.PackedRows.of(rows)
	check(packed != null and same(packed.rows(), rows), "rows, field order, values and types are restored")
	for probe: Array in [["ID", 105], ["ID", 105.0], ["ID", 105.5], ["ID", 1 << 32 | 105], ["LandID", 3], ["LandID", 3.0], ["LandID", -1], ["Open", true], ["Region", "TW"], ["Value", 2147483647], ["None", 1]]:
		var expected: Array = rows.filter(func(row: Dictionary) -> bool: return row.has(probe[0]) and row[probe[0]] == probe[1])
		check(same(packed.rows_where(probe[0], probe[1]), expected), "the rows of %s: %d" % [probe, expected.size()])
	check(same(packed.row_by_id(120), rows[20]) and packed.row_by_id(105).is_empty() and packed.row_by_id(7).is_empty() and packed.row_by_id(1 << 32 | 120).is_empty(), "one row by ID; a repeated, missing or too large one answers nothing")
	packed.row(0).ID = 9
	check(same(packed.row(0), rows[0]), "a row is a copy")
	for bad: Variant in [[], [{}], [1], [{"A": 1}, {"B": 1}], [{"A": 1, "B": 1}, {"B": 1, "A": 1}], [{"A": 1}, {"A": 1.0}], [{"A": 1.0}, {"A": 1}], [{"A": 1}, {"A": true}], [{"A": "1"}, {"A": 1}], [{"A": 1.5}], [{"A": -0.0}], [{"A": NAN}], [{"A": 1 << 31}], [{"A": null}], [{"A": []}], [{1: 1}]]:
		check(LINKS.PackedRows.of(bad) == null, "left as it is: %s" % [bad])
	# A table that does not fit stays a list, the calendar one row each.
	var tables: Dictionary = {"LandAttribute": [{"ID": 1}, {"Name": "x"}], "DateTimes_Korean": [{"ID": 1}, {"Name": "x"}], "ServerLimit": rows.duplicate(true), "Prerequisite": []}
	LINKS._pack_cold_tables({"tables": tables})
	check(tables.LandAttribute is Array and tables.Prerequisite is Array and tables.DateTimes_Korean is LINKS.ColdRows and tables.ServerLimit is LINKS.PackedRows, "each table in the form it fits")

func write_json(path: String, value: Dictionary) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value)); file.close()
	return {"file": path.get_file(), "sha256": FileAccess.get_sha256(path), "bytes": FileAccess.get_file_as_bytes(path).size()}

func fixture() -> Dictionary:
	var path: String = "user://world-tables-packed"
	DirAccess.make_dir_recursive_absolute(path.path_join("lands"))
	var territories: Array = []
	for id: int in [86, 80, 84, 81, 82]: territories.append({"ID": id, "LandID": 4, "StartX": id, "StartY": 0, "EndX": id + 2, "EndY": 2, "Name": "t%d" % id})
	var shard: Dictionary = {"schema": 1, "source_snapshot": "patch523", "land": {"ID": 4, "AssetPath": "Aden/"}, "territories": territories,
		"portals": [{"portal": {"ID": 12, "SourceLandID": 4, "SourceX": 1, "SourceY": 2, "TargetTerritoryID": 82}, "target_territory": territories[4], "target_land": {"ID": 4, "AssetPath": "Aden/"}}],
		"spawn_relations": [{"ID": 1, "NpcSpawnPackID": 11, "TerritoriesID": 81}, {"ID": 2, "NpcSpawnPackID": 11, "TerritoriesID": 80}],
		"spawn_views": [{"ID": 1, "NpcSpawnPackID": 11, "NpcClassID": 90, "IsSpawn": 1, "ServerLimitSetID": 3}], "npc_classes": [{"ID": 90, "Name": "n"}], "unresolved_class_view_packs": [],
		"pack_context": {"NpcSpawnPackSchedulePeriod": [], "DaynightSpawnPack": [], "WorldBossRaidView": [], "NpcRepresentativeSpawnView": []}}
	var spec: Dictionary = write_json(path.path_join("lands/4.json"), shard)
	spec.file = "lands/4.json"; spec.asset_path = "Aden/"
	var tables: Dictionary = {}
	for name: String in ["NpcCategory", "ServerLimit", "WeeklyOpenTimeGroup", "WeeklyOpenTimeGroupSet", "WeeklyOpenTime", "WeeklyOpenTimeEntity", "LandAttribute", "LandAttributeType", "LandTimeLimit", "LandTimeLimitGroup", "LandWeeklyOpenTime", "DateTimes", "DateTimes_Korean", "CompetitionDungeon", "CompetitionDungeonLand", "CompetitionDungeonView", "LandTeleport", "LandTeleportTerritories", "LandTeleportPrerequisite", "Prerequisite", "PrerequisiteType", "WorldBossRaidPrerequisite", "WorldBossRaidPrerequisiteView"]: tables[name] = []
	tables.ServerLimit = [{"ID": 1, "ServerLimitSetID": 3, "ServiceRegionCode": "KR", "WorldNo": 1}, {"ID": 2, "ServerLimitSetID": 3, "ServiceRegionCode": "TW", "WorldNo": 1}, {"ID": 3, "ServerLimitSetID": 4, "ServiceRegionCode": "KR", "WorldNo": 2}]
	tables.LandAttributeType = [{"ID": 5, "Name": "NoTeleport", "UnitID": 20}]
	# 999 names a Territory the Land does not have, 84 one no spawn names.
	tables.LandAttribute = [{"ID": 1, "LandID": 4, "TerritoryID": 84, "LandAttributeTypeID": 5, "Value": 1}, {"ID": 2, "LandID": 9, "TerritoryID": 86, "LandAttributeTypeID": 5, "Value": 1}, {"ID": 3, "LandID": 4, "TerritoryID": 999, "LandAttributeTypeID": 5, "Value": 1}]
	tables.LandTeleportTerritories = [{"ID": 1, "LandTeleportID": 31, "TerritoryID": 82}]
	tables.LandTeleportPrerequisite = [{"LandTeleportID": 31, "PrerequisiteID": 32}]
	tables.Prerequisite = [{"ID": 31, "Value": 1}, {"ID": 32, "Value": 91}]
	tables.DateTimes_Korean = [{"ID": 5, "Year": 2024}, {"ID": 6, "Year": 2025}, {"ID": 6, "Year": 2026}]
	var manifest: Dictionary = {"schema": 1, "source_snapshot": "patch523", "source_zip_sha256": LINKS.SOURCE_SHA256, "lands": {"4": spec}, "conditions": write_json(path.path_join("conditions.json"), {"schema": 1, "source_snapshot": "patch523", "tables": tables})}
	return {"root": path, "sha": write_json(path.path_join("manifest.json"), manifest).sha256}

## The same Land read both ways: [full, packed].
func both(root_path: String, id: int, asset: String, sha: String) -> Array:
	var result: Array = []
	for packed: bool in [false, true]:
		LINKS.reset_shared()
		LINKS.pack_columns = packed
		LINKS.trim_territories = packed
		var links: RefCounted = LINKS.new()
		check(links.load_land(root_path, id, asset, sha), "Land %d loads: %s" % [id, links.problem])
		result.append(links)
	LINKS.reset_shared()
	return result

class Host extends RefCounted:
	var data: Dictionary = {}

## Every read of a Land is the same in both forms.
func compare(full: RefCounted, packed: RefCounted, label: String) -> void:
	for table: String in full.contexts: check(same(full.context_rows(table), packed.context_rows(table)), "%s: every row of %s" % [label, table])
	for world_no: Variant in [1, 1.0, 2, 77, 1.5]: check(same(full.context_rows_where("ServerLimit", "WorldNo", world_no), packed.context_rows_where("ServerLimit", "WorldNo", world_no)) and same(packed.context_rows_where("ServerLimit", "WorldNo", world_no), full.context_rows("ServerLimit").filter(func(row: Dictionary) -> bool: return row.get("WorldNo") == world_no)), "%s: server rows of world %s" % [label, world_no])
	check(full.contexts.keys() == packed.contexts.keys(), "%s: the same tables" % label)
	for id: int in [0, 5, 6, 31, 32, 77]:
		for table: String in LINKS.COLUMN_CONDITION_TABLES: check(same(full.context_row(table, id), packed.context_row(table, id)), "%s: %s %d" % [label, table, id])
	var land_id: int = int(full.land.ID)
	check(same(full.land_attribute_rows(land_id), packed.land_attribute_rows(land_id)) and packed.land_attribute_rows(land_id + 1).is_empty(), "%s: attribute rows" % label)
	check(same(full.spawn_evidence(), packed.spawn_evidence()), "%s: spawn evidence" % label)
	check(same(full.portal_evidence(), packed.portal_evidence()), "%s: portals" % label)
	for link: Dictionary in full.shard.portals: check(same(full.portal_contract(int(link.portal.ID)), packed.portal_contract(int(link.portal.ID))), "%s: portal %d" % [label, int(link.portal.ID)])
	for pack_id: int in full.views_by_pack: check(same(full.pack_conditions(pack_id), packed.pack_conditions(pack_id)), "%s: pack %d" % [label, pack_id])
	var order: Array = full.territories.keys().filter(func(id: int) -> bool: return packed.territories.has(id))
	check(order == packed.territories.keys() and packed.shard.territories.size() == order.size() and order.all(func(id: int) -> bool: return same(full.territories[id], packed.territories[id])), "%s: the kept Territories are the source's, in its order" % label)
	# Named by a reader: a relation or an attribute row.
	var named: Array = full.shard.spawn_relations.map(func(row: Dictionary) -> int: return int(row.TerritoriesID))
	named.append_array(full.land_attribute_rows(land_id).map(func(row: Dictionary) -> int: return int(row.get("TerritoryID", 0))))
	check(named.all(func(id: int) -> bool: return full.territories.has(id) == packed.territories.has(id)), "%s: a named Territory is there exactly when the source has it" % label)
	# The attribute rules of every named area, at its corner and just outside.
	var provider: RefCounted = PROVIDER.new()
	var rules: bool = true
	var cells: Array = [Vector2i.ZERO]
	for id: int in named:
		if full.territories.has(id): cells.append_array([Vector2i(int(full.territories[id].StartX), int(full.territories[id].StartY)), Vector2i(int(full.territories[id].EndX) + 1, int(full.territories[id].EndY))])
	for index: int in range(0, cells.size(), maxi(1, cells.size() / 60)):
		rules = rules and same(provider._attribute_evaluation(full, land_id, cells[index], 50), provider._attribute_evaluation(packed, land_id, cells[index], 50))
	check(rules, "%s: the attribute rules at %d cells" % [label, cells.size()])

func lands() -> void:
	var spec: Dictionary = fixture()
	var pair: Array = both(spec.root, 4, "Aden/", spec.sha)
	compare(pair[0], pair[1], "fixture")
	check(pair[0].contexts.LandAttribute is Array and pair[1].contexts.LandAttribute is LINKS.PackedRows, "the switch picks the form")
	check(pair[1].territories.keys() == [80, 84, 81] and pair[0].territories.size() == 5, "Territories nothing names are not kept: %s" % [pair[1].territories.keys()])
	check(pair[1].pack_conditions(11).server_limits.size() == 2, "the server rows of a set")

## The old form of field_population._park_buckets: key -> {slot id: slot}.
class OldParking extends "res://scripts/maps/field_population.gd":
	var near: Variant = null
	var old_keys: Dictionary = {}
	var old_buckets: Dictionary = {}
	func _near_park_key() -> Variant: return near
	func _reset_parking() -> void:
		super._reset_parking()
		old_keys.clear(); old_buckets.clear()
	func _park(candidates: Array) -> void:
		var parked_now: Dictionary = {}
		for slot: Dictionary in candidates:
			var id: int = int(slot.slot_id)
			if old_keys.has(id) or is_instance_valid(slot.monster) or float(slot.remaining) > 0.0 or str(slot.region.get("mode","")) == "boss": continue
			var keys: Array = SOURCE.park_keys_for(slot.region.source_rect)
			old_keys[id] = keys
			_parked[id] = true
			for key: Variant in keys:
				if not old_buckets.has(key): old_buckets[key] = {}
				old_buckets[key][id] = slot
			parked_now[id] = true
		if parked_now.is_empty() or not _visit_ready: return
		_visit = _visit.filter(func(slot: Dictionary) -> bool: return not parked_now.has(int(slot.slot_id)))
	func _unpark_near() -> void:
		if near == null or not old_buckets.has(near): return
		var returning: Array = (old_buckets[near] as Dictionary).values()
		for slot: Dictionary in returning:
			var id: int = int(slot.slot_id)
			for other: Variant in old_keys[id]:
				old_buckets[other].erase(id)
				if old_buckets[other].is_empty(): old_buckets.erase(other)
			old_keys.erase(id)
			_parked.erase(id)
		if not _visit_ready: return
		_visit.append_array(returning)
		_visit.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.slot_id) < int(b.slot_id))

class NewParking extends "res://scripts/maps/field_population.gd":
	var near: Variant = null
	func _near_park_key() -> Variant: return near
	func _park_keys(region: Dictionary) -> Array: return SOURCE.park_keys_for(region.source_rect)

func parking() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 523
	var old := OldParking.new()
	var now := NewParking.new()
	for index: int in 300:
		var region: Dictionary = {"mode": "boss" if index % 29 == 0 else "normal", "source_rect": Rect2i(random.randi_range(0, 900), random.randi_range(0, 900), random.randi_range(1, 200), random.randi_range(1, 200))}
		for owner: POPULATION in [old, now]: owner.slots.append({"region": region, "slot_id": index, "monster": null, "remaining": float(index % 5 == 0)})
	var same_list: bool = true
	var sizes: Dictionary = {}
	for turn: int in 200:
		var near: Variant = SOURCE.park_key_for(Vector2(random.randf_range(0, 900), random.randf_range(0, 900))) if turn % 9 else null
		var changed: int = random.randi_range(0, 299)
		var grow: bool = turn in [70, 140]
		var lists: Array = []
		for owner: POPULATION in [old, now]:
			owner.near = near
			owner.slots[changed].remaining = 0.0 if turn % 2 else 3.0
			if grow: owner.slots.append({"region": {"mode": "normal", "source_rect": Rect2i(0, 0, 50, 50)}, "slot_id": owner.slots.size(), "monster": null, "remaining": 0.0})
			owner._unpark_near()
			var visit: Array = owner._wake_list().duplicate()
			owner._park(visit)
			lists.append([visit.map(func(slot: Dictionary) -> int: return slot.slot_id), owner._wake_list().map(func(slot: Dictionary) -> int: return slot.slot_id), owner.parked_count()])
		same_list = same_list and lists[0] == lists[1]
		sizes[lists[1][2]] = true
	check(same_list and sizes.size() > 5, "200 wakes visit and park the same slots in the same order: %d counts" % sizes.size())
	var total: int = 0
	for key: Variant in now._park_buckets:
		var ids: Array = Array(now._park_buckets[key])
		total += ids.size()
		check(now._park_buckets[key] is PackedInt32Array and ids.all(func(id: int) -> bool: return ids.count(id) == 1), "a slot is listed once under %s" % key)
	check(total > 300, "slots lie under several keys")
	# A slot that is not at its own place cannot be listed by id: it stays.
	now.slots = [{"region": {"mode": "normal", "source_rect": Rect2i(0, 0, 9, 9)}, "slot_id": 4, "monster": null, "remaining": 0.0}]
	now._park(now._wake_list().duplicate())
	check(now.parked_count() == 0 and now._wake_list().size() == 1, "a slot outside its place stays on the sweep")
	old.free(); now.free()

func pictures() -> void:
	var art := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	IMAGES._cache["left"] = {"pack": null, "native_image": art}
	check(FileAccess.get_file_as_string("res://scripts/world.gd").get_slice("func _release_shared_tables()", 1).get_slice("\nfunc ", 0).contains("current523_map_images.gd\").clear_cache()"), "leaving the world releases the picture")
	IMAGES.clear_cache()
	check(IMAGES._cache.is_empty(), "nothing is kept")

class ScopePack extends RefCounted:
	var manifest: Dictionary = {}
	var manifest_sha256: String = "a".repeat(64)
	func scene(_member: String) -> Dictionary:
		return {"nodeTree": {"_offset": 1, "classname": "Node", "options": {"name": "root"}, "children": [{"_offset": 2, "classname": "Sprite", "options": {"name": "kept"}, "children": []}]}}

func scenes() -> void:
	SCENE._scoped_trees.clear()
	var pack := ScopePack.new()
	var source: PackedByteArray = var_to_bytes(pack.scene(""))
	# The first scene of a scope, with a project root's own options.
	var first = SCENE.new()
	first._requested_source_nodes = [2] as Array[int]
	first._project_root_options = {"name": "outer"}
	first.configure(pack, "UI/Test.csb", true)
	var tree: Dictionary = SCENE._scoped_trees.values()[0][1]
	check(tree.nodeTree.options.name == "root" and not is_same(first.source_tree, tree), "the first scene's root options stay its own")
	check(var_to_bytes(pack.scene("")) == source, "the pack's record is untouched")
	first.free()
	SCENE._scoped_trees.clear()

func original() -> bool:
	var root_path: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--source523-pack="): root_path = argument.trim_prefix("--source523-pack=").path_join("world_links")
	if root_path.is_empty() or not FileAccess.file_exists(root_path.path_join("manifest.json")): return false
	var sha: String = FileAccess.get_sha256(root_path.path_join("manifest.json"))
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(root_path.path_join("manifest.json")))
	for id: int in [4, 48774, 49324]:
		var asset: String = str(manifest.lands[str(id)].asset_path)
		var pair: Array = both(root_path, id, asset, sha)
		compare(pair[0], pair[1], "Land %d" % id)
		for table: String in LINKS.COLUMN_CONDITION_TABLES: check(pair[1].contexts[table] is LINKS.PackedRows, "the original %s is packed" % table)
		var hosts: Array = []
		for links: RefCounted in pair:
			var host := Host.new()
			host.data = {"source_land_id": id}
			var summary: Dictionary = SPAWNS.apply(host, links)
			hosts.append([summary, host.data])
		check(hosts[0][0].ok and same(hosts[0], hosts[1]), "Land %d: the same monster regions: %d" % [id, int(hosts[1][0].regions)])
		print("WORLD_TABLES_PACKED ", JSON.stringify({"land": id, "territories": [pair[0].territories.size(), pair[1].territories.size()]}))
	return true

func _initialize() -> void:
	columns()
	lands()
	parking()
	pictures()
	scenes()
	var ran: bool = original()
	LINKS.reset_shared()
	print("WORLD_TABLES_PACKED_RESULT ", JSON.stringify(PRESENCE.partial({"checks": checks, "failures": failures}, ran, "original world tables in both forms")))
	quit(0 if failures.is_empty() else 1)
