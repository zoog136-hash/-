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
##    clock, so a bake built on any day gives the same bytes. Offers
##    also cover what their boxes deliver (LuckyBagEntityView, SelectReward,
##    nested boxes; see PACKAGE_SELL_ALL_USER_DECISION_20261210).
## 2. kept_now(id) — RUNTIME ONLY (listing, purchase, use). A removed dated item
##    that is exempt by (1) only through a non-Package offer stays usable while
##    an offer naming it is inside its original sale window, or while its
##    deletion date ("-MM/DD 삭제") has not passed; afterwards it is removed again.
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
## 2026-12-08 box-row removal (no supplier route) and the boxes it empties.
## No preloads of its own (no cycle). Its rows stay out of the boxes.
const BOX_REMOVED = preload("res://scripts/shop/cash_box_removed523.gd")

## User decision 2026-12-10 (via coordinator): "패키지는 다 판매해."
## Every MarketDisplay row of the original Package DisplayCategoryType (106 rows
## in the pinned 523 archive) is listed and purchasable: the original sale period
## (EffectiveFrom/To), the server-set limit (KR1) and OnSale=false are NOT applied
## to these offers, at listing or at purchase. Every ItemClass such an offer names
## (product, bonus, additional, payment, currency source) is never a 2026-12-08
## removal. Other categories keep the original rules.
## The same holds for what such an offer's box delivers (2026-12-10 pack run:
## 13 of the 21 shown Package products delivered a box that could not open,
## "사용할 수 없는 물품입니다. · 상자 보존", because the box rows themselves were
## dated [BM] items, e.g. 361032 in 6 boxes). The contents are read from the
## same original definition rows source523_cash_packages opens the box with
## (ItemBonus -> Bonus -> BonusType LuckyBagClassID / SelectRewardClassID /
## MarketPurchaseID; LuckyBagEntityView, Reward/SelectReward/SelectRewardEntity,
## MarketPurchaseProduct/MarketProduct), recursively through nested boxes
## (MAX_DEPTH as the box walk). Read here directly: preloading
## source523_cash_packages would close a preload cycle through the retired list.
## A gotcha box (MarketPurchaseID) draws BuffCards, not ItemClasses; the skill
## book a drawn Spell card names is a TWILIGHT ranking (skill_book_for), not a
## definition row, and is not part of this date-independent set. The
## 2026-12-08 BOX_REMOVED rule (cash_box_removed523: entries with no supplier
## route, and the boxes that rule empties) is unchanged: such a row is not a
## box content here (not exempt, not followed), and source523_cash_packages
## still takes it out of the box. Two of them are also dated removals
## (374678 할로윈 영웅 카드 선택 상자, 365071 기사단의 증표 행운 상자) and stay
## removed.
## Offers of the other tabs, too (phone report 2026-12-23 "성장패키지 (다단상자)"):
## ten boxes on sale there, 세계수의 주간 성장 재화 패키지 and 고급 상점 성장 보급
## 패키지 among them, could be bought but refused to open for the same reason.
## What they deliver now follows the offer's own rule: exempt, and kept at run
## time inside its sale window or until the item's own deletion date.
const PACKAGE_SELL_ALL_USER_DECISION_20261210 := true
## MarketDisplayCategoryType.Name of the Package tab (DescID label "패키지";
## tests/acquisition_emblem523_test.gd reads the same row).
const PACKAGE_CATEGORY_NAME := "Package"
## The castle owners' shop. The siege-only items are removed for good (user
## decision 2026-12-10, also with a siege of TWILIGHT's own), so its offers
## exempt nothing.
const SIEGE_CATEGORY_NAME := "CastleClanBM"
const ITEM_UNIT := 4
const CURRENCY_UNIT := 201
## Box rows, as source523_cash_packages reads them.
const LUCKY_BAG_ENTITY_TYPES := [0, 1]
const SELECT_REWARD_TYPE := 111
const ITEM_REWARD_TYPE := 2
const MAX_DEPTH := 8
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
## ItemClass -> Dictionary of the ItemClasses its box delivers (every depth).
static var _contents: Dictionary = {}
## Package box contents that no offer names itself (diagnostics, tests).
static var _ticket_choices: Dictionary = {}
static var _package_contents: Dictionary = {}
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
	_contents = {}
	_package_contents = {}
	_ticket_choices = {}

static func _ensure() -> void:
	if _built and _generation == (DEF.cache_generation() if fixture_rows.is_empty() else -2): return
	_built = true
	_generation = DEF.cache_generation() if fixture_rows.is_empty() else -2
	_package_offers = {}
	_package_items = {}
	_market_items = {}
	_windows = {}
	_contents = {}
	_package_contents = {}
	_ticket_choices = {}
	var package_categories: Dictionary = {}
	var siege_categories: Dictionary = {}
	for row: Dictionary in _rows("MarketDisplayCategoryType"):
		if str(row.get("Name", "")) == PACKAGE_CATEGORY_NAME: package_categories[int(row.get("ID", 0))] = true
		if str(row.get("Name", "")) == SIEGE_CATEGORY_NAME: siege_categories[int(row.get("ID", 0))] = true
	var displayed: Dictionary = {}
	for row: Dictionary in _rows("MarketDisplay"):
		var purchase_id: int = int(row.get("PurchaseID", 0))
		if purchase_id <= 0 or siege_categories.has(int(row.get("DisplayCategoryTypeID", 0))): continue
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
	var direct: Dictionary = {}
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
		direct.merge(named)
		# What the offer's boxes deliver counts as the offer's own.
		var delivered: Dictionary = {}
		for item_id: int in named: delivered.merge(_box_contents(item_id))
		for item_id: int in delivered:
			if not named.has(item_id):
				named[item_id] = true
				if package: _package_contents[item_id] = true
		for item_id: int in named:
			if not _market_items.has(item_id): _market_items[item_id] = []
			_market_items[item_id].append(purchase_id)
			if package: _package_items[item_id] = true
	for item_id: int in direct: _package_contents.erase(item_id)
	# Keep only direct item reward identities of the two ticket recipes.
	# Period aliases must be recognized before canonical delivery too.
	if PACKAGE_SELL_ALL_USER_DECISION_20261210 and _package_items.has(361032):
		for box: int in [361052,361142]:
			for choice: int in _direct_contents(box):
				if not box_row_removed(choice):
					_ticket_choices[choice]=true

## Every ItemClass the box `item_id` delivers, through nested boxes.
static func _box_contents(item_id: int) -> Dictionary:
	if _contents.has(item_id): return _contents[item_id]
	var out: Dictionary = {}
	_collect(item_id, 0, out)
	_contents[item_id] = out
	return out

static func _collect(item_id: int, depth: int, out: Dictionary) -> void:
	if depth >= MAX_DEPTH: return
	for content: int in _direct_contents(item_id):
		if out.has(content) or content == item_id or box_row_removed(content): continue
		out[content] = true
		_collect(content, depth + 1, out)

## The ItemClasses one box rule names, with source523_cash_packages'
## shape rule: exactly one LuckyBagClassID (no selection), exactly one
## SelectRewardClassID (no bag), or neither and exactly one MarketPurchaseID.
static func _direct_contents(item_id: int) -> Array[int]:
	var result: Array[int] = []
	var values: Dictionary = _bonus_values(item_id)
	var bags: Array = values.get("LuckyBagClassID", [])
	var selects: Array = values.get("SelectRewardClassID", [])
	var purchases: Array = values.get("MarketPurchaseID", [])
	if bags.size() == 1 and selects.is_empty() and _id(bags[0]) > 0:
		for row: Dictionary in _related("LuckyBagEntityView", "LuckyBagClassID", _id(bags[0])):
			if int(row.get("LuckyBagEntityTypeID", -1)) in LUCKY_BAG_ENTITY_TYPES and _id(row.get("ItemClassID")) > 0: result.append(_id(row.ItemClassID))
	elif selects.size() == 1 and bags.is_empty() and _id(selects[0]) > 0:
		var root: Dictionary = _row("Reward", _id(selects[0]))
		if int(root.get("RewardTypeID", -1)) != SELECT_REWARD_TYPE: return result
		var group: Dictionary = _row("SelectReward", int(root.get("RewardClassID", 0)))
		if group.is_empty(): return result
		for link: Dictionary in _related("SelectRewardEntity", "SelectRewardID", int(group.get("ID", 0))):
			var reward: Dictionary = _row("Reward", int(link.get("RewardID", 0)))
			if int(reward.get("RewardTypeID", -1)) == ITEM_REWARD_TYPE and _id(reward.get("RewardClassID")) > 0: result.append(_id(reward.RewardClassID))
	elif bags.is_empty() and selects.is_empty() and purchases.size() == 1 and _id(purchases[0]) > 0:
		var named: Dictionary = {}
		for link: Dictionary in _related("MarketPurchaseProduct", "MarketPurchaseID", _id(purchases[0])):
			_unit_items(_row("MarketProduct", int(link.get("MarketProductID", 0))), named)
		for content: int in named: result.append(content)
	return result

## A row the 2026-12-08 box removal takes out (cash_box_removed523).
static func box_row_removed(item_id: int) -> bool:
	return BOX_REMOVED.item(item_id) or BOX_REMOVED.EMPTIED_BOXES.has(item_id)

## ItemBonus -> Bonus -> BonusType name -> values (source523_cash_packages.bonus_values).
static func _bonus_values(item_id: int) -> Dictionary:
	var out: Dictionary = {}
	for link: Dictionary in _related("ItemBonus", "ItemClassID", item_id):
		var bonus: Dictionary = _row("Bonus", int(link.get("BonusID", 0)))
		if bonus.is_empty(): continue
		var key: String = str(_row("BonusType", int(bonus.get("BonusTypeID", 0))).get("Name", ""))
		if key.is_empty(): continue
		if not out.has(key): out[key] = []
		out[key].append(bonus.get("Value"))
	return out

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

## Original KR1 ItemCraftView set 732, recipes 251312 / 251322. The
## package's ticket survives dated-item removal, but neither craft's box
## is itself a package drop. Keep the outputs and their direct choices available
## when the ticket is in the package graph. Admission, cost, spend and
## grants are still owned by the original recipe compiler and validator.
## This adds no shop product, box reward, extra branch or date override.
static func _ticket_result(id: int) -> bool:
	return (id==361052 or id==361142 or _ticket_choices.has(id)) and PACKAGE_SELL_ALL_USER_DECISION_20261210 and _package_items.has(361032)

## Date-independent: an original displayed offer (Package: any; other tabs:
## OnSale) names this ItemClass, or such an offer's box delivers it (at any
## nesting depth). Bakes and catalog registration read this.
static func exempt(value: Variant) -> bool:
	var id: int = _id(value)
	if id <= 0: return false
	_ensure()
	return _market_items.has(id) or _ticket_result(id)

static func package_item(value: Variant) -> bool:
	var id: int = _id(value)
	if id <= 0: return false
	_ensure()
	return _package_items.has(id)

## ItemClasses kept only because a Package offer's box delivers them (no
## offer names them itself), sorted. Diagnostics and tests.
static func package_box_contents() -> Array[int]:
	_ensure()
	var result: Array[int] = []
	for id: Variant in _package_contents.keys(): result.append(int(id))
	result.sort()
	return result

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
	if _ticket_result(id):return true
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
