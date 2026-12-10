extends RefCounted
## Market exemption from the 2026-12-08 dated-deletion removal (removed_items523,
## folded into retired_enhancement_items523 by #1463), and the sale rules of the
## original BM shop's Package tab.
##
## Two layers (coordinator design 2026-12-10, user report "패키지 상품이 사라짐"):
## 1. exempt(id) — DATE-INDEPENDENT. Read by the base retired list, so catalog
##    registration and every sealed startup bake see it. It depends only on the
##    pinned original definitions (MarketDisplay, MarketPurchase_Korean,
##    MarketPayment_Korean, MarketPurchaseProduct, MarketBonusForPurchase,
##    MarketProduct, MarketProductAdditional, CurrencyUnitClass), never on a
##    clock, so a bake built on any day gives the same bytes.
## 2. kept_now(id) — RUNTIME ONLY (listing, purchase, use). A removed dated item
##    that is exempt by (1) only through a non-Package offer stays usable while
##    an offer naming it is inside its original sale window, or while its
##    deletion date ("-MM/DD 삭제") has not passed; afterwards it is removed again.
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")

## User decision 2026-12-10 (via coordinator): "패키지는 다 판매해."
## Every MarketDisplay row of the original Package DisplayCategoryType (106 rows
## in the pinned 523 archive) is listed and purchasable: the original sale period
## (EffectiveFrom/To), the server-set limit (KR1) and OnSale=false are NOT applied
## to these offers, at listing or at purchase. Every ItemClass such an offer names
## (product, bonus, additional, payment, currency source) is never a 2026-12-08
## removal. Other categories keep the original rules.
const PACKAGE_SELL_ALL_USER_DECISION_20261210 := true
## MarketDisplayCategoryType.Name of the Package tab (DescID label "패키지";
## tests/acquisition_emblem523_test.gd reads the same row).
const PACKAGE_CATEGORY_NAME := "Package"
const ITEM_UNIT := 4
const CURRENCY_UNIT := 201
## Korea time of the original DateTimes_Korean rows (source523_shop_runtime 540).
const CALENDAR_OFFSET_MINUTES := 540

## Runtime clock (unix seconds); tests replace it. Never read by exempt().
static var test_clock: Callable
static var _generation: int = -1
static var _built: bool = false
static var _package_offers: Dictionary = {}
static var _package_items: Dictionary = {}
## ItemClass -> Array[int] of displayed offers naming it (Package: all; others: OnSale).
static var _market_items: Dictionary = {}
## Offer -> [EffectiveFrom, EffectiveTo] as naive unix seconds (-1 unknown).
static var _windows: Dictionary = {}
## Synthetic tests only: table -> Array of rows read instead of the pinned
## definitions (no pack). Empty in the game.
static var fixture_rows: Dictionary = {}
static var _dated_re: RegEx
static var _dated_re2: RegEx

static func reset() -> void:
	_built = false
	_generation = -1
	_package_offers = {}
	_package_items = {}
	_market_items = {}
	_windows = {}

static func _ensure() -> void:
	if _built and _generation == (DEF.cache_generation() if fixture_rows.is_empty() else -2): return
	_built = true
	_generation = DEF.cache_generation() if fixture_rows.is_empty() else -2
	_package_offers = {}
	_package_items = {}
	_market_items = {}
	_windows = {}
	var package_categories: Dictionary = {}
	for row: Dictionary in _rows("MarketDisplayCategoryType"):
		if str(row.get("Name", "")) == PACKAGE_CATEGORY_NAME: package_categories[int(row.get("ID", 0))] = true
	var displayed: Dictionary = {}
	for row: Dictionary in _rows("MarketDisplay"):
		var purchase_id: int = int(row.get("PurchaseID", 0))
		if purchase_id <= 0: continue
		displayed[purchase_id] = true
		if package_categories.has(int(row.get("DisplayCategoryTypeID", 0))): _package_offers[purchase_id] = true
	if displayed.is_empty(): return
	var products: Dictionary = {}
	for table: String in ["MarketPurchaseProduct", "MarketBonusForPurchase"]:
		for link: Dictionary in _rows(table):
			var purchase_id: int = int(link.get("MarketPurchaseID", 0))
			if not displayed.has(purchase_id): continue
			if not products.has(purchase_id): products[purchase_id] = []
			products[purchase_id].append(int(link.get("MarketProductID", 0)))
	var ids: Array = displayed.keys()
	ids.sort()
	for purchase_id: int in ids:
		var purchase: Dictionary = _row("MarketPurchase_Korean", purchase_id)
		if purchase.is_empty(): continue
		var package: bool = _package_offers.has(purchase_id)
		if not package and purchase.get("OnSale") != true: continue
		_windows[purchase_id] = [_date(_row("DateTimes_Korean", int(purchase.get("EffectiveFromId", 0)))),
			_date(_row("DateTimes_Korean", int(purchase.get("EffectiveToId", 0))))]
		var named: Dictionary = {}
		_unit_items(_row("MarketPayment_Korean", int(purchase.get("MarketPaymentID", 0))), named)
		for product_id: int in products.get(purchase_id, []):
			_unit_items(_row("MarketProduct", product_id), named)
			for extra: Dictionary in _related("MarketProductAdditional", "MarketProductID", product_id): _unit_items(extra, named)
		for item_id: int in named:
			if not _market_items.has(item_id): _market_items[item_id] = []
			_market_items[item_id].append(purchase_id)
			if package: _package_items[item_id] = true

static func _unit_items(row: Dictionary, out: Dictionary) -> void:
	match int(row.get("UnitID", 0)):
		ITEM_UNIT:
			if int(row.get("ClassID", 0)) > 0: out[int(row.ClassID)] = true
		CURRENCY_UNIT:
			for source: Dictionary in _related("CurrencyUnitClass", "CurrencyID", int(row.get("ClassID", 0))):
				if int(source.get("UnitID", 0)) == ITEM_UNIT and int(source.get("ClassID", 0)) > 0: out[int(source.ClassID)] = true

static func _rows(table: String) -> Array:
	return fixture_rows.get(table, []) if not fixture_rows.is_empty() else DEF.rows(table)

static func _row(table: String, id: int) -> Dictionary:
	if fixture_rows.is_empty(): return DEF.row(table, id)
	for row: Dictionary in fixture_rows.get(table, []):
		if int(row.get("ID", -1)) == id: return row
	return {}

static func _related(table: String, field: String, id: int) -> Array:
	if fixture_rows.is_empty(): return DEF.related(table, field, id)
	return fixture_rows.get(table, []).filter(func(row: Dictionary) -> bool: return int(row.get(field, -1)) == id)

static func _date(row: Dictionary) -> int:
	if row.is_empty(): return -1
	return int(Time.get_unix_time_from_datetime_dict({"year":int(row.Year),"month":int(row.Month),"day":int(row.Day),"hour":int(row.Hour),"minute":int(row.Minute),"second":0}))

static func _id(value: Variant) -> int:
	if value is int: return value
	if value is float and value == floorf(value) and value >= 1.0 and value <= 9007199254740991.0: return int(value)
	return 0

## Date-independent: an original displayed offer (Package: any; other tabs:
## OnSale) names this ItemClass. Bakes and catalog registration read this.
static func exempt(value: Variant) -> bool:
	var id: int = _id(value)
	if id <= 0: return false
	_ensure()
	return _market_items.has(id)

static func package_item(value: Variant) -> bool:
	var id: int = _id(value)
	if id <= 0: return false
	_ensure()
	return _package_items.has(id)

## A displayed row of the original Package tab (user decision 2026-12-10).
static func package_offer(purchase_id: int) -> bool:
	if not PACKAGE_SELL_ALL_USER_DECISION_20261210: return false
	_ensure()
	return _package_offers.has(purchase_id)

static func package_offers() -> Array[int]:
	_ensure()
	var result: Array[int] = []
	for id: Variant in _package_offers.keys(): result.append(int(id))
	result.sort()
	return result

static func now() -> int:
	return int(test_clock.call()) if test_clock.is_valid() else int(Time.get_unix_time_from_system())

## The runtime view of an exempt removed item (never called by a bake).
static func kept_now(value: Variant, at: int = -1) -> bool:
	var id: int = _id(value)
	if id <= 0 or not exempt(id): return false
	if PACKAGE_SELL_ALL_USER_DECISION_20261210 and _package_items.has(id): return true
	var moment: int = (now() if at < 0 else at) + CALENDAR_OFFSET_MINUTES * 60
	var first_from: int = -1
	for purchase_id: int in _market_items.get(id, []):
		var window: Array = _windows.get(purchase_id, [-1, -1])
		if int(window[0]) >= 0 and int(window[1]) > int(window[0]) and moment >= int(window[0]) and moment < int(window[1]): return true
		if int(window[0]) >= 0 and (first_from < 0 or int(window[0]) < first_from): first_from = int(window[0])
	var marker: Vector3i = deletion_marker(_item_text(id))
	if marker.y <= 0: return false
	# A full "YY/MM/DD" note names its year (pack: "[BM][럭키백][260902] 에바의
	# 찬란한 상자 - 27/02/24 삭제"); only a bare "MM/DD" is placed by the year rule.
	var deleted: int = _valid_day(marker.x, marker.y, marker.z) if marker.x > 0 else deletion_time(marker.y, marker.z, first_from)
	return deleted > 0 and moment < deleted

static func _item_text(id: int) -> String:
	var row: Dictionary = _row("ItemClass", id)
	var parts: PackedStringArray = [str(row.get("Name", ""))]
	for field: String in ["IdentifiedDescID", "DescID"]:
		var desc: int = int(row.get(field, 0))
		if desc > 0: parts.append(str(_row("DescData_Korean", desc).get("Description", "")))
	return " ".join(parts)

## "- 27/02/24 삭제" -> (2027, 2, 24); "-02/17 삭제", "02/17삭제", "(삭제-2/17)"
## -> (0, 2, 17) (no year); (0, 0, 0) when none. A two-digit year is 20YY.
static func deletion_marker(text: String) -> Vector3i:
	if _dated_re == null:
		_dated_re = RegEx.create_from_string("(?:(\\d{2}|\\d{4})\\s*/\\s*)?(\\d{1,2})\\s*/\\s*(\\d{1,2})\\s*삭제")
		_dated_re2 = RegEx.create_from_string("삭제\\s*-\\s*(?:(\\d{2}|\\d{4})\\s*/\\s*)?(\\d{1,2})\\s*/\\s*(\\d{1,2})")
	for expression: RegEx in [_dated_re, _dated_re2]:
		var found: RegExMatch = expression.search(text)
		if found == null: continue
		var year: int = int(found.get_string(1)) if not found.get_string(1).is_empty() else 0
		if year > 0 and year < 100: year += 2000
		var month: int = int(found.get_string(2))
		var day: int = int(found.get_string(3))
		if month >= 1 and month <= 12 and day >= 1 and day <= 31: return Vector3i(year, month, day)
	return Vector3i.ZERO

## Year rule (MM/DD has no year). For an item named by original offers
## (`sale_from` = earliest EffectiveFrom, naive Korea-time unix): the first
## MM/DD 00:00 on or after the day the sale began, i.e. the occurrence that
## falls inside or right after the sale (a box sold 2026-12-10..2027-02-17
## marked "-02/24 삭제" is deleted 2027-02-24, not 2026-02-24). For an item in
## no offer (`sale_from` < 0) the rule is the most recent MM/DD on or before
## the reference moment, which has always passed: returns 0 (deleted).
## An impossible date (02/30) returns 0 as well.
static func deletion_time(month: int, day: int, sale_from: int) -> int:
	if sale_from < 0: return 0
	var start: Dictionary = Time.get_datetime_dict_from_unix_time(sale_from)
	var day_start: int = int(Time.get_unix_time_from_datetime_dict({"year":int(start.year),"month":int(start.month),"day":int(start.day),"hour":0,"minute":0,"second":0}))
	for year: int in [int(start.year), int(start.year) + 1]:
		var at: int = _valid_day(year, month, day)
		if at >= day_start: return at
	return 0

## Most recent MM/DD 00:00 on or before `reference` (naive unix); 0 when invalid.
static func latest_on_or_before(month: int, day: int, reference: int) -> int:
	var now_dict: Dictionary = Time.get_datetime_dict_from_unix_time(reference)
	for year: int in [int(now_dict.year), int(now_dict.year) - 1, int(now_dict.year) - 2, int(now_dict.year) - 3, int(now_dict.year) - 4]:
		var at: int = _valid_day(year, month, day)
		if at > 0 and at <= reference: return at
	return 0

static func _valid_day(year: int, month: int, day: int) -> int:
	if month < 1 or month > 12 or day < 1: return 0
	var leap: bool = year % 4 == 0 and (year % 100 != 0 or year % 400 == 0)
	if day > [31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]: return 0
	var at: int = int(Time.get_unix_time_from_datetime_dict({"year":year,"month":month,"day":day,"hour":0,"minute":0,"second":0}))
	var back: Dictionary = Time.get_datetime_dict_from_unix_time(at)
	return at if int(back.month) == month and int(back.day) == day and int(back.year) == year else 0
