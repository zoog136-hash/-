extends RefCounted
## Warehouse deposit gate on the original ItemClass.IsStorable flag.
## The original row is read through `item_row` (id -> Dictionary); an empty
## row (original definitions not installed) never blocks, so no storage rule
## is invented without the original. Only an explicit IsStorable == false
## blocks a deposit.
const CURRENCY=preload("res://scripts/loot/currency_drops.gd")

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
