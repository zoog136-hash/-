extends RefCounted
## What a card of the original shop window tells about its offer: the required
## level, the purchase count, the time until it can be bought again and the end
## of the sale. Read only. Every answer comes from the rules the purchase itself
## asks (source523_shop_catalog market_purchase_restrictions, the shop runtime's
## purchase history and its own _period / _now); quote() still decides.
## The original limit texts of an offer are not shown: they name account and
## server limits and daily counts this game does not have. Only 클래스 성별 변경
## counts for the whole account, as its text says (`account`).
const CashMarket = preload("res://scripts/shop/source523_cash_market.gd")
const GenderChange = preload("res://scripts/characters/gender_change523.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const DAY: int = 86400
const LIFETIME: int = 111
## Sales of the original's open end (2099-12-31) show no end.
const OPEN_END_YEAR: int = 2099
## [UITextData_Korean ID, the same words without the tables]
const LEVEL := [44141, "구매 가능 레벨 : "]
const COUNT := [50302, "캐릭한정{0}/{1}"]
const ACCOUNT_COUNT := [50312, "계정한정{0}/{1}"]
const AGAIN := [44151, "재구매까지 {0}"]
const SALE_END := [631, "판매종료까지"]
const PERIODS := {61:"매일", 71:"매주", 11311:"매주", 81:"매월"}

## The original words read so far: constant, and asked for by every card.
static var _words: Dictionary = {}
static func text(entry: Array, first: String = "", second: String = "") -> String:
	var id: int = int(entry[0])
	if not _words.has(id):
		var found: String = str(DEF.row("UITextData_Korean", id).get("Description", "")).strip_edges(true, false)
		# Without the tables the words are not kept: they may be installed later.
		if found.is_empty(): return str(entry[1]).replace("{0}", first).replace("{1}", second)
		_words[id] = found
	return str(_words[id]).replace("{0}", first).replace("{1}", second)

## {level, blocked_level, limit, used, unit, again, end, mileage}: `level` 0 without one;
## `limit` 0 without a count; `again` seconds until a used-up count starts over
## (-1: not used up, or never); `end` seconds until the sale ends (-1: no end).
static func state(runtime: Object, id: int) -> Dictionary:
	var result: Dictionary = {"level":0, "blocked_level":false, "limit":0, "used":0, "unit":0, "again":-1, "end":-1, "mileage":0, "account":id == GenderChange.PURCHASE}
	var catalog: Object = runtime.get("catalog") if runtime != null else null
	if catalog == null or not catalog.available(): return result
	var offer: Dictionary = catalog.market_offer(id)
	if offer.is_empty(): return result
	var now: int = runtime._now()
	for row: Dictionary in catalog.market_purchase_restrictions(offer):
		if int(row.ValueUnitId) != 1: continue
		if int(row.MarketRestrictionTypeId) == 5:
			result.level = maxi(int(result.level), int(row.Value))
		elif int(row.MarketRestrictionTypeId) == 3 and int(row.DurationValue) == 1:
			var unit: int = int(row.DurationUnitId)
			var clock: Array = _clock(runtime, id, unit)
			var bucket: String = runtime._period(unit, now, clock[0], clock[1])
			if bucket.is_empty(): continue
			var used: int = 0
			for purchase: Dictionary in runtime.counted(str(id)):
				if runtime._period(unit, int(purchase.at), clock[0], clock[1]) == bucket: used += int(purchase.quantity)
			result.limit = int(row.Value)
			result.used = used
			result.unit = unit
			if used >= int(row.Value) and unit != LIFETIME: result.again = _until_next(runtime, unit, now, bucket, clock)
	result.blocked_level = int(runtime.world.level) < int(result.level)
	result.end = _sale_end(runtime, id, offer, now)
	result.mileage = mileage(offer)
	return result

## Reset hour and calendar of a counted period, as the runtime's _restrictions
## reads them for a market offer.
static func _clock(runtime: Object, id: int, unit: int) -> Array:
	var cash: bool = CashMarket.listed(id) or id == GenderChange.PURCHASE
	var calendar: Variant = runtime.calendar_offset_minutes
	return [int(runtime.period_reset_hour.get(str(unit), CashMarket.RESET_HOUR if cash else 0)),
		calendar if calendar != null or not cash else CashMarket.CALENDAR_OFFSET_MINUTES]

## The first day start on which the runtime counts a new period.
static func _until_next(runtime: Object, unit: int, now: int, bucket: String, clock: Array) -> int:
	if clock[1] == null: return -1
	var shifted: int = now + int(clock[1]) * 60 - int(clock[0]) * 3600
	var start: int = now - posmod(shifted, DAY)
	for days: int in range(1, 33):
		if runtime._period(unit, start + days * DAY, clock[0], clock[1]) != bucket: return start + days * DAY - now
	return -1

## Only for the offers whose sale window the runtime checks (_quote).
static func _sale_end(runtime: Object, id: int, offer: Dictionary, now: int) -> int:
	if CashMarket.listed(id) or runtime.MARKET.package_offer(id) or runtime.calendar_offset_minutes == null: return -1
	if offer.effective_to.is_empty() or int(offer.effective_to.Year) >= OPEN_END_YEAR: return -1
	return maxi(0, int(runtime._date(offer.effective_to)) - int(runtime.calendar_offset_minutes) * 60 - now)

static func used_up(value: Dictionary) -> bool:
	return int(value.limit) > 0 and int(value.used) >= int(value.limit)

## Whole minutes, rounded up: the card is refreshed once a minute.
static func duration(seconds: int) -> String:
	@warning_ignore("integer_division")
	var minutes: int = maxi(1, (seconds + 59) / 60)
	@warning_ignore("integer_division")
	var hours: int = minutes / 60
	@warning_ignore("integer_division")
	if hours >= 24: return "%d일 %d시간" % [hours / 24, hours % 24]
	return "%d시간 %d분" % [hours, minutes % 60] if hours > 0 else "%d분" % minutes

static func level_text(value: Dictionary) -> String:
	return text(LEVEL) + str(int(value.level))

static func count_text(value: Dictionary) -> String:
	return text(ACCOUNT_COUNT if value.get("account", false) else COUNT, str(mini(int(value.used), int(value.limit))), str(int(value.limit))) if int(value.limit) > 0 else ""

static func again_text(value: Dictionary) -> String:
	return text(AGAIN, duration(int(value.again))) if int(value.again) >= 0 else ""

static func end_text(value: Dictionary) -> String:
	return text(SALE_END) + " " + duration(int(value.end)) if int(value.end) >= 0 else ""

## The [구매 제한] lines of the detail: our own limits in the original's words.
static func limit_lines(value: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = []
	if int(value.limit) > 0:
		lines.append("캐릭터당 %s%d회 구매 가능" % [str(PERIODS[int(value.unit)]) + " " if PERIODS.has(int(value.unit)) else "", int(value.limit)])
	if int(value.level) > 0: lines.append("%d레벨 이상 구매 가능" % int(value.level))
	return lines

## 마일리지 the purchase adds (MarketBonusForPurchase, IntangibleItemClass 1).
static func mileage(offer: Dictionary) -> int:
	var total: int = 0
	for link: Dictionary in offer.get("products", []) + offer.get("bonuses", []):
		var product: Dictionary = link.product.definition
		if int(product.get("UnitID", 0)) == 34 and int(product.get("ClassID", 0)) == 1: total += int(product.get("Amount", 0))
	return total
