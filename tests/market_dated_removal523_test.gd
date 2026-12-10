extends SceneTree
## No-pack synthetic test (2026-12-10, market_removal_policy523.gd): the
## dated-deletion removal ("-MM/DD 삭제", removed_items523) no longer hides
## original market offers that still sell, the Package tab sells every
## displayed row (user decision PACKAGE_SELL_ALL_USER_DECISION_20261210), other
## tabs list only inside their sale window, and the base retired list that
## catalog registration and the sealed bakes read never depends on the clock.
## ItemClass IDs below are real removed_items523 members (so the removal bit is
## the real one); every row, name, date and price is a synthetic fixture.
## The fake Host carries the world methods the runtime's install/resolve paths
## call: with the original pack those paths reach
## source523_cash_packages.native_equipment/native_record and
## patch523_item_inventory.period_record, which read
## world._catalog_item_from_source_id (answered here by world.gd's own index
## contract over the Host catalog). A SCRIPT ERROR anywhere in the run (e.g. a
## method the Host lacks) fails the test through the ScriptErrors logger
## instead of only being logged.
const Runtime = preload("res://scripts/shop/source523_shop_runtime.gd")
const Catalog = preload("res://scripts/shop/source523_shop_catalog.gd")
const POLICY = preload("res://scripts/shop/market_removal_policy523.gd")
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const RUNTIME_RETIRED = preload("res://scripts/loot/retired_runtime_items523.gd")
const REMOVED = preload("res://scripts/loot/removed_items523.gd")
const Writer = preload("res://scripts/skills/save_writer.gd")
## 366184/366204: Package-tab boxes; 366224: in-period non-Package offer;
## 374534: ended non-Package offer (deletion 12/31 not yet passed on 12/10);
## 374654: dated item in no offer.
const PKG_ENDED := 366184
const PKG_OFF_SALE := 366204
const OPEN_ITEM := 366224
const ENDED_ITEM := 374534
const LOOSE_ITEM := 374654
var checks: int = 0
var failures: int = 0

## Collects the engine SCRIPT ERRORs of this run (Logger callbacks may come
## from any thread).
class ScriptErrors extends Logger:
	var mutex := Mutex.new()
	var lines: Array = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT: return
		var where: String = "%s:%d %s" % [file, line, function]
		for backtrace: ScriptBacktrace in script_backtraces:
			if backtrace != null and backtrace.get_frame_count() > 0:
				where = "%s:%d %s" % [backtrace.get_frame_file(0), backtrace.get_frame_line(0), backtrace.get_frame_function(0)]
				break
		mutex.lock()
		lines.append("%s @ %s" % [rationale if not rationale.is_empty() else code, where])
		mutex.unlock()
	func _log_message(_message: String, _error: bool) -> void: pass
	func count() -> int:
		mutex.lock()
		var result: int = lines.size()
		mutex.unlock()
		return result
	func first(limit: int) -> Array:
		mutex.lock()
		var result: Array = lines.slice(0, limit)
		mutex.unlock()
		return result

class Host extends Node:
	var inventory: Dictionary = {"다이아":100000}
	var gold: int = 10000
	var level: int = 80
	var patch523_owner_state_problem: String = ""
	var item_instances: Dictionary = {}
	var next_item_instance_id: int = 1
	var pending_map_save_record: Dictionary = {}
	var item_db: Array = []
	var catalog_db: Dictionary = {"아이템":[]}
	var item_weight_index: Dictionary = {}
	var catalog_item_by_source_id: Dictionary = {}
	var catalog_item_variant_count: Dictionary = {} # world.gd: name -> count
	var item_life523 = preload("res://scripts/loot/item_life523.gd").new()
	var _source_index_size: int = -1
	## Every sourceId the runtime asked for -> whether a record answered.
	var source_lookups: Dictionary = {}
	var source_shop
	var path: String = "user://market-dated-removal-unit.json"
	func _find_catalog_item_record(name: String) -> Dictionary:
		for row: Dictionary in catalog_db["아이템"] + item_db:
			if row.name == name: return row
		return {}
	func _index_item_weights() -> void:
		for row: Dictionary in catalog_db["아이템"] + item_db: item_weight_index[str(row.name)] = int(row.get("weight",3))
		_index_source_ids()
	## world.gd contract (_index_catalog / _catalog_item_from_source_id): the
	## first catalog_db["아이템"] record with this sourceId, else {}. The index
	## is rebuilt when the catalog grew (install only appends).
	func _index_source_ids() -> void:
		var rows: Array = catalog_db["아이템"]
		if rows.size() == _source_index_size: return
		catalog_item_by_source_id.clear()
		catalog_item_variant_count.clear()
		for row: Variant in rows:
			if not row is Dictionary: continue
			var source_id: String = str(row.get("sourceId", ""))
			if source_id != "" and not catalog_item_by_source_id.has(source_id): catalog_item_by_source_id[source_id] = row
			var item_name: String = str(row.get("name", ""))
			if item_name != "": catalog_item_variant_count[item_name] = int(catalog_item_variant_count.get(item_name, 0)) + 1
		_source_index_size = rows.size()
	func _catalog_item_from_source_id(source_id: String) -> Dictionary:
		_index_source_ids()
		var found: Variant = catalog_item_by_source_id.get(source_id, {})
		var record: Dictionary = found as Dictionary if found is Dictionary else {}
		source_lookups[source_id] = not record.is_empty()
		return record
	## A direct scan, to prove the index answers as world.gd's would.
	func scan_source_id(source_id: String) -> Dictionary:
		for row: Variant in catalog_db["아이템"]:
			if row is Dictionary and str(row.get("sourceId", "")) == source_id: return row
		return {}
	func _enhancement_kind_for_record(_record: Dictionary) -> String: return ""
	func _item_locked(_name: String, _id: String) -> bool: return false
	func _carrying_capacity() -> int: return 100000
	func _save_game(_quiet: bool, override: Dictionary = {}) -> Error:
		var data: Dictionary = {"inventory":inventory,"gold":gold,"item_instances":item_instances,"next_item_instance_id":next_item_instance_id,Runtime.SAVE_KEY:source_shop.export_state()}
		data.merge(override,true)
		var result: Error = Writer.write(path,data)
		if result == OK: pending_map_save_record.clear()
		return result

func _init() -> void: call_deferred("_run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
		print("FAIL ", message)

func at(text: String) -> int:
	return int(Time.get_unix_time_from_datetime_string(text))

const LABELS := {PKG_ENDED:"합성 패키지 상자 A-02/24 삭제", PKG_OFF_SALE:"합성 패키지 상자 B-11/30 삭제",
	OPEN_ITEM:"합성 일반 상자 C-02/17 삭제", ENDED_ITEM:"[BM][럭키백] 합성 일반 상자 D - 26/12/31 삭제", LOOSE_ITEM:"합성 이벤트 물품-12/31 삭제"}
## purchase -> [category, product item, from id, to id, OnSale, server set]
const OFFERS := {2001:[1, PKG_ENDED, 3, 4, true, 999], 2002:[1, PKG_OFF_SALE, 5, 6, false, 0],
	2003:[2, OPEN_ITEM, 5, 6, true, 0], 2004:[2, ENDED_ITEM, 3, 4, true, 0]}

func tables() -> Dictionary:
	var t: Dictionary = {}
	for table: String in Catalog.REQUIRED_TABLES: t[table] = []
	var desc: int = 10
	for id: int in LABELS:
		desc += 1
		t.ItemClass.append({"ID":id,"Name":"fixture %d" % id,"DescID":desc,"Cost":1})
		t.DescData_Korean.append({"ID":desc,"Description":LABELS[id]})
	t.IntangibleItemClass = [{"ID":2,"Name":"Gem"}]
	t.Currency = [{"ID":4,"Name":"Gem","DescID":0}]
	t.CurrencyUnitClass = [{"ID":1,"CurrencyID":4,"UnitID":34,"ClassID":2,"ForGive":true,"ConsumePriority":0}]
	t.DateTimes_Korean = [{"ID":1,"Year":2016,"Month":1,"Day":1,"Hour":0,"Minute":0},{"ID":2,"Year":2099,"Month":12,"Day":31,"Hour":23,"Minute":59},
		{"ID":3,"Year":2026,"Month":11,"Day":1,"Hour":10,"Minute":0},{"ID":4,"Year":2026,"Month":11,"Day":30,"Hour":10,"Minute":0},
		{"ID":5,"Year":2026,"Month":12,"Day":1,"Hour":10,"Minute":0},{"ID":6,"Year":2027,"Month":2,"Day":17,"Hour":10,"Minute":0}]
	t.MarketPayment_Korean = [{"ID":1,"UnitID":201,"ClassID":4,"Amount":120,"MarketPaymentTypeID":4,"ClassChangeDiscount":false}]
	t.ServerLimit = [{"ID":1,"ServerLimitSetID":999,"WorldNo":77,"ServiceRegionCode":"JP"}]
	for purchase: int in OFFERS:
		var spec: Array = OFFERS[purchase]
		t.MarketProduct.append({"ID":purchase,"UnitID":4,"ClassID":int(spec[1]),"Amount":1})
		t.MarketPurchase_Korean.append({"ID":purchase,"MarketPaymentID":1,"DescID":11,"DescriptionDescID":11,"EffectiveFromId":int(spec[2]),"EffectiveToId":int(spec[3]),"OnSale":bool(spec[4])})
		t.MarketPurchaseProduct.append({"MarketPurchaseID":purchase,"MarketProductID":purchase})
		t.MarketDisplay.append({"ID":purchase,"PurchaseID":purchase,"DisplayIndex":purchase})
		if int(spec[5]) > 0: t.MarketPurchaseServerLimitGroup.append({"MarketPurchaseID":purchase,"ServerLimitSetID":int(spec[5])})
	return t

## The policy reads the full original rows (category, DisplayCategoryTypeID).
func policy_rows(t: Dictionary) -> Dictionary:
	var rows: Dictionary = t.duplicate(true)
	rows.MarketDisplayCategoryType = [{"ID":1,"Name":"Package","DescID":0,"DisplayOnBmShopCategory":true},{"ID":2,"Name":"Daily","DescID":0,"DisplayOnBmShopCategory":true}]
	rows.MarketDisplay = []
	for purchase: int in OFFERS: rows.MarketDisplay.append({"ID":purchase,"PurchaseID":purchase,"DisplayIndex":purchase,"DisplayCategoryTypeID":int(OFFERS[purchase][0])})
	return rows

func catalog_from(t: Dictionary) -> RefCounted:
	var provenance: Dictionary = {}
	for table: String in t: provenance[table] = {"packed_rows":t[table].size()}
	var pack: Dictionary = {"schema":Catalog.SCHEMA,"patch":523,"source_zip_sha256":Catalog.SOURCE_SHA256,"tables":t,"provenance":provenance}
	var path: String = "user://market-dated-removal-fixture.json"
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(pack));file.close()
	var result := Catalog.new()
	check(result.load_pack(path,FileAccess.get_sha256(path)), "synthetic catalog validates")
	return result

func _run() -> void:
	var script_errors := ScriptErrors.new()
	OS.add_logger(script_errors)
	var t: Dictionary = tables()
	for id: int in LABELS: check(REMOVED.item(id), "fixture id %d is a real removed_items523 member" % id)
	POLICY.fixture_rows = policy_rows(t)
	POLICY.reset()
	var clock: Dictionary = {"now":at("2026-12-10T03:00:00"), "reads":0}
	POLICY.test_clock = func() -> int:
		clock.reads += 1
		return int(clock.now)

	# 1. Base list (catalog registration, sealed bakes): date-independent.
	var ids: Array = LABELS.keys()
	ids.sort()
	var base_a: Array = ids.map(func(id: int) -> bool: return RETIRED.item(id))
	var exempt_a: Array = ids.map(func(id: int) -> bool: return POLICY.exempt(id))
	clock.now = at("2031-07-01T00:00:00")
	POLICY.reset()
	var base_b: Array = ids.map(func(id: int) -> bool: return RETIRED.item(id))
	var exempt_b: Array = ids.map(func(id: int) -> bool: return POLICY.exempt(id))
	check(base_a == base_b and exempt_a == exempt_b, "base retired list and exemption identical under two clocks %s %s" % [base_a, base_b])
	check(int(clock.reads) == 0, "base retired list / exemption never read the clock (reads=%d)" % int(clock.reads))
	check(not RETIRED.item(PKG_ENDED) and not RETIRED.item(PKG_OFF_SALE), "Package offer items are no folded removal (registration keeps them)")
	check(not RETIRED.item(OPEN_ITEM) and not RETIRED.item(ENDED_ITEM), "items of displayed OnSale offers are no folded removal, whatever the date")
	check(RETIRED.item(LOOSE_ITEM), "a dated item in no offer stays removed")
	check(POLICY.package_offers() == [2001, 2002], "Package tab offers come from MarketDisplayCategoryType Package: %s" % [POLICY.package_offers()])

	# 2. Year rule (MM/DD has no year).
	check(POLICY.deletion_time(2, 17, at("2026-12-01T10:00:00")) == at("2027-02-17T00:00:00"), "Dec sale + 02/17 -> next year (Dec->Feb rollover)")
	check(POLICY.deletion_time(12, 31, at("2026-11-01T10:00:00")) == at("2026-12-31T00:00:00"), "Nov sale + 12/31 -> same year")
	check(POLICY.deletion_time(12, 1, at("2026-12-01T10:00:00")) == at("2026-12-01T00:00:00"), "deletion on the sale's first day is that day")
	check(POLICY.deletion_time(11, 30, at("2026-12-01T10:00:00")) == at("2027-11-30T00:00:00"), "a day before the sale start -> next year")
	check(POLICY.deletion_time(2, 17, -1) == 0, "an item in no offer: deleted (no sale to place the year)")
	check(POLICY.deletion_time(2, 30, at("2026-12-01T10:00:00")) == 0, "an impossible date is deleted")
	check(POLICY.latest_on_or_before(2, 17, at("2026-12-10T00:00:00")) == at("2026-02-17T00:00:00"), "no offer: most recent 02/17 on or before 12/10 is this year's")
	check(POLICY.latest_on_or_before(12, 31, at("2027-01-05T00:00:00")) == at("2026-12-31T00:00:00"), "no offer: most recent 12/31 on or before 01/05 is last year's")
	check(POLICY.deletion_marker("상자-02/17 삭제") == Vector3i(0, 2, 17) and POLICY.deletion_marker("(삭제-2/21)") == Vector3i(0, 2, 21) and POLICY.deletion_marker("12/30삭제") == Vector3i(0, 12, 30), "bare MM/DD markers parse (no year)")
	check(POLICY.deletion_marker("[BM][럭키백][260902] 에바의 찬란한 상자 - 27/02/24 삭제") == Vector3i(2027, 2, 24), "YY/MM/DD marker keeps its year (pack format)")
	check(POLICY.deletion_marker("- 26/11/11삭제") == Vector3i(2026, 11, 11), "YY/MM/DD without a space")
	check(POLICY.deletion_marker("획득 3시간 후 삭제") == Vector3i.ZERO and POLICY.deletion_marker("13/40 삭제") == Vector3i.ZERO, "lifetime notes and invalid dates are no marker")

	# 3. Run time on 2026-12-10 12:00 KST.
	clock.now = at("2026-12-10T03:00:00")
	POLICY.reset()
	check(not RUNTIME_RETIRED.item(PKG_ENDED) and not RUNTIME_RETIRED.item(PKG_OFF_SALE), "Package items are usable at run time")
	check(not RUNTIME_RETIRED.item(OPEN_ITEM), "dated item of an in-period offer is usable")
	check(not RUNTIME_RETIRED.item(ENDED_ITEM), "dated item whose offer ended but whose 12/31 deletion has not passed is usable (rule a)")
	check(RUNTIME_RETIRED.item(LOOSE_ITEM), "dated item in no offer stays removed at run time")
	var catalog: RefCounted = catalog_from(t)
	var host := Host.new()
	host.catalog_db["아이템"].append({"name":"다이아","slot":"currency","weight":0})
	for id: int in [PKG_ENDED, PKG_OFF_SALE, OPEN_ITEM, ENDED_ITEM]:
		host.catalog_db["아이템"].append({"name":LABELS[id],"slot":"consumable","weight":1,"stackable":true,"source":"inven","sourceId":str(id)})
	var runtime := Runtime.new()
	host.source_shop = runtime
	root.add_child(host)
	runtime.configure(host)
	runtime.bind_source(catalog)
	runtime.test_clock = func() -> int: return int(clock.now)
	# The install/resolve walk (with the original pack: native_equipment,
	# native_record, period_record) looked records up through the Host's world
	# method; each answer equals a direct catalog scan (world.gd's contract).
	var lookup_mismatch: Array = []
	for source_id: String in host.source_lookups:
		var indexed: Dictionary = host._catalog_item_from_source_id(source_id)
		var scanned: Dictionary = host.scan_source_id(source_id)
		if not (is_same(indexed, scanned) or (indexed.is_empty() and scanned.is_empty())): lookup_mismatch.append(source_id)
	check(lookup_mismatch.is_empty(), "every runtime sourceId lookup answers as world.gd's index: %s" % [lookup_mismatch.slice(0, 10)])
	for id: int in [PKG_ENDED, PKG_OFF_SALE, OPEN_ITEM, ENDED_ITEM]:
		check(str(host._catalog_item_from_source_id(str(id)).get("name", "")) == LABELS[id], "fixture record %d found by sourceId" % id)
	check(script_errors.count() == 0, "no SCRIPT ERROR while installing the catalog (a Host method missing?): %s" % [script_errors.first(5)])
	print("MARKET_DATED_REMOVAL523_LOOKUPS ", JSON.stringify({"source_lookups":host.source_lookups.size(), "found":host.source_lookups.values().count(true)}))
	check(runtime.served_here(2001) and runtime.quote(2001).get("ok", false), "ended non-KR1 Package offer is listed and buyable: %s" % [runtime.quote(2001)])
	check(runtime.served_here(2002) and runtime.quote(2002).get("ok", false), "OnSale=false Package offer is listed and buyable: %s" % [runtime.quote(2002)])
	check(runtime.served_here(2003) and runtime.quote(2003).get("ok", false), "in-period offer with a dated-removal item is listed and buyable: %s" % [runtime.quote(2003)])
	check(not runtime.served_here(2004), "ended non-Package offer is not listed")
	check(str(runtime.quote(2004).get("reason", "")) == "판매·행사 기간이 아닙니다", "ended non-Package offer refuses with the period reason: %s" % [runtime.quote(2004)])
	var bought: Dictionary = runtime.buy(2003, 1, Runtime.Delivery.BAG)
	check(bought.get("ok", false) and int(host.inventory.get(LABELS[OPEN_ITEM], 0)) == 1, "the in-period offer grants its dated item to the bag: %s" % [bought])

	# 4. After the in-period offer ends and the dates pass.
	clock.now = at("2027-03-01T03:00:00")
	check(not runtime.served_here(2003) and not runtime.quote(2003).get("ok", false), "the same offer after its EffectiveTo is not listed or sold")
	check(RUNTIME_RETIRED.item(OPEN_ITEM) and RUNTIME_RETIRED.item(ENDED_ITEM), "dated items past their date with no open offer are removed again")
	check(runtime.served_here(2001) and runtime.quote(2001).get("ok", false) and not RUNTIME_RETIRED.item(PKG_ENDED), "Package offer still sells in 2027")
	check(not RETIRED.item(OPEN_ITEM) and not RETIRED.item(PKG_ENDED), "base list unchanged by the later clock")

	POLICY.fixture_rows = {}
	POLICY.reset()
	POLICY.test_clock = Callable()
	host.queue_free()
	await process_frame
	check(script_errors.count() == 0, "no SCRIPT ERROR in the whole run (%d): %s" % [script_errors.count(), script_errors.first(5)])
	OS.remove_logger(script_errors)
	print("MARKET_DATED_REMOVAL523_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "script_errors":script_errors.count()}))
	quit(1 if failures > 0 else 0)
