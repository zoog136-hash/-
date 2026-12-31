extends RefCounted
## Warehouse deposit gate on the original ItemClass.IsStorable flag.
## The original row is read through `item_row` (id -> Dictionary); an empty
## row (original definitions not installed) never blocks, so no storage rule
## is invented without the original. Only an explicit IsStorable == false
## blocks a deposit.
const CURRENCY=preload("res://scripts/loot/currency_drops.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
## BonusType 8712 StorableOnEnchant ("창고 보관 가능"): an item the warehouse
## refuses is taken from this enhancement level on. Its second number (250,000
## or 500,000) looks like a fee, but no original text says so: nothing is paid.
const FROM_LEVEL_TYPE:=8712
## Records the shop makes for original items (cash packages and what they hold,
## 각인 skill books, draw tickets), each with its exact source_item_class_id.
const SHOP_SOURCES: Array[String]=["twilight-cash-package","twilight-cash-package-item","twilight-shop523-book","twilight-shop523-ticket"]
static var _from_level: Dictionary={}
static var _generation: int=-1

## The level from which the item may be stored, or -1 without such a row.
static func from_level(id: int) -> int:
	if id<=0 or SOURCE.not_installed():return -1
	if _generation!=SOURCE.cache_generation():
		_generation=SOURCE.cache_generation()
		_from_level.clear()
	if not _from_level.has(id):
		_from_level[id]=-1
		for link: Dictionary in SOURCE.related("ItemBonus","ItemClassID",id):
			var bonus: Dictionary=SOURCE.row("Bonus",int(link.get("BonusID",0)))
			if int(bonus.get("BonusTypeID",0))==FROM_LEVEL_TYPE:_from_level[id]=int(bonus.get("Value",-1))
	return _from_level[id]

## The original ItemClass ID an original wallet record names, or 0.
## (Native records are gated by world._warehouse_record_deposit_blocked.)
## A wallet record (currency_drops.wallet_record, source "original_wallet")
## names it in source_wallet_item_class_id; an older wallet record without
## that field is resolved through the same WALLET_ITEM_CLASS_IDS name map
## that builds the field.
static func item_class_id(record: Variant) -> int:
	if not record is Dictionary:return 0
	if record.has("source_wallet_item_class_id"):
		var value: Variant=record.source_wallet_item_class_id
		return int(value) if (value is int or value is float) else 0
	if record.get("source") == "original_wallet":
		return int(CURRENCY.WALLET_ITEM_CLASS_IDS.get(str(record.get("name","")), 0))
	return 0

static func deposit_blocked(record: Variant, item_row: Callable) -> bool:
	var id: int=item_class_id(record)
	if id <= 0:return false
	var row: Variant=item_row.call(id)
	return row is Dictionary and row.get("IsStorable") == false
