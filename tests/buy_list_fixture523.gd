extends RefCounted
## Stand-in for world.source_shop's original BuyList price in fixture hosts
## (no pack). Since audit #1539 a sale is priced only by
## source523_shop_runtime.buy_list_price: MerchantGoods DialogActionTypeID 2
## (BuyList) × ItemClass.Cost × Percentage / 100; an item without a BuyList
## row is not bought. `units` maps a fixture ItemClassID to its unit price.
var units: Dictionary = {}

func _init(fixture_units: Dictionary = {}) -> void:
	units = fixture_units

func buy_list_price(item_class_id: int, bless: int = 1) -> Dictionary:
	if not units.has(item_class_id): return {"ok":false,"reason":"원본 매입 대상이 아닙니다 · 원본 매입 목록(BuyList)에 없는 아이템은 판매할 수 없습니다"}
	if bless != 1: return {"ok":false,"reason":"원본 매입은 일반 아이템만 받습니다"}
	return {"ok":true,"unit":int(units[item_class_id]),"row":{"ID":item_class_id},"price_basis":"원본 매입행 #%d (fixture)" % item_class_id}
