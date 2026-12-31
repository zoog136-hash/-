extends RefCounted
## 드래곤의 용옥 (user decision 2026-12-24): the live original offer is
## MarketPurchase 69682, one ItemClass 195112 for 1,000,000 아데나.
##
## Its only restriction row is type 19 (two-factor account), which has no
## meaning in the offline game and stands on this one purchase. Its product row
## is marked TestItem although it is the item on sale, so the shop admits it by
## this sale alone. Neither exception applies to any other purchase or item.
##
## The older ItemClass 124662 of the same name is another item (another
## category, sold by no current offer): a held one stays as it is.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const USE_TEXT = preload("res://scripts/ui/use_refusal_text.gd")
const PURCHASE: int = 69682
const ITEM: int = 195112
const RESTRICTION: int = 19
## Reuse is allowed in the last 24 hours of the running 용옥 (jade_grail_domain).
const REUSE_SECONDS: int = 86400
const REUSE_TEXT := ["UIErrorTextData_Korean", 27411, "신규 용옥은 기존 용옥 기간 만료 24시간 전부터 재사용이 가능합니다."]
const ACTIVE_TEXT := ["UITextData_Korean", 43792, "드래곤의 보호 버프 적용 중 ({0} 남음)"]

static func waives(purchase_id: int, row: Dictionary) -> bool:
	return purchase_id == PURCHASE and row.get("MarketRestrictionTypeId") == RESTRICTION

## Whether a product may give this item although its row is marked TestItem.
## Without a purchase (a paid order being received) the item itself decides.
static func gives(item_id: int, purchase_id: int = PURCHASE) -> bool:
	return item_id == ITEM and purchase_id == PURCHASE

static func _text(id: Variant) -> String:
	return str(SOURCE.row("DescData_Korean", int(id)).get("Description", "")).strip_edges()

## Plain bag stack of the original item, or {} without the original rows.
static var _record: Dictionary = {}
static func record() -> Dictionary:
	if not _record.is_empty(): return _record
	var item: Dictionary = SOURCE.row("ItemClass", ITEM)
	var label: String = _text(item.get("DescID", 0)) if not item.is_empty() else ""
	if label.is_empty(): return {}
	_record = {"name":"%s · 원본#%d" % [label, ITEM], "source_display_name":label, "desc":_text(item.get("StoryDescID", 0)),
		"grade":_text(SOURCE.row("Grade", int(item.get("GradeID", 0))).get("DescID", 0)), "type":"소모품", "slot":"consumable", "stackable":true,
		"weight":int(item.get("Weight", 0)), "source_weight_origin":"current523_original_estimate", "source_weight_raw":item.get("Weight", 0), "source_max_stack":int(item.get("MaxStackAmount", 0)),
		"source":"twilight-shop523-jade", "source_item_class_id":ITEM, "sourceId":"m523:item:%d" % ITEM, "source_bless_raw":1,
		"droppable":false, "sellable":false, "storable":item.get("IsStorable", false), "tradable":item.get("IsTradable", false)}
	return _record

## The registered bag key ("" without the original): read every second by the
## blessing panel, so it never asks the definition archive.
static func key() -> String:
	return str(_record.get("name", ""))

static func bindings() -> Dictionary:
	var row: Dictionary = record()
	return {"4:%d" % ITEM:{"name":str(row.name), "record":row}} if not row.is_empty() else {}

## Adds the record to the item registries. Called after the start has built its
## weight index, so the baked startup inputs keep their bytes.
static func register(world) -> void:
	var row: Dictionary = record()
	if row.is_empty() or not world._find_catalog_item_record(str(row.name)).is_empty(): return
	var catalog_size: int = world.catalog_db["아이템"].size()
	var item_size: int = world.item_db.size()
	world.item_db.append(row.duplicate(true))
	var entry: Dictionary = row.duplicate(true)
	world.catalog_db["아이템"].append(entry)
	# world._index_catalog_item_sources has run: without its two entries the
	# quick slot search cannot offer an item that is not held.
	world.catalog_item_by_source_id[entry.sourceId] = entry
	world.catalog_item_variant_count[entry.name] = 1
	world._index_item_weights_appended(catalog_size, item_size)

## Uses one 용옥 through the existing jade owner and says the result.
static func use(runtime) -> void:
	var result: Dictionary = runtime.execute("jade_grail", {"op":"jade_use", "item_id":ITEM})
	var message: String = str(result.get("error", ""))
	# An internal reason code (no words) becomes the original item refusal.
	if result.get("ok", false):
		var seconds: int = maxi(0, int(runtime.world.ain_service.dragon_orb_expires_at) - runtime.effective_now())
		message = USE_TEXT.original(ACTIVE_TEXT).replace("{0}", "%d일" % ceili(seconds / 86400.0))
	elif message == "jade_reuse_requires_final_24_hours": message = USE_TEXT.original(REUSE_TEXT)
	elif not message.contains(" "): message = USE_TEXT.original(USE_TEXT.ITEM)
	runtime.world.hud.show_message(message)
