extends RefCounted
## Cumulative523 definitions in the original Land namespace. No inferred instances.
const SOURCE_SHA256: String = "d5192c3c735ff95c6b181bf2d4d77448d8b562fdb28dbd43f897fa4eae1f4832"
const MAX_FILE_BYTES: int = 32 * 1024 * 1024
const CUT_CONDITION_TABLES: Array[String] = ["DateTimes_Taiwanese", "DateTimes_Japanese", "DateTimes_Chinese"]
const SPAWN_HOLD_TABLES: Array[String] = ["NpcSpawnPackSchedulePeriod", "DaynightSpawnPack", "WorldBossRaidView"]
const CHECKED_BYTES = preload("res://scripts/resources/checked_resource_bytes.gd")
var problem: String = ""
var loaded: bool = false
var root: String = ""
var manifest: Dictionary = {}
var manifest_sha256: String = ""
var land: Dictionary = {}
var shard: Dictionary = {}
var contexts: Dictionary = {}
var territories: Dictionary = {}
var npcs: Dictionary = {}
var views_by_pack: Dictionary = {}
var _scoped_land_attributes: Variant = null
var _spawn_holds: Dictionary = {}

func _fail(message: String) -> bool:
	problem = message
	return false

func _object(path: String, spec: Dictionary) -> Dictionary:
	return _checked_object(path, spec).value

static func _checked_object(path: String, spec: Dictionary, require_size: bool = true) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_BYTES or (require_size and file.get_length() != int(spec.get("bytes", -1))): return {"verified":false,"value":{}}
	var input: Dictionary = CHECKED_BYTES.read_json(file, file.get_length(), str(spec.get("sha256", "")))
	if not input.verified: return {"verified":false,"value":{}}
	var value: Variant = input.value
	return {"verified":true,"value":value if value is Dictionary else {}}

func _rows(value: Variant) -> bool:
	if not value is Array: return false
	for row: Variant in value:
		if not row is Dictionary: return false
	return true

func _index(rows: Array) -> Dictionary:
	var result: Dictionary = {}
	for row: Dictionary in rows:
		var id: Variant = row.get("ID")
		if not _integer(id) or result.has(int(id)): return {}
		result[int(id)] = row
	return result

## conditions.json is the same file for every Land: parsed once per verified
## file (path, size and SHA256 are still checked on every load) and shared
## read-only. Readers only hand out duplicates of its rows.
static var _shared_conditions: Dictionary = {}
const VERIFIED = preload("res://scripts/resources/verified_file_memo.gd")

## True when `path` holds bytes with SHA-256 `expected`. Hashed once per
## process and again only when the file's size or modified time changes
## (verified_file_memo.gd, the same rule the original UI pages use); the
## manifest and conditions.json were re-hashed on every shared hit (152 opens
## of manifest.json in one boot + hunt).
static func _pinned(path: String, expected: String) -> bool:
	if expected.is_empty() or not FileAccess.file_exists(path): return false
	if VERIFIED.known(path, expected): return true
	if FileAccess.get_sha256(path) != expected: return false
	VERIFIED.remember(path, expected)
	return true

func _conditions(path: String, spec: Dictionary) -> Dictionary:
	var key: String = path + "|" + str(spec.get("sha256", ""))
	if _shared_conditions.has(key):
		if FileAccess.file_exists(path) and FileAccess.get_size(path) == int(spec.get("bytes", -1)) and _pinned(path, str(spec.get("sha256", ""))): return _shared_conditions[key]
		_shared_conditions.erase(key)
		return {}
	var value: Dictionary = _object(path, spec)
	_shared_conditions.clear()
	if not value.is_empty():
		_pack_cold_tables(value)
		_shared_conditions[key] = value
	return value

## Large condition tables kept as one packed column per field. As rows they
## were the biggest table of the world links (LandAttribute alone ~8,900
## Dictionaries of 8 fields). Reads build the same rows again: names, order,
## values and number types. A table that does not fit (PackedRows.of) stays as
## it is, the calendar as ColdRows below.
const COLUMN_CONDITION_TABLES: Array[String] = ["DateTimes_Korean", "LandAttribute", "ServerLimit", "Prerequisite"]
## Comparison switch for tests: false keeps the rows, the calendar as ColdRows.
static var pack_columns: bool = true

class PackedRows extends RefCounted:
	var names: Array = []
	var kinds := PackedInt32Array() # type of every value of the column
	var columns: Array[PackedInt32Array] = []
	var texts: Array = [] # a text column's different texts, else null
	var count: int = 0

	## Null unless every row has the same fields in the same order and every
	## column one type, its numbers exact in 32 bits.
	static func of(rows: Array) -> PackedRows:
		if rows.is_empty() or not rows[0] is Dictionary or (rows[0] as Dictionary).is_empty(): return null
		var packed := PackedRows.new()
		packed.names = (rows[0] as Dictionary).keys()
		packed.count = rows.size()
		# All values row after row, then each column as a slice of them: the
		# engine copies and compares whole lists, there are 53,000 rows.
		var cells: Array = []
		for row: Variant in rows:
			if not row is Dictionary or (row as Dictionary).keys() != packed.names: return null
			cells.append_array((row as Dictionary).values())
		for index: int in packed.names.size():
			if not packed.names[index] is String or not packed._add(cells.slice(index, cells.size(), packed.names.size())): return null
		return packed

	func _add(values: Array) -> bool:
		var kind: int = typeof(values[0])
		var column: PackedInt32Array
		var codes: Dictionary = {}
		match kind:
			# Lists are equal only when type and value of every entry are.
			TYPE_INT:
				column = PackedInt32Array(values)
				if Array(column) != values: return false
			TYPE_FLOAT:
				var numbers := PackedFloat64Array(values)
				column = PackedInt32Array(values)
				# By bytes, so a negative zero does not pass for a zero.
				if Array(numbers) != values or PackedFloat64Array(Array(column)).to_byte_array() != numbers.to_byte_array(): return false
			TYPE_BOOL, TYPE_STRING:
				column.resize(count)
				for position: int in count:
					var value: Variant = values[position]
					if typeof(value) != kind: return false
					column[position] = codes.get_or_add(value, codes.size()) if kind == TYPE_STRING else int(value)
			_: return false
		kinds.append(kind)
		columns.append(column)
		texts.append(codes.keys() if kind == TYPE_STRING else null)
		return true

	static func int32(value: Variant) -> bool:
		return value >= -2147483648 and value <= 2147483647 and value == int(value)

	func _value(column: int, position: int) -> Variant:
		var raw: int = columns[column][position]
		match kinds[column]:
			TYPE_FLOAT: return float(raw)
			TYPE_BOOL: return raw != 0
			TYPE_STRING: return texts[column][raw]
		return raw

	func row(position: int) -> Dictionary:
		var result: Dictionary = {}
		for column: int in names.size(): result[names[column]] = _value(column, position)
		return result

	func rows() -> Array:
		var result: Array = []
		for position: int in count: result.append(row(position))
		return result

	## The rows whose number `field` equals the number `value`, in table order.
	func rows_where(field: String, value: Variant) -> Array:
		var result: Array = []
		var column: int = names.find(field)
		if column < 0: return result
		if not (kinds[column] in [TYPE_INT, TYPE_FLOAT] and (value is int or value is float)):
			for position: int in count:
				if _value(column, position) == value: result.append(row(position))
			return result
		if not int32(value): return result
		var at: int = columns[column].find(int(value))
		while at >= 0:
			result.append(row(at))
			at = columns[column].find(int(value), at + 1)
		return result

	## {} when absent or when the ID repeats (the ColdRows rule).
	func row_by_id(id: int) -> Dictionary:
		var column: int = names.find("ID")
		if column < 0 or not kinds[column] in [TYPE_INT, TYPE_FLOAT] or not int32(id): return {}
		var at: int = columns[column].find(id)
		return row(at) if at >= 0 and columns[column].find(id, at + 1) < 0 else {}

## Condition tables read only by id (calendar rows of time-limited Lands) are
## kept as one serialized row each instead of ~35,000 resident Dictionaries
## (DateTimes_Korean: 38 MB resident, ~5 MB packed). Rows, order and values
## are unchanged; a read decodes fresh copies (readers always got copies).
const COLD_CONDITION_TABLES: Array[String] = ["DateTimes_Korean"]

class ColdRows extends RefCounted:
	var bytes := PackedByteArray()
	var offsets := PackedInt64Array() # row i = bytes[offsets[i], offsets[i+1])
	var by_id: Dictionary = {} # integer ID -> row position, -1 when the ID repeats
	var count: int = 0
	func row(position: int) -> Dictionary:
		return bytes_to_var(bytes.slice(offsets[position], offsets[position + 1]))
	func rows() -> Array:
		var result: Array = []
		for position: int in count: result.append(row(position))
		return result

static func _pack_cold_tables(value: Dictionary) -> void:
	var tables: Variant = value.get("tables")
	if not tables is Dictionary: return
	for table: String in COLUMN_CONDITION_TABLES if pack_columns else ([] as Array[String]):
		var rows: Variant = (tables as Dictionary).get(table)
		var packed: PackedRows = PackedRows.of(rows) if rows is Array else null
		if packed != null: (tables as Dictionary)[table] = packed
	for table: String in COLD_CONDITION_TABLES:
		var rows: Variant = (tables as Dictionary).get(table)
		if not rows is Array: continue
		var packed := ColdRows.new()
		for position: int in (rows as Array).size():
			var row: Variant = rows[position]
			if not row is Dictionary: return # invalid rows stay as they are (load rejects them)
			packed.offsets.append(packed.bytes.size())
			packed.bytes.append_array(var_to_bytes(row))
			var id: Variant = (row as Dictionary).get("ID")
			if _integer(id): packed.by_id[int(id)] = -1 if packed.by_id.has(int(id)) else position
		packed.offsets.append(packed.bytes.size())
		packed.count = (rows as Array).size()
		(tables as Dictionary)[table] = packed

## Rows of a condition table (packed tables decode to fresh copies).
func _table_rows(table: String) -> Array:
	var value: Variant = contexts.get(table, [])
	return value.rows() if value is ColdRows or value is PackedRows else value

## One condition row by its integer ID, as a copy; {} when absent or when the
## ID repeats (same rule as the calendar index of the portal provider).
func context_row(table: String, id: int) -> Dictionary:
	if not loaded: return {}
	var value: Variant = contexts.get(table, [])
	if value is PackedRows: return (value as PackedRows).row_by_id(id)
	if value is ColdRows:
		var position: int = int((value as ColdRows).by_id.get(id, -1))
		return (value as ColdRows).row(position) if position >= 0 else {}
	var found: Dictionary = {}
	for row: Dictionary in value:
		if _integer(row.get("ID")) and int(row.ID) == id:
			if not found.is_empty(): return {}
			found = row
	return found.duplicate(true)

## One loaded Land per (root, manifest SHA, Land, AssetPath), shared read-only by
## the portal provider, the spawn regions and the spawn policy instead of each
## parsing the same shard. The manifest SHA is rechecked on every hit.
const SHARED_LANDS: int = 4
static var _shared_lands: Dictionary = {}
static var _shared_recent: Array[String] = []
static var shared_problem: String = ""

static func shared_land(path: String, land_id: int, asset_path: String, expected_manifest_sha256: String) -> RefCounted:
	shared_problem = ""
	var key: String = "%s|%s|%d|%s" % [path, expected_manifest_sha256, land_id, asset_path]
	if _shared_lands.has(key):
		var manifest_path: String = path.path_join("manifest.json")
		if _pinned(manifest_path, expected_manifest_sha256):
			_shared_recent.erase(key); _shared_recent.append(key)
			return _shared_lands[key]
		_shared_lands.erase(key); _shared_recent.erase(key)
	var candidate = (load("res://scripts/maps/patch523_world_links.gd") as GDScript).new()
	if not candidate.load_land(path, land_id, asset_path, expected_manifest_sha256):
		shared_problem = str(candidate.problem)
		return null
	_shared_lands[key] = candidate; _shared_recent.append(key)
	while _shared_recent.size() > SHARED_LANDS: _shared_lands.erase(_shared_recent.pop_front())
	return candidate

## The pinned manifest parsed once per process and shared read-only by every
## load_land() (each Land load re-read and re-parsed the same 220 KB file:
## ~170 times in one boot + hunt). Reused only while the file still matches
## its pin at the same size and modified time; otherwise read and verified
## from the bytes again exactly as before.
static var _manifest_cache: Dictionary = {}
static func _shared_manifest(path: String, expected_sha256: String) -> Dictionary:
	var key: String = path + "|" + expected_sha256
	if _manifest_cache.has(key) and VERIFIED.known(path, expected_sha256): return {"verified":true,"value":_manifest_cache[key]}
	_manifest_cache.erase(key)
	var checked: Dictionary = _checked_object(path, {"sha256":expected_sha256}, false)
	if checked.verified:
		var value: Dictionary = checked.value
		value.make_read_only()
		_manifest_cache.clear()
		_manifest_cache[key] = value
		VERIFIED.remember(path, expected_sha256)
	return checked

## Forget shared data (tests that rewrite fixture files in place).
static func reset_shared() -> void:
	_shared_conditions.clear(); _shared_lands.clear(); _shared_recent.clear(); _manifest_cache.clear()

static func _integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value))

func load_land(path: String, land_id: int, asset_path: String, expected_manifest_sha256: String) -> bool:
	loaded = false
	manifest_sha256 = ""
	shard = {}; contexts = {}; land = {}; territories = {}; npcs = {}; views_by_pack = {}
	_scoped_land_attributes = null
	_spawn_holds.clear()
	root = path
	var manifest_path: String = root.path_join("manifest.json")
	var checked: Dictionary = _shared_manifest(manifest_path, expected_manifest_sha256)
	if not checked.verified: return _fail("Cumulative523 manifest is missing or SHA256 differs")
	manifest = checked.value
	if manifest.get("schema") != 1 or manifest.get("source_snapshot") != "patch523" or manifest.get("source_zip_sha256") != SOURCE_SHA256:
		return _fail("Unsupported cumulative523 source identity")
	if not manifest.get("lands") is Dictionary or not manifest.lands.get(str(land_id)) is Dictionary:
		return _fail("Cumulative523 Land is unavailable")
	var spec: Dictionary = manifest.lands[str(land_id)]
	if spec.get("file") != "lands/%d.json" % land_id or spec.get("asset_path") != asset_path:
		return _fail("Land/AssetPath namespace mismatch")
	var candidate: Dictionary = _object(root.path_join(spec.file), spec)
	if candidate.get("schema") != 1 or candidate.get("source_snapshot") != "patch523" or not candidate.get("land") is Dictionary or candidate.land.get("ID") != land_id or candidate.land.get("AssetPath") != asset_path:
		return _fail("Cumulative523 Land shard is missing, corrupt or mismatched")
	for key: String in ["territories", "portals", "spawn_relations", "spawn_views", "npc_classes"]:
		if not _rows(candidate.get(key)): return _fail("Invalid cumulative523 row collection: " + key)
	if not candidate.get("pack_context") is Dictionary or not candidate.get("unresolved_class_view_packs") is Array:
		return _fail("Missing cumulative523 pack contexts")
	var selected_territories: Dictionary = _index(candidate.territories)
	var selected_npcs: Dictionary = _index(candidate.npc_classes)
	if selected_territories.size() != candidate.territories.size() or selected_npcs.size() != candidate.npc_classes.size(): return _fail("Duplicate cumulative523 source identities")
	for territory: Dictionary in candidate.territories:
		if territory.get("LandID") != land_id: return _fail("Foreign Territory in Land shard")
	for relation: Dictionary in candidate.spawn_relations:
		if not _integer(relation.get("TerritoriesID")) or not _integer(relation.get("NpcSpawnPackID")) or not selected_territories.has(int(relation.TerritoriesID)): return _fail("Unresolved spawn Territory")
	var selected_views: Dictionary = {}
	for view: Dictionary in candidate.spawn_views:
		if not _integer(view.get("NpcClassID")) or not selected_npcs.has(int(view.NpcClassID)) or not _integer(view.get("NpcSpawnPackID")): return _fail("Unresolved spawn NpcClass")
		var pack_id: int = int(view.NpcSpawnPackID)
		if not selected_views.has(pack_id): selected_views[pack_id] = []
		selected_views[pack_id].append(view)
	for link: Dictionary in candidate.portals:
		if not link.get("portal") is Dictionary or not link.get("target_territory") is Dictionary or not link.get("target_land") is Dictionary: return _fail("Invalid portal relation")
		if link.portal.get("SourceLandID") != land_id or link.portal.get("TargetTerritoryID") != link.target_territory.get("ID") or link.target_territory.get("LandID") != link.target_land.get("ID"): return _fail("Unresolved portal identity")
	for key: String in ["NpcSpawnPackSchedulePeriod", "DaynightSpawnPack", "WorldBossRaidView", "NpcRepresentativeSpawnView"]:
		if not _rows(candidate.pack_context.get(key)): return _fail("Invalid pack condition rows")
	if not manifest.get("conditions") is Dictionary or manifest.conditions.get("file") != "conditions.json": return _fail("Invalid cumulative523 conditions path")
	var condition_data: Dictionary = _conditions(root.path_join("conditions.json"), manifest.conditions)
	if condition_data.get("schema") != 1 or condition_data.get("source_snapshot") != "patch523" or not condition_data.get("tables") is Dictionary: return _fail("Cumulative523 condition table is missing or corrupt")
	for key: String in ["NpcCategory", "ServerLimit", "WeeklyOpenTimeGroup", "WeeklyOpenTimeGroupSet", "WeeklyOpenTime", "WeeklyOpenTimeEntity", "LandAttribute", "LandAttributeType", "LandTimeLimit", "LandTimeLimitGroup", "LandWeeklyOpenTime", "DateTimes", "DateTimes_Korean", "CompetitionDungeon", "CompetitionDungeonLand", "CompetitionDungeonView", "LandTeleport", "LandTeleportTerritories", "LandTeleportPrerequisite", "Prerequisite", "PrerequisiteType", "WorldBossRaidPrerequisite", "WorldBossRaidPrerequisiteView"]:
		var table_value: Variant = condition_data.tables.get(key)
		if not table_value is ColdRows and not table_value is PackedRows and not _rows(table_value): return _fail("Invalid condition table: " + key)
	for table: String in SPAWN_HOLD_TABLES:
		for row: Dictionary in candidate.pack_context[table]:
			var pack_id: Variant = row.get("NpcSpawnPackID")
			if not _integer(pack_id): return _fail("Invalid spawn condition pack identity: " + table)
			_spawn_holds[int(pack_id)] = true
	shard = candidate
	land = candidate.land
	contexts = condition_data.tables
	# Tables cut from the game (user decision 2026-11-10) are not kept.
	for cut_table: String in CUT_CONDITION_TABLES: contexts.erase(cut_table)
	territories = selected_territories
	npcs = selected_npcs
	views_by_pack = selected_views
	loaded = true
	manifest_sha256 = expected_manifest_sha256
	problem = ""
	if trim_territories: _keep_read_territories()
	return true

## Every reader takes a Territory named by a spawn relation or by one of the
## Land's attribute rows. The others (2,891 of Aden's 4,223) were only checked
## above and are not kept. An ID the source does not have stays absent.
static var trim_territories: bool = true # comparison switch for tests
func _keep_read_territories() -> void:
	var named: Dictionary = {}
	for relation: Dictionary in shard.spawn_relations: named[int(relation.TerritoriesID)] = true
	for row: Dictionary in land_attribute_rows(int(land.ID)): named[int(row.get("TerritoryID", 0))] = true
	var kept: Dictionary = {}
	for id: int in territories:
		if named.has(id): kept[id] = territories[id]
	territories = kept
	shard.territories = kept.values()

static func definition_state(view: Dictionary) -> String:
	# Numeric 0 alone excludes a definition. 1 is not proof of current activation.
	var flag: Variant = view.get("IsSpawn")
	if not _integer(flag): return "UNKNOWN_IS_SPAWN"
	if int(flag) == 0: return "EXPLICIT_IS_SPAWN_0"
	return "DEFINED_IS_SPAWN_1_ACTIVATION_UNKNOWN" if int(flag) == 1 else "CONDITIONAL_OR_UNKNOWN_IS_SPAWN"

func _matching(table: String, field: String, value: Variant) -> Array:
	var kept: Variant = contexts.get(table)
	if kept is PackedRows: return (kept as PackedRows).rows_where(field, value)
	var result: Array = []
	for row: Dictionary in _table_rows(table):
		if row.get(field) == value: result.append(row.duplicate(true))
	return result

func _weekly(group_ids: Array) -> Dictionary:
	var sets: Array = []; var entities: Array = []
	var time_ids: Dictionary = {}
	for row: Dictionary in contexts.get("WeeklyOpenTimeGroupSet", []):
		if row.get("WeeklyOpenTimeGroupId") in group_ids:
			sets.append(row.duplicate(true)); time_ids[row.WeeklyOpenTimeId] = true
	for row: Dictionary in contexts.get("WeeklyOpenTimeEntity", []):
		if time_ids.has(row.get("WeeklyOpenTimeID")): entities.append(row.duplicate(true))
	return {"group_sets": sets, "entities": entities, "evaluation": "RAW_SERVICE_REGION_TIMES; NO_UTC_OR_WEEKDAY_INFERENCE"}

func pack_conditions(pack_id: int) -> Dictionary:
	if not loaded: return {}
	var result: Dictionary = {}; var group_ids: Array = []; var server_ids: Dictionary = {}
	for table: String in shard.pack_context:
		result[table] = []
		for row: Dictionary in shard.pack_context[table]:
			if int(row.NpcSpawnPackID) != pack_id: continue
			result[table].append(row.duplicate(true))
			if row.get("WeeklyOpenTimeGroupID", 0) != 0 and row.WeeklyOpenTimeGroupID not in group_ids: group_ids.append(row.WeeklyOpenTimeGroupID)
	for view: Dictionary in views_by_pack.get(pack_id, []):
		if view.get("ServerLimitSetID", 0) != 0: server_ids[int(view.ServerLimitSetID)] = true
	for row: Dictionary in result.get("NpcRepresentativeSpawnView", []):
		if row.get("ServerLimitSetID", 0) != 0: server_ids[int(row.ServerLimitSetID)] = true
	result.weekly = _weekly(group_ids)
	result.server_limits = []; result.unresolved_server_limit_sets = []
	for set_id: Variant in server_ids:
		var rows: Array = _matching("ServerLimit", "ServerLimitSetID", set_id)
		result.server_limits.append_array(rows)
		if rows.is_empty(): result.unresolved_server_limit_sets.append(set_id)
	result.world_boss_prerequisites = []
	for boss: Dictionary in result.get("WorldBossRaidView", []):
		result.world_boss_prerequisites.append_array(_matching("WorldBossRaidPrerequisite", "WorldBossRaidID", boss.ID))
		result.world_boss_prerequisites.append_array(_matching("WorldBossRaidPrerequisiteView", "BossRaidID", boss.ID))
	return result

## The field only needs to know whether the original pack is conditional.
## Calendar, server and prerequisite details remain available to the inspector.
func has_spawn_hold(pack_id: int) -> bool:
	return loaded and _spawn_holds.has(pack_id)

## The rows of context_rows(table) whose `field` equals `value`.
func context_rows_where(table: String, field: String, value: Variant) -> Array:
	return _matching(table, field, value) if loaded else []

func context_rows(table: String) -> Array:
	# Includes date/prerequisite/category definitions without assigning new semantics.
	if not loaded: return []
	var value: Variant = contexts.get(table, [])
	return value.rows() if value is ColdRows or value is PackedRows else (value as Array).duplicate(true)

## The Land owner reuses references into the verified shared table. Callers
## receive copies of just the applicable rows, in their original order.
func land_attribute_rows(land_id: int) -> Array:
	if not loaded or int(land.ID) != land_id: return []
	if _scoped_land_attributes == null:
		var kept: Variant = contexts.get("LandAttribute")
		var rows: Array = (kept as PackedRows).rows_where("LandID", land_id) if kept is PackedRows else []
		for row: Dictionary in _table_rows("LandAttribute") if not kept is PackedRows else []:
			if int(row.get("LandID", -1)) == land_id: rows.append(row)
		_scoped_land_attributes = rows
	return (_scoped_land_attributes as Array).duplicate(true)

func spawn_evidence(pack_id: int = -1) -> Array:
	var result: Array = []
	if not loaded: return result
	for relation: Dictionary in shard.spawn_relations:
		var current: int = int(relation.NpcSpawnPackID)
		if pack_id >= 0 and current != pack_id: continue
		var classes: Array = []
		for view: Dictionary in views_by_pack.get(current, []):
			classes.append({"view": view.duplicate(true), "npc_class": npcs[int(view.NpcClassID)].duplicate(true), "definition_state": definition_state(view)})
		result.append({"relation": relation.duplicate(true), "territory": territories[int(relation.TerritoriesID)].duplicate(true),
			"classes": classes, "class_link_state": "UNRESOLVED_CLASS_VIEW" if classes.is_empty() else "EXPLICIT_CLASS_VIEW",
			"placement_state": "TERRITORY_DEFINITION_ONLY; INSTANCE_COUNT_POSITION_AND_RESPAWN_UNKNOWN"})
	return result

func portal_evidence() -> Array:
	var result: Array = []
	if not loaded: return result
	for link: Dictionary in shard.portals:
		var entry: Dictionary = link.duplicate(true)
		var target: Dictionary = entry.target_territory
		entry.source_snapshot = "patch523"
		entry.runtime_enabled = false
		entry.arrival_selection = "EXACT_POINT" if target.StartX == target.EndX and target.StartY == target.EndY else "REGION_REQUIRES_ARRIVAL_POLICY"
		entry.reason = "Portal trigger geometry and activation conditions are not supplied by Content"
		result.append(entry)
	return result

func portal_context(portal_id: int) -> Dictionary:
	if not loaded: return {}
	for link: Dictionary in shard.portals:
		if int(link.portal.ID) != portal_id: continue
		var target: Dictionary = link.target_territory
		var lid: int = int(target.LandID)
		var attributes: Array = _matching("LandAttribute", "LandID", lid)
		var time_limits: Array = _matching("LandTimeLimit", "LandID", lid)
		var time_groups: Array = []
		for row: Dictionary in time_limits: time_groups.append_array(_matching("LandTimeLimitGroup", "ID", row.LandTimeLimitGroupID))
		var weekly: Array = _matching("LandWeeklyOpenTime", "LandId", lid)
		var weekly_ids: Array = []
		for row: Dictionary in weekly: weekly_ids.append(row.WeeklyTypeGroupId)
		var separate_routes: Array = []
		for relation: Dictionary in _matching("LandTeleportTerritories", "TerritoryID", target.ID):
			var prerequisites: Array = _matching("LandTeleportPrerequisite", "LandTeleportID", relation.LandTeleportID)
			var definitions: Array = []
			for prerequisite: Dictionary in prerequisites: definitions.append_array(_matching("Prerequisite", "ID", prerequisite.PrerequisiteID))
			separate_routes.append({"relation": relation, "land_teleport": _matching("LandTeleport", "ID", relation.LandTeleportID),
				"prerequisite_links": prerequisites, "prerequisites": definitions,
				"applies_to_portal": "UNVERIFIED_SEPARATE_TRAVEL_ROUTE"})
		var dungeon_links: Array = _matching("CompetitionDungeonLand", "LandID", lid)
		var dungeons: Array = []; var dungeon_views: Array = []
		for row: Dictionary in dungeon_links:
			dungeons.append_array(_matching("CompetitionDungeon", "ID", row.CompetitionDungeonID))
			dungeon_views.append_array(_matching("CompetitionDungeonView", "ID", row.CompetitionDungeonID))
		return {"portal": link.duplicate(true), "target_land_attributes": attributes,
			"attribute_scope": "RAW_LAND_AND_TERRITORY_RULES; NOT_PORTAL_ACTIVATION_OR_COLLISION",
			"land_time_limits": time_limits, "land_time_limit_groups": time_groups,
			"land_weekly_links": weekly, "weekly": _weekly(weekly_ids),
			"competition_dungeon_land": dungeon_links, "competition_dungeons": dungeons,
			"competition_dungeon_views": dungeon_views, "separate_land_teleport_routes": separate_routes}
	return {}

func portal_contract(portal_id: int) -> Dictionary:
	# Content declarations are authoritative; raw packed candidates never land actors.
	if not loaded: return {}
	for link: Dictionary in shard.portals:
		if int(link.portal.ID) != portal_id: continue
		var target: Dictionary = link.target_territory
		var exact: bool = target.StartX == target.EndX and target.StartY == target.EndY
		return {"schema": 1, "source_snapshot": "patch523", "manifest_sha256": manifest_sha256,
			"portal_id": portal_id, "declaration": link.duplicate(true),
			"source_namespace": {"land_id": int(land.ID), "asset_path": str(land.AssetPath)},
			"target_namespace": {"land_id": int(link.target_land.ID), "asset_path": str(link.target_land.AssetPath)},
			"source_point": [link.portal.SourceX, link.portal.SourceY],
			"arrival_kind": "EXACT_POINT" if exact else "REGION_REQUIRES_SELECTION_POLICY",
			"declared_arrival": [target.StartX, target.StartY] if exact else [],
			"declared_region": [target.StartX, target.StartY, target.EndX, target.EndY],
			"conditions": portal_context(portal_id), "portal_cost_known": false,
			"trigger_geometry_known": false, "activation_known": false, "travel_enabled": false}
	return {}
