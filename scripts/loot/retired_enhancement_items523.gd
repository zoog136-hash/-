extends RefCounted
const QUEST_ONLY = preload("res://scripts/quests/retired_quest_items523.gd")
const DISPLAY_IDS = preload("res://scripts/loot/item_label_exclusions523.gd")
## 2026-12-08 removals (docs/ITEMS523_REMOVAL.md): deleted event items, mission
## items, option-awakening confirm tickets. Folded into the base list with the
## seed-archive rebuild, so catalog registration and every baked projection
## drop them too (they were filtered at runtime only before).
const REMOVED = preload("res://scripts/loot/removed_items523.gd")
const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
## Original market exemption (2026-12-10, user report "패키지 상품이 사라짐"):
## an ItemClass named by an original displayed offer (Package tab: every row,
## user decision PACKAGE_SELL_ALL_USER_DECISION_20261210; other tabs: OnSale)
## is not a folded removal. Date-independent (pinned definitions only), so the
## sealed bakes do not change with the clock; the sale-period and deletion-date
## rules apply at run time only (retired_runtime_items523 -> kept_now).
const MARKET = preload("res://scripts/shop/market_removal_policy523.gd")
## TWILIGHT gameplay decision, not a source dummy marker or save migration.
## The earlier enhancement retirement remains a separate exact list.
const IDS := {133134:true,133144:true,133154:true,133324:true,151863:true,151873:true,153904:true,153914:true,153924:true,153934:true,163603:true,163613:true,163623:true,163633:true,244282:true,351964:true,358932:true}
## User decision on the 124-ID audit: 38 additional exact IDs, not their
## categories or any same-name variant. No ownership record is rewritten.
const AUDIT_IDS := {
	161762:true,161772:true,161782:true,161792:true,165123:true,171134:true,171554:true,171564:true,
	171741:true,180083:true,180093:true,180103:true,180113:true,180232:true,180242:true,180252:true,180262:true,180453:true,
	183553:true,183563:true,183573:true,183583:true,184723:true,189504:true,202223:true,202233:true,202243:true,202253:true,
	202263:true,202273:true,205231:true,224743:true,224753:true,224763:true,237128:true,293142:true,293152:true,338684:true,
}
## Later exact instruction: exclude all 39 quest-teleport scrolls shown in
## the destination audit. This is not a ScrollTeleport category rule.
const AUDIT_SCROLL_IDS := {
	138531:true,138541:true,138551:true,138561:true,138571:true,138591:true,138601:true,138611:true,138621:true,138631:true,141203:true,
	155701:true,155711:true,155721:true,155731:true,155741:true,155761:true,155771:true,155781:true,155791:true,155801:true,
	188454:true,188464:true,188484:true,188514:true,188524:true,188534:true,188544:true,188554:true,189944:true,189964:true,189994:true,
	221921:true,221931:true,221951:true,221961:true,222811:true,222821:true,222831:true,
}
## The original UIErrorTextData_Korean 19531 sentence (2026-11-30: no owner
## wording on the screen); the held stack itself stays untouched.
const REASON := "사용할 수 없는 물품입니다."

static func item(id: Variant) -> bool:
	return previously_excluded(id) or DISPLAY_IDS.item(id) or folded_removal(id)

## A removed item that joins the base list. Period copies the alias map folds
## into a still-valid permanent item (item_period_aliases523, 101 of them carry
## a dated deletion marker) stay out: their holders keep the permanent item.
static func folded_removal(id: Variant) -> bool:
	if not REMOVED.item(id): return false
	if (id is int or id is float) and PERIOD.MAP.has(int(id)): return false
	return not MARKET.exempt(id)

static func previously_excluded(id: Variant) -> bool:
	return audited_item(id) or QUEST_ONLY.item(id)

static func display_name(value: String) -> bool:
	var label: String = value.strip_edges()
	return label.ends_with("(이벤트)") or label.begins_with("(퀘스트)")

static func display_reward(row: Dictionary) -> bool:
	return DISPLAY_IDS.item(row.get("item_class_id")) or DISPLAY_IDS.item(row.get("approx_substituted_from"))

static func reward(row: Dictionary) -> bool:
	return item(row.get("item_class_id")) or item(row.get("approx_substituted_from"))

static func display_record(row: Dictionary) -> bool:
	var label: String = str(row.get("source_display_name",""))
	if row.get("source")=="twilight_dungeon_adaptation" and DISPLAY_IDS.item(row.get("declared_source_item")):return true
	return DISPLAY_IDS.item(row.get("source_item_class_id")) or display_name(str(row.get("name","")) if label.is_empty() else label)

static func audited_item(id: Variant) -> bool:
	if id is int:return IDS.has(id) or AUDIT_IDS.has(id) or AUDIT_SCROLL_IDS.has(id)
	if id is float and id >= 133134 and id <= 358932 and id == floorf(id):return audited_item(int(id))
	return false

static func record(row: Dictionary) -> bool:
	if QUEST_ONLY.matches_reference(row,str(row.get("name",""))):return true
	if display_record(row):return true
	if item(row.get("source_item_class_id")):return true
	if row.get("source")=="twilight_dungeon_adaptation":return item(row.get("declared_source_item"))
	var key: Variant=row.get("sourceId")
	if not key is String:return false
	if key.begins_with("cash523:"):
		var digits: String=key.trim_prefix("cash523:")
		return digits.is_valid_int() and digits==str(int(digits)) and item(int(digits))
	if not key.begins_with("m523:item:"):return false
	var tokens: PackedStringArray=key.split(":")
	if tokens.size()!=3 and (tokens.size()!=5 or tokens[3]!="bless" or tokens[4] not in ["1","2","3"]):return false
	return tokens[2].is_valid_int() and tokens[2]==str(int(tokens[2])) and item(int(tokens[2]))

static func retired_reference(value: String) -> bool:
	# Some older holdings have no surviving catalog/physical DTO. Only an
	# explicit canonical item number in the held key identifies them; never
	# deny an unqualified display name or a same-name variant.
	var key: String=value.get_slice("@@@",0).trim_suffix(" · 축복").trim_suffix(" · 저주")
	if display_name(key): return true
	return item(_reference_item_id(key))

static func display_reference(value: String) -> bool:
	var key: String = value.get_slice("@@@",0).trim_suffix(" · 축복").trim_suffix(" · 저주")
	return display_name(key) or DISPLAY_IDS.item(_reference_item_id(key))

static func _reference_item_id(key: String) -> int:
	var marker: int=key.rfind(" · 원본#")
	if marker<0:marker=key.rfind(" · 상점#")
	if marker<0:return 0
	var id: String=key.substr(marker+6)
	return int(id) if id.is_valid_int() and id==str(int(id)) else 0

## Filtering recipe alternatives never removes a required slot. The same
## projection is used when compiling recipes and re-proving a live quote.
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

## Return the same array unless a row must actually disappear; preserve order
## and duplicates. Never edit the source document or an inventory collection.
static func catalog(rows: Array) -> Array:
	var result: Array=[]
	var changed:=false
	for i: int in rows.size():
		var row: Variant=rows[i]
		if row is Dictionary and record(row):
			if not changed:result=rows.slice(0,i);changed=true
		elif changed:result.append(row)
	return result if changed else rows
