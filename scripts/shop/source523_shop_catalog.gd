extends "res://scripts/shop/source523_shop_input.gd"
## Optional source commerce catalog. It never changes wallets, saves or clocks.
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const CashMarket = preload("res://scripts/shop/source523_cash_market.gd")
const ItemData = preload("res://scripts/resources/current523_item_data.gd")
const DragonJade = preload("res://scripts/shop/dragon_jade523.gd")

const PackedRows = preload("res://scripts/shop/packed_relation_rows.gd")

static var _session: RefCounted
## Test switch: false keeps the relation tables as source523_shop_input.gd does.
static var packed_relations: bool = true
## JOINS table -> its rows in columns (packed_relation_rows.gd). A table that
## does not fit stays in the form of source523_shop_input.gd, whose file is a
## bake key input and therefore unchanged.
var _packed: Dictionary = {}

func _activate(tables: Dictionary, indices: Dictionary, actual: String, input_identity: Dictionary, shared: Dictionary) -> bool:
	var packed: Dictionary = {}
	var other_tables: Dictionary = tables.duplicate(false)
	var other_indices: Dictionary = indices.duplicate(false)
	if packed_relations:
		for table: String in JOINS:
			var columns: RefCounted = PackedRows.pack(tables[table], JOINS[table], indices.get(table))
			if columns == null: continue
			packed[table] = columns
			other_tables[table] = []
			other_indices[table] = {}
	if not super._activate(other_tables, other_indices, actual, input_identity, shared): return false
	_packed = packed
	return true

func rows(table: String) -> Array:
	if not _packed.has(table): return super.rows(table)
	var all: Array = []
	for position: int in _packed[table].size(): all.append(_packed[table].row(position))
	return all

func _join_row(table: String, position: int) -> Dictionary:
	return _packed[table].row(position) if _packed.has(table) else super._join_row(table, position)

func _link_rows(table: String, id: int) -> Array:
	return _packed[table].related(id) if _packed.has(table) else super._link_rows(table, id)

func _related(table: String, id: int) -> Array:
	return _packed[table].related(id) if _packed.has(table) else super._related(table, id)

func record(table: String, id: int) -> Dictionary:
	return _packed[table].record(id) if _packed.has(table) else super.record(table, id)

## Whether ServerLimit set `id` comes from a table that never changes while it
## is loaded (a caller may keep the answer), not from a caller's own rows.
func server_limits_packed(id: int) -> bool:
	return _packed.has("ServerLimit") and _packed.ServerLimit.has_group(id)

static func session() -> RefCounted:
	if _session == null:
		_session = load("res://scripts/shop/source523_shop_catalog.gd").new()
		var arguments: Dictionary = _pack_arguments()
		if arguments.explicit: _session.load_pack(arguments.path,arguments.sha256)
		else: _session.load_original()
	return _session

## Drops the session model; the next session() reads it again (from the
## device's packed definitions, not by re-parsing the original).
static func release() -> void:
	_session = null

func _item_class_unit(unit_id: int) -> bool:
	# ClassID alone does not identify an item namespace.
	return _definition_record("Unit",unit_id).get("Name") == "ItemClassID"

func shelf_identity(item_id: int) -> Dictionary:
	# ItemData._describe sets top-level exclusion only from TestItem and
	# the original ItemClass declaration. A missing source must retain the
	# same compiled-shop fallback as a full quote.
	if item_id>0 and not ItemData.SOURCE.identity().is_empty():
		var item: Dictionary=ItemData.SOURCE.row("ItemClass",item_id)
		if not item.is_empty():
			var test: Variant=item.get("TestItem")
			var excluded: bool=typeof(test)==TYPE_BOOL and bool(test)
			return {"excluded":excluded or not ItemData.SOURCE.declared_exclusion("ItemClass",item).is_empty()}
	return item_identity(item_id)

func item_identity(item_id: int) -> Dictionary:
	var original: Dictionary = ItemData.describe(item_id)
	var raw: Variant = original.get("item_class",{})
	if raw is Dictionary and not raw.is_empty():
		original["source_available"] = true
		return original
	# A missing optional original input does not replace an installed shop pack.
	var compiled: Dictionary = record("ItemClass",item_id)
	original["item_class"] = compiled
	original["source_available"] = false
	original["compiled_shop_available"] = not compiled.is_empty()
	original["reference_only"] = true
	original["can_activate"] = false
	if compiled.get("TestItem") is bool and compiled.TestItem:
		original["ok"] = false
		original["excluded"] = true
	return original

func _purchase_reference(id: int) -> Dictionary:
	var purchase: Dictionary = _definition_record("MarketPurchase_Korean",id)
	if purchase.is_empty(): return {}
	var limits: Array = []
	for link: Dictionary in _definition_related("MarketPurchaseServerLimitGroup","MarketPurchaseID",id):
		limits.append({"link":link,"servers":_definition_related("ServerLimit","ServerLimitSetID",int(link.ServerLimitSetID))})
	return {"purchase":purchase,
		"payment":_definition_record("MarketPayment_Korean",int(purchase.MarketPaymentID)),
		"products":_definition_related("MarketPurchaseProduct","MarketPurchaseID",id),
		"bonuses":_definition_related("MarketBonusForPurchase","MarketPurchaseID",id),
		"restrictions":_definition_related("MarketPurchaseRestriction","MarketPurchaseId",id),
		"server_limits":limits,"displays":_definition_related("MarketDisplay","PurchaseID",id),
		"effective_from":_definition_record("DateTimes_Korean",int(purchase.EffectiveFromId)),
		"effective_to":_definition_record("DateTimes_Korean",int(purchase.EffectiveToId)),
		"reference_only":true,"can_purchase":false}

func _product_reference(id: int) -> Dictionary:
	var purchases: Array = []
	for table: String in ["MarketPurchaseProduct","MarketBonusForPurchase"]:
		for link: Dictionary in _definition_related(table,"MarketProductID",id):
			purchases.append({"relation":table,"link":link,"offer":_purchase_reference(int(link.MarketPurchaseID))})
	return {"product":_definition_record("MarketProduct",id),
		"additional":_definition_related("MarketProductAdditional","MarketProductID",id),
		"purchases":purchases,"reference_only":true,"can_purchase":false}

func item_references(item_id: int) -> Dictionary:
	var identity: Dictionary = item_identity(item_id)
	var item: Dictionary = identity.get("item_class",{})
	if item.is_empty():
		return {"item_id":item_id,"identity":identity,"unavailable":true,"reference_only":true,"can_purchase":false}
	var merchants: Array = []
	for goods: Dictionary in _definition_related("MerchantGoods","ItemClassID",item_id):
		merchants.append({"goods":goods,
			"required_buff_card":_definition_record("BuffCard",int(goods.get("LimitBuffCardID",0))),
			"reference_only":true,"can_purchase":false})
	var products: Array = []
	for product_row: Dictionary in _definition_related("MarketProduct","ClassID",item_id):
		if _item_class_unit(int(product_row.UnitID)): products.append(_product_reference(int(product_row.ID)))
	var additional: Array = []
	for link: Dictionary in _definition_related("MarketProductAdditional","ClassID",item_id):
		if _item_class_unit(int(link.UnitID)):
			additional.append({"link":link,"parent":_product_reference(int(link.MarketProductID))})
	var payments: Array = []
	for payment: Dictionary in _definition_related("MarketPayment_Korean","ClassID",item_id):
		if not _item_class_unit(int(payment.UnitID)): continue
		var purchases: Array = []
		for purchase: Dictionary in _definition_related("MarketPurchase_Korean","MarketPaymentID",int(payment.ID)):
			purchases.append(_purchase_reference(int(purchase.ID)))
		payments.append({"payment":payment,"purchases":purchases})
	# These are original references, including unresolved/off-sale conditions.
	# They never activate a merchant, declare a price, or authorize a transaction.
	return {"item_id":item_id,"identity":identity,"merchant_goods":merchants,
		"market_products":products,"market_additional":additional,"market_payments":payments,
		"shop_pack_sha256":loaded_sha256,"reference_only":true,"can_purchase":false,
		"excluded":identity.get("excluded",false)}

func label(id: int) -> String:
	return str(record("DescData_Korean", id).get("Description", ""))

func unit_name(id: int) -> String:
	return str(record("Unit", id).get("Name", str(id)))

func currency(id: int) -> Dictionary:
	var definition: Dictionary = record("Currency", id)
	if definition.is_empty(): return {}
	var sources: Array = _related("CurrencyUnitClass", id)
	var for_give: Array = []
	for source: Dictionary in sources:
		if source.get("ForGive") == true: for_give.append(source.duplicate(true))
	return {"definition":definition, "sources":sources, "for_give":for_give}

func product(id: int) -> Dictionary:
	return {"definition":record("MarketProduct", id), "additional":_related("MarketProductAdditional", id)}

## Boot registration only needs the ordered original ItemClass products. The
## full offer (conditions, labels, dates and additional rows) is still used by
## the UI and the quote/transaction owner. No availability inference here.
func install_item_products(id: int, include_bonuses: bool) -> PackedInt64Array:
	var result := PackedInt64Array()
	if record("MarketPurchase_Korean", id).is_empty(): return result
	for table: String in (["MarketPurchaseProduct", "MarketBonusForPurchase"] if include_bonuses else ["MarketPurchaseProduct"]):
		for link: Dictionary in _link_rows(table, id):
			var row: Dictionary = record("MarketProduct", int(link.MarketProductID))
			if int(row.get("UnitID", 0)) == 4: result.append(int(row.ClassID))
	return result

## A purchase is one contract. Removing a required product, bonus, or
## payment would sell a different bundle or produce a free purchase.
func market_offer_retired(id: int) -> bool:
	if not _retired_offers.has(id):
		_retired_offers[id] = _references_retired_item(id)
	return _retired_offers[id]

func _references_retired_item(id: int) -> bool:
	var purchase: Dictionary = record("MarketPurchase_Korean", id)
	var payment: Dictionary = record("MarketPayment_Korean", int(purchase.get("MarketPaymentID",0)))
	if _retired_item_unit(payment,false):return true
	for table: String in ["MarketPurchaseProduct", "MarketBonusForPurchase"]:
		for link: Dictionary in _link_rows(table, id):
			var row: Dictionary = record("MarketProduct",int(link.MarketProductID))
			if CashMarket.strip(id,row):continue
			if _retired_item_unit(row,true):return true
	return false

func _retired_item_unit(row: Dictionary, giving: bool) -> bool:
	match int(row.get("UnitID",0)):
		4: return RETIRED.item(row.get("ClassID"))
		201:
			var unit: Dictionary = currency(int(row.get("ClassID",0)))
			var sources: Array = unit.get("for_give" if giving else "sources",[])
			var retired: bool = false
			for source: Dictionary in sources:
				if int(source.UnitID)==34:return false
				if int(source.UnitID)!=4:continue
				if not RETIRED.item(source.ClassID):return false
				retired=true
			return retired
	return false

## The storefront needs only these condition rows when choosing what to
## show. A missing purchase has no server limits, just as market_offer().
func market_server_limit_sets(id: int) -> Array[int]:
	var result: Array[int] = []
	var rows: Array = _link_rows("MarketPurchaseServerLimitGroup", id)
	if rows.is_empty() or record("MarketPurchase_Korean", id).is_empty(): return result
	for row: Dictionary in rows: result.append(int(row.ServerLimitSetID))
	return result

func market_offer(id: int) -> Dictionary:
	var purchase: Dictionary = record("MarketPurchase_Korean", id)
	if purchase.is_empty(): return {}
	var products: Array = []
	var bonuses: Array = []
	for link: Dictionary in _related("MarketPurchaseProduct", id):
		products.append({"link":link, "product":product(int(link.MarketProductID))})
	for link: Dictionary in _related("MarketBonusForPurchase", id):
		bonuses.append({"link":link, "product":product(int(link.MarketProductID))})
	return {"purchase":purchase, "name":label(int(purchase.get("DescID", 0))),
		"description":label(int(purchase.get("DescriptionDescID", 0))),
		"payment":record("MarketPayment_Korean", int(purchase.get("MarketPaymentID", 0))),
		"products":products, "bonuses":bonuses, "restrictions":_related("MarketPurchaseRestriction", id),
		"server_limits":_related("MarketPurchaseServerLimitGroup", id), "displays":_related("MarketDisplay", id),
		"effective_from":record("DateTimes_Korean", int(purchase.get("EffectiveFromId", 0))),
		"effective_to":record("DateTimes_Korean", int(purchase.get("EffectiveToId", 0)))}

## Effective limits for local, game-currency purchases in the paid shop.
## Keep the archived offer exact for receipts, reference screens and audits.
func market_purchase_restrictions(offer: Dictionary) -> Array:
	var rows: Array = offer.restrictions
	# User rule (not an original row): see CashMarket.ONCE_PER_CHARACTER.
	var purchase_id: int = int(offer.purchase.ID)
	# 용옥: the two-factor account row means nothing offline (dragon_jade523.gd).
	if purchase_id == DragonJade.PURCHASE: rows = rows.filter(func(row: Dictionary) -> bool: return not DragonJade.waives(purchase_id, row))
	if CashMarket.once_per_character(purchase_id): return rows + [CashMarket.once_restriction(purchase_id)]
	if CashMarket.KEEPS_DAILY_LIMIT.has(purchase_id) or not rows.any(_daily_market_count): return rows
	var payment: Dictionary = offer.payment
	var unit: int = int(payment.get("UnitID", 0))
	if unit == CashMarket.STORE_UNIT:
		if not CashMarket.listed(int(offer.purchase.ID)): return rows
	else:
		if unit not in [4, 34, 201] or payment.get("MarketPaymentTypeID") != 4 or payment.get("ClassChangeDiscount") == true or int(payment.get("Amount", 0)) <= 0:
			return rows
		var bm_category: bool = false
		for display: Dictionary in offer.displays:
			var category: Dictionary = _definition_record("MarketDisplayCategoryType", int(display.get("DisplayCategoryTypeID", 0)))
			if category.get("DisplayOnBmShopCategory") == true:
				bm_category = true
				break
		if not bm_category: return rows
	return rows.filter(func(row: Dictionary) -> bool: return not _daily_market_count(row))

static func _daily_market_count(row: Dictionary) -> bool:
	# The source Unit #61 is Days. Type #5 is a character-level restriction,
	# even on some rows that reuse the same Days duration columns.
	return row.get("MarketRestrictionTypeId") == 3 and row.get("ValueUnitId") == 1 \
		and row.get("DurationUnitId") == 61 and row.get("DurationValue") == 1

func purchase_group(id: int) -> Array:
	var result: Array = _related("MarketPurchaseGroup", id)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.Index) < int(b.Index))
	return result

## Use the verified column relation for the complete shared table only.
## Explicit packs and partial selections keep their own rows.
func buy_list_rows() -> Array:
	if is_same(_shared.get("MerchantGoods"),true):
		return Definitions.rows_matching("MerchantGoods","DialogActionTypeID",{2:true})
	return rows("MerchantGoods")

func merchant_offer(id: int) -> Dictionary:
	var goods: Dictionary = record("MerchantGoods", id)
	if goods.is_empty(): return {}
	var item: Dictionary = record("ItemClass", int(goods.get("ItemClassID", 0)))
	var raw_product: Dictionary = _checked_product([item.get("Cost", 0), goods.get("Percentage", 0), goods.get("Amount", 0)])
	# This is an arithmetic diagnostic, never a buy/sell quote or a probability.
	return {"goods":goods, "item":item, "raw_price_product":raw_product,
		"price_status":"UNKNOWN_FORMULA", "can_purchase":false}

static func _checked_product(values: Array) -> Dictionary:
	var result: int = 1
	for value: Variant in values:
		if not _integer(value) or int(value) < 0: return {"ok":false, "reason":"금액 필드 오류"}
		var integer: int = int(value)
		if integer > 0 and result > MAX_EXACT_INTEGER / integer:
			return {"ok":false, "reason":"정확한 금액 범위 초과"}
		result *= integer
	return {"ok":true, "value":result}

func payment_quote(purchase_id: int, quantity: int) -> Dictionary:
	var offer: Dictionary = market_offer(purchase_id)
	if offer.is_empty() or quantity < 1 or quantity > 1000: return {"ok":false, "reason":"상품 또는 수량 오류"}
	var payment: Dictionary = offer.payment
	if not payment.is_empty() and int(payment.get("UnitID", 0)) == CashMarket.STORE_UNIT:
		# Original store payment replaced by the recorded TWILIGHT diamond price.
		return CashMarket.payment_quote(purchase_id, quantity)
	if payment.is_empty() or int(payment.get("MarketPaymentTypeID", -1)) != 4:
		return {"ok":false, "reason":"외부 결제·무료·쿠폰 경로는 미연결"}
	if payment.get("ClassChangeDiscount") == true:
		return {"ok":false, "reason":"클래스체인지 할인 조건 미확인"}
	var unit: int = int(payment.get("UnitID", 0))
	var class_id: int = int(payment.get("ClassID", 0))
	if unit not in [4, 34, 201]: return {"ok":false, "reason":"미해석 결제 단위"}
	if (unit == 201 and record("Currency", class_id).is_empty()) or (unit == 4 and record("ItemClass", class_id).is_empty()) or (unit == 34 and record("IntangibleItemClass", class_id).is_empty()):
		return {"ok":false, "reason":"결제 대상 연결 누락"}
	var total: Dictionary = _checked_product([payment.get("Amount", -1), quantity])
	if not total.ok: return total
	# Only a source payment amount. It confers no authority to purchase/deliver.
	return {"ok":true, "unit_id":unit, "class_id":class_id, "unit_amount":int(payment.Amount),
		"quantity":quantity, "total":int(total.value), "can_purchase":false}

func activation(purchase_id: int, context: Dictionary = {}) -> Dictionary:
	var offer: Dictionary = market_offer(purchase_id)
	if offer.is_empty(): return {"state":"blocked", "reasons":["상품 없음"]}
	var reasons: Array[String] = []
	if offer.purchase.get("OnSale") != true: reasons.append("판매 중 아님")
	if offer.displays.is_empty(): reasons.append("현재 진열 연결 없음")
	if offer.effective_from.is_empty() or offer.effective_to.is_empty():
		reasons.append("상품 기간 연결 미확인")
	else:
		# No clock/timezone policy is selected here; the source has no timezone.
		reasons.append("상품 기간의 시간 기준·경계 미확인")
	for limit: Dictionary in offer.server_limits:
		var servers: Array = _related("ServerLimit", int(limit.ServerLimitSetID))
		var matched: bool = false
		for server: Dictionary in servers:
			if context.get("world_no", -1) == int(server.WorldNo) and context.get("region", "") == str(server.ServiceRegionCode): matched = true
		if not matched: reasons.append("서버 조건 미충족 또는 미확인 · Set %d" % int(limit.ServerLimitSetID))
	var restrictions: Array = market_purchase_restrictions(offer)
	if not restrictions.is_empty(): reasons.append("구매 제한 %d개 · 범위·기간별 판정 미연결" % restrictions.size())
	if not payment_quote(purchase_id, 1).get("ok", false): reasons.append("결제 경로 미연결")
	reasons.append("결제·보관함 수령 경로 검증 필요")
	return {"state":"blocked", "reasons":reasons, "can_purchase":false}

