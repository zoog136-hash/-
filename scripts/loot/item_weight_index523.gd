extends RefCounted
## The inventory weight index rule for one catalog/item_db record, moved
## verbatim from world.gd. Kept free of world/player/HUD references: the
## startup bake "world_initial_item_weights" keys on this script's closure
## (current523_bake_producers.gd), so it must not name runtime classes.
const ITEM_OPTIONS = preload("res://scripts/item_options.gd")

## One catalog entry's weight into `index`; false when an original weight
## input is unresolved (the caller keeps the existing index).
static func index_entry(entry: Variant, rules: Dictionary, index: Dictionary) -> bool:
	if not (entry is Dictionary):
		return true
	var record: Dictionary = entry as Dictionary
	var name_value: String = str(record.get("name", ""))
	if name_value.is_empty():
		return true
	var type_defaults: Dictionary = rules.type_defaults
	var overrides: Dictionary = rules.overrides
	var source_weight: Dictionary = ITEM_OPTIONS._bulk_source_weight_input(record,rules.source_weight_policy)
	if source_weight.get("applicable",false):
		if not source_weight.get("ok",false):
			push_warning("원문 무게 입력 보류 · 기존 인덱스 보존: "+str(source_weight.get("problem","입력 미확정")))
			return false
		# Exact source zero remains zero; host positive-default bounds below
		# still belong only to the pre-existing legacy input path.
		index[name_value] = int(source_weight.weight)
		return true
	var raw_weight: int = int(overrides.get(name_value, ITEM_OPTIONS.item_weight(record, type_defaults)))
	if rules.original_weight_names.has(name_value) and overrides.has(name_value):
		index[name_value] = maxi(0, int(overrides[name_value]))
		return true
	if record.get("source_weight_origin") == "current523_original_estimate":
		index[name_value] = maxi(0, int(record.get("weight", 0)))
		return true
	if record.has("growth96_item_id"):
		index[name_value] = maxi(0,int(record.weight))
		return true
	if raw_weight <= 0 and str(record.get("slot", "")) != "currency" and str(record.get("type", "")) != "화폐" and not record.get("monsterbook_source_item",false):
		raw_weight = maxi(1, int(type_defaults.get(str(record.get("type", "")), 3)))
	index[name_value] = maxi(0, raw_weight)
	return true
