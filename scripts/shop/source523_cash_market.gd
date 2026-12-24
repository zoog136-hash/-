extends RefCounted
## Original cash-store offers sold for game diamonds at the user's stated rate.
## KRW prices come from public NC notices (or the App Store list) recorded in the
## data file. The original offer/goods rows stay authoritative; only the payment
## is replaced, and the store-duplicate rows of one offer are not sold twice.
const PATH: String = "res://data/shop/source523_cash_market.json"
const SCHEMA: String = "twilight.source523.cash-market.v1"
const STORE_UNIT: int = 37
## Offline default for original per-period purchase limits of these offers.
const RESET_HOUR: int = 5
const CALENDAR_OFFSET_MINUTES: int = 540
## 빛나는 성장 패키지: one purchase per character, for its whole life.
## 사용자 지정 규칙 (user decision 2026-12-21, "성장패키지 케릭당1회 구매"), NOT an
## original value: the 523 tables hold no MarketPurchaseRestriction row for it,
## and its original text (MarketPurchase_Korean.DescriptionDescID 2439643, NC
## notice 2026-07-14) says 전체 서버 통합 계정 당 매월 4회. The price and the
## contents stay the original offer's.
const ONCE_PER_CHARACTER: Dictionary = {110853:true}
## Displayed offers no wallet can ever buy here: not listed in any tab, the
## search or the recommendations (user decision 2026-12-24; a TWILIGHT choice,
## the original lists them). quote() refuses each on its own, so nothing that
## could be bought is hidden; shop_points523_main_test asks quote() again, so
## an offer that becomes buyable is noticed. Goods and orders already owned are
## not touched. MarketPurchase ID → why it cannot be bought.
const HIDDEN_UNBUYABLE: Dictionary = {
	1471:"paid with TestItem 6171, a tutorial currency nothing gives",
	95441:"MarketRestrictionType 12 and AdditionalService 101 (Unit 281) have no owner",
	85582:"MarketRestrictionType 12 and AdditionalService 82 (Unit 281) have no owner",
}
## The local shop lifts the original daily counts (source523_shop_catalog
## market_purchase_restrictions). User decision 2026-12-24 "하루 3개": 54204
## 드래곤의 다이아몬드 (각인) keeps its original row (3 a day).
const KEEPS_DAILY_LIMIT: Dictionary = {54204:true}
## UITextData_Korean 51218, the original line for a product already bought.
const PURCHASED_REASON: String = "구매가 완료된 상품입니다."
static var _doc: Dictionary = {}
static var _duplicates: Dictionary = {}

static func data() -> Dictionary:
	if not _doc.is_empty(): return _doc
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary or parsed.get("schema") != SCHEMA or parsed.get("enabled") != true or not parsed.get("entries") is Dictionary: return {}
	var rate: Dictionary = parsed.get("rate", {})
	if int(rate.get("diamonds", 0)) <= 0 or int(rate.get("krw", 0)) <= 0: return {}
	_duplicates.clear()
	for key: String in parsed.entries:
		var row: Dictionary = parsed.entries[key]
		# The recorded diamond amount must equal the stated conversion.
		if int(row.get("diamonds", -1)) != diamonds_for(int(row.get("krw", 0)), rate): return {}
		for other: Variant in row.get("duplicate_store_purchase_ids", []): _duplicates[int(other)] = int(key)
	_doc = parsed
	return _doc

static func diamonds_for(krw: int, rate: Dictionary) -> int:
	if krw <= 0: return 0
	var numerator: int = krw * int(rate.diamonds)
	var denominator: int = int(rate.krw)
	return int((numerator + denominator - 1) / denominator)

static func entry(purchase_id: int) -> Dictionary:
	return data().get("entries", {}).get(str(purchase_id), {})

static func listed(purchase_id: int) -> bool:
	return not entry(purchase_id).is_empty()

## Another store's copy of a listed offer (Google/iOS/web rows share one offer).
static func duplicate_of(purchase_id: int) -> int:
	data()
	return int(_duplicates.get(purchase_id, 0))

static func once_per_character(purchase_id: int) -> bool:
	return ONCE_PER_CHARACTER.has(purchase_id)

## Whether the character that owns this shop state (source523_shop_runtime
## `state`) already bought a once-per-character offer. The shop state is a
## private field of each character's save (account_store SHARED does not list
## it); purchases made before the rule count too.
static func purchase_completed(purchase_id: int, state: Dictionary) -> bool:
	if not once_per_character(purchase_id): return false
	for purchase: Dictionary in state.get("purchases", {}).get(str(purchase_id), []):
		if int(purchase.quantity) > 0: return true
	return false

## The user rule in the original row's own shape: type 3 (purchase count),
## 1 unit, DurationUnitId 111 (whole life). The shop runtime's own purchase
## limit check refuses a second purchase, or two at once, before any debit.
static func once_restriction(purchase_id: int) -> Dictionary:
	return {"MarketPurchaseId":purchase_id,"MarketRestrictionTypeId":3,"ValueUnitId":1,"Value":1,"DurationUnitId":111,"DurationValue":1}

static func hidden(purchase_id: int, payment: Dictionary) -> bool:
	if int(payment.get("UnitID", 0)) != STORE_UNIT: return false
	return not listed(purchase_id)

static func payment_quote(purchase_id: int, quantity: int) -> Dictionary:
	var found: Dictionary = entry(purchase_id)
	if found.is_empty():
		if duplicate_of(purchase_id) > 0: return {"ok":false, "reason":"같은 상품의 다른 스토어 행입니다 · 상품 #%d에서 구매하세요" % duplicate_of(purchase_id)}
		return {"ok":false, "reason":"외부 결제 상품 · TWILIGHT 다이아 환산가 미등록"}
	var payment: Dictionary = data().payment
	var amount: int = int(found.diamonds)
	if amount <= 0 or quantity < 1 or quantity > 1000: return {"ok":false, "reason":"상품 또는 수량 오류"}
	return {"ok":true, "unit_id":int(payment.unit_id), "class_id":int(payment.class_id), "unit_amount":amount,
		"quantity":quantity, "total":amount * quantity, "can_purchase":false,
		"twilight_cash_conversion":{"krw":int(found.krw), "diamonds":amount, "rate":data().rate.duplicate(true), "origin":found.get("origin", {}).duplicate(true)}}

static func strip(purchase_id: int, product: Dictionary) -> bool:
	if not listed(purchase_id): return false
	for rule: Dictionary in data().get("strip_products", []):
		if int(product.get("UnitID", -1)) == int(rule.unit_id) and int(product.get("ClassID", -1)) == int(rule.class_id): return true
	return false

static func describe(purchase_id: int) -> String:
	var found: Dictionary = entry(purchase_id)
	if found.is_empty(): return ""
	var origin: Dictionary = found.get("origin", {})
	return "TWILIGHT 환산가: 다이아 %d (원작 %s원 · 2000다이아=55,000원 기준)\n가격 출처: %s %s" % [int(found.diamonds), _comma(int(found.krw)), str(origin.get("title", "")), str(origin.get("posted", ""))]

static func _comma(value: int) -> String:
	var text: String = str(value)
	var out: String = ""
	while text.length() > 3:
		out = "," + text.substr(text.length() - 3) + out
		text = text.substr(0, text.length() - 3)
	return text + out
