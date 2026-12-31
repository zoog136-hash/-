extends RefCounted
## Save migration: pre-November TWILIGHT items -> original 523 items.
##
## User decision 2026-11-13: when a save is loaded, each legacy item (an owned
## name without the " · 원본#<ItemClassID>" identity) is replaced by the 523
## original item whose name is exactly the same. Amount, enchant level,
## bless/attribute state and the bag / equipped / quickslot / warehouse
## positions are kept. Items with no exact match stay as they are (their slot
## keeps no icon) and are listed in the save marker.
##
## Name rule: the 523 name is the ItemClass description exactly as the game
## shows it (current523_native_item_projection.label(): strip_edges()). Only
## whitespace is normalised (trimmed, inner runs -> one space). "(각인)" is
## NOT normalised: 523 keeps it as part of distinct items (강철 면갑 #551 and
## 강철 면갑 (각인) #4901 are different ItemClass rows).
## One exact name can belong to several registered 523 rows: the smallest
## ItemClass ID is used (user decision 2026-11-13).
## A legacy item with no 523 item of exactly the same name is deleted from the
## bag, warehouse, equipped slots and quickslots (user decision 2026-11-13);
## each deletion (name, amount, where) is listed in the marker and the loaded
## file stays in the byte-for-byte backup, so it can be restored. 523 items,
## wallets/currencies, the current TWILIGHT growth stacks / card draw tickets
## and other-snapshot (base508) records are never deleted.
##
## Every replacement goes through the ordinary 523 grant path
## (patch523_item_inventory.stage) on an isolated scratch owner, so each new
## stack/equipment carries the same physical receipt a new grant carries.
## The migration is versioned (KEY/SCHEMA in the save), runs once, never on a
## save that already has the marker, and keeps the loaded save file byte for
## byte as <save>.pre-legacy523-items-<sha256> before anything is changed.
const PATCH523_ITEMS = preload("res://scripts/loot/patch523_item_inventory.gd")
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const KEPT_DIAMONDS = preload("res://scripts/loot/kept_diamond_conversion523.gd")
const SOURCE523_IMAGES = preload("res://scripts/ui/source523_image_assets.gd")
const REGIONAL_RETURN = preload("res://scripts/quickslots/regional_return.gd")
const KEY: String = "legacy_item_migration523"
## 1: exact-name replacement (#455). 2: + smallest ID for shared names and
## deletion of unmatched legacy items; a schema-1 save gets one schema-2 pass.
const SCHEMA: int = 2
## Marker field of the one rename-only rescan of a migrated save (#1380).
const RESCAN_KEY: String = "icon_route_rescan"
## Marker field of the one pass that moves stacks an earlier migration put on
## a no-use event row (no_use_event_row) to the corrected target.
const RETARGET_KEY: String = "event_row_retarget"
## This aggregate had a second, still-active shop identity. Its own
## reconciliation checks that binding, receipts and locks after load.
const POWDER_SHOP_KEY: String = "상급 축복의 가루"
const ORIGIN: Dictionary = {"kind":"twilight_legacy_item_migration523","schema":1}
const BACKUP_SUFFIX: String = ".pre-legacy523-items-"
## Owned keys the current game itself keeps without a 523 identity: wallets
## (다이아, 마일리지, coins), the TWILIGHT growth stacks and the card draw
## tickets. They are never renamed or deleted.
const SYSTEM_KEYS: Array[String] = ["다이아", "아데나", "마일리지", "수호석", "축복의 열쇠"]
const CURRENCY = preload("res://scripts/loot/currency_drops.gd")
const CARD_PACKS = preload("res://scripts/card_pack_items.gd")
const LIST_LIMIT: int = 400

## Minimal owner for one isolated grant: patch523_item_inventory.stage reads
## only these members, so each result holds exactly the granted item.
class GrantScratch extends Node:
	var inventory: Dictionary = {}
	var item_instances: Dictionary = {}
	var gold: int = 0
	var host: Node
	func _catalog_item_from_source_id(source_id: String) -> Dictionary:
		return host._catalog_item_from_source_id(source_id)

static func normalize(name_value: String) -> String:
	var parts: PackedStringArray = name_value.strip_edges().split(" ", false)
	var words: PackedStringArray = []
	for part: String in parts:
		var word: String = part.strip_edges()
		if not word.is_empty(): words.append(word)
	return " ".join(words)

## The marker of a game that started on the current item model (no save
## file yet): nothing it holds predates November, so later loads run only the
## same-item pass (done() is true). Without it a new game's first save carried
## an empty marker and its next load ran the full pre-November pass, deleting
## TWILIGHT-only items it had just been given (coordinator 2026-12-08, #1380).
static func fresh_marker() -> Dictionary:
	return {"schema":SCHEMA, "rule":"new_game_current_item_model", "origin":ORIGIN.duplicate(true),
		"migrated_count":0, "unmatched_count":0, "deleted_count":0, "migrated":[], "unmatched":[], "deleted":[], "backup":"", "new_game":true, RESCAN_KEY:true, RETARGET_KEY:{"schema":1, "moved":[]}}

static func done(marker: Variant) -> bool:
	return marker is Dictionary and typeof(marker.get("schema")) in [TYPE_INT, TYPE_FLOAT] and int(marker.schema) >= SCHEMA

static func _id_suffix(name_value: String) -> int:
	var at: int = name_value.rfind(" · 원본#")
	if at < 0: return -1
	var digits: String = name_value.substr(at + 6)
	return int(digits) if digits.is_valid_int() and str(int(digits)) == digits and int(digits) > 0 else -1

## Exact-name index of the 523 items the game has registered:
## normalized display name -> Array of ItemClass IDs (ascending).
static var _index_memo: Array = []
static func name_index(world: Node) -> Dictionary:
	var index: Dictionary = {}
	var by_id: Variant = world.get("catalog_item_by_source_id")
	if not by_id is Dictionary: return index
	# One build per catalog state (the same-item check asks per bag key).
	var memo_key: Array = [(by_id as Dictionary).size()]
	if _index_memo.size() == 3 and is_same(_index_memo[0], by_id) and _index_memo[1] == memo_key: return _index_memo[2]
	for raw_key: Variant in by_id:
		var key: String = str(raw_key)
		if not key.begins_with("m523:item:"): continue
		var digits: String = key.substr(10)
		if not digits.is_valid_int() or str(int(digits)) != digits: continue
		var record: Variant = by_id[raw_key]
		if not record is Dictionary or record.get("source_m_native_item") != true or record.get("source_test_item", false) == true: continue
		var id: int = int(digits)
		var name_value: String = str(record.get("name", ""))
		if _id_suffix(name_value) != id: continue
		var display: String = normalize(name_value.substr(0, name_value.rfind(" · 원본#")))
		if display.is_empty(): continue
		if not index.has(display): index[display] = []
		index[display].append(id)
	for display: Variant in index: index[display].sort()
	_index_memo = [by_id, memo_key, index]
	return index

## True for an owned key that is a pre-November TWILIGHT item: no 523
## identity in its name or catalog record, and no declared 523 image route
## (a picture chosen only by name is not an identity).
static func is_legacy(world: Node, name_value: String) -> bool:
	if name_value.is_empty() or name_value in SYSTEM_KEYS or _id_suffix(name_value) > 0: return false
	if name_value.contains("(기간)"):return false
	if name_value == POWDER_SHOP_KEY or name_value.begins_with(POWDER_SHOP_KEY+" · 원본#"): return false
	if name_value.begins_with("[원본") or name_value.begins_with("TWILIGHT · "): return false
	if name_value in CURRENCY.CURRENCY_NAMES or CURRENCY.NAME_ALIASES.has(name_value) or CARD_PACKS.is_retired(name_value): return false
	var record: Dictionary = world._find_catalog_item_record(name_value)
	# The original shop binding already carries an exact ID. A display-name
	# migration could choose another same-name ItemClass or delete the stock
	# before the dedicated reconciliation can see it.
	var source_id: String = str(record.get("sourceId", ""))
	if record.get("source") == "inven" and record.get("slot") == "material" and source_id.is_valid_int() and int(source_id) in PATCH523_ITEMS.SHARED_SHOP_MATERIAL_IDS: return false
	if str(record.get("slot", "")) == "currency": return false
	# A legacy row that is exactly one 523 item (its sourceId is that ItemClass
	# and the names match) is legacy even though it has an original icon route.
	if native_twin_id(world, name_value) > 0: return true
	if record.get("source_m_native_item", false) or str(record.get("source_snapshot", "")) == "patch523": return false
	# Only the record's own declared original identity counts here. The bag's
	# presentation-only icon fallbacks (2026-11-20 #726 name / inven sourceId,
	# #736 item_icon_identity approx map) give nearly every legacy name a
	# picture once the 523 pack is installed; through handles_item they made
	# this migration skip every legacy item on a real phone (no rename to the
	# 523 key, no deletion) while the pack-less CI run still passed.
	if not record.is_empty() and SOURCE523_IMAGES.declares_item(record): return false
	return true

## The 523 ItemClass a legacy name-catalog row is exactly, or 0: the row is a
## non-equipment inven row whose sourceId is a registered 523 ItemClass with
## the same display name. Phone 2026-12-08: the test 도감 grant put such rows
## in the bag under the bare name ("이계의 파편", inven 182244 = 523 #182244);
## they kept their original icon, so this migration skipped them, and the
## bag held a second key for the same item: collections and crafting did not
## count it ("등록할 아이템이 없습니다: 이계의 파편 x5000") and it never
## stacked with the 523 copy.
static func native_twin_id(world: Node, name_value: String) -> int:
	if name_value.is_empty() or _id_suffix(name_value) > 0 or name_value in SYSTEM_KEYS or name_value == POWDER_SHOP_KEY: return 0
	# The catalog drops the twin rows when it is indexed (user 2026-12-08
	# "쌍둥이 552종은 삭제해") and keeps their name -> ItemClass map here.
	var known: Variant = world.get("legacy_twin_ids")
	if known is Dictionary and (known as Dictionary).has(name_value): return int((known as Dictionary)[name_value])
	if not world.has_method("_find_catalog_item_record") or not world.has_method("_catalog_item_from_source_id"): return 0
	var record: Dictionary = world._find_catalog_item_record(name_value)
	if record.is_empty() and REMOVED_ENCHANT_STAND_INS.has(name_value): return _removed_stand_in(world, name_value)
	var same_item: int = _same_item_id(world, name_value, record)
	if same_item > 0: return same_item
	if known is Dictionary and not (known as Dictionary).is_empty(): return 0
	if record.get("source") != "inven" or record.get("source_m_native_item", false) or D.equipment(record): return 0
	if str(record.get("slot", "")) == "currency": return 0
	var source_id: String = str(record.get("sourceId", ""))
	if not source_id.is_valid_int() or str(int(source_id)) != source_id or int(source_id) <= 0: return 0
	var id: int = int(source_id)
	if id in PATCH523_ITEMS.SHARED_SHOP_MATERIAL_IDS: return 0
	var native: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % id)
	if native.get("source_m_native_item") != true or native.get("source_test_item", false) == true or D.equipment(native): return 0
	var native_name: String = str(native.get("name", ""))
	if _id_suffix(native_name) != id: return 0
	if normalize(native_name.substr(0, native_name.rfind(" · 원본#"))) != normalize(name_value): return 0
	return id

## The user's real save (523.1319, 2026-12-08) held more bare keys of 523
## items than the catalog twins: shop grants that name their exact
## ItemClass (twilight-shop523-book: 마법서 (라이트)(각인) carries
## source_item_class_id 177192) and older TWILIGHT stand-ins that share a 523
## item's name (드래곤의 다이아몬드 858 beside 원본#549 71, 갑옷/무기 마법
## 주문서 (각인)). Each is that 523 item: an exact declared ItemClass whose
## 523 name matches, else (stand-ins without a source) the smallest ItemClass
## of the exact name (user decision 2026-11-13). Equipment, wallets, cash
## package items, held quest rewards and other snapshots are not included.
## The Normal enchant scroll stand-ins 58f012ca (2026-12-10) removed from the
## catalog, with the original ItemClass the enhancement rule aliases
## (world._source_enhancement_rule) already map them to. Their record is gone,
## so the stand-in reading above no longer saw them and an older save kept
## "갑옷 마법 주문서 (각인)" 6 beside 원본#6411 3 (user save 523.1319, the
## 2026-12-08 rule: no item under two bag keys). The blessed names keep their
## bless-state alias and are not listed.
const REMOVED_ENCHANT_STAND_INS: Dictionary = {"무기 마법 주문서 (각인)":6401, "갑옷 마법 주문서 (각인)":6411,
	"장신구 마법 주문서 (각인)":226992, "장인의 무기 마법 주문서 (각인)":1184, "장인의 갑옷 마법 주문서 (각인)":271248,
	"오림의 장신구 마법 주문서 (각인)":227002}

static func _removed_stand_in(world: Node, name_value: String) -> int:
	var id: int = int(REMOVED_ENCHANT_STAND_INS.get(name_value, 0))
	if id <= 0 or not world.has_method("_catalog_item_from_source_id"): return 0
	var native: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % id)
	if native.get("source_m_native_item") != true or native.get("source_test_item", false) == true or D.equipment(native): return 0
	var native_name: String = str(native.get("name", ""))
	if _id_suffix(native_name) != id or normalize(native_name.substr(0, native_name.rfind(" · 원본#"))) != normalize(name_value): return 0
	return id

static func _same_item_id(world: Node, name_value: String, record: Dictionary) -> int:
	if record.is_empty() or record.get("source_m_native_item", false) or D.equipment(record): return 0
	if str(record.get("slot", "")) not in ["consumable", "material"]: return 0
	var shop_item: int = shop_consumable_id(world, name_value, record)
	if shop_item > 0: return shop_item
	var supply_item: int = supply_twin_id(world, name_value, record)
	if supply_item > 0: return supply_item
	var source: String = str(record.get("source", ""))
	if source == "twilight-shop523-book":
		var id: int = int(record.get("source_item_class_id", 0))
		var native: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % id) if id > 0 else {}
		if native.get("source_m_native_item") == true and _id_suffix(str(native.get("name", ""))) == id and normalize(str(native.name).substr(0, str(native.name).rfind(" · 원본#"))) == normalize(name_value): return id
		return 0
	if not source.is_empty() or str(record.get("source_snapshot", "")) != "" or not str(record.get("sourceId", "")).is_empty(): return 0
	return _stand_in_target(world, name_value)

## The 523 item a TWILIGHT stand-in becomes: the smallest registered
## ItemClass of exactly its name (user decision 2026-11-13), skipping an
## event row the game cannot use (no_use_event_row). 523.1433: the bare
## 순간이동 주문서 (27 in the user's quickslot) became #187978 "[이벤트][아덴
## 변신 축제] 순간 이동 주문서", a Potion-category event row without any
## ItemBonus ("해당 아이템을 사용할 수 없습니다"). Only when every same-name
## item is such an event row, the engraved original "<name> (각인)" is used
## (the 523 순간이동 주문서 (각인) #313 the starter kit and the shop give).
## A name with no same-name 523 item at all keeps the earlier rule (no
## target; the unmatched-item handling decides).
static func _stand_in_target(world: Node, name_value: String) -> int:
	var index: Dictionary = name_index(world)
	var same_name: Array = index.get(normalize(name_value), [])
	var skipped: bool = false
	for candidate: Variant in same_name:
		var native: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % int(candidate))
		if D.equipment(native) or native.get("source_test_item", false) == true: continue
		if no_use_event_row(native): skipped = true; continue
		return int(candidate)
	if not skipped: return 0
	for candidate: Variant in index.get(normalize(name_value + " (각인)"), []):
		var native: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % int(candidate))
		if not D.equipment(native) and native.get("source_test_item", false) != true and not no_use_event_row(native): return int(candidate)
	return 0

## An original event row ("[이벤트]" in its ItemClass Name) without any
## ItemBonus row: nothing in the game can use it.
static func no_use_event_row(native: Dictionary) -> bool:
	if native.is_empty(): return false
	var definition: Dictionary = D.item_definition(native)
	var raw: Variant = definition.get("original_item", {})
	if not raw is Dictionary or not str((raw as Dictionary).get("Name", "")).contains("[이벤트]"): return false
	var bonuses: Variant = definition.get("item_bonus", [])
	return not bonuses is Array or (bonuses as Array).is_empty()

## Shop consumables with a TWILIGHT name record (user decision 2026-12-08,
## "안 겹쳐지는 아이템이 없게": no item under two keys). These were sold,
## boxed or ticketed under a bare name beside the 523 item of the same
## ItemClass: the 회복제 (233/236/237), the NPC consumables (귀환/순간이동/
## 잊혀진 귀환 주문서, 마나 회복 물약, the three foods), the cash-package
## 빛나는 장비 보호 주문서 and the owned draw tickets. Every one of them has a
## working use owner on its 523 key (native HP/teleport/buff/draw-ticket use,
## the regional return owner for 239/126424, the seal owner for 166044), so
## both new grants (exact523_grant_key) and existing stacks (this migration)
## go to "<name> · 원본#<id>".
const SHOP_CONSUMABLE_IDS: Array[int] = [233, 236, 237, 239, 313, 385, 855, 856, 857, 126424, 166044,
	166744, 254088, 342064, 342074, 352054, 352064]
const SHOP_OWNER_SOURCES: Array[String] = ["twilight-shop523-restoration", "twilight-shop523-consumable", "twilight-shop523-ticket", "twilight-cash-package-item"]

## The ItemClass of a bare shop-consumable key (SHOP_CONSUMABLE_IDS), or 0.
## The TWILIGHT record must declare exactly that ItemClass (its shop owner's
## source523_shop_item_id / source_item_class_id, or the regional return
## row's sourceId), in the Normal state, and the registered 523 record of
## that ItemClass must carry exactly the same display name.
static func shop_consumable_id(world: Node, name_value: String, record: Dictionary = {}) -> int:
	if name_value.is_empty() or _id_suffix(name_value) > 0 or name_value.begins_with("[원본") or name_value.contains("(기간)"): return 0
	if not world.has_method("_catalog_item_from_source_id"): return 0
	if record.is_empty() and world.has_method("_find_catalog_item_record"): record = world._find_catalog_item_record(name_value)
	if record.is_empty() or record.get("source_m_native_item", false) or D.equipment(record): return 0
	if str(record.get("name", "")) != name_value or str(record.get("slot", "")) not in ["consumable", "material"]: return 0
	var source: String = str(record.get("source", ""))
	var id: int = 0
	if source in SHOP_OWNER_SOURCES:
		id = int(record.get("source_item_class_id", record.get("source523_shop_item_id", 0)))
		if record.has("source523_shop_item_id") and int(record.source523_shop_item_id) != id: return 0
	elif source.is_empty() and str(record.get("source_snapshot", "")).is_empty():
		var declared: String = str(record.get("sourceId", ""))
		if not declared.is_valid_int() or str(int(declared)) != declared: return 0
		id = int(declared)
		if record.has("source523_shop_item_id") and int(record.source523_shop_item_id) != id: return 0
	if id <= 0 or not id in SHOP_CONSUMABLE_IDS: return 0
	if int(record.get("source_bless_raw", 1)) != 1 or str(record.get("bless_state", "")).to_lower() in ["blessed", "cursed", "축복", "저주"]: return 0
	var native: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % id)
	if native.get("source_m_native_item") != true or native.get("source_test_item", false) == true or D.equipment(native): return 0
	var native_name: String = str(native.get("name", ""))
	if _id_suffix(native_name) != id or normalize(native_name.substr(0, native_name.rfind(" · 원본#"))) != normalize(name_value): return 0
	return id

## Bare-name 523 rows of the awakening supplier's items (user decision
## 2026-12-08, "안 겹쳐지는 아이템이 없게"). The general craft listed the
## original recipe patch523:258482 with the result "[마법인형 카드] 네메시스",
## the catalog's name row of ItemClass #370562 (source lineagem_patch523, not
## an m523 native row). That ItemClass is owned and used only under the
## supplier's key "[마법인형 카드] 네메시스 · 원본#370562"
## (native_awakening_supply.record/key/stage_grant: the 네메시스 card craft,
## the 카드권 use owner and its proof). A craft under the bare name was a
## second key the use owner refused ("원본 소지·지급 증명이 필요합니다").
## New craft results go to the supplier's key (exact523_grant_key.craft_output)
## and existing bare stacks move on load (this migration, rule
## "awakening_supply_523").
##
## The ItemClass of such a bare key, or 0: the catalog row of exactly that
## ItemClass (lineagem_patch523 / patch523, sourceId m523:item:<id>, Normal,
## non-equipment consumable/material), one of native_awakening_supply.IDS
## with a current supplier definition whose display name is exactly this name
## (whitespace only). Coins (#3252, a wallet) are never included.
static func supply_twin_id(world: Node, name_value: String, record: Dictionary = {}, hint: int = 0) -> int:
	if name_value.is_empty() or _id_suffix(name_value) > 0 or name_value.begins_with("[원본") or name_value.contains("(기간)"): return 0
	if record.is_empty() and world != null and world.has_method("_find_catalog_item_record"): record = world._find_catalog_item_record(name_value)
	if record.is_empty() or record.get("source_m_native_item", false) or D.equipment(record): return 0
	if str(record.get("name", "")) != name_value or str(record.get("slot", "")) not in ["consumable", "material"]: return 0
	if record.get("source") != "lineagem_patch523" or record.get("source_snapshot") != "patch523": return 0
	var raw_id: Variant = record.get("source_item_class_id", 0)
	if typeof(raw_id) not in [TYPE_INT, TYPE_FLOAT] or float(raw_id) != floorf(float(raw_id)): return 0
	var id: int = int(raw_id)
	if id <= 0 or (hint > 0 and id != hint) or str(record.get("sourceId", "")) != "m523:item:%d" % id: return 0
	if not id in PATCH523_ITEMS.SUPPLY.IDS or not PATCH523_ITEMS.coin_wallet(id).is_empty(): return 0
	if int(record.get("source_bless_raw", 1)) != 1 or str(record.get("bless_state", "")).to_lower() in ["blessed", "cursed", "축복", "저주"]: return 0
	var supplied: Dictionary = PATCH523_ITEMS.SUPPLY.record(id)
	var key: String = PATCH523_ITEMS.SUPPLY.key(supplied)
	if supplied.is_empty() or _id_suffix(key) != id or key == name_value: return 0
	if normalize(key.substr(0, key.rfind(" · 원본#"))) != normalize(name_value): return 0
	return id

## The 523 key and record a twin `id` of `name_value` moves to: the
## supplier's typed record for an awakening-supply twin, else the registered
## m523 row. {} when none is registered.
static func twin_target(world: Node, name_value: String, id: int) -> Dictionary:
	if supply_twin_id(world, name_value, {}, id) == id: return PATCH523_ITEMS.SUPPLY.record(id)
	return world._catalog_item_from_source_id("m523:item:%d" % id)

## One isolated supplier grant of an awakening-supply twin (the same typed
## receipt the 네메시스 card craft writes): the _grant result shape.
static func _supply_grant(id: int, amount: int) -> Dictionary:
	var supplied: Dictionary = PATCH523_ITEMS.SUPPLY.record(id)
	var staged: Dictionary = PATCH523_ITEMS.SUPPLY.stage_grant(supplied, amount, {}, ORIGIN)
	if supplied.is_empty() or not staged.get("ok", false): return {"ok":false, "error":"원본 각성 공급 영수증 생성 실패"}
	return {"ok":true, "inventory":{PATCH523_ITEMS.SUPPLY.key(supplied):amount}, "item_instances":staged.item_instances, "gold":0}

## Catalog rows -> {legacy name: 523 ItemClass} for every legacy inven row
## that is exactly one registered 523 item (native_twin_id's rule, on rows).
static func twin_rows(rows: Array) -> Dictionary:
	var natives: Dictionary = {}
	var twins: Dictionary = {}
	for row: Variant in rows:
		if not row is Dictionary or row.get("source") != "inven" or row.get("source_m_native_item", false) or D.equipment(row): continue
		var name_value: String = str(row.get("name", ""))
		var source_id: String = str(row.get("sourceId", ""))
		if name_value.is_empty() or _id_suffix(name_value) > 0 or name_value in SYSTEM_KEYS or name_value == POWDER_SHOP_KEY: continue
		if str(row.get("slot", "")) == "currency" or not source_id.is_valid_int() or str(int(source_id)) != source_id or int(source_id) <= 0: continue
		var id: int = int(source_id)
		if id in PATCH523_ITEMS.SHARED_SHOP_MATERIAL_IDS: continue
		# The current 523 catalog has no legacy name rows. Build the lookup
		# only when an eligible Inven ID needs it, still scanning the entire
		# array so earlier rows and the last duplicate retain their priority.
		if natives.is_empty():
			for native_row: Variant in rows:
				if native_row is Dictionary and native_row.get("source_m_native_item") == true and str(native_row.get("sourceId", "")).begins_with("m523:item:"):
					natives[str(native_row.sourceId)] = native_row
			if natives.is_empty(): return twins
		var native: Variant = natives.get("m523:item:%d" % id)
		if not native is Dictionary or native.get("source_test_item", false) == true or D.equipment(native): continue
		var native_name: String = str(native.get("name", ""))
		if _id_suffix(native_name) != id or normalize(native_name.substr(0, native_name.rfind(" · 원본#"))) != normalize(name_value): continue
		twins[name_value] = id
	return twins

## A legacy key with no same-name 523 item is deleted unless it belongs to
## another snapshot (e.g. base508 records), which stays and is listed.
static func deletable(world: Node, name_value: String) -> bool:
	if not is_legacy(world, name_value): return false
	var record: Dictionary = world._find_catalog_item_record(name_value)
	return not record.get("source_m_native_item", false) and str(record.get("source_snapshot", "")).is_empty()

## {"id":int, "rule":String} for an exact match, else {"reason", "candidates"}.
static func resolve(world: Node, index: Dictionary, name_value: String) -> Dictionary:
	var twin: int = native_twin_id(world, name_value)
	if twin > 0:
		if supply_twin_id(world, name_value, {}, twin) == twin: return {"id":twin, "rule":"awakening_supply_523"}
		return {"id":twin, "rule":"shop_consumable_523" if shop_consumable_id(world, name_value) == twin else "exact_name_source_id"}
	var candidates: Array = index.get(normalize(name_value), [])
	# Never onto an event row the game cannot use (f62f6a80). That guard ran
	# only through a name's TWILIGHT record; a416329a (2026-12-10) removed the
	# 순간이동 주문서 record, so the bare name fell to #187978 again. The same
	# stand-in rule picks the usable original (#313 순간이동 주문서 (각인)).
	if not candidates.is_empty() and no_use_event_row(world._catalog_item_from_source_id("m523:item:%d" % int(candidates[0]))):
		var usable: int = _stand_in_target(world, name_value)
		if usable > 0: return {"id":usable, "rule":"exact_name_usable_row"}
	if candidates.size() == 1: return {"id":int(candidates[0]), "rule":"exact_name"}
	if candidates.is_empty(): return {"reason":"no_exact_523_name", "candidates":[]}
	# Candidates are sorted ascending (name_index).
	return {"id":int(candidates[0]), "rule":"exact_name_smallest_id", "candidates":candidates.slice(0, 12)}

static func _bless_raw(physical: Dictionary) -> int:
	var state: String = str(physical.get("bless_state", "")).to_lower()
	if state in ["cursed", "저주"] or bool(physical.get("cursed", false)): return 3
	if state in ["blessed", "축복"] or bool(physical.get("blessed", false)): return 2
	return 1

## One isolated original grant: {"ok", "inventory", "item_instances", "gold"} or {"ok":false,"error"}.
static func _grant(world: Node, id: int, amount: int, bless: int, enchant: int) -> Dictionary:
	var scratch := GrantScratch.new()
	scratch.host = world
	var staged: Dictionary = PATCH523_ITEMS.stage(scratch, [{"item_class_id":id, "amount":amount, "bless_raw":bless, "enchant":enchant}], ORIGIN)
	scratch.free()
	if not staged.get("ok", false): return {"ok":false, "error":str(staged.get("error", "원본 지급 실패"))}
	var result: Dictionary = staged.overrides.duplicate(true)
	result["ok"] = true
	return result

static func _do_grant(grant: Callable, world: Node, id: int, amount: int, bless: int, enchant: int) -> Dictionary:
	return grant.call(world, id, amount, bless, enchant) if grant.is_valid() else _grant(world, id, amount, bless, enchant)

static func _ids_named(instances: Dictionary, name_value: String) -> Array[String]:
	var ids: Array[String] = []
	for raw: Variant in instances:
		var entry: Variant = instances[raw]
		if entry is Dictionary and str(entry.get("name", "")) == name_value: ids.append(str(raw))
	return ids

## Replaces `old_key` with `new_key` at the same position (acquisition order).
static func _rekey(counts: Dictionary, old_key: String, extra: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for raw: Variant in counts:
		var key: String = str(raw)
		if key == old_key:
			for added: Variant in extra: result[str(added)] = int(result.get(str(added), 0)) + int(extra[added])
		else:
			result[key] = int(result.get(key, 0)) + int(counts[raw])
	return result

## Migrates one owner (bag or warehouse) in place. `equipped` is the slot map
## for the bag owner and {} for the warehouse.
static func _migrate_owner(world: Node, grant: Callable, index: Dictionary, counts: Dictionary, instances: Dictionary, equipped: Dictionary, where: String, enhancement_levels: Dictionary, report: Dictionary, renamed: Dictionary, deleted: Dictionary, twins_only: bool = false, rescan: bool = false) -> Dictionary:
	var gold_gain: int = 0
	# An equipped physical item may be worn with no bag count left.
	var names: Array = counts.keys()
	var worn_only: Dictionary = {}
	for slot: Variant in equipped:
		var worn: Variant = equipped[slot]
		if not worn is Dictionary or worn.is_empty(): continue
		var physical: Variant = instances.get(str(worn.get("instance_id", "")))
		if physical is Dictionary and not counts.has(str(physical.get("name", ""))) and not str(physical.get("name", "")) in names:
			names.append(str(physical.name)); worn_only[str(physical.name)] = true
	for raw_name: Variant in names:
		var old_name: String = str(raw_name)
		if not (counts.has(old_name) or worn_only.has(old_name)) or not is_legacy(world, old_name): continue
		if twins_only and not rescan and native_twin_id(world, old_name) <= 0: continue
		var amount_value: Variant = counts.get(old_name, 0)
		if typeof(amount_value) not in [TYPE_INT, TYPE_FLOAT] or float(amount_value) != floorf(float(amount_value)) or (int(amount_value) <= 0 and not worn_only.has(old_name)): continue
		var amount: int = maxi(0, int(amount_value))
		var match: Dictionary = resolve(world, index, old_name)
		if not match.has("id"):
			# A migrated save is never thinned out again (the rescan renames only).
			if not twins_only and match.reason == "no_exact_523_name" and deletable(world, old_name):
				var removed_ids: Array[String] = _ids_named(instances, old_name)
				var levels: Array = []
				for uid: String in removed_ids:
					levels.append(int(instances[uid].get("level", 0)))
					instances.erase(uid)
				for slot: Variant in equipped:
					var worn: Variant = equipped[slot]
					if worn is Dictionary and not worn.is_empty() and (str(worn.get("instance_id", "")) in removed_ids or str(worn.get("name", "")) == old_name):
						equipped[slot] = {}
				counts.erase(old_name)
				enhancement_levels.erase(old_name)
				deleted[old_name] = true
				_note(report.deleted, {"name":old_name, "amount":amount, "where":where, "physical_levels":levels})
				continue
			_note(report.unmatched, {"name":old_name, "amount":amount, "where":where, "reason":match.reason, "candidates":match.candidates})
			continue
		var id: int = int(match.id)
		var supplier: bool = match.rule == "awakening_supply_523"
		var target: Dictionary = twin_target(world, old_name, id) if supplier else world._catalog_item_from_source_id("m523:item:%d" % id)
		var new_name: String = PATCH523_ITEMS.SUPPLY.key(target) if supplier else str(target.get("name", ""))
		var bare_entries: int = _ids_named(instances, old_name).size()
		if new_name.is_empty():
			_note(report.unmatched, {"name":old_name, "amount":amount, "where":where, "reason":"523_record_not_registered", "candidates":[id]})
			continue
		var staged_counts: Dictionary = {}
		var staged_instances: Dictionary = {}
		var replaced: Dictionary = {}
		var problem: String = ""
		if D.equipment(target):
			var ids: Array[String] = _ids_named(instances, old_name)
			var level_fallback: int = int(enhancement_levels.get(old_name, 0)) if ids.is_empty() else 0
			var pieces: Array = []
			for uid: String in ids: pieces.append({"uid":uid, "physical":instances[uid]})
			for extra_index: int in range(maxi(0, amount - ids.size())): pieces.append({"uid":"", "physical":{"level":level_fallback}})
			for piece: Dictionary in pieces:
				var physical: Dictionary = piece.physical
				var granted: Dictionary = _do_grant(grant, world, id, 1, _bless_raw(physical), maxi(0, int(physical.get("level", 0))))
				if not granted.ok: problem = granted.error; break
				var fresh_ids: Array = granted.item_instances.keys()
				if fresh_ids.size() != 1: problem = "원본 장비 개체 생성 불일치"; break
				var entry: Dictionary = granted.item_instances[fresh_ids[0]]
				entry["element"] = str(physical.get("element", ""))
				entry["element_level"] = int(physical.get("element_level", 0))
				var uid: String = str(piece.uid)
				if uid.is_empty():
					uid = str(fresh_ids[0])
					if instances.has(uid) or staged_instances.has(uid): problem = "원본 장비 개체 ID 충돌"; break
				replaced[uid] = entry
			if problem.is_empty() and amount > 0: staged_counts[new_name] = amount
		elif amount <= 0:
			continue
		else:
			# An awakening-supply twin is granted by its own supplier (the
			# typed receipt the 네메시스 craft and the 카드권 use owner read).
			var granted: Dictionary = _supply_grant(id, amount) if supplier else _do_grant(grant, world, id, amount, 1, 0)
			if granted.ok and supplier and not granted.inventory.has(new_name): granted = {"ok":false, "error":"원본 각성 공급 키 불일치"}
			if granted.ok:
				staged_counts = granted.inventory
				for uid: Variant in granted.item_instances:
					if instances.has(uid): problem = "원본 묶음 개체 ID 충돌"; break
					staged_instances[uid] = granted.item_instances[uid]
				gold_gain += int(granted.get("gold", 0))
			elif REGIONAL_RETURN.supported(new_name, target):
				# Same plain name-keyed stack the starter kit uses for this item.
				staged_counts = {new_name: amount}
			else:
				problem = str(granted.error)
		if not problem.is_empty():
			_note(report.unmatched, {"name":old_name, "amount":amount, "where":where, "reason":"523_grant_refused: " + problem, "candidates":[id]})
			continue
		# Commit this item into the owner (still the caller's working copies).
		if counts.has(old_name):
			var rekeyed: Dictionary = _rekey(counts, old_name, staged_counts)
			counts.clear(); counts.merge(rekeyed)
		for uid: String in _ids_named(instances, old_name):
			if not replaced.has(uid): instances.erase(uid)
		for uid: Variant in replaced:
			instances[uid] = replaced[uid]
		for uid: Variant in staged_instances: instances[uid] = staged_instances[uid]
		for slot: Variant in equipped:
			var worn: Variant = equipped[slot]
			if not worn is Dictionary or worn.is_empty() or not replaced.has(str(worn.get("instance_id", ""))): continue
			var record: Dictionary = (replaced[str(worn.instance_id)].record as Dictionary).duplicate(true)
			record["instance_id"] = str(worn.instance_id)
			equipped[slot] = record
		enhancement_levels.erase(old_name)
		renamed[old_name] = new_name
		var row: Dictionary = {"from":old_name, "to":new_name, "item_class_id":id, "amount":amount, "where":where, "rule":match.rule}
		if match.has("candidates"): row["candidates"] = match.candidates
		if supplier: row["physical_entries"] = bare_entries
		_note(report.migrated, row)
	return {"gold":gold_gain}

static func _note(rows: Array, row: Dictionary) -> void:
	if rows.size() < LIST_LIMIT: rows.append(row)

## Exact-string reference rename inside a quickslot / preference tree.
static func _rename_refs(value: Variant, renamed: Dictionary) -> Variant:
	if value is String:
		var text: String = value
		if renamed.has(text): return renamed[text]
		var at: int = text.find("@@@")
		if at > 0 and renamed.has(text.substr(0, at)): return str(renamed[text.substr(0, at)]) + text.substr(at)
		return value
	if value is Array:
		var out: Array = []
		for item: Variant in value: out.append(_rename_refs(item, renamed))
		return out
	if value is Dictionary:
		var out: Dictionary = {}
		for key: Variant in value: out[_rename_refs(key, renamed) if key is String else key] = _rename_refs(value[key], renamed)
		return out
	return value

## Keeps the loaded save file once, byte for byte, before migration.
static func backup(path: String, bytes: PackedByteArray) -> Dictionary:
	if path.is_empty() or bytes.is_empty(): return {"ok":false, "error":"이전 저장 백업 원본 없음"}
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256); ctx.update(bytes)
	var sha: String = ctx.finish().hex_encode()
	var target: String = path + BACKUP_SUFFIX + sha
	if not FileAccess.file_exists(target):
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null: return {"ok":false, "error":"이전 아이템 백업 생성 실패"}
		file.store_buffer(bytes); file.close()
	if FileAccess.get_sha256(target) != sha: return {"ok":false, "error":"이전 아이템 백업 검증 실패"}
	return {"ok":true, "path":target, "sha256":sha}

## Runs the migration on the loaded `world` state. Returns the new marker in
## "marker" (empty when nothing may be decided yet: no 523 items registered).
## `grant` is the original grant (_grant); tests may pass a synthetic one with
## the same (world, item_class_id, amount, bless_raw, enchant) -> result shape.
static func run(world: Node, marker: Variant, loaded_path: String, loaded_bytes: PackedByteArray, grant: Callable = Callable()) -> Dictionary:
	var result: Dictionary = _run_legacy(world, marker, loaded_path, loaded_bytes, grant)
	# Then the one-time conversion of expedition diamonds already owned
	# (kept_diamond_conversion523.gd); its marker rides in this one.
	if not result.get("ok", false) or not result.get("marker") is Dictionary or (result.marker as Dictionary).is_empty(): return result
	var kept: Dictionary = KEPT_DIAMONDS.run(world, result.marker, loaded_path, loaded_bytes)
	if not kept.get("ok", false):
		result["kept_diamond_error"] = str(kept.get("error", ""))
		return result
	result["marker"] = kept.marker
	if kept.get("changed", false): result["kept_diamonds"] = kept.converted
	return result

static func _run_legacy(world: Node, marker: Variant, loaded_path: String, loaded_bytes: PackedByteArray, grant: Callable = Callable()) -> Dictionary:
	# A migrated save still gets the exact-twin pass on every load (it only
	# converts bare keys that are exactly one 523 item; nothing is deleted).
	var twins_only: bool = done(marker)
	# One rename-only rescan for a save migrated while name-only bag icons
	# hid its legacy items (#1380): same full name match, nothing deleted.
	var rescan: bool = twins_only and not (marker as Dictionary).has(RESCAN_KEY)
	var retarget: bool = twins_only and not (marker as Dictionary).has(RETARGET_KEY)
	if twins_only and not rescan and not retarget and not _holds_twin(world) and not _needs_tidy(world): return {"ok":true, "skipped":"already_migrated", "marker":marker}
	var index: Dictionary = name_index(world)
	if index.is_empty(): return {"ok":true, "skipped":"no_523_catalog", "marker":marker if twins_only else {}}
	var report: Dictionary = {"migrated":[], "unmatched":[], "deleted":[]}
	var renamed: Dictionary = {}
	var deleted: Dictionary = {}
	var inventory: Dictionary = world.inventory.duplicate(true)
	var instances: Dictionary = world.item_instances.duplicate(true)
	var equipped: Dictionary = world.equipped_items.duplicate(true)
	var levels: Dictionary = world.enhancement_levels.duplicate(true)
	var stored: Dictionary = world.warehouse.snapshot()
	var bag: Dictionary = _migrate_owner(world, grant, index, inventory, instances, equipped, "bag", levels, report, renamed, deleted, twins_only, rescan)
	var stacks: Dictionary = stored.get("stacks", {})
	var stored_instances: Dictionary = stored.get("instances", {})
	var depot: Dictionary = _migrate_owner(world, grant, index, stacks, stored_instances, {}, "warehouse", levels, report, renamed, deleted, twins_only, rescan)
	var retargeted: Array = []
	if retarget:
		var moves: Array = _event_row_moves(world, marker)
		_retarget_owner(world, grant, moves, inventory, instances, "bag", renamed, retargeted, report)
		_retarget_owner(world, grant, moves, stacks, stored_instances, "warehouse", renamed, retargeted, report)
	var emptied: Dictionary = _tidy_keys(world, inventory, instances, renamed, report)
	_join_guardian_stones(world, inventory, inventory, instances, "bag", renamed, report)
	_join_guardian_stones(world, inventory, stacks, stored_instances, "warehouse", renamed, report)
	var result_marker: Dictionary
	if twins_only:
		result_marker = (marker as Dictionary).duplicate(true)
		var passes: Array = result_marker.get("source_id_twins", []) if result_marker.get("source_id_twins") is Array else []
		if not report.migrated.is_empty() and passes.size() < LIST_LIMIT: passes.append({"migrated":report.migrated, "unmatched":report.unmatched})
		result_marker["source_id_twins"] = passes
		if rescan: result_marker[RESCAN_KEY] = {"migrated_count":report.migrated.size(), "unmatched_count":report.unmatched.size(), "deleted_count":0}
		if retarget: result_marker[RETARGET_KEY] = {"schema":1, "moved":retargeted}
	else: result_marker = {"schema":SCHEMA, "rule":"exact_523_name_whitespace_only;shared_name_smallest_id;unmatched_deleted", "origin":ORIGIN.duplicate(true),
		"migrated_count":report.migrated.size(), "unmatched_count":report.unmatched.size(), "deleted_count":report.deleted.size(),
		"migrated":report.migrated, "unmatched":report.unmatched, "deleted":report.deleted, "backup":"", RESCAN_KEY:true, RETARGET_KEY:{"schema":1, "moved":[]}}
	if not twins_only and marker is Dictionary and not marker.is_empty():
		# A schema-1 save: keep its record; this pass only touches what it left.
		result_marker["upgraded_from"] = {"schema":marker.get("schema"), "migrated_count":marker.get("migrated_count"), "unmatched_count":marker.get("unmatched_count"), "backup":marker.get("backup", ""), "migrated":marker.get("migrated", [])}
	if renamed.is_empty() and deleted.is_empty() and emptied.is_empty(): return {"ok":true, "changed":false, "marker":result_marker}
	var saved: Dictionary = backup(loaded_path, loaded_bytes)
	if not saved.ok: return {"ok":false, "error":saved.error, "marker":marker if twins_only else {}}
	if twins_only:
		# A twins-only pass can change keys without migrating any name
		# (an icon-route rename or an emptied key only): the pass list then
		# has no entry yet, and indexing [-1] was a script error that left
		# the load half-applied (skill523_engine & co. with the 523 pack).
		var twin_passes: Array = result_marker["source_id_twins"]
		if twin_passes.is_empty(): twin_passes.append({"migrated":report.migrated, "unmatched":report.unmatched})
		twin_passes[-1]["backup"] = str(saved.path).get_file()
	else: result_marker["backup"] = str(saved.path).get_file()
	world.inventory = inventory
	world.item_instances = instances
	world.equipped_items = equipped
	world.enhancement_levels = levels
	world.warehouse.stacks = stacks
	world.warehouse.instances = stored_instances
	world.gold = int(world.gold) + int(bag.gold) + int(depot.gold)
	var slots: Array = world.quickslots.duplicate(true)
	for slot_index: int in range(slots.size()):
		var entry: Variant = slots[slot_index]
		if entry is Dictionary and str(entry.get("kind", "")) == "item" and renamed.has(str(entry.get("id", ""))):
			entry["id"] = renamed[str(entry.id)]
		elif entry is Dictionary and str(entry.get("kind", "")) == "item" and deleted.has(str(entry.get("id", ""))):
			slots[slot_index] = {}
	world.quickslots = slots
	var preferences: Dictionary = world.ui_preferences
	for key: String in ["item_locks", "quickslot_pages", "hud_potion_item"]:
		if preferences.has(key): preferences[key] = _rename_refs(preferences[key], renamed)
	if preferences.get("item_locks") is Dictionary:
		for lock: Variant in preferences.item_locks.keys():
			var lock_name: String = str(lock)
			if lock_name.contains("@@@"): lock_name = lock_name.substr(0, lock_name.find("@@@"))
			if deleted.has(lock_name): preferences.item_locks.erase(lock)
	if renamed.has(str(world.equipped_ammo)) or deleted.has(str(world.equipped_ammo)): world.equipped_ammo = ""
	if world.get("inventory_automation") != null and world.inventory_automation.get("state") is Dictionary:
		world.inventory_automation.state = _rename_refs(world.inventory_automation.state, renamed)
		world.inventory_automation.state = _drop_refs(world.inventory_automation.state, deleted)
	return {"ok":true, "changed":true, "marker":result_marker, "renamed":renamed, "deleted":deleted}

## Stacks an earlier pass of this migration moved onto a no-use event row,
## recorded in its own marker (base, upgraded_from and source_id_twins
## passes): {from, old_key, old_id, new_id, amount, where} for each whose
## corrected stand-in target (_stand_in_target) is another, usable item.
static func _event_row_moves(world: Node, marker: Variant) -> Array:
	var rows: Array = []
	if not marker is Dictionary: return rows
	var lists: Array = [marker.get("migrated", [])]
	if marker.get("upgraded_from") is Dictionary: lists.append(marker.upgraded_from.get("migrated", []))
	if marker.get("source_id_twins") is Array:
		for twin_pass: Variant in marker.source_id_twins:
			if twin_pass is Dictionary: lists.append(twin_pass.get("migrated", []))
	var moves: Array = []
	for list: Variant in lists:
		if not list is Array: continue
		for row: Variant in list:
			if not row is Dictionary: continue
			var old_id: int = int(row.get("item_class_id", 0))
			var from: String = str(row.get("from", ""))
			if old_id <= 0 or from.is_empty() or not no_use_event_row(world._catalog_item_from_source_id("m523:item:%d" % old_id)): continue
			var new_id: int = _stand_in_target(world, from)
			if new_id <= 0 or new_id == old_id: continue
			moves.append({"from":from, "old_key":str(row.get("to", "")), "old_id":old_id, "new_id":new_id, "amount":maxi(0, int(row.get("amount", 0))), "where":str(row.get("where", "bag"))})
	return moves

## Moves those stacks in one owner (bag or warehouse) through the ordinary
## 523 grant. Only a key holding no more than the recorded migrated amount is
## moved (nothing else of that event row is touched); otherwise it is listed
## as unmatched. The emptied key is renamed for quickslots, locks and
## automation like any migrated key.
static func _retarget_owner(world: Node, grant: Callable, moves: Array, counts: Dictionary, instances: Dictionary, where: String, renamed: Dictionary, moved: Array, report: Dictionary) -> void:
	var recorded: Dictionary = {}
	for move: Dictionary in moves:
		if move.where != where or str(move.old_key).is_empty(): continue
		if not recorded.has(move.old_key): recorded[move.old_key] = move.duplicate()
		else: recorded[move.old_key].amount = int(recorded[move.old_key].amount) + int(move.amount)
	for old_key: String in recorded:
		var move: Dictionary = recorded[old_key]
		var held_value: Variant = counts.get(old_key, 0)
		if typeof(held_value) not in [TYPE_INT, TYPE_FLOAT] or int(held_value) <= 0: continue
		var held: int = int(held_value)
		if held > int(move.amount):
			_note(report.unmatched, {"name":old_key, "amount":held, "where":where, "reason":"event_row_retarget_more_than_migrated", "candidates":[int(move.new_id)]})
			continue
		var target: Dictionary = world._catalog_item_from_source_id("m523:item:%d" % int(move.new_id))
		var new_key: String = str(target.get("name", ""))
		var granted: Dictionary = _do_grant(grant, world, int(move.new_id), held, 1, 0) if not new_key.is_empty() else {"ok":false, "error":"523_record_not_registered"}
		if not granted.ok:
			_note(report.unmatched, {"name":old_key, "amount":held, "where":where, "reason":"event_row_retarget_refused: " + str(granted.error), "candidates":[int(move.new_id)]})
			continue
		var clash: bool = false
		for uid: Variant in granted.item_instances:
			if instances.has(uid): clash = true
		if clash:
			_note(report.unmatched, {"name":old_key, "amount":held, "where":where, "reason":"event_row_retarget_id_clash", "candidates":[int(move.new_id)]})
			continue
		var rekeyed: Dictionary = _rekey(counts, old_key, granted.inventory)
		counts.clear(); counts.merge(rekeyed)
		for uid: String in _ids_named(instances, old_key): instances.erase(uid)
		for uid: Variant in granted.item_instances: instances[uid] = granted.item_instances[uid]
		renamed[old_key] = new_key
		_note(moved, {"from":old_key, "to":new_key, "legacy_name":move.from, "old_item_class_id":int(move.old_id), "item_class_id":int(move.new_id), "amount":held, "where":where})

const COIN_PREFIX: String = "[화폐] "
## The bag keys the load tidies (user save 523.1319): a "[화폐] <coin>" key of
## a 523 coin row whose wallet is the coin's plain key (마법인형 제작 코인
## #3252: 150 beside the wallet's 1000) is added to the wallet; a plain key
## left at 0 with no physical entry behind it (마력의 돌 (각인) 0, 수호석 0, ...)
## is dropped. Returns the dropped keys; coin moves are added to `renamed`.
static func _tidy_keys(world: Node, counts: Dictionary, instances: Dictionary, renamed: Dictionary, report: Dictionary) -> Dictionary:
	var emptied: Dictionary = {}
	var named: Dictionary = {}
	for uid: Variant in instances:
		var entry: Variant = instances[uid]
		if entry is Dictionary: named[str(entry.get("name", ""))] = true
	for raw: Variant in counts.keys():
		var key: String = str(raw)
		var amount: Variant = counts[raw]
		if typeof(amount) not in [TYPE_INT, TYPE_FLOAT]: continue
		var wallet: String = _coin_wallet(world, key)
		# A floor pickup of the coin (before 2026-12-08) also kept one
		# physical quantity entry per pickup under the "[화폐]" key
		# (native_card_acquisition.prepare_coin_pickup). Those join the
		# wallet with their quantity; the coin is then owned only there.
		var coin_entries: Array = _coin_physicals(world, key, instances, int(amount)) if not wallet.is_empty() and named.has(key) else []
		if named.has(key) and coin_entries.is_empty(): continue
		if not wallet.is_empty() and int(amount) > 0:
			for uid: Variant in coin_entries: instances.erase(uid)
			counts[wallet] = int(counts.get(wallet, 0)) + int(amount)
			counts.erase(raw)
			renamed[key] = wallet
			_note(report.migrated, {"from":key, "to":wallet, "amount":int(amount), "where":"bag", "rule":"coin_wallet", "physical_entries":coin_entries.size()})
		elif int(amount) <= 0 and key not in SYSTEM_KEYS:
			counts.erase(raw)
			emptied[key] = true
	return emptied

## The wallet a floor drop of an original 523 coin row goes to (마법인형 제작
## 코인 #3252 -> "마법인형 제작 코인"), or "". The drop must carry its
## Normal, quest-free drop proof of that exact ItemClass. Before 2026-12-08
## the pickup kept such a coin under a second key "[화폐] <coin>" with one
## physical entry per pickup; the coin is owned only in its wallet.
static func coin_drop_wallet(item: Variant) -> String:
	if not item is Dictionary: return ""
	var id: int = int(item.get("source_item_class_id", 0))
	var wallet: String = PATCH523_ITEMS.coin_wallet(id) if id > 0 else ""
	if wallet.is_empty() or item.get("source") != "lineagem_patch523" or str(item.get("sourceId", "")) != "m523:item:%d" % id or int(item.get("source_bless_raw", 1)) != 1: return ""
	var proof: Variant = item.get("source_m_drop_proof", {})
	if not proof is Dictionary or int(proof.get("source_item_class_id", -2)) != id or int(proof.get("bless_raw", 0)) != 1 or int(proof.get("required_quest_id", -1)) != 0: return ""
	return wallet

static func _coin_wallet(world: Node, key: String) -> String:
	if not key.begins_with(COIN_PREFIX) or not world.has_method("_find_catalog_item_record"): return ""
	var record: Dictionary = world._find_catalog_item_record(key)
	var id: int = int(record.get("source_item_class_id", 0))
	var wallet: String = str(PATCH523_ITEMS.COIN_WALLETS.get(id, ""))
	return wallet if record.get("source") == "lineagem_patch523" and str(record.get("slot", "")) == "currency" and wallet == key.trim_prefix(COIN_PREFIX) else ""

## 수호석 (#147672) made in the craft window, or given before 2026-12-10, stood
## as a stack named after its description ("수호성 슬롯 개방 재료 · 원본#147672")
## that the guardian window never counts and nothing uses (user 2026-12-31). It
## joins the 수호석 wallet, one for one, from the bag and the warehouse.
const GUARDIAN_STONE: int = 147672
static func _guardian_stone_key(world: Node) -> String:
	return str(world._catalog_item_from_source_id("m523:item:%d" % GUARDIAN_STONE).get("name", ""))

## The stones under `key`, or 0 when anything under it is not that stone.
static func _loose_guardian_stones(key: String, counts: Dictionary, instances: Dictionary) -> int:
	var amount: Variant = counts.get(key, 0)
	if key.is_empty() or typeof(amount) not in [TYPE_INT, TYPE_FLOAT] or float(amount) != floorf(float(amount)) or int(amount) < 1: return 0
	for uid: String in _ids_named(instances, key):
		var record: Variant = instances[uid].get("record")
		if not record is Dictionary or int(record.get("source_item_class_id", 0)) != GUARDIAN_STONE: return 0
	return int(amount)

static func _join_guardian_stones(world: Node, bag: Dictionary, counts: Dictionary, instances: Dictionary, where: String, renamed: Dictionary, report: Dictionary) -> void:
	var key: String = _guardian_stone_key(world)
	var amount: int = _loose_guardian_stones(key, counts, instances)
	var wallet: String = PATCH523_ITEMS.coin_wallet(GUARDIAN_STONE) if amount > 0 else ""
	if wallet.is_empty() or int(bag.get(wallet, 0)) > PATCH523_ITEMS.MAX_EXACT_JSON_INTEGER - amount: return
	var entries: Array[String] = _ids_named(instances, key)
	for uid: String in entries: instances.erase(uid)
	counts.erase(key)
	bag[wallet] = int(bag.get(wallet, 0)) + amount
	renamed[key] = wallet
	_note(report.migrated, {"from":key, "to":wallet, "amount":amount, "where":where, "rule":"guardian_stone_wallet", "physical_entries":entries.size()})

const COIN_QUANTITY: String = "source_card_currency_quantity"
## The physical coin entries under a "[화폐] <coin>" bag key, or [] when any
## entry under that key is not exactly a quantity entry of that coin's
## ItemClass or their quantities exceed the key's count (then the key stays).
static func _coin_physicals(world: Node, key: String, instances: Dictionary, amount: int) -> Array:
	var id: int = int(world._find_catalog_item_record(key).get("source_item_class_id", 0))
	var ids: Array = []
	var total: int = 0
	for uid: Variant in instances:
		var entry: Variant = instances[uid]
		if not entry is Dictionary or str(entry.get("name", "")) != key: continue
		var record: Variant = entry.get("record")
		var quantity: Variant = entry.get(COIN_QUANTITY)
		if not record is Dictionary or int(record.get("source_item_class_id", 0)) != id or str(record.get("sourceId", "")) != "m523:item:%d" % id: return []
		if typeof(quantity) not in [TYPE_INT, TYPE_FLOAT] or float(quantity) != floorf(float(quantity)) or int(quantity) < 1: return []
		total += int(quantity)
		ids.append(uid)
	return ids if not ids.is_empty() and total <= amount else []

static func _needs_tidy(world: Node) -> bool:
	var stone: String = _guardian_stone_key(world)
	if world.inventory.has(stone) or (world.get("warehouse") != null and world.warehouse.stacks.has(stone)): return true
	var named: Dictionary = {}
	for uid: Variant in world.item_instances:
		var entry: Variant = world.item_instances[uid]
		if entry is Dictionary: named[str(entry.get("name", ""))] = true
	for raw: Variant in world.inventory:
		var key: String = str(raw)
		var amount: Variant = world.inventory[raw]
		if typeof(amount) not in [TYPE_INT, TYPE_FLOAT]: continue
		if named.has(key):
			if int(amount) > 0 and not _coin_wallet(world, key).is_empty() and not _coin_physicals(world, key, world.item_instances, int(amount)).is_empty(): return true
			continue
		if (int(amount) <= 0 and key not in SYSTEM_KEYS) or (int(amount) > 0 and not _coin_wallet(world, key).is_empty()): return true
	return false

## Whether the bag or warehouse holds a bare key that is exactly one 523 item.
static func _holds_twin(world: Node) -> bool:
	var owners: Array = [world.inventory]
	if world.get("warehouse") != null: owners.append(world.warehouse.snapshot().get("stacks", {}))
	for counts: Variant in owners:
		if not counts is Dictionary: continue
		for key: Variant in counts:
			if native_twin_id(world, str(key)) > 0: return true
	return false

## Removes exact-name references to deleted items from a preference tree.
static func _drop_refs(value: Variant, deleted: Dictionary) -> Variant:
	if value is Array:
		var out: Array = []
		for item: Variant in value:
			if not (item is String and deleted.has(item)): out.append(_drop_refs(item, deleted))
		return out
	if value is Dictionary:
		var out: Dictionary = {}
		for key: Variant in value:
			if not (key is String and deleted.has(key)): out[key] = _drop_refs(value[key], deleted)
		return out
	return value
