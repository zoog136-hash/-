extends RefCounted
## Runtime view of every unusable original item: the retired lists
## (retired_enhancement_items523.gd, unchanged) plus the 2026-12-08 removals
## (removed_items523.gd: deleted event items, routine ItemPay mission items,
## option-awakening confirm tickets; docs/ITEMS523_REMOVAL.md). Same API as
## RETIRED so a runtime owner only swaps its preload. The baked projections
## keep reading the retired lists alone (startup bake outputs unchanged).
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const REMOVED = preload("res://scripts/loot/removed_items523.gd")
const MARKET = RETIRED.MARKET
const QUEST_ONLY = RETIRED.QUEST_ONLY
const DISPLAY_IDS = RETIRED.DISPLAY_IDS
const IDS = RETIRED.IDS
const AUDIT_IDS = RETIRED.AUDIT_IDS
const AUDIT_SCROLL_IDS = RETIRED.AUDIT_SCROLL_IDS
const REASON := RETIRED.REASON

static func removed(id: Variant) -> bool:
	return _removed(id)

static func item(id: Variant) -> bool:
	return RETIRED.item(id) or _removed(id)

static func previously_excluded(id: Variant) -> bool:
	return RETIRED.previously_excluded(id) or _removed(id)

static func display_name(value: String) -> bool:
	return RETIRED.display_name(value)

static func display_reward(row: Dictionary) -> bool:
	return RETIRED.display_reward(row) or _removed(row.get("item_class_id")) or _removed(row.get("approx_substituted_from"))

static func reward(row: Dictionary) -> bool:
	return item(row.get("item_class_id")) or item(row.get("approx_substituted_from"))

static func display_record(row: Dictionary) -> bool:
	return RETIRED.display_record(row) or _removed(row.get("source_item_class_id"))

static func audited_item(id: Variant) -> bool:
	return RETIRED.audited_item(id)

static func record(row: Dictionary) -> bool:
	return RETIRED.record(row) or _removed_record(row)

static func _removed_record(row: Dictionary) -> bool:
	if _removed(row.get("source_item_class_id")):return true
	if row.get("source")=="twilight_dungeon_adaptation":return _removed(row.get("declared_source_item"))
	var key: Variant=row.get("sourceId")
	if not key is String:return false
	if key.begins_with("cash523:"):
		var digits: String=key.trim_prefix("cash523:")
		return digits.is_valid_int() and digits==str(int(digits)) and _removed(int(digits))
	if not key.begins_with("m523:item:"):return false
	var tokens: PackedStringArray=key.split(":")
	if tokens.size()!=3 and (tokens.size()!=5 or tokens[3]!="bless" or tokens[4] not in ["1","2","3"]):return false
	return tokens[2].is_valid_int() and tokens[2]==str(int(tokens[2])) and _removed(int(tokens[2]))

static func retired_reference(value: String) -> bool:
	if RETIRED.retired_reference(value):return true
	var key: String=value.get_slice("@@@",0).trim_suffix(" · 축복").trim_suffix(" · 저주")
	return _removed(RETIRED._reference_item_id(key))

static func display_reference(value: String) -> bool:
	if RETIRED.display_reference(value):return true
	var key: String=value.get_slice("@@@",0).trim_suffix(" · 축복").trim_suffix(" · 저주")
	return _removed(RETIRED._reference_item_id(key))

static func _reference_item_id(key: String) -> int:
	return RETIRED._reference_item_id(key)

## As RETIRED.craft_inputs, with the removals counted as retired alternatives.
static func craft_inputs(rows: Array) -> Dictionary:
	var kept: Array = []
	var slots: Dictionary = {}
	var retired: Dictionary = {}
	for row: Dictionary in rows:
		var slot: Variant = row.get("SlotIndex")
		if item(row.get("ItemClassID")):
			retired[slot]=row.ItemClassID
		else:
			slots[slot]=true
			kept.append(row)
	for slot: Variant in retired:
		if slot==null or not slots.has(slot):return {"ok":false,"item_id":retired[slot]}
	return {"ok":true,"rows":kept if not retired.is_empty() else rows}

static func catalog(rows: Array) -> Array:
	var result: Array=[]
	var changed:=false
	for i: int in rows.size():
		var row: Variant=rows[i]
		if row is Dictionary and record(row):
			if not changed:result=rows.slice(0,i);changed=true
		elif changed:result.append(row)
	return result if changed else rows

## A 2026-12-08 removal, unless an original market offer still sells it now
## (market_removal_policy523.kept_now: Package tab always, user decision
## 2026-12-10; other tabs while the offer's sale window is open or the
## item's "-MM/DD 삭제" date has not passed). Run time only, never baked.
static func _removed(id: Variant) -> bool:
	return REMOVED.item(id) and not MARKET.kept_now(id)
