extends RefCounted
## Verified shop tables and their persistent projection. Offer and purchase code
## consume the staged model through the separate commerce catalog.
const Definitions = preload("res://scripts/resources/current523_definition_rows.gd")
const SCHEMA: String = "twilight.source523.shop.v1"
const SOURCE_SHA256: String = "d5192c3c735ff95c6b181bf2d4d77448d8b562fdb28dbd43f897fa4eae1f4832"
const REQUIRED_TABLES: Array[String] = [
	"MerchantGoods", "MarketPurchase_Korean", "MarketPayment_Korean", "MarketPurchaseProduct",
	"MarketProduct", "MarketProductAdditional", "MarketBonusForPurchase", "MarketPurchaseRestriction",
	"MarketDisplay", "MarketDisplayCategoryType", "MarketPurchaseGroup", "MarketPurchaseServerLimitGroup",
	"Currency", "CurrencyUnitClass", "CurrencyDiscountRate", "CurrencyCode", "Unit", "ServerLimit",
	"DateTimes_Korean", "CumulativePurchase", "CumulativePurchaseStep", "ItemClass", "IntangibleItemClass",
	"Class", "BuffCard", "Reward", "RewardType", "DescData_Korean"]
const MAX_PACK_BYTES: int = 128 * 1024 * 1024
const MAX_EXACT_INTEGER: int = 9007199254740991
const HASH_BATCH_ROWS: int = 128
const FIELDS: Dictionary = {
	"MarketPurchase_Korean":["ID", "MarketPaymentID", "DescID", "DescriptionDescID", "EffectiveFromId", "EffectiveToId", "OnSale"],
	"MarketPayment_Korean":["ID", "UnitID", "ClassID", "Amount", "MarketPaymentTypeID", "ClassChangeDiscount"],
	"MerchantGoods":["ID", "MerchantsID", "ItemClassID", "Amount", "Enchant", "Percentage", "LimitCount", "LimitCountPerAccount", "LimitServerCount", "LimitCountRefreshTypeID", "LimitMinLevel", "LimitMaxLevel", "ClanLevelMin", "LimitMinClanLevel", "AvailableSiegeTime", "LimitNotInSiegeTime", "DaysAfterClanJoin", "LimitDaysAfterClanJoin", "LimitBuffCardID", "LimitRepeatedBuyCardID", "LimitStartTime", "LimitEndTime", "LimitStartHour", "LimitEndHour"],
	"MarketProduct":["ID", "UnitID", "ClassID", "Amount"],
	"MarketProductAdditional":["MarketProductID", "UnitID", "ClassID", "Amount"],
	"MarketPurchaseProduct":["MarketPurchaseID", "MarketProductID"],
	"MarketBonusForPurchase":["MarketPurchaseID", "MarketProductID"],
	"MarketPurchaseRestriction":["MarketPurchaseId", "MarketRestrictionTypeId", "ValueUnitId", "Value", "DurationUnitId", "DurationValue"],
	"MarketPurchaseServerLimitGroup":["MarketPurchaseID", "ServerLimitSetID"],
	"MarketDisplay":["ID", "PurchaseID", "DisplayIndex"],
	"MarketPurchaseGroup":["PurchaseGroupID", "PurchaseID", "Index"],
	"ServerLimit":["ID", "ServerLimitSetID", "WorldNo", "ServiceRegionCode"],
	"DateTimes_Korean":["ID", "Year", "Month", "Day", "Hour", "Minute"],
	"Currency":["ID", "Name", "DescID"],
	"CurrencyUnitClass":["ID", "CurrencyID", "UnitID", "ClassID", "ForGive", "ConsumePriority"],
	"CurrencyDiscountRate":["ID", "CurrencyDiscountID", "CurrencyID", "Rate"],
	"Unit":["ID", "Name"], "DescData_Korean":["ID", "Description"],
	"ItemClass":["ID", "Name", "DescID", "Cost"], "IntangibleItemClass":["ID", "Name"],
	"CumulativePurchase":["ID", "Name", "StartTimeID", "EndTimeID", "DailyRewardID", "ServerLimitsetID"],
	"CumulativePurchaseStep":["ID", "CumulativePurchaseID", "Step", "RewardID"]}
const BOOLEAN_FIELDS: Array[String] = ["OnSale", "ClassChangeDiscount", "LimitCountPerAccount", "AvailableSiegeTime", "LimitNotInSiegeTime", "ForGive"]
const STRING_FIELDS: Array[String] = ["Name", "Description", "ServiceRegionCode"]
const BAKE = preload("res://scripts/resources/current523_bake_cache.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const BAKE_NAME := "source523_shop_input"
var _tables: Dictionary = {}
var _indices: Dictionary = {}
## JOINS table -> key -> rows. An activated model keeps each group as the
## row positions (PackedInt32Array) of its packed table below; an Array of
## row Dictionaries (fixtures) is still read as before.
var _links: Dictionary = {}
## JOINS tables of an activated model, packed (performance, 2026-12-10): all
## rows of a table as var_to_bytes() in one PackedByteArray with their start
## offsets (one more for the end). ~31,000 relation rows held as Dictionaries
## kept ~29 MB resident after world entry; each read decodes a fresh row with
## the same keys, order and values.
var _join_bytes: Dictionary = {}
var _join_offsets: Dictionary = {}
var _retired_offers: Dictionary = {}
## Original-path tables served by the shared definitions reader.
var _shared: Dictionary = {}
const SHARED_ROW_THRESHOLD: int = 20000
## Relation tables grouped into _links by these fields stay in memory; every
## other table is served by the shared definitions reader (columnar, read on
## demand) instead of thousands of resident Dictionaries (phone memory:
## the shop catalog held ~140 MB, 2026-11-14 staging measurement).
const JOINS: Dictionary = {"MarketPurchaseProduct":"MarketPurchaseID", "MarketBonusForPurchase":"MarketPurchaseID",
	"MarketProductAdditional":"MarketProductID", "MarketPurchaseRestriction":"MarketPurchaseId",
	"MarketPurchaseServerLimitGroup":"MarketPurchaseID", "MarketDisplay":"PurchaseID",
	"CurrencyUnitClass":"CurrencyID", "ServerLimit":"ServerLimitSetID", "MarketPurchaseGroup":"PurchaseGroupID"}
var loaded_sha256: String = ""
var model_input_identity: Dictionary = {}
var error: String = ""

static func _pack_arguments() -> Dictionary:
	var result: Dictionary = {"explicit":false,"path":"","sha256":""}
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--source523-shop-pack"):
			result.explicit = true
			if argument.begins_with("--source523-shop-pack="): result.path = argument.trim_prefix("--source523-shop-pack=")
		if argument.begins_with("--source523-shop-sha256"):
			result.explicit = true
			if argument.begins_with("--source523-shop-sha256="): result.sha256 = argument.trim_prefix("--source523-shop-sha256=")
	return result

func available() -> bool:
	return not _tables.is_empty()

func load_pack(path: String, expected_sha256: String) -> bool:
	# Invalid replacements leave the previous registry intact.
	if expected_sha256.length() != 64 or not expected_sha256.is_valid_hex_number(false):
		return _fail("원본 상점 팩 SHA256이 필요합니다")
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_PACK_BYTES:
		return _fail("원본 상점 팩을 읽을 수 없습니다")
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(bytes)
	var actual: String = hash_context.finish().hex_encode()
	if actual != expected_sha256.to_lower(): return _fail("원본 상점 팩 해시가 다릅니다")
	return _load_payload(bytes,actual,{"kind":"twilight.source523.shop-pack-input.v1","payload_sha256":actual,"payload_bytes":bytes.size(),"declared_source_zip_sha256":SOURCE_SHA256})

func load_original() -> bool:
	# Preserve an installed model and never use the original ZIP to bypass an
	# explicitly supplied pack/digest, including empty or malformed arguments.
	if available(): return true
	if _pack_arguments().explicit: return _fail("명시한 원본 상점 팩 입력을 우회하지 않습니다")
	var identity: Dictionary = Definitions.identity()
	if identity.is_empty() or identity.get("source_sha256") != SOURCE_SHA256:
		return _fail("보유 원본523 상점 입력이 없습니다: "+Definitions.problem())
	# The projection below is a pure function of the verified original and this
	# code; the shop model is released between uses, so reopening reads this
	# device's bake (still fully staged/validated by _stage) instead of
	# scanning and hashing the label tables again.
	var source_key: String = Definitions.verified_key()
	if source_key.is_empty(): return _fail("원본 상점 입력 정체를 확인할 수 없습니다")
	# The item projection can explicitly select raw or approved test-item
	# rows. Each mode must read only its own verified shop payload.
	var input_key: String = BAKE.key([source_key, str(Definitions.approximate_test_items)])
	var bake_key: String = BAKE.producer_key(BAKE_NAME, BAKE_NAME, SCHEMA, input_key)
	var baked: Variant = BAKE.read(BAKE_NAME, bake_key)
	if baked is Dictionary and baked.get("tables") is Dictionary and baked.get("provenance") is Dictionary \
			and baked.get("actual") is String and baked.get("identity") is Dictionary and baked.get("shared") is Dictionary \
			and baked.identity.get("archive") == identity and baked.identity.get("payload_sha256") == baked.actual:
		return _stage(baked.tables, baked.provenance, baked.actual, baked.identity, baked.shared, true)
	BOOT_LOG.mark("shop_cold_build")
	var tables: Dictionary = {}
	var provenance: Dictionary = {}
	var shared: Dictionary = {}
	var indices: Dictionary = {}
	var label_ids: Dictionary = {0:true,1:true}
	# Fold label discovery, row validation/indexing, and the canonical JSON
	# digest into one traversal. DescData is last, after all its references.
	# The digest and provenance still describe the full canonical shop payload.
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	var header := {"schema":SCHEMA,"patch":523,"source_zip_sha256":SOURCE_SHA256,"delivery":"PRIVATE_LOCAL_ONLY"}
	var size := _hash_text(hash_context, JSON.stringify(header,"",false,true).trim_suffix("}") + ',"tables":{')
	for table: String in REQUIRED_TABLES:
		var metadata: Dictionary = Definitions.table_metadata(table)
		var member: String = "content/"+table+".json"
		var digest: Variant = metadata.get("sha256")
		if metadata.get("path") != member or metadata.get("version") != 523 or not _integer(metadata.get("bytes")) or not _integer(metadata.get("row_count")) or not digest is String:
			return _fail("원본 상점 표 정체 누락: "+table)
		if int(metadata.bytes)<0 or int(metadata.row_count)<0 or digest.length()!=64 or not digest.is_valid_hex_number(false):
			return _fail("원본 상점 표 정체 오류: "+table)
		var table_reader: Dictionary = Definitions.row_reader(table)
		var count: int = table_reader.count
		if count!=int(metadata.row_count): return _fail("원본 상점 표 행수 불일치: "+table)
		provenance[table] = {"member":member,"bytes":metadata.bytes,"sha256":digest,"source_rows":count,"packed_rows":count}
		var labels := table == "DescData_Korean"
		var stream: bool = count >= SHARED_ROW_THRESHOLD or not JOINS.has(table)
		var selected := PackedInt32Array()
		size += _hash_text(hash_context, ("" if tables.is_empty() else ",") + JSON.stringify(table) + ":[")
		if labels:
			var ids: Variant = Definitions.column(table,"ID")
			if ids.size() != count: return _fail("원본 상점 라벨 ID 오류")
			# The selected label rows stay in the shared reader; only their
			# positions are kept (rows are read back in the same order).
			for index: int in count:
				if not _integer(ids[index]): return _fail("원본 상점 라벨 ID 오류")
				if label_ids.has(int(ids[index])): selected.append(index)
			tables[table] = []
			shared[table] = selected
			provenance[table].packed_rows = selected.size()
		elif stream:
			shared[table] = true
			tables[table] = []
		else:
			tables[table] = Definitions.rows(table)
			if tables[table].size() != count: return _fail("원본 상점 표 행수 불일치: "+table)
		var indexed: Dictionary = {}
		var fields: Array = FIELDS.get(table, ["ID"])
		var borrowed := shared.has(table)
		var row_reader: Callable = table_reader.row
		# Fixed-schema rows can reuse the label column names. Irregular rows
		# still need their own field check, including any additional labels.
		var uniform_fields: PackedStringArray = table_reader.fields
		var label_fields := PackedStringArray()
		for key: String in uniform_fields:
			if _label_field(key): label_fields.append(key)
		var packed_rows: int = int(provenance[table].packed_rows)
		var json_rows := PackedStringArray()
		for index: int in packed_rows:
			var row: Dictionary
			if borrowed:
				row = row_reader.call(selected[index] if labels else index)
			else:
				row = tables[table][index]
			if not labels:
				if uniform_fields.is_empty():
					label_fields.clear()
					for key: String in row:
						if _label_field(key): label_fields.append(key)
				for key: String in label_fields:
					if not _integer(row.get(key)): return _fail("원본 상점 라벨 참조 오류: "+table+"."+key)
					label_ids[int(row[key])] = true
			if not _index_record(table,row,fields,indexed,borrowed): return false
			json_rows.append(JSON.stringify(row,"",false,true))
			if json_rows.size() == HASH_BATCH_ROWS or index + 1 == packed_rows:
				size += _hash_rows(hash_context, json_rows, index + 1 > json_rows.size())
				json_rows.clear()
		indices[table] = _sorted_ids(indexed) if labels else ({} if borrowed else indexed)
		size += _hash_text(hash_context, "]")
	size += _hash_text(hash_context, '},"provenance":' + JSON.stringify(provenance,"",false,true) + "}")
	if size>MAX_PACK_BYTES: return _fail("원본 상점 팩을 읽을 수 없습니다")
	var actual: String = hash_context.finish().hex_encode()
	var input_identity: Dictionary = {"kind":"twilight.source523.original-shop-input.v1","archive":identity,"payload_sha256":actual,"payload_bytes":size,"projection":"tools/shop/build_source523_shop.py"}
	if not _activate(tables,indices,actual,input_identity,shared): return false
	BAKE.write(BAKE_NAME, bake_key, {"tables":tables,"provenance":provenance,"actual":actual,"identity":input_identity,"shared":shared})
	return true

static func _hash_text(context: HashingContext, text: String) -> int:
	var bytes: PackedByteArray = text.to_utf8_buffer()
	context.update(bytes)
	return bytes.size()

## Preserve the original compact row bytes and commas across batch boundaries.
static func _hash_rows(context: HashingContext, rows: PackedStringArray, continued: bool) -> int:
	if rows.is_empty(): return 0
	var size := _hash_text(context, ",") if continued else 0
	return size + _hash_text(context, ",".join(rows))

static func _label_field(key: String) -> bool:
	return key.ends_with("DescID") or key.ends_with("DescId")

func _load_payload(bytes: PackedByteArray, actual: String, input_identity: Dictionary) -> bool:
	# Both inputs share the existing JSON/schema/table/row/relationship staging.
	var parser := JSON.new()
	if parser.parse(bytes.get_string_from_utf8()) != OK: return _fail("상점 팩 JSON 오류")
	var pack: Variant = parser.data
	if not pack is Dictionary or pack.get("schema") != SCHEMA or pack.get("patch") != 523 or pack.get("source_zip_sha256") != SOURCE_SHA256:
		return _fail("검증된 523 상점 팩 형식이 아닙니다")
	var tables: Variant = pack.get("tables")
	var provenance: Variant = pack.get("provenance")
	if not tables is Dictionary or not provenance is Dictionary: return _fail("상점 팩 표 누락")
	return _stage(tables,provenance,actual,input_identity)

## `shared` tables are read from the original definitions reader (same rows,
## same order) instead of `tables`; they are validated here like any other.
## `staged`: these exact inputs already passed _stage on this device (a bake
## written only after success); whole shared original tables, which keep no
## index, are then not re-read row by row.
func _stage(tables: Dictionary, provenance: Dictionary, actual: String, input_identity: Dictionary, shared: Dictionary = {}, staged: bool = false) -> bool:
	var indices: Dictionary = {}
	for table: String in REQUIRED_TABLES:
		if not tables.get(table) is Array or not provenance.get(table) is Dictionary:
			return _fail("상점 팩 표 누락: " + table)
		var count: int = _row_count(table,tables,shared)
		if not _integer(provenance[table].get("packed_rows")) or int(provenance[table].get("packed_rows", -1)) != count:
			return _fail("상점 팩 행수 불일치: " + table)
		var indexed: Dictionary = {}
		if staged and shared.get(table) is bool:
			indices[table] = {}
			continue
		if staged and shared.get(table) is PackedInt32Array:
			# Selected label rows of a bake that already passed this staging:
			# only their sorted IDs are kept, read from the packed ID column.
			# Reading each of these rows back (row_at) cost 2.0 s of a 2.4 s
			# shop open on desktop and ~10 s on the phone (2026-11-17 523.602).
			var column: Variant = Definitions.column(table, "ID")
			if not column is Array and not column is PackedInt64Array and not column is PackedInt32Array and not column is PackedFloat64Array:
				return _fail("상점 팩 ID 열 오류: " + table)
			var ids := PackedInt64Array()
			for position: int in (shared[table] as PackedInt32Array):
				if position < 0 or position >= column.size() or not _integer(column[position]): return _fail("상점 팩 ID 오류: " + table)
				ids.append(int(column[position]))
			ids.sort()
			for at: int in range(1, ids.size()):
				if ids[at] == ids[at - 1]: return _fail("상점 팩 중복 ID: " + table)
			indices[table] = ids
			continue
		var fields: Array = [] if staged else FIELDS.get(table,["ID"])
		var borrowed := shared.has(table)
		for index: int in count:
			var row: Variant = _row_of(table,index,tables,shared)
			if not row is Dictionary: return _fail("상점 팩 행 오류: " + table)
			# Staged bakes already validated these fields before writing their
			# SHA-verified bytes. The indexes still enforce identity uniqueness.
			if not _index_record(table,row,fields,indexed,borrowed): return false
		indices[table] = _sorted_ids(indexed) if shared.get(table) is PackedInt32Array else ({} if borrowed else indexed)
	return _activate(tables,indices,actual,input_identity,shared)

func _index_record(table: String, row: Dictionary, fields: Array, indexed: Dictionary, borrowed: bool) -> bool:
	for field: String in fields:
		if field in STRING_FIELDS:
			if not row.get(field) is String: return _fail("상점 팩 문자열 오류: " + table + "." + field)
		elif field in BOOLEAN_FIELDS:
			if not row.get(field) is bool: return _fail("상점 팩 조건 오류: " + table + "." + field)
		elif not _integer(row.get(field)):
			return _fail("상점 팩 정수 오류: " + table + "." + field)
	if not row.has("ID"): return true # Relation tables have composite keys.
	if not _integer(row.ID) or int(row.ID) < 0: return _fail("상점 팩 ID 오류: " + table)
	var id: int = int(row.ID)
	# Korean payment ID0 contains system rows that must not overwrite each other.
	if table == "MarketPayment_Korean" and id == 0: return true
	var key: Variant = id if borrowed else str(id)
	if indexed.has(key): return _fail("상점 팩 중복 ID: " + table)
	indexed[key] = true if borrowed else row
	return true

static func _sorted_ids(indexed: Dictionary) -> PackedInt64Array:
	var ids := PackedInt64Array()
	for id: int in indexed: ids.append(id)
	ids.sort()
	return ids

func _activate(tables: Dictionary, indices: Dictionary, actual: String, input_identity: Dictionary, shared: Dictionary) -> bool:
	var links: Dictionary = {}
	var joins: Dictionary = JOINS
	var join_bytes: Dictionary = {}
	var join_offsets: Dictionary = {}
	var kept: Dictionary = tables.duplicate(false)
	var kept_indices: Dictionary = indices.duplicate(false)
	for table: String in joins:
		var grouped: Dictionary = {}
		var packed := PackedByteArray()
		var offsets := PackedInt32Array()
		var positions: Dictionary = {}  # str(ID) -> position
		var rows: Array = tables[table]
		for position: int in rows.size():
			var row: Dictionary = rows[position]
			if not _integer(row.get(joins[table])): return _fail("상점 팩 연결 ID 오류: " + table)
			var key: String = str(int(row[joins[table]]))
			# Packed arrays are values: append, then store the array back.
			var group: PackedInt32Array = grouped.get(key, PackedInt32Array())
			group.append(position)
			grouped[key] = group
			offsets.append(packed.size())
			packed.append_array(var_to_bytes(row))
			if row.has("ID") and _integer(row.ID): positions[str(int(row.ID))] = position
		offsets.append(packed.size())
		links[table] = grouped
		join_bytes[table] = packed
		join_offsets[table] = offsets
		# The ID index names the same row by its position.
		var index: Variant = indices.get(table)
		if index is Dictionary and not (index as Dictionary).is_empty():
			var by_position: Dictionary = {}
			for id: Variant in index:
				var at: int = int(positions.get(str(id), -1))
				if at < 0 or not is_same(index[id], rows[at]): return _fail("상점 팩 색인 오류: " + table)
				by_position[id] = at
			kept_indices[table] = by_position
		kept[table] = []
	_tables = kept
	_indices = kept_indices
	_links = links
	_server_allowed = {}
	_join_bytes = join_bytes
	_join_offsets = join_offsets
	_retired_offers.clear()
	_shared = shared.duplicate()
	loaded_sha256 = actual
	model_input_identity = input_identity.duplicate(true)
	error = ""
	return true

func _fail(message: String) -> bool:
	error = message
	return false

static func _integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value)) <= MAX_EXACT_INTEGER and float(value) == floorf(float(value))

## Rows of a staged table: in `tables`, every row of the shared reader
## (shared[table] == true) or the selected positions (PackedInt32Array).
static func _row_count(table: String, tables: Dictionary, shared: Dictionary) -> int:
	if not shared.has(table): return (tables[table] as Array).size()
	return (shared[table] as PackedInt32Array).size() if shared[table] is PackedInt32Array else Definitions.row_count(table)

static func _row_of(table: String, index: int, tables: Dictionary, shared: Dictionary) -> Variant:
	if not shared.has(table): return tables[table][index]
	return Definitions.row_at(table, (shared[table] as PackedInt32Array)[index] if shared[table] is PackedInt32Array else index)

func rows(table: String) -> Array:
	if _shared.get(table) is PackedInt32Array:
		var selected: Array = []
		for index: int in (_shared[table] as PackedInt32Array): selected.append(Definitions.row_at(table,index))
		return selected
	if _shared.has(table): return Definitions.rows(table)
	if _join_offsets.has(table):
		var all: Array = []
		var offsets: PackedInt32Array = _join_offsets[table]
		for position: int in offsets.size() - 1: all.append(_join_row(table, position))
		return all
	return _tables.get(table, []).duplicate(true)

## A fresh copy of row `position` of a packed JOINS table.
func _join_row(table: String, position: int) -> Dictionary:
	var offsets: PackedInt32Array = _join_offsets[table]
	var packed: PackedByteArray = _join_bytes[table]
	return bytes_to_var(packed.slice(offsets[position], offsets[position + 1]))

## The JOINS rows grouped under `id`, in table order (fresh copies of packed
## rows; a fixture's own Array as it is).
func _link_rows(table: String, id: int) -> Array:
	var group: Variant = _links.get(table, {}).get(str(id), [])
	if not group is PackedInt32Array: return group
	var positions: PackedInt32Array = group
	var result: Array = []
	for position: int in positions: result.append(_join_row(table, position))
	return result

## The original definitions index preserves the full table's order. An
## explicitly supplied shop pack keeps its own verified rows and ordering.
func market_purchases_matching(ids: Dictionary) -> Array:
	if ids.is_empty(): return []
	if _shared.get("MarketPurchase_Korean") == true:
		return Definitions.rows_matching("MarketPurchase_Korean", "ID", ids)
	var result: Array[Dictionary] = []
	for row: Dictionary in rows("MarketPurchase_Korean"):
		if ids.has(int(row.ID)): result.append(row)
	return result

func merchant_goods_matching(ids: Dictionary) -> Array:
	if ids.is_empty(): return []
	if _shared.get("MerchantGoods") == true:
		return Definitions.rows_matching("MerchantGoods", "MerchantsID", ids)
	var result: Array[Dictionary] = []
	for row: Dictionary in rows("MerchantGoods"):
		if ids.has(int(row.get("MerchantsID", 0))): result.append(row)
	return result

func record(table: String, id: int) -> Dictionary:
	if _shared.has(table):
		if _shared[table] is PackedInt32Array and not _selected_has(table, id): return {}
		var matches: Array[Dictionary] = Definitions.related(table, "ID", id)
		return matches[0] if matches.size() == 1 and id >= 0 else {}
	var indexed: Variant = _indices.get(table, {}).get(str(id), {})
	if indexed is int and _join_offsets.has(table): return _join_row(table, indexed)
	return (indexed as Dictionary).duplicate(true) if indexed is Dictionary else {}

func _selected_has(table: String, id: int) -> bool:
	var ids: Variant = _indices.get(table)
	if ids is PackedInt64Array:
		var at: int = (ids as PackedInt64Array).bsearch(id)
		return at < (ids as PackedInt64Array).size() and (ids as PackedInt64Array)[at] == id
	return ids is Dictionary and (ids as Dictionary).has(str(id))

## Whether ServerLimit set `id` names this server; `rows_allow` answers for the
## set's rows (current523_server_profile.rows_allow). The packed rows never change
## while the table is loaded, so each set is read once per server: opening the
## market asked for 576 offers and unpacked 102,660 rows of a few sets.
var _server_allowed: Dictionary = {}
func server_set_allows(id: int, region: String, world_no: int, rows_allow: Callable) -> bool:
	if not _links.get("ServerLimit", {}).get(str(id), []) is PackedInt32Array:
		return rows_allow.call(_related("ServerLimit", id), region, world_no)
	var key: String = "%d|%s|%d" % [id, region, world_no]
	if not _server_allowed.has(key): _server_allowed[key] = rows_allow.call(_related("ServerLimit", id), region, world_no)
	return _server_allowed[key]

func _related(table: String, id: int) -> Array:
	var group: Variant = _links.get(table, {}).get(str(id), [])
	return _link_rows(table, id) if group is PackedInt32Array else (group as Array).duplicate(true)

func _definition_record(table: String, id: int) -> Dictionary:
	return record(table,id) if available() else Definitions.row(table,id)

func _definition_related(table: String, field: String, id: int) -> Array:
	if not available() or (_shared.has(table) and not _shared[table] is PackedInt32Array and Definitions.integer_field(table,field)): return Definitions.related(table,field,id)
	var result: Array = []
	if _shared.get(table) is PackedInt32Array:
		for row: Dictionary in rows(table):
			if _integer(row.get(field)) and int(row[field]) == id: result.append(row)
		return result
	if _shared.has(table):
		for index: int in Definitions.row_count(table):
			var row: Dictionary = Definitions.row_at(table,index)
			if _integer(row.get(field)) and int(row[field]) == id: result.append(row)
		return result
	if _join_offsets.has(table):
		# The rows grouped by this table's own join field, in table order.
		if JOINS.get(table) == field: return _link_rows(table, id)
		for row: Dictionary in rows(table):
			if _integer(row.get(field)) and int(row[field]) == id: result.append(row)
		return result
	for row: Dictionary in _tables.get(table,[]):
		if _integer(row.get(field)) and int(row[field]) == id: result.append(row.duplicate(true))
	return result
